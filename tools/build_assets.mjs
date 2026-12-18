// Build compact runtime map assets for reNFS from the exported NFS5 OBJ packages.
// Usage: node tools/build_assets.mjs
//
// Output: generated/*.map.bin  (fast-loading indexed meshes + ready-to-use UVs/normals)
// Cars come from reNFS-assets GLBs loaded at runtime by scripts/core/car_model.gd.
// Format: magic "RENFSBIN", u32 header length, u32 payload offset, JSON header, payload.
// Every surface stores separate position / normal / uv / index blocks so Godot can
// load them with PackedByteArray.to_vector3_array() etc. without per-vertex GDScript loops.
import fs from 'node:fs';
import path from 'node:path';

const ROOT = path.resolve(import.meta.dirname, '..');
const OUT = path.join(ROOT, 'generated');
fs.mkdirSync(OUT, { recursive: true });

const DEG = Math.PI / 180;

function parseMtl(mtlPath) {
  const out = {};
  if (!fs.existsSync(mtlPath)) return out;
  let cur = null;
  for (const raw of fs.readFileSync(mtlPath, 'utf8').split(/\r?\n/)) {
    const l = raw.trim();
    if (l.startsWith('newmtl ')) {
      cur = { name: l.slice(7).trim(), alpha: 'opaque', texture: null };
      out[cur.name] = cur;
    } else if (!cur) continue;
    else if (l.startsWith('map_Kd ')) cur.texture = l.slice(7).trim();
    else if (l.startsWith('alpha_mode ')) cur.alpha = l.slice(11).trim();
  }
  return out;
}

// Coordinate transforms (both are proper rotations, winding is preserved).
// Map OBJ: Z up, Y along the course. -> Godot: Y up.
const mapPoint = (v) => [v[0], v[2], -v[1]];
function parseObj(objPath, pointFn) {
  const text = fs.readFileSync(objPath, 'utf8');
  const verts = [];
  const uvs = [];
  const objs = [];
  let cur = null;
  let mat = '';
  let lineNo = 0;
  for (const raw of text.split(/\r?\n/)) {
    lineNo++;
    if (raw.charCodeAt(0) === 118) { // 'v'
      if (raw.startsWith('v ')) {
        const p = raw.split(/\s+/);
        verts.push(pointFn([+p[1], +p[2], +p[3]]));
      } else if (raw.startsWith('vt ')) {
        const p = raw.split(/\s+/);
        uvs.push([+p[1], 1.0 - +p[2]]);
      }
    } else if (raw.charCodeAt(0) === 111) { // 'o'
      if (raw.startsWith('o ')) {
        cur = { name: raw.slice(2).trim(), faces: [] };
        objs.push(cur);
      }
    } else if (raw.charCodeAt(0) === 117) { // 'u'
      if (raw.startsWith('usemtl ')) mat = raw.slice(7).trim();
    } else if (raw.charCodeAt(0) === 102) { // 'f'
      if (raw.startsWith('f ') && cur) {
        const toks = raw.split(/\s+/).slice(1);
        const ids = toks.map((t) => {
          const s = t.split('/');
          return [parseInt(s[0], 10) - 1, s[1] ? parseInt(s[1], 10) - 1 : -1];
        });
        // fan triangulation (handles triangles and quads)
        for (let i = 1; i + 1 < ids.length; i++) {
          cur.faces.push({ a: ids[0][0], b: ids[i][0], c: ids[i + 1][0], ta: ids[0][1], tb: ids[i][1], tc: ids[i + 1][1], mat });
        }
      }
    }
  }
  return { verts, uvs, objs };
}

function faceNormal(A, B, C) {
  const ux = B[0] - A[0], uy = B[1] - A[1], uz = B[2] - A[2];
  const vx = C[0] - A[0], vy = C[1] - A[1], vz = C[2] - A[2];
  return [uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx];
}

