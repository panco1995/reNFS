// Level-aware route search for the track extractor.
//
// The road network of a level is rasterised into a grid and thinned into a
// skeleton. A plain Dijkstra over that skeleton is 2D: at a crossing the road
// below and the bridge above are the same pixels in plan view, so the route
// can hop from one level to the other. The extractor then drops 60 m in a
// single sample and the rebuilt road grows a wall where a ramp should be.
//
// This module routes on (pixel, height) instead of on pixels: two pixels are
// connected only when a car could actually drive from one to the other, i.e.
// when the road surface between them does not jump in height. A ramp still
// works, because its height changes gradually from pixel to pixel.

import { CELL } from './roadnet.mjs';

/** Heights within this distance belong to the same road level. */
const LEVEL_MERGE = 1.0;
/** How steep a road may be: metres of climb per metre travelled. */
const MAX_GRADE = 1.5;
/** Slack per step, so a short steep pitch is still drivable. */
const LEVEL_SLACK = 1.0;
/** How many levels one cell may hold (a crossing holds two). */
const MAX_LEVELS = 4;
/** How much the route pays for driving along the edge of the road. */
const CENTER_PULL = 1.0;

/** Adds a height to the list of levels of a cell, merging the close ones. */
function pushLevel(list, y) {
  for (let i = 0; i < list.length; i++) {
    if (Math.abs(list[i] - y) <= LEVEL_MERGE) return;
  }
  if (list.length < MAX_LEVELS) list.push(y);
}

/**
 * The road height(s) of every cell the road covers.
 *
 * The cell is asked at its own centre, but a diagonal road often misses it:
 * the road sheets are cut into strips and the cell centre lands between two
 * of them. So the height is taken the way the rasteriser sees the road — the
 * strip that crosses the cell's centre line — and the height is read at the
 * point of that strip closest to the cell centre.
 *
 * A crossing has two levels in the same cell — the road below and the bridge
 * above — and both are kept.
 */
function cellLevels(tris, W, H, minX, minZ) {
  const levels = new Map();
  const edges = (t) => [[t.a, t.b], [t.b, t.c], [t.c, t.a]];
  for (const t of tris) {
    const xs = [t.a[0], t.b[0], t.c[0]];
    const zs = [t.a[2], t.b[2], t.c[2]];
    const x0 = Math.max(0, Math.floor((Math.min(...xs) - minX) / CELL));
    const x1 = Math.min(W - 1, Math.ceil((Math.max(...xs) - minX) / CELL));
    const z0 = Math.max(0, Math.floor((Math.min(...zs) - minZ) / CELL));
    const z1 = Math.min(H - 1, Math.ceil((Math.max(...zs) - minZ) / CELL));
    for (let z = z0; z <= z1; z++) {
      const zc = minZ + (z + 0.5) * CELL;
      // Where the triangle crosses that line.
      const cuts = [];
      for (const [p, q] of edges(t)) {
        const za = p[2], zb = q[2];
        if ((zc >= za && zc < zb) || (zc >= zb && zc < za)) {
          const f = (zc - za) / (zb - za);
          cuts.push({ x: p[0] + (q[0] - p[0]) * f, y: p[1] + (q[1] - p[1]) * f });
        }
      }
      if (cuts.length < 2) continue;
      let lo = cuts[0], hi = cuts[0];
      for (const c of cuts) {
        if (c.x < lo.x) lo = c;
        if (c.x > hi.x) hi = c;
      }
      if (hi.x - lo.x < 1e-6) continue;
      const cx0 = Math.max(0, Math.floor((lo.x - minX) / CELL));
      const cx1 = Math.min(W - 1, Math.ceil((hi.x - minX) / CELL));
      for (let x = cx0; x <= cx1; x++) {
        const centre = minX + (x + 0.5) * CELL;
        const qx = Math.max(lo.x, Math.min(hi.x, centre));
        const f = (qx - lo.x) / (hi.x - lo.x);
        const y = lo.y + (hi.y - lo.y) * f;
        const key = z * W + x;
        let list = levels.get(key);
        if (!list) { list = []; levels.set(key, list); }
        pushLevel(list, y);
      }
    }
  }
  return levels;
}

