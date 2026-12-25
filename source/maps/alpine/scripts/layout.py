"""Analytic layout of the alpine race map (pure numpy, no bpy).

Route: the Circuit Zandvoort (2009 chicane) layout traced from route_reference.png
(scripts/trace_route.py -> route_trace.json), re-centred on the circuit and scaled to
TARGET_LENGTH.  The reference drawing carries no elevation, so the road profile z(s) is
authored here as a periodic sum of harmonics: a lap climbs and descends ~80 m in several
different grades (max ~10 %, a third of the lap steeper than 5 %), with the start/finish
straight kept almost level (the phases are shifted so the straight sits in a flat spot).

Terrain: a mountain valley.  The ground is graded to the road inside the corridor
(CLEAR metres + 18 m blend), stays close to road height for a short shelf, then climbs
over a meadow pedestal into **ridged** peaks and crags (crests at 450..640 m, the road
valley floor at 80..110 m) - "群山绵延" with a jagged skyline.  There is no water:
the map sits on a mountainside, every surface is above z = 0.

Coordinates: +X east, +Y north, +Z up, metres.  Driving direction is clockwise.

Public API
----------
track()                 -> Track (centreline samples, curvature, banking, elevation)
terrain(x, y)           -> height field (graded to the road), real metres
terrain_base(x, y)      -> height field without road grading
terrain_info(x, y)      -> dict(h, dist, road_z, rock, veg)
slope_info(x, y)        -> dict(h, grade, gx, gy) for placement checks
grid_axis(...)          -> graded 1-D coordinate array for tensor grids (re-exported)
"""
import json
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
    smoothstep, smooth_interp, smax, smooth_periodic, runs, perlin2, fbm2, se_dist, grid_axis,
)

# --------------------------------------------------------------------------
# Design parameters
# --------------------------------------------------------------------------
TARGET_LENGTH = 4400.0     # m, lap length the traced layout is scaled to (Zandvoort is 4.3 km)
ROAD_HALF = 6.0            # m, half road width
KERB_W = 1.2               # m
DECK_Z = 0.0               # m (unused: no water / deck section on this map, kept for the protocol)
PIT_SIDE = 1               # +1 (unused: no pit lane; track_kit imports it, so keep a valid value)
## 发车位在起终点线后方多少米（route.json 的 spawn；车停在门架后面）
SPAWN_BACK_M = 8.0

CLEAR = 12.0               # m, half width of the graded corridor beside the road
BAR_OFF = 7.4              # m, guardrail offset (+ 1.0 m in corners)
SPAWN_Z = 0.0              # unused placeholder

# Road elevation: z(s) = ELEV_BASE + sum(A * sin(2*pi*(k*u + ph + Z_SHIFT))), u = s / L
# Shifted so the start/finish straight (u 0..0.05) is nearly level (|grade| < 1 %).
# Also constrained so road sections that pass close to each other (the two folds of the
# layout, 36-42 m apart) have almost the same elevation (|dz| < 2 m): no cliff seam
# between two roads, and no jump in the graded corridor.
ELEV_BASE = 80.0
ELEV_SHIFT = 0.2217
Z_HARMONICS = [(1, 23.70, 0.0319), (2, 8.54, 0.2123), (3, 0.30, 0.5952),
                (4, 6.91, 0.8215), (5, 4.27, 0.9754)]

# Peak / snow line for the terrain masks (metres above z = 0; road is 30..111 m)
SNOW_LINE = (310.0, 430.0)
# high ground above this is rock too (peaks stand 450..640 m, the valley floor ~80..110 m)
ALPINE_HIGH_ROCK = (250.0, 360.0)
ALPINE_ROCK_SLOPE = (0.80, 1.30)   # tan(slope) where bare rock takes over from meadow
# slope jitter (fbm at 38 m) so the rock / meadow boundary is ragged, not a clean line
ROCK_SLOPE_JITTER = 0.30
# snow thins out on the steep faces (dark rock shows through), rock thins under snow
SNOW_STEEP_FADE = 0.30
ROCK_UNDER_SNOW = 0.50