// Builds indexed-with-split-corners triangle data grouped per material.
// Returns { surfaces: Map<mat, {pos:[], nrm:[], uv:[], idx:[]}>, stats }
function buildSurfaces(verts, uvs, faces, creaseDeg, opts = {}) {
  const nFace = faces.length;
  const fn = new Array(nFace);
  const flipped = new Uint8Array(nFace);
  const adj = new Map(); // vertex index -> array of [faceIdx]
  for (let i = 0; i < nFace; i++) {
    const f = faces[i];
    // Godot's front faces use clockwise winding: our OBJ triangles are CCW, so
    // reverse them (A, C, B) and derive normals from the reversed order.
    let n = faceNormal(verts[f.a], verts[f.c], verts[f.b]);
    // The NFS5 map export has its ground/terrain sheets wound upside-down.
    // Orient near-horizontal faces upward so sunlight and normals are correct.
    if (opts.orientUp) {
      const l = Math.hypot(n[0], n[1], n[2]);
      if (l > 1e-12 && n[1] < -0.35 * l) {
        n = [-n[0], -n[1], -n[2]];
        flipped[i] = 1;
      }
    }
    fn[i] = n;
    for (const v of [f.a, f.b, f.c]) {
      let arr = adj.get(v);
      if (!arr) { arr = []; adj.set(v, arr); }
      arr.push(i);
    }
  }
  const cosLimit = Math.cos(creaseDeg * DEG);
  const surfaces = new Map();
  const cornerKey = new Map();
  const getSurf = (key) => {
    let s = surfaces.get(key);
    if (!s) { s = { pos: [], nrm: [], uv: [], idx: [], vcount: 0, icount: 0 }; surfaces.set(key, s); }
    return s;
  };
  const pushCorner = (s, vIdx, tIdx, nx, ny, nz, cacheKey) => {
    let id = cornerKey.get(cacheKey);
    if (id !== undefined) return id;
    const v = verts[vIdx];
    const uv = tIdx >= 0 && tIdx < uvs.length ? uvs[tIdx] : [0, 0];
    s.pos.push(v[0], v[1], v[2]);
    s.nrm.push(nx, ny, nz);
    s.uv.push(uv[0], uv[1]);
    id = s.vcount++;
    cornerKey.set(cacheKey, id);
    return id;
  };
  for (let i = 0; i < nFace; i++) {
    const f = faces[i];
    const surfKey = f.mat;
    const s = getSurf(surfKey);
    const n = fn[i];
    const len = Math.hypot(n[0], n[1], n[2]);
    if (len < 1e-12) continue;
    const fnx = n[0] / len, fny = n[1] / len, fnz = n[2] / len;
    const corners = [[f.a, f.ta], [f.b, f.tb], [f.c, f.tc]];
    const ids = [];
    for (const [vIdx, tIdx] of corners) {
      let ax = 0, ay = 0, az = 0;
      for (const fi of adj.get(vIdx)) {
        const m = fn[fi];
        const ml = Math.hypot(m[0], m[1], m[2]);
        if (ml < 1e-12) continue;
        if ((m[0] * fnx + m[1] * fny + m[2] * fnz) / ml >= cosLimit) {
          ax += m[0]; ay += m[1]; az += m[2];
        }
      }
      const al = Math.hypot(ax, ay, az);
      if (al < 1e-12) { ax = fnx; ay = fny; az = fnz; }
      else { ax /= al; ay /= al; az /= al; }
      // Quantise normal in cache key so identical smooth normals share vertices.
      const nxq = Math.round(ax * 2000), nyq = Math.round(ay * 2000), nzq = Math.round(az * 2000);
      ids.push(pushCorner(s, vIdx, tIdx, ax, ay, az, `${surfKey}|${vIdx}|${tIdx}|${nxq}|${nyq}|${nzq}`));
    }
    if (flipped[i]) s.idx.push(ids[0], ids[2], ids[1]);
    else s.idx.push(ids[0], ids[1], ids[2]);
    s.icount += 3;
  }
  for (const s of surfaces.values()) if (s.icount === 0) surfaces.delete(s);
  return surfaces;
}

class Writer {
  constructor() { this.chunks = []; this.size = 0; }
  add(buf, align = 16) {
    const pad = (align - (this.size % align)) % align;
    if (pad) { this.chunks.push(Buffer.alloc(pad)); this.size += pad; }
    const off = this.size;
    this.chunks.push(buf); this.size += buf.length;
    return off;
  }
  concat() { return Buffer.concat(this.chunks, this.size); }
}

