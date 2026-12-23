#!/usr/bin/env node
// The consistency test of the track compiler.
//
//   node tools/test_track_yaml.mjs
//
// What it checks:
//   * the YAML reader reads the subset the descriptions use
//   * the spline measures the route it is given and bakes it into samples
//     that are evenly spaced along it
//   * the compiled track model is what the description says: the samples are
//     where the description puts them, the cross-section tiles the width, the
//     checkpoints sit on the route, and the minimap follows the route
//
// The other half of the test is on the Godot side (tools/test_track.gd): the
// road the runtime rebuilds from the model has to sit on the route, without
// a hole in it.

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseYaml } from './lib/yaml.mjs';
import { Spline } from './lib/spline.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');

let failed = 0;

function ok(cond, msg) {
  if (cond) {
    console.log(`[TRACK-YAML] ok: ${msg}`);
  } else {
    failed += 1;
    console.log(`[TRACK-YAML] FAIL: ${msg}`);
  }
}

function near(a, b, tol, msg) {
  ok(Math.abs(a - b) <= tol, `${msg} (${a.toFixed(4)} vs ${b.toFixed(4)}, 容差 ${tol})`);
}

// ---------------------------------------------------------------- the reader

console.log('[TRACK-YAML] === YAML 读取器 ===');
{
  const doc = parseYaml([
    '# 注释',
    'id: straight_test',
    'spacing: 2.0',
    'closed: false',
    'nothing: null',
    'name: "带 空格 的名字"',
    "quoted: '另一个'",
    'materials:',
    '  - { name: asphalt, tex: "res://a/b.png", u_scale: 0.1667 }',
    '  - name: gravel',
    '    tex: "res://c/d.png"',
    '    u_scale: 0.25',
    'routes:',
    '  - id: main',
    '    control_points:',
    '      - { pos: [0.0, 0.0, 0.0], width: 9.0 }',
    '      - { pos: [0.0, 0.0, 120.0], width: 9.0 }',
  ].join('\n'));

  ok(doc.id === 'straight_test', '读出标量');
  near(doc.spacing, 2.0, 1e-9, '读出数字');
  ok(doc.closed === false, '读出布尔');
  ok(doc.nothing === null, '读出 null');
  ok(doc.name === '带 空格 的名字', '读出双引号字符串');
  ok(doc.quoted === '另一个', '读出单引号字符串');
  ok(doc.materials.length === 2, '读出流式列表');
  ok(doc.materials[0].name === 'asphalt' && doc.materials[0].u_scale === 0.1667, '读出流式映射');
  ok(doc.materials[1].name === 'gravel' && doc.materials[1].u_scale === 0.25, '读出多行的列表项');
  ok(doc.routes[0].control_points.length === 2, '读出嵌套列表');
  ok(doc.routes[0].control_points[1].pos[2] === 120.0, '读出嵌套列表里的流式映射');
}
{
  let threw = false;
  try {
    parseYaml('a: 1\na: 2');
  } catch {
    threw = true;
  }
  ok(threw, '重复的键会报错');
}
{
  let threw = false;
  try {
    parseYaml('a:\n\tb: 1');
  } catch {
    threw = true;
  }
  ok(threw, '制表符缩进会报错');
}

// ---------------------------------------------------------------- the spline

