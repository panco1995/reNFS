"""Analytic layout of the cliff race map (pure numpy, no bpy).

Route: an **open** (point-to-point, `closed = False`) coastal cliff stage, ~4.5 km.
The road climbs a terraced sea cliff in switchbacks: a flat coastal shelf (bench 1) at
z ~ 45 m, two long ramps cut into the 60 m cliff bands, a pass traverse at z ~ 190 m on
the upper slope, then back down the cliff via two more switchbacks to a high shelf finish
(bench 2, z ~ 120 m) with the sea ~ 110 m below.

Design coordinates: the plan is authored in (u, v) space where
    u = world x,   v = y - shore(u)   (v = contour datum: metres inland from the shore)
and mapped to world by y = v + shore(u).  The coast (v = 0) is therefore a smooth curve
following the cape, and the terraced height profile E(v) is purely a function of v, so
the switchback legs (constant v) run along the contour and the climbing ramps (linear v
over their length) track E(v) with a nearly constant grade.

The track profile z(s) is authored explicitly (waypoint altitudes, smoothed): the cliffs
are NOT followed exactly - the road is cut into / built up from the terraced cliff, and
`terrain()` grades the corridor to the road (CLEAR m flat, then a CLEAR_BLEND m blend into
the natural cliff), which produces the rock cut wall on the inland side and the sheer
drop on the seaward side.

Sea: everything seaward of v = 0 is below z = 0 (the `Water_Surface` plane at z = 0 comes
from water_kit, one `Water_Ocean` material).

Coordinates: +X east, +Y north, +Z up, metres.  Driving direction is west -> east
(ascent), east -> west (ramps), ... the route starts at the west end of bench 1 and ends
at the east end of bench 2.

Public API
----------
track()                 -> Track (centreline samples, curvature, banking, elevation)
shore_y(u)              -> coastline y at x = u
coast_v(x, y)           -> v = y - shore_y(x) (metres inland; negative at sea)
profile_e(v)            -> terraced cliff height E(v) (smoothed; sea floor below 0)
terrain(x, y)           -> height field (graded to the road), real metres
terrain_base(x, y)      -> height field without road grading
terrain_info(x, y)      -> dict(h, dist, road_z, rock, veg, idx, lat, s, v)
slope_info(x, y)        -> dict(h, grade, gx, gy) for placement checks
grid_axis(...)          -> graded 1-D coordinate array for tensor grids (re-exported)
"""
import math
import os
import sys

import numpy as np

# Shared numeric helpers live in source/maps/lib/math_kit.py
_HERE = os.path.dirname(os.path.abspath(__file__))
_LIB = os.path.abspath(os.path.join(_HERE, "..", "..", "lib"))
if _LIB not in sys.path:
    sys.path.insert(0, _LIB)

from math_kit import (  # noqa: E402,F401
    smoothstep, smooth_interp, smooth_open, runs, perlin2, fbm2, grid_axis,
)

# --------------------------------------------------------------------------
# Design parameters
# --------------------------------------------------------------------------
ROAD_HALF = 6.0            # m, half road width
KERB_W = 1.2               # m
DECK_Z = 0.0               # m (unused: no causeway deck, kept for the protocol)
PIT_SIDE = 1               # +1 (unused: no pit lane; track_kit imports it, keep a value)
## 发车位在起点线后方多少米（route.json 的 spawn；车停在门架后面）
SPAWN_BACK_M = 8.0

CLEAR = 10.0               # m, half width of the graded corridor beside the road
CLEAR_BLEND = 16.0         # m, blend from the corridor shelf into the natural cliff
BAR_OFF = 7.4              # m, guardrail offset (+ 1.0 m in corners)
START_LINE_S = 30.0        # m, route begins this far before the start line
DS_M = 2.0                 # m, centreline sample spacing

# --------------------------------------------------------------------------
# Coast: a cape (southward bulge) + gentle wiggles.  Sea is y < shore(u).
# --------------------------------------------------------------------------
SHORE_BASE = -420.0
CAPE_CENTER = 0.0
CAPE_HALF = 800.0
CAPE_DEPTH = 220.0
COAST_WIGGLES = ((14.0, 300.0, 0.6), (5.0, 128.0, 2.1))