function surfaceToBlocks(s) {
  const pos = Buffer.from(new Float32Array(s.pos).buffer);
  const nrm = Buffer.from(new Float32Array(s.nrm).buffer);
  const uv = Buffer.from(new Float32Array(s.uv).buffer);
  const idx = Buffer.from(new Uint32Array(s.idx).buffer);
  return { pos, nrm, uv, idx };
}

function writeBin(kind, id, surfaces, extra = {}) {
  const w = new Writer();
  const header = { format: 1, kind, id, surfaces: [], ...extra };
  const sortedMats = [...surfaces.keys()].sort();
  // optional callback to annotate surface headers
  for (const mat of sortedMats) {
    const s = surfaces.get(mat);
    if (!s.icount) continue;
    const b = surfaceToBlocks(s);
    const rec = {
      name: mat, vcount: s.vcount, icount: s.icount,
      pos: w.add(b.pos), nrm: w.add(b.nrm), uv: w.add(b.uv), idx: w.add(b.idx),
    };
    header.surfaces.push(rec);
  }
  if (extra.collisionBlock) {
    // extra.collisionBlock is handled by caller via closures; placeholder
  }
  const payload = w.concat();
  return { header, payload };
}

// ---------------------------------------------------------------- maps
const MAP_DEFS = [
  { id: 'autobahn', dir: 'assets/NFS5_export/maps/autobahn', display: 'AUTOBAHN', subtitle: '德国高速公路' },
  { id: 'alps', dir: 'assets/NFS5_export/maps/alps', display: 'ALPS', subtitle: '阿尔卑斯山道' },
  { id: 'canyon', dir: 'assets/NFS5_export/maps/canyon', display: 'CANYON', subtitle: '峡谷公路' },
  { id: 'castle', dir: 'assets/NFS5_export/maps/castle', display: 'CASTLE', subtitle: '城堡赛道' },
  { id: 'coastal', dir: 'assets/NFS5_export/maps/coastal', display: 'COASTAL', subtitle: '海岸公路' },
  { id: 'farmland', dir: 'assets/NFS5_export/maps/farmland', display: 'FARMLAND', subtitle: '农田赛道' },
  { id: 'foothills', dir: 'assets/NFS5_export/maps/foothills', display: 'FOOTHILLS', subtitle: '丘陵小道' },
  { id: 'forest', dir: 'assets/NFS5_export/maps/forest', display: 'FOREST', subtitle: '森林小径' },
  { id: 'industrial', dir: 'assets/NFS5_export/maps/industrial', display: 'INDUSTRIAL', subtitle: '工业区' },
  { id: 'monaco1', dir: 'assets/NFS5_export/maps/monaco1', display: 'MONACO I', subtitle: '蒙地卡罗赛道' },
  { id: 'monaco2', dir: 'assets/NFS5_export/maps/monaco2', display: 'MONACO II', subtitle: '蒙地卡罗赛道' },
  { id: 'monaco3', dir: 'assets/NFS5_export/maps/monaco3', display: 'MONACO III', subtitle: '蒙地卡罗赛道' },
  { id: 'monaco4', dir: 'assets/NFS5_export/maps/monaco4', display: 'MONACO IV', subtitle: '蒙地卡罗赛道' },
  { id: 'monaco5', dir: 'assets/NFS5_export/maps/monaco5', display: 'MONACO V', subtitle: '蒙地卡罗赛道' },
  { id: 'skidpad', dir: 'assets/NFS5_export/maps/skidpad', display: 'SKIDPAD', subtitle: '甩尾练习场' },
];

