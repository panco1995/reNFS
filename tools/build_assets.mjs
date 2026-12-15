// Build compact runtime assets for reNFS from the exported NFS5 OBJ packages.
// Usage: node tools/build_assets.mjs
//
// Output: generated/*.bin  (fast-loading indexed meshes + ready-to-use UVs/normals)
// Format: magic "RENFSBIN", u32 header length, u32 payload offset, JSON header, payload.
// Every surface stores separate position / normal / uv / index blocks so Godot can
// load them with PackedByteArray.to_vector3_array() etc. without per-vertex GDScript loops.
import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';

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
// Car OBJ: Z up, -Y is the nose, X across. -> Godot: Y up, -Z is the nose.
const carPoint = (v) => [-v[0], v[2], v[1]];
// NFS6 car OBJ: Z up, +Y is the nose, X across (left = -X).
// Rotate -90° about X so +Y becomes -Z and Z becomes +Y; same handedness,
// so triangle winding is preserved.
const carPointNfs6 = (v) => [v[0], v[2], -v[1]];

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
    // 覆盖件（大灯 / 门把手 / 贴花）是独立的平板零件，靠贴图 alpha=0 抠掉空白；
    // 车漆面用同一张图集但 alpha 是烘焙 AO，必须保持不透明。两者拆成不同 surface。
    const surfKey = f.cutout ? `${f.mat}|cutout` : f.mat;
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

// ---------------------------------------------------------------- PNG alpha
// NFS5 车贴图一张图集同时干两件事：alpha=0 的区域是「本该透明」的覆盖件
// （大灯、门把手、贴花这些单独的平板零件），alpha>=77 的区域是车身漆面的
// 烘焙 AO。所以只要按 alpha 裁剪，车身的暗部不会破，而那些平板零件会只剩
// 贴图里真正画了内容的部分。
// 只取 alpha 通道，所以自己解 PNG（无第三方依赖）：8bit，色彩类型 0/2/3/4/6。
function decodePngAlpha(pngPath) {
  if (!fs.existsSync(pngPath)) return null;
  const buf = fs.readFileSync(pngPath);
  if (buf.length < 8 || buf.readUInt32BE(0) !== 0x89504e47) return null;
  let off = 8;
  let width = 0, height = 0, bitDepth = 8, colorType = 6, interlace = 0;
  const idat = [];
  let trns = null;
  while (off + 8 <= buf.length) {
    const len = buf.readUInt32BE(off);
    const type = buf.toString('ascii', off + 4, off + 8);
    const data = buf.subarray(off + 8, off + 8 + len);
    if (type === 'IHDR') {
      width = data.readUInt32BE(0);
      height = data.readUInt32BE(4);
      bitDepth = data[8];
      colorType = data[9];
      interlace = data[12];
    } else if (type === 'IDAT') idat.push(data);
    else if (type === 'tRNS') trns = data;
    else if (type === 'IEND') break;
    off += 12 + len;
  }
  if (!width || !height || interlace !== 0 || bitDepth !== 8) return null;
  const channels = { 0: 1, 2: 3, 3: 1, 4: 2, 6: 4 }[colorType];
  if (!channels) return null;
  const bpp = channels; // 8 bit per channel
  const stride = channels * width;
  const raw = zlib.inflateSync(Buffer.concat(idat));
  const out = Buffer.alloc(height * stride);
  let prev = Buffer.alloc(stride);
  let pos = 0;
  for (let y = 0; y < height; y++) {
    const filter = raw[pos++];
    const line = Buffer.from(raw.subarray(pos, pos + stride));
    pos += stride;
    for (let i = 0; i < stride; i++) {
      const a = i >= bpp ? line[i - bpp] : 0;
      const b = prev[i];
      const c = i >= bpp ? prev[i - bpp] : 0;
      let v = line[i];
      if (filter === 1) v = (v + a) & 0xff;
      else if (filter === 2) v = (v + b) & 0xff;
      else if (filter === 3) v = (v + ((a + b) >> 1)) & 0xff;
      else if (filter === 4) {
        const p = a + b - c;
        const pa = Math.abs(p - a), pb = Math.abs(p - b), pc = Math.abs(p - c);
        v = (v + ((pa <= pb && pa <= pc) ? a : (pb <= pc ? b : c))) & 0xff;
      }
      line[i] = v;
    }
    line.copy(out, y * stride);
    prev = line;
  }
  const alpha = new Uint8Array(width * height);
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      const base = y * stride + x * channels;
      let a = 255;
      if (colorType === 6) a = out[base + 3];
      else if (colorType === 4) a = out[base + 1];
      else if (colorType === 3) a = (trns && out[base] < trns.length) ? trns[out[base]] : 255;
      else if (colorType === 2 && trns) {
        a = (trns[0] === out[base] && trns[1] === out[base + 1] && trns[2] === out[base + 2]) ? trns[3] : 255;
      }
      alpha[y * width + x] = a;
    }
  }
  return { width, height, alpha };
}