# --------------------------------------------------------------------------
# Terraced cliff profile E(v): piecewise-linear knots (v, z), rounded for the terrain.
#   v 0..16    waterline cliff      0 -> 42   (sheer drop to the sea)
#   v 16..86   bench 1 (start)     42 -> 54
#   v 86..116  cliff band 2        54 -> 86   (ramp A climbs it)
#   v 116..210 bench 2             86 -> 102
#   v 210..240 cliff band 3       102 -> 134  (ramp B / R3 cross it)
#   v 240..540 upper slope        134 -> 196  (pass / hairpins 4-5)
#   v 540..900 high slope         196 -> 280
#   v 900..1500 ridge             280 -> 380
# --------------------------------------------------------------------------
E_KNOTS = [(0.0, 0.0), (16.0, 42.0), (86.0, 54.0), (116.0, 86.0), (210.0, 102.0),
           (240.0, 134.0), (540.0, 196.0), (900.0, 280.0), (1500.0, 380.0)]
_E_X = np.array([k[0] for k in E_KNOTS], dtype=np.float64)
_E_Y = np.array([k[1] for k in E_KNOTS], dtype=np.float64)
_E_SMOOTH_OFFS = np.linspace(-6.0, 6.0, 9)

# --------------------------------------------------------------------------
# Sea floor (v < 0): rocky drop to about -26 m
# --------------------------------------------------------------------------
SEABED_SHALLOW = 2.5
SEABED_DEEP = 24.0

# --------------------------------------------------------------------------
# Route: a serpentine around the headland built from contour-following legs,
# box hairpins and constant-grade ramps across the cliff bands.
#
#   column A (x -540..-120, ascending):  bench 1 -> ramp A (band 2) -> bench 2 ->
#                                        ramp B (band 3) -> upper slope
#   top link (v = 288): crosses from column A to column B behind the headland
#   column B (x  +42..+532, descending): upper slope -> R3 (band 3) -> bench 2 ->
#                                        ramp C (band 2) -> bench 1 finish
#
# Every leg follows a contour v = const, so the road tracks the terraced cliff
# (q = profile_e(v) + Z_OFF) and the coast (y = v + shore(x)).  Hairpin corners
# are placed along the local coast normal so both 90-degree fillets are true
# circles in world space.
# --------------------------------------------------------------------------
Z_OFF = 1.2                # m, road surface sits this far above the natural profile
HP_DELTA = 42.0            # m, contour-normal spacing of the two legs of a hairpin
HP_R = 15.0                # m, hairpin fillet radius
LAND_EDGE = 36.0           # m, straight between a ramp landing and a hairpin corner
RAMP_R = 80.0              # m, fillet at every ramp / leg waypoint
LEG_R = 400.0              # m, fillet radius for the gentle S-wiggles on contour legs
LEG_STEP = 36.0            # m, waypoint spacing along contour-following legs
RAMP_STEP = 12.0           # m, waypoint spacing along ramps
COL_A_W = -520.0           # column A west landing x
COL_A_E = -120.0           # column A east landing x (width 400)
COL_B_W = 42.0             # column B west landing x
COL_B_E = 502.0            # column B east landing x (width 460)
FINISH_LEN = 360.0         # m, finish straight after hairpin 7

SCALE = 1.0                # real metres per design unit (set by track())
_track = None


# --------------------------------------------------------------------------
# Coast helpers
# --------------------------------------------------------------------------
def shore_slope(u):
    """d(shore)/dx at x = u (accepts scalars or arrays)."""
    return (shore_y(np.asarray(u, dtype=np.float64) + 1.0)
            - shore_y(np.asarray(u, dtype=np.float64) - 1.0)) / 2.0


# --------------------------------------------------------------------------
# Coast
# --------------------------------------------------------------------------
def shore_y(u):
    """Coastline y coordinate at x = u."""
    u = np.asarray(u, dtype=np.float64)
    t = np.abs(u - CAPE_CENTER) / CAPE_HALF
    bump = np.where(t < 1.0, 0.5 * (1.0 + np.cos(np.pi * np.clip(t, 0.0, 1.0))), 0.0)
    out = SHORE_BASE - CAPE_DEPTH * bump
    for (a, lam, ph) in COAST_WIGGLES:
        out = out + a * np.sin(u / lam + ph)
    return out


def coast_v(x, y):
    """Contour datum v = y - shore(x) (metres inland; negative at sea)."""
    return np.asarray(y, dtype=np.float64) - shore_y(x)


# --------------------------------------------------------------------------
# Terraced cliff profile
# --------------------------------------------------------------------------
def _e_linear(v):
    return np.interp(v, _E_X, _E_Y)


