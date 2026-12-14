// Compute a local road frame (position + forward direction + yaw) for a seed position.
// Usage: node tools/road_frame.mjs <mapId> <seedX> <seedZ> [radius=22]
import fs from 'node:fs';
import path from 'node:path';
const ROOT = path.resolve(import.meta.dirname, '..');
const [id = 'autobahn', sx = '0', sz = '0', rad = '22'] = process.argv.slice(2);
const seedX = +sx, seedZ = +sz, R = +rad;
const buf = fs.readFileSync(path.join(ROOT, 'generated', id + '.map.bin'));
const headerLen = buf.readUInt32LE(8), payloadOffset = buf.readUInt32LE(12);
const header = JSON.parse(buf.subarray(16, 16 + headerLen).toString('utf8'));
const payload = buf.subarray(payloadOffset);
const rf = (rec, key, i) => payload.readFloatLE(rec[key] + i * 4);
const ri = (rec, i) => payload.readUInt32LE(rec.idx + i * 4);

let wSum = 0, cx = 0, cy = 0, cz = 0;
let xx = 0, xz = 0, zz = 0;
let minY = 1e9, maxY = -1e9, tris = 0;
const ys = [];
const usedMats = new Map();
for (const rec of header.surfaces) {
  if (!/^rd/.test(rec.name)) continue;
  for (let t = 0; t < rec.icount; t += 3) {
    const i0 = ri(rec, t), i1 = ri(rec, t + 1), i2 = ri(rec, t + 2);
    const p = (i) => [rf(rec, 'pos', i * 3), rf(rec, 'pos', i * 3 + 1), rf(rec, 'pos', i * 3 + 2)];
    const a = p(i0), b = p(i1), c = p(i2);
    const tx = (a[0] + b[0] + c[0]) / 3, ty = (a[1] + b[1] + c[1]) / 3, tz = (a[2] + b[2] + c[2]) / 3;
    const dx = tx - seedX, dz = tz - seedZ;
    if (dx * dx + dz * dz > R * R) continue;
    // triangle normal via cross product, check near-horizontal
    const ux = b[0] - a[0], uy = b[1] - a[1], uz = b[2] - a[2];
    const vx = c[0] - a[0], vy = c[1] - a[1], vz = c[2] - a[2];
    const nx = uy * vz - uz * vy, ny = uz * vx - ux * vz, nz = ux * vy - uy * vx;
    const len = Math.hypot(nx, ny, nz);
    if (len < 1e-9) continue;
    const w = len / 2 * Math.abs(ny / len);
    if (Math.abs(ny / len) < 0.85) continue;
    tris++; usedMats.set(rec.name, (usedMats.get(rec.name) || 0) + w);
    wSum += w; cx += tx * w; cy += ty * w; cz += tz * w;
    xx += (tx - seedX) * (tx - seedX) * w; xz += (tx - seedX) * (tz - seedZ) * w; zz += (tz - seedZ) * (tz - seedZ) * w;
    ys.push(ty); minY = Math.min(minY, ty); maxY = Math.max(maxY, ty);
  }
}
if (!wSum) { console.log('no road triangles near seed'); process.exit(1); }
cx /= wSum; cy /= wSum; cz /= wSum;
const mxx = xx / wSum, mxz = xz / wSum, mzz = zz / wSum;
// principal axis of the 2x2 covariance [[mxx,mxz],[mxz,mzz]]
const theta = 0.5 * Math.atan2(2 * mxz, mxx - mzz);
// primary dir (dx,dz)
let dx = Math.cos(theta), dz = Math.sin(theta);
// orient so forward = whichever (try +yaw first); report both
const yaw = Math.atan2(-dx, -dz); // Godot: forward (-Z) rotated by yaw around Y gives (-sin yaw, -cos yaw)... derive:
// basis.rotated(Y, yaw) * (0,0,-1) = (-sin(yaw), 0, -cos(yaw)); we want that == (dx, dz)
const yawGodot = Math.atan2(-dx, -dz);
console.log(JSON.stringify({
  map: id, seed: [seedX, seedZ], radius: R, tris,
  pos: [+cx.toFixed(2), +cy.toFixed(2), +cz.toFixed(2)],
  yRange: [+minY.toFixed(2), +maxY.toFixed(2)],
  dirPrimary: [+dx.toFixed(3), +dz.toFixed(3)], dirOpposite: [-dx.toFixed(3), -dz.toFixed(3)],
  eigMin: +Math.min(mxx + mzz - Math.hypot(mxx - mzz, 2 * mxz), 0).toFixed(1),
  spreadHalfWidthApprox: +Math.sqrt(Math.max(0, (mxx + mzz) / 2 - Math.hypot(mxx - mzz, 2 * mxz) / 2)).toFixed(1),
  mats: [...usedMats.entries()].sort((a, b) => b[1] - a[1]).slice(0, 4).map(([n, w]) => `${n}:${w.toFixed(0)}`),
  yawForward: +yawGodot.toFixed(3), yawOpposite: +yawGodot.toFixed(3) + Math.PI,
}, null, 1));
