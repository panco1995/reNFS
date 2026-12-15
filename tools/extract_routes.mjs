// Extract the race start / finish lines of every track and turn them into
// spawn transforms for the game.
//
// Usage: node tools/extract_routes.mjs [--json]
//
// Data source: the original NFS5 scenario files under
//   ~/race/assets/nfs/NFS5/GameData/Track/<track>_fstart.scn  (or _stNN.scn)
// The exported OBJ/blend packages carry no route data at all, so this reads
// the raw game data and converts it to the game's coordinate frame.
//
// Each trigger's orientation basis only tells which way the start LINE faces;
// the driving direction comes from the route (start -> finish) and is checked
// against the road geometry in the built *.map.bin.
import fs from 'node:fs';
import path from 'node:path';
import { findRoute, parseCameras, toGodot, NFS5_TRACK_DIR } from './nfs5_scn.mjs';

const ROOT = path.resolve(import.meta.dirname, '..');
const TRACKS = [
  'autobahn', 'alps', 'canyon', 'castle', 'coastal', 'farmland', 'foothills',
  'forest', 'industrial', 'monaco1', 'monaco2', 'monaco3', 'monaco4', 'monaco5', 'skidpad',
];

// ---------------------------------------------------------------- map.bin

function loadMapBin(id) {
  const file = path.join(ROOT, 'generated', id + '.map.bin');
  if (!fs.existsSync(file)) return null;
  const buf = fs.readFileSync(file);
  const headerLen = buf.readUInt32LE(8);
  const payloadOffset = buf.readUInt32LE(12);
  const header = JSON.parse(buf.subarray(16, 16 + headerLen).toString('utf8'));
  return { header, payload: buf.subarray(payloadOffset) };
}

/**
 * Collect the nearly horizontal triangles of a level.
 *
 * rd* is the road material in most levels, but a few tracks drive on other
 * sheets (the skidpad for instance is a concrete pad), so the ground is
 * collected as well and used as a fallback.
 *
 * @param {boolean} roadOnly  only keep rd* surfaces
 * @returns {Array<Float32Array>} 9 floats per triangle (3 verts, x/y/z)
 */
function loadTriangles(mapBin, roadOnly) {
  const { header, payload } = mapBin;
  const tris = [];
  for (const rec of header.surfaces) {
    if (roadOnly && !/^rd/.test(rec.name)) continue;
    const vcount = rec.vcount;
    const pos = new Float32Array(vcount * 3);
    for (let i = 0; i < vcount * 3; i++) pos[i] = payload.readFloatLE(rec.pos + i * 4);
    const idx = new Uint32Array(rec.icount);
    for (let i = 0; i < rec.icount; i++) idx[i] = payload.readUInt32LE(rec.idx + i * 4);
    const keep = [];
    for (let t = 0; t < idx.length; t += 3) {
      const a = idx[t] * 3, b = idx[t + 1] * 3, c = idx[t + 2] * 3;
      const ax = pos[a], ay = pos[a + 1], az = pos[a + 2];
      const bx = pos[b], by = pos[b + 1], bz = pos[b + 2];
      const cx = pos[c], cy = pos[c + 1], cz = pos[c + 2];
      const ux = bx - ax, uy = by - ay, uz = bz - az;
      const vx = cx - ax, vy = cy - ay, vz = cz - az;
      const nx = uy * vz - uz * vy, ny = uz * vx - ux * vz, nz = ux * vy - uy * vx;
      const l = Math.hypot(nx, ny, nz);
      if (l < 1e-9 || Math.abs(ny / l) < 0.9) continue; // walls and props
      keep.push(ax, ay, az, bx, by, bz, cx, cy, cz);
    }
    if (keep.length) tris.push(new Float32Array(keep));
  }
  return tris;
}

