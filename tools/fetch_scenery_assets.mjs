// Fetches the scenery art assets from their upstream sources.
//
// The sources are all CC0: Poly Haven for the PBR textures, Kenney for the
// low-poly props and the buildings.  Nothing here is authored in this
// repository — this script only downloads what the track generator needs and
// writes down where every file came from.
//
//   node tools/fetch_scenery_assets.mjs textures   # PBR texture sets
//   node tools/fetch_scenery_assets.mjs packs      # the Kenney archives
//   node tools/fetch_scenery_assets.mjs all
//
// The texture sets land in assets/scenery/textures/<name>/ as three JPGs:
//
//   <name>_albedo.jpg   the base colour
//   <name>_normal.jpg   the tangent-space normal (OpenGL convention)
//   <name>_orm.jpg      AO / roughness / metallic, packed (Godot's ORM layout)
//
// The archives land in assets/scenery/packs/ — they are the raw upstream
// downloads, kept so the selection in tools/import_scenery_models.mjs can be
// re-run without hitting the network again.

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import crypto from 'node:crypto';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const OUT = path.join(ROOT, 'assets', 'scenery');
const UA = 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Safari/537.36';

// The texture sets the track generator asks for.  The keys are the names the
// track descriptions use; the values are the upstream asset ids.
const TEXTURES = {
  // the road surface
  asphalt: 'asphalt_02',
  asphalt_wet: 'asphalt_pit_lane',
  asphalt_old: 'asphalt_03',
  road_damaged: 'road_damaged',
  // the shoulder
  gravel: 'gravel',
  // the ground around the road
  grass: 'grass_ground',
  grass_tuft: 'leafy_grass',
  dirt: 'dirt',
  rock: 'rock_wall',
  rock_ground: 'rock_ground',
  cliff: 'aerial_rocks_02',
  pebbles: 'pebbles',
  snow: 'snow_02',
  moss: 'mossy_rock',
  // the tunnel
  concrete: 'concrete_floor_03',
  tiles: 'floor_tiles_09',
  // the structures
  metal: 'metal_plate',
  // the buildings
  brick: 'brick_wall_02',
  plaster: 'grey_plaster',
  planks: 'dark_planks',
  roof_tiles: 'clay_roof_tiles',
};

// The Kenney archives.  Every one of them is CC0 1.0.
const PACKS = {
  nature_kit: 'https://opengameart.org/sites/default/files/Nature%20Kit%20%282.1%29.zip',
  city_roads: 'https://opengameart.org/sites/default/files/kenney_city-kit-roads_2.2.zip',
  city_commercial: 'https://opengameart.org/sites/default/files/kenney_city-kit-commercial_2.1.zip',
  city_suburban: 'https://opengameart.org/sites/default/files/kenney_city-kit-suburban_2.0.zip',
  city_industrial: 'https://opengameart.org/sites/default/files/kenney_city-kit-industrial_2.0.zip',
};

// The channels of a Poly Haven texture, and the name they take here.
const CHANNELS = [
  ['Diffuse', 'albedo', 'jpg'],
  ['nor_gl', 'normal', 'jpg'],
  ['arm', 'orm', 'jpg'],
];

async function grab(url, dest) {
  const res = await fetch(url, { headers: { 'User-Agent': UA } });
  if (!res.ok) throw new Error(`${res.status} ${res.statusText} — ${url}`);
  const buf = Buffer.from(await res.arrayBuffer());
  fs.mkdirSync(path.dirname(dest), { recursive: true });
  fs.writeFileSync(dest, buf);
  return buf;
}

// Downloads a file unless it is already there.  The upstream size is the
// check: a file of the right size is the right file.  A size below zero means
// "there is no size to check" — the archives are stable, so being there is
// enough.
async function grabOnce(url, dest, size) {
  if (fs.existsSync(dest) && (size < 0 || fs.statSync(dest).size === size)) {
    return fs.readFileSync(dest);
  }
  return grab(url, dest);
}

async function fetchTextures() {
  const manifest = [];
  for (const [name, id] of Object.entries(TEXTURES)) {
    const res = await fetch(`https://api.polyhaven.com/files/${id}`, {
      headers: { 'User-Agent': UA },
    });
    if (!res.ok) throw new Error(`贴图 ${id} 的文件清单取不到：${res.status}`);
    const files = await res.json();
    const dir = path.join(OUT, 'textures', name);
    for (const [chan, suffix, ext] of CHANNELS) {
      const bucket = files[chan];
      if (!bucket || !bucket['1k'] || !bucket['1k'][ext]) {
        throw new Error(`贴图 ${id} 没有 ${chan} 通道`);
      }
      const file = bucket['1k'][ext];
      const dest = path.join(dir, `${name}_${suffix}.${ext}`);
      const buf = await grabOnce(file.url, dest, file.size);
      manifest.push({
        kind: 'texture',
        name: `${name}_${suffix}.${ext}`,
        set: name,
        upstream: `https://polyhaven.com/a/${id}`,
        file: `https://api.polyhaven.com/files/${id} → ${file.url}`,
        license: 'CC0 1.0',
        bytes: buf.length,
        sha256: crypto.createHash('sha256').update(buf).digest('hex'),
      });
      process.stdout.write(`  ${name}/${suffix}  ${(buf.length / 1e6).toFixed(2)} MB\n`);
    }
  }
  return manifest;
}

async function fetchPacks() {
  const manifest = [];
  for (const [name, url] of Object.entries(PACKS)) {
    const dest = path.join(OUT, 'packs', `${name}.zip`);
    const buf = await grabOnce(url, dest, -1);
    manifest.push({
      kind: 'pack',
      name: `${name}.zip`,
      upstream: url,
      license: 'CC0 1.0 (Kenney)',
      bytes: buf.length,
      sha256: crypto.createHash('sha256').update(buf).digest('hex'),
    });
    process.stdout.write(`  ${name}.zip  ${(buf.length / 1e6).toFixed(2)} MB\n`);
  }
  return manifest;
}

const what = process.argv[2] || 'all';
const entries = [];
if (what === 'textures' || what === 'all') {
  console.log('贴图（Poly Haven，CC0）：');
  entries.push(...(await fetchTextures()));
}
if (what === 'packs' || what === 'all') {
  console.log('素材包（Kenney，CC0）：');
  entries.push(...(await fetchPacks()));
}

// The manifest grows: the texture sets and the archives are listed, and the
// imported models are added by tools/import_scenery_models.mjs.
const manifestPath = path.join(OUT, 'MANIFEST.json');
let manifest = { license: 'CC0 1.0', entries: [] };
if (fs.existsSync(manifestPath)) {
  manifest = JSON.parse(fs.readFileSync(manifestPath, 'utf8'));
}
const kept = manifest.entries.filter((e) => !entries.some((n) => n.name === e.name));
manifest.entries = [...kept, ...entries].sort((a, b) => a.name.localeCompare(b.name));
fs.mkdirSync(OUT, { recursive: true });
fs.writeFileSync(manifestPath, `${JSON.stringify(manifest, null, 2)}\n`);
console.log(`\n清单：${path.relative(ROOT, manifestPath)}（${manifest.entries.length} 条）`);
