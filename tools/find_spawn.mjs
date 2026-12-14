// Scan generated *.map.bin for flat road (rd*) triangles and report candidate spawn clusters.
// Usage: node tools/find_spawn.mjs [mapId]
import fs from 'node:fs';
import path from 'node:path';

const ROOT = path.resolve(import.meta.dirname, '..');

function loadBin(file) {
  const buf = fs.readFileSync(file);
  const headerLen = buf.readUInt32LE(8);
  const payloadOffset = buf.readUInt32LE(12);
  const header = JSON.parse(buf.subarray(16, 16 + headerLen).toString('utf8'));
  return { header, payload: buf.subarray(payloadOffset), payloadOffset };
}

function readVec3(payload, rec, key) {
  const n = rec.vcount;
  const off = rec[key];
  const out = new Float32Array(n * 3);
  for (let i = 0; i < n * 3; i++) out[i] = payload.readFloatLE(off + i * 4);
  return out;
}

function readIdx(payload, rec) {
  const n = rec.icount;
  const off = rec.idx;
  const out = new Uint32Array(n);
  for (let i = 0; i < n; i++) out[i] = payload.readUInt32LE(off + i * 4);
  return out;
}

const id = process.argv[2] || 'autobahn';
const file = path.join(ROOT, 'generated', id + '.map.bin');
const { header, payload } = loadBin(file);

const cells = new Map(); // "gx|gz" -> { area, sx, sy, sz, nx, ny, nz, mats:Map, count }
let totalTris = 0, roadTris = 0;
const matStats = new Map();
for (const rec of header.surfaces) {
  const dims = rec.dims;
  const pos = readVec3(payload, rec, 'pos');
  const idx = readIdx(payload, rec);
  const isRoad = /^rd/.test(rec.name);
  if (!matStats.has(rec.name)) matStats.set(rec.name, { tris: 0, up: 0, area: 0 });
  const ms = matStats.get(rec.name);
  for (let t = 0; t < idx.length; t += 3) {
    const a = idx[t] * 3, b = idx[t + 1] * 3, c = idx[t + 2] * 3;
    const ax = pos[a], ay = pos[a + 1], az = pos[a + 2];
    const bx = pos[b], by = pos[b + 1], bz = pos[b + 2];
    const cx = pos[c], cy = pos[c + 1], cz = pos[c + 2];
    const ux = bx - ax, uy = by - ay, uz = bz - az;
    const vx = cx - ax, vy = cy - ay, vz = cz - az;
    let nx = uy * vz - uz * vy, ny = uz * vx - ux * vz, nz = ux * vy - uy * vx;
    const l = Math.hypot(nx, ny, nz);
    totalTris++;
    if (l < 1e-9) continue;
    nx /= l; ny /= l; nz /= l;
    ms.tris++;
    const area = l / 2;
    if (ny > 0.9) { ms.up++; ms.area += area; }
    else if (ny < -0.9) { ms.down = (ms.down || 0) + 1; ms.downArea = (ms.downArea || 0) + area; }
    if (!isRoad) continue;
    roadTris++;
    if (ny < 0.95) continue;
    const cx0 = (ax + bx + cx) / 3, cy0 = (ay + by + cy) / 3, cz0 = (az + bz + cz) / 3;
    const key = Math.floor(cx0 / 40) + '|' + Math.floor(cz0 / 40);
    let cell = cells.get(key);
    if (!cell) { cell = { area: 0, sx: 0, sy: 0, sz: 0, count: 0, mats: new Map() }; cells.set(key, cell); }
    cell.area += area; cell.count++;
    cell.sx += cx0 * area; cell.sy += cy0 * area; cell.sz += cz0 * area;
    cell.mats.set(rec.name, (cell.mats.get(rec.name) || 0) + area);
  }
}

console.log(`map ${id}: tris=${totalTris} roadTris=${roadTris} headerKeys=${Object.keys(header).join(',')}`);
console.log('sample surface rec:', JSON.stringify(header.surfaces[0]).slice(0, 300));
const sortedMats = [...matStats.entries()].sort((a, b) => b[1].area - a[1].area);
console.log('top materials by up-area:');
for (const [n, s] of sortedMats.slice(0, 18)) console.log(`  ${n}: tris=${s.tris} up=${s.up} upArea=${s.area.toFixed(0)} down=${s.down || 0} downArea=${(s.downArea || 0).toFixed(0)}`);

const list = [...cells.values()].filter((c) => c.area > 20).sort((a, b) => b.area - a.area);
console.log(`road cells (40m grid, area>20): ${list.length}`);
for (const c of list.slice(0, 15)) {
  const x = c.sx / c.area, y = c.sy / c.area, z = c.sz / c.area;
  const mats = [...c.mats.entries()].sort((a, b) => b[1] - a[1]).slice(0, 4).map(([n, a]) => `${n}:${a.toFixed(0)}`).join(',');
  console.log(`  pos=(${x.toFixed(1)}, ${y.toFixed(1)}, ${z.toFixed(1)}) area=${c.area.toFixed(0)} tris=${c.count} mats=${mats}`);
}
