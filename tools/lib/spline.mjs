// A centripetal Catmull-Rom spline with an arc-length table.
//
// The track descriptions describe their route with control points, not with a
// dense list of samples: a road is written down as "here it goes, here it
// bends, here it is 12 m wide".  The runtime, on the other hand, wants
// samples that are **evenly spaced along the road** — the checkpoint gates,
// the start line and the position of the car are all measured in metres
// travelled, not in spline parameters.
//
// So the spline is baked: a dense table of (parameter, arc length) pairs is
// built once, and every sample is then looked up by its distance along the
// road.  The lookup starts from the table and is refined with Newton steps
// against the true arc length of the curve, so the samples are evenly spaced
// to within a millimetre even on a tight corner.
//
// The centripetal parameterisation (alpha = 0.5) is used on purpose: the
// uniform one overshoots on corners that turn sharply, and a road that
// overshoots its own control points is a road that leaves its lane.

const EPS_KNOT = 1e-6;

/**
 * One point of the spline.
 */
export class Spline {
  /**
   * @param {Array<{x:number,y:number,z:number}>} points the control points
   * @param {{alpha?:number, samplesPerSegment?:number}} [opts]
   */
  constructor(points, opts = {}) {
    if (!Array.isArray(points) || points.length < 2) {
      throw new Error('样条至少要两个控制点');
    }
    this.pts = points.map((p) => ({ x: p.x, y: p.y, z: p.z }));
    this.alpha = opts.alpha ?? 0.5;
    this.samplesPerSegment = Math.max(8, opts.samplesPerSegment ?? 64);
    this._buildTable();
  }

  /** The number of control points. */
  get count() {
    return this.pts.length;
  }

  /** The number of segments between the control points. */
  get segmentCount() {
    return this.pts.length - 1;
  }

  /** The length of the route in metres. */
  get length() {
    return this.ss[this.ss.length - 1];
  }

  /**
   * The position at the spline parameter u (an integer is a control point).
   * @param {number} u
   */
  point(u) {
    const n = this.segmentCount;
    const clamped = Math.min(Math.max(u, 0), n);
    let seg = Math.floor(clamped);
    if (seg >= n) seg = n - 1;
    const t = clamped - seg;
    const p0 = this.pts[Math.max(seg - 1, 0)];
    const p1 = this.pts[seg];
    const p2 = this.pts[seg + 1];
    const p3 = this.pts[Math.min(seg + 2, n)];
    return _catmullRom(p0, p1, p2, p3, t, this.alpha);
  }

  /**
   * The tangent at the spline parameter u.  It is a central difference: the
   * closed form of the centripetal derivative is not worth the trouble, and
   * two evaluations of the curve are cheap.
   * @param {number} u
   */
  derivative(u) {
    const h = 1e-5;
    const a = this.point(u - h);
    const b = this.point(u + h);
    return { x: (b.x - a.x) / (2 * h), y: (b.y - a.y) / (2 * h), z: (b.z - a.z) / (2 * h) };
  }

  /**
   * The speed of the curve at u, in metres per parameter unit.
   * @param {number} u
   */
  speed(u) {
    const d = this.derivative(u);
    return Math.hypot(d.x, d.y, d.z);
  }

  /**
   * The position and the direction at a distance along the route.
   *
   * The direction is given in the XZ plane, normalised: the runtime treats
   * the tangent as a 2D direction (the lateral axis is its perpendicular in
   * the ground plane), and the height of the road is carried by the samples
   * themselves.
   *
   * @param {number} s the distance along the route in metres
   * @returns {{x:number,y:number,z:number,tx:number,tz:number,dir:{x:number,y:number,z:number},u:number}}
   */
  at(s) {
    const target = Math.min(Math.max(s, 0), this.length);
    const i = this._findInterval(target);
    const span = this.ss[i + 1] - this.ss[i];
    const uSpan = this.us[i + 1] - this.us[i];
    let u = span > 1e-9 ? this.us[i] + ((target - this.ss[i]) / span) * uSpan : this.us[i];
    u = this._refine(i, target, u);
    const p = this.point(u);
    const d = this.derivative(u);
    const flat = Math.hypot(d.x, d.z) || 1;
    const len = Math.hypot(d.x, d.y, d.z) || 1;
    return {
      x: p.x, y: p.y, z: p.z,
      tx: d.x / flat, tz: d.z / flat,
      dir: { x: d.x / len, y: d.y / len, z: d.z / len },
      u,
    };
  }

