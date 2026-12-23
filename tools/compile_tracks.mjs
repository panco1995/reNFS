#!/usr/bin/env node
// Compile the track descriptions into the track model the runtime reads.
//
// Usage: node tools/compile_tracks.mjs [trackId ...]
//
// Input:  source/tracks/<id>.yaml
// Output: generated/tracks/<id>.json    the track model the runtime reads
//         generated/minimap/<id>.json  the road network of the minimap
//
// The description is the source of truth.  The track model is compiled from
// it — the other way round would make the model the fact source again, and
// then every change of the model would mean re-deriving the data.
//
// The compiled model is what scripts/core/track_data.gd reads and what
// scripts/game/track_builder.gd builds the road from. The imported NFS5 maps
// are gone (M7): every track is compiled from a description.
//
// What the description says (source/tracks/<id>.yaml):
//
//   id             the track id — the file name and the id in the model
//   display        the name in the map select screen
//   spacing        the distance between two samples of the centerline (m)
//   checkpoint_spacing  the distance between two checkpoint gates (m)
//   start_s        the distance along the route where the start line sits (m)
//   closed         true when the route ends where it starts
//   materials      the road materials: { name, tex, u_scale, v_scale }
//   cross_section  the cross-section of the road, from the left edge to the
//                  right edge: { mat, from, to, dz, dz_to }
//                  `from` / `to` are metres from the centerline (positive to
//                  the right of the driving direction) or the tokens
//                  `left_edge` / `right_edge`, which follow the width of the
//                  road at that point of the route
//   routes         the routes of the track.  Each one is a list of control
//                  points: { pos: [x, y, z], width }
//   terrain        the ground around the road: named profiles (slope breaks)
//                  and the arc ranges that use them
//   structures     the things standing on the road's edge: guardrails
//   biomes         the kinds of ground along the route and what grows in them
//   features       the things the road runs through: bridges and tunnels
//   branches       the roads that leave the route and come back (a shortcut,
//                  the other side of a fork): control points { s, lateral }
//                  relative to the route
//   props          the small things standing along the road: lamps, signs,
//                  barriers, cones, fences, poles — a model of the scenery
//                  pack (group `structures`), a range, a spacing and how far
//                  out from the road's edge it stands.  `mount: gantry` puts
//                  the model over the road instead (a sign arch)
//   settlements    the buildings along the road: houses, commercial blocks,
//                  factories — a pool of models placed every `spacing` metres
//                  in a band `offset: [min, max]` metres from the road's edge
//
// Only one route per track: a branch is written in `branches`, not as a second
// entry of `routes`.  The compiler says so instead of quietly taking the first
// one.
//
// The terrain:
//
//   terrain:
//     blend: 20.0                    # how long two profiles blend into each
//                                     # other at a boundary (m)
//     profiles:
//       valley:                       # a named profile: slope breaks
//         - { out: 1.5, dz: -0.15, mat: gravel }   # out = metres from the
//         - { out: 6.0, dz: 1.2,  mat: grass }      # road's edge, dz =
//         - { out: 22.0, dz: 9.0, mat: grass }      # height relative to
//         - { out: 70.0, dz: 26.0, mat: rock }      # the road surface
//     segments:
//       - { s0: 0.0, s1: 400.0, left: valley, right: valley }
//
// The slope breaks have to match **per side**: at the boundary between two
// profiles the ground blends from one to the other, and the breaks are
// blended one by one.  The left profiles need the same number of breaks among
// themselves, and so do the right ones — but the two sides may differ, which
// is how a cliff on one side and a hillside on the other is written.
//
// The structures:
//
//   structures:
//     - { type: guardrail, from_s: 0.0, to_s: 400.0, side: left }
//
// The biomes:
//
//   biomes:
//     blend: 20.0                    # how long two biomes blend into each
//                                     # other at a boundary (m)
//     models:                        # the models the vegetation is built from
//       trees: [tree_spruce_a, tree_oak]
//       bushes: [bush_a]
//       rocks: [rock_a]
//       grass: [grass_a]
//     kinds:                         # a named biome: what grows in it
//       cliffside: { trees: 0, bushes: 10, rocks: 60, grass: 0 }
//       forest:    { trees: 120, bushes: 80, rocks: 10, grass: 150 }
//     segments:
//       - { s0: 0.0, s1: 150.0, kind: cliffside }
//       - { s0: 150.0, s1: 400.0, kind: forest }
//
// The densities are per hectare.  The model names are checked against the
// scenery manifest, so a typo is caught here and not at runtime.
//
// The features — the stretches the road runs through rather than past:
//
//   features:
//     - { type: bridge, from_s: 95.0, to_s: 185.0, pier_spacing: 25.0, railings: both }
//     - { type: tunnel, from_s: 290.0, to_s: 350.0, lights: true }
//
// A bridge is a stretch of road with a box girder under the deck, piers down
// to the ground and railings on its edges.  The ground under the deck is the
// terrain's first slope break of each side (the terrain has to drop away in
// the bridge's stretch — the bridge is the road that crosses the gap), and the
// piers stand on it.
//
// A tunnel is a stretch of road inside a mountain.  The arch, its outer shell
// and the portals are generated from the road's own width; the terrain beside
// the road is untouched — the tunnel is a shell around the road, not a hole in
// the terrain.
//
// `pier_spacing` may be replaced by an explicit `piers: [s, ...]` list; the
// positions are checked either way.  Features may not overlap.
//
// The branches:
//
//   branches:
//     - id: bypass
//       from_s: 200.0
//       to_s: 270.0
//       points:
//         - { s: 200.0, lateral: 0.0 }
//         - { s: 235.0, lateral: 12.0 }
//         - { s: 270.0, lateral: 0.0 }
//
// A branch leaves the route at from_s and joins it again at to_s.  Its control
// points are written relative to the route: at arc length `s`, `lateral`
// metres to the right of it (negative to the left).  The first and last point
// sit on the centerline; the points in between have to stay on one side of
// the route and leave it by at least a few metres.  The width defaults to the
// width of the route at s, so the branch meets the route without a step.
// A branch may not overlap a feature (bridge / tunnel) or another branch.
//
// The props:
//
//   props:
//     - model: lamp_curved
//       side: both            # left / right / both
//       from_s: 0.0
//       to_s: 400.0
//       spacing: 30.0         # metres along the route between two props
//       offset: 1.2           # metres out from the road's edge
//       facing: out           # along / against / road / out
//       yaw: 0.0              # extra degrees on top of facing
//
// A prop stands on the ground, `offset` metres out from the road's edge.
// `facing` says which way the model's local +Z points: along the driving
// direction, against it, towards the road's centerline, or away from it;
// `yaw` turns the model further.  A prop is never placed on a bridge, inside
// a tunnel, on a branch road or on ground steeper than 0.8 — those spots are
// skipped, not an error.  The model has to be in the `structures` group of
// the scenery manifest (lamps / signs / barriers / cones / fences / poles).
//
// The settlements:
//
//   settlements:
//     - models: [house_01, house_03, house_05]   # a pool; one is picked a slot
//       side: both            # left / right / both
//       from_s: 204.0
//       to_s: 272.0
//       spacing: 22.0         # metres along the route between two building slots
//       offset: [24.0, 40.0]  # how far out from the road's edge (min, max)
//       facing: road          # along / against / road / out (and `yaw`, degrees)
//
// A settlement drops one building per `spacing` metres on every side it
// names, somewhere in the offset band, facing as asked; the model and the
// exact offset are drawn deterministically from the track id and the slot, so
// the same track always has the same village.  A building is skipped where it
// can not stand: on a bridge, in a tunnel, on a branch road, or on ground
// steeper than the settlement slope limit (0.3).  The models have to be in the
// `houses` / `buildings` / `industrial` groups of the scenery manifest.
//
// The highways:
//
//   highways:
//     - id: highway_left
//       side: left            # left / right — which side of the route it runs on
//       from_s: 0.0
//       to_s: 280.0
//       lateral: 60.0         # metres from the route's centerline
//       width: 8.0            # the road's own width (m)
//       height: 8.0           # metres above the route's surface (negative = below)
//       railings: both        # both / left / right / none
//       pier_spacing: 25.0    # metres between two piers (where it is elevated)
//
// A highway is a road parallel to the route at its own level: it shadows the
// route from from_s to to_s, centered `lateral` metres off the route's
// centerline on the named side, `height` metres above the route's surface.
// Its samples are baked like a route of its own (the same cross-section, the
// same material bands), so the runtime tiles it with the road builder.  The
// deck carries a box girder and concrete guard walls, and piers reach down to
// the terrain wherever the deck is above the ground.  A highway may not
// overlap a tunnel (it would be buried in the mountain) and has to clear the
// route it runs beside by at least a metre.
//
// Two more things can hang on a highway:
//
//   traffic:
//     count: 8            # how many cars drive on it
//     speed: 24.0         # their speed (m/s)
//     lane_offset: 2.4    # how far from the centerline they drive (m)
//     direction: both     # both / forward / backward
//
//   gantries:
//     from_s: 20.0        # the stretch of the highway they stand on
//     to_s: 260.0
//     spacing: 60.0       # metres between two gantries
//     yaw: 0.0
//
// The traffic is scenery: the cars drive along the highway at a constant speed,
// in both directions (or only one).  The gantries are sign arches over the
// carriageway, the same model the `mount: gantry` prop uses.

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseYaml } from './lib/yaml.mjs';
import { Spline } from './lib/spline.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const SRC_DIR = path.join(ROOT, 'source', 'tracks');
const TRACK_DIR = path.join(ROOT, 'generated', 'tracks');

