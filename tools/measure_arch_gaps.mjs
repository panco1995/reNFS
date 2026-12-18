// Measure how far a tyre can rise inside its wheel arch before it pokes
// through the visible bodywork, for every vehicle GLB in assets/vehicles/.
//
// It reads the game GLB directly:
// wheel centres / tyre radius / width come from each `Wheel_xx_Root` node and
// its `Tire` mesh; bodywork is the outward-facing skin of `Body_Shell` +
// `Canopy_RoofAndPillars` (wheel-well liners, chassis rails, undertray,
// interior and the wheels themselves are ignored — the tyre sits inside those).
//
// Output: generated/arch_gaps.json  { carId: { front: <m>, rear: <m> } }
// Usage: node tools/measure_arch_gaps.mjs
import fs from 'node:fs';
import path from 'node:path';

const ROOT = path.resolve(import.meta.dirname, '..');
const DEFS = {
  gt1: { glb: 'assets/vehicles/911_gt1/exports/GT1_game.glb' },
  '996': { glb: 'assets/vehicles/996_turbo/exports/996_game.glb' },
  f40: { glb: 'assets/vehicles/f40/exports/F40_game.glb' },
  model_y: { glb: 'assets/vehicles/tesla_model_y/exports/ModelY_game.glb' },
  santana: { glb: 'assets/vehicles/santana_2003/exports/Santana_game.glb' },
};
const SKIN_PARTS = new Set(['Body_Shell', 'Canopy_RoofAndPillars']);
const WHEEL_TAGS = ['FL', 'FR', 'RL', 'RR'];

function loadGlb(file) {
  const buf = fs.readFileSync(file);
  const jsonLen = buf.readUInt32LE(12);
  const json = JSON.parse(buf.slice(20, 20 + jsonLen).toString('utf8'));
  let off = 20 + jsonLen;
  const binLen = buf.readUInt32LE(off);
  off += 8;
  const bin = buf.subarray(off, off + binLen);
  return { json, bin };
}

const IDENT = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1];

function mat4Mul(a, b) {
  const out = new Array(16);
  for (let c = 0; c < 4; c++) {
    for (let r = 0; r < 4; r++) {
      let s = 0;
      for (let k = 0; k < 4; k++) s += a[k * 4 + r] * b[c * 4 + k];
      out[c * 4 + r] = s;
    }
  }
  return out;
}

function nodeLocal(n) {
  if (n.matrix) return n.matrix.slice();
  const t = n.translation || [0, 0, 0];
  const q = n.rotation || [0, 0, 0, 1];
  const s = n.scale || [1, 1, 1];
  const [x, y, z, w] = q;
  const x2 = x + x, y2 = y + y, z2 = z + z;
  const xx = x * x2, xy = x * y2, xz = x * z2, yy = y * y2, yz = y * z2, zz = z * z2;
  const wx = w * x2, wy = w * y2, wz = w * z2;
  const [sx, sy, sz] = s;
  return [
    (1 - (yy + zz)) * sx, (xy + wz) * sx, (xz - wy) * sx, 0,
    (xy - wz) * sy, (1 - (xx + zz)) * sy, (yz + wx) * sy, 0,
    (xz + wy) * sz, (yz - wx) * sz, (1 - (xx + yy)) * sz, 0,
    t[0], t[1], t[2], 1,
  ];
}