console.log('[TRACK-YAML] === 样条与等弧长烘焙 ===');
{
  const line = new Spline([{ x: 0, y: 0, z: 0 }, { x: 0, y: 0, z: 240 }]);
  near(line.length, 240, 1e-6, '直线的弧长就是两点距离');
  const at = line.at(100);
  near(at.z, 100, 1e-6, '直线上的采样点落在弧长上');
  near(Math.hypot(at.tx, at.tz), 1, 1e-9, '切线是单位向量');
}
{
  // A quarter circle of radius 10: the spline through the points has to
  // measure about a quarter of the circumference.
  const r = 10;
  const pts = [];
  for (let i = 0; i <= 3; i++) {
    const a = (i / 3) * (Math.PI / 2);
    pts.push({ x: r * Math.cos(a), y: 0, z: r * Math.sin(a) });
  }
  const arc = new Spline(pts);
  const exact = (Math.PI * r) / 2;
  ok(Math.abs(arc.length - exact) / exact < 0.01,
    `四分之一圆的弧长接近真值 (${arc.length.toFixed(3)} vs ${exact.toFixed(3)})`);
}
{
  // The samples have to be evenly spaced **along the road**, not evenly spaced
  // in the spline parameter — that is the whole point of the arc-length
  // table.  The length of the curve between two baked samples has to come out
  // as the nominal spacing.
  const R = 40;
  const pts = [];
  for (let i = 0; i <= 8; i++) {
    const a = (i / 8) * Math.PI;
    pts.push({ x: R * Math.cos(a), y: 0, z: R * Math.sin(a) });
  }
  const arc = new Spline(pts);
  const spacing = 5;
  let worst = 0;
  let prev = arc.at(0);
  for (let s = spacing; s <= arc.length - 1e-6; s += spacing) {
    const p = arc.at(s);
    const l = arc.arcBetween(prev.u, p.u);
    worst = Math.max(worst, Math.abs(l - spacing));
    prev = p;
  }
  ok(worst < 0.01, `烘焙出来的采样点沿弧长均匀（最大偏差 ${(worst * 1000).toFixed(2)} mm）`);
}

// ---------------------------------------------------------------- the model