// ---------------------------------------------------------------- cars
// 注意：原版的 Ant（可伸缩天线）不在任何车的 allow 里——它带 2 帧动画
// （竖直 / 后倾），静态展示时要么叠成两根、要么剩一根竖杆，干脆不取。
//
// WheelWell（轮拱内衬）也不取：NFS5 把它导成**一整条沿车身侧面延伸的平板**
// （gt1 长 3.60 m、宽 2.04 m），外缘几乎与车皮齐平（gt1：-1.019 vs 车身半宽
// 1.030，356：-0.827 vs 0.856），而翼子板是弧面的 —— 平板就从弧面上穿出来。
// 它的贴图整块都是纯黑（rgb 0,0,0），不是「本该透明」的那种 alpha=0，
// 所以按 alpha 裁剪救不了，只能不取。轮拱内衬本来就是被翼子板挡住的内饰件。
const CAR_DEFS = [
  {
    id: 'gt1', dir: 'assets/NFS5_export/cars/gt1', display: '911 GT1', subtitle: '1997 · 勒芒 GT1 街道版',
    allow: ['Body', 'Bottom', 'DoorOut', 'DoorWindow', 'GtMirror', 'SideMirrorLeft', 'SideMirrorRight', 'Spoiler',
      'Light1', 'Light2', 'Light3', 'Light4', 'Light5', 'Light6', 'Decal', 'DecalR', 'Handle', 'Exhaust', 'License',
      'InteriorGlass', 'InteriorDoorGlass', 'Wiper1a', 'Wiper1b', 'WheelFront', 'WheelRear'],
    wheels: { front: ['WheelFront'], rear: ['WheelRear'] },
    crease: 46,
  },
  {
    id: '356_1', dir: 'assets/NFS5_export/cars/356_1', display: '356 1.5', subtitle: '1950s · 轻量化经典跑车',
    allow: ['Body', 'Roof', 'Bottom', 'HoodOut', 'HoodIn', 'TrunkOut', 'TrunkIn', 'DoorOut', 'DoorWindow',
      'Light1', 'Light2', 'Light3', 'Decal', 'DecalHoodR', 'DecalDoorL', 'DecalDoorR', 'DecalTrunk', 'Handle', 'Exhaust',
      'License', 'Wiper1a', 'InteriorGlass', 'InteriorRoofGlass', 'InteriorDoorGlass', 'WheelFront', 'WheelRear'],
    wheels: { front: ['WheelFront'], rear: ['WheelRear'] },
    crease: 46,
  },
  {
    // 914/4（原版 NFS5 CarModel/914.crp，1.7/1.8/2.0 共用同一模型）
    // Body 里已包含 Light2/3/4 与风挡几何，故不再单独取这些零件。
    id: '914', dir: 'assets/NFS5_export/cars/914', display: '914/4', subtitle: '1974 · 1.8 L 风冷水平对置四缸',
    allow: ['Body', 'Bottom', 'DoorOut', 'DoorWindow', 'HoodIn', 'TrunkIn', 'Handle', 'HeadLight',
      'Decal', 'DecalDoorL', 'DecalDoorR', 'DecalHoodR', 'SideMirrorLeft', 'SkirtF1',
      'Wiper1a', 'Wiper1b', 'Wiper2a', 'Wiper2b', 'License', 'Exhaust', 'WheelFront', 'WheelRear'],
    wheels: { front: ['WheelFront'], rear: ['WheelRear'] },
    crease: 46,
  },
  {
    // 911 Carrera (996)（原版 NFS5 CarModel/996.crp，3.4 硬顶/敞篷共用同一模型）
    // Body/Body1/Body2 是同一车身的三个变体；Cabrio/CabrioUp/CabrioDown 是敞篷顶的三态，
    // 硬顶形态已含在 Body 里，再叠一层会悬在车顶上方，所以只取 Body。
    id: '996', dir: 'assets/NFS5_export/cars/996', display: '911 Carrera', subtitle: '1998 · 3.4 L 风冷水平对置六缸',
    allow: ['Body', 'Bottom', 'DoorOut', 'DoorWindow', 'HoodOut', 'TrunkOut', 'Handle',
      'Light1', 'Light2', 'Light3', 'SkirtF', 'SkirtR', 'SkirtS', 'SideMirror',
      'Wiper1a', 'Wiper1b', 'Wiper2a', 'Wiper2b', 'License', 'Exhaust',
      'InteriorGlass', 'InteriorDoorGlass', 'InteriorRoofGlass', 'BackWindow',
      'MoveSpoiler', 'SpoilerUp', 'WheelFront', 'WheelRear'],
    wheels: { front: ['WheelFront'], rear: ['WheelRear'] },
    crease: 46,
  },
  {
    // NFS6（Hot Pursuit 2）导出的宝马 M5 (E39)。
    // 与 NFS5 的结构差异：对象名形如 hp_0_ALPHA_OPAQUE_RUBBER_WRLShape，
    // hp_ / mp_ / lp_ 是同车的三档 LOD（高 / 中 / 低），不是零件动画；
    // 车身所有零件共用 skin 一张图集，轮子用 wl00（高模）/ wlod（低模）；
    // 混合模式写在 geometry_extra.json 的 objects 里而不是 material.mtl。
    // 这里只取 hp_ 高模（4 个轮子单独成组，刹车片留在车身），
    // mp_26_MIDLOD_BODY 和 lp_20_LOD 是与 hp 零件重叠的整壳替身，不能一起画。
    id: 'm5', dir: 'assets/NFS6_export/cars/m5', display: 'M5', subtitle: '2000 · 4.9 L V8 高性能四门轿车',
    nfs6: true,
    tiers: ['hp'],
    // ADDON_2 / ADDON_3 是车顶上的附加架（位置在车顶上方 0.15 m），不属于原车。
    exclude: ['ADDON_2', 'ADDON_3'],
    wheels: { front: ['WFL', 'WFR'], rear: ['WRL', 'WRR'] },
    crease: 46,
  },
];