// What grows in a biome.  The densities are per hectare.
const DENSITIES = ['trees', 'bushes', 'rocks', 'grass'];
const MINIMAP_DIR = path.join(ROOT, 'generated', 'minimap');

const DEFAULT_SPACING = 2.0;
const DEFAULT_CHECKPOINT_SPACING = 100.0;
const MINIMAP_STEP = 4.0;
const SEG_STRIDE = 8;

// A feature has to be long enough for its geometry to exist: a bridge shorter
// than its girder is a box, a tunnel shorter than a few samples is a portal
// without a hole.
const MIN_FEATURE_LENGTH = 10.0;
// Bridge piers: the default spacing, and the closest two of them may stand.
const DEFAULT_PIER_SPACING = 25.0;
const MIN_PIER_SPACING = 6.0;
// A branch has to be long enough to leave the road and come back, and has to
// actually leave it: a "branch" that stays on the centerline is a duplicate
// of the road.
const MIN_BRANCH_LENGTH = 20.0;
const MIN_BRANCH_LATERAL = 4.0;
// The small things standing along the road: two of them can not be closer
// than this along the route.
const MIN_PROP_SPACING = 2.0;
// Buildings: the closest two slots may be, and how close the edge of the road
// the nearest wall may come.  A house is ten metres wide; a gap smaller than
// that puts two walls in each other.
const MIN_SETTLEMENT_SPACING = 8.0;
const MIN_SETTLEMENT_OFFSET = 5.0;
// A parallel highway has to be long enough to read as a road, and it has to
// clear the route it runs beside: the gap between the two edges is at least
// this many metres.
const MIN_HIGHWAY_LENGTH = 40.0;
const MIN_HIGHWAY_CLEARANCE = 1.0;
// The background traffic on a highway: how many cars at most.
const MAX_TRAFFIC_CARS = 64;
// The model of a gantry (a sign arch that spans the road).
const GANTRY_MODEL = 'sign_highway';

// ---------------------------------------------------------------- the main

const args = process.argv.slice(2);

// The editor (M8) compiles a **temporary** copy of the description it is
// editing:  --in <yaml> --out <json>  compiles that one file to that one
// file and writes no minimap.  Everything else is the normal build.
const FLAGS = { in: null, out: null, quiet: false };
for (let i = 0; i < args.length; i++) {
  const a = args[i];
  if (a === '--in') {
    FLAGS.in = args[++i] ?? null;
  } else if (a === '--out') {
    FLAGS.out = args[++i] ?? null;
  } else if (a === '--quiet') {
    FLAGS.quiet = true;
  }
}
const wanted = args.filter((a) => !a.startsWith('-') && a !== FLAGS.in && a !== FLAGS.out);

if (FLAGS.in) {
  // One file, one output: the editor's preview path.
  const file = path.resolve(FLAGS.in);
  if (!fs.existsSync(file)) {
    console.error(`没有这个描述文件：${file}`);
    process.exit(1);
  }
  const id = path.basename(file).replace(/\.ya?ml$/, '');
  const out = path.resolve(FLAGS.out ?? path.join(TRACK_DIR, `${id}.json`));
  try {
    compile(id, file, out, null, FLAGS.quiet);
  } catch (err) {
    console.error(`${id}: ${err.message}`);
    process.exit(1);
  }
  process.exit(0);
}

if (!fs.existsSync(SRC_DIR)) {
  console.error(`没有赛道描述目录：${path.relative(ROOT, SRC_DIR)}`);
  process.exit(1);
}

const files = fs.readdirSync(SRC_DIR).filter((f) => f.endsWith('.yaml') || f.endsWith('.yml'));
if (files.length === 0) {
  console.error(`${path.relative(ROOT, SRC_DIR)} 里没有赛道描述`);
  process.exit(1);
}

fs.mkdirSync(TRACK_DIR, { recursive: true });
fs.mkdirSync(MINIMAP_DIR, { recursive: true });

let failed = 0;
for (const file of files.sort()) {
  const id = file.replace(/\.ya?ml$/, '');
  if (wanted.length > 0 && !wanted.includes(id)) continue;
  try {
    compile(id, path.join(SRC_DIR, file));
  } catch (err) {
    failed += 1;
    console.error(`${id}: ${err.message}`);
  }
}
process.exit(failed > 0 ? 1 : 0);

// ---------------------------------------------------------------- compiling

function compile(id, file, outTrack = null, outMinimap = null, quiet = false) {
  const t0 = Date.now();
  const text = fs.readFileSync(file, 'utf8');
  const doc = parseYaml(text);
  const model = buildModel(id, doc, path.relative(ROOT, file));

  fs.writeFileSync(outTrack ?? path.join(TRACK_DIR, `${id}.json`), JSON.stringify(model.track));
  if (outMinimap !== null) {
    fs.writeFileSync(outMinimap, JSON.stringify(model.minimap));
  } else if (outTrack === null) {
    fs.writeFileSync(path.join(MINIMAP_DIR, `${id}.json`), JSON.stringify(model.minimap));
  }

  const t = model.track;
  const br = (t.branches || []);
  let brText = '';
  if (br.length > 0) {
    const list = br.map((b) => `${b.id} ${b.length.toFixed(1)} m`).join('、');
    brText = `  支线 ${br.length}（${list}）`;
  }
  const pr = (t.props || []);
  const prText = pr.length > 0 ? `  小件 ${pr.length} 条规则` : '';
  const se = (t.settlements || []);
  const seText = se.length > 0 ? `  建筑群 ${se.length} 条规则` : '';
  const hw = (t.highways || []);
  let hwText = '';
  if (hw.length > 0) {
    const list = hw.map((h) => `${h.id} ${h.length.toFixed(1)} m`).join('、');
    hwText = `  平行高速路 ${hw.length}（${list}）`;
  }
  if (!quiet) {
    console.log(
      `${id.padEnd(14)} 路线 ${t.length.toFixed(1).padStart(8)} m  ` +
      `采样 ${String(t.samples.length / (8 + 8 * 3)).padStart(5)}  ` +
      `检查点 ${String(t.checkpoints.length).padStart(3)}  ` +
      `材质 ${String(t.materials.length).padStart(2)}` +
      brText +
      prText +
      seText +
      hwText +
      `  ${Date.now() - t0} ms`
    );
  }
}

/**
 * Turns a description into the track model and the minimap road network.
 */
