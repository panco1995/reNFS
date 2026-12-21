// Build the track model of a level: the race route, its centerline and the
// road cross-section along that route.
//
// Usage: node tools/build_track.mjs [trackId ...]
//        node tools/build_track.mjs --preview autobahn   (also writes a PNG)
//
// Output: generated/tracks/<track>.json
//   {
//     "id": "autobahn",
//     "length": 10025.4,            // route length in metres
//     "closed": false,              // true when the finish sits on the start
//     "materials": [ { "mat": "rdhg", "tex": "res://…", "u_scale": 0.166 } ],
//     "stride": 8,                  // numbers per segment
//     "samples": [                  // the centerline, 2 m apart
//       s, x, y, z, tx, tz, half_width, segment_count,
//       (mat, dL, dR, yL, yR, uL, uR, vL) × segment_count
//     ],
//     "checkpoints": [ { "i": 0, "s": 0.0, "x": …, "z": …, "tx": …, "tz": … } ],
//     "start":  { "x": …, "y": …, "z": …, "yaw": … },
//     "finish": { "x": …, "y": …, "z": … }
//   }
//
// How it works:
//   1. the road sheets are rasterised and thinned into the road centerline
//      (same code as the minimap extractor, see tools/lib/roadnet.mjs)
//   2. a Dijkstra search over the skeleton gives the shortest route along the
//      road from the start line to the finish line — the race route
//   3. the route is smoothed and resampled every 2 m
//   4. at every sample the road is scanned sideways: which material covers
//      which part of the road, how high it is and how its UVs run. Those
//      segments are what the runtime turns back into a road surface, so the
//      rebuilt road keeps the original textures, lane markings and banking.
//
// The segments are NOT a fixed set of lanes: the source maps are mosaics (the
// castle courtyard is paved with dozens of different quads, and the material
// boundaries wander sideways). The runtime therefore pairs the segments of two
// neighbouring samples by material and by how often that material already
// occurred, which keeps every material edge exactly where it was.
//
// The runtime (scripts/core/track_data.gd + scripts/game/track_builder.gd)
// rebuilds the road from this file; the imported model is only scenery.
import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';
import {
  ROOT, CELL, MIN_CELLS,
  loadMapBin, loadTriangles, rasterise, prune, thin,
  resample,
} from './lib/roadnet.mjs';
import { levelRoute } from './lib/routenet.mjs';

const OUT_DIR = path.join(ROOT, 'generated', 'tracks');

const SAMPLE_SPACING = 2.0;   // centerline sample spacing (m)
const SCAN_STEP = 0.5;         // lateral scan step (m)
const SCAN_RANGE = 32.0;       // lateral scan range each side (m)
const SCAN_TOL = 3.0;          // accepted height difference of a road hit (m)
const CHECKPOINT_SPACING = 100.0; // metres between checkpoints
const SEG_STRIDE = 8;          // numbers per segment
// The route is smoothed before it is sampled: the raw skeleton walk has
// kinks (a start line that sits off the centerline, a hairpin) that would
// twist the rebuilt road into a bow tie.
const SMOOTH_RADIUS = 12;      // smoothing window in half-metres (0.5 m samples)
const SMOOTH_PASSES = 3;
const FINE_SPACING = 0.5;      // sample spacing in the tight corners (m)
const MAX_TURN = 8.0;           // degrees of turn between two samples
const RUNOFF = 15.0;            // metres of road before the start line (m)

const args = process.argv.slice(2);
const preview = args.includes('--preview');
const list = args.filter((a) => !a.startsWith('--'));
const ALL = ['autobahn', 'alps', 'canyon', 'castle', 'coastal', 'farmland',
  'foothills', 'forest', 'industrial'];
// The tracks the game has been migrated to: a level uses its track model when
// generated/tracks/<id>.json exists. Every track is migrated now — the list is
// still here to be able to send one track back to the imported model.
const MIGRATED = ALL;

// ---------------------------------------------------------------- road query