def profile_e(v):
    """Terraced cliff height E(v) (rounded corners); sea floor for v < 0."""
    v = np.asarray(v, dtype=np.float64)
    land = np.zeros_like(v)
    for o in _E_SMOOTH_OFFS:
        land = land + _e_linear(np.clip(v + o, 0.0, _E_X[-1]))
    land = land / len(_E_SMOOTH_OFFS)
    d = np.maximum(-v, 0.0)
    sea = -SEABED_SHALLOW * smoothstep(0.0, 12.0, d) - SEABED_DEEP * smoothstep(10.0, 260.0, d)
    return np.where(v > 0.0, land, sea)


def _e_slope(v):
    return np.abs(profile_e(np.asarray(v) + 2.0) - profile_e(np.asarray(v) - 2.0)) / 4.0


def ez(v):
    """Target road altitude on the natural terrace profile."""
    return float(profile_e(v)) + Z_OFF


# --------------------------------------------------------------------------
# Noise (same continuous gradient noise as alpine; see there for the fy - 1 fix)
# --------------------------------------------------------------------------
def _h32(ix, iy, seed):
    ix = np.asarray(ix).astype(np.int64).astype(np.uint64)
    iy = np.asarray(iy).astype(np.int64).astype(np.uint64)
    m = np.uint64(0xFFFFFFFF)
    with np.errstate(over="ignore"):
        h = (ix * np.uint64(374761393) + iy * np.uint64(668265263)
             + np.uint64((seed * 2246822519) & 0xFFFFFFFF)) & m
        h = ((h ^ (h >> np.uint64(13))) * np.uint64(1274126177)) & m
        return h ^ (h >> np.uint64(16))


def _p2(x, y, seed=0):
    x = np.asarray(x, dtype=np.float64)
    y = np.asarray(y, dtype=np.float64)
    x0 = np.floor(x)
    y0 = np.floor(y)
    fx = x - x0
    fy = y - y0
    ix = x0.astype(np.int64)
    iy = y0.astype(np.int64)

    def g(jx, jy, dx, dy):
        ang = _h32(jx, jy, seed).astype(np.float64) * (2.0 * math.pi / 4294967296.0)
        return np.cos(ang) * dx + np.sin(ang) * dy

    u = fx * fx * fx * (fx * (fx * 6.0 - 15.0) + 10.0)
    v = fy * fy * fy * (fy * (fy * 6.0 - 15.0) + 10.0)
    n00 = g(ix, iy, fx, fy)
    n10 = g(ix + 1, iy, fx - 1.0, fy)
    n01 = g(ix, iy + 1, fx, fy - 1.0)
    n11 = g(ix + 1, iy + 1, fx - 1.0, fy - 1.0)
    return ((n00 * (1 - u) + n10 * u) * (1 - v) + (n01 * (1 - u) + n11 * u) * v) * 1.5


def _fbm(x, y, seed=0, octaves=4, lac=2.03, gain=0.5):
    amp = 1.0
    f = 1.0
    tot = 0.0
    norm = 0.0
    for o in range(octaves):
        tot = tot + amp * _p2(np.asarray(x) * f, np.asarray(y) * f, seed + o * 17)
        norm += amp
        amp *= gain
        f *= lac
    return tot / norm


def _ridged(x, y, seed=0, octaves=3, gain=0.42, lac=2.03):
    amp = 1.0
    f = 1.0
    tot = 0.0
    norm = 0.0
    for o in range(octaves):
        n = 1.0 - np.abs(_p2(np.asarray(x) * f, np.asarray(y) * f, seed + o * 19))
        tot = tot + amp * np.clip(n, 0.0, 1.0)
        norm += amp
        amp *= gain
        f *= lac
    return tot / norm