  /**
   * The control point segment a distance along the route falls into, and how
   * far into it (by arc length, not by spline parameter).
   * @param {number} s
   * @returns {{index:number, t:number}}
   */
  segmentAt(s) {
    const target = Math.min(Math.max(s, 0), this.length);
    let i = 0;
    while (i < this.segStartS.length - 2 && target > this.segStartS[i + 1]) i++;
    const a = this.segStartS[i];
    const b = this.segStartS[i + 1];
    return { index: i, t: b > a ? (target - a) / (b - a) : 0 };
  }

  /**
   * The arc length at which the control point `index` sits.
   * @param {number} index
   */
  controlArc(index) {
    return this.segStartS[Math.min(Math.max(index, 0), this.segStartS.length - 1)];
  }

  // ---------------------------------------------------------------- table

  _buildTable() {
    const n = this.segmentCount;
    const per = this.samplesPerSegment;
    this.us = [];
    this.ss = [];
    let s = 0;
    let prev = this.point(0);
    this.us.push(0);
    this.ss.push(0);
    for (let seg = 0; seg < n; seg++) {
      for (let k = 1; k <= per; k++) {
        const u = seg + k / per;
        const p = this.point(u);
        s += Math.hypot(p.x - prev.x, p.y - prev.y, p.z - prev.z);
        prev = p;
        this.us.push(u);
        this.ss.push(s);
      }
    }
    // The arc length at every control point: the table has a sample exactly
    // on each of them.
    this.segStartS = [];
    for (let i = 0; i <= n; i++) this.segStartS.push(this.ss[Math.min(i * per, this.ss.length - 1)]);
  }

  _findInterval(s) {
    let lo = 0;
    let hi = this.ss.length - 2;
    while (lo < hi) {
      const mid = (lo + hi + 1) >> 1;
      if (this.ss[mid] <= s) lo = mid;
      else hi = mid - 1;
    }
    return lo;
  }

  /**
   * Newton refinement of the parameter: the table gives a good guess, the
   * true arc length of the curve gives the correction.
   */
  _refine(i, s, u) {
    const uStart = this.us[i];
    const target = s - this.ss[i];
    let cur = u;
    for (let k = 0; k < 4; k++) {
      const err = target - this._arcBetween(uStart, cur);
      if (Math.abs(err) < 1e-5) break;
      const sp = this.speed(cur);
      if (sp < 1e-9) break;
      cur += err / sp;
      if (cur < uStart) cur = uStart;
      if (cur > this.us[i + 1]) cur = this.us[i + 1];
    }
    return cur;
  }

  /**
   * The length of the curve between two parameters, by Simpson's rule.
   *
   * This is the true length of the curve, not the length of the chord — the
   * difference is what makes a curve's samples drift off the arc length.
   *
   * @param {number} a
   * @param {number} b
   */
  arcBetween(a, b) {
    return this._arcBetween(a, b);
  }

  /**
   * The length of the curve between two parameters, by Simpson's rule.
   */
  _arcBetween(a, b) {
    if (b <= a) return 0;
    const n = 8;
    const h = (b - a) / n;
    let sum = this.speed(a) + this.speed(b);
    for (let k = 1; k < n; k++) {
      sum += (k % 2 === 1 ? 4 : 2) * this.speed(a + k * h);
    }
    return (sum * h) / 3;
  }
}

/**
 * The centripetal Catmull-Rom point of the segment p1 -> p2 at the
 * parameter t (0 at p1, 1 at p2).
 */
function _catmullRom(p0, p1, p2, p3, t, alpha) {
  const d01 = Math.max(Math.pow(Math.hypot(p1.x - p0.x, p1.y - p0.y, p1.z - p0.z), alpha), EPS_KNOT);
  const d12 = Math.max(Math.pow(Math.hypot(p2.x - p1.x, p2.y - p1.y, p2.z - p1.z), alpha), EPS_KNOT);
  const d23 = Math.max(Math.pow(Math.hypot(p3.x - p2.x, p3.y - p2.y, p3.z - p2.z), alpha), EPS_KNOT);
  const t0 = 0;
  const t1 = t0 + d01;
  const t2 = t1 + d12;
  const t3 = t2 + d23;
  const tt = t1 + (t2 - t1) * t;

  const a1 = _blend(p0, p1, t0, t1, tt);
  const a2 = _blend(p1, p2, t1, t2, tt);
  const a3 = _blend(p2, p3, t2, t3, tt);
  const b1 = _blend(a1, a2, t0, t2, tt);
  const b2 = _blend(a2, a3, t1, t3, tt);
  return _blend(b1, b2, t1, t2, tt);
}

function _blend(a, b, ta, tb, t) {
  const span = tb - ta;
  const w = span > 1e-12 ? (t - ta) / span : 0;
  return {
    x: a.x + (b.x - a.x) * w,
    y: a.y + (b.y - a.y) * w,
    z: a.z + (b.z - a.z) * w,
  };
}