function mat4Invert(m) {
  const inv = new Array(16);
  inv[0] = m[5] * m[10] * m[15] - m[5] * m[11] * m[14] - m[9] * m[6] * m[15] + m[9] * m[7] * m[14] + m[13] * m[6] * m[11] - m[13] * m[7] * m[10];
  inv[4] = -m[4] * m[10] * m[15] + m[4] * m[11] * m[14] + m[8] * m[6] * m[15] - m[8] * m[7] * m[14] - m[12] * m[6] * m[11] + m[12] * m[7] * m[10];
  inv[8] = m[4] * m[9] * m[15] - m[4] * m[11] * m[13] - m[8] * m[5] * m[15] + m[8] * m[7] * m[13] + m[12] * m[5] * m[11] - m[12] * m[7] * m[9];
  inv[12] = -m[4] * m[9] * m[14] + m[4] * m[10] * m[13] + m[8] * m[5] * m[14] - m[8] * m[6] * m[13] - m[12] * m[5] * m[10] + m[12] * m[6] * m[9];
  inv[1] = -m[1] * m[10] * m[15] + m[1] * m[11] * m[14] + m[9] * m[2] * m[15] - m[9] * m[3] * m[14] - m[13] * m[2] * m[11] + m[13] * m[3] * m[10];
  inv[5] = m[0] * m[10] * m[15] - m[0] * m[11] * m[14] - m[8] * m[2] * m[15] + m[8] * m[3] * m[14] + m[12] * m[2] * m[11] - m[12] * m[3] * m[10];
  inv[9] = -m[0] * m[9] * m[15] + m[0] * m[11] * m[13] + m[8] * m[1] * m[15] - m[8] * m[3] * m[13] - m[12] * m[1] * m[11] + m[12] * m[3] * m[9];
  inv[13] = m[0] * m[9] * m[14] - m[0] * m[10] * m[13] - m[8] * m[1] * m[14] + m[8] * m[2] * m[13] + m[12] * m[1] * m[10] - m[12] * m[2] * m[9];
  inv[2] = m[1] * m[6] * m[15] - m[1] * m[7] * m[14] - m[5] * m[2] * m[15] + m[5] * m[3] * m[14] + m[13] * m[2] * m[7] - m[13] * m[3] * m[6];
  inv[6] = -m[0] * m[6] * m[15] + m[0] * m[7] * m[14] + m[4] * m[2] * m[15] - m[4] * m[3] * m[14] - m[12] * m[2] * m[7] + m[12] * m[3] * m[6];
  inv[10] = m[0] * m[5] * m[15] - m[0] * m[7] * m[13] - m[4] * m[1] * m[15] + m[4] * m[3] * m[13] + m[12] * m[1] * m[7] - m[12] * m[3] * m[5];
  inv[14] = -m[0] * m[5] * m[14] + m[0] * m[6] * m[13] + m[4] * m[1] * m[14] - m[4] * m[2] * m[13] - m[12] * m[1] * m[6] + m[12] * m[2] * m[5];
  inv[3] = -m[1] * m[6] * m[11] + m[1] * m[7] * m[10] + m[5] * m[2] * m[11] - m[5] * m[3] * m[10] - m[9] * m[2] * m[7] + m[9] * m[3] * m[6];
  inv[7] = m[0] * m[6] * m[11] - m[0] * m[7] * m[10] - m[4] * m[2] * m[11] + m[4] * m[3] * m[10] + m[8] * m[2] * m[7] - m[8] * m[3] * m[6];
  inv[11] = -m[0] * m[5] * m[11] + m[0] * m[7] * m[9] + m[4] * m[1] * m[11] - m[4] * m[3] * m[9] - m[8] * m[1] * m[7] + m[8] * m[3] * m[5];
  inv[15] = m[0] * m[5] * m[10] - m[0] * m[6] * m[9] - m[4] * m[1] * m[10] + m[4] * m[2] * m[9] + m[8] * m[1] * m[6] - m[8] * m[2] * m[5];
  const det = m[0] * inv[0] + m[1] * inv[4] + m[2] * inv[8] + m[3] * inv[12];
  for (let i = 0; i < 16; i++) inv[i] /= det;
  return inv;
}

function xfPoint(m, p) {
  return [
    m[0] * p[0] + m[4] * p[1] + m[8] * p[2] + m[12],
    m[1] * p[0] + m[5] * p[1] + m[9] * p[2] + m[13],
    m[2] * p[0] + m[6] * p[1] + m[10] * p[2] + m[14],
  ];
}