# --------------------------------------------------------------------------
# Route construction: rounded waypoint polyline in (u, v) space
# --------------------------------------------------------------------------
def _build_path(P, step=0.5):
    """Walk the waypoint polyline P rows (u, v, R): straight edges joined by circular
    fillets of radius R at the interior vertices (clamped so fillets never overlap).

    Returns fine samples (u, v) and the index of each waypoint (vertex) in that list.
    """
    P = np.asarray(P, dtype=np.float64)
    n = len(P)
    d_in = np.zeros((n, 2))
    d_out = np.zeros((n, 2))
    for i in range(n - 1):
        e = P[i + 1, :2] - P[i, :2]
        e = e / max(np.linalg.norm(e), 1e-9)
        d_out[i] = e
        d_in[i + 1] = e
    # fillet geometry at each interior vertex
    fil = {}
    for i in range(1, n - 1):
        R = float(P[i, 2])
        a = d_in[i]
        b = d_out[i]
        cross = a[0] * b[1] - a[1] * b[0]
        dot = float(np.clip(a[0] * b[0] + a[1] * b[1], -1.0, 1.0))
        turn = math.atan2(cross, dot)
        if R <= 0.0 or abs(turn) < 1e-4:
            continue
        t = R * math.tan(abs(turn) * 0.5)
        e_prev = np.linalg.norm(P[i, :2] - P[i - 1, :2])
        e_next = np.linalg.norm(P[i + 1, :2] - P[i, :2])
        tmax = 0.48 * min(e_prev, e_next)
        if t > tmax:
            t = tmax
            R = t / math.tan(abs(turn) * 0.5)
        entry = P[i, :2] - a * t
        exitp = P[i, :2] + b * t
        nl = np.array([-a[1], a[0]]) * np.sign(turn)     # centre direction
        centre = entry + nl * R
        fil[i] = dict(entry=entry, exit=exitp, centre=centre, R=R, turn=turn,
                      a0=math.atan2(entry[1] - centre[1], entry[0] - centre[0]))

    us = []
    vs = []
    vtx_idx = []
    cur = P[0, :2].copy()
    for i in range(n - 1):
        if i in fil:
            f = fil[i]
            seg = f["entry"] - cur
            sl = float(np.linalg.norm(seg))
            k = max(int(math.ceil(sl / step)), 1)
            for j in range(k):
                p = cur + seg * (j / k)
                us.append(p[0])
                vs.append(p[1])
            arc_len = f["R"] * abs(f["turn"])
            ka = max(int(math.ceil(arc_len / step)), 1)
            for j in range(ka):
                th = f["a0"] + f["turn"] * (j / ka)
                us.append(f["centre"][0] + f["R"] * math.cos(th))
                vs.append(f["centre"][1] + f["R"] * math.sin(th))
            vtx_idx.append(len(us))
            cur = f["exit"].copy()
        else:
            seg = P[i, :2] - cur
            sl = float(np.linalg.norm(seg))
            k = max(int(math.ceil(sl / step)), 1)
            for j in range(k):
                p = cur + seg * (j / k)
                us.append(p[0])
                vs.append(p[1])
            vtx_idx.append(len(us))
            cur = P[i, :2].copy()
    # last edge to the final waypoint (inclusive)
    seg = P[-1, :2] - cur
    sl = float(np.linalg.norm(seg))
    k = max(int(math.ceil(sl / step)), 1)
    for j in range(k + 1):
        p = cur + seg * (j / k)
        us.append(p[0])
        vs.append(p[1])
    vtx_idx.append(len(us) - 1)
    return np.array(us), np.array(vs), np.array(vtx_idx, dtype=np.int64)


def _ramp_curve(u0, v0, u1, v1, n=None):
    """Waypoints of a constant-grade climb/descent from (u0, v0) to (u1, v1).

    The altitude is linear in u (z0 -> z1); the lateral track v(u) integrates
    dv/du = (dz/du) / E'(v), so the road keeps a constant grade while its path
    bends where the terraced cliff steepens.  Returns interior + end waypoints
    [(u, v, z), ...] (the start waypoint is supplied by the caller).
    """
    z0 = ez(v0)
    z1 = ez(v1)
    du = u1 - u0
    if n is None:
        n = max(6, int(round(abs(du) / RAMP_STEP)))
    N = 600

    def march(zt):
        k = (zt - z0) / du
        v = v0
        vs = [v]
        for _ in range(N):
            s = max(float(_e_slope(v)), 0.06)
            v = v + (du / N) * k / s
            v = min(max(v, 0.0), float(_E_X[-1]))
            vs.append(v)
        return np.array(vs)

    # bisection on z1 so the curve lands exactly on v1
    lo, hi = min(z0, z1) - 12.0, max(z0, z1) + 12.0
    inc = v1 > v0
    for _ in range(40):
        mid = 0.5 * (lo + hi)
        ve = march(mid)[-1]
        if ve < v1:
            lo = mid
        else:
            hi = mid
    zt = 0.5 * (lo + hi)
    vs = march(zt)
    ts = np.linspace(0.0, 1.0, N + 1)
    out = []
    for i in range(1, n + 1):
        t = i / n
        u = u0 + du * t
        v = float(np.interp(t, ts, vs))
        z = z0 + (zt - z0) * t
        out.append((u, v, z))
    return out




