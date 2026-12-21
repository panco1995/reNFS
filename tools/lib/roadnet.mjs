// Shared road-network geometry for the reNFS asset tools.
//
// Two tools need the same thing:
//   * extract_minimap.mjs  — rasterise the road, thin it, trace it into chains
//   * build_track.mjs      — the same, plus a Dijkstra route and a cross-section
//
// Keeping the algorithms here means the minimap and the track data can never
// drift apart: they are literally the same rasteriser.
//
// Coordinate frame: the map is stored in Godot space (Y up, X/Z the ground
// plane). The road sheets are the surfaces whose material name starts with
// "rd"; a few tracks drive on other sheets, so callers can widen the filter.
import fs from 'node:fs';
import path from 'node:path';

export const ROOT = path.resolve(import.meta.dirname, '..', '..');

export const CELL = 2.0;           // raster cell size (m)
export const MAX_HALF_WIDTH = 22;  // cap: a junction scan would otherwise measure
                                   // the crossing road instead of this one
export const MIN_CELLS = 10;       // components smaller than this are noise

/** Read a generated/<id>.map.bin into { header, payload }. */
export function loadMapBin(id) {
  const file = path.join(ROOT, 'generated', id + '.map.bin');
  if (!fs.existsSync(file)) return null;
  const buf = fs.readFileSync(file);
  const headerLen = buf.readUInt32LE(8);
  const payloadOffset = buf.readUInt32LE(12);
  const header = JSON.parse(buf.subarray(16, 16 + headerLen).toString('utf8'));
  return { header, payload: buf.subarray(payloadOffset) };
}

/**
 * Nearly horizontal triangles of the selected surfaces.
 * @param {object} [opts]  { uv: true } also carries the per-vertex UVs
 * @returns {Array<{a:number[], b:number[], c:number[], mat:string}>}
 */
export function loadTriangles(mapBin, nameFilter, opts = {}) {
  const { header, payload } = mapBin;
  const tris = [];
  for (const rec of header.surfaces) {
    if (!nameFilter(rec.name)) continue;
    const idx = new Uint32Array(rec.icount);
    for (let i = 0; i < rec.icount; i++) idx[i] = payload.readUInt32LE(rec.idx + i * 4);
    for (let t = 0; t + 2 < idx.length; t += 3) {
      const p = (i) => [
        payload.readFloatLE(rec.pos + i * 12),
        payload.readFloatLE(rec.pos + i * 12 + 4),
        payload.readFloatLE(rec.pos + i * 12 + 8),
      ];
      const a = p(idx[t]), b = p(idx[t + 1]), c = p(idx[t + 2]);
      const ux = b[0] - a[0], uy = b[1] - a[1], uz = b[2] - a[2];
      const vx = c[0] - a[0], vy = c[1] - a[1], vz = c[2] - a[2];
      const nx = uy * vz - uz * vy, ny = uz * vx - ux * vz, nz = ux * vy - uy * vx;
      const l = Math.hypot(nx, ny, nz);
      if (l < 1e-9 || Math.abs(ny / l) < 0.85) continue; // walls, props
      const tri = { a, b, c, mat: rec.name };
      if (opts.uv) {
        const uv = (i) => [
          payload.readFloatLE(rec.uv + i * 8),
          payload.readFloatLE(rec.uv + i * 8 + 4),
        ];
        const ua = uv(idx[t]), ub = uv(idx[t + 1]), uc = uv(idx[t + 2]);
        tri.ua = ua; tri.ub = ub; tri.uc = uc;
      }
      tris.push(tri);
    }
  }
  return tris;
}

/**
 * Rasterise triangles into a binary grid (scanline fill per triangle).
 */