/** Uniform grid over the road triangles, for point queries. */
function buildHash(tris, cell = 8.0) {
  const map = new Map();
  for (let i = 0; i < tris.length; i++) {
    const t = tris[i];
    const minX = Math.min(t.a[0], t.b[0], t.c[0]);
    const maxX = Math.max(t.a[0], t.b[0], t.c[0]);
    const minZ = Math.min(t.a[2], t.b[2], t.c[2]);
    const maxZ = Math.max(t.a[2], t.b[2], t.c[2]);
    const cx0 = Math.floor(minX / cell), cx1 = Math.floor(maxX / cell);
    const cz0 = Math.floor(minZ / cell), cz1 = Math.floor(maxZ / cell);
    for (let cx = cx0; cx <= cx1; cx++) {
      for (let cz = cz0; cz <= cz1; cz++) {
        const k = cx + ':' + cz;
        let bucket = map.get(k);
        if (!bucket) { bucket = []; map.set(k, bucket); }
        bucket.push(i);
      }
    }
  }
  return { map, cell };
}

/** Barycentric weights of (x, z) inside the triangle, or null. */
function baryXZ(a, b, c, x, z) {
  const v0x = b[0] - a[0], v0z = b[2] - a[2];
  const v1x = c[0] - a[0], v1z = c[2] - a[2];
  const v2x = x - a[0], v2z = z - a[2];
  const den = v0x * v1z - v1x * v0z;
  if (Math.abs(den) < 1e-12) return null;
  const v = (v2x * v1z - v1x * v2z) / den;
  const w = (v0x * v2z - v2x * v0z) / den;
  const u = 1 - v - w;
  if (u < -1e-6 || v < -1e-6 || w < -1e-6) return null;
  return { u, v, w };
}

/**
 * The road surface under (x, z), closest to expectedY.
 * @returns {{y:number, mat:string, u:number, v:number}|null}
 */
function queryRoad(hash, tris, x, z, expectedY, tol) {
  const cx = Math.floor(x / hash.cell), cz = Math.floor(z / hash.cell);
  const bucket = hash.map.get(cx + ':' + cz);
  if (!bucket) return null;
  let best = null, bestD = Infinity;
  for (const ti of bucket) {
    const t = tris[ti];
    const w = baryXZ(t.a, t.b, t.c, x, z);
    if (!w) continue;
    const y = w.u * t.a[1] + w.v * t.b[1] + w.w * t.c[1];
    const d = Math.abs(y - expectedY);
    if (d > tol || d >= bestD) continue;
    bestD = d;
    best = {
      y,
      mat: t.mat,
      u: w.u * t.ua[0] + w.v * t.ub[0] + w.w * t.uc[0],
      v: w.u * t.ua[1] + w.v * t.ub[1] + w.w * t.uc[1],
    };
  }
  return best;
}

// ---------------------------------------------------------------- route

/**
 * The closest point of the road surface to (x, z), within maxDist.
 *
 * The route is searched on the raster, and a raster cell is marked as soon as
 * the road clips it — so the route can run a metre beside the road. The
 * cross-section scan needs the sample to sit on the surface, so the sample is
 * snapped onto it.
 *
 * @returns {{x:number,y:number,z:number}|null}
 */
function nearestRoad(hash, tris, x, z, maxDist, expectedY, tol) {
  const cell = hash.cell;
  const c0x = Math.floor((x - maxDist) / cell), c1x = Math.floor((x + maxDist) / cell);
  const c0z = Math.floor((z - maxDist) / cell), c1z = Math.floor((z + maxDist) / cell);
  let best = null, bestD = maxDist * maxDist;
  for (let cz = c0z; cz <= c1z; cz++) {
    for (let cx = c0x; cx <= c1x; cx++) {
      const bucket = hash.map.get(cx + ':' + cz);
      if (!bucket) continue;
      for (const ti of bucket) {
        const p = closestOnTri(x, z, tris[ti]);
        if (!p) continue;
        const d = (p.x - x) * (p.x - x) + (p.z - z) * (p.z - z);
        if (d >= bestD) continue;
        // Only the level the route is on: at a crossing the bridge above must
        // not catch the sample of the road below.
        if (Math.abs(p.y - expectedY) > tol) continue;
        bestD = d;
        best = p;
      }
    }
  }
  return best;
}