def _route_wpts():
    """World-space waypoint list (x, y, R, z) of the whole cliff route.

    Hairpin corners carry z = None: their altitude is filled in afterwards by
    linear arc-length interpolation between the two contour anchors around the
    hairpin, so the U-turn climbs at ~6% instead of concentrating the contour
    rise on the 42 m normal edge.
    """
    pts = []

    def add_w(u, v, R, z="ez"):
        x = float(u)
        y = float(v) + float(shore_y(u))
        if z == "ez":
            z = ez(v)
        pts.append([x, y, float(R), None if z is None else float(z)])

    def leg(u0, v0, u1, v1, amp=7.0, r0=RAMP_R):
        n = max(2, int(round(abs(u1 - u0) / LEG_STEP)))
        add_w(u0, v0, r0)
        for i in range(1, n + 1):
            t = i / n
            u = u0 + (u1 - u0) * t
            v = v0 + (v1 - v0) * t
            if 0 < i < n:
                v = v + amp * math.sin(2.0 * math.pi * t)
            add_w(u, v, LEG_R if i < n else 0.0)

    def ramp(u0, v0, u1, v1):
        cv = _ramp_curve(u0, v0, u1, v1)
        for k, (u, v, z) in enumerate(cv):
            add_w(u, v, RAMP_R if k < len(cv) - 1 else 0.0, z=z)

    def hairpin(u_h, v_in, v_out, east):
        """Box U-turn whose corners sit on the local coast normal.

        `east=True` means the route arrives heading +x (and leaves heading -x).
        Returns the exit landing u on the v_out contour.
        """
        th = math.atan(shore_slope(u_h))
        L = HP_DELTA * math.cos(th)
        sgn = 1.0 if v_out > v_in else -1.0
        u1 = u_h
        u2 = u_h - sgn * L * math.sin(th)
        add_w(u1, v_in, HP_R, z=None)
        add_w(u2, v_out, HP_R, z=None)
        return (u2 - LAND_EDGE) if east else (u2 + LAND_EDGE)

    # ── column A: start on bench 1 heading east, climb the cliff eastbound
    add_w(COL_A_W, 26.0, 0.0)                                  # 路线起点（起点线在 30 m 后）
    leg(COL_A_W, 26.0, COL_A_E, 26.0, amp=6.5, r0=0.0)
    ux = hairpin(COL_A_E + LAND_EDGE, 26.0, 68.0, east=True)
    ramp(ux, 68.0, COL_A_W, 118.0)                             # ramp A: band 2
    ux = hairpin(COL_A_W - LAND_EDGE, 118.0, 160.0, east=False)
    leg(ux, 160.0, COL_A_E, 160.0, amp=6.5)
    ux = hairpin(COL_A_E + LAND_EDGE, 160.0, 202.0, east=True)
    ramp(ux, 202.0, COL_A_W, 246.0)                            # ramp B: band 3
    ux = hairpin(COL_A_W - LAND_EDGE, 246.0, 288.0, east=False)
    # ── top link: eastbound along the upper slope behind the headland
    leg(ux, 288.0, COL_B_W, 288.0, amp=8.0)
    # ── column B: descend the east flank
    ramp(COL_B_W, 288.0, COL_B_E, 202.0)                       # R3: band 3 down
    ux = hairpin(COL_B_E + LAND_EDGE, 202.0, 160.0, east=True)
    leg(ux, 160.0, COL_B_W, 160.0, amp=6.5)
    ux = hairpin(COL_B_W - LAND_EDGE, 160.0, 118.0, east=False)
    ramp(ux, 118.0, COL_B_E, 68.0)                             # ramp C: band 2 down
    ux = hairpin(COL_B_E + LAND_EDGE, 68.0, 26.0, east=True)
    # ── finish straight: bench 1 westbound (sea ~45 m below)
    leg(ux, 26.0, ux - FINISH_LEN, 26.0, amp=6.5)
    P = np.array(pts, dtype=np.float64)
    # fill hairpin corner altitudes by arc-length interpolation between anchors
    _xf, _yf, vidx = _build_path(P[:, :3])
    cum = np.concatenate([[0.0], np.cumsum(np.hypot(np.diff(_xf), np.diff(_yf)))])
    s_wp = cum[vidx]
    i = 0
    while i < len(P):
        if P[i, 3] is None or np.isnan(P[i, 3]):
            a = i - 1
            b = i
            while b < len(P) and (P[b, 3] is None or np.isnan(P[b, 3])):
                b += 1
            for k in range(a + 1, b):
                f = (s_wp[k] - s_wp[a]) / max(s_wp[b] - s_wp[a], 1e-6)
                P[k, 3] = P[a, 3] + (P[b, 3] - P[a, 3]) * f
            i = b
        else:
            i += 1
    return P