function buildModel(id, doc, source) {
  if (!doc || typeof doc !== 'object') {
    throw new Error('描述不是一个映射');
  }
  const trackId = str(doc.id, id);
  if (trackId !== id) {
    throw new Error(`描述里的 id 是 "${trackId}"，但文件名是 "${id}"`);
  }

  const spacing = num(doc.spacing, DEFAULT_SPACING);
  if (spacing <= 0) throw new Error('spacing 必须大于 0');
  const checkpointSpacing = num(doc.checkpoint_spacing, DEFAULT_CHECKPOINT_SPACING);
  if (checkpointSpacing <= 0) throw new Error('checkpoint_spacing 必须大于 0');
  const closed = doc.closed === true;
  const startS = num(doc.start_s, 0.0);

  // --- the materials
  const materials = [];
  const matIndex = new Map();
  const matDefs = [];
  if (doc.materials) {
    if (!Array.isArray(doc.materials)) throw new Error('materials 必须是一个列表');
    for (const m of doc.materials) matDefs.push(m);
  }
  // The terrain's materials live in the same table as the road's, so the
  // runtime can build both out of one list.
  if (doc.terrain && doc.terrain.profiles) {
    for (const name of Object.keys(doc.terrain.profiles)) {
      for (const b of doc.terrain.profiles[name] || []) {
        const mat = str(b.mat, '');
        if (mat && !matDefs.some((d) => str(d.name, '') === mat)) {
          matDefs.push({ name: mat });
        }
      }
    }
  }
  if (matDefs.length === 0) {
    throw new Error('没有 materials');
  }
  for (const m of matDefs) {
    const name = str(m.name, '');
    if (!name) throw new Error('materials 里有一条没有 name');
    if (matIndex.has(name)) throw new Error(`材质 "${name}" 重复了`);
    const tex = str(m.tex, '');
    matIndex.set(name, materials.length);
    materials.push({
      mat: name,
      tex,
      normal: str(m.normal, ''),
      orm: str(m.orm, ''),
      alpha: str(m.alpha, 'opaque'),
      missing: m.missing !== undefined ? !!m.missing : !exists(tex),
      u_scale: num(m.u_scale, 0.1667),
      v_scale: num(m.v_scale, num(m.u_scale, 0.1667)),
    });
  }

  // --- the cross-section
  if (!Array.isArray(doc.cross_section) || doc.cross_section.length === 0) {
    throw new Error('没有 cross_section');
  }
  const bands = [];
  for (const b of doc.cross_section) {
    const mat = str(b.mat, '');
    if (!matIndex.has(mat)) throw new Error(`cross_section 里的材质 "${mat}" 没有定义`);
    bands.push({
      mat,
      from: edge(b.from, 'from'),
      to: edge(b.to, 'to'),
      dz: num(b.dz, 0.0),
      dz_to: b.dz_to !== undefined ? num(b.dz_to, 0.0) : null,
    });
  }
  // The bands have to tile the cross-section: a gap between two of them
  // leaves a crack in the road that the car falls through.  The edges are
  // compared symbolically — "left_edge" and "right_edge" follow the width of
  // the road, so they can only be compared with themselves.
  for (let i = 1; i < bands.length; i++) {
    const prev = bands[i - 1];
    const cur = bands[i];
    if (edgeKey(prev.to) !== edgeKey(cur.from)) {
      throw new Error(
        `cross_section 第 ${i + 1} 条：和上一条不接（${prev.to} → ${cur.from}），` +
        '路面的材质带之间不能留缝'
      );
    }
  }

  // --- the route
  if (!Array.isArray(doc.routes) || doc.routes.length === 0) {
    throw new Error('没有 routes');
  }
  if (doc.routes.length > 1) {
    throw new Error(
      `routes 只写一条主线（写了 ${doc.routes.length} 条）；支线写在 branches 里` +
      '（见文件头部说明）'
    );
  }
  const route = doc.routes[0];
  const cps = route.control_points;
  if (!Array.isArray(cps) || cps.length < 2) {
    throw new Error('routes[0].control_points 至少要两个控制点');
  }
  const points = [];
  const widths = [];
  for (let i = 0; i < cps.length; i++) {
    const pos = cps[i].pos;
    if (!Array.isArray(pos) || pos.length !== 3) {
      throw new Error(`控制点 ${i + 1} 的 pos 必须是 [x, y, z]`);
    }
    points.push({ x: num(pos[0]), y: num(pos[1]), z: num(pos[2]) });
    widths.push(num(cps[i].width, 7.0));
  }
  if (closed) {
    const first = points[0];
    const last = points[points.length - 1];
    if (Math.hypot(first.x - last.x, first.y - last.y, first.z - last.z) > 1e-6) {
      points.push({ ...first });
      widths.push(widths[0]);
    }
  }
  if (cps[0].bank !== undefined && num(cps[0].bank, 0) !== 0) {
    throw new Error('弯道超高（bank）还没做：路面的横断面在运行时只认平面');
  }

  const spline = new Spline(points);
  const total = spline.length;
  const count = Math.floor(total / spacing) + 1;

  // --- the ground around the road and the things standing on its edge
  const terrain = buildTerrain(doc.terrain, matIndex, total);
  const structures = buildStructures(doc.structures, total);
  const biomes = buildBiomes(doc.biomes, total);
  const features = buildFeatures(doc.features, total);
  const branches = buildBranches(doc.branches, spline, total, spacing, widths,
    bands, materials, matIndex, features);
  const highways = buildHighways(doc.highways, spline, total, spacing, bands,
    materials, matIndex, features, widths);
  const props = buildProps(doc.props, total);
  const settlements = buildSettlements(doc.settlements, total);

  // --- the samples
  const samples = [];
  for (let i = 0; i < count; i++) {
    const s = Math.min(i * spacing, total);
    const at = spline.at(s);
    const seg = spline.segmentAt(s);
    const width = lerp(widths[seg.index], widths[Math.min(seg.index + 1, widths.length - 1)], seg.t);
    samples.push({
      s,
      x: at.x, y: at.y, z: at.z,
      tx: at.tx, tz: at.tz,
      width,
      bands: resolveBands(bands, width, at.y, s, materials, matIndex),
    });
  }
  // The last sample has to sit exactly on the end of the route: rounding the
  // count can leave a fraction of a metre off it.
  const last = samples[samples.length - 1];
  if (total - last.s > 1e-6) {
    const at = spline.at(total);
    last.x = at.x; last.y = at.y; last.z = at.z;
    last.tx = at.tx; last.tz = at.tz;
    last.width = widths[widths.length - 1];
    last.bands = resolveBands(bands, last.width, last.y, last.s, materials, matIndex);
  }

  // --- the flat sample array
  const flat = flattenSamples(samples);

  // --- the start line, the finish line and the checkpoints
  const startIndex = nearestSample(samples, startS);
  const startSample = samples[startIndex];
  const lastSample = samples[samples.length - 1];
  const checkpoints = [];
  for (let cs = startS; cs <= total + 1e-6; cs += checkpointSpacing) {
    const idx = nearestSample(samples, cs);
    const sm = samples[idx];
    checkpoints.push({
      i: checkpoints.length,
      s: r(sm.s, 1),
      x: r(sm.x, 2), z: r(sm.z, 2),
      tx: r(sm.tx, 4), tz: r(sm.tz, 4),
    });
  }

  const track = {
    id: trackId,
    source: `yaml:${source}`,
    length: r(total, 1),
    closed,
    start_s: r(startSample.s, 1),
    sample_spacing: r(spacing, 2),
    stride: SEG_STRIDE,
    materials: materials.map((m) => ({
      mat: m.mat, tex: m.tex, normal: m.normal, orm: m.orm, alpha: m.alpha,
      missing: m.missing, u_scale: r(m.u_scale, 5), v_scale: r(m.v_scale, 5),
    })),
    samples: flat,
    checkpoints,
    terrain,
    structures,
    biomes,
    features,
    branches,
    highways,
    props,
    settlements,
    start: {
      x: r(startSample.x, 2), y: r(startSample.y, 2), z: r(startSample.z, 2),
      yaw: r(Math.atan2(-startSample.tx, -startSample.tz), 5),
    },
    finish: {
      x: r(lastSample.x, 2), y: r(lastSample.y, 2), z: r(lastSample.z, 2),
    },
  };

  // --- the minimap road network
  //
  // The minimap draws the road as a chain of points with the half width of
  // the road next to them.  The route of the description *is* that chain.
  //
  // The step is 4 m on the long tracks; a short track would end up with a
  // chain of a few dozen points, which the minimap draws as a stubby line.
  // So the step shrinks with the route, down to a metre.
  const step = Math.min(MINIMAP_STEP, Math.max(1.0, total / 220));
  const pts = [];
  let nextS = 0;
  for (const sm of samples) {
    if (sm.s < nextS - 1e-9) continue;
    pts.push([r(sm.x, 1), r(sm.z, 1), r(sm.width / 2, 1)]);
    nextS = sm.s + step;
  }
  const minimap = {
    track: trackId,
    source: `yaml:${source}`,
    cell: 0,
    chains: [{ pts }],
  };

  return { track, minimap };
}