/** The closest point of a triangle to (x, z) in the ground plane, with its height. */
function closestOnTri(x, z, t) {
  const w = baryXZ(t.a, t.b, t.c, x, z);
  if (w) return { x, y: w.u * t.a[1] + w.v * t.b[1] + w.w * t.c[1], z };
  const edges = [[t.a, t.b], [t.b, t.c], [t.c, t.a]];
  let best = null, bestD = Infinity;
  for (const [p, q] of edges) {
    const vx = q[0] - p[0], vz = q[2] - p[2];
    const len2 = vx * vx + vz * vz;
    let f = len2 > 1e-12 ? ((x - p[0]) * vx + (z - p[2]) * vz) / len2 : 0;
    f = Math.max(0, Math.min(1, f));
    const qx = p[0] + vx * f, qz = p[2] + vz * f;
    const d = (qx - x) * (qx - x) + (qz - z) * (qz - z);
    if (d < bestD) {
      bestD = d;
      best = { x: qx, y: p[1] + (q[1] - p[1]) * f, z: qz };
    }
  }
  return best;
}

/** Start / finish of a track, from the routes extracted out of the game data. */
function loadRoutes() {
  const file = path.join(ROOT, 'generated', 'routes.json');
  if (!fs.existsSync(file)) return {};
  return JSON.parse(fs.readFileSync(file, 'utf8'));
}

/**
 * Scan the road sideways at one centerline sample.
 *
 * The scan starts at the centerline and walks outwards on both sides, so it
 * always follows the road the route runs on. Starting at the outer edge
 * instead would lock onto whichever road happens to be there first — at a
 * crossing that is the other road, a few metres lower, and the scan would
 * miss the road under the centerline completely.
 *
 * @returns {Array<{mat:string,dL:number,dR:number,uL:number,uR:number,vL:number,yL:number,yR:number}>}
 */
function scanCrossSection(hash, tris, cx, cz, tx, tz, centerY) {
  const nx = -tz, nz = tx;

  /** The hits on one side of the centerline. */
  const scanSide = (dir) => {
    const hits = [];
    let expected = centerY;
    for (let d = dir * SCAN_STEP; Math.abs(d) <= SCAN_RANGE + 1e-6; d += dir * SCAN_STEP) {
      const hit = queryRoad(hash, tris, cx + nx * d, cz + nz * d, expected, SCAN_TOL);
      if (!hit) break;
      expected = hit.y;
      hits.push({ d, ...hit });
    }
    return hits;
  };

  const center = queryRoad(hash, tris, cx, cz, centerY, SCAN_TOL);
  if (!center) return [];
  const left = scanSide(-1).reverse();   // from the outer edge to the center
  const right = scanSide(1);
  const hits = [...left, { d: 0, ...center }, ...right];
  if (hits.length < 4) return [];

  // Group consecutive hits of the same material into segments. The segments
  // are made to touch each other: the scan steps half a metre sideways, so
  // without this the bands would leave a half-metre gap between them and a
  // wheel ray could slip through the crack.
  const segs = [];
  for (const h of hits) {
    const last = segs[segs.length - 1];
    if (last && last.mat === h.mat) {
      last.dR = h.d; last.uR = h.u; last.yR = h.y;
    } else {
      if (last) {
        // Close the gap to the band that starts here.
        last.dR = h.d;
        last.yR = h.y;
      }
      segs.push({ mat: h.mat, dL: h.d, dR: h.d, uL: h.u, uR: h.u, vL: h.v, yL: h.y, yR: h.y });
    }
  }
  return segs;
}

// ---------------------------------------------------------------- main

fs.mkdirSync(OUT_DIR, { recursive: true });
const routes = loadRoutes();
const tracks = list.length ? list : (args.includes('--all') ? ALL : MIGRATED);