function readPrimitive(g, prim) {
  const acc = g.json.accessors[prim.attributes.POSITION];
  const bv = g.json.bufferViews[acc.bufferView];
  const base = (bv.byteOffset || 0) + (acc.byteOffset || 0);
  const stride = bv.byteStride || 12;
  const pos = [];
  for (let i = 0; i < acc.count; i++) {
    const o = base + i * stride;
    pos.push([g.bin.readFloatLE(o), g.bin.readFloatLE(o + 4), g.bin.readFloatLE(o + 8)]);
  }
  let idx;
  if (prim.indices === undefined) {
    idx = pos.map((_, i) => i);
  } else {
    const ia = g.json.accessors[prim.indices];
    const ibv = g.json.bufferViews[ia.bufferView];
    const ibase = (ibv.byteOffset || 0) + (ia.byteOffset || 0);
    const size = ia.componentType === 5121 ? 1 : ia.componentType === 5123 ? 2 : 4;
    idx = [];
    for (let i = 0; i < ia.count; i++) {
      const o = ibase + i * size;
      idx.push(size === 1 ? g.bin.readUInt8(o) : size === 2 ? g.bin.readUInt16LE(o) : g.bin.readUInt32LE(o));
    }
  }
  return { pos, idx };
}

function loadCar(glbPath) {
  const g = loadGlb(glbPath);
  const nodes = g.json.nodes;
  const tris = [];
  const wheels = [];
  const byName = new Map();
  for (const n of nodes) if (n.name) byName.set(n.name, n);

  function visit(idx, parentM) {
    const n = nodes[idx];
    const world = mat4Mul(parentM, nodeLocal(n));
    if (/^Wheel_(FL|FR|RL|RR)_Root$/.test(n.name)) {
      const tag = n.name.slice(6, 8);
      const center = [world[12], world[13], world[14]];
      const tire = byName.get(n.name.replace('_Root', '_Tire'));
      let radius = 0.33;
      let width = 0.25;
      if (tire && tire.mesh !== undefined) {
        const rootInv = mat4Invert(world);
        const tireWorld = mat4Mul(world, nodeLocal(tire));
        const localM = mat4Mul(rootInv, tireWorld);
        let mn = [Infinity, Infinity, Infinity];
        let mx = [-Infinity, -Infinity, -Infinity];
        for (const prim of g.json.meshes[tire.mesh].primitives) {
          for (const p of readPrimitive(g, prim).pos) {
            const q = xfPoint(localM, p);
            for (let k = 0; k < 3; k++) {
              mn[k] = Math.min(mn[k], q[k]);
              mx[k] = Math.max(mx[k], q[k]);
            }
          }
        }
        radius = Math.max(mx[1] - mn[1], mx[2] - mn[2]) / 2;
        width = mx[0] - mn[0];
      }
      wheels.push({ tag, axle: tag[0] === 'F' ? 'front' : 'rear', center, radius, width });
      return; // wheel subtree is not bodywork
    }
    if (n.mesh !== undefined) {
      for (const prim of g.json.meshes[n.mesh].primitives) {
        const { pos, idx } = readPrimitive(g, prim);
        const wp = pos.map((p) => xfPoint(world, p));
        for (let i = 0; i + 2 < idx.length; i += 3) {
          tris.push({ part: n.name, tri: [wp[idx[i]], wp[idx[i + 1]], wp[idx[i + 2]]] });
        }
      }
    }
    for (const c of n.children || []) visit(c, world);
  }
  for (const r of g.json.scenes[0].nodes) visit(r, IDENT);
  return { tris, wheels };
}

function clipHalfPlane(poly, keep) {
  const out = [];
  for (let i = 0; i < poly.length; i++) {
    const a = poly[i];
    const b = poly[(i + 1) % poly.length];
    const da = keep(a);
    const db = keep(b);
    if (da >= 0) out.push(a);
    if (da * db < 0) {
      const t = da / (da - db);
      out.push([a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t]);
    }
  }
  return out;
}

function segHitsDisc(p, q, r) {
  const dx = q[0] - p[0];
  const dy = q[1] - p[1];
  const A = dx * dx + dy * dy;
  const B = 2 * (p[0] * dx + p[1] * dy);
  const C = p[0] * p[0] + p[1] * p[1] - r * r;
  if (A < 1e-18) return C <= 0;
  const disc = B * B - 4 * A * C;
  if (disc < 0) return false;
  const sq = Math.sqrt(disc);
  const t1 = (-B - sq) / (2 * A);
  const t2 = (-B + sq) / (2 * A);
  return (t1 >= 0 && t1 <= 1) || (t2 >= 0 && t2 <= 1) || (t1 < 0 && t2 > 1);
}