// ---------------------------------------------------------------- the ground

/**
 * Compiles the terrain: the named profiles of slope breaks, and the arc
 * ranges that use them.
 *
 * @param {any} spec the `terrain` block of the description
 * @param {Map<string, number>} matIndex the material names to their index
 * @param {number} total the length of the route
 */
function buildTerrain(spec, matIndex, total) {
  if (!spec) return null;
  const raw = spec.profiles || {};
  const names = Object.keys(raw);
  if (names.length === 0) throw new Error('terrain 里没有 profiles');

  const profiles = {};
  const breaks = {};
  for (const name of names) {
    const bands = raw[name];
    if (!Array.isArray(bands) || bands.length < 2) {
      throw new Error(`地形剖面 "${name}" 至少要两个坡折点`);
    }
    const list = [];
    let lastOut = -Infinity;
    for (const b of bands) {
      const out = num(b.out, 0);
      if (out <= lastOut) {
        throw new Error(`地形剖面 "${name}" 的 out 必须递增（第 ${list.length + 1} 个是 ${out}）`);
      }
      lastOut = out;
      const mat = str(b.mat, '');
      if (!matIndex.has(mat)) {
        throw new Error(`地形剖面 "${name}" 里的材质 "${mat}" 没有定义`);
      }
      list.push({ out: r(out, 3), dz: r(num(b.dz, 0), 3), mat: matIndex.get(mat) });
    }
    breaks[name] = list.length;
    profiles[name] = list;
  }

  const segments = [];
  for (const seg of spec.segments || []) {
    const s0 = num(seg.s0, 0);
    const s1 = num(seg.s1, total);
    const left = str(seg.left, '');
    const right = str(seg.right, '');
    if (!profiles[left]) {
      throw new Error(`地形分段 ${s0}~${s1} m 的左剖面 "${left}" 没有定义`);
    }
    if (!profiles[right]) {
      throw new Error(`地形分段 ${s0}~${s1} m 的右剖面 "${right}" 没有定义`);
    }
    if (s1 <= s0) throw new Error(`地形分段 ${s0}~${s1} m 的范围是空的`);
    segments.push({ s0: r(s0, 2), s1: r(s1, 2), left, right });
  }
  segments.sort((a, b) => a.s0 - b.s0);
  // The ground has to cover the whole route: a stretch without ground is a
  // hole the car drives into.
  let cover = 0;
  for (const seg of segments) {
    if (seg.s0 > cover + 1e-6) {
      throw new Error(`地形分段没盖住 ${cover} ~ ${seg.s0} m 这一段`);
    }
    cover = Math.max(cover, seg.s1);
  }
  if (segments.length === 0) {
    throw new Error('terrain 里没有 segments');
  }
  if (cover < total - 0.5) {
    throw new Error(`地形只铺到 ${cover} m，路线有 ${total.toFixed(1)} m`);
  }
  // The last segment always reaches the end of the route: the route length
  // is a 3D distance, so it does not match the arc length the description
  // was written against.
  segments[segments.length - 1].s1 = r(total, 2);

  // The break counts have to agree **per side**.  At the boundary between two
  // profiles the ground blends from one to the other, and the breaks are
  // blended one by one — so the left profiles need the same number of
  // breaks among themselves, and so do the right ones.  The two sides may
  // differ: a cliff on the left and a hillside on the right is the whole
  // point of a profile per side.
  const sides = { left: new Set(), right: new Set() };
  for (const seg of segments) {
    sides.left.add(seg.left);
    sides.right.add(seg.right);
  }
  for (const [side, set] of Object.entries(sides)) {
    let count = -1;
    let who = '';
    for (const name of set) {
      if (count < 0) {
        count = breaks[name];
        who = name;
      } else if (breaks[name] !== count) {
        throw new Error(
          `${side === 'left' ? '左' : '右'}侧的坡折点数必须一致（过渡处要混合）：` +
          `"${who}" 是 ${count} 个，"${name}" 是 ${breaks[name]} 个`
        );
      }
    }
  }

  return {
    blend: r(num(spec.blend, 20.0), 2),
    profiles,
    segments,
  };
}

/**
 * Compiles the biomes: the kinds of ground along the route and how much grows
 * in each of them.
 *
 * @param {any} spec the `biomes` block of the description
 * @param {number} total the length of the route
 */
function buildBiomes(spec, total) {
  if (!spec) return null;
  const raw = spec.kinds || {};
  const names = Object.keys(raw);
  if (names.length === 0) throw new Error('biomes 里没有 kinds');

  const kinds = {};
  for (const name of names) {
    const k = raw[name] || {};
    const density = {};
    for (const what of DENSITIES) {
      const v = num(k[what], 0);
      if (!Number.isFinite(v) || v < 0) {
        throw new Error(`生物群系 "${name}" 的 ${what} 密度不对（${v}）`);
      }
      density[what] = r(v, 3);
    }
    kinds[name] = density;
  }

  // The models the scenery assets provide: name → { scale, path }.  Empty when
  // the manifest is not there yet.
  // The scales come along: the runtime needs them to put a model at the
  // right size, and it cannot read the manifest itself.
  const known = sceneryModels();
  const models = {};
  const scales = {};
  for (const what of DENSITIES) {
    const list = (spec.models || {})[what];
    if (!Array.isArray(list) || list.length === 0) {
      throw new Error(`biomes.models 里没有 ${what} 的模型`);
    }
    const paths = [];
    for (const m of list.map((x) => str(x, ''))) {
      if (!m) throw new Error(`biomes.models 的 ${what} 里有空的模型名`);
      if (known.size > 0 && !known.has(m)) {
        throw new Error(`biomes.models 的 "${m}" 不在素材清单里（assets/scenery/MANIFEST.json）`);
      }
      // The runtime cannot read the manifest, so the path of the model goes
      // into the track data along with the scale that puts it at its size.
      const p = known.has(m)
        ? known.get(m).path
        : `res://assets/scenery/models/vegetation/${m}.glb`;
      paths.push(p);
      if (known.has(m)) scales[p] = known.get(m).scale;
    }
    models[what] = paths;
  }

  const segments = [];
  for (const seg of spec.segments || []) {
    const s0 = num(seg.s0, 0);
    const s1 = num(seg.s1, total);
    const kind = str(seg.kind, '');
    if (!kinds[kind]) {
      throw new Error(`生物群系分段 ${s0}~${s1} m 的群系 "${kind}" 没有定义`);
    }
    if (s1 <= s0) throw new Error(`生物群系分段 ${s0}~${s1} m 的范围是空的`);
    segments.push({ s0: r(s0, 2), s1: r(s1, 2), kind });
  }
  segments.sort((a, b) => a.s0 - b.s0);
  let cover = 0;
  for (const seg of segments) {
    if (seg.s0 > cover + 1e-6) {
      throw new Error(`生物群系分段没盖住 ${cover} ~ ${seg.s0} m 这一段`);
    }
    cover = Math.max(cover, seg.s1);
  }
  if (segments.length === 0) {
    throw new Error('biomes 里没有 segments');
  }
  if (cover < total - 0.5) {
    throw new Error(`生物群系只铺到 ${cover} m，路线有 ${total.toFixed(1)} m`);
  }
  segments[segments.length - 1].s1 = r(total, 2);

  return {
    blend: r(num(spec.blend, 20.0), 2),
    kinds,
    models,
    scales,
    segments,
  };
}