for (const id of tracks) {
  const t0 = Date.now();
  const mapBin = loadMapBin(id);
  if (!mapBin) { console.error(`${id}: no map bin, skipped`); continue; }
  const route = routes[id];
  if (!route || !route.spawn) { console.error(`${id}: no route data, skipped`); continue; }

  let tris = loadTriangles(mapBin, (n) => /^rd/.test(n), { uv: true });
  let source = 'road';
  if (tris.length < 200) {
    tris = loadTriangles(mapBin, () => true, { uv: true });
    source = 'ground';
  }

  const { grid, W, H, minX, minZ } = rasterise(tris);
  prune(grid, W, H, MIN_CELLS);
  const skel = thin(grid, W, H);

  const start = route.spawn;
  const finish = route.finish || route.spawn;
  // The route is searched on the raster, not on the skeleton, and it may not
  // change the level it drives on: at a crossing the road below and the bridge
  // above are the same cells in plan view, and a route that hops between them
  // drops tens of metres in a single sample (see tools/lib/routenet.mjs).
  const routePath = levelRoute({ tris, grid, skel, W, H, minX, minZ, start, finish });
  if (!routePath || routePath.length < 2) { console.error(`${id}: no route on the road, skipped`); continue; }

  // The exact start and finish points anchor the route; the road network only
  // describes the way in between.
  const pathWorld = routePath.map(([x, y]) => [minX + (x + 0.5) * CELL, minZ + (y + 0.5) * CELL]);
  const poly = [[start[0], start[2]], ...pathWorld, [finish[0], finish[2]]];
  // The car spawns on the start line, half of its body over it, so the road
  // has to reach a little behind the line as well — otherwise the rear wheels
  // hang over nothing and the car drops onto the road.
  const dirX = pathWorld.length > 1 ? pathWorld[1][0] - pathWorld[0][0] : 0;
  const dirZ = pathWorld.length > 1 ? pathWorld[1][1] - pathWorld[0][1] : 0;
  const dl = Math.hypot(dirX, dirZ) || 1;
  const back = [];
  for (let d = RUNOFF; d >= 0.5; d -= 0.5) {
    back.push([start[0] - (dirX / dl) * d, start[2] - (dirZ / dl) * d]);
  }
  const routePts = [...back, ...poly];
  // The start line sits on the road, but not necessarily on the centerline of
  // the skeleton: joining the two directly puts a sharp kink there, and a
  // kink of 40° within two samples twists the rebuilt road into a bow tie
  // (which leaves holes in the collision). Smoothing the route spreads the
  // kink over a few metres; the start and the finish stay where they are.
  const fine = resample(routePts, 0.5);
  let smooth = fine;
  for (let pass = 0; pass < SMOOTH_PASSES; pass++) smooth = smoothPositions(smooth, SMOOTH_RADIUS);
  // The samples are spaced by the curvature: two metres on a straight, half a
  // metre in a hairpin. A fixed spacing twists the road into a bow tie
  // wherever the route turns sharply within one sample.
  let pts = resampleAdaptive(smooth, SAMPLE_SPACING, FINE_SPACING, MAX_TURN);
  if (pts.length < 4) { console.error(`${id}: route too short, skipped`); continue; }

  // --- cross sections -----------------------------------------------------
  const hash = buildHash(tris);

  /**
   * The cross section of every sample of the route.
   * @returns {{raw: Array, dropped: number}}
   */
  const scanRoute = () => {
    const raw = new Array(pts.length).fill(null);
    let dropped = 0;
    // The road climbs and drops a lot (alps goes from 0 m to 260 m), so the
    // height is tracked along the route instead of being guessed from the
    // start / finish: each sample continues from the previous one.
    let lastY = start[1];
    for (let i = 0; i < pts.length; i++) {
      // The tangent is taken over a wider window than the neighbouring
      // samples: a two-sample window turns every wiggle of the route into a
      // twist of the rebuilt road.
      const a = pts[Math.max(0, i - 2)], b = pts[Math.min(pts.length - 1, i + 2)];
      let tx = b[0] - a[0], tz = b[1] - a[1];
      const l = Math.hypot(tx, tz) || 1;
      tx /= l; tz /= l;
      // The height has to stay on the level the route drives on: the road
      // sheets have seams, and right after a seam the only road under the
      // sample can be the bridge above. A sample that cannot find its own
      // level is dropped and interpolated, which is a lot better than a road
      // that jumps forty metres up.
      //
      // The sample is also put onto the road: the route runs over the raster,
      // whose cells are marked as soon as the road clips them, so a sample
      // can sit a metre beside the surface. On a slope that metre is a
      // decimetre of height, and the rebuilt road would not sit on the
      // original one.
      let mid = nearestRoad(hash, tris, pts[i][0], pts[i][1], 2.5, lastY, SCAN_TOL);
      let px = pts[i][0], pz = pts[i][1];
      if (!mid) { dropped++; continue; }
      // The sample was put onto the road: it stands there now.
      px = mid.x; pz = mid.z;
      lastY = mid.y;
      let segs = scanCrossSection(hash, tris, px, pz, tx, tz, mid.y);
      if (!segs.length) {
        // The road sheets have seams: the sample sits on one edge of a sheet and
        // the scan finds nothing. Try the surface right next to it.
        const near = nearestRoad(hash, tris, px, pz, 2.0, lastY, 2.0);
        if (near && (near.x !== px || near.z !== pz)) {
          px = near.x; pz = near.z;
          segs = scanCrossSection(hash, tris, px, pz, tx, tz, mid.y);
        }
      }
      if (!segs.length) { dropped++; continue; }
      pts[i][0] = px;
      pts[i][1] = pz;
      raw[i] = { x: px, z: pz, tx, tz, y: mid.y, segs };
    }
    return { raw, dropped };
  };

  /**
   * Fills in the samples that have no road under them: their cross-section is
   * interpolated from the neighbours so the rebuilt road stays continuous.
   */
  const fillGaps = (raw) => {
    const lerp = (a, b, t) => a + (b - a) * t;
    for (let i = 0; i < pts.length; i++) {
      if (raw[i]) continue;
      let prev = null;
      for (let j = i - 1; j >= 0; j--) {
        if (raw[j]) { prev = raw[j]; break; }
      }
      let next = null;
      for (let j = i + 1; j < pts.length; j++) {
        if (raw[j]) { next = raw[j]; break; }
      }
      if (!prev || !next) continue;
      const span = Math.hypot(next.x - prev.x, next.z - prev.z);
      const t = span > 1e-6 ? Math.min(1, Math.max(0, Math.hypot(pts[i][0] - prev.x, pts[i][1] - prev.z) / span)) : 0;
      let tx = lerp(prev.tx, next.tx, t);
      let tz = lerp(prev.tz, next.tz, t);
      const tl = Math.hypot(tx, tz) || 1;
      tx /= tl; tz /= tl;
      // The segments of the previous sample, with their values interpolated.
      const same = next.segs.length === prev.segs.length;
      const segs = prev.segs.map((sg, k) => {
        const ns = same ? next.segs[k] : null;
        return {
          mat: sg.mat,
          dL: lerp(sg.dL, ns ? ns.dL : sg.dL, t),
          dR: lerp(sg.dR, ns ? ns.dR : sg.dR, t),
          uL: lerp(sg.uL, ns ? ns.uL : sg.uL, t),
          uR: lerp(sg.uR, ns ? ns.uR : sg.uR, t),
          vL: lerp(sg.vL, ns ? ns.vL : sg.vL, t),
          yL: lerp(sg.yL, ns ? ns.yL : sg.yL, t),
          yR: lerp(sg.yR, ns ? ns.yR : sg.yR, t),
        };
      });
      raw[i] = { x: pts[i][0], z: pts[i][1], tx, tz, y: lerp(prev.y, next.y, t), segs };
      // The interpolated height is a straight line between the neighbours, but
      // the road is not: on a ramp the line can be metres off. The road knows
      // its own height, so ask it.
      const onRoad = queryRoad(hash, tris, pts[i][0], pts[i][1], raw[i].y, SCAN_TOL * 2);
      if (onRoad) raw[i].y = onRoad.y;
    }
    return raw;
  };

  let scan = scanRoute();
  let rawByIndex = fillGaps(scan.raw);
  let dropped = scan.dropped;

  const rawSamples = [];
  for (const r of rawByIndex) if (r) rawSamples.push(r);
  if (rawSamples.length < 8) { console.error(`${id}: no usable cross sections, skipped`); continue; }

  // --- materials ----------------------------------------------------------
  const matIndex = new Map();
  const materials = [];
  const texOf = new Map();
  const alphaOf = new Map();
  const missingOf = new Map();
  for (const rec of mapBin.header.surfaces) {
    texOf.set(rec.name, rec.texture || '');
    alphaOf.set(rec.name, rec.alpha || 'opaque');
    missingOf.set(rec.name, !!rec.missing);
  }
  const matId = (m) => {
    if (!matIndex.has(m)) {
      matIndex.set(m, materials.length);
      materials.push({
        mat: m,
        tex: texOf.get(m) || '',
        alpha: alphaOf.get(m) || 'opaque',
        missing: !!missingOf.get(m),
        u_scale: 0.1667,
      });
    }
    return matIndex.get(m);
  };
  // The u scale (texture units per metre) is measured from the source, so the
  // rebuilt road keeps the original texture density.
  const uSamples = new Map();
  for (const smp of rawSamples) {
    for (const sg of smp.segs) {
      const span = sg.dR - sg.dL;
      if (span < 1.0) continue;
      const scale = Math.abs(sg.uR - sg.uL) / span;
      if (!uSamples.has(sg.mat)) uSamples.set(sg.mat, []);
      uSamples.get(sg.mat).push(scale);
    }
  }
  for (const [m, arr] of uSamples) {
    arr.sort((a, b) => a - b);
    const med = arr[arr.length >> 1] || 0.1667;
    const mi = matIndex.get(m);
    if (mi !== undefined) materials[mi].u_scale = +med.toFixed(5);
  }

  // --- samples ------------------------------------------------------------
  const flat = [];
  let s = 0.0;
  let segTotal = 0;
  for (let i = 0; i < rawSamples.length; i++) {
    const rs = rawSamples[i];
    if (i > 0) {
      const p = rawSamples[i - 1];
      s += Math.hypot(rs.x - p.x, rs.z - p.z);
    }
    rs.s = s;
    let dMin = 0, dMax = 0;
    for (const sg of rs.segs) {
      dMin = Math.min(dMin, sg.dL);
      dMax = Math.max(dMax, sg.dR);
    }
    flat.push(
      +s.toFixed(2), +rs.x.toFixed(2), +rs.y.toFixed(2), +rs.z.toFixed(2),
      +rs.tx.toFixed(4), +rs.tz.toFixed(4), +((dMax - dMin) / 2).toFixed(2),
      rs.segs.length,
    );
    for (const sg of rs.segs) {
      flat.push(
        matId(sg.mat),
        +sg.dL.toFixed(2), +sg.dR.toFixed(2),
        +sg.yL.toFixed(2), +sg.yR.toFixed(2),
        +sg.uL.toFixed(3), +sg.uR.toFixed(3), +sg.vL.toFixed(3),
      );
      segTotal++;
    }
  }

  // --- start / finish / checkpoints ---------------------------------------
  // The route starts a little before the start line (the car needs road under
  // its rear wheels), so the start line itself is the sample closest to it.
  const first = rawSamples[0], last = rawSamples[rawSamples.length - 1];
  let startIdx = 0, startD = Infinity;
  for (let i = 0; i < rawSamples.length; i++) {
    const d = Math.hypot(rawSamples[i].x - start[0], rawSamples[i].z - start[2]);
    if (d < startD) { startD = d; startIdx = i; }
  }
  const startSample = rawSamples[startIdx];
  const startYaw = Math.atan2(-startSample.tx, -startSample.tz);
  const startS = startSample.s;
  // The start line is *on* the route, not wherever the game data put it: the
  // sample is the centreline of the rebuilt road, so the line sits exactly on
  // the racing line (the game's own coordinate is 0.02..0.89 m to the side of
  // it, and the rebuilt road is what the car drives on).
  const startPoint = { x: startSample.x, y: startSample.y, z: startSample.z };
  const checkpoints = [];
  for (let cs = startS; cs <= s + 1e-6; cs += CHECKPOINT_SPACING) {
    const idx = nearestSample(rawSamples, cs);
    const sm = rawSamples[idx];
    checkpoints.push({
      i: checkpoints.length,
      s: +sm.s.toFixed(1),
      x: +sm.x.toFixed(2), z: +sm.z.toFixed(2),
      tx: +sm.tx.toFixed(4), tz: +sm.tz.toFixed(4),
    });
  }

  const closed = Math.hypot(first.x - last.x, first.z - last.z) < 60.0;

  // The samples are not evenly spaced (the route is sampled by curvature, so
  // the straight parts are coarse and the tight corners are fine), so the
  // nominal spacing would be a lie: report the median.
  const gaps = [];
  for (let i = 1; i < rawSamples.length; i++) {
    gaps.push(Math.hypot(rawSamples[i].x - rawSamples[i - 1].x, rawSamples[i].z - rawSamples[i - 1].z));
  }
  gaps.sort((a, b) => a - b);
  const medianSpacing = gaps.length ? gaps[gaps.length >> 1] : SAMPLE_SPACING;

  const payload = {
    id,
    source,
    length: +s.toFixed(1),
    closed,
    start_s: +startS.toFixed(1),
    sample_spacing: +medianSpacing.toFixed(2),
    stride: SEG_STRIDE,
    materials,
    samples: flat,
    checkpoints,
    start: { x: +startPoint.x.toFixed(2), y: +startPoint.y.toFixed(2), z: +startPoint.z.toFixed(2), yaw: +startYaw.toFixed(4) },
    finish: { x: +last.x.toFixed(2), y: +last.y.toFixed(2), z: +last.z.toFixed(2) },
  };

  const file = path.join(OUT_DIR, id + '.json');
  fs.writeFileSync(file, JSON.stringify(payload));
  const kb = (fs.statSync(file).size / 1024).toFixed(1);
  const widths = [];
  for (const rs of rawSamples) {
    let dMin = 0, dMax = 0;
    for (const sg of rs.segs) { dMin = Math.min(dMin, sg.dL); dMax = Math.max(dMax, sg.dR); }
    widths.push((dMax - dMin) / 2);
  }
  widths.sort((a, b) => a - b);
  console.log(`${id.padEnd(11)} len=${s.toFixed(0).padStart(5)}m samples=${String(rawSamples.length).padStart(4)} ` +
    `segs=${segTotal} hw p50=${widths[widths.length >> 1].toFixed(1)}m max=${widths[widths.length - 1].toFixed(1)}m ` +
    `closed=${closed} ${kb} KB  ${Date.now() - t0} ms` + (dropped ? `  [dropped ${dropped}/${pts.length}]` : ''));

  if (preview) previewTrack(id, rawSamples);
}

