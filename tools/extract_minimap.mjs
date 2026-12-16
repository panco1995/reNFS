// Extract the road centerline of every track for the in-game minimap.
//
// Usage: node tools/extract_minimap.mjs [trackId ...]
//        node tools/extract_minimap.mjs --preview autobahn   (also writes a PNG)
//
// Output: generated/minimap/<track>.json
//   { "track": id, "chains": [ { "pts": [[x, z, halfWidth], ...] }, ... ] }
//
// How it works:
//   1. the road surfaces of the map are rasterised into a binary grid (2 m cells)
//   2. the grid is thinned to a one-cell-wide skeleton (Zhang-Suen), which is
//      the medial axis of the road area = the road centerline
//   3. the skeleton is traced into chains (a chain ends at a dead end or a fork)
//   4. every chain is smoothed and measured: the half width comes from a
//      perpendicular scan through the raster
//
// The result is a vector description of the road network: the minimap draws it
// as a ribbon (light road on a dark panel), so it stays sharp at any zoom and
// costs a few kilobytes per track instead of a texture.
import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';

const ROOT = path.resolve(import.meta.dirname, '..');
const OUT_DIR = path.join(ROOT, 'generated', 'minimap');

const CELL = 2.0;          // raster cell size (m)
const STEP = 4.0;          // output spacing along the centerline (m)
const MIN_CELLS = 10;      // components smaller than this are noise
const MAX_HALF_WIDTH = 22; // cap: a junction scan would otherwise measure the
                           // crossing road instead of this one

const args = process.argv.slice(2);
const preview = args.includes('--preview');
const tracks = args.filter((a) => !a.startsWith('--'));
const ALL = ['autobahn', 'alps', 'canyon', 'castle', 'coastal', 'farmland',
  'foothills', 'forest', 'industrial', 'monaco1', 'monaco2', 'monaco3',
  'monaco4', 'monaco5', 'skidpad'];
const list = tracks.length ? tracks : ALL;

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

/** Nearly horizontal triangles of the given surfaces. */
function loadTriangles(mapBin, nameFilter) {
  const { header, payload } = mapBin;
  const tris = [];
  for (const rec of header.surfaces) {
    if (!nameFilter(rec.name)) continue;
    const idx = [];
    for (let i = 0; i < rec.icount; i++) idx.push(payload.readUInt32LE(rec.idx + i * 4));
    const p = (i) => [payload.readFloatLE(rec.pos + i * 12), payload.readFloatLE(rec.pos + i * 12 + 4), payload.readFloatLE(rec.pos + i * 12 + 8)];
    for (let t = 0; t < idx.length; t += 3) {
      const a = p(idx[t]), b = p(idx[t + 1]), c = p(idx[t + 2]);
      const ux = b[0] - a[0], uy = b[1] - a[1], uz = b[2] - a[2];
      const vx = c[0] - a[0], vy = c[1] - a[1], vz = c[2] - a[2];
      const nx = uy * vz - uz * vy, ny = uz * vx - ux * vz, nz = ux * vy - uy * vx;
      const l = Math.hypot(nx, ny, nz);
      if (l < 1e-9 || Math.abs(ny / l) < 0.85) continue; // walls, props
      tris.push([a, b, c]);
    }
  }
  return tris;
}

// ---------------------------------------------------------------- raster

/**
 * Rasterise triangles into a binary grid (scanline fill per triangle).
 */