function buildCar(def) {
  const objPath = path.join(ROOT, def.dir, 'geometry.obj');
  const meta = JSON.parse(fs.readFileSync(path.join(ROOT, def.dir, 'geometry_extra.json'), 'utf8'));
  const mtl = parseMtl(path.join(ROOT, def.dir, 'material.mtl'));
  const { verts, uvs, objs } = parseObj(objPath, def.nfs6 ? carPointNfs6 : carPoint);
  const bodyFaces = [];
  const wheelGroups = new Map(); // object name -> faces
  const seen = new Set();
  let skippedNoArticle = 0;
  // NFS5：贴图 alpha=0 的区域是「本该透明」的覆盖件（大灯 / 门把手 / 贴花这些
  // 单独的平板零件，悬在车皮外一两厘米）；alpha>=77 的区域是车漆烘焙 AO。
  // 按面采样 alpha，透明的面单独拆到 cutout surface，运行时按 alpha 裁剪 ——
  // 否则这些平板零件会变成一块块浮在车身上的实心方板。
  const alphaCache = new Map();
  const alphaFor = (mat) => {
    if (alphaCache.has(mat)) return alphaCache.get(mat);
    const m = mtl[mat] || {};
    const texRel = m.texture || `assets/${mat}.png`;
    const map = decodePngAlpha(path.join(ROOT, def.dir, texRel));
    alphaCache.set(mat, map);
    return map;
  };
  const BARY = [
    [1, 0, 0], [0, 1, 0], [0, 0, 1],
    [0.5, 0.5, 0], [0.5, 0, 0.5], [0, 0.5, 0.5],
    [1 / 3, 1 / 3, 1 / 3],
    [0.6, 0.2, 0.2], [0.2, 0.6, 0.2], [0.2, 0.2, 0.6],
    [0.4, 0.4, 0.2], [0.4, 0.2, 0.4], [0.2, 0.4, 0.4],
  ];
  const CUTOUT_ALPHA = 16; // alpha 序列是 0 / 77 / 128 / ... / 255，阈值卡在 0 与 AO 之间
  // 玻璃不参与裁剪：NFS5 原版的玻璃确实是透明的，但 reNFS 没有内饰模型，
  // 抠掉玻璃只会让人看进车壳内侧（挡风玻璃变成一片灰）。保持原来的黑玻璃。
  const GLASS_PARTS = new Set(['InteriorGlass', 'InteriorDoorGlass', 'InteriorRoofGlass', 'BackWindow', 'DoorWindow', 'Windshield']);
  const faceIsCutout = (f, part) => {
    if (def.nfs6) return false;
    if (GLASS_PARTS.has(part)) return false;
    const map = alphaFor(f.mat);
    if (!map) return false;
    const A = uvs[f.ta], B = uvs[f.tb], C = uvs[f.tc];
    if (!A || !B || !C) return false;
    for (const [a, b, c] of BARY) {
      const u = A[0] * a + B[0] * b + C[0] * c;
      const v = A[1] * a + B[1] * b + C[1] * c;
      const x = Math.min(map.width - 1, Math.max(0, Math.round(u * map.width)));
      const y = Math.min(map.height - 1, Math.max(0, Math.round(v * map.height)));
      if (map.alpha[y * map.width + x] < CUTOUT_ALPHA) return true;
    }
    return false;
  };
  if (def.nfs6) {
    // NFS6：hp_ 高模 / mp_ 中模 / lp_ 低模，对象名里没有 NFS5 的 aN_LODN_aiN 字段。
    const objInfo = meta.objects || {};
    for (const o of objs) {
      const m = o.name.match(/^(hp|mp|lp)_(\d+)_(?:GEOM_)?(?:ALPHA_(?:OPAQUE|TRANS|ADD)_)?(.+)Shape$/);
      if (!m) { skippedNoArticle++; continue; }
      const [, tier, , rest] = m;
      if (!def.tiers.includes(tier)) continue;
      if (def.exclude && def.exclude.includes(rest)) continue;
      const key = o.name;
      if (seen.has(key)) continue;
      seen.add(key);
      // 材质只有 skin / wl00 / wlod 三个，混合模式来自 geometry_extra.objects。
      const info = objInfo[o.name] || {};
      const blend = info.eaglBlend || 'opaque';
      const baseMat = o.faces.length ? o.faces[0].mat : 'skin';
      let surfMat = baseMat;
      if (blend === 'trans' || blend === 'add') {
        const va = info.eaglVertexAlpha != null ? info.eaglVertexAlpha : (blend === 'add' ? 0.7 : 0.6);
        surfMat = `${baseMat}|${blend}|${va}`;
      }
      const isWheel = /_(WFL|WFR|WRL|WRR)$/.test(rest);
      if (isWheel) {
        const g = wheelGroups.get(o.name) || { name: o.name, base: rest, idx: +m[2], mat: surfMat, faces: [] };
        for (const f of o.faces) g.faces.push({ ...f, mat: surfMat, objName: o.name });
        wheelGroups.set(o.name, g);
      } else {
        for (const f of o.faces) bodyFaces.push({ ...f, mat: surfMat, objName: o.name });
      }
    }
  } else {
    const artByIdx = new Map(meta.nfs5Car.articles.map((a) => [a.index, a]));
    const targetLod = (idx) => {
      const a = artByIdx.get(idx);
      const lods = a && a.lods && a.lods.length ? a.lods : [1];
      return lods.includes(1) ? 1 : Math.min(...lods);
    };
    for (const o of objs) {
      const m = o.name.match(/^(.*)_a(\d+)_LOD(\d+)_ai(\d+)_([A-Za-z0-9_]+)$/);
      if (!m) { skippedNoArticle++; continue; }
      const [, base, idxS, lodS, aiS, mat] = m;
      const idx = +idxS;
      if (!def.allow.includes(base)) continue;
      if (mat.endsWith('_damaged')) continue;
      if (+lodS !== targetLod(idx)) continue;
      // 多帧零件（如 Ant 2 帧、Wiper 6 帧）的文件名后缀 aiN 是动画帧号，
      // 全部取会叠成多份几何（两根天线、扇形雨刮）；只取第 0 帧（静止/初始姿态）。
      if (+aiS !== 0) continue;
      const key = o.name;
      if (seen.has(key)) continue;
      seen.add(key);
      if (def.wheels.front.includes(base) || def.wheels.rear.includes(base)) {
        const g = wheelGroups.get(o.name) || { name: o.name, base, idx, mat, faces: [] };
        for (const f of o.faces) g.faces.push({ ...f, objName: o.name, part: base, cutout: faceIsCutout(f, base) });
        wheelGroups.set(o.name, g);
      } else {
        for (const f of o.faces) bodyFaces.push({ ...f, objName: o.name, part: base, cutout: faceIsCutout(f, base) });
      }
    }
  }
  // NFS6 导出以地面 z=-0.70 为原点，车体整体悬在原点下方；按最低点（轮胎接地面）
  // 平移到 y=0，与其他车「地面即原点」的约定一致（session 直接用轮心装车）。
  if (def.nfs6) {
    let minY = Infinity;
    for (const f of bodyFaces) for (const vi of [f.a, f.b, f.c]) minY = Math.min(minY, verts[vi][1]);
    for (const g of wheelGroups.values()) for (const f of g.faces) for (const vi of [f.a, f.b, f.c]) minY = Math.min(minY, verts[vi][1]);
    if (Number.isFinite(minY) && Math.abs(minY) > 1e-6) {
      for (const v of verts) v[1] -= minY;
      console.log(`  nfs6 ground lift ${(-minY).toFixed(3)}`);
    }
  }
  const bodySurf = buildSurfaces(verts, uvs, bodyFaces, def.crease);
  console.log(`car ${def.id}: body objs=${seen.size - wheelGroups.size} bodyTris=${bodyFaces.length} surfaces=${bodySurf.size} wheelGroups=${wheelGroups.size} skippedObjName=${skippedNoArticle}`);

  const w = new Writer();
  const header = {
    format: 1, kind: 'car', id: def.id, display: def.display, surfaces: [], wheels: [], wheelsMeta: {},
  };
  const addSurfaces = (surfs) => {
    const ids = [];
    for (const matKey of [...surfs.keys()].sort()) {
      const s = surfs.get(matKey);
      if (!s.icount) continue;
      const b = surfaceToBlocks(s);
      // NFS6 的伪材质名是 "base|trans|0.6"（同一张贴图按对象的混合模式分开）；
      // NFS5 多一个 "mat|cutout"（同一张贴图里，按 alpha 拆成不透明与需裁切两份）。
      const parts = matKey.split('|');
      const cutout = parts.includes('cutout');
      const [mat, blend, blendAlphaS] = parts.filter((p) => p !== 'cutout');
      const m = mtl[mat] || {};
      const texRel = m.texture || `assets/${mat}.png`;
      const rec = {
        name: blend ? `${mat}_${blend}` : (cutout ? `${mat}_cutout` : mat),
        texture: 'res://' + path.posix.join(def.dir, texRel).replace(/\\/g, '/'),
        alpha: cutout ? 'cutout' : (def.nfs6 ? (m.alpha || 'opaque') : 'opaque'),
        vcount: s.vcount, icount: s.icount,
        pos: w.add(b.pos), nrm: w.add(b.nrm), uv: w.add(b.uv), idx: w.add(b.idx),
      };
      if (blend) {
        rec.blend = blend;
        rec.blend_alpha = +blendAlphaS;
      }
      ids.push(header.surfaces.length);
      header.surfaces.push(rec);
    }
    return ids;
  };
  header.body = { surfaces: addSurfaces(bodySurf) };

  // wheel groups -> separate meshes centered at the wheel's own bounding box center
  const wheelInfo = [];
  for (const g of wheelGroups.values()) {
    let mn = [1e9, 1e9, 1e9], mx = [-1e9, -1e9, -1e9];
    for (const f of g.faces) for (const vi of [f.a, f.b, f.c]) {
      const v = verts[vi];
      for (let k = 0; k < 3; k++) { mn[k] = Math.min(mn[k], v[k]); mx[k] = Math.max(mx[k], v[k]); }
    }
    const center = [(mn[0] + mx[0]) / 2, (mn[1] + mx[1]) / 2, (mn[2] + mx[2]) / 2];
    // Temporarily shift the source vertices to wheel-local coordinates.
    const saved = new Map();
    for (const f of g.faces) for (const vi of [f.a, f.b, f.c]) {
      if (!saved.has(vi)) {
        saved.set(vi, verts[vi]);
        verts[vi] = [verts[vi][0] - center[0], verts[vi][1] - center[1], verts[vi][2] - center[2]];
      }
    }
    const ws = buildSurfaces(verts, uvs, g.faces, def.crease);
    for (const [vi, v] of saved) verts[vi] = v;
    const surfIds = addSurfaces(ws);
    const isFront = center[2] < 0;
    const side = center[0] < 0 ? 'L' : 'R';
    const radius = Math.max(mx[1] - mn[1], mx[2] - mn[2]) / 2;
    const width = mx[0] - mn[0];
    const info = {
      name: (isFront ? 'F' : 'R') + side, meshIndex: header.wheels.length, axle: isFront ? 'front' : 'rear',
      center: center.map((v) => +v.toFixed(4)), radius: +radius.toFixed(4), width: +width.toFixed(4),
      bounds: { min: mn.map((v) => +v.toFixed(3)), max: mx.map((v) => +v.toFixed(3)) }, source: g.name, surfaces: surfIds,
    };
    header.wheels.push(info);
    wheelInfo.push(info);
  }
  // Wheel visual nodes need their own mesh -> store surface ranges in wheel records.
  // header.surfaces ids: wheel's surface indices are recorded above.
  // Body bounds from included body faces (not wheel-local shifted values; body faces weren't shifted).
  let bmn = [1e9, 1e9, 1e9], bmx = [-1e9, -1e9, -1e9];
  for (const f of bodyFaces) for (const vi of [f.a, f.b, f.c]) {
    const v = verts[vi]; // restored above
    for (let k = 0; k < 3; k++) { bmn[k] = Math.min(bmn[k], v[k]); bmx[k] = Math.max(bmx[k], v[k]); }
  }
  header.bounds = { min: bmn.map((v) => +v.toFixed(4)), max: bmx.map((v) => +v.toFixed(4)) };
  console.log(`  bounds=${JSON.stringify(header.bounds)}`);
  for (const wi of header.wheels) console.log(`  wheel ${wi.name} center=${wi.center} radius=${wi.radius} width=${wi.width} (${wi.source})`);
  const payload = w.concat();
  writeFile(def.id + '.car.bin', header, payload);
}

for (const def of MAP_DEFS) buildMap(def);
for (const def of CAR_DEFS) buildCar(def);
console.log('done.');