/**
 * Resample a polyline with a spacing that follows the curvature: `spacing`
 * on the straight parts, `fineSpacing` where the route turns sharply. A
 * sample is emitted as soon as the route has turned by `maxTurn` degrees or
 * has covered `spacing` metres.
 */
function resampleAdaptive(pts, spacing, fineSpacing, maxTurn) {
  if (pts.length < 2) return pts.slice();
  const out = [pts[0]];
  let last = pts[0];
  let dirX = 0, dirZ = 0;
  for (let i = 1; i < pts.length; i++) {
    const p = pts[i];
    const dx = p[0] - last[0], dz = p[1] - last[1];
    const dist = Math.hypot(dx, dz);
    if (dist < 1e-9) continue;
    // The direction of the segment, and how much it turned since the last
    // emitted sample.
    const nx = dx / dist, nz = dz / dist;
    let turn = 0;
    if (dirX !== 0 || dirZ !== 0) {
      turn = Math.acos(Math.max(-1, Math.min(1, nx * dirX + nz * dirZ))) * 180 / Math.PI;
    }
    const since = Math.hypot(p[0] - out[out.length - 1][0], p[1] - out[out.length - 1][1]);
    if (turn > maxTurn || since >= spacing) {
      out.push(p);
      last = p;
      dirX = nx; dirZ = nz;
    } else if (since >= fineSpacing && turn > maxTurn * 0.4) {
      out.push(p);
      last = p;
      dirX = nx; dirZ = nz;
    }
  }
  const lastPt = pts[pts.length - 1];
  if (Math.hypot(lastPt[0] - out[out.length - 1][0], lastPt[1] - out[out.length - 1][1]) > fineSpacing * 0.5) {
    out.push(lastPt);
  }
  return out;
}