export function rasterise(tris) {
  let minX = Infinity, maxX = -Infinity, minZ = Infinity, maxZ = -Infinity;
  for (const t of tris) {
    for (const v of [t.a, t.b, t.c]) {
      if (v[0] < minX) minX = v[0];
      if (v[0] > maxX) maxX = v[0];
      if (v[2] < minZ) minZ = v[2];
      if (v[2] > maxZ) maxZ = v[2];
    }
  }
  const pad = CELL * 2;
  minX -= pad; minZ -= pad; maxX += pad; maxZ += pad;
  const W = Math.ceil((maxX - minX) / CELL);
  const H = Math.ceil((maxZ - minZ) / CELL);
  const grid = new Uint8Array(W * H);

  for (const { a, b, c } of tris) {
    const y0 = Math.max(0, Math.floor((Math.min(a[2], b[2], c[2]) - minZ) / CELL));
    const y1 = Math.min(H - 1, Math.ceil((Math.max(a[2], b[2], c[2]) - minZ) / CELL));
    for (let y = y0; y <= y1; y++) {
      const zc = minZ + (y + 0.5) * CELL;
      const xs = [];
      const edges = [[a, b], [b, c], [c, a]];
      for (const [p, q] of edges) {
        const z1 = p[2], z2 = q[2];
        if ((zc >= z1 && zc < z2) || (zc >= z2 && zc < z1)) {
          const t = (zc - z1) / (z2 - z1);
          xs.push(p[0] + (q[0] - p[0]) * t);
        }
      }
      if (xs.length < 2) continue;
      const x0 = Math.max(0, Math.floor((Math.min(...xs) - minX) / CELL));
      const x1 = Math.min(W - 1, Math.ceil((Math.max(...xs) - minX) / CELL));
      const row = y * W;
      for (let x = x0; x <= x1; x++) grid[row + x] = 1;
    }
  }
  return { grid, W, H, minX, minZ };
}

/** Drop tiny connected components (isolated patches, kerb triangles). */
export function prune(grid, W, H, minCells = MIN_CELLS) {
  const seen = new Uint8Array(W * H);
  const stack = new Int32Array(W * H);
  const keep = new Uint8Array(W * H);
  for (let i = 0; i < W * H; i++) {
    if (!grid[i] || seen[i]) continue;
    let sp = 0;
    stack[sp++] = i;
    seen[i] = 1;
    const comp = [];
    while (sp > 0) {
      const p = stack[--sp];
      comp.push(p);
      const x = p % W, y = (p / W) | 0;
      for (let dy = -1; dy <= 1; dy++) {
        for (let dx = -1; dx <= 1; dx++) {
          if (!dx && !dy) continue;
          const nx = x + dx, ny = y + dy;
          if (nx < 0 || ny < 0 || nx >= W || ny >= H) continue;
          const q = ny * W + nx;
          if (grid[q] && !seen[q]) { seen[q] = 1; stack[sp++] = q; }
        }
      }
    }
    if (comp.length >= minCells) for (const p of comp) keep[p] = 1;
  }
  grid.set(keep);
}

/**
 * Zhang-Suen thinning: strip border pixels until the shape is one cell wide.
 * The result is the medial axis of the road area, i.e. its centerline.
 */