# --------------------------------------------------------------------------
# Tunnels: two rock tunnels the route drives through
# --------------------------------------------------------------------------
# s0 / s1 are real metres along the route (0..TARGET_LENGTH); `peak` is the massif
# height above the road at its crest.  Both spans sit on gentle straightish stretches
# away from the checkpoint gantries and at least 80 m from any other part of the loop.
TUNNELS = [
    dict(name="T1", s0=1055.0, s1=1200.0, peak=30.0),
    dict(name="T2", s0=4100.0, s1=4260.0, peak=34.0),
]
TUNNEL_ROOF = 7.9        # m, crown clearance above the road centre
TUNNEL_WALL = 9.6        # m, interior half width (the guardrails at ~8 m stay inside)
TUNNEL_COLLAR = 0.0      # m, the liner / portal frame sticks out this much past the span
TUNNEL_CUT_HALF = 14.0   # m, heightfield cells touching this half width are cut over the span
TUNNEL_CUT_MARGIN = 0.1  # m, the cut extends this much past s0 / s1
TUNNEL_CAP_HALF = 20.0   # m, the rock cap over the cut corridor (overlaps the terrain edge)
_TUNNEL_EDGE_RISE = 3.0  # m outside the span over which the massif fades to the old terrain
_TUNNEL_WIDE = (24.0, 88.0)   # |lat| plateau -> falloff of the massif

ROUTE_JSON = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "route_trace.json")

SCALE = 1.0                # real metres per design unit (set by track())
_SMOOTH_Z = None           # cached coarse field: (gx, gy, Z) smooth valley-floor elevation
_track = None
_route = None


# --------------------------------------------------------------------------
# Route (traced from the reference image)
# --------------------------------------------------------------------------
def _load_route():
    """Traced centreline in design units: centred on the circuit, +Y up, start line first."""
    global _route
    if _route is None:
        with open(ROUTE_JSON) as f:
            data = json.load(f)
        P = np.array(data["points"], dtype=np.float64)
        x0, y0, x1, y1 = data["bbox"]
        P[:, 0] -= 0.5 * (x0 + x1)
        P[:, 1] = -(P[:, 1] - 0.5 * (y0 + y1))
        _route = P
    return _route


class Track:
    """Closed centreline sampled every ~2.0 m (real) with derived data."""

    def __init__(self):
        P = _load_route()
        closed = np.vstack([P, P[:1]])
        seg = np.linalg.norm(np.diff(closed, axis=0), axis=1)
        cum = np.concatenate([[0.0], np.cumsum(seg)])
        self.L_design = float(cum[-1])
        sc = TARGET_LENGTH / self.L_design
        self.n = int(round(self.L_design / 2.5))
        self.ds = self.L_design / self.n
        s_new = np.arange(self.n) * self.ds
        self.s = s_new                                   # design units
        self.x = np.interp(s_new, cum, closed[:, 0])
        self.y = np.interp(s_new, cum, closed[:, 1])
        tx = np.roll(self.x, -1) - np.roll(self.x, 1)
        ty = np.roll(self.y, -1) - np.roll(self.y, 1)
        tl = np.hypot(tx, ty)
        self.tx = tx / tl
        self.ty = ty / tl
        self.nx = -self.ty                               # left normal
        self.ny = self.tx
        dtx = np.roll(self.tx, -1) - np.roll(self.tx, 1)
        dty = np.roll(self.ty, -1) - np.roll(self.ty, 1)
        self.kappa = smooth_periodic((dtx * self.nx + dty * self.ny) / (2.0 * self.ds), 4, passes=2)
        ak = np.abs(self.kappa)

        def R(m):                                        # design-unit curvature of an m-metre radius
            return sc / m

        # elevation profile z(s): periodic harmonics (see Z_HARMONICS)
        u = self.s / self.L_design
        z = np.full(self.n, ELEV_BASE)
        for (k, A, ph) in Z_HARMONICS:
            z = z + A * np.sin(2.0 * np.pi * (k * (u + ELEV_SHIFT) + ph))
        self.z = z

        # no causeway / deck on this map
        self.deck = np.zeros(self.n, dtype=bool)
        self.deck_f = np.zeros(self.n)

        # gentle banking (less than atoll's seaside circuit; mountain roads stay flatter)
        self.bank = np.radians(2.5 * smoothstep(R(450.0), R(250.0), ak)
                               + 1.5 * smoothstep(R(250.0), R(120.0), ak)) * np.sign(self.kappa)
        self.bank = smooth_periodic(self.bank, 6, passes=2)
        self.corner = smoothstep(R(450.0), R(250.0), ak)     # 0 straight .. 1 corner
        self.kerb = smooth_periodic((ak > R(125.0)).astype(np.float64), 6, passes=1) > 0.05
        self.i_start = 0
        self.s_rel = ((self.s - self.s[0] + self.L_design / 2.0) % self.L_design) - self.L_design / 2.0
        self.pit = np.zeros(self.n)                           # no pit lane on this map
        self.clear_l = np.full(self.n, CLEAR)
        self.clear_r = np.full(self.n, CLEAR)
        self.bar_off = BAR_OFF + 1.0 * self.corner            # wider in the corners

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
        s = float(s) % self.L_design
        f = s / self.ds
        i = int(math.floor(f)) % self.n
        k = (i + 1) % self.n
        t = f - math.floor(f)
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
        s = float(s) % self.L_design
        i = int(round(s / self.ds)) % self.n
        return math.atan2(self.ty[i], self.tx[i])

    def grade(self):
        """Longitudinal gradient dz/ds (dimensionless) per sample (central difference)."""
        dsf = self.ds * SCALE
        return (np.roll(self.z, -1) - np.roll(self.z, 1)) / (2.0 * dsf)


