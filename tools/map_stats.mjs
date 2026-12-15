// Report the drivable length of every built map.
//
// Usage: node tools/map_stats.mjs
import fs from 'node:fs';
import path from 'node:path';

const ROOT = path.resolve(import.meta.dirname, '..');
const ids = fs
  .readdirSync(path.join(ROOT, 'generated'))
  .filter((f) => f.endsWith('.map.bin'))
  .map((f) => f.replace('.map.bin', ''))
  .sort();

for (const id of ids) {
  const buf = fs.readFileSync(path.join(ROOT, 'generated', id + '.map.bin'));
  const headerLen = buf.readUInt32LE(8);
  const payloadOffset = buf.readUInt32LE(12);
  const header = JSON.parse(buf.subarray(16, 16 + headerLen).toString('utf8'));
  const payload = buf.subarray(payloadOffset);

  let length = 0;
  let tris = 0;
  const mats = new Set();
  for (const rec of header.surfaces) {
    if (!/^rd/.test(rec.name)) continue;
    mats.add(rec.name);
    const vcount = rec.vcount;
    const pos = new Float32Array(vcount * 3);
    for (let i = 0; i < vcount * 3; i++) pos[i] = payload.readFloatLE(rec.pos + i * 4);
    const idx = new Uint32Array(rec.icount);
    for (let i = 0; i < rec.icount; i++) idx[i] = payload.readUInt32LE(rec.idx + i * 4);
    for (let t = 0; t < idx.length; t += 3) {
      const a = idx[t] * 3, b = idx[t + 1] * 3, c = idx[t + 2] * 3;
      const ab = Math.hypot(pos[b] - pos[a], pos[b + 1] - pos[a + 1], pos[b + 2] - pos[a + 2]);
      const bc = Math.hypot(pos[c] - pos[b], pos[c + 1] - pos[b + 1], pos[c + 2] - pos[b + 2]);
      const ca = Math.hypot(pos[a] - pos[c], pos[a + 1] - pos[c + 1], pos[a + 2] - pos[c + 2]);
      length += (ab + bc + ca) * 0.5;
      tris++;
    }
  }
  const mn = header.road_bounds.min;
  const mx = header.road_bounds.max;
  console.log(
    `${id.padEnd(12)} road=${(length / 1000).toFixed(2)}km tris=${String(tris).padStart(6)} mats=${mats.size} ` +
    `bounds=[${mn.map((v) => v.toFixed(0)).join(',')}]..[${mx.map((v) => v.toFixed(0)).join(',')}]`
  );
}