/**
 * The models the scenery assets provide: name → { scale, path, group }.  Empty
 * when the manifest is not there yet.
 */
function sceneryModels() {
  const manifestPath = path.join(ROOT, 'assets', 'scenery', 'MANIFEST.json');
  if (!fs.existsSync(manifestPath)) return new Map();
  const manifest = JSON.parse(fs.readFileSync(manifestPath, 'utf8'));
  const out = new Map();
  for (const e of manifest.entries || []) {
    if (e.kind === 'model' && e.id) {
      out.set(e.id, {
        scale: num(e.scale, 1.0),
        path: `res://assets/scenery/models/${e.name}`,
        group: str(e.group, ''),
      });
    }
  }
  return out;
}

/**
 * Compiles the props: the small things standing along the road (lamps, signs,
 * barriers, cones, fences, poles).
 *
 * Each entry places one model every `spacing` metres along the route, on one
 * or both sides, `offset` metres out from the road's edge.  The runtime does
 * the placing: this only checks the rule and writes the model's path and
 * scale into the track model (the runtime can not read the manifest).
 */
function buildProps(list, total) {
  if (list === undefined || list === null) return [];
  if (!Array.isArray(list)) throw new Error('props 必须是一个列表');
  const known = sceneryModels();
  const SIDES = new Set(['left', 'right', 'both']);
  const FACINGS = new Set(['along', 'against', 'road', 'out']);
  const out = [];
  for (let k = 0; k < list.length; k++) {
    const p = list[k] || {};
    const name = `props 第 ${k + 1} 条`;
    const model = str(p.model, '');
    if (!model) throw new Error(`${name} 没有 model`);
    const info = known.get(model);
    if (!info) {
      throw new Error(`${name} 的模型 "${model}" 不在素材清单里（assets/scenery/MANIFEST.json）`);
    }
    if (info.group && info.group !== 'structures') {
      throw new Error(
        `${name} 的模型 "${model}" 不是 structures 组的（是 ${info.group} 组）——` +
        ' props 摆的是路边的路灯 / 路牌 / 隔离墩 / 路锥 / 围挡 / 电杆'
      );
    }
    const from = num(p.from_s, 0);
    const to = num(p.to_s, total);
    if (from < -1e-6 || to > total + 0.5) {
      throw new Error(`${name} 的范围 ${from}~${to} m 超出了路线（0~${total.toFixed(1)} m）`);
    }
    if (to < from) {
      throw new Error(`${name} 的 from_s / to_s 是反的（${from}~${to} m）`);
    }
    const spacing = num(p.spacing, 30.0);
    if (!(spacing >= MIN_PROP_SPACING)) {
      throw new Error(`${name} 的 spacing=${spacing} 太小了（至少要 ${MIN_PROP_SPACING} m）`);
    }
    const offset = num(p.offset, 1.0);
    if (!(offset >= 0)) {
      throw new Error(`${name} 的 offset=${offset} 不能是负的（它是离路缘往外的距离）`);
    }
    const side = str(p.side, 'right');
    if (!SIDES.has(side)) {
      throw new Error(`${name} 的 side="${side}" 不在 left / right / both 里`);
    }
    const facing = str(p.facing, 'road');
    if (!FACINGS.has(facing)) {
      throw new Error(`${name} 的 facing="${facing}" 不在 along / against / road / out 里`);
    }
    const yaw = num(p.yaw, 0);
    if (!Number.isFinite(yaw)) throw new Error(`${name} 的 yaw 不是数字`);
    // How the prop stands: on the ground beside the road (`ground`), or over
    // it as a gantry — an arch that spans the carriageway (a sign bridge).
    // A gantry ignores `side` and `offset`: it stands on the centerline.
    const mount = str(p.mount, 'ground');
    if (!['ground', 'gantry'].includes(mount)) {
      throw new Error(`${name} 的 mount="${mount}" 不在 ground / gantry 里`);
    }
    out.push({
      model,
      path: info.path,
      scale: r(info.scale, 2),
      mount,
      side,
      from_s: r(from, 2),
      to_s: r(to, 2),
      spacing: r(spacing, 2),
      offset: r(offset, 2),
      facing,
      yaw: r(yaw, 2),
    });
  }
  return out;
}

/**
 * Compiles the settlements: the buildings standing along the road (houses,
 * commercial blocks, factories).
 *
 * Each entry is a pool of models placed every `spacing` metres along the
 * route, on the sides it names, somewhere in the `offset` band beyond the
 * road's edge.  The runtime does the placing: this checks the rule and writes
 * the models' paths and scales into the track model (the runtime can not read
 * the manifest).
 */
function buildSettlements(list, total) {
  if (list === undefined || list === null) return [];
  if (!Array.isArray(list)) throw new Error('settlements 必须是一个列表');
  const known = sceneryModels();
  const SIDES = new Set(['left', 'right', 'both']);
  const FACINGS = new Set(['along', 'against', 'road', 'out']);
  const GROUPS = new Set(['houses', 'buildings', 'industrial']);
  const out = [];
  for (let k = 0; k < list.length; k++) {
    const s = list[k] || {};
    const name = `settlements 第 ${k + 1} 条`;
    const rawModels = s.models;
    if (!Array.isArray(rawModels) || rawModels.length === 0) {
      throw new Error(`${name} 的 models 至少要一个模型`);
    }
    const models = [];
    for (const m of rawModels.map((x) => str(x, ''))) {
      if (!m) throw new Error(`${name} 的 models 里有空的模型名`);
      const info = known.get(m);
      if (!info) {
        throw new Error(`${name} 的模型 "${m}" 不在素材清单里（assets/scenery/MANIFEST.json）`);
      }
      if (!GROUPS.has(info.group)) {
        throw new Error(
          `${name} 的模型 "${m}" 不是建筑组的（是 ${info.group} 组）——` +
          ' 建筑群用 houses / buildings / industrial'
        );
      }
      models.push({ model: m, path: info.path, scale: r(info.scale, 2) });
    }
    const from = num(s.from_s, 0);
    const to = num(s.to_s, total);
    if (from < -1e-6 || to > total + 0.5) {
      throw new Error(`${name} 的范围 ${from}~${to} m 超出了路线（0~${total.toFixed(1)} m）`);
    }
    if (to < from) {
      throw new Error(`${name} 的 from_s / to_s 是反的（${from}~${to} m）`);
    }
    const spacing = num(s.spacing, 24.0);
    if (!(spacing >= MIN_SETTLEMENT_SPACING)) {
      throw new Error(
        `${name} 的 spacing=${spacing} 太小了（至少要 ${MIN_SETTLEMENT_SPACING} m，` +
        '一栋房子就有十几米宽）'
      );
    }
    let oMin;
    let oMax;
    if (Array.isArray(s.offset)) {
      if (s.offset.length !== 2) {
        throw new Error(`${name} 的 offset 要写 [最小, 最大] 两个数`);
      }
      oMin = num(s.offset[0], NaN);
      oMax = num(s.offset[1], NaN);
    } else {
      oMin = num(s.offset, 20.0);
      oMax = oMin;
    }
    if (!Number.isFinite(oMin) || !Number.isFinite(oMax)) {
      throw new Error(`${name} 的 offset 不是数字`);
    }
    if (oMin < MIN_SETTLEMENT_OFFSET) {
      throw new Error(
        `${name} 的 offset 最小是 ${oMin} m，太贴着路面了（至少要 ${MIN_SETTLEMENT_OFFSET} m）`
      );
    }
    if (oMax < oMin) {
      throw new Error(`${name} 的 offset 范围是反的（${oMin}~${oMax}）`);
    }
    const side = str(s.side, 'both');
    if (!SIDES.has(side)) {
      throw new Error(`${name} 的 side="${side}" 不在 left / right / both 里`);
    }
    const facing = str(s.facing, 'road');
    if (!FACINGS.has(facing)) {
      throw new Error(`${name} 的 facing="${facing}" 不在 along / against / road / out 里`);
    }
    const yaw = num(s.yaw, 0);
    if (!Number.isFinite(yaw)) throw new Error(`${name} 的 yaw 不是数字`);
    out.push({
      models,
      side,
      from_s: r(from, 2),
      to_s: r(to, 2),
      spacing: r(spacing, 2),
      offset_min: r(oMin, 2),
      offset_max: r(oMax, 2),
      facing,
      yaw: r(yaw, 2),
    });
  }
  return out;
}