def track():
    global _track, SCALE
    if _track is None:
        _track = Track()
        SCALE = TARGET_LENGTH / _track.L_design
    return _track


# --------------------------------------------------------------------------
# Terrain: mountain valley round the road
# --------------------------------------------------------------------------
def _h32(ix, iy, seed):
    """32-bit lattice hash (same formula as math_kit._hash)."""
    ix = np.asarray(ix).astype(np.int64).astype(np.uint64)
    iy = np.asarray(iy).astype(np.int64).astype(np.uint64)
    m = np.uint64(0xFFFFFFFF)
    with np.errstate(over="ignore"):
        h = (ix * np.uint64(374761393) + iy * np.uint64(668265263)
             + np.uint64((seed * 2246822519) & 0xFFFFFFFF)) & m
        h = ((h ^ (h >> np.uint64(13))) * np.uint64(1274126177)) & m
        return h ^ (h >> np.uint64(16))


def _p2(x, y, seed=0):
    """Smooth gradient noise in [-1, 1].

    Same lattice hash as math_kit.perlin2, but with the top-row corner offsets done
    right (fy - 1): the shared math_kit version is missing that offset, so its field
    steps along every lattice line in y.  That fault is baked into atoll's built assets
    (and is very subtle there), so it stays untouched; alpine would show the steps as
    cliff seams in 100 m-tall mountains, hence this local continuous copy.
    """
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
    """Fractal sum of _p2 octaves (values in [-1, 1])."""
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
    """Ridged sum of _p2 octaves in [0, 1] - sharp crests where the noise crosses zero.

    `fbm` tops out in rounded domes; alpine needs a jagged skyline, so the mountain
    range is carved from ridged noise (1 - |n| per octave): the zero crossings of n
    become sharp crest lines / peaks, the creases between them become the valleys.
    """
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


def _tunnel_profile(s, abs_lat, s0, s1):
    """Massif weight in [0, 1] at route arc length `s` (real m) and |lat| (real m).

    Full height right across the span (the ridge ends in a near-vertical rock face at
    each portal); the 3 m feather keeps the heightfield from stepping.
    """
    a = smoothstep(s0 - _TUNNEL_EDGE_RISE, s0 + 0.5, s) \
        * (1.0 - smoothstep(s1 - 0.5, s1 + _TUNNEL_EDGE_RISE, s))
    latf = 1.0 - smoothstep(_TUNNEL_WIDE[0], _TUNNEL_WIDE[1], abs_lat)
    return a * latf


def _tunnel_massif(x, y, s, lat):
    """Extra terrain height (real m) over the tunnels: a rock ridge spanning the road.

    The ridge has full height over the tunnel span (both over the road corridor - which
    terrain.py cuts out and tunnel.py caps with rock - and on the flanks, where the
    heightfield itself forms the headwall cliff the portal is set into).
    """
    h = 0.0
    al = np.abs(lat)
    for t in TUNNELS:
        w = _tunnel_profile(s, al, t["s0"], t["s1"])
        # break up the flat crest a little so it does not read as a perfect ridge
        crest = 0.86 + 0.24 * smoothstep(-0.35, 0.35, _fbm(x / 150.0, y / 150.0, seed=61, octaves=2))
        h = h + t["peak"] * w * crest
    return h


def tunnel_ridge_weight(s, lat):
    """Massif weight in [0, 1] (no peak / crest) - the footprint of the tunnel ridges."""
    s = np.asarray(s, dtype=np.float64)
    al = np.abs(np.asarray(lat, dtype=np.float64))
    w = np.zeros(np.broadcast(s, al).shape, dtype=np.float64)
    for t in TUNNELS:
        w = np.maximum(w, _tunnel_profile(s, al, t["s0"], t["s1"]))
    return w


