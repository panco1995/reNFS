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
//
// The raster/thin/trace algorithms live in tools/lib/roadnet.mjs — the track
// builder (tools/build_track.mjs) uses the very same code, so the minimap and
// the track data can never disagree about where the road is.
import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';
import {
  ROOT, CELL, MIN_CELLS,
  loadMapBin, loadTriangles, rasterise, prune, thin, traceChains, mergeChains,
  halfWidthAt, resample, chaikin, components,
} from './lib/roadnet.mjs';

const OUT_DIR = path.join(ROOT, 'generated', 'minimap');

const STEP = 4.0;          // output spacing along the centerline (m)

const args = process.argv.slice(2);
const preview = args.includes('--preview');
const tracks = args.filter((a) => !a.startsWith('--'));
const ALL = ['autobahn', 'alps', 'canyon', 'castle', 'coastal', 'farmland',
  'foothills', 'forest', 'industrial'];
const list = tracks.length ? tracks : ALL;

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
