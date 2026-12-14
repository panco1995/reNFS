// Print sample data for one surface of a generated map bin. Usage: node tools/probe_surface.mjs <map> <mat>
import fs from 'node:fs';
import path from 'node:path';
const ROOT = path.resolve(import.meta.dirname, '..');
const [id = 'autobahn', mat = 'rdhl'] = process.argv.slice(2);
const buf = fs.readFileSync(path.join(ROOT, 'generated', id + '.map.bin'));
const headerLen = buf.readUInt32LE(8), payloadOffset = buf.readUInt32LE(12);
const header = JSON.parse(buf.subarray(16, 16 + headerLen).toString('utf8'));
const payload = buf.subarray(payloadOffset);
for (const rec of header.surfaces) {
  if (rec.name !== mat) continue;
  console.log(JSON.stringify(rec));
  const f = (key, i) => payload.readFloatLE(rec[key] + i * 4);
  const u = (i) => payload.readUInt32LE(rec.idx + i * 4);
  let ny = { pos: 0, neg: 0 }, nlen = [1e9, -1e9], uv = [1e9, 1e9, -1e9, -1e9], n = [1e9, -1e9];
  for (let i = 0; i < rec.vcount; i++) {
    const nx = f('nrm', i * 3), nyv = f('nrm', i * 3 + 1), nz = f('nrm', i * 3 + 2);
    const l = Math.hypot(nx, nyv, nz);
    nlen[0] = Math.min(nlen[0], l); nlen[1] = Math.max(nlen[1], l);
    if (nyv > 0) ny.pos++; else ny.neg++;
    const tx = f('uv', i * 2), ty = f('uv', i * 2 + 1);
    uv[0] = Math.min(uv[0], tx); uv[1] = Math.min(uv[1], ty); uv[2] = Math.max(uv[2], tx); uv[3] = Math.max(uv[3], ty);
  }
  console.log('normals y>0:', ny.pos, 'y<=0:', ny.neg, 'length range', nlen);
  console.log('uv range', uv.map(v => +v.toFixed(2)));
  for (let i = 0; i < Math.min(3, rec.vcount); i++) {
    console.log(' v', i, 'pos', [0, 1, 2].map(k => +f('pos', i * 3 + k).toFixed(2)), 'nrm', [0, 1, 2].map(k => +f('nrm', i * 3 + k).toFixed(2)), 'uv', [0, 1].map(k => +f('uv', i * 2 + k).toFixed(3)));
  }
  // check geometric face normal (Godot clockwise) of first triangle
  const [i0, i1, i2] = [u(0), u(1), u(2)];
  const P = (i) => [f('pos', i * 3), f('pos', i * 3 + 1), f('pos', i * 3 + 2)];
  const a = P(i0), b = P(i1), c = P(i2);
  const e1 = [c[0] - a[0], c[1] - a[1], c[2] - a[2]], e2 = [b[0] - a[0], b[1] - a[1], b[2] - a[2]];
  const gn = [e1[1] * e2[2] - e1[2] * e2[1], e1[2] * e2[0] - e1[0] * e2[2], e1[0] * e2[1] - e1[1] * e2[0]];
  const gl = Math.hypot(...gn);
  console.log('tri0 geo normal (cw):', gn.map(v => +(v / gl).toFixed(2)), 'vertex normal:', [0, 1, 2].map(k => +f('nrm', i0 * 3 + k).toFixed(2)));
}