ROUTE_WPTS = _route_wpts()


class Track:
    """Open centreline sampled every ~2.0 m (real) with derived data."""

    def __init__(self):
        closed = False
        self.closed = closed
        P = ROUTE_WPTS
        uf, vf, vidx = _build_path(np.array([(p[0], p[1], p[2]) for p in P], dtype=np.float64))
        xf = uf
        yf = vf
        seg = np.hypot(np.diff(xf), np.diff(yf))
        cum = np.concatenate([[0.0], np.cumsum(seg)])
        self.L_design = float(cum[-1])
        n = int(round(self.L_design / DS_M)) + 1
        self.n = n
        self.ds = self.L_design / (n - 1)
        self.s = np.arange(n) * self.ds
        self.x = np.interp(self.s, cum, xf)
        self.y = np.interp(self.s, cum, yf)
        dx = np.gradient(self.x, self.ds)
        dy = np.gradient(self.y, self.ds)
        tl = np.hypot(dx, dy)
        self.tx = dx / tl
        self.ty = dy / tl
        self.nx = -self.ty                               # left normal
        self.ny = self.tx
        dtx = np.gradient(self.tx, self.ds)
        dty = np.gradient(self.ty, self.ds)
        self.kappa = smooth_open((dtx * self.nx + dty * self.ny), 2, passes=2)
        ak = np.abs(self.kappa)

        def R(m):                                        # curvature of an m-metre radius
            return 1.0 / m

        # elevation profile z(s): waypoint altitudes, linearly interpolated along the
        # route and box-smoothed so grade changes are eased (constant grade on ramps)
        zc = np.interp(self.s, cum[vidx], np.array([p[3] for p in P]))
        self.z = smooth_open(zc, 25, passes=2)

        self.deck = np.zeros(n, dtype=bool)
        self.deck_f = np.zeros(n)
        self.bank = np.radians(2.5 * smoothstep(R(450.0), R(250.0), ak)
                               + 1.5 * smoothstep(R(250.0), R(120.0), ak)) * np.sign(self.kappa)
        self.bank = smooth_open(self.bank, 4, passes=2)
        self.corner = smooth_open(smoothstep(R(450.0), R(250.0), ak), 2, passes=1)
        self.kerb = smooth_open((ak > R(125.0)).astype(np.float64), 3, passes=1) > 0.05
        self.i_start = int(round(START_LINE_S / self.ds))
        self.s_rel = self.s - self.s[self.i_start]
        self.pit = np.zeros(n)
        self.clear_l = np.full(n, CLEAR)
        self.clear_r = np.full(n, CLEAR)
        self.bar_off = BAR_OFF + 1.0 * self.corner

    # -- queries ---------------------------------------------------------
    def query(self, x, y):
        """Nearest centreline sample for real-metre points.

        Returns (dist, idx, lateral) with lateral > 0 on the left side, all in real metres.
        """
        xd = np.asarray(x, dtype=np.float64).ravel() / SCALE
        yd = np.asarray(y, dtype=np.float64).ravel() / SCALE
        m = len(xd)
        dist = np.full(m, 1e9)
        idx = np.zeros(m, dtype=np.int64)
        lat = np.zeros(m)
        chunk = 2048
        for a in range(0, m, chunk):
            b = min(a + chunk, m)
            d2 = (xd[a:b, None] - self.x[None, :]) ** 2 + (yd[a:b, None] - self.y[None, :]) ** 2
            j = np.argmin(d2, axis=1)
            idx[a:b] = j
            px = xd[a:b] - self.x[j]
            py = yd[a:b] - self.y[j]
            lat[a:b] = px * self.nx[j] + py * self.ny[j]
            dist[a:b] = np.abs(lat[a:b])
        shape = np.shape(x)
        return (dist * SCALE).reshape(shape), idx.reshape(shape), (lat * SCALE).reshape(shape)

    def at(self, s, lateral=0.0, z_off=0.0):
        """Position at arc length s (design units), lateral offset to the left (real metres)."""
        s = float(np.clip(s, 0.0, self.L_design))
        f = s / self.ds
        i = min(int(math.floor(f)), self.n - 2)
        k = i + 1
        t = f - i
        x = self.x[i] * (1 - t) + self.x[k] * t
        y = self.y[i] * (1 - t) + self.y[k] * t
        z = self.z[i] * (1 - t) + self.z[k] * t
        nx = self.nx[i] * (1 - t) + self.nx[k] * t
        ny = self.ny[i] * (1 - t) + self.ny[k] * t
        bank = self.bank[i] * (1 - t) + self.bank[k] * t
        nl = math.hypot(nx, ny)
        nx /= nl
        ny /= nl
        return (SCALE * (x + nx * lateral), SCALE * (y + ny * lateral),
                z - lateral * math.sin(bank) + z_off)

    def heading(self, s):
        s = float(np.clip(s, 0.0, self.L_design))
        i = int(round(s / self.ds))
        i = min(max(i, 0), self.n - 1)
        return math.atan2(self.ty[i], self.tx[i])

    def grade(self):
        """Longitudinal gradient dz/ds (dimensionless) per sample."""
        return np.gradient(self.z, self.ds * SCALE)


