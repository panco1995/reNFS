// Inspect which material a map uses for its drivable surface.
//
// Usage: node tools/surface_probe.mjs <mapId> [<x> <z>]
import fs from 'node:fs';
import path from 'node:path';

const ROOT = path.resolve(import.meta.dirname, '..');
const id = process.argv[2] || 'autobahn';

const buf = fs.readFileSync(path.join(ROOT, 'generated', id + '.map.bin'));
const headerLen = buf.readUInt32LE(8);
const payloadOffset = buf.readUInt32LE(12);
const header = JSON.parse(buf.subarray(16, 16 + headerLen).toString('utf8'));
const payload = buf.subarray(payloadOffset);

const rows = [];
for (const rec of header.surfaces) {
  const vcount = rec.vcount;
  const pos = new Float32Array(vcount * 3);
  for (let i = 0; i < vcount * 3; i++) pos[i] = payload.readFloatLE(rec.pos + i * 4);
  const idx = new Uint32Array(rec.icount);
  for (let i = 0; i < rec.icount; i++) idx[i] = payload.readUInt32LE(rec.idx + i * 4);
  let x = 0, y = 0, z = 0, n = 0;
  let minY = 1e9, maxY = -1e9;
  for (let t = 0; t < idx.length; t += 3) {
    for (const k of [0, 1, 2]) {
      const i = idx[t + k] * 3;
      x += pos[i]; y += pos[i + 1]; z += pos[i + 2]; n++;
      minY = Math.min(minY, pos[i + 1]);
      maxY = Math.max(maxY, pos[i + 1]);
    }
  }
  rows.push({ name: rec.name, tris: rec.icount / 3, c: [x / n, y / n, z / n], minY, maxY });
}

rows.sort((a, b) => b.tris - a.tris);
console.log(`=== ${id} : top surfaces by triangle count ===`);
for (const r of rows.slice(0, 14)) {
  console.log(`  ${r.name.padEnd(12)} tris=${String(r.tris).padStart(6)} center=(${r.c.map((v) => v.toFixed(1)).join(', ')}) y=${r.minY.toFixed(1)}..${r.maxY.toFixed(1)}`);
}

const probe = process.argv.length > 4 ? [parseFloat(process.argv[3]), parseFloat(process.argv[4])] : null;
if (probe) {
  console.log(`\n  -- surfaces within 40m of (${probe[0]}, ${probe[1]}) --`);
  const near = rows
    .map((r) => ({ r, d: Math.hypot(r.c[0] - probe[0], r.c[2] - probe[1]) }))
    .filter((e) => e.d < 40)
    .sort((a, b) => a.d - b.d);
  for (const e of near) console.log(`  ${e.r.name.padEnd(12)} centroidDist=${e.d.toFixed(1)} tris=${e.r.tris}`);
}
