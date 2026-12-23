// 路线生成器：按「路线要素表」（直段 / 弯段 + 半径 + 缓和段）积分出一条
// 山路的控制点，打印成赛道 YAML 的 control_points 段。
//
//   node tools/gen_route.mjs [--yaml]
//
// 航向：0 = 正北（+Z），正 = 往右（+X）。
//
// 这条路线是 alpine_pass（云岭盘山道）的出处：控制点、段落边界、高程都是
// 这里算出来的，YAML 里的其它段（地形 / 群系 / 桥隧 / 支线 / 小件）按这里
// 打印的段落边界手填。
//
// 两条硬约束（不满足就退出码 1，别把这样的路线写进赛道）：
//
// 1. **路线的最小曲率半径必须大于走廊半宽**。走廊带地形是沿着路扫出来的
//    一条 ±CORRIDOR_HALF 的带子，带子内侧的半径是 R − CORRIDOR_HALF；
//    R 比它还小的时候，带子会从弯心穿过去**对折** —— 上面的路被下面的
//    地形埋掉，地形自己叠自己。
// 2. **路线的最小自接近距离必须大于走廊半宽**。路要是从带子宽以内绕回
//    自己，另一段路的地形会盖住这一段的路。回头弯的两条腿之间正好是这个
//    关系：腿距 2R，带子各铺 R，两条带子中间还有一条缝（弯的内侧没有地面，
//    从驾驶位上看不出来，俯视能看见）。
//
// 为什么弯段要带缓和段（clothoid）：曲率在「直段 ↔ 圆弧」处直接跳变，样条
// 会在那个尖角处把半径切得比设计值还紧（标称 R=250，样条实际的最小半径
// 只有 156 m）。加缓和段之后曲率是连续的，最小半径回到设计值附近。
//
// 积分出「我想要的路线」后，用同一套 Spline 再算一遍实际样条，量两者的
// 偏差 —— 偏得多说明控制点太稀（发夹弯那里最容易被样条切掉）。

import { Spline } from './lib/spline.mjs';

const CP_SPACING = 25.0;   // 控制点间距（米）

// --- 路线要素表
//   len: 段长（直段）
//   deg: 转过的角度（弯段，正 = 右）
//   r:   弯段半径（m）
//   tr:  缓和段长（m）：曲率从 0 平滑升到 1/r，再平滑降回来
const ALIGN = [
  { len: 700 },                                    // 谷底直道，往北爬
  { deg: 180, r: 280, tr: 120 },                   // 回头弯 1 → 往南
  { len: 700 },                                    // 往南下坡
  { deg: -180, r: 280, tr: 120 },                  // 回头弯 2 → 往北
  { len: 534 },                                    // 回到村子
];

// --- 坡度剖面：[弧长, 坡度（%）]。高程由坡度积分出来 —— 这才是真实道路的
// 竖向设计方式：先定每一段的坡度，再积成高程。坡度直接可控，不会出现
// 「smoothstep 在两点中间冲到 1.5 倍平均坡度」那种尖坡。
const GRADE = [
  [0, 3.0], [300, 6.0], [950, 7.0], [1720, 4.0], [2120, 1.5],
  [2320, -2.0], [2680, -5.0], [3120, -4.0], [3730, -2.0], [3940, -1.0],
];

// --- 走廊半宽（m）：地形带子从路缘往外铺多远。
// 必须小于路线的最小曲率半径，否则带子在弯心对折。这个数要和赛道 YAML 里
// 地形剖面最后一个坡折点的 out 一致（alpine_pass 是 220 m）。
const CORRIDOR_HALF = 220.0;

// 余量要求（m）：最小曲率半径比走廊半宽至少要大这么多，才算「撑得住」。
const RADIUS_MARGIN = 20.0;

function smoothstep(t) {
  const c = Math.min(1, Math.max(0, t));
  return c * c * (3 - 2 * c);
}

function profile(knots, s) {
  if (s <= knots[0][0]) return knots[0][1];
  const last = knots[knots.length - 1];
  if (s >= last[0]) return last[1];
  for (let i = 0; i + 1 < knots.length; i++) {
    const [s0, v0] = knots[i];
    const [s1, v1] = knots[i + 1];
    if (s >= s0 && s <= s1) {
      return v0 + (v1 - v0) * smoothstep((s - s0) / (s1 - s0));
    }
  }
  return last[1];
}

/** 高程：坡度剖面积分（起点 0 m）。沿路一行行积出来，不是每次从头算。 */
function makeElevation() {
  let y = 0;
  let sPrev = 0;
  return {
    /** 从 sPrev 走到 s 的这一小段，高程涨了多少。 */
    step(s) {
      const dy = profile(GRADE, sPrev) * (s - sPrev) / 100;
      y += dy;
      sPrev = s;
      return y;
    },
    get y() { return y; },
  };
}