def track():
    global _track, SCALE
    if _track is None:
        _track = Track()
        SCALE = 1.0
    return _track


# --------------------------------------------------------------------------
# Terrain: terraced sea cliff
# --------------------------------------------------------------------------
## Scenery footprints (lighthouse / cottages / parapets ...): flora and rocks keep out.
CLEAR_ZONES = []


def clear_zones_reset():
    del CLEAR_ZONES[:]


def add_clear_zone(x, y, r):
    CLEAR_ZONES.append((float(x), float(y), float(r)))


def in_clear_zone(x, y, pad=0.0):
    for zx, zy, zr in CLEAR_ZONES:
        dx = x - zx
        dy = y - zy
        if dx * dx + dy * dy < (zr + pad) * (zr + pad):
            return True
    return False


# terrain mask thresholds (vertex colour channels R=rock, G=grass, B=dry grass)
CLIFF_ROCK_SLOPE = (0.80, 1.30)   # tan(slope) where bare cliff rock takes over
CLIFF_ROCK_SLOPE_JITTER = 0.30
CLIFF_HIGH_ROCK = (230.0, 310.0)  # high ground above this is bare rock too
DRY_GRASS_LINE = (56.0, 110.0)    # altitude band where the meadow turns dry / golden


def _terrain_base(x, y):
    """Height field before road grading, real metres.

    Returns (h, dist, idx, lat, rock, veg, v).
    """
    tr = track()
    x = np.asarray(x, dtype=np.float64)
    y = np.asarray(y, dtype=np.float64)
    dist, idx, lat = tr.query(x, y)
    v = y - shore_y(x)
    h = profile_e(v)
    slope_v = _e_slope(v)
    big = _fbm(x / 1300.0, y / 1300.0, seed=11, octaves=2)
    mid = _fbm(x / 240.0, y / 240.0, seed=12, octaves=2)
    fine = _fbm(x / 52.0, y / 52.0, seed=13, octaves=2)
    ridge = _ridged(x / 820.0, y / 820.0, seed=21, octaves=3)
    crag = _ridged(x / 280.0, y / 280.0, seed=27, octaves=2, gain=0.45)
    grit = _ridged(x / 64.0, y / 64.0, seed=37, octaves=2, gain=0.5)
    # inland mountains (never touches the road corridor, which lives at v < 240)
    m = smoothstep(420.0, 920.0, v)
    peaks = 190.0 * m * (ridge ** 2.4) * (0.55 + 0.65 * big)
    buttress = 55.0 * smoothstep(360.0, 700.0, v) * (crag ** 2.0)
    # cliff / bench surface detail: scaled by how steep the profile is here
    det = ((1.2 + 5.0 * slope_v) * mid + (0.5 + 3.5 * slope_v) * fine
           + 6.0 * slope_v * grit)
    # mild sea-floor relief
    det = det + 3.0 * smoothstep(-5.0, -120.0, v) * mid
    h = h + peaks + buttress + det
    # analytic hints for placement (refined by the meshed gradient in terrain_masks)
    rock = np.clip(smoothstep(0.75, 1.25, slope_v) * (0.6 + 0.4 * smoothstep(-0.15, 0.3, mid))
                   + smoothstep(CLIFF_HIGH_ROCK[0], CLIFF_HIGH_ROCK[1], h) * 0.7, 0.0, 1.0)
    veg = (1.0 - rock) * smoothstep(9.0, 22.0, v) * (0.70 + 0.30 * smoothstep(-0.25, 0.25, fine))
    return h, dist, idx, lat, rock, veg, v