def tunnel_rock_weight(s, lat, pad=5.0):
    """Rock mask footprint of the ridges: `tunnel_ridge_weight` widened by `pad` metres
    in s and lat, so grid cells straddling the foot of the cliff (one vertex outside the
    ridge, three inside) end up fully rock instead of blending a grass wedge into it."""
    s = np.asarray(s, dtype=np.float64)
    al = np.abs(np.asarray(lat, dtype=np.float64))
    w = np.zeros(np.broadcast(s, al).shape, dtype=np.float64)
    for t in TUNNELS:
        a = smoothstep(t["s0"] - _TUNNEL_EDGE_RISE - pad, t["s0"] - pad * 0.5, s) \
            * (1.0 - smoothstep(t["s1"] + pad * 0.5, t["s1"] + _TUNNEL_EDGE_RISE + pad, s))
        latf = 1.0 - smoothstep(_TUNNEL_WIDE[0] - pad, _TUNNEL_WIDE[1] + pad, al)
        w = np.maximum(w, a * latf)
    return w


## Scenery footprints (chalets / hay / logs / fences ...): flora and boulders keep out.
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


def tunnel_span(s, margin=0.0):
    """Boolean: arc length `s` (real m) lies inside any tunnel span (+margin)."""
    s = np.asarray(s, dtype=np.float64)
    m = np.zeros(s.shape, dtype=bool)
    for t in TUNNELS:
        m |= (s >= t["s0"] - margin) & (s <= t["s1"] + margin)
    return m


def tunnel_cut_cells(S, lat):
    """Boolean (ny-1, nx-1): heightfield cells to remove over the tunnel corridors.

    A cell goes if any of its corners lies inside a tunnel span (+margin) and any corner
    lies inside the corridor half width.  Cutting on *any* corner (not all) matters: the
    corridor crosses the grid diagonally, so cells straddling |lat| = TUNNEL_CUT_HALF
    would otherwise keep a corner inside the span (massif height) next to a corner
    outside it (road level) and form a 30 m wall right in the tunnel mouth.  The slot is
    one cell wider that way (<= TUNNEL_CUT_HALF + cell diagonal) and tunnel.py's rock
    cap / headwall cover it (TUNNEL_CAP_HALF).
    """
    S = np.asarray(S, dtype=np.float64)
    lat = np.asarray(lat, dtype=np.float64)
    inside = tunnel_span(S, TUNNEL_CUT_MARGIN)
    corr = np.abs(lat) <= TUNNEL_CUT_HALF
    any_in = inside[:-1, :-1] | inside[1:, :-1] | inside[:-1, 1:] | inside[1:, 1:]
    any_corr = corr[:-1, :-1] | corr[1:, :-1] | corr[:-1, 1:] | corr[1:, 1:]
    return any_in & any_corr


def tunnel_col_cut(s, lat):
    """Boolean: collision-sheet quads to remove (the whole corridor inside the span).

    The margin reaches 10 m past each portal: the collision grid step is 6 m, so the
    quads whose centres sit just outside the span still span the ridge foot and stand
    5-15 m above the road - invisible walls right at a tunnel mouth.
    """
    s = np.asarray(s, dtype=np.float64)
    lat = np.asarray(lat, dtype=np.float64)
    return tunnel_span(s, 10.0) & (np.abs(lat) <= TUNNEL_CUT_HALF + 3.0)