/** Squared distance from point p to triangle (a, b, c) in XZ, plus the closest point. */
function closestOnTriangle(p, a, b, c, out) {
  const ax = a[0], az = a[2], bx = b[0], bz = b[2], cx = c[0], cz = c[2];
  const px = p[0], pz = p[2];
  const abx = bx - ax, abz = bz - az;
  const acx = cx - ax, acz = cz - az;
  const apx = px - ax, apz = pz - az;
  const d1 = abx * apx + abz * apz;
  const d2 = acx * apx + acz * apz;
  if (d1 <= 0 && d2 <= 0) { out[0] = ax; out[2] = az; return (px - ax) ** 2 + (pz - az) ** 2; }
  const bpx = px - bx, bpz = pz - bz;
  const d3 = abx * bpx + abz * bpz;
  const d4 = acx * bpx + acz * bpz;
  if (d3 >= 0 && d4 <= d3) { out[0] = bx; out[2] = bz; return (px - bx) ** 2 + (pz - bz) ** 2; }
  const vc = d1 * d4 - d3 * d2;
  if (vc <= 0 && d1 >= 0 && d3 <= 0) {
    const v = d1 / (d1 - d3);
    out[0] = ax + abx * v; out[2] = az + abz * v;
    return (px - out[0]) ** 2 + (pz - out[2]) ** 2;
  }
  const cpx = px - cx, cpz = pz - cz;
  const d5 = abx * cpx + abz * cpz;
  const d6 = acx * cpx + acz * cpz;
  if (d6 >= 0 && d5 <= d6) { out[0] = cx; out[2] = cz; return (px - cx) ** 2 + (pz - cz) ** 2; }
  const vb = d5 * d2 - d1 * d6;
  if (vb <= 0 && d2 >= 0 && d6 <= 0) {
    const w = d2 / (d2 - d6);
    out[0] = ax + acx * w; out[2] = az + acz * w;
    return (px - out[0]) ** 2 + (pz - out[2]) ** 2;
  }
  const va = d3 * d6 - d5 * d4;
  if (va <= 0 && d4 - d3 >= 0 && d5 - d6 >= 0) {
    const w = (d4 - d3) / (d4 - d3 + (d5 - d6));
    out[0] = bx + (cx - bx) * w; out[2] = bz + (cz - bz) * w;
    return (px - out[0]) ** 2 + (pz - out[2]) ** 2;
  }
  const denom = 1 / (va + vb + vc);
  const v = vb * denom, w = vc * denom;
  out[0] = ax + abx * v + acx * w;
  out[2] = az + abz * v + acz * w;
  return (px - out[0]) ** 2 + (pz - out[2]) ** 2;
}

const _hit = [0, 0, 0];

/**
 * Closest point of the given triangles to p.
 * @returns {{point:number[]|null, dist:number}}
 */
function nearestOn(tris, p) {
  let bestD = Infinity;
  let best = null;
  for (const arr of tris) {
    for (let i = 0; i < arr.length; i += 9) {
      const a = [arr[i], arr[i + 1], arr[i + 2]];
      const b = [arr[i + 3], arr[i + 4], arr[i + 5]];
      const c = [arr[i + 6], arr[i + 7], arr[i + 8]];
      const d2 = closestOnTriangle(p, a, b, c, _hit);
      if (d2 < bestD) {
        bestD = d2;
        best = [_hit[0], (arr[i + 1] + arr[i + 4] + arr[i + 7]) / 3, _hit[2]];
      }
    }
  }
  return { point: best, dist: Math.sqrt(bestD) };
}

/**
 * Local road axis at p: the principal direction of the ground around it.
 * @returns {{dir:[number,number], n:number}|null}
 */
function localAxis(tris, p, radius) {
  let n = 0, cx = 0, cz = 0, xx = 0, xz = 0, zz = 0;
  const r2 = radius * radius;
  for (const arr of tris) {
    for (let i = 0; i < arr.length; i += 9) {
      const tx = (arr[i] + arr[i + 3] + arr[i + 6]) / 3;
      const tz = (arr[i + 2] + arr[i + 5] + arr[i + 8]) / 3;
      const dx = tx - p[0], dz = tz - p[2];
      if (dx * dx + dz * dz > r2) continue;
      n++; cx += dx; cz += dz;
      xx += dx * dx; xz += dx * dz; zz += dz * dz;
    }
  }
  if (n < 6) return null;
  cx /= n; cz /= n;
  const mxx = xx / n - cx * cx, mxz = xz / n - cx * cz, mzz = zz / n - cz * cz;
  const theta = 0.5 * Math.atan2(2 * mxz, mxx - mzz);
  return { dir: [Math.cos(theta), Math.sin(theta)], n };
}