export function thin(src, W, H) {
  const PW = W + 2;
  const g = new Uint8Array(PW * (H + 2));
  for (let y = 0; y < H; y++) {
    for (let x = 0; x < W; x++) {
      if (src[y * W + x]) g[(y + 1) * PW + (x + 1)] = 1;
    }
  }
  const rem = [];
  let changed = true;
  while (changed) {
    changed = false;
    for (let step = 0; step < 2; step++) {
      rem.length = 0;
      for (let y = 1; y < H; y++) {
        const row = (y + 1) * PW;
        for (let x = 1; x < W; x++) {
          const i = row + x + 1;
          if (!g[i]) continue;
          const p2 = g[i - PW], p3 = g[i - PW + 1], p4 = g[i + 1],
            p5 = g[i + PW + 1], p6 = g[i + PW], p7 = g[i + PW - 1],
            p8 = g[i - 1], p9 = g[i - PW - 1];
          const b = p2 + p3 + p4 + p5 + p6 + p7 + p8 + p9;
          if (b < 2 || b > 6) continue;
          let a = 0;
          if (!p2 && p3) a++;
          if (!p3 && p4) a++;
          if (!p4 && p5) a++;
          if (!p5 && p6) a++;
          if (!p6 && p7) a++;
          if (!p7 && p8) a++;
          if (!p8 && p9) a++;
          if (!p9 && p2) a++;
          if (a !== 1) continue;
          if (step === 0) {
            if (p2 * p4 * p6 !== 0 || p4 * p6 * p8 !== 0) continue;
          } else {
            if (p2 * p4 * p8 !== 0 || p2 * p6 * p8 !== 0) continue;
          }
          rem.push(i);
        }
      }
      for (const p of rem) g[p] = 0;
      if (rem.length) changed = true;
    }
  }
  const out = new Uint8Array(W * H);
  for (let y = 0; y < H; y++) {
    for (let x = 0; x < W; x++) out[y * W + x] = g[(y + 1) * PW + (x + 1)];
  }
  return out;
}

/**
 * Trace the skeleton into chains of pixels: one chain per link between two
 * nodes (a node is a pixel with more or fewer than two neighbours).
 */
export function traceChains(skel, W, H) {
  const at = (x, y) => (x < 0 || y < 0 || x >= W || y >= H) ? 0 : skel[y * W + x];
  const nbrs = (x, y) => {
    const out = [];
    for (let dy = -1; dy <= 1; dy++) {
      for (let dx = -1; dx <= 1; dx++) {
        if (!dx && !dy) continue;
        if (at(x + dx, y + dy)) out.push([x + dx, y + dy]);
      }
    }
    return out;
  };
  const edgeKey = (a, b) => (a[0] < b[0] || (a[0] === b[0] && a[1] < b[1]))
    ? a[0] + ',' + a[1] + '|' + b[0] + ',' + b[1]
    : b[0] + ',' + b[1] + '|' + a[0] + ',' + a[1];

  const chains = [];
  const visited = new Set();

  const walk = (from, nb) => {
    const path = [from, nb];
    visited.add(edgeKey(from, nb));
    let prev = from;
    let cur = nb;
    for (let guard = 0; guard < 1000000; guard++) {
      const n = nbrs(cur[0], cur[1]);
      if (n.length !== 2) break;
      const next = n[0][0] === prev[0] && n[0][1] === prev[1] ? n[1] : n[0];
      const key = edgeKey(cur, next);
      if (visited.has(key)) break;
      visited.add(key);
      path.push(next);
      prev = cur;
      cur = next;
    }
    return path;
  };

  const nodes = [];
  for (let y = 1; y < H - 1; y++) {
    for (let x = 1; x < W - 1; x++) {
      if (!skel[y * W + x]) continue;
      if (nbrs(x, y).length !== 2) nodes.push([x, y]);
    }
  }

  for (const node of nodes) {
    for (const nb of nbrs(node[0], node[1])) {
      const key = edgeKey(node, nb);
      if (visited.has(key)) continue;
      chains.push(walk(node, nb));
    }
  }

  // A plain ring (no dead end, no fork) has no node at all.
  for (let y = 1; y < H - 1; y++) {
    for (let x = 1; x < W - 1; x++) {
      if (!skel[y * W + x]) continue;
      const n = nbrs(x, y);
      if (n.length !== 2) continue;
      const key = edgeKey([x, y], n[0]);
      if (visited.has(key)) continue;
      chains.push(walk([x, y], n[0]));
      break;
    }
  }
  return chains;
}

/**
 * Merge chains that meet at the same pixel, so the network stays connected.
 */
