// Imports the BlendKit models the scenery uses into the game.
//
//   node tools/import_bk_assets.mjs
//
// BlendKit downloads land in bk_assets/ (the folder the desktop client writes
// them to).  That is a staging area, not something the game reads: a download
// is named after the shop listing, carries the textures half outside the GLB
// and the order file the client keeps next to it.  This script picks the one
// GLB out of a download, copies it in under the name the game knows it by,
// and writes down where it came from.
//
// The Kenney import (tools/import_scenery_models.mjs) and this one share one
// manifest: both keep the entries they do not own, so re-running either does
// not undo the other.
//
// The GLBs have their textures embedded (glTF images as buffer views), so the
// .webp files next to them in bk_assets/ are not copied.  One table entry per
// model:
//
//   slug   the folder (and file prefix) in bk_assets/models/
//   id     the name the game and the track YAML use
//   group  the folder under assets/scenery/models/
//   kind   model_kind: tree / bush / grass / rock ...
//   scale  the factor that puts the download at its size in metres
//
// The scale is measured against the bounds of the download:
//
//   palm-tree-medium-dense   15.29 units tall → ×0.8 ≈ 12.2 m, the height the
//                            Kenney palm it replaces stood at (×8 = 12.1 m)
//   uncut-summer-grass-     0.132 units tall → ×4.8 ≈ 0.63 m, the height of
//     for-scettering         a grass tuft (TrackScatter.KINDS["grass"] = 0.6 m)
//
// A download that is not in the table stays in bk_assets/ untouched: a model
// only enters the game once it is listed here with a name the tracks can use.

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import crypto from 'node:crypto';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const OUT = path.join(ROOT, 'assets', 'scenery');
const BK_MODELS = path.join(ROOT, 'bk_assets', 'models');

// The upstream is the user's own BlendKit library: the licence depends on the
// listing it was bought on, so the text has to come with the download.  Put it
// under assets/scenery/licenses/ when it arrives.
const LICENSE = 'BlendKit（用户提供）';

// The selection.  { slug, id, group, kind, scale }
const MODELS = [
  { slug: 'palm-tree-medium-dense', id: 'tree_palm', group: 'vegetation', kind: 'tree', scale: 0.8 },
  { slug: 'uncut-summer-grass-for-scettering', id: 'grass_a', group: 'vegetation', kind: 'grass', scale: 4.8 },
];

// Models that are gone: their manifest entry is dropped so the compiler can no
// longer resolve the name (the files are removed by hand).  grass_b was the
// second, larger Kenney tuft — the grass pool is one model now.
const RETIRED = ['grass_b'];

/// The GLB of a download: <slug>_gltf_godot.glb when the client named it that
/// way, otherwise the only .glb in the folder.
function findGlb(slug) {
  const dir = path.join(BK_MODELS, slug);
  if (!fs.existsSync(dir)) {
    throw new Error(`bk_assets/models 里没有 ${slug}/ —— 先在 BlendKit 客户端下载这个模型`);
  }
  const named = path.join(dir, `${slug}_gltf_godot.glb`);
  if (fs.existsSync(named)) return named;
  const glbs = fs
    .readdirSync(dir)
    .filter((f) => f.toLowerCase().endsWith('.glb'))
    .sort();
  if (glbs.length === 1) return path.join(dir, glbs[0]);
  if (glbs.length === 0) throw new Error(`${slug}/ 里没有 .glb 文件`);
  throw new Error(`${slug}/ 里有多个 .glb，请在脚本的表格里写明用哪个：${glbs.join(', ')}`);
}

const manifestPath = path.join(OUT, 'MANIFEST.json');
const manifest = fs.existsSync(manifestPath)
  ? JSON.parse(fs.readFileSync(manifestPath, 'utf8'))
  : { license: '', entries: [] };

const entries = [];
for (const sel of MODELS) {
  const src = findGlb(sel.slug);
  const buf = fs.readFileSync(src);
  const dest = path.join(OUT, 'models', sel.group, `${sel.id}.glb`);
  fs.mkdirSync(path.dirname(dest), { recursive: true });
  fs.writeFileSync(dest, buf);
  const upstream = path.relative(ROOT, src).split(path.sep).join('/');
  entries.push({
    kind: 'model',
    id: sel.id,
    name: `${sel.group}/${sel.id}.glb`,
    group: sel.group,
    model_kind: sel.kind,
    scale: sel.scale,
    upstream,
    license: LICENSE,
    bytes: buf.length,
    sha256: crypto.createHash('sha256').update(buf).digest('hex'),
  });
  console.log(`  ${sel.id} ← ${upstream}（${Math.round(buf.length / 1024)} KB，scale ${sel.scale}）`);
}

// The entries this script owns are the ones it just wrote plus the retired
// ones; everything else (the textures, the packs, the Kenney models) is left
// exactly as it was.
const owned = new Set([...entries.map((e) => e.id), ...RETIRED]);
const kept = manifest.entries.filter((e) => !(e.kind === 'model' && owned.has(e.id)));
manifest.entries = [...kept, ...entries].sort((a, b) => a.name.localeCompare(b.name));
manifest.license =
  '逐条见 entries[].license —— 贴图与 Kenney 模型 CC0 1.0，BlendKit 模型为用户提供的素材';
fs.writeFileSync(manifestPath, `${JSON.stringify(manifest, null, 2)}\n`);

const models = manifest.entries.filter((e) => e.kind === 'model').length;
console.log(`清单：assets/scenery/MANIFEST.json（${manifest.entries.length} 条，其中模型 ${models} 个）`);

// The retired files are removed by hand — say so when one is still there.
for (const id of RETIRED) {
  const groups = fs.readdirSync(path.join(OUT, 'models'));
  for (const group of groups) {
    const file = path.join(OUT, 'models', group, `${id}.glb`);
    if (fs.existsSync(file)) {
      console.log(`  提示：${id} 已从清单移除，文件还可以删掉：assets/scenery/models/${group}/${id}.glb`);
    }
  }
}