/** A binary heap of (distance, node). */
class Heap {
  constructor() { this.d = []; this.n = []; }
  get size() { return this.d.length; }
  push(dist, node) {
    const d = this.d, n = this.n;
    let i = d.length;
    d.push(dist); n.push(node);
    while (i > 0) {
      const p = (i - 1) >> 1;
      if (d[p] <= d[i]) break;
      const td = d[p]; d[p] = d[i]; d[i] = td;
      const tn = n[p]; n[p] = n[i]; n[i] = tn;
      i = p;
    }
  }
  pop() {
    const d = this.d, n = this.n;
    const topD = d[0], topN = n[0];
    const lastD = d.pop(), lastN = n.pop();
    if (d.length) {
      d[0] = lastD; n[0] = lastN;
      let i = 0;
      for (;;) {
        const l = 2 * i + 1, r = l + 1;
        let s = i;
        if (l < d.length && d[l] < d[s]) s = l;
        if (r < d.length && d[r] < d[s]) s = r;
        if (s === i) break;
        const td = d[s]; d[s] = d[i]; d[i] = td;
        const tn = n[s]; n[s] = n[i]; n[i] = tn;
        i = s;
      }
    }
    return [topD, topN];
  }
}

/**
 * The shortest route along the road network, from the start line to the
 * finish line, that a car could actually drive.
 *
 * The search runs on the raster, not on the skeleton: the skeleton is the
 * medial axis of the road, and the medial axis of a hairpin loses the ramp
 * that climbs from one level to the other — the route would then jump from
 * the road below onto the road above. The raster keeps every cell of the
 * road surface, ramp included.
 *
 * @param {object} o
 * @param {Array} o.tris      road triangles
 * @param {Uint8Array} o.grid raster of the road cells
 * @param {number} o.W,o.H    grid size
 * @param {number} o.minX,o.minZ  world position of the grid origin
 * @param {number[]} o.start  start line [x, y, z]
 * @param {number[]} o.finish finish line [x, y, z]
 * @returns {Array<[number,number]>|null} pixel path
 */
