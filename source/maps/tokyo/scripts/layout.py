"""Analytic layout of the tokyo night city race map (pure numpy, no bpy).

Route: a **closed** ~4.7 km city circuit with an elevated expressway section.

  Street leg  : x = -560 northbound (start/finish straight, z = 0)
                -> y = 560 eastbound -> x = -140 northbound -> y = 700 eastbound
  On-ramp     : R 140 quarter-circle (420, 700) -> (560, 560), climbing z 0 -> 11 m
  Expressway  : x = 560 southbound -> R 280 (560, -140) -> (280, -420) -> y = -420 west
                -> R 140 (140, -420) -> (0, -560) -> x = 0 south -> R 100 (0, -600)
                -> (-100, -700)
  Off-ramp    : y = -700 westbound, descending z 11 -> 0 over 200 m, then street level
                -> (-560, -700) corner northbound, back onto the start straight.

The street grid is a regular 140 m lattice (`XS` / `YS`): the street-level route runs
along the lattice lines, the expressway runs above the lattice lines (x = 560, y = -420,
x = 0, y = -700) and its curved connectors cross over city blocks (piers stand there,
buildings stay clear of the elevated corridor).  Blocks are 128 x 128 m pads (sidewalk
top z = 0.22) separated by 12 m streets; `PARK_BLOCKS` are parks, `LANDMARKS` lists the
three landmark plots (Tokyo Tower / Skytree-style tower / main station).

Terrain: a flat city datum z = 0.  Only street-level road samples (z <= STREET_GRADED_Z)
grade the ground under the carriageway (dip 0.25 m) so the road ribbon sits flush; the
elevated section leaves the ground untouched.  Vertex masks pick the three city layers:
R (shader rock slot) = street asphalt, G (grass slot) = pavement, B (snow slot) = park.

Coordinates: +X east, +Y north, +Z up, metres.  Driving direction is clockwise.

Public API
----------
track()                 -> Track (centreline samples, curvature, banking, elevation)
terrain(x, y)           -> height field (real metres)
terrain_info(x, y)      -> dict(h, dist, idx, lat, s, road_z)
terrain_masks(X, Y, Z)  -> (pave, road, park) vertex masks
elev_samples(tr)        -> (x, y, z) of the elevated route samples
elev_dist(tr, x, y)     -> distance to the nearest elevated route sample
street_distance(x, y)   -> distance to the nearest street centreline
block_rects()           -> list of block dictionaries
grid_axis(...)          -> graded 1-D coordinate array (re-exported)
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
    smoothstep, runs, perlin2, fbm2, grid_axis, smooth_periodic,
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

SCALE = 1.0                # real metres per design unit (set by track())
DS_M = 2.0                 # m, centreline sample spacing
START_LINE_S = 70.0        # m, start/finish line along the loop (seam is at s = 0)

CLEAR = 12.0               # m, half width of the graded corridor beside street-level road
CLEAR_BLEND = 10.0         # m, blend from the corridor back to the city datum
STREET_GRADED_Z = 1.2      # route samples at or below this height grade the ground
GRADE_DIP = 0.25           # m, ground sits this far below the street-level road plane

BAR_OFF = 7.4              # m, invisible collision barrier offset (+ corner extra)
BAR_CORNER_EXTRA = 0.6     # m

# --------------------------------------------------------------------------
# Street grid (lattice lines) & city blocks
# --------------------------------------------------------------------------
STREET_STEP = 140.0
STREET_HALF = 6.0          # m, half street width (12 m carriageway)
BLOCK_EDGE = STREET_HALF   # blocks start this far outside a street centreline
SIDEWALK_W = 4.0           # m, raised sidewalk strip round every block
PAD_Z = 0.22               # m, sidewalk / block pad top above the city datum
BUILD_MARGIN = SIDEWALK_W  # m, buildings keep this far inside the block edge

XS = [-560.0, -420.0, -280.0, -140.0, 0.0, 140.0, 280.0, 420.0, 560.0]
YS = [-700.0, -560.0, -420.0, -280.0, -140.0, 0.0, 140.0, 280.0, 420.0, 560.0, 700.0]

# R 22 street-corner pad cut (city.py cuts the block pad round the fillet arc).
# NB: the fillet radius itself is CORNER_R (22.0 m) further down — keep these names distinct.
PAD_CUT_DC = 16.0          # m, arc centre inside the pad from a filleted pad corner
PAD_CUT_R = 13.6           # m, kept quarter-disc radius (fillet 22 - 7.2 kerb - 1.2 margin)

# Outer perimeter ring: a raised sidewalk plinth wrapped round the outside of the
# outermost streets, so the grid edge is a built-up city edge instead of an empty plain
# (and the outer-side street lamps stand on a real sidewalk).  Sits inside CITY_FINE.
OUTER_PAD_FROM = 6.0       # m, outside the outer street centreline (= carriageway edge)
OUTER_PAD_W = 60.0         # m, ring depth (sidewalk strip + outer building plots)
OUTER_PLOT = 52.0          # m, outer building plot size

# Block indices (ix between XS[ix]..XS[ix+1], iy between YS[iy]..YS[iy+1])
PARK_BLOCKS = {(1, 5), (5, 1), (2, 7), (6, 8)}
# Landmark plots: block index -> (name, clear radius)
LANDMARKS = {
    (2, 4): dict(name="TokyoTower", clear_r=52.0),
    (6, 6): dict(name="Skytree", clear_r=46.0),
    (0, 3): dict(name="Station", clear_r=72.0),
}

# --------------------------------------------------------------------------
# Expressway geometry
# --------------------------------------------------------------------------
ELEV_Z = 11.0              # m, expressway deck height above the street
ELEV_Z0 = 0.30             # m, route samples above this carry the expressway deck/parapet
CORNER_R = 22.0            # m, street corner fillet radius
RAMP_R = 140.0             # m, on-ramp quarter circle radius
EXPRESS_R = 280.0          # m, big elevated sweep radius
SIDE_R = 140.0             # m, side connector radius
LOW_R = 100.0              # m, low connector radius
DESCENT_START_X = -130.0   # descent starts here on y = -700 (westbound)
DESCENT_LEN = 200.0        # m, 11 m drop over 200 m (~5.5 %)

# Closed-loop waypoints: lattice line intersections with their fillet radius.
# The seam (index 0) sits mid-straight on x = -560 (no turn there).
ROUTE_WPTS = [
    (-560.0, -280.0, 0.0),
    (-560.0, 560.0, CORNER_R),
    (-140.0, 560.0, CORNER_R),
    (-140.0, 700.0, CORNER_R),
    (560.0, 700.0, RAMP_R),
    (560.0, -420.0, EXPRESS_R),
    (0.0, -420.0, SIDE_R),
    (0.0, -700.0, LOW_R),
    (-560.0, -700.0, CORNER_R),
]

# Terrain grid fine rectangle (city + a margin), then geometric growth out to the horizon
CITY_FINE = (-640.0, 640.0, -780.0, 780.0)
CITY_EXTENT = 2200.0
CITY_FINE_STEP = 4.0
CITY_GROWTH = 1.10
COL_STEP = 8.0

_track = None


# --------------------------------------------------------------------------
# Route centreline (closed fillet path)
# --------------------------------------------------------------------------
def route_fillets():
    """Fillet arcs of the closed route: dict(entry, exit, R, turn, centre, a0, corner)."""
    P = np.array(ROUTE_WPTS, dtype=np.float64)
    m = len(P)
    dirs = []
    for i in range(m):
        e = P[(i + 1) % m, :2] - P[i, :2]
        dirs.append(e / np.linalg.norm(e))
    fil = []
    for i in range(m):
        R = float(P[i, 2])
        a = dirs[(i - 1) % m]
        b = dirs[i]
        cross = a[0] * b[1] - a[1] * b[0]
        dot = float(np.clip(a[0] * b[0] + a[1] * b[1], -1.0, 1.0))
        turn = math.atan2(cross, dot)
        if R <= 0.0 or abs(turn) < 1e-6:
            fil.append(dict(entry=P[i, :2].copy(), exit=P[i, :2].copy(), R=0.0, turn=0.0,
                            centre=P[i, :2].copy(), a0=0.0, corner=P[i, :2].copy()))
            continue
        t = R * math.tan(abs(turn) * 0.5)
        e_prev = float(np.linalg.norm(P[i, :2] - P[(i - 1) % m, :2]))
        e_next = float(np.linalg.norm(P[(i + 1) % m, :2] - P[i, :2]))
        tmax = 0.48 * min(e_prev, e_next)
        if t > tmax:
            t = tmax
            R = t / math.tan(abs(turn) * 0.5)
        entry = P[i, :2] - a * t
        exitp = P[i, :2] + b * t
        nl = np.array([-a[1], a[0]]) * np.sign(turn)
        centre = entry + nl * R
        a0 = math.atan2(entry[1] - centre[1], entry[0] - centre[0])
        fil.append(dict(entry=entry, exit=exitp, R=R, turn=turn, centre=centre, a0=a0,
                        corner=P[i, :2].copy()))
    return fil


def _route_polyline(step=0.5):
    """Dense closed-loop polyline (x, y): lattice lines joined by circular fillets."""
    P = np.array(ROUTE_WPTS, dtype=np.float64)
    m = len(P)
    fil = route_fillets()
    xs = []
    ys = []
    for i in range(m):
        j = (i + 1) % m
        p0 = fil[i]["exit"]
        p1 = fil[j]["entry"]
        seg = p1 - p0
        sl = float(np.linalg.norm(seg))
        k = max(int(math.ceil(sl / step)), 1)
        for q in range(k):
            t = q / k
            xs.append(p0[0] + seg[0] * t)
            ys.append(p0[1] + seg[1] * t)
        f = fil[j]
        if f["R"] > 0.0:
            arc = f["R"] * abs(f["turn"])
            ka = max(int(math.ceil(arc / step)), 1)
            for q in range(ka):
                th = f["a0"] + f["turn"] * (q / ka)
                xs.append(f["centre"][0] + f["R"] * math.cos(th))
                ys.append(f["centre"][1] + f["R"] * math.sin(th))
    xs.append(xs[0])
    ys.append(ys[0])
    return np.array(xs), np.array(ys)


class Track:
    """Closed centreline sampled every ~2.0 m (real) with derived data."""

    def __init__(self):
        xf, yf = _route_polyline()
        seg = np.hypot(np.diff(xf), np.diff(yf))
        cum = np.concatenate([[0.0], np.cumsum(seg)])
        self.L_design = float(cum[-1])
        n = int(round(self.L_design / DS_M))
        self.n = n
        self.ds = self.L_design / n
        self.s = np.arange(n) * self.ds
        self.x = np.interp(self.s, cum, xf)
        self.y = np.interp(self.s, cum, yf)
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

        def R(m):                                        # curvature of an m-metre radius
            return 1.0 / m

        # elevation profile: flat streets, on-ramp climb, elevated deck, off-ramp descent
        def s_at(px, py):
            return float(self.s[int(np.argmin((self.x - px) ** 2 + (self.y - py) ** 2))])

        s_ramp0 = s_at(420.0, 700.0)
        s_ramp1 = s_at(560.0, 560.0)
        s_desc0 = s_at(DESCENT_START_X, -700.0)
        s_desc1 = s_at(DESCENT_START_X - DESCENT_LEN, -700.0)
        ks = [0.0, s_ramp0, s_ramp1, s_desc0, s_desc1, self.L_design]
        vz = [0.0, 0.0, ELEV_Z, ELEV_Z, 0.0, 0.0]
        self.z_knots = ks
        zc = np.interp(self.s, ks, vz)
        self.z = smooth_periodic(zc, 8, passes=2)
        self.z = np.maximum(self.z, 0.0)
        self.elev = self.z > ELEV_Z0                    # expressway structure samples

        self.deck = np.zeros(n, dtype=bool)
        self.deck_f = np.zeros(n)
        tight = smoothstep(R(60.0), R(30.0), ak)          # the R 22 street corners
        sweep = smoothstep(R(600.0), R(120.0), ak)        # any curved section
        self.bank = np.radians(1.2 * sweep + 1.5 * tight) * np.sign(self.kappa)
        self.bank = smooth_periodic(self.bank, 5, passes=2)
        self.corner = smoothstep(R(90.0), R(40.0), ak)
        self.kerb = smooth_periodic((ak > R(60.0)).astype(np.float64), 3, passes=1) > 0.05
        self.i_start = int(round(START_LINE_S / self.ds))
        self.s_rel = ((self.s - self.s[self.i_start] + self.L_design / 2.0) % self.L_design) \
            - self.L_design / 2.0
        self.pit = np.zeros(n)
        self.clear_l = np.full(n, CLEAR)
        self.clear_r = np.full(n, CLEAR)
        # invisible collision barrier: wider in the street corners, tucked just outside
        # the carriageway on the expressway (before the low concrete parapet).  The deck
        # (and with it the parapet at lat 6.35..6.85) starts wherever z > 0.30, so the
        # barrier must already be inside the parapet face there — otherwise the car can
        # clip through the lower ramp parapet and only stop at an invisible wall outside
        # the deck edge.
        elev_soft = smoothstep(0.04, ELEV_Z0, self.z)
        self.bar_off = BAR_OFF + BAR_CORNER_EXTRA * self.corner - 1.2 * elev_soft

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
        SCALE = 1.0
        _track = Track()
    return _track


# --------------------------------------------------------------------------
# City grid helpers
# --------------------------------------------------------------------------
def street_distance(x, y):
    """Distance from (x, y) to the nearest lattice street centreline (metres)."""
    x = np.asarray(x, dtype=np.float64)
    y = np.asarray(y, dtype=np.float64)
    dx = np.min(np.abs(x[..., None] - np.asarray(XS, dtype=np.float64)), axis=-1)
    dy = np.min(np.abs(y[..., None] - np.asarray(YS, dtype=np.float64)), axis=-1)
    return np.minimum(dx, dy)


def block_rects():
    """All city blocks as dictionaries with their pad rectangle (outside the streets)."""
    out = []
    for ix in range(len(XS) - 1):
        for iy in range(len(YS) - 1):
            out.append(dict(
                ix=ix, iy=iy,
                x0=XS[ix] + BLOCK_EDGE, x1=XS[ix + 1] - BLOCK_EDGE,
                y0=YS[iy] + BLOCK_EDGE, y1=YS[iy + 1] - BLOCK_EDGE,
                kind=("park" if (ix, iy) in PARK_BLOCKS
                      else ("landmark" if (ix, iy) in LANDMARKS else "city")),
            ))
    return out


def in_city_grid(x, y, margin=40.0):
    x = np.asarray(x, dtype=np.float64)
    y = np.asarray(y, dtype=np.float64)
    return ((x >= XS[0] - margin) & (x <= XS[-1] + margin)
            & (y >= YS[0] - margin) & (y <= YS[-1] + margin))


# --------------------------------------------------------------------------
# Sidewalk pads: where a street prop can actually stand
# --------------------------------------------------------------------------
_cuts_cache = None


def corner_cuts():
    """Blocks whose pad is cut back round a street-level fillet arc.

    Returns {(ix, iy): [(pad corner x, pad corner y, eu, ev), ...]} — the pad-local
    axes (eu, ev) point into the block from the cut corner.  One block can carry two
    cuts (two consecutive R 22 right-hand corners, e.g. block (3, 9)).
    """
    global _cuts_cache
    if _cuts_cache is not None:
        return _cuts_cache
    out = {}
    tr = track()
    blocks = block_rects()
    for f in route_fillets():
        if f["R"] <= 0.0:
            continue
        ccx, ccy = float(f["centre"][0]), float(f["centre"][1])
        idx = int(np.argmin((tr.x - ccx) ** 2 + (tr.y - ccy) ** 2))
        if float(tr.z[idx]) > STREET_GRADED_Z:
            continue                                  # elevated fillet: flies over the blocks
        for b in blocks:
            if not (b["x0"] < ccx < b["x1"] and b["y0"] < ccy < b["y1"]):
                continue
            fx, fy = float(f["corner"][0]), float(f["corner"][1])
            corners = [(b["x0"], b["y0"]), (b["x0"], b["y1"]), (b["x1"], b["y0"]), (b["x1"], b["y1"])]
            px, py = min(corners, key=lambda c: (c[0] - fx) ** 2 + (c[1] - fy) ** 2)
            eu = 1.0 if px == b["x0"] else -1.0
            ev = 1.0 if py == b["y0"] else -1.0
            lst = out.setdefault((b["ix"], b["iy"]), [])
            if not any(abs(c[0] - px) < 1e-6 and abs(c[1] - py) < 1e-6 for c in lst):
                lst.append((px, py, eu, ev))
            break
    _cuts_cache = out
    return out


def outer_pad_rects():
    """The four raised pad strips of the outer perimeter ring (x0, x1, y0, y1)."""
    wx0 = XS[0] - OUTER_PAD_FROM - OUTER_PAD_W
    wx1 = XS[0] - OUTER_PAD_FROM
    ex0 = XS[-1] + OUTER_PAD_FROM
    ex1 = XS[-1] + OUTER_PAD_FROM + OUTER_PAD_W
    sy0 = YS[0] - OUTER_PAD_FROM - OUTER_PAD_W
    sy1 = YS[0] - OUTER_PAD_FROM
    ny0 = YS[-1] + OUTER_PAD_FROM
    ny1 = YS[-1] + OUTER_PAD_FROM + OUTER_PAD_W
    return [
        (wx0, wx1, sy0, ny1),                 # west strip (covers SW / NW corners)
        (ex0, ex1, sy0, ny1),                 # east strip (covers SE / NE corners)
        (wx1, ex0, ny0, ny1),                 # north strip
        (wx1, ex0, sy0, sy1),                 # south strip
    ]


def outer_plots():
    """Outer-ring building plots (52 m square) along the perimeter pad."""
    plots = []
    half = OUTER_PLOT * 0.5
    wx0 = XS[0] - OUTER_PAD_FROM - OUTER_PAD_W
    ex1 = XS[-1] + OUTER_PAD_FROM + OUTER_PAD_W
    sy0 = YS[0] - OUTER_PAD_FROM - OUTER_PAD_W
    ny1 = YS[-1] + OUTER_PAD_FROM + OUTER_PAD_W
    x_mid = 0.5 * (XS[0] - OUTER_PAD_FROM - OUTER_PAD_W + XS[0] - OUTER_PAD_FROM)   # centre of west band
    for side in (-1.0, 1.0):
        cx = side * abs(x_mid)
        for cy in np.linspace(sy0 + half + 2.0, ny1 - half - 2.0, 27):
            plots.append(dict(px=float(cx), py=float(cy), pw=OUTER_PLOT, ph=OUTER_PLOT, side="x"))
    y_mid = 0.5 * (YS[0] - OUTER_PAD_FROM - OUTER_PAD_W + YS[0] - OUTER_PAD_FROM)
    x_lo = XS[0] - OUTER_PAD_FROM + half + 2.0
    x_hi = XS[-1] + OUTER_PAD_FROM - half - 2.0
    for side in (-1.0, 1.0):
        cy = side * abs(y_mid)
        for cx in np.linspace(x_lo, x_hi, 20):
            plots.append(dict(px=float(cx), py=float(cy), pw=OUTER_PLOT, ph=OUTER_PLOT, side="y"))
    return plots


def in_outer_pad(x, y):
    """True if (x, y) lies on the outer perimeter sidewalk plinth."""
    for x0, x1, y0, y1 in outer_pad_rects():
        if x0 <= x <= x1 and y0 <= y <= y1:
            return True
    return False


def pad_on(x, y, outer=True):
    """True if (x, y) lies on a raised sidewalk pad (block pad minus corner cuts, or
    the outer perimeter ring) — i.e. a street prop placed at z = PAD_Z stands on it."""
    x = float(x)
    y = float(y)
    cuts = corner_cuts()
    for b in block_rects():
        if b["x0"] <= x <= b["x1"] and b["y0"] <= y <= b["y1"]:
            for (px, py, eu, ev) in cuts.get((b["ix"], b["iy"]), ()):
                u = (x - px) * eu
                v = (y - py) * ev
                if u < PAD_CUT_DC and v < PAD_CUT_DC:
                    if (u - PAD_CUT_DC) ** 2 + (v - PAD_CUT_DC) ** 2 > PAD_CUT_R ** 2:
                        return False
            return True
    return in_outer_pad(x, y) if outer else False


def elev_samples(tr):
    """(x, y, z) of the samples that carry the elevated expressway structure."""
    m = tr.elev if hasattr(tr, "elev") else (tr.z > 0.30)
    return tr.x[m], tr.y[m], tr.z[m]


def elev_dist(tr, x, y):
    """Distance (real metres) to the nearest elevated route sample."""
    ex, ey, _ = elev_samples(tr)
    x = np.asarray(x, dtype=np.float64).ravel()
    y = np.asarray(y, dtype=np.float64).ravel()
    out = np.full(len(x), 1e9)
    chunk = 2048
    for a in range(0, len(x), chunk):
        b = min(a + chunk, len(x))
        d2 = (x[a:b, None] - ex[None, :]) ** 2 + (y[a:b, None] - ey[None, :]) ** 2
        out[a:b] = np.sqrt(d2.min(axis=1))
    return out.reshape(np.shape(x))


# --------------------------------------------------------------------------
# Clear zones (landmarks keep trees / props out)
# --------------------------------------------------------------------------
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


# --------------------------------------------------------------------------
# Terrain: flat city datum, street-level corridor graded down under the road
# --------------------------------------------------------------------------
def _terrain(x, y):
    tr = track()
    x = np.asarray(x, dtype=np.float64)
    y = np.asarray(y, dtype=np.float64)
    dist, idx, lat = tr.query(x, y)
    street = tr.z[idx] <= STREET_GRADED_Z
    w = 1.0 - smoothstep(CLEAR, CLEAR + CLEAR_BLEND, dist)
    w = np.where(street, w, 0.0)
    target = np.minimum(tr.z[idx], 0.0) - GRADE_DIP
    h = target * w
    return h, dist, idx, lat


def terrain_info(x, y, graded=True):
    track()
    h, dist, idx, lat = _terrain(x, y)
    if not graded:
        h = np.zeros_like(h)
    return dict(h=h, dist=dist, road_z=track().z[idx], idx=idx, lat=lat,
                s=track().s[idx] * SCALE)


def terrain(x, y):
    return terrain_info(x, y)["h"]


def terrain_base(x, y):
    return np.zeros(np.shape(np.asarray(x, dtype=np.float64)))


def slope_info(x, y, e=1.5):
    """Height, gradient components and steepness tan(slope) at real-metre points."""
    h = terrain(x, y)
    gx = (terrain(np.asarray(x) + e, y) - terrain(np.asarray(x) - e, y)) / (2.0 * e)
    gy = (terrain(x, np.asarray(y) + e) - terrain(x, np.asarray(y) - e)) / (2.0 * e)
    return dict(h=h, gx=gx, gy=gy, grade=np.hypot(gx, gy))


# --------------------------------------------------------------------------
# Terrain mesh masks (R = street asphalt, G = pavement, B = park)
# --------------------------------------------------------------------------
def terrain_masks(X, Y, Z=None):
    """Vertex masks: returns (pave, road, park) in 0..1 (pave + road + park ~ 1)."""
    X = np.asarray(X, dtype=np.float64)
    Y = np.asarray(Y, dtype=np.float64)
    sd = street_distance(X, Y)
    ing = in_city_grid(X, Y, margin=OUTER_PAD_FROM + OUTER_PAD_W + 4.0)
    road_grid = smoothstep(STREET_HALF + 2.0, STREET_HALF - 0.5, sd)
    road = np.where(ing, road_grid, 0.0)
    # outside the outer ring: dark park belt instead of a flat asphalt plain
    park = np.where(ing, 0.0, 1.0).astype(np.float64)
    for (ix, iy) in PARK_BLOCKS:
        x0, x1 = XS[ix] + BLOCK_EDGE, XS[ix + 1] - BLOCK_EDGE
        y0, y1 = YS[iy] + BLOCK_EDGE, YS[iy + 1] - BLOCK_EDGE
        inside = ((X > x0) & (X < x1) & (Y > y0) & (Y < y1)).astype(np.float64)
        park = np.maximum(park, inside)
    park = park * (1.0 - road)
    pave = np.clip(1.0 - road - park, 0.0, 1.0)
    return np.clip(pave, 0.0, 1.0), np.clip(road, 0.0, 1.0), np.clip(park, 0.0, 1.0)
