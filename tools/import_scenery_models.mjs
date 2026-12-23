// Imports the models of the scenery assets into the game.
//
// The Kenney archives are the upstream source; this script picks the pieces
// the track generator needs out of them, renames them to names the game can
// use, and writes down where every file came from.
//
//   node tools/import_scenery_models.mjs
//
// The selection lives in the table below.  Every entry says which archive it
// comes from, where inside that archive it sits, the name it gets here, the
// group it belongs to, and the scale that puts it at the right size in
// metres.
//
// The scale is the one thing that is not obvious.  Kenney's packs are not in
// metres: a road tile of the City Kit is one unit wide and a street lamp is
// 0.6 units tall.  The City Kit wants a factor of 10 (a 1 m tile becomes a
// 10 m road, which is exactly the width our tracks use).  The Nature Kit
// wants a factor per kind: the trees at 8 (an oak becomes 9.8 m tall), the
// bushes at 3, the grass tufts at 2.5, the rocks at 4.

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { execFileSync } from 'node:child_process';
import crypto from 'node:crypto';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const OUT = path.join(ROOT, 'assets', 'scenery');
const PACKS = path.join(OUT, 'packs');

// The archive each pack came from, and the folder inside it that holds the
// models.  The City Kit packs keep them in "GLB format", the Nature Kit in
// "GLTF format".
const PACK_INFO = {
  nature_kit: { dir: 'Models/GLTF format/', license: 'License.txt' },
  city_roads: { dir: 'Models/GLB format/', license: 'License.txt' },
  city_commercial: { dir: 'Models/GLB format/', license: 'License.txt' },
  city_suburban: { dir: 'Models/GLB format/', license: 'License.txt' },
  city_industrial: { dir: 'Models/GLB format/', license: 'License.txt' },
};

// The selection.  { pack, from, name, group, kind, scale }
const SELECT = [];

// The vegetation: the trees, the bushes, the grass and the rocks.
const NATURE = [
  ['tree_cone', 'tree_spruce_a', 'tree', 8],
  ['tree_pineTallA_detailed', 'tree_spruce_b', 'tree', 8],
  ['tree_pineRoundA', 'tree_pine_a', 'tree', 8],
  ['tree_pineDefaultA', 'tree_pine_b', 'tree', 8],
  ['tree_oak', 'tree_oak', 'tree', 8],
  ['tree_detailed', 'tree_broad_a', 'tree', 8],
  ['tree_tall', 'tree_broad_b', 'tree', 8],
  // tree_palm is a BlendKit model now (tools/import_bk_assets.mjs): the Kenney
  // palm and the small grass tuft are gone from this table, and grass_b with
  // them — the grass pool is one model.
  ['tree_palmBend', 'tree_palm_bend', 'tree', 8],
  ['tree_default_fall', 'tree_autumn', 'tree', 8],
  ['plant_bush', 'bush_a', 'bush', 3],
  ['plant_bushDetailed', 'bush_b', 'bush', 3],
  ['plant_bushLarge', 'bush_c', 'bush', 3],
  ['rock_largeA', 'rock_a', 'rock', 4],
  ['rock_smallA', 'rock_b', 'rock', 4],
  ['rock_tallA', 'rock_c', 'rock', 4],
  ['stump_old', 'wood_stump', 'wood', 3],
  ['log', 'wood_log', 'wood', 3],
  ['flower_redA', 'flower_a', 'flower', 2],
  ['flower_yellowA', 'flower_b', 'flower', 2],
];
for (const [from, name, kind, scale] of NATURE) {
  SELECT.push({ pack: 'nature_kit', from, name, group: 'vegetation', kind, scale });
}

// The things that stand on the edge of the road.
const ROADS = [
  ['construction-barrier', 'barrier_new_jersey'],
  ['road-straight-barrier', 'barrier_straight'],
  ['road-curve-barrier', 'barrier_curve'],
  ['construction-fence', 'fence_construction'],
  ['construction-cone', 'cone'],
  ['light-curved', 'lamp_curved'],
  ['light-square', 'lamp_square'],
  ['road-sign-stop', 'sign_stop'],
  ['road-sign-warning', 'sign_warning'],
  ['sign-highway', 'sign_highway'],
  ['bridge-pillar', 'bridge_pier'],
  ['bridge-pillar-wide', 'bridge_pier_wide'],
  ['electricity-pole', 'pole'],
  ['traffic-light', 'traffic_light'],
  ['dumpster', 'dumpster'],
];
for (const [from, name] of ROADS) {
  SELECT.push({ pack: 'city_roads', from, name, group: 'structures', kind: 'prop', scale: 10 });
}