export function levelRoute(o) {
  const { tris, grid, skel, W, H, minX, minZ, start, finish } = o;

  const levels = cellLevels(tris, W, H, minX, minZ);

  // One node per (road cell, level).
  const cellNodes = new Map();
  const nodeCell = [];
  const nodeHeight = [];
  for (let z = 0; z < H; z++) {
    const row = z * W;
    for (let x = 0; x < W; x++) {
      if (!grid[row + x]) continue;
      const lv = levels.get(row + x);
      if (!lv || !lv.length) continue;
      const ids = [];
      for (const h of lv) {
        ids.push(nodeHeight.length);
        nodeCell.push(row + x);
        nodeHeight.push(h);
      }
      cellNodes.set(row + x, ids);
    }
  }
  if (!nodeHeight.length) return null;

  // The start and the finish are known points on the road, but not always a
  // known *level*: the game data gives the height of the start line, and that
  // height is not always the height of the road there. So the search starts
  // from every node near the start line and ends at every node near the
  // finish line — the graph itself keeps the route on one level.
  const near = (wx, wz, radius) => {
    const out = [];
    const cx = Math.floor((wx - minX) / CELL);
    const cz = Math.floor((wz - minZ) / CELL);
    const span = Math.ceil(radius / CELL);
    for (let dz = -span; dz <= span; dz++) {
      const z = cz + dz;
      if (z < 0 || z >= H) continue;
      for (let dx = -span; dx <= span; dx++) {
        const x = cx + dx;
        if (x < 0 || x >= W) continue;
        const ids = cellNodes.get(z * W + x);
        if (!ids) continue;
        const px = minX + (x + 0.5) * CELL, pz = minZ + (z + 0.5) * CELL;
        const d = Math.hypot(px - wx, pz - wz);
        if (d > radius) continue;
        for (const id of ids) out.push({ id, d });
      }
    }
    return out;
  };

  const N = nodeHeight.length;
  const dist = new Float64Array(N).fill(Infinity);
  const prev = new Int32Array(N).fill(-1);
  const done = new Uint8Array(N);
  const heap = new Heap();

  // --- how far is every cell from the middle of the road? -------------------
  //
  // The shortest path over the raster hugs one edge of the road: in a wide
  // corridor the grid ties, and the tie breaks towards one side. The
  // skeleton is the middle of the road, and the distance to it says how far a
  // cell is from the middle — the route pays for that distance and runs down
  // the middle of the road instead.
  const center = new Float64Array(N).fill(Infinity);
  {
    const heap2 = new Heap();
    for (let i = 0; i < N; i++) {
      const cell = nodeCell[i];
      if (!skel[cell]) continue;
      center[i] = 0;
      heap2.push(0, i);
    }
    while (heap2.size) {
      const [d, node] = heap2.pop();
      if (d > center[node]) continue;
      const cell = nodeCell[node];
      const x = cell % W, z = (cell / W) | 0;
      const h = nodeHeight[node];
      for (let dz = -1; dz <= 1; dz++) {
        const nz = z + dz;
        if (nz < 0 || nz >= H) continue;
        for (let dx = -1; dx <= 1; dx++) {
          if (!dx && !dz) continue;
          const nx = x + dx;
          if (nx < 0 || nx >= W) continue;
          const ids = cellNodes.get(nz * W + nx);
          if (!ids) continue;
          const step = (dx && dz) ? CELL * Math.SQRT2 : CELL;
          const limit = MAX_GRADE * step + LEVEL_SLACK;
          for (const id of ids) {
            if (Math.abs(nodeHeight[id] - h) > limit) continue;
            const nd = d + step;
            if (nd < center[id]) {
              center[id] = nd;
              heap2.push(nd, id);
            }
          }
        }
      }
    }
  }

  const sources = near(start[0], start[2], 14);
  const targets = near(finish[0], finish[2], 14);
  if (!sources.length || !targets.length) {
    if (o.debug) console.log('  no source or target node');
    return null;
  }
  const isTarget = new Uint8Array(N);
  for (const t of targets) isTarget[t.id] = 1;

  for (const s of sources) {
    if (s.d < dist[s.id]) { dist[s.id] = s.d; heap.push(s.d, s.id); }
  }
  let goal = -1;
  while (heap.size) {
    const [d, node] = heap.pop();
    if (done[node]) continue;
    done[node] = 1;
    if (isTarget[node]) { goal = node; break; }
    const cell = nodeCell[node];
    const x = cell % W, z = (cell / W) | 0;
    const h = nodeHeight[node];
    for (let dz = -1; dz <= 1; dz++) {
      const nz = z + dz;
      if (nz < 0 || nz >= H) continue;
      for (let dx = -1; dx <= 1; dx++) {
        if (!dx && !dz) continue;
        const nx = x + dx;
        if (nx < 0 || nx >= W) continue;
        const ids = cellNodes.get(nz * W + nx);
        if (!ids) continue;
        const step = (dx && dz) ? CELL * Math.SQRT2 : CELL;
        const limit = MAX_GRADE * step + LEVEL_SLACK;
        for (const id of ids) {
          if (done[id]) continue;
          // A car cannot drive from one level to another in one step.
          if (Math.abs(nodeHeight[id] - h) > limit) continue;
          // Driving along the edge of the road is as long as driving down the
          // middle, but the middle is where the road belongs.
          const nd = d + step + CENTER_PULL * center[id];
          if (nd < dist[id]) {
            dist[id] = nd;
            prev[id] = node;
            heap.push(nd, id);
          }
        }
      }
    }
  }
  if (goal < 0) {
    if (o.debug) {
      let reached = 0, popped = 0;
      for (const t of targets) if (dist[t.id] < Infinity) reached++;
      for (let i = 0; i < N; i++) if (done[i]) popped++;
      console.log('  no path: %d nodes, %d sources, %d targets, %d popped, %d targets reached',
        N, sources.length, targets.length, popped, reached);
      // Walk a known 2D path and report the first step the graph refuses.
      if (o.debugPath) {
        for (let i = 1; i < o.debugPath.length; i++) {
          const a = o.debugPath[i - 1], b = o.debugPath[i];
          const la = levels.get(a[1] * W + a[0]);
          const lb = levels.get(b[1] * W + b[0]);
          const step = (a[0] !== b[0] && a[1] !== b[1]) ? CELL * Math.SQRT2 : CELL;
          const limit = MAX_GRADE * step + LEVEL_SLACK;
          let best = Infinity;
          if (la && lb) {
            for (const h1 of la) for (const h2 of lb) best = Math.min(best, Math.abs(h1 - h2));
          }
          if (!(best <= limit)) {
            console.log('  first refused step %d: %s -> %s, levels %s -> %s, limit %.1f',
              i, a.join(','), b.join(','),
              la ? la.map(v => v.toFixed(1)).join('/') : 'none',
              lb ? lb.map(v => v.toFixed(1)).join('/') : 'none', limit);
            break;
          }
        }
      }
    }
    return null;
  }

  // The route as a list of cells.
  //
  // The route runs over the raster, whose cells are marked as soon as the road
  // clips them: it is on the road, but it hugs one edge of it (the shortest
  // path over the raster ties towards one side) and its cells can sit a metre
  // off the surface. The extractor snaps the samples onto the surface and
  // moves the route into the middle of the road once it knows the cross
  // sections.
  const nodes = [];
  let cur = goal;
  while (cur !== -1) {
    nodes.push(cur);
    cur = prev[cur];
  }
  nodes.reverse();

  const out = [];
  for (const node of nodes) {
    const cell = nodeCell[node];
    out.push([cell % W, (cell / W) | 0]);
  }
  return out;
}