function buildMap(def) {
  const objPath = path.join(ROOT, def.dir, 'geometry.obj');
  const mtl = parseMtl(path.join(ROOT, def.dir, 'material.mtl'));
  const { verts, uvs, objs } = parseObj(objPath, mapPoint);
  const allFaces = [];
  for (const o of objs) for (const f of o.faces) allFaces.push(f);
  const surfaces = buildSurfaces(verts, uvs, allFaces, 58, { orientUp: true });
  const w = new Writer();
  const header = { format: 1, kind: 'map', id: def.id, display: def.display, surfaces: [] };
  for (const mat of [...surfaces.keys()].sort()) {
    const s = surfaces.get(mat);
    if (!s.icount) continue;
    const b = surfaceToBlocks(s);
    const m = mtl[mat] || {};
    let texRel = m.texture || `textures/${mat}.png`;
    const texAbs = path.join(ROOT, def.dir, texRel);
    const exists = fs.existsSync(texAbs);
    if (!exists) console.warn(`  [warn] missing texture for ${def.id}/${mat}: ${texRel}`);
    header.surfaces.push({
      name: mat, texture: 'res://' + path.posix.join(def.dir, texRel).replace(/\\/g, '/'),
      alpha: m.alpha || 'opaque', vcount: s.vcount, icount: s.icount,
      pos: w.add(b.pos), nrm: w.add(b.nrm), uv: w.add(b.uv), idx: w.add(b.idx), missing: !exists,
    });
  }
  // Collision: expanded triangle list (3 positions per triangle) for direct to_vector3_array().
  const col = [];
  let triCount = 0;
  for (const [mat, s] of surfaces) {
    const m = mtl[mat] || {};
    // Skip alpha-blended decorative sheets which should not block the car.
    if ((m.alpha || 'opaque') === 'blend') continue;
    for (let i = 0; i < s.idx.length; i++) {
      const k = s.idx[i] * 3;
      col.push(s.pos[k], s.pos[k + 1], s.pos[k + 2]);
    }
    triCount += s.icount / 3;
  }
  const colBuf = Buffer.from(new Float32Array(col).buffer);
  header.collision = { offset: w.add(colBuf), length: colBuf.length, triangles: triCount };
  // Road-only bounds (useful for map thumbnails / spawn overview).
  {
    const rmin = [1e9, 1e9, 1e9], rmax = [-1e9, -1e9, -1e9];
    for (const [mat, s] of surfaces) {
      if (!/^rd/.test(mat)) continue;
      for (let i = 0; i < s.pos.length; i += 3) {
        for (let k = 0; k < 3; k++) {
          rmin[k] = Math.min(rmin[k], s.pos[i + k]);
          rmax[k] = Math.max(rmax[k], s.pos[i + k]);
        }
      }
    }
    header.road_bounds = { min: rmin.map((v) => +v.toFixed(1)), max: rmax.map((v) => +v.toFixed(1)) };
  }
  const payload = w.concat();
  writeFile(def.id + '.map.bin', header, payload);
  let min = [1e9, 1e9, 1e9], max = [-1e9, -1e9, -1e9];
  for (const v of verts) for (let k = 0; k < 3; k++) { min[k] = Math.min(min[k], v[k]); max[k] = Math.max(max[k], v[k]); }
  console.log(`map ${def.id}: objs=${objs.length} tris=${allFaces.length} surfaces=${header.surfaces.length} collisionTris=${triCount} bounds=${JSON.stringify(min.map(v => +v.toFixed(1)))}..${JSON.stringify(max.map(v => +v.toFixed(1)))}`);
  return { min, max };
}

function writeFile(name, header, payload) {
  const headerJson = Buffer.from(JSON.stringify(header), 'utf8');
  // Layout: 8-byte magic, u32 header length, u32 payload offset, JSON header, padding, payload.
  const head = Buffer.alloc(16);
  head.write('RENFSBIN', 0, 'ascii');
  head.writeUInt32LE(headerJson.length, 8);
  const padTo = (16 - ((16 + headerJson.length) % 16)) % 16;
  const pad = Buffer.alloc(padTo);
  const payloadOffset = 16 + headerJson.length + padTo;
  head.writeUInt32LE(payloadOffset, 12);
  const file = Buffer.concat([head, headerJson, pad, payload]);
  fs.writeFileSync(path.join(OUT, name), file);
  console.log(`  -> generated/${name} (${(file.length / 1024 / 1024).toFixed(2)} MB)`);
}

for (const def of MAP_DEFS) buildMap(def);
console.log('done.');