/**
 * Box smoothing of a polyline: every point moves to the average of its
 * neighbours. The two ends stay where they are.
 */
function smoothPositions(pts, radius) {
  if (pts.length < 3) return pts.slice();
  const out = [pts[0]];
  for (let i = 1; i < pts.length - 1; i++) {
    let sx = 0, sz = 0, n = 0;
    for (let k = -radius; k <= radius; k++) {
      const j = Math.min(pts.length - 1, Math.max(0, i + k));
      sx += pts[j][0];
      sz += pts[j][1];
      n++;
    }
    out.push([sx / n, sz / n]);
  }
  out.push(pts[pts.length - 1]);
  return out;
}

/** Index of the sample closest to the given arc length. */
function nearestSample(samples, target) {
  let lo = 0, hi = samples.length - 1;
  while (lo < hi) {
    const mid = (lo + hi) >> 1;
    if (samples[mid].s < target) lo = mid + 1; else hi = mid;
  }
  if (lo > 0 && Math.abs(samples[lo - 1].s - target) < Math.abs(samples[lo].s - target)) return lo - 1;
  return lo;
}

// ---------------------------------------------------------------- preview

function previewTrack(id, samples) {
  fs.mkdirSync(path.join(ROOT, 'build'), { recursive: true });
  // Top view of the route: one pixel per 4 m of world space.
  const SCALE = 0.25;
  let minX = Infinity, maxX = -Infinity, minZ = Infinity, maxZ = -Infinity;
  for (const s of samples) {
    minX = Math.min(minX, s.x); maxX = Math.max(maxX, s.x);
    minZ = Math.min(minZ, s.z); maxZ = Math.max(maxZ, s.z);
  }
  const W = Math.max(1, Math.ceil((maxX - minX) * SCALE));
  const H = Math.max(1, Math.ceil((maxZ - minZ) * SCALE));
  const img = Buffer.alloc(W * H * 3);
  for (let i = 0; i < W * H; i++) { const o = i * 3; img[o] = 16; img[o + 1] = 16; img[o + 2] = 22; }
  const put = (x, y, r, g, b) => {
    if (x < 0 || y < 0 || x >= W || y >= H) return;
    const o = (y * W + x) * 3; img[o] = r; img[o + 1] = g; img[o + 2] = b;
  };
  for (let i = 0; i + 1 < samples.length; i++) {
    const a = samples[i], b = samples[i + 1];
    const steps = Math.max(1, Math.ceil(Math.hypot(b.x - a.x, b.z - a.z) * SCALE));
    for (let k = 0; k <= steps; k++) {
      const t = k / steps;
      const px = Math.round((a.x + (b.x - a.x) * t - minX) * SCALE);
      const pz = Math.round((a.z + (b.z - a.z) * t - minZ) * SCALE);
      put(px, pz, 250, 250, 255);
    }
  }
  // Start and finish markers.
  for (const [sm, col] of [[samples[0], [255, 70, 70]], [samples[samples.length - 1], [70, 220, 120]]]) {
    const px = Math.round((sm.x - minX) * SCALE), pz = Math.round((sm.z - minZ) * SCALE);
    for (let dy = -4; dy <= 4; dy++) {
      for (let dx = -4; dx <= 4; dx++) {
        if (dx * dx + dy * dy > 16) continue;
        put(px + dx, pz + dy, col[0], col[1], col[2]);
      }
    }
  }
  const raw = Buffer.alloc((W * 3 + 1) * H);
  for (let y = 0; y < H; y++) {
    raw[y * (W * 3 + 1)] = 0;
    img.copy(raw, y * (W * 3 + 1) + 1, y * W * 3, (y + 1) * W * 3);
  }
  const table = [];
  for (let n = 0; n < 256; n++) { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; table[n] = c >>> 0; }
  const crc32 = (b) => { let c = 0xffffffff; for (const x of b) c = table[(c ^ x) & 0xff] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };
  const chunk = (type, data) => {
    const len = Buffer.alloc(4); len.writeUInt32BE(data.length);
    const td = Buffer.concat([Buffer.from(type, 'ascii'), data]);
    const crc = Buffer.alloc(4); crc.writeUInt32BE(crc32(td));
    return Buffer.concat([len, td, crc]);
  };
  const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(W, 0); ihdr.writeUInt32BE(H, 4); ihdr[8] = 8; ihdr[9] = 2;
  const png = Buffer.concat([
    Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]),
    chunk('IHDR', ihdr), chunk('IDAT', zlib.deflateSync(raw)), chunk('IEND', Buffer.alloc(0)),
  ]);
  fs.writeFileSync(path.join(ROOT, 'build', `track_preview_${id}.png`), png);
}