export function mergeChains(chains) {
  const key = (p) => p[0] + ',' + p[1];
  let changed = true;
  while (changed) {
    changed = false;
    const ends = new Map();
    const add = (k, entry) => {
      if (!ends.has(k)) ends.set(k, []);
      ends.get(k).push(entry);
    };
    for (let i = 0; i < chains.length; i++) {
      const c = chains[i];
      if (!c || c.length < 2) continue;
      add(key(c[0]), { ci: i, side: 0 });
      add(key(c[c.length - 1]), { ci: i, side: 1 });
    }
    for (const list of ends.values()) {
      if (list.length < 2) continue;
      const a = list[0], b = list[1];
      if (a.ci === b.ci) continue;
      const ca = chains[a.ci], cb = chains[b.ci];
      let merged;
      if (a.side === 0 && b.side === 0) {
        merged = ca.concat([cb[0]], cb.slice(1));
      } else if (a.side === 1 && b.side === 1) {
        merged = ca.concat(cb.slice(0, -1).reverse());
      } else if (a.side === 1) {
        merged = ca.concat(cb.slice(1));
      } else {
        merged = cb.concat(ca.slice(1));
      }
      chains[a.ci] = merged;
      chains[b.ci] = null;
      changed = true;
      break;
    }
  }
  return chains.filter((c) => c && c.length >= 2);
}

/** Half width of the road at a world point, measured across the road. */
export function halfWidthAt(grid, W, H, minX, minZ, x, z, tx, tz) {
  const nx = -tz, nz = tx;
  const cell = (px, pz) => {
    const gx = Math.floor((px - minX) / CELL), gy = Math.floor((pz - minZ) / CELL);
    if (gx < 0 || gy < 0 || gx >= W || gy >= H) return 0;
    return grid[gy * W + gx];
  };
  let left = 0;
  for (let d = CELL; d <= MAX_HALF_WIDTH * 2; d += CELL) {
    if (!cell(x - nx * d, z - nz * d)) break;
    left = d;
  }
  let right = 0;
  for (let d = CELL; d <= MAX_HALF_WIDTH * 2; d += CELL) {
    if (!cell(x + nx * d, z + nz * d)) break;
    right = d;
  }
  const hw = (left + right) / 2;
  return Math.max(1.5, Math.min(MAX_HALF_WIDTH, hw));
}

/** Resample a polyline to a fixed spacing. */
export function resample(pts, spacing) {
  if (pts.length < 2) return pts.slice();
  const out = [pts[0]];
  let acc = 0;
  for (let i = 1; i < pts.length; i++) {
    const a = pts[i - 1], b = pts[i];
    const seg = Math.hypot(b[0] - a[0], b[1] - a[1]);
    if (seg < 1e-9) continue;
    let pos = 0;
    while (acc + (seg - pos) >= spacing) {
      pos += spacing - acc;
      const f = pos / seg;
      out.push([a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f]);
      acc = 0;
    }
    acc += seg - pos;
  }
  const last = pts[pts.length - 1];
  const tail = out[out.length - 1];
  if (Math.hypot(last[0] - tail[0], last[1] - tail[1]) > spacing * 0.35) out.push([last[0], last[1]]);
  return out;
}

/** Chaikin corner cutting: smooths the staircase of the raster walk. */
export function chaikin(pts, iterations) {
  let cur = pts;
  for (let it = 0; it < iterations; it++) {
    if (cur.length < 3) break;
    const out = [cur[0]];
    for (let i = 0; i < cur.length - 1; i++) {
      const a = cur[i], b = cur[i + 1];
      out.push([a[0] * 0.75 + b[0] * 0.25, a[1] * 0.75 + b[1] * 0.25]);
      out.push([a[0] * 0.25 + b[0] * 0.75, a[1] * 0.25 + b[1] * 0.75]);
    }
    out.push(cur[cur.length - 1]);
    cur = out;
  }
  return cur;
}