// --- 积分：直段走直线，弯段是「缓和段 + 恒曲率段 + 缓和段」
const TOTAL = ALIGN.reduce((a, e) => {
  if (!e.deg) return a + e.len;
  const kMax = 1 / e.r;
  const theta = Math.abs(e.deg) * Math.PI / 180;
  return a + theta / kMax + e.tr;      // 恒曲率段 theta/kMax，两端各一段缓和段
}, 0);

const path = [];
let x = 0, z = 0;
let hdg = 0;          // 弧度，0 = 正北
let s = 0;
const elev = makeElevation();
path.push({ s: 0, x, y: 0, z });
for (const el of ALIGN) {
  if (!el.deg) {
    for (let d = 0; d < el.len; d += 1) {
      const ns = s + d;
      x += Math.sin(hdg) * 1;
      z += Math.cos(hdg) * 1;
      path.push({ s: ns, x, y: elev.step(ns), z });
    }
    s += el.len;
  } else {
    const sign = Math.sign(el.deg);
    const theta = Math.abs(el.deg) * Math.PI / 180;
    const kMax = 1 / el.r;
    const tr = el.tr;
    const midLen = Math.max(0, theta / kMax - tr);
    const segLen = tr + midLen + tr;
    const step = 0.25;
    for (let d = 0; d < segLen; d += step) {
      const ns = s + d;
      let k;
      if (tr > 0 && d < tr) k = kMax * smoothstep(d / tr);
      else if (tr > 0 && d > segLen - tr) k = kMax * smoothstep((segLen - d) / tr);
      else k = kMax;
      hdg += sign * k * step;
      x += Math.sin(hdg) * step;
      z += Math.cos(hdg) * step;
      path.push({ s: ns, x, y: elev.step(ns), z });
    }
    s += segLen;
  }
}
path.push({ s: TOTAL, x, y: elev.step(TOTAL), z });

// --- 控制点：每隔 CP_SPACING 取一个
const cps = [];
let next = 0;
for (const p of path) {
  if (p.s >= next - 1e-9) {
    cps.push({ x: p.x, y: p.y, z: p.z, _s: p.s });
    next += CP_SPACING;
  }
}

// --- 样条 vs 我想要的路线：每个「想要的」点找最近的样条点（豪斯多夫距离）
const spline = new Spline(cps.map((p) => ({ x: p.x, y: p.y, z: p.z })));
const M = 4000;
const sp = [];
for (let i = 0; i <= M; i++) {
  const at = spline.at((i / M) * spline.length);
  sp.push(at);
}
let worst = 0, worstAt = 0;
const lastCpS = cps[cps.length - 1]._s;
for (const p of path) {
  if (p.s > lastCpS) continue;   // 最后一段控制点之后没样条，不比
  let best = Infinity;
  for (const q of sp) {
    const d = Math.hypot(q.x - p.x, q.z - p.z);
    if (d < best) best = d;
  }
  if (best > worst) { worst = best; worstAt = p.s; }
}

// --- 样条自己的最小曲率半径：走廊半宽必须小于它
let minR = Infinity, minRat = 0;
for (let i = 1; i < sp.length - 1; i++) {
  const a = sp[i - 1], b = sp[i], c = sp[i + 1];
  const v1 = { x: b.x - a.x, z: b.z - a.z };
  const v2 = { x: c.x - b.x, z: c.z - b.z };
  const l1 = Math.hypot(v1.x, v1.z), l2 = Math.hypot(v2.x, v2.z);
  if (l1 < 1e-9 || l2 < 1e-9) continue;
  const ang = Math.acos(Math.max(-1, Math.min(1, (v1.x * v2.x + v1.z * v2.z) / (l1 * l2))));
  const r = ang > 1e-9 ? ((l1 + l2) / 2) / ang : Infinity;
  if (r < minR) { minR = r; minRat = (i / M) * spline.length; }
}

// --- 自接近距离：路面离自己（不相邻的部分）最近有多远。
// 走廊带地形是「沿着路扫出来的一条 ±CORRIDOR_HALF 的带子」—— 路要是从
// 带子宽的一半以内绕回自己，带子就会和自己交叠：上面的路被下面的地形
// 埋掉，或者带子之间露出天缝。所以自接近距离必须大于两倍走廊半宽。
let minSelf = Infinity;
let minSelfAt = 0;
let minSelfOther = 0;
const NS = path.length;
for (let i = 0; i < NS; i++) {
  const a = path[i];
  for (let j = i + 1; j < NS; j++) {
    // 弧长相隔 400 m 以上才算「自己」（路的两条腿、支线、分岔）
    if (path[j].s - a.s < 400) continue;
    const b = path[j];
    const d = Math.hypot(a.x - b.x, a.z - b.z);
    if (d < minSelf) { minSelf = d; minSelfAt = a.s; minSelfOther = b.s; }
  }
}