// The buildings: the city ones, the village ones and the industrial ones.
// Kenney names them after the letters: building-a … building-n.
function series(count, prefix, letter = 'a') {
  const out = [];
  for (let i = 0; i < count; i++) {
    out.push(`${prefix}${String.fromCharCode(letter.charCodeAt(0) + i)}`);
  }
  return out;
}
for (const [from, name] of series(14, 'building-').map((s, i) => [s, `building_${String(i + 1).padStart(2, '0')}`])) {
  SELECT.push({ pack: 'city_commercial', from, name, group: 'buildings', kind: 'building', scale: 10 });
}
for (const [from, name] of series(5, 'building-skyscraper-').map((s, i) => [s, `tower_${String(i + 1).padStart(2, '0')}`])) {
  SELECT.push({ pack: 'city_commercial', from, name, group: 'buildings', kind: 'building', scale: 10 });
}
for (const [from, name] of series(21, 'building-type-').map((s, i) => [s, `house_${String(i + 1).padStart(2, '0')}`])) {
  SELECT.push({ pack: 'city_suburban', from, name, group: 'houses', kind: 'building', scale: 10 });
}
for (const [from, name] of [['fence', 'fence_wood'], ['tree-large', 'tree_village_large'], ['tree-small', 'tree_village_small']]) {
  SELECT.push({ pack: 'city_suburban', from, name, group: 'houses', kind: 'prop', scale: 10 });
}
for (const [from, name] of series(20, 'building-').map((s, i) => [s, `industrial_${String(i + 1).padStart(2, '0')}`])) {
  SELECT.push({ pack: 'city_industrial', from, name, group: 'industrial', kind: 'building', scale: 10 });
}

// Pulls one file out of an archive.
function unzip(zip, entry, dest) {
  fs.mkdirSync(path.dirname(dest), { recursive: true });
  const buf = execFileSync('unzip', ['-p', '-o', zip, entry], {
    stdio: ['ignore', 'pipe', 'pipe'],
    maxBuffer: 64 * 1024 * 1024,
  });
  fs.writeFileSync(dest, buf);
  return buf;
}

const entries = [];
const missing = [];
const groups = new Map();

for (const sel of SELECT) {
  const info = PACK_INFO[sel.pack];
  const zip = path.join(PACKS, `${sel.pack}.zip`);
  if (!fs.existsSync(zip)) throw new Error(`缺少素材包 ${sel.pack}.zip —— 先跑 fetch_scenery_assets.mjs packs`);
  const entry = `${info.dir}${sel.from}.glb`;
  const dest = path.join(OUT, 'models', sel.group, `${sel.name}.glb`);
  let buf;
  try {
    buf = unzip(zip, entry, dest);
  } catch (err) {
    missing.push(`${sel.pack}: ${entry}`);
    continue;
  }
  if (!buf || buf.length === 0) {
    missing.push(`${sel.pack}: ${entry}`);
    continue;
  }
  groups.set(sel.pack, sel.group);
  entries.push({
    kind: 'model',
    id: sel.name,
    name: `${sel.group}/${sel.name}.glb`,
    group: sel.group,
    model_kind: sel.kind,
    scale: sel.scale,
    upstream: `${sel.pack}/${entry}`,
    license: 'CC0 1.0 (Kenney)',
    bytes: buf.length,
    sha256: crypto.createHash('sha256').update(buf).digest('hex'),
  });
}

if (missing.length) {
  throw new Error(`素材包里没有这些文件：\n  ${missing.join('\n  ')}`);
}

// The City Kit models point at a palette texture next to them.  Each pack has
// its own, so every group gets the one of the pack it came from.
for (const [pack, group] of groups) {
  const info = PACK_INFO[pack];
  if (pack === 'nature_kit') continue;
  const entry = `${info.dir}Textures/colormap.png`;
  const dest = path.join(OUT, 'models', group, 'Textures', 'colormap.png');
  try {
    unzip(path.join(PACKS, `${pack}.zip`), entry, dest);
  } catch {
    console.log(`  （${pack} 没有 ${entry}）`);
  }
}

// The licenses of the archives, next to the files they cover.
for (const [pack, info] of Object.entries(PACK_INFO)) {
  const zip = path.join(PACKS, `${pack}.zip`);
  if (!fs.existsSync(zip)) continue;
  const dest = path.join(OUT, 'licenses', `kenney_${pack}.txt`);
  fs.mkdirSync(path.dirname(dest), { recursive: true });
  unzip(zip, info.license, dest);
}

// The manifest: the textures first, then the models.
const manifestPath = path.join(OUT, 'MANIFEST.json');
const manifest = fs.existsSync(manifestPath)
  ? JSON.parse(fs.readFileSync(manifestPath, 'utf8'))
  : { license: 'CC0 1.0', entries: [] };
// The BlendKit models (tools/import_bk_assets.mjs) are kept: this script only
// owns the Kenney ones.
const kept = manifest.entries.filter(
  (e) => e.kind !== 'model' || String(e.upstream || '').startsWith('bk_assets/'),
);
manifest.entries = [...kept, ...entries].sort((a, b) => a.name.localeCompare(b.name));
fs.writeFileSync(manifestPath, `${JSON.stringify(manifest, null, 2)}\n`);

const byGroup = {};
for (const e of entries) byGroup[e.group] = (byGroup[e.group] || 0) + 1;
console.log(`导入 ${entries.length} 个模型：`);
for (const [g, n] of Object.entries(byGroup)) console.log(`  ${g}: ${n}`);
console.log(`清单：assets/scenery/MANIFEST.json（${manifest.entries.length} 条）`);