/**
 * Compiles the structures that stand on the road's edge.
 */
function buildStructures(list, total) {
  if (list === undefined || list === null) return [];
  if (!Array.isArray(list)) throw new Error('structures 必须是一个列表');
  const out = [];
  for (const s of list) {
    const type = str(s.type, '');
    if (type !== 'guardrail') {
      throw new Error(`结构类型 "${type}" 还不认识（现在只有 guardrail）`);
    }
    const from = num(s.from_s, 0);
    const to = num(s.to_s, total);
    const side = str(s.side, 'left');
    if (side !== 'left' && side !== 'right' && side !== 'both') {
      throw new Error(`护栏的 side 只能是 left / right / both（写的是 "${side}"）`);
    }
    if (to <= from) throw new Error(`护栏 ${from}~${to} m 的范围是空的`);
    out.push({ type, from_s: r(from, 2), to_s: r(to, 2), side });
  }
  return out;
}

/**
 * Compiles the features: the stretches of road that run through something
 * instead of past it — bridges and tunnels.
 *
 * The piers of a bridge are resolved here: an explicit `piers` list wins,
 * otherwise they are put evenly along the bridge (the first one a spacing in,
 * the last one a spacing before the end).
 */
function buildFeatures(list, total) {
  if (list === undefined || list === null) return [];
  if (!Array.isArray(list)) throw new Error('features 必须是一个列表');
  const out = [];
  for (const f of list) {
    const type = str(f.type, '');
    const from = num(f.from_s, 0);
    const to = num(f.to_s, total);
    const name = type === 'bridge' ? '桥' : type === 'tunnel' ? '隧道' : type;
    if (type !== 'bridge' && type !== 'tunnel') {
      throw new Error(`特征类型 "${type}" 还不认识（现在只有 bridge / tunnel）`);
    }
    if (to <= from) throw new Error(`${name} ${from}~${to} m 的范围是空的`);
    if (from < -1e-6 || to > total + 0.5) {
      throw new Error(`${name} ${from}~${to} m 超出了路线范围（0~${total.toFixed(1)} m）`);
    }
    if (to - from < MIN_FEATURE_LENGTH) {
      throw new Error(`${name} ${from}~${to} m 太短了（至少要 ${MIN_FEATURE_LENGTH} m）`);
    }
    if (type === 'bridge') {
      const spacing = num(f.pier_spacing, DEFAULT_PIER_SPACING);
      if (spacing < MIN_PIER_SPACING) {
        throw new Error(`桥的 pier_spacing 是 ${spacing} m，至少要 ${MIN_PIER_SPACING} m`);
      }
      const railings = str(f.railings, 'both');
      if (!['left', 'right', 'both', 'none'].includes(railings)) {
        throw new Error(`桥的 railings 只能是 left / right / both / none（写的是 "${railings}"）`);
      }
      const piers = [];
      if (f.piers !== undefined && f.piers !== null) {
        if (!Array.isArray(f.piers)) throw new Error('桥的 piers 必须是一个列表');
        for (const p of f.piers) {
          const s = num(p, NaN);
          if (!(s > from && s < to)) {
            throw new Error(`桥墩 ${s} m 不在桥的范围 ${from}~${to} m 里`);
          }
          piers.push(r(s, 2));
        }
      } else {
        for (let s = from + spacing; s < to - 1e-6; s += spacing) piers.push(r(s, 2));
      }
      piers.sort((a, b) => a - b);
      for (let i = 1; i < piers.length; i++) {
        if (piers[i] - piers[i - 1] < MIN_PIER_SPACING) {
          throw new Error(`桥墩 ${piers[i - 1]} 和 ${piers[i]} m 挨得太近了（至少 ${MIN_PIER_SPACING} m）`);
        }
      }
      out.push({
        type, from_s: r(from, 2), to_s: r(to, 2),
        pier_spacing: r(spacing, 2), railings, piers,
      });
    } else {
      out.push({
        type, from_s: r(from, 2), to_s: r(to, 2),
        lights: f.lights === undefined ? true : !!f.lights,
      });
    }
  }
  out.sort((a, b) => a.from_s - b.from_s);
  for (let i = 1; i < out.length; i++) {
    if (out[i].from_s < out[i - 1].to_s - 1e-6) {
      throw new Error(
        `特征 ${out[i - 1].type} ${out[i - 1].from_s}~${out[i - 1].to_s} m 和 ` +
        `${out[i].type} ${out[i].from_s}~${out[i].to_s} m 重叠了`
      );
    }
  }
  return out;
}

// ---------------------------------------------------------------- the branches

/**
 * Compiles the branches: roads that leave the route and come back (a
 * shortcut, the other side of a fork).
 *
 * A branch is written relative to the route: its control points are
 * `{ s, lateral }` — at arc length s of the route, `lateral` metres to the
 * right of it (negative to the left).  The first and the last point sit on
 * the centerline at from_s and to_s, so the branch leaves the route and joins
 * it again.  The points in between have to stay on one side.
 *
 * The branch is baked like a route of its own: its own centerline samples and
 * cross-section, which the runtime tiles with the same road builder.  Its
 * width defaults to the width of the route at s, so it meets the route
 * without a step.
 */