def _grade(x, y, h):
    """Blend the terrain towards the road surface near the track (real units in)."""
    tr = track()
    x = np.asarray(x, dtype=np.float64)
    y = np.asarray(y, dtype=np.float64)
    dist, idx, lat = tr.query(x, y)
    w = 1.0 - smoothstep(CLEAR, CLEAR + CLEAR_BLEND, dist)
    # follow the banked road plane inside the corridor so the ground never pokes through
    latc = np.clip(lat, -CLEAR, CLEAR)
    target = tr.z[idx] - latc * np.sin(tr.bank[idx]) - 0.20
    return h * (1.0 - w) + target * w


def terrain_info(x, y, graded=True):
    track()                      # makes sure SCALE is set before the design-unit conversion
    x = np.asarray(x, dtype=np.float64)
    y = np.asarray(y, dtype=np.float64)
    h, dist, idx, lat, rock, veg, v = _terrain_base(x, y)
    if graded:
        h = _grade(x, y, h)
    return dict(h=h, dist=dist, road_z=track().z[idx], rock=rock, veg=veg, idx=idx, lat=lat,
                s=track().s[idx] * SCALE, v=v)


def terrain(x, y):
    return terrain_info(x, y)["h"]


def terrain_base(x, y):
    return terrain_info(x, y, graded=False)["h"]


def slope_info(x, y, e=1.5):
    """Height, gradient components and steepness tan(slope) at real-metre points."""
    h = terrain(x, y)
    gx = (terrain(np.asarray(x) + e, y) - terrain(np.asarray(x) - e, y)) / (2.0 * e)
    gy = (terrain(x, np.asarray(y) + e) - terrain(x, np.asarray(y) - e)) / (2.0 * e)
    return dict(h=h, gx=gx, gy=gy, grade=np.hypot(gx, gy))


# --------------------------------------------------------------------------
# Terrain mesh masks (from the grid itself: steepness + altitude)
# --------------------------------------------------------------------------
def terrain_masks(X, Y, Z):
    """Vertex masks (R = cliff rock, G = green grass, B = dry grass, A = 1)."""
    dzdx = np.gradient(Z, axis=1) / np.maximum(np.gradient(X, axis=1), 1e-6)
    dzdy = np.gradient(Z, axis=0) / np.maximum(np.gradient(Y, axis=0), 1e-6)
    steep = np.hypot(dzdx, dzdy)
    steep_eff = steep * (1.0 + CLIFF_ROCK_SLOPE_JITTER * _fbm(X / 38.0, Y / 38.0, seed=33, octaves=2))
    rock = smoothstep(CLIFF_ROCK_SLOPE[0], CLIFF_ROCK_SLOPE[1], steep_eff)
    patch = _fbm(X / 70.0, Y / 70.0, seed=31, octaves=2)
    rock = np.clip(np.maximum(rock, smoothstep(CLIFF_HIGH_ROCK[0], CLIFF_HIGH_ROCK[1], Z)
                              * (0.40 + 0.50 * patch)), 0.0, 1.0)
    # wet rock at the waterline and under the sea
    v = Y - shore_y(X)
    rock = np.maximum(rock, smoothstep(5.0, -4.0, v))
    rock = np.clip(rock, 0.0, 1.0)
    # dry (golden) grass on the higher benches / upper slopes, green grass lower down
    dry = (1.0 - rock) * smoothstep(DRY_GRASS_LINE[0], DRY_GRASS_LINE[1], Z + 20.0 * patch) \
        * (0.55 + 0.45 * smoothstep(-0.25, 0.25, _fbm(X / 110.0, Y / 110.0, seed=43, octaves=2)))
    dry = np.clip(dry, 0.0, 1.0)
    veg = (1.0 - rock) * (1.0 - dry) \
        * (0.72 + 0.28 * smoothstep(-0.25, 0.25, _fbm(X / 90.0, Y / 90.0, seed=41, octaves=2)))
    return np.clip(veg, 0.0, 1.0), rock, dry


def sea_sign(tr):
    """+1 where the open sea lies to the driver's left, -1 where it lies to the right."""
    x = np.asarray(tr.x, dtype=np.float64) * SCALE
    nx = np.asarray(tr.nx, dtype=np.float64)
    ny = np.asarray(tr.ny, dtype=np.float64)
    dv_dl = ny - shore_slope(x) * nx          # d(v)/d(left) : v = y - shore(x)
    return np.where(dv_dl < 0.0, 1.0, -1.0)


def shore_v(x, y):
    """Signed distance to the coastline in metres (+ inland, - out at sea)."""
    return np.asarray(y, dtype=np.float64) - shore_y(x)