/**
 * Follow the surface in a given direction and return the direction of the
 * travelled path. Used to refine a rough direction (route walk, waypoint or
 * camera path) into the exact heading of the road at that spot.
 */
function walkAlongRoad(tris, p, dir, maxSteps = 16, step = 2.0) {
  let cx = p[0], cz = p[2];
  let moved = 0;
  for (let i = 0; i < maxSteps; i++) {
    const probe = [cx + dir[0] * step, p[1], cz + dir[1] * step];
    const hit = nearestOn(tris, probe);
    if (!hit.point || hit.dist > 7.0) break;
    const d = Math.hypot(hit.point[0] - cx, hit.point[2] - cz);
    if (d < 0.2) break;
    cx = hit.point[0];
    cz = hit.point[2];
    moved += d;
  }
  if (moved < 1.0) return null;
  return norm2(cx - p[0], cz - p[2]);
}

// ---------------------------------------------------------------- helpers

const norm2 = (x, z) => { const l = Math.hypot(x, z) || 1; return [x / l, z / l]; };
const dot2 = (a, b) => a[0] * b[0] + a[1] * b[1];
/** Godot yaw for a heading vector (x, z): the car's forward is -Z rotated by yaw. */
const yawOf = (d) => Math.atan2(-d[0], -d[1]);
const deg = (d) => (Math.acos(Math.max(-1, Math.min(1, d))) * 180) / Math.PI;
const fmt = (v, n = 2) => Number(v).toFixed(n);

/**
 * Road occupancy grid, used to walk the route from the start line to the
 * finish line and read the driving direction off the first step.
 */
function buildRoadGrid(tris, cell = 8) {
  const cells = new Map();
  const mark = (x, z) => {
    const cx = Math.floor(x / cell);
    const cz = Math.floor(z / cell);
    const key = cx + ':' + cz;
    if (!cells.has(key)) cells.set(key, { cx, cz, x: (cx + 0.5) * cell, z: (cz + 0.5) * cell });
  };
  for (const arr of tris) {
    for (let i = 0; i < arr.length; i += 9) {
      // Mark the vertices as well as the centroid so narrow roads do not leave
      // holes in the grid.
      mark(arr[i], arr[i + 2]);
      mark(arr[i + 3], arr[i + 5]);
      mark(arr[i + 6], arr[i + 8]);
      mark((arr[i] + arr[i + 3] + arr[i + 6]) / 3, (arr[i + 2] + arr[i + 5] + arr[i + 8]) / 3);
    }
  }
  return { cells, cell };
}

/** BFS over the road grid; returns the cell path or null. */
function roadPath(grid, from, to) {
  const key = (cx, cz) => cx + ':' + cz;
  const start = grid.cells.get(key(Math.floor(from[0] / grid.cell), Math.floor(from[2] / grid.cell)));
  const goal = grid.cells.get(key(Math.floor(to[0] / grid.cell), Math.floor(to[2] / grid.cell)));
  if (!start || !goal) return null;
  const prev = new Map();
  const queue = [start];
  const seen = new Set([key(start.cx, start.cz)]);
  const nbrs = [[1, 0], [-1, 0], [0, 1], [0, -1], [1, 1], [1, -1], [-1, 1], [-1, -1]];
  let head = 0;
  while (head < queue.length) {
    const cur = queue[head++];
    if (cur === goal) break;
    for (const [dx, dz] of nbrs) {
      const nk = key(cur.cx + dx, cur.cz + dz);
      if (seen.has(nk)) continue;
      const n = grid.cells.get(nk);
      if (!n) continue;
      seen.add(nk);
      prev.set(nk, cur);
      queue.push(n);
    }
  }
  if (!prev.has(key(goal.cx, goal.cz)) && goal !== start) return null;
  const path = [goal];
  let cur = goal;
  while (cur !== start) {
    cur = prev.get(key(cur.cx, cur.cz));
    if (!cur) return null;
    path.push(cur);
  }
  path.reverse();
  return path;
}