def _smooth_road_z(x, y):
    """Smooth reference elevation from the road loop, continuous across the medial axis.

    The nearest road sample (`tr.query`'s index) jumps from one arm of the loop to the
    other across the medial axis, and the two arms differ in height by tens of metres —
    using `tr.z[idx]` directly puts a vertical cliff along that line.  Here the road z is
    blended with inverse-distance weights on a coarse grid once per build and bilinearly
    sampled, so the far terrain follows a smooth valley floor instead.
    """
    global _SMOOTH_Z
    if _SMOOTH_Z is None:
        tr = track()
        hx, hy, n = 2900.0, 2800.0, 192
        gx = np.linspace(-hx, hx, n)
        gy = np.linspace(-hy, hy, n)
        PX, PY = np.meshgrid(gx, gy)
        step = max(1, tr.n // 240)
        sel = np.arange(0, tr.n, step)
        rx = tr.x[sel] * SCALE
        ry = tr.y[sel] * SCALE
        rz = tr.z[sel]
        acc = np.zeros(PX.shape)
        wsum = np.zeros(PX.shape)
        sig2 = 60.0 * 60.0
        for k in range(0, len(rx), 32):
            bx, by, bz = rx[k:k + 32], ry[k:k + 32], rz[k:k + 32]
            d2 = (PX[..., None] - bx) ** 2 + (PY[..., None] - by) ** 2
            w = 1.0 / (d2 + sig2) ** 1.5
            acc += (w * bz).sum(-1)
            wsum += w.sum(-1)
        _SMOOTH_Z = (gx, gy, acc / np.maximum(wsum, 1e-9))
    gx, gy, Z = _SMOOTH_Z
    x = np.clip(np.asarray(x, dtype=np.float64), gx[0], gx[-1])
    y = np.clip(np.asarray(y, dtype=np.float64), gy[0], gy[-1])
    dx = gx[1] - gx[0]
    dy = gy[1] - gy[0]
    fx = (x - gx[0]) / dx
    fy = (y - gy[0]) / dy
    i0 = np.clip(np.floor(fx).astype(np.int64), 0, len(gx) - 2)
    j0 = np.clip(np.floor(fy).astype(np.int64), 0, len(gy) - 2)
    tx = fx - i0
    ty = fy - j0
    return (Z[j0, i0] * (1.0 - tx) * (1.0 - ty) + Z[j0, i0 + 1] * tx * (1.0 - ty)
            + Z[j0 + 1, i0] * (1.0 - tx) * ty + Z[j0 + 1, i0 + 1] * tx * ty)


def _terrain_base(x, y):
    """Height field before road grading, real metres.

    Returns (h, dist, idx, lat, rock, veg).
      - inside the corridor the shelf follows the road (graded further in _grade);
      - beyond it the valley wall climbs (radius term) while fbm ridges / peaks shape
        the range: `hills` grows with distance, `big` breaks it into separate mountains;
      - rock: steep or very high ground (bare rock faces / scree);
      - veg: alpine meadow where the ground is gentle and below the snow line.
    """
    tr = track()
    x = np.asarray(x, dtype=np.float64)
    y = np.asarray(y, dtype=np.float64)
    dist, idx, lat = tr.query(x, y)
    # near the road the shelf follows the exact road z; far away it follows the smooth
    # valley floor field (no cliff along the medial axis of the loop)
    w_sm = smoothstep(18.0, 58.0, dist)
    rz = tr.z[idx] * (1.0 - w_sm) + _smooth_road_z(x, y) * w_sm
    d = np.maximum(dist - CLEAR, 0.0)
    # Mountain foot: a slow field pushes the foot of the range in and out (a valley that
    # opens one way, a rock wall close to the road the other) so the skyline is not a ring.
    foot = _fbm(x / 760.0, y / 760.0, seed=51, octaves=3)
    t = smoothstep(8.0, 260.0 + 340.0 * smoothstep(-0.30, 0.30, foot), d)
    big = _fbm(x / 1300.0, y / 1300.0, seed=11, octaves=2)
    mid = _fbm(x / 260.0, y / 260.0, seed=12, octaves=2)
    fine = _fbm(x / 44.0, y / 44.0, seed=13, octaves=2)
    ridge = _ridged(x / 950.0, y / 950.0, seed=21, octaves=3)
    crag = _ridged(x / 300.0, y / 300.0, seed=27, octaves=2, gain=0.45)
    ledge = _ridged(x / 130.0, y / 130.0, seed=33, octaves=2, gain=0.5)
    grit = _ridged(x / 62.0, y / 62.0, seed=37, octaves=2, gain=0.5)
    # meadow pedestal (valley walls) + sharp ridged peaks standing on top of it + crags
    # (300 m buttresses, 130 / 62 m ledges and broken rock faces so cliffs are not smooth slabs)
    ped = 55.0 * t + 85.0 * t * t
    peaks = 430.0 * t * (ridge ** 2.6) * (0.60 + 0.60 * big)
    h = rz - 0.30 + ped + peaks + 70.0 * t * (crag ** 2.2) + 15.0 * t * (ledge ** 2.0) \
        + 10.0 * t * (grit ** 2.0) + 22.0 * t * mid \
        + (4.0 * t + 0.45 * smoothstep(14.0, 50.0, d)) * fine
    # rock ridges over the two tunnels
    h = h + _tunnel_massif(x, y, tr.s[idx] * SCALE, lat)
    # masks (R = rock, G = meadow/veg) - refined later by the mesh gradient, these are the
    # analytic hints used by placement
    rock = np.clip(smoothstep(0.55, 0.80, t) * (0.5 + 0.5 * smoothstep(-0.1, 0.35, mid))
                   + smoothstep(ALPINE_HIGH_ROCK[0], ALPINE_HIGH_ROCK[1], h) * 0.8, 0.0, 1.0)
    veg = smoothstep(0.03, 0.15, t) * (1.0 - rock) * (1.0 - smoothstep(SNOW_LINE[0] - 30.0, SNOW_LINE[0], h))
    return h, dist, idx, lat, rock, veg


def _grade(x, y, h):
    """Blend the terrain towards the road surface near the track (real units in)."""
    tr = track()
    x = np.asarray(x, dtype=np.float64)
    y = np.asarray(y, dtype=np.float64)
    dist, idx, lat = tr.query(x, y)
    w = 1.0 - smoothstep(CLEAR, CLEAR + 18.0, dist)
    # inside a tunnel span the massif over the road must not be graded down to the road
    w = w * (1.0 - tunnel_span(tr.s[idx] * SCALE).astype(np.float64))
    # follow the banked road plane so the ground never pokes through the asphalt on the
    # low side of a banked corner; past the corridor the plane is held level
    latc = np.clip(lat, -CLEAR, CLEAR)
    target = tr.z[idx] - latc * np.sin(tr.bank[idx]) - 0.20
    return h * (1.0 - w) + target * w


def terrain_info(x, y, graded=True):
    track()                      # makes sure SCALE is set before the design-unit conversion
    x = np.asarray(x, dtype=np.float64)
    y = np.asarray(y, dtype=np.float64)
    h, dist, idx, lat, rock, veg = _terrain_base(x, y)
    if graded:
        h = _grade(x, y, h)
    return dict(h=h, dist=dist, road_z=track().z[idx], rock=rock, veg=veg, idx=idx, lat=lat,
                s=track().s[idx] * SCALE)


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
    """Vertex masks (R = rock, G = meadow, B = snow, A = 1) from the meshed height field."""
    # finite differences on the tensor grid (axes may be non-uniform: divide by the step)
    dzdx = np.gradient(Z, axis=1) / np.maximum(np.gradient(X, axis=1), 1e-6)
    dzdy = np.gradient(Z, axis=0) / np.maximum(np.gradient(Y, axis=0), 1e-6)
    steep = np.hypot(dzdx, dzdy)
    # ragged rock / meadow boundary: the effective slope wobbles with a 38 m noise
    steep_eff = steep * (1.0 + ROCK_SLOPE_JITTER * _fbm(X / 38.0, Y / 38.0, seed=33, octaves=2))
    rock = smoothstep(ALPINE_ROCK_SLOPE[0], ALPINE_ROCK_SLOPE[1], steep_eff)
    # high ground above the tree line is mostly rock too, plus a patchy noise
    patch = _fbm(X / 70.0, Y / 70.0, seed=31, octaves=2)
    rock = np.clip(np.maximum(rock, smoothstep(ALPINE_HIGH_ROCK[0], ALPINE_HIGH_ROCK[1], Z)
                              * (0.40 + 0.50 * patch)), 0.0, 1.0)
    snow = smoothstep(SNOW_LINE[0], SNOW_LINE[1], Z + 18.0 * patch) \
        * (1.0 - SNOW_STEEP_FADE * smoothstep(1.0, 1.9, steep))
    rock = rock * (1.0 - ROCK_UNDER_SNOW * snow)
    veg = (1.0 - rock) * (1.0 - snow) * (0.72 + 0.28 * smoothstep(-0.25, 0.25, _fbm(X / 90.0, Y / 90.0, seed=41, octaves=2)))
    # the two tunnel ridges are bare rock: a steep face cut by the grid cannot see the
    # massif in its finite-difference gradient, so without this the ridge flanks keep
    # meadow colours and the cut faces read as green streaks.
    tr = track()
    _, ridx, rlat = tr.query(X, Y)
    ridge = smoothstep(0.0, 0.08, tunnel_rock_weight(tr.s[ridx] * SCALE, rlat))
    rock = np.maximum(rock, ridge)
    snow = snow * (1.0 - ridge)
    veg = veg * (1.0 - ridge)
    # the graded corridor itself is bare / grassy verge, not cliff rock
    return np.clip(veg, 0.0, 1.0), rock, np.clip(snow, 0.0, 1.0)