function buildBranches(list, spline, total, spacing, widths, bands, materials, matIndex, features) {
  if (list === undefined || list === null) return [];
  if (!Array.isArray(list)) throw new Error('branches 必须是一个列表');
  const out = [];
  const ids = new Set();
  for (const raw of list) {
    const b = raw;
    const id = str(b.id, '');
    if (!id) throw new Error('branches 里有一条没有 id');
    if (ids.has(id)) throw new Error(`支线 id "${id}" 重复了`);
    ids.add(id);
    const name = `支线 "${id}"`;
    const from = num(b.from_s, 0);
    const to = num(b.to_s, total);
    if (to <= from) throw new Error(`${name} 的 from_s / to_s 是空的（${from}~${to} m）`);
    if (from < -1e-6 || to > total + 0.5) {
      throw new Error(`${name} ${from}~${to} m 超出了路线范围（0~${total.toFixed(1)} m）`);
    }
    if (to - from < MIN_BRANCH_LENGTH) {
      throw new Error(`${name} ${from}~${to} m 太短了（至少要 ${MIN_BRANCH_LENGTH} m）`);
    }
    for (const f of features || []) {
      if (from < f.to_s - 1e-6 && to > f.from_s + 1e-6) {
        throw new Error(
          `${name} ${from}~${to} m 和 ${f.type} ${f.from_s}~${f.to_s} m 重叠了` +
          '（支线还不能穿过桥 / 隧道）'
        );
      }
    }
    for (const other of out) {
      if (from < other.to_s - 1e-6 && to > other.from_s + 1e-6) {
        throw new Error(`${name} ${from}~${to} m 和支线 "${other.id}" 重叠了`);
      }
    }
    const pts = b.points;
    if (!Array.isArray(pts) || pts.length < 3) {
      throw new Error(`${name} 的 points 至少要三个（起点、中间、汇合点）`);
    }
    const world = [];
    const bWidths = [];
    let side = 0;
    let maxLat = 0;
    let lastS = -Infinity;
    for (let i = 0; i < pts.length; i++) {
      const p = pts[i];
      const s = num(p.s, NaN);
      if (!Number.isFinite(s)) throw new Error(`${name} 的第 ${i + 1} 个控制点没有 s`);
      if (!(s > lastS)) throw new Error(`${name} 的 points 里 s 必须递增（第 ${i + 1} 个是 ${s}）`);
      lastS = s;
      const lateral = num(p.lateral, 0);
      const first = i === 0;
      const isLast = i === pts.length - 1;
      if (first) {
        if (Math.abs(s - from) > 1e-3 || Math.abs(lateral) > 1e-3) {
          throw new Error(`${name} 的第一个控制点必须在 from_s=${from} m 的中线上（s=${from} / lateral 0）`);
        }
      } else if (isLast) {
        if (Math.abs(s - to) > 1e-3 || Math.abs(lateral) > 1e-3) {
          throw new Error(`${name} 的最后一个控制点必须在 to_s=${to} m 的中线上（s=${to} / lateral 0）`);
        }
      } else {
        if (s >= to - 1e-6) throw new Error(`${name} 的中间控制点 s=${s} 必须小于 to_s=${to}`);
        if (lateral > 1e-6) {
          if (side < 0) throw new Error(`${name} 的控制点不能跨到主线两侧`);
          side = 1;
        } else if (lateral < -1e-6) {
          if (side > 0) throw new Error(`${name} 的控制点不能跨到主线两侧`);
          side = -1;
        }
        maxLat = Math.max(maxLat, Math.abs(lateral));
      }
      const w = p.width !== undefined ? num(p.width, 0) : mainWidthAt(spline, widths, s);
      if (!(w > 1.0)) throw new Error(`${name} 在 s=${s} m 的路宽是 ${w} —— 不合法`);
      const at = spline.at(s);
      world.push({
        x: at.x + (-at.tz) * lateral,
        y: at.y,
        z: at.z + at.tx * lateral,
      });
      bWidths.push(w);
    }
    if (maxLat < MIN_BRANCH_LATERAL) {
      throw new Error(`${name} 最远只离开主线 ${maxLat} m（至少要 ${MIN_BRANCH_LATERAL} m）`);
    }
    const bspline = new Spline(world);
    const blen = bspline.length;
    const bcount = Math.floor(blen / spacing) + 1;
    const samples = [];
    for (let i = 0; i < bcount; i++) {
      const s = Math.min(i * spacing, blen);
      const at = bspline.at(s);
      const seg = bspline.segmentAt(s);
      const width = lerp(bWidths[seg.index], bWidths[Math.min(seg.index + 1, bWidths.length - 1)], seg.t);
      samples.push({
        s, x: at.x, y: at.y, z: at.z, tx: at.tx, tz: at.tz, width,
        bands: resolveBands(bands, width, at.y, s, materials, matIndex),
      });
    }
    // The samples end on the end of the branch: rounding the count can
    // leave a fraction of a metre short, so the end gets its own sample.
    const blast = samples[samples.length - 1];
    if (blen - blast.s > 1e-6) {
      const at = bspline.at(blen);
      const w = bWidths[bWidths.length - 1];
      samples.push({
        s: blen, x: at.x, y: at.y, z: at.z, tx: at.tx, tz: at.tz, width: w,
        bands: resolveBands(bands, w, at.y, blen, materials, matIndex),
      });
    }
    out.push({
      id,
      from_s: r(from, 2),
      to_s: r(to, 2),
      length: r(blen, 1),
      samples: flattenSamples(samples),
    });
  }
  return out;
}

// ---------------------------------------------------------------- the highways

/**
 * Compiles the parallel highways: roads running beside the route at a level
 * of their own (a viaduct over the ground, a road in a cutting).
 *
 * A highway is written relative to the route: `side` names which side of the
 * route it runs on, `lateral` how many metres from the route's centerline,
 * `height` how many metres above the route's surface (negative = below), and
 * from_s / to_s which stretch of the route it shadows.  Its samples are baked
 * like a route of its own — the same cross-section, the same material bands —
 * so the runtime tiles it with the road builder the route uses.
 */