// --- 平面图
const W = 96, H = 44;
let minx = Infinity, maxx = -Infinity, minz = Infinity, maxz = -Infinity;
for (const p of path) {
  minx = Math.min(minx, p.x); maxx = Math.max(maxx, p.x);
  minz = Math.min(minz, p.z); maxz = Math.max(maxz, p.z);
}
const grid = Array.from({ length: H }, () => new Array(W).fill(' '));
for (const p of path) {
  const cx = Math.round((p.x - minx) / (maxx - minx) * (W - 1));
  const cy = Math.round((p.z - minz) / (maxz - minz) * (H - 1));
  grid[H - 1 - cy][cx] = '#';
}
console.log(grid.map((r) => r.join('')).join('\n'));
console.log(`平面尺寸 ${(maxx - minx).toFixed(0)} × ${(maxz - minz).toFixed(0)} m`);
console.log(`样条长 ${spline.length.toFixed(1)} m，控制点 ${cps.length} 个，最大偏差 ${worst.toFixed(2)} m（s=${worstAt.toFixed(0)}）`);
let maxGrade = 0, maxGradeAt = 0;
let peakY = 0;
for (const p of path) peakY = Math.max(peakY, p.y);
for (let i = 1; i < path.length; i++) {
  const ds = path[i].s - path[i - 1].s;
  if (ds <= 1e-9) continue;
  const g = Math.abs((path[i].y - path[i - 1].y) / ds);
  if (g > maxGrade) { maxGrade = g; maxGradeAt = path[i].s; }
}
console.log(`最大坡度 ${(maxGrade * 100).toFixed(1)}%（s = ${maxGradeAt.toFixed(0)}），最高点 ${peakY.toFixed(0)} m，终点 ${path[path.length - 1].y.toFixed(0)} m`);
console.log(`样条最小曲率半径 ${minR.toFixed(0)} m（s=${minRat.toFixed(0)}） → 走廊半宽 ${CORRIDOR_HALF} m ${minR > CORRIDOR_HALF + RADIUS_MARGIN ? 'OK（余量 ' + (minR - CORRIDOR_HALF).toFixed(0) + ' m）' : '不够！带子会在弯心对折'}`);
console.log(`最小自接近 ${minSelf.toFixed(0)} m（s = ${minSelfAt.toFixed(0)} ↔ ${minSelfOther.toFixed(0)}）→ 需要 > ${CORRIDOR_HALF} m ${minSelf > CORRIDOR_HALF ? 'OK（余量 ' + (minSelf - CORRIDOR_HALF).toFixed(0) + ' m）' : '不够！另一段的地形会盖住这一段的路'}`);
// 段落的边界（地形/群系/桥隧要按这个分段）
let acc = 0;
const marks = [];
for (const el of ALIGN) {
  marks.push(acc);
  acc += el.deg ? (Math.abs(el.deg) * Math.PI / 180 * el.r + el.tr) : el.len;
}
marks.push(acc);
console.log(`段落边界 s = ${marks.map((v) => v.toFixed(0)).join(' / ')}`);

// --- 两条硬约束不满足就不许把这条路线写进赛道
const problems = [];
if (minR <= CORRIDOR_HALF + RADIUS_MARGIN) {
  problems.push(`最小曲率半径 ${minR.toFixed(0)} m 撑不住 ${CORRIDOR_HALF} m 的走廊带（余量要 ≥ ${RADIUS_MARGIN} m）：弯段加缓和段，或者把走廊半宽改小`);
}
if (minSelf <= CORRIDOR_HALF) {
  problems.push(`最小自接近 ${minSelf.toFixed(0)} m 不够（要 > ${CORRIDOR_HALF} m），另一段的地形会盖住这一段的路`);
}
if (worst > 1.0) {
  problems.push(`样条和理想路线差了 ${worst.toFixed(2)} m（s=${worstAt.toFixed(0)}），控制点太稀`);
}
if (problems.length) {
  console.error('\n路线不合格：');
  for (const p of problems) console.error('  ✗ ' + p);
  process.exitCode = 1;
}

if (process.argv.includes('--yaml')) {
  console.log('--- YAML ---');
  console.log(cps.map((p) =>
    `      - { pos: [${p.x.toFixed(2)}, ${p.y.toFixed(2)}, ${p.z.toFixed(2)}], width: 8.0 }`
  ).join('\n'));
}