console.log('[TRACK-YAML] === 编译出来的赛道模型 ===');
{
  const file = path.join(ROOT, 'source', 'tracks', 'straight_test.yaml');
  ok(fs.existsSync(file), '直线测试赛道的描述存在');
  const modelPath = path.join(ROOT, 'generated', 'tracks', 'straight_test.json');
  ok(fs.existsSync(modelPath), '编译产物存在（先跑 make tracks-yaml）');
  if (fs.existsSync(modelPath)) {
    const d = JSON.parse(fs.readFileSync(modelPath, 'utf8'));
    const HEAD = 8;
    const stride = d.stride;
    const count = d.samples.length / (HEAD + stride * 3);
    ok(count > 100, `${count} 个采样点`);
    near(d.length, 400, 0.2, '路线长度');

    const sample = (i) => {
      const o = i * (HEAD + stride * 3);
      const segs = d.samples[o + 7];
      const bands = [];
      for (let k = 0; k < segs; k++) {
        const b = o + HEAD + k * stride;
        bands.push({
          mat: d.samples[b], dL: d.samples[b + 1], dR: d.samples[b + 2],
          yL: d.samples[b + 3], yR: d.samples[b + 4],
        });
      }
      return {
        s: d.samples[o], x: d.samples[o + 1], y: d.samples[o + 2], z: d.samples[o + 3],
        tx: d.samples[o + 4], tz: d.samples[o + 5], hw: d.samples[o + 6], bands,
      };
    };

    // The samples are evenly spaced and the route is straight.
    let worstStep = 0;
    let worstX = 0;
    for (let i = 1; i < count; i++) {
      const a = sample(i - 1);
      const b = sample(i);
      worstStep = Math.max(worstStep, Math.abs((b.s - a.s) - d.sample_spacing));
      worstX = Math.max(worstX, Math.abs(b.x - a.x));
    }
    ok(worstStep < 1e-6, `采样点的弧长间隔都是 ${d.sample_spacing} m（最大偏差 ${worstStep.toFixed(6)}）`);
    ok(worstX < 1e-6, '路线是直的（横向偏移 0）');

    // The cross-section tiles the width of the road: the bands touch, and
    // the road spans the whole width.
    let gaps = 0;
    let wrongWidth = 0;
    // The description: 9 m wide up to s = 200, then down to 7 m at s = 400.
    const expectWidth = (s) => (s <= 200 ? 9.0 : 9.0 - (2.0 * (s - 200)) / 200);
    for (let i = 0; i < count; i++) {
      const sm = sample(i);
      for (let k = 1; k < sm.bands.length; k++) {
        if (Math.abs(sm.bands[k - 1].dR - sm.bands[k].dL) > 1e-6) gaps += 1;
      }
      const span = sm.bands[sm.bands.length - 1].dR - sm.bands[0].dL;
      const asphalt = sm.bands.find((b) => b.mat === 0);
      if (!asphalt) wrongWidth += 1;
      // The compiler rounds the band edges to the centimetre, so the width is
      // only exact to that.
      else if (Math.abs(asphalt.dR - asphalt.dL - expectWidth(sm.s)) > 0.02) wrongWidth += 1;
      if (Math.abs(span - 10) > 0.02) wrongWidth += 1;
    }
    ok(gaps === 0, `横截面的材质带首尾相接（${gaps} 处断开）`);
    ok(wrongWidth === 0, '路宽沿着路线从 9 m 收到 7 m，横截面跟着变');

    // The start line sits on a sample, the finish line is the end.
    const first = sample(0);
    const last = sample(count - 1);
    const startIdx = Math.min(Math.round(d.start_s / d.sample_spacing), count - 1);
    const startSample = sample(startIdx);
    near(Math.hypot(d.start.x - startSample.x, d.start.z - startSample.z), 0, 0.01, '起跑线落在采样点上');
    near(Math.hypot(d.finish.x - last.x, d.finish.z - last.z), 0, 1e-6, '终点线就是路线的末端');
    near(d.start_s, 20, 0.1, '起跑线在 20 m 处');

    // The checkpoints are on the route and in order.
    let ordered = true;
    let offRoute = 0;
    let prevS = -1;
    for (const cp of d.checkpoints) {
      if (cp.s < prevS) ordered = false;
      prevS = cp.s;
      const idx = Math.round(cp.s / d.sample_spacing);
      const sm = sample(Math.min(idx, count - 1));
      if (Math.hypot(cp.x - sm.x, cp.z - sm.z) > 0.05) offRoute += 1;
    }
    ok(ordered, '检查点沿着路线排好序');
    ok(offRoute === 0, '检查点都落在采样点上');
    ok(d.checkpoints.length >= 2, `${d.checkpoints.length} 个检查点`);
    ok(d.checkpoints[d.checkpoints.length - 1].s > d.length * 0.9, '检查点一直铺到终点');

    // The ground around the road.
    const terrain = d.terrain;
    ok(!!terrain, '编译出来的模型带着地形');
    if (terrain) {
      const names = Object.keys(terrain.profiles);
      ok(names.length >= 1, `${names.length} 个地形剖面`);
      // The breaks have to agree **per side**: at the boundary between two
      // profiles the ground blends, break by break — but the left side and
      // the right side may have a different number of them (a cliff on one
      // side, a hillside on the other).
      const sideCount = (side) => {
        const seen = new Map();
        for (const seg of terrain.segments) seen.set(seg[side], terrain.profiles[seg[side]].length);
        return [...seen.values()];
      };
      const leftCounts = sideCount('left');
      const rightCounts = sideCount('right');
      ok(leftCounts.every((c) => c === leftCounts[0]),
        `左侧剖面的坡折点数一致（${leftCounts.join(', ')}）`);
      ok(rightCounts.every((c) => c === rightCounts[0]),
        `右侧剖面的坡折点数一致（${rightCounts.join(', ')}）`);
      // The breaks of a profile go outwards and their heights are finite.
      let bad = 0;
      for (const n of names) {
        let lastOut = -Infinity;
        for (const b of terrain.profiles[n]) {
          if (!(b.out > lastOut)) bad += 1;
          lastOut = b.out;
          if (!Number.isFinite(b.dz)) bad += 1;
          if (b.mat < 0 || b.mat >= d.materials.length) bad += 1;
        }
      }
      ok(bad === 0, '剖面的坡折点：横向距离递增、高度有限、材质有效');
      // The ground has to cover the whole route.
      const segs = terrain.segments;
      ok(segs.length > 0, `${segs.length} 段地形`);
      let cover = 0;
      let gap = 0;
      for (const seg of segs) {
        if (seg.s0 > cover + 1e-6) gap += 1;
        cover = Math.max(cover, seg.s1);
      }
      ok(gap === 0, '地形分段首尾相接，没有缺口');
      ok(cover >= d.length - 0.5, `地形铺到了路线末端（${cover} vs ${d.length}）`);
      // The profiles the segments name have to exist.
      let unknown = 0;
      for (const seg of segs) {
        if (!terrain.profiles[seg.left]) unknown += 1;
        if (!terrain.profiles[seg.right]) unknown += 1;
      }
      ok(unknown === 0, '分段引用的剖面都存在');
      // The blend has to be shorter than the segment it blends in.
      ok(terrain.blend > 0 && terrain.blend < d.length, `混合长度 ${terrain.blend} m`);
    }

    // The structures on the edge of the road.
    ok(Array.isArray(d.structures) && d.structures.length > 0, `${d.structures.length} 个结构`);
    let badStruct = 0;
    for (const st of d.structures || []) {
      if (st.type !== 'guardrail') badStruct += 1;
      if (!(st.to_s > st.from_s)) badStruct += 1;
      if (st.from_s < 0 || st.to_s > d.length + 1) badStruct += 1;
      if (!['left', 'right', 'both'].includes(st.side)) badStruct += 1;
    }
    ok(badStruct === 0, '结构：类型、范围、边都对');

    // The materials carry their normal and packed maps.  The runtime only
    // sees what the compiler writes out: a map dropped here is a material
    // that silently renders without it.
    let noMap = 0;
    let withNormal = 0;
    for (const m of d.materials) {
      if (typeof m.normal !== 'string' || typeof m.orm !== 'string') noMap += 1;
      for (const key of ['normal', 'orm']) {
        if (!m[key]) continue;
        if (!fs.existsSync(path.join(ROOT, m[key].replace(/^res:\/\//, '')))) noMap += 1;
        if (key === 'normal') withNormal += 1;
      }
    }
    ok(noMap === 0, '材质都带着法线贴图与打包贴图，路径存在');
    ok(withNormal === d.materials.length,
      `每个材质都有法线贴图（${withNormal}/${d.materials.length}）`);

    // The features: the bridges and tunnels the road runs through.
    ok(Array.isArray(d.features) && d.features.length > 0,
      `${(d.features || []).length} 个特征（桥 / 隧道）`);
    let badFeature = 0;
    let prevTo = -1;
    for (const f of d.features || []) {
      if (!['bridge', 'tunnel'].includes(f.type)) badFeature += 1;
      if (!(f.to_s > f.from_s)) badFeature += 1;
      if (f.from_s < 0 || f.to_s > d.length + 1) badFeature += 1;
      if (f.to_s - f.from_s < 10) badFeature += 1;
      if (f.from_s < prevTo - 1e-6) badFeature += 1;
      prevTo = Math.max(prevTo, f.to_s);
      if (f.type === 'bridge') {
        if (!Array.isArray(f.piers) || !['left', 'right', 'both', 'none'].includes(f.railings)) {
          badFeature += 1;
        } else {
          for (const p of f.piers) if (!(p > f.from_s && p < f.to_s)) badFeature += 1;
          for (let i = 1; i < f.piers.length; i++) {
            if (f.piers[i] - f.piers[i - 1] < 6) badFeature += 1;
          }
        }
      } else if (typeof f.lights !== 'boolean') {
        badFeature += 1;
      }
    }
    ok(badFeature === 0, '特征：类型、范围、不重叠、桥墩位置、隧道灯都合法');
    for (const f of d.features || []) {
      if (f.type === 'bridge') {
        ok(f.piers.length >= 1, `桥 ${f.from_s}~${f.to_s} m：${f.piers.length} 个桥墩（${f.piers.join(', ')} m）`);
      } else if (f.type === 'tunnel') {
        ok(f.to_s - f.from_s >= 10, `隧道 ${f.from_s}~${f.to_s} m：${(f.to_s - f.from_s).toFixed(0)} m，灯 ${f.lights ? '亮' : '不亮'}`);
      }
    }
    ok((d.features || []).some((f) => f.type === 'bridge'), '测试道上有桥');
    ok((d.features || []).some((f) => f.type === 'tunnel'), '测试道上有隧道');

    // The branches: the roads that leave the route and come back.
    ok(Array.isArray(d.branches) && d.branches.length > 0,
      `${(d.branches || []).length} 条支线`);
    let badBranch = 0;
    for (const b of d.branches || []) {
      if (typeof b.id !== 'string' || b.id.length === 0) badBranch += 1;
      if (!(b.to_s > b.from_s)) badBranch += 1;
      if (b.from_s < 0 || b.to_s > d.length + 1) badBranch += 1;
      if (b.to_s - b.from_s < 20) badBranch += 1;
      for (const f of d.features || []) {
        if (b.from_s < f.to_s - 1e-6 && b.to_s > f.from_s + 1e-6) badBranch += 1;
      }
      const flat = b.samples || [];
      const strideB = 8 + d.stride * 3;
      if (flat.length === 0 || flat.length % strideB !== 0) {
        badBranch += 1;
        continue;
      }
      const bn = flat.length / strideB;
      if (bn < 2) badBranch += 1;
      const bsample = (i) => {
        const o = i * strideB;
        const segs = flat[o + 7];
        const bands = [];
        for (let k = 0; k < segs; k++) {
          const o2 = o + 8 + k * d.stride;
          bands.push({ mat: flat[o2], dL: flat[o2 + 1], dR: flat[o2 + 2] });
        }
        return {
          s: flat[o], x: flat[o + 1], y: flat[o + 2], z: flat[o + 3],
          tx: flat[o + 4], tz: flat[o + 5], hw: flat[o + 6], bands,
        };
      };
      // The samples span the branch, one spacing apart, and the bands tile
      // the road.
      let worstStep = 0;
      let gaps = 0;
      let leaves = 0;
      for (let i = 0; i < bn; i++) {
        const sm = bsample(i);
        if (i > 0) {
          const prev = bsample(i - 1);
          if (i < bn - 1) worstStep = Math.max(worstStep, Math.abs((sm.s - prev.s) - d.sample_spacing));
          if (sm.s < prev.s) gaps += 1;
        }
        for (let k = 1; k < sm.bands.length; k++) {
          if (Math.abs(sm.bands[k - 1].dR - sm.bands[k].dL) > 0.02) gaps += 1;
        }
        // Distance to the main centerline (nearest main sample in XZ).
        let near = Infinity;
        for (let j = 0; j < count; j++) {
          const ms = sample(j);
          const dd = Math.hypot(sm.x - ms.x, sm.z - ms.z);
          if (dd < near) near = dd;
        }
        if (near > 6.0) leaves += 1;
      }
      if (worstStep > 0.02) badBranch += 1;
      if (gaps !== 0) badBranch += 1;
      if (leaves === 0) badBranch += 1;
      // The ends sit on the route: at from_s and at to_s.
      const endNear = (sEnd, x, z) => {
        let best = 0;
        let bd = Infinity;
        for (let j = 0; j < count; j++) {
          const ms = sample(j);
          const dd = Math.abs(ms.s - sEnd);
          if (dd < bd) { bd = dd; best = j; }
        }
        const ms = sample(best);
        return Math.hypot(x - ms.x, z - ms.z);
      };
      const b0 = bsample(0);
      const b1 = bsample(bn - 1);
      if (endNear(b.from_s, b0.x, b0.z) > 0.1) badBranch += 1;
      if (endNear(b.to_s, b1.x, b1.z) > 0.1) badBranch += 1;
      if (Math.abs(b1.s - b.length) > 0.1) badBranch += 1;
    }
    ok(badBranch === 0, '支线：id / 范围 / 采样 / 横截面 / 两端接主线 / 离开主线都合法');
    for (const b of d.branches || []) {
      ok(b.to_s - b.from_s >= 20,
        `支线 ${b.id}：主线 ${b.from_s}~${b.to_s} m，长 ${b.length} m，` +
        `${(b.samples || []).length / (8 + d.stride * 3)} 个采样`);
    }

    // The props: the small things standing along the road.
    ok(Array.isArray(d.props) && d.props.length > 0,
      `${(d.props || []).length} 条小件规则`);
    let badProp = 0;
    for (const p of d.props || []) {
      if (typeof p.model !== 'string' || p.model.length === 0) badProp += 1;
      if (typeof p.path !== 'string'
        || !p.path.startsWith('res://assets/scenery/models/structures/')) badProp += 1;
      if (typeof p.path === 'string' && p.path.startsWith('res://')
        && !fs.existsSync(path.join(ROOT, p.path.slice('res://'.length)))) badProp += 1;
      if (!(p.scale > 0)) badProp += 1;
      if (!['left', 'right', 'both'].includes(p.side)) badProp += 1;
      if (!['along', 'against', 'road', 'out'].includes(p.facing)) badProp += 1;
      if (!(p.from_s >= 0) || !(p.to_s <= d.length + 1)) badProp += 1;
      if (p.to_s < p.from_s) badProp += 1;
      if (!(p.spacing >= 2)) badProp += 1;
      if (!(p.offset >= 0)) badProp += 1;
      if (typeof p.yaw !== 'number' || !Number.isFinite(p.yaw)) badProp += 1;
      if (!['ground', 'gantry'].includes(p.mount)) badProp += 1;
    }
    ok(badProp === 0, '小件：模型在 structures 组且文件存在 / 范围 / 间距 / 偏移 / 朝向 / 架法都合法');
    const propModels = new Set((d.props || []).map((p) => p.model));
    for (const want of ['lamp_curved', 'sign_warning', 'barrier_new_jersey', 'fence_construction', 'cone']) {
      ok(propModels.has(want), `测试道上有 ${want}`);
    }
    ok((d.props || []).some((p) => p.mount === 'gantry'), '测试道上有跨路龙门架');
    for (const p of d.props || []) {
      ok(true, `小件 ${p.model}：${p.side} ${p.from_s}~${p.to_s} m，每 ${p.spacing} m，` +
        `离路缘 ${p.offset} m，朝向 ${p.facing}${p.yaw ? ` + ${p.yaw}°` : ''}`);
    }

    // The settlements: the buildings along the road.
    ok(Array.isArray(d.settlements) && d.settlements.length > 0,
      `${(d.settlements || []).length} 条建筑群规则`);
    let badSettle = 0;
    for (const st of d.settlements || []) {
      if (!Array.isArray(st.models) || st.models.length === 0) badSettle += 1;
      for (const m of st.models || []) {
        if (typeof m.model !== 'string' || m.model.length === 0) badSettle += 1;
        if (typeof m.path !== 'string' || !m.path.startsWith('res://assets/scenery/models/')
          || !/\/(houses|buildings|industrial)\//.test(m.path)) badSettle += 1;
        if (typeof m.path === 'string' && m.path.startsWith('res://')
          && !fs.existsSync(path.join(ROOT, m.path.slice('res://'.length)))) badSettle += 1;
        if (!(m.scale > 0)) badSettle += 1;
      }
      if (!['left', 'right', 'both'].includes(st.side)) badSettle += 1;
      if (!['along', 'against', 'road', 'out'].includes(st.facing)) badSettle += 1;
      if (!(st.from_s >= 0) || !(st.to_s <= d.length + 1)) badSettle += 1;
      if (st.to_s < st.from_s) badSettle += 1;
      if (!(st.spacing >= 8)) badSettle += 1;
      if (!(st.offset_min >= 5)) badSettle += 1;
      if (st.offset_max < st.offset_min) badSettle += 1;
      if (typeof st.yaw !== 'number' || !Number.isFinite(st.yaw)) badSettle += 1;
    }
    ok(badSettle === 0, '建筑群：模型池在建筑组且文件存在 / 侧 / 朝向 / 范围 / 间距 / 偏移带都合法');
    ok((d.settlements || []).some((st) => (st.models || []).some((m) => m.model.startsWith('house_'))),
      '测试道上有郊区房');
    ok((d.settlements || []).some((st) => (st.models || []).some((m) => m.model.startsWith('building_'))),
      '测试道上有商业楼');
    for (const st of d.settlements || []) {
      ok(true, `建筑群 ${st.side} ${st.from_s}~${st.to_s} m，每 ${st.spacing} m，` +
        `离路缘 ${st.offset_min}~${st.offset_max} m，` +
        `${(st.models || []).map((m) => m.model).join(' / ')}，朝向 ${st.facing}`);
    }

    // The highways: the roads running beside the route at a level of their own.
    ok(Array.isArray(d.highways) && d.highways.length > 0,
      `${(d.highways || []).length} 条平行高速路`);
    let badHighway = 0;
    const hwStride = 8 + d.stride * 3;
    for (const h of d.highways || []) {
      if (typeof h.id !== 'string' || h.id.length === 0) badHighway += 1;
      if (!['left', 'right'].includes(h.side)) badHighway += 1;
      if (!(h.to_s > h.from_s)) badHighway += 1;
      if (h.from_s < 0 || h.to_s > d.length + 1) badHighway += 1;
      if (h.to_s - h.from_s < 40) badHighway += 1;
      if (!(h.lateral > 0)) badHighway += 1;
      if (!(h.width > 1)) badHighway += 1;
      if (typeof h.height !== 'number' || !Number.isFinite(h.height)) badHighway += 1;
      if (!['both', 'left', 'right', 'none'].includes(h.railings)) badHighway += 1;
      if (!(h.pier_spacing >= 6)) badHighway += 1;
      if (h.traffic) {
        const t = h.traffic;
        if (!Number.isInteger(t.count) || t.count < 0 || t.count > 64) badHighway += 1;
        if (!(t.speed > 0) || t.speed > 60) badHighway += 1;
        if (!(t.lane_offset > 0) || t.lane_offset > h.width / 2 - 1.5) badHighway += 1;
        if (!['both', 'forward', 'backward'].includes(t.direction)) badHighway += 1;
      }
      if (h.gantries) {
        const g = h.gantries;
        if (!(g.to_s > g.from_s)) badHighway += 1;
        if (g.from_s < h.from_s - 1e-6 || g.to_s > h.to_s + 1e-6) badHighway += 1;
        if (!(g.spacing >= 2)) badHighway += 1;
        if (typeof g.yaw !== 'number' || !Number.isFinite(g.yaw)) badHighway += 1;
        if (typeof g.path !== 'string'
          || !g.path.startsWith('res://assets/scenery/models/structures/')) badHighway += 1;
      }
      for (const f of d.features || []) {
        if (f.type === 'tunnel' && h.from_s < f.to_s - 1e-6 && h.to_s > f.from_s + 1e-6) badHighway += 1;
      }
      const flat = h.samples || [];
      if (flat.length === 0 || flat.length % hwStride !== 0) {
        badHighway += 1;
        continue;
      }
      const hn = flat.length / hwStride;
      if (hn < 2) badHighway += 1;
      const hsample = (i) => {
        const o = i * hwStride;
        const segs = flat[o + 7];
        const bands = [];
        for (let k = 0; k < segs; k++) {
          const o2 = o + 8 + k * d.stride;
          bands.push({ mat: flat[o2], dL: flat[o2 + 1], dR: flat[o2 + 2] });
        }
        return {
          s: flat[o], x: flat[o + 1], y: flat[o + 2], z: flat[o + 3],
          tx: flat[o + 4], tz: flat[o + 5], hw: flat[o + 6], bands,
        };
      };
      let worstStep = 0;
      let gaps = 0;
      let offLateral = 0;
      let offHeight = 0;
      let wrongSide = 0;
      for (let i = 0; i < hn; i++) {
        const sm = hsample(i);
        if (i > 0) {
          const prev = hsample(i - 1);
          if (i < hn - 1) worstStep = Math.max(worstStep, Math.abs((sm.s - prev.s) - d.sample_spacing));
          if (sm.s < prev.s) gaps += 1;
        }
        for (let k = 1; k < sm.bands.length; k++) {
          if (Math.abs(sm.bands[k - 1].dR - sm.bands[k].dL) > 0.02) gaps += 1;
        }
        // The sample sits beside the route: `lateral` metres off the main
        // centerline on the named side, `height` above its surface.
        const mainS = h.from_s + sm.s;
        const ms = sample(Math.min(count - 1, Math.max(0, Math.round(mainS / d.sample_spacing))));
        const dx = sm.x - ms.x;
        const dz = sm.z - ms.z;
        const lateral = Math.abs(-ms.tz * dx + ms.tx * dz);
        if (Math.abs(lateral - h.lateral) > 0.05) offLateral += 1;
        if (Math.abs((sm.y - ms.y) - h.height) > 0.05) offHeight += 1;
        // The side: the offset along the right vector (-tz, tx) has the sign
        // of the side.
        const right = -ms.tz * dx + ms.tx * dz;
        if ((h.side === 'right' ? 1 : -1) * right < 0) wrongSide += 1;
      }
      if (worstStep > 0.02) badHighway += 1;
      if (gaps !== 0) badHighway += 1;
      if (offLateral !== 0) badHighway += 1;
      if (offHeight !== 0) badHighway += 1;
      if (wrongSide !== 0) badHighway += 1;
      if (Math.abs(hn * d.sample_spacing - d.sample_spacing - h.length) > 0.05) badHighway += 1;
    }
    ok(badHighway === 0,
      '高速路：id / 侧 / 范围 / 宽度 / 离中线距离 / 高度 / 护栏 / 桥墩间距 / 采样位置都合法');
    ok((d.highways || []).some((h) => h.railings !== 'none'), '测试道上高速路有护栏');
    ok((d.highways || []).some((h) => h.traffic && h.traffic.count > 0), '测试道上高速路有车流');
    ok((d.highways || []).some((h) => h.gantries), '测试道上高速路有龙门架');
    for (const h of d.highways || []) {
      const traffic = h.traffic
        ? `，车流 ${h.traffic.count} 辆 ${h.traffic.speed} m/s 车道 ${h.traffic.lane_offset} m ${h.traffic.direction}`
        : '，无车流';
      const gantries = h.gantries
        ? `，龙门架每 ${h.gantries.spacing} m`
        : '，无龙门架';
      ok(true, `平行高速路 ${h.id}：${h.side} 侧，主线 ${h.from_s}~${h.to_s} m，` +
        `离中线 ${h.lateral} m，宽 ${h.width} m，高 ${h.height} m，` +
        `${(h.samples || []).length / hwStride} 个采样，每 ${h.pier_spacing} m 一根桥墩，护栏 ${h.railings}` +
        traffic + gantries);
    }

    // The biomes: what grows where.
    const biomes = d.biomes;
    ok(!!biomes, '编译出来的模型带着生物群系');
    if (biomes) {
      const kinds = Object.keys(biomes.kinds);
      ok(kinds.length >= 1, `${kinds.length} 种群系`);
      const segs = biomes.segments;
      ok(segs.length > 0, `${segs.length} 段群系`);
      let cover = 0;
      let gap = 0;
      let unknown = 0;
      for (const seg of segs) {
        if (seg.s0 > cover + 1e-6) gap += 1;
        cover = Math.max(cover, seg.s1);
        if (!biomes.kinds[seg.kind]) unknown += 1;
      }
      ok(gap === 0, '群系分段首尾相接，没有缺口');
      ok(cover >= d.length - 0.5, `群系铺到了路线末端（${cover} vs ${d.length}）`);
      ok(unknown === 0, '群系分段引用的群系都存在');
      // Every density has to be a sane number, and every model a real one.
      let badDensity = 0;
      for (const k of kinds) {
        for (const what of ['trees', 'bushes', 'rocks', 'grass']) {
          const v = biomes.kinds[k][what];
          if (!Number.isFinite(v) || v < 0) badDensity += 1;
        }
      }
      ok(badDensity === 0, '群系密度都是非负数');
      const pool = Object.values(biomes.models).flat();
      ok(pool.length > 0, `散布用的模型 ${pool.length} 个`);
      ok(pool.every((p) => p.startsWith('res://assets/scenery/models/')),
        '模型路径都指向素材库');
      ok(pool.every((p) => biomes.scales[p] > 0), '每个模型都带着缩放系数');
      // The left and the right side of the terrain may differ — that is what
      // makes a cliff on one side and a hillside on the other.
      const sides = new Set();
      for (const t of terrain.segments) {
        sides.add(`${terrain.profiles[t.left].length}/${terrain.profiles[t.right].length}`);
      }
      ok(sides.size >= 1, `左右坡折点数：${[...sides].join('、')}`);
    }

    // The minimap follows the route.
    const miniPath = path.join(ROOT, 'generated', 'minimap', 'straight_test.json');    ok(fs.existsSync(miniPath), '小地图路网存在');
    if (fs.existsSync(miniPath)) {
      const mini = JSON.parse(fs.readFileSync(miniPath, 'utf8'));
      const pts = mini.chains[0].pts;
      let worst = 0;
      for (const p of pts) {
        const s = p[1];
        const sm = sample(Math.min(Math.round(s / d.sample_spacing), count - 1));
        worst = Math.max(worst, Math.hypot(p[0] - sm.x, p[1] - sm.z));
      }
      ok(worst < 0.6, `小地图的路点跟着路线走（最大偏差 ${worst.toFixed(3)} m）`);
      ok(pts.length > 10, `${pts.length} 个路点`);
    }
  }
}

console.log(`[TRACK-YAML] ${failed} failures`);
process.exit(failed > 0 ? 1 : 0);