function buildHighways(list, spline, total, spacing, bands, materials, matIndex, features, widths) {
  if (list === undefined || list === null) return [];
  if (!Array.isArray(list)) throw new Error('highways 必须是一个列表');
  const out = [];
  const ids = new Set();
  for (const raw of list) {
    const h = raw;
    const id = str(h.id, '');
    if (!id) throw new Error('highways 里有一条没有 id');
    if (ids.has(id)) throw new Error(`高速路 id "${id}" 重复了`);
    ids.add(id);
    const name = `高速路 "${id}"`;
    const side = str(h.side, '');
    if (side !== 'left' && side !== 'right') {
      throw new Error(`${name} 的 side 只能是 left / right（写了 "${side}"）`);
    }
    const from = num(h.from_s, 0);
    const to = num(h.to_s, total);
    if (to <= from) throw new Error(`${name} 的 from_s / to_s 是空的（${from}~${to} m）`);
    if (from < -1e-6 || to > total + 0.5) {
      throw new Error(`${name} ${from}~${to} m 超出了路线范围（0~${total.toFixed(1)} m）`);
    }
    if (to - from < MIN_HIGHWAY_LENGTH) {
      throw new Error(`${name} ${from}~${to} m 太短了（至少要 ${MIN_HIGHWAY_LENGTH} m）`);
    }
    for (const f of features || []) {
      if (f.type === 'tunnel' && from < f.to_s - 1e-6 && to > f.from_s + 1e-6) {
        throw new Error(
          `${name} ${from}~${to} m 和隧道 ${f.from_s}~${f.to_s} m 重叠了` +
          '（高速路还不能穿过隧道所在的山体）'
        );
      }
    }
    const lateral = num(h.lateral, NaN);
    if (!(lateral > 0)) throw new Error(`${name} 的 lateral 必须大于 0（离主线中线的米数）`);
    const width = num(h.width, 8.0);
    if (!(width > 1.0)) throw new Error(`${name} 的 width=${width} 不合法`);
    // The highway can not sit on top of the route: its near edge has to
    // clear the far edge of the widest stretch of the route it runs beside.
    let widest = 0;
    for (let s = from; s <= to + 1e-6; s += Math.min(spacing, 2.0)) {
      widest = Math.max(widest, mainWidthAt(spline, widths, Math.min(s, total)));
    }
    const gap = lateral - width / 2 - widest / 2;
    if (gap < MIN_HIGHWAY_CLEARANCE) {
      throw new Error(
        `${name} 离主线中线 ${lateral} m、宽 ${width} m，` +
        `和主线（最宽 ${widest.toFixed(1)} m）只隔 ${gap.toFixed(2)} m` +
        `（至少要 ${MIN_HIGHWAY_CLEARANCE} m）`
      );
    }
    const height = num(h.height, 0);
    const railings = str(h.railings, 'both');
    if (!['both', 'left', 'right', 'none'].includes(railings)) {
      throw new Error(`${name} 的 railings 只能是 both / left / right / none（写了 "${railings}"）`);
    }
    const pierSpacing = num(h.pier_spacing, DEFAULT_PIER_SPACING);
    if (pierSpacing < MIN_PIER_SPACING) {
      throw new Error(`${name} 的 pier_spacing=${pierSpacing} 太小了（至少要 ${MIN_PIER_SPACING} m）`);
    }

    const sign = side === 'left' ? -1 : 1;
    const len = to - from;
    const count = Math.floor(len / spacing) + 1;
    const samples = [];
    const pushSample = (mainS) => {
      const at = spline.at(mainS);
      const x = at.x + (-at.tz) * sign * lateral;
      const z = at.z + at.tx * sign * lateral;
      const y = at.y + height;
      const local = mainS - from;
      samples.push({
        s: local, x, y, z, tx: at.tx, tz: at.tz, width,
        bands: resolveBands(bands, width, y, local, materials, matIndex),
      });
    };
    for (let i = 0; i < count; i++) pushSample(Math.min(from + i * spacing, to));
    // The samples end on the end of the highway: rounding the count can leave
    // a fraction of a metre short, so the end gets its own sample.
    const last = samples[samples.length - 1];
    if (len - last.s > 1e-6) pushSample(to);

    // --- the traffic driving on it
    let trafficOut = null;
    if (h.traffic !== undefined && h.traffic !== null) {
      const t = h.traffic;
      if (typeof t !== 'object' || Array.isArray(t)) {
        throw new Error(`${name} 的 traffic 必须是一个映射`);
      }
      const count = num(t.count, 0);
      if (!Number.isInteger(count) || count < 0 || count > MAX_TRAFFIC_CARS) {
        throw new Error(`${name} 的 traffic.count=${count} 不合法（0~${MAX_TRAFFIC_CARS} 辆）`);
      }
      const speed = num(t.speed, 22.0);
      if (!(speed > 0) || speed > 60) {
        throw new Error(`${name} 的 traffic.speed=${speed} 不合法（0~60 m/s）`);
      }
      const lane = num(t.lane_offset, 2.4);
      // The car has to stay on the asphalt: its lane plus half a car has to
      // fit inside the carriageway.
      const laneMax = width / 2 - 1.5;
      if (!(lane > 0) || lane > laneMax) {
        throw new Error(
          `${name} 的 traffic.lane_offset=${lane} 不合法` +
          `（要 0 < lane ≤ ${laneMax.toFixed(2)} m：车得留在沥青上）`
        );
      }
      const direction = str(t.direction, 'both');
      if (!['both', 'forward', 'backward'].includes(direction)) {
        throw new Error(`${name} 的 traffic.direction="${direction}" 不在 both / forward / backward 里`);
      }
      trafficOut = {
        count: Math.round(count),
        speed: r(speed, 2),
        lane_offset: r(lane, 2),
        direction,
      };
    }

    // --- the gantries over it
    let gantriesOut = null;
    if (h.gantries !== undefined && h.gantries !== null) {
      const g = h.gantries;
      if (typeof g !== 'object' || Array.isArray(g)) {
        throw new Error(`${name} 的 gantries 必须是一个映射`);
      }
      const gfrom = num(g.from_s, from);
      const gto = num(g.to_s, to);
      if (gto <= gfrom) {
        throw new Error(`${name} 的 gantries 范围是空的（${gfrom}~${gto} m）`);
      }
      if (gfrom < from - 1e-6 || gto > to + 1e-6) {
        throw new Error(`${name} 的 gantries 范围 ${gfrom}~${gto} m 超出了高速路本身`);
      }
      const gspacing = num(g.spacing, 60.0);
      if (!(gspacing >= MIN_PROP_SPACING)) {
        throw new Error(`${name} 的 gantries.spacing=${gspacing} 太小了（至少要 ${MIN_PROP_SPACING} m）`);
      }
      const gyaw = num(g.yaw, 0);
      if (!Number.isFinite(gyaw)) throw new Error(`${name} 的 gantries.yaw 不是数字`);
      const ginfo = sceneryModels().get(GANTRY_MODEL);
      if (!ginfo) {
        throw new Error(`素材清单里没有龙门架模型 "${GANTRY_MODEL}"`);
      }
      gantriesOut = {
        model: GANTRY_MODEL,
        path: ginfo.path,
        scale: r(ginfo.scale, 2),
        from_s: r(gfrom, 2),
        to_s: r(gto, 2),
        spacing: r(gspacing, 2),
        yaw: r(gyaw, 2),
      };
    }

    out.push({
      id,
      side,
      from_s: r(from, 2),
      to_s: r(to, 2),
      lateral: r(lateral, 2),
      width: r(width, 2),
      height: r(height, 2),
      railings,
      pier_spacing: r(pierSpacing, 2),
      traffic: trafficOut,
      gantries: gantriesOut,
      length: r(len, 1),
      samples: flattenSamples(samples),
    });
  }
  return out;
}

/**
 * The width of the route at arc length s: the control-point widths
 * interpolated along the segment s falls into.
 */
function mainWidthAt(spline, widths, s) {
  const seg = spline.segmentAt(s);
  return lerp(widths[seg.index], widths[Math.min(seg.index + 1, widths.length - 1)], seg.t);
}

/**
 * The flat sample array the runtime reads: one header per sample, then its
 * cross-section bands.  Shared by the route and the branches.
 */
function flattenSamples(samples) {
  const flat = [];
  for (const sm of samples) {
    let dMin = Infinity;
    let dMax = -Infinity;
    for (const b of sm.bands) {
      dMin = Math.min(dMin, b.dL);
      dMax = Math.max(dMax, b.dR);
    }
    flat.push(
      r(sm.s, 2), r(sm.x, 2), r(sm.y, 2), r(sm.z, 2),
      r(sm.tx, 4), r(sm.tz, 4), r((dMax - dMin) / 2, 2),
      sm.bands.length,
    );
    for (const b of sm.bands) {
      flat.push(
        b.mat, r(b.dL, 2), r(b.dR, 2), r(b.yL, 2), r(b.yR, 2),
        r(b.uL, 3), r(b.uR, 3), r(b.vL, 3),
      );
    }
  }
  return flat;
}

// ---------------------------------------------------------------- helpers

/**
 * Resolves the cross-section at one point of the route: the width of the
 * road there and the arc length decide where the edges of the bands are.
 */
function resolveBands(bands, width, y, s, materials, matIndex) {
  const left = -width / 2;
  const right = width / 2;
  const out = [];
  for (const b of bands) {
    const dL = resolveEdge(b.from, left, right);
    const dR = resolveEdge(b.to, left, right);
    if (!(dR > dL)) {
      throw new Error(
        `路面宽度 ${width.toFixed(2)} m 时，横截面的第 ${out.length + 1} 条材质带是空的` +
        `（${dL} → ${dR}）`
      );
    }
    const mat = materials[matIndex.get(b.mat)];
    out.push({
      mat: matIndex.get(b.mat),
      dL, dR,
      yL: y + b.dz,
      yR: y + (b.dz_to === null ? b.dz : b.dz_to),
      uL: dL * mat.u_scale,
      uR: dR * mat.u_scale,
      vL: s * mat.v_scale,
    });
  }
  return out;
}

function resolveEdge(v, left, right) {
  if (v === 'left_edge') return left;
  if (v === 'right_edge') return right;
  return v;
}

/**
 * The comparable name of an edge: the numbers by their value, the two edge
 * tokens by their name.
 */
function edgeKey(v) {
  if (v === 'left_edge' || v === 'right_edge') return v;
  return `n:${v}`;
}

function edge(v, what) {
  if (v === 'left_edge' || v === 'right_edge') return v;
  if (typeof v === 'number') return v;
  if (typeof v === 'string' && v.trim() !== '' && Number.isFinite(Number(v))) return Number(v);
  throw new Error(`${what} 只能是数字或 left_edge / right_edge`);
}

function nearestSample(samples, s) {
  let best = 0;
  let bestD = Infinity;
  for (let i = 0; i < samples.length; i++) {
    const d = Math.abs(samples[i].s - s);
    if (d < bestD) { bestD = d; best = i; }
  }
  return best;
}

function str(v, fallback) {
  return v === undefined || v === null ? fallback : String(v);
}

function num(v, fallback) {
  if (v === undefined || v === null) return fallback;
  const n = Number(v);
  if (!Number.isFinite(n)) throw new Error(`"${v}" 不是数字`);
  return n;
}

function lerp(a, b, t) {
  return a + (b - a) * t;
}

function r(v, digits) {
  const f = 10 ** digits;
  return Math.round(v * f) / f;
}

/**
 * Whether a "res://" texture is on disk.
 */
function exists(tex) {
  if (!tex) return false;
  const rel = tex.replace(/^res:\/\//, '');
  return fs.existsSync(path.join(ROOT, rel));
}