/** Count connected components (8-neighbour) of a grid, with their sizes. */
export function components(grid, W, H) {
  const seen = new Uint8Array(W * H);
  const sizes = [];
  const stack = new Int32Array(W * H);
  for (let i = 0; i < W * H; i++) {
    if (!grid[i] || seen[i]) continue;
    let sp = 0;
    stack[sp++] = i;
    seen[i] = 1;
    let n = 0;
    while (sp > 0) {
      const p = stack[--sp];
      n++;
      const x = p % W, y = (p / W) | 0;
      for (let dy = -1; dy <= 1; dy++) {
        for (let dx = -1; dx <= 1; dx++) {
          if (!dx && !dy) continue;
          const nx = x + dx, ny = y + dy;
          if (nx < 0 || ny < 0 || nx >= W || ny >= H) continue;
          const q = ny * W + nx;
          if (grid[q] && !seen[q]) { seen[q] = 1; stack[sp++] = q; }
        }
      }
    }
    sizes.push(n);
  }
  sizes.sort((a, b) => b - a);
  return sizes;
}

// ---------------------------------------------------------------- route search

/**
 * Dijkstra over the skeleton graph: the road centerline as a shortest path.
 *
 * The skeleton is the medial axis of the road, so the shortest path along it
 * is the route a driver would take — and it never leaves the road, unlike a
 * plain grid walk.
 *
 * @param {Uint8Array} skel  skeleton pixels
 * @param {number} fromX fromX  start pixel
 * @param {number} toX toX  goal pixel
 * @returns {Array<[number,number]>|null} pixel path
 */
export function skeletonRoute(skel, W, H, fromX, fromY, toX, toY) {
  const idx = (x, y) => y * W + x;
  const N = W * H;
  const dist = new Float64Array(N).fill(Infinity);
  const prev = new Int32Array(N).fill(-1);
  const start = idx(fromX, fromY), goal = idx(toX, toY);
  // Bucketed priority queue: the edge weights are only CELL or CELL*sqrt(2),
  // so a simple bucket queue beats a binary heap here.
  const buckets = new Map();
  dist[start] = 0;
  buckets.set(0, [start]);
  const done = new Uint8Array(N);
  let found = false;
  for (;;) {
    let bestKey = Infinity;
    for (const k of buckets.keys()) if (k < bestKey) bestKey = k;
    if (!isFinite(bestKey)) break;
    const bucket = buckets.get(bestKey);
    buckets.delete(bestKey);
    for (const node of bucket) {
      if (done[node]) continue;
      done[node] = 1;
      if (node === goal) { found = true; break; }
      const x = node % W, y = (node / W) | 0;
      for (let dy = -1; dy <= 1; dy++) {
        for (let dx = -1; dx <= 1; dx++) {
          if (!dx && !dy) continue;
          const nx = x + dx, ny = y + dy;
          if (nx < 0 || ny < 0 || nx >= W || ny >= H) continue;
          const q = idx(nx, ny);
          if (!skel[q] || done[q]) continue;
          const w = dx && dy ? CELL * Math.SQRT2 : CELL;
          const nd = bestKey + w;
          if (nd < dist[q]) {
            dist[q] = nd;
            prev[q] = node;
            const b = buckets.get(nd) || [];
            b.push(q);
            buckets.set(nd, b);
          }
        }
      }
    }
    if (found) break;
  }
  if (!found && start !== goal) return null;
  const path = [];
  let cur = goal;
  while (cur !== -1) {
    path.push([cur % W, (cur / W) | 0]);
    if (cur === start) break;
    cur = prev[cur];
  }
  path.reverse();
  return path;
}

/** Nearest skeleton pixel to a world position. */
export function nearestSkeletonPixel(skel, W, H, minX, minZ, wx, wz) {
  let best = -1, bestD = Infinity;
  for (let y = 0; y < H; y++) {
    for (let x = 0; x < W; x++) {
      if (!skel[y * W + x]) continue;
      const px = minX + (x + 0.5) * CELL, pz = minZ + (y + 0.5) * CELL;
      const d = (px - wx) * (px - wx) + (pz - wz) * (pz - wz);
      if (d < bestD) { bestD = d; best = y * W + x; }
    }
  }
  return best;
}