// ---------------------------------------------------------------- main

const out = {};
const report = [];

for (const track of TRACKS) {
  const route = findRoute(track);
  const mapBin = loadMapBin(track);
  const road = mapBin ? loadTriangles(mapBin, true) : [];
  const ground = mapBin ? loadTriangles(mapBin, false) : [];
  const row = { track };

  /**
   * Snap a position onto the drivable surface: the road first, the ground as a
   * fallback (the skidpad start slot sits beside the paved pad).
   */
  const snap = (p) => {
    const nr = nearestOn(road, p);
    if (nr.point && nr.dist <= 3.0) return { point: nr.point, dist: nr.dist, set: road };
    const ng = nearestOn(ground, p);
    if (ng.point && ng.dist <= 3.0) return { point: ng.point, dist: ng.dist, set: ground };
    return { point: nr.point || ng.point, dist: nr.dist, set: nr.point ? road : ground };
  };

  if (route.start) {
    const s = toGodot(route.start.pos);
    const e = toGodot(route.end.pos);
    const c1g = toGodot(route.start.c1);
    const axisC1 = norm2(c1g[0], c1g[2]);
    const near = snap(s);
    const axis = near.point ? localAxis(near.set, near.point, 14) : null;

    // The driving direction is the direction the route leaves the start line
    // in. The trigger basis only fixes the line's axis, not its sign, so the
    // sign comes from the route: walk the road from the start line to the
    // finish line and use the first step as a sector, then refine it with the
    // local road axis (the grid walk alone is only accurate to ~30 degrees).
    const toEnd = norm2(e[0] - s[0], e[2] - s[2]);
    let heading = axisC1;
    let basis = 'c1';
    let alignDeg = 180;
    let routeDot = 0;
    if (axis) {
      const roadDir = norm2(axis.dir[0], axis.dir[1]);
      alignDeg = deg(Math.abs(dot2(roadDir, axisC1)));
    }

    // 1) rough sector
    let rough = null;
    let roughSrc = '';
    if (road.length) {
      const grid = buildRoadGrid(road, 8);
      const path = roadPath(grid, s, e);
      if (path && path.length > 1) {
        let tx = path[0].x, tz = path[0].z;
        for (let i = 1; i < path.length; i++) {
          tx = path[i].x; tz = path[i].z;
          if (Math.hypot(tx - s[0], tz - s[2]) > 16) break;
        }
        const d = Math.hypot(tx - s[0], tz - s[2]);
        if (d > 2) {
          rough = norm2(tx - s[0], tz - s[2]);
          roughSrc = 'route-walk';
        }
      }
    }
    if (!rough && route.waypoints && route.waypoints.length) {
      // A labelled scenario lists the route waypoints: the first one after the
      // start shows which way the route leaves the start line.
      const wp = toGodot(route.waypoints[0].pos);
      const d = Math.hypot(wp[0] - s[0], wp[2] - s[2]);
      if (d > 2) {
        rough = norm2(wp[0] - s[0], wp[2] - s[2]);
        roughSrc = 'waypoint';
      }
    }
    if (!rough) {
      rough = toEnd;
      roughSrc = 'chord';
    }

    // 2) refine the sector by following the road surface
    const refineSet = near.set && near.set.length ? near.set : road;
    const refined = refineSet.length ? walkAlongRoad(refineSet, near.point || s, rough) : null;
    if (refined) {
      heading = refined;
      basis = roughSrc;
    } else {
      heading = rough;
      basis = roughSrc + '-raw';
    }
    routeDot = dot2(heading, toEnd);

    row.source = route.source;
    row.spawn = near.point ? near.point.map((v) => +v.toFixed(2)) : s.map((v) => +v.toFixed(2));
    row.start = s.map((v) => +v.toFixed(2));
    row.finish = e.map((v) => +v.toFixed(2));
    row.yaw = +yawOf(heading).toFixed(4);
    row.roadDist = +near.dist.toFixed(2);
    row.headingBasis = basis;
    row.routeDot = +routeDot.toFixed(3);
    row.lineLength = +Math.hypot(
      route.start.segB[0] - route.start.segA[0],
      route.start.segB[1] - route.start.segA[1],
      route.start.segB[2] - route.start.segA[2]
    ).toFixed(2);
    row.routeLen = +Math.hypot(e[0] - s[0], e[2] - s[2]).toFixed(1);
    row.alignDeg = +alignDeg.toFixed(1);
    out[track] = row;

    report.push(
      `${track.padEnd(11)} ${String(route.source).padEnd(21)} ` +
      `spawn=(${fmt(row.spawn[0])}, ${fmt(row.spawn[1])}, ${fmt(row.spawn[2])}) road±${fmt(near.dist)}m ` +
      `yaw=${fmt(row.yaw, 3)} via ${basis} (c1/road ${fmt(alignDeg, 0)}° route·${fmt(routeDot, 2)}) ` +
      `finish=(${fmt(e[0])}, ${fmt(e[1])}, ${fmt(e[2])}) route=${fmt(row.routeLen, 0)}m`
    );
  } else {
    // No route file (Monaco 1-5): anchor on the cinematic camera path, which
    // follows the racing line, and snap it onto the road surface.
    const cams = parseCameras(path.join(NFS5_TRACK_DIR, `${track}_cameras.scn`)).map((c) => toGodot(c.pos));
    row.source = 'camera_path';
    // The camera path follows the route, so the first camera that sits over
    // the road marks the start/finish area of the lap.
    let best = null;
    for (let i = 0; i < cams.length; i++) {
      const near = snap(cams[i]);
      if (!near.point) continue;
      if (!best) best = { i, near, cam: cams[i] };
      if (near.dist <= 3.0) { best = { i, near, cam: cams[i] }; break; }
      if (!best || near.dist < best.near.dist) best = { i, near, cam: cams[i] };
    }
    if (best) {
      const prev = cams[Math.max(0, best.i - 1)];
      const next = cams[Math.min(cams.length - 1, best.i + 1)];
      const pathDir = norm2(next[0] - prev[0], next[2] - prev[2]);
      const axis = localAxis(best.near.set, best.near.point, 14);
      let heading = pathDir;
      let basis = 'camera';
      if (axis) {
        const roadDir = norm2(axis.dir[0], axis.dir[1]);
        heading = dot2(roadDir, pathDir) >= 0 ? roadDir : [-roadDir[0], -roadDir[1]];
        basis = 'road+camera';
      }
      row.spawn = best.near.point.map((v) => +v.toFixed(2));
      row.start = best.cam.map((v) => +v.toFixed(2));
      row.finish = null;
      row.yaw = +yawOf(heading).toFixed(4);
      row.roadDist = +best.near.dist.toFixed(2);
      row.headingBasis = basis;
      row.cameraIndex = best.i;
      out[track] = row;
      report.push(`${track.padEnd(11)} NO ROUTE FILE          ` +
        `spawn=(${fmt(row.spawn[0])}, ${fmt(row.spawn[1])}, ${fmt(row.spawn[2])}) road±${fmt(best.near.dist)}m ` +
        `yaw=${fmt(row.yaw, 3)} via ${basis} (cam#${best.i}/${cams.length})`);
    } else {
      report.push(`${track.padEnd(11)} NO ROUTE FILE, no usable camera`);
    }
  }
}

console.log(report.join('\n'));
console.log('');

if (process.argv.includes('--json')) {
  const file = path.join(ROOT, 'generated', 'routes.json');
  fs.writeFileSync(file, JSON.stringify(out, null, 2));
  console.log('wrote', file);
}