function rasterise(tris) {
  let minX = Infinity, maxX = -Infinity, minZ = Infinity, maxZ = -Infinity;
  for (const t of tris) {
    for (const v of t) {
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

  for (const [a, b, c] of tris) {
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
function prune(grid, W, H, minCells) {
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

// ---------------------------------------------------------------- thinning

/**
 * Zhang-Suen thinning: strip border pixels until the shape is one cell wide.
 * The result is the medial axis of the road area, i.e. its centerline.
 *
 * The grid is padded by one cell so the neighbour reads need no bounds checks.
 */
function thin(src, W, H) {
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
        for (let x = 0; x < W; x++) {
          const i = row + x + 1;
          if (!g[i]) continue;
          const p2 = g[i - PW], p3 = g[i - PW + 1], p4 = g[i + 1],
            p5 = g[i + PW + 1], p6 = g[i + PW], p7 = g[i + PW - 1],
            p8 = g[i - 1], p9 = g[i - PW - 1];
          const b = p2 + p3 + p4 + p5 + p6 + p7 + p8 + p9;
          if (b < 2 || b > 6) continue;
          // number of 0 -> 1 transitions around the ring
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

// ---------------------------------------------------------------- tracing

/**
 * Trace the skeleton into chains of pixels.
 *
 * The skeleton is a graph: pixels with more or fewer than two neighbours are
 * the nodes (dead ends and forks), everything in between is a plain link.
 * One chain per link, so the road network stays connected: a fork has to
 * give out one chain per branch, otherwise half of the network is missing.
 */
function traceChains(skel, W, H) {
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

  /** Walk from `from` into neighbour `nb` through the plain links. */
  const walk = (from, nb) => {
    const path = [from, nb];
    visited.add(edgeKey(from, nb));
    let prev = from;
    let cur = nb;
    for (let guard = 0; guard < 1000000; guard++) {
      const n = nbrs(cur[0], cur[1]);
      if (n.length !== 2) break; // reached a node (fork or dead end)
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

  // nodes: everything that is not a plain link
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

  // A plain ring (no dead end, no fork) has no node at all: pick any pixel
  // of it and walk the ring.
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
    if (chains.length && chains[chains.length - 1].length > 2) {
      // keep scanning: there may be more rings
    }
  }
  return chains;
}

/**
 * Merge chains that meet at the same pixel.
 *
 * The skeleton is 8-connected, so a diagonal step creates pixels with three
 * neighbours: the network would end up as thousands of one-pixel fragments.
 * Joining the fragments at their shared ends gives the long, continuous
 * pieces the map actually needs (a real fork still ends up as two chains).
 */
function mergeChains(chains) {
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
      if (a.ci === b.ci) continue; // a ring: both ends are the same chain
      const ca = chains[a.ci], cb = chains[b.ci];
      let merged;
      if (a.side === 0 && b.side === 0) {
        // both start at the junction: go up one branch, back to the junction,
        // and down the other one (the junction is repeated so the path stays
        // continuous - a straight line between the two branches would cut
        // across the junction)
        merged = ca.concat([cb[0]], cb.slice(1));
      } else if (a.side === 1 && b.side === 1) {
        // both end at the junction: walk the second one backwards
        merged = ca.concat(cb.slice(0, -1).reverse());
      } else if (a.side === 1) {
        merged = ca.concat(cb.slice(1));                  // a ends, b starts here
      } else {
        merged = cb.concat(ca.slice(1));                  // a starts, b ends here
      }
      chains[a.ci] = merged;
      chains[b.ci] = null;
      changed = true;
      break;
    }
  }
  return chains.filter((c) => c && c.length >= 2);
}

// ---------------------------------------------------------------- measure

/** Half width of the road at a world point, measured across the road. */
function halfWidthAt(grid, W, H, minX, minZ, x, z, tx, tz) {
  // perpendicular in XZ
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
function resample(pts, spacing) {
  if (pts.length < 2) return pts.slice();
  const out = [pts[0]];
  let acc = 0; // distance since the last emitted point
  for (let i = 1; i < pts.length; i++) {
    const a = pts[i - 1], b = pts[i];
    const seg = Math.hypot(b[0] - a[0], b[1] - a[1]);
    if (seg < 1e-9) continue;
    let pos = 0; // distance travelled inside this segment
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
function chaikin(pts, iterations) {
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
function components(grid, W, H) {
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

// ---------------------------------------------------------------- main

fs.mkdirSync(OUT_DIR, { recursive: true });

for (const id of list) {
  const mapBin = loadMapBin(id);
  if (!mapBin) {
    console.error(`${id}: no map bin, skipped`);
    continue;
  }
  // The road sheets carry the "rd" prefix; a few tracks drive on other
  // materials, so the ground is used as a fallback.
  let tris = loadTriangles(mapBin, (n) => /^rd/.test(n));
  let source = 'road';
  if (tris.length < 200) {
    tris = loadTriangles(mapBin, () => true);
    source = 'ground';
  }

  const t0 = Date.now();
  const debug = !!process.env.RENFS_MINIMAP_DEBUG;
  const { grid, W, H, minX, minZ } = rasterise(tris);
  // The component statistics are only needed when debugging: counting them
  // costs a full scan of the raster, which is the expensive part.
  const rawComps = debug ? components(grid, W, H) : null;
  prune(grid, W, H, MIN_CELLS);
  const roadComps = debug ? components(grid, W, H) : null;
  const skel = thin(grid, W, H);
  const skelComps = debug ? components(skel, W, H) : null;
  const chains = mergeChains(traceChains(skel, W, H));

  if (debug) {
    const top = (a) => a.slice(0, 6).join(',');
    const covered = new Set();
    for (const c of chains) for (const p of c) covered.add(p[0] + ',' + p[1]);
    let skelPx = 0;
    for (let i = 0; i < W * H; i++) if (skel[i]) skelPx++;
    console.log(`  [dbg] raster ${W}x${H} cells=${rawComps.reduce((s, v) => s + v, 0)} comps=${rawComps.length} top=${top(rawComps)}`);
    console.log(`  [dbg] pruned comps=${roadComps.length} top=${top(roadComps)}`);
    console.log(`  [dbg] skeleton px=${skelPx} comps=${skelComps.length} top=${top(skelComps)} chains=${chains.length} covered=${covered.size}`);
    // ASCII map around a world point: '.' road, '#' skeleton
    if (process.env.RENFS_MINIMAP_AT) {
      const [wx, wz] = process.env.RENFS_MINIMAP_AT.split(',').map(Number);
      const cx = Math.round((wx - minX) / CELL);
      const cz = Math.round((wz - minZ) / CELL);
      console.log(`  [dbg] map around (${wx}, ${wz}) px=(${cx}, ${cz}):`);
      for (let y = cz - 12; y <= cz + 12; y++) {
        let row = '';
        for (let x = cx - 20; x <= cx + 20; x++) {
          if (x < 0 || y < 0 || x >= W || y >= H) { row += ' '; continue; }
          row += skel[y * W + x] ? '#' : (grid[y * W + x] ? '.' : ' ');
        }
        console.log('    ' + row);
      }
    }
  }

  const outChains = [];
  for (const chain of chains) {
    // pixel -> world
    let pts = chain.map(([x, y]) => [minX + (x + 0.5) * CELL, minZ + (y + 0.5) * CELL]);
    let len = 0;
    for (let i = 1; i < pts.length; i++) len += Math.hypot(pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1]);
    // Short pieces are kept: they are the stubs between two forks, and
    // dropping them would put holes into the road network.
    if (len < 1) continue;
    pts = chaikin(pts, 2);
    pts = resample(pts, STEP);
    if (pts.length < 2) continue;
    // tangent + width
    const measured = [];
    for (let i = 0; i < pts.length; i++) {
      const a = pts[Math.max(0, i - 1)], b = pts[Math.min(pts.length - 1, i + 1)];
      let tx = b[0] - a[0], tz = b[1] - a[1];
      const l = Math.hypot(tx, tz) || 1;
      tx /= l; tz /= l;
      const hw = halfWidthAt(grid, W, H, minX, minZ, pts[i][0], pts[i][1], tx, tz);
      measured.push([+pts[i][0].toFixed(1), +pts[i][1].toFixed(1), +hw.toFixed(1)]);
    }
    outChains.push({ pts: measured });
  }

  const total = outChains.reduce((s, c) => s + c.pts.length, 0);
  const payload = { track: id, source, cell: CELL, chains: outChains };
  fs.writeFileSync(path.join(OUT_DIR, id + '.json'), JSON.stringify(payload));
  const kb = (fs.statSync(path.join(OUT_DIR, id + '.json')).size / 1024).toFixed(1);
  console.log(`${id.padEnd(11)} chains=${String(outChains.length).padStart(3)} pts=${String(total).padStart(5)} ${kb} KB  ${source}  ${Date.now() - t0} ms`);

  if (preview) previewTrack(id, grid, W, H, minX, minZ, outChains);
}

// ---------------------------------------------------------------- preview

function previewTrack(id, grid, W, H, minX, minZ, chains) {
  fs.mkdirSync(path.join(ROOT, 'build'), { recursive: true });
  const img = Buffer.alloc(W * H * 3);
  for (let i = 0; i < W * H; i++) {
    const o = i * 3;
    const v = grid[i] ? 90 : 16;
    img[o] = v; img[o + 1] = v; img[o + 2] = v + 6;
  }
  const put = (x, y, r, g, b) => {
    if (x < 0 || y < 0 || x >= W || y >= H) return;
    const o = (y * W + x) * 3; img[o] = r; img[o + 1] = g; img[o + 2] = b;
  };
  for (const c of chains) {
    for (const p of c.pts) {
      const x = Math.round((p[0] - minX) / CELL), y = Math.round((p[1] - minZ) / CELL);
      put(x, y, 240, 240, 245); put(x + 1, y, 240, 240, 245); put(x, y + 1, 240, 240, 245);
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
  fs.writeFileSync(path.join(ROOT, 'build', `minimap_preview_${id}.png`), png);
}