function pointInPoly2d(p, poly) {
  let inside = false;
  for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    const a = poly[i];
    const b = poly[j];
    if ((a[1] > p[1]) !== (b[1] > p[1]) && p[0] < ((b[0] - a[0]) * (p[1] - a[1])) / (b[1] - a[1]) + a[0]) inside = !inside;
  }
  return inside;
}

/** 车身三角形是否钻进轮胎圆柱里（= 轮胎把它顶穿了）。cyl 轴沿 X。 */
function triHitsCylinder(tri, cyl) {
  const local = tri.map((v) => [v[0] - cyl.x0, v[1] - cyl.y0, v[2] - cyl.z0]);
  let poly = clipHalfPlane(local, (p) => cyl.hw - p[0]);
  if (poly.length < 3) return false;
  poly = clipHalfPlane(poly, (p) => p[0] + cyl.hw);
  if (poly.length < 3) return false;
  const flat = poly.map((p) => [p[1], p[2]]);
  for (const p of flat) if (p[0] * p[0] + p[1] * p[1] <= cyl.r * cyl.r) return true;
  for (let i = 0; i < flat.length; i++) {
    const a = flat[i];
    const b = flat[(i + 1) % flat.length];
    if (segHitsDisc(a, b, cyl.r)) return true;
  }
  return pointInPoly2d([0, 0], flat);
}

const out = {};
for (const [id, def] of Object.entries(DEFS)) {
  const car = loadCar(path.join(ROOT, def.glb));
  const shell = car.tris.filter((t) => SKIN_PARTS.has(t.part));
  if (!shell.length) throw new Error(`${id}: no body shell triangles found`);

  // 整体缠绕方向：有向体积为负说明面朝内，统一翻过来（取法线背离车身中轴的外皮）。
  let vol = 0;
  for (const t of shell) {
    const [a, b, c] = t.tri;
    vol += (a[0] * (b[1] * c[2] - b[2] * c[1]) - a[1] * (b[0] * c[2] - b[2] * c[0]) + a[2] * (b[0] * c[1] - b[1] * c[0])) / 6;
  }
  const flip = vol < 0;
  const normalOf = (tri) => {
    const [a, b, c] = tri;
    const u = [b[0] - a[0], b[1] - a[1], b[2] - a[2]];
    const v = [c[0] - a[0], c[1] - a[1], c[2] - a[2]];
    const n = [u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]];
    return flip ? [-n[0], -n[1], -n[2]] : n;
  };
  const skin = shell.filter((t) => {
    const n = normalOf(t.tri);
    const cx = (t.tri[0][0] + t.tri[1][0] + t.tri[2][0]) / 3;
    const cz = (t.tri[0][2] + t.tri[1][2] + t.tri[2][2]) / 3;
    return n[0] * cx + n[2] * cz > 1e-6;
  });

  const perAxle = { front: [], rear: [] };
  for (const w of car.wheels) {
    const r = w.radius;
    const hw = w.width / 2;
    const cyl = { x0: w.center[0], y0: w.center[1], z0: w.center[2], r, hw };
    let gap = 0;
    let hitAt = null;
    for (let rise = 0; rise <= 0.30001; rise += 0.0025) {
      const c = { ...cyl, y0: cyl.y0 + rise };
      const hit = skin.find((t) => triHitsCylinder(t.tri, c));
      if (hit) {
        hitAt = rise;
        break;
      }
      gap = rise;
    }
    perAxle[w.axle].push(gap);
    console.log(`${id} ${w.tag} (${w.axle}): arch gap = ${(gap * 1000).toFixed(1)} mm (tyre hits shell at ${hitAt === null ? '>300' : (hitAt * 1000).toFixed(1)} mm)`);
  }
  out[id] = {
    front: +Math.min(...perAxle.front).toFixed(4),
    rear: +Math.min(...perAxle.rear).toFixed(4),
  };
  console.log(`  -> ${id}: front ${(out[id].front * 1000).toFixed(1)} mm, rear ${(out[id].rear * 1000).toFixed(1)} mm`);
}

const target = path.join(ROOT, 'generated', 'arch_gaps.json');
fs.writeFileSync(target, JSON.stringify(out, null, '\t') + '\n', 'utf8');
console.log('-> ' + target);
