"""Analytic layout of the atoll race map (pure numpy, no bpy).

The centreline is the circuit traced from the reference image (scripts/trace_route.py ->
route_trace.json).  Everything is authored in "design units" (= image pixels of that trace,
re-centred on the circuit and with +Y up) and exposed in real metres: real = design * SCALE.

Coordinates: +X east, +Y north, +Z up, sea level z = 0.  Driving direction is clockwise.

Public API
----------
track()                 -> Track (centreline samples, curvature, banking, deck, pit ...)
terrain(x, y)           -> height field (graded to the road), real metres
terrain_base(x, y)      -> height field without road grading
terrain_info(x, y)      -> dict(h, shore, ring, reef, veg)
shore_dist(x, y)        -> signed distance to the nearest shoreline (+ on land)
ring_dist(x, y)         -> signed distance to the reef crest (+ seaward)
grid_axis(...)          -> graded 1-D coordinate array for tensor grids
shell_sites()           -> dry-sand spots for the shell clusters (real metres)
"""
import json
import math
import os

import numpy as np

# --------------------------------------------------------------------------
# Design parameters
# --------------------------------------------------------------------------
TARGET_LENGTH = 4600.0     # m, lap length the traced layout is scaled to
ROAD_HALF = 6.0            # m, half road width
KERB_W = 1.2               # m
DECK_Z = 1.0               # m, causeway deck height over the lagoon
LAND_Z = 2.6               # m, nominal road height on land
PIT_SIDE = 1               # +1 = pit lane on the left (infield) of the main straight

# design units (trace pixels): the circuit spans x +-836, y +-349
ISLAND = dict(cx=0.0, cy=5.0, a=940.0, b=430.0, n=3.5)
RING = dict(cx=0.0, cy=0.0, a=1250.0, b=800.0, n=2.6)
LAGOON_HALF = 85.0         # design units: half width of the lagoon channel round the causeway
LAGOON_CLEAR = 48.0        # design units: water keeps this far away from every other road section
CAUSEWAY_MID = (229.0, 125.0)   # design units: middle of the 5-6 back straight (the sea crossing)
ROUTE_JSON = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "route_trace.json")

SCALE = 1.0                # real metres per design unit (set by track())
_track = None
_route = None


# --------------------------------------------------------------------------
# Small numeric helpers
# --------------------------------------------------------------------------
def smoothstep(e0, e1, x):
    t = np.clip((np.asarray(x, dtype=np.float64) - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def smooth_interp(x, xs, ys):
    """C1 piecewise interpolation (smoothstep per segment)."""
    xs = np.asarray(xs, dtype=np.float64)
    ys = np.asarray(ys, dtype=np.float64)
    xc = np.clip(np.asarray(x, dtype=np.float64), xs[0], xs[-1])
    i = np.clip(np.searchsorted(xs, xc, side="right") - 1, 0, len(xs) - 2)
    t = (xc - xs[i]) / (xs[i + 1] - xs[i])
    t = t * t * (3.0 - 2.0 * t)
    return ys[i] + (ys[i + 1] - ys[i]) * t


def smax(a, b, k=0.35):
    return 0.5 * (a + b + np.sqrt((a - b) ** 2 + k * k))


def smooth_periodic(a, radius, passes=2):
    """Box filter (applied `passes` times) on a periodic 1-D array."""
    a = np.asarray(a, dtype=np.float64)
    n = len(a)
    r = int(max(1, min(radius, n // 2)))
    out = a.copy()
    for _ in range(passes):
        ext = np.concatenate([out[-r:], out, out[:r]])
        c = np.concatenate([[0.0], np.cumsum(ext)])
        out = (c[2 * r + 1: 2 * r + 1 + n] - c[1: n + 1]) / (2 * r)
    return out


def runs(mask, closed=True):
    """Contiguous runs of True (index arrays, consecutive modulo n when closed)."""
    n = len(mask)
    if mask.all():
        return [np.arange(n)]
    idx = np.flatnonzero(mask)
    if len(idx) == 0:
        return []
    br = np.flatnonzero(np.diff(idx) > 1)
    st = np.concatenate([[idx[0]], idx[br + 1]])
    en = np.concatenate([idx[br], [idx[-1]]])
    out = [np.arange(a, b + 1) for a, b in zip(st, en)]
    if closed and mask[0] and mask[-1] and len(out) > 1:
        out = [np.concatenate([out[-1], out[0]])] + out[1:-1]
    return out


def _hash(ix, iy, seed):
    ix = ix.astype(np.int64).astype(np.uint64)
    iy = iy.astype(np.int64).astype(np.uint64)
    m = np.uint64(0xFFFFFFFF)
    with np.errstate(over="ignore"):
        h = (ix * np.uint64(374761393) + iy * np.uint64(668265263)
             + np.uint64((seed * 2246822519) & 0xFFFFFFFF)) & m
        h = ((h ^ (h >> np.uint64(13))) * np.uint64(1274126177)) & m
        return h ^ (h >> np.uint64(16))


def perlin2(x, y, seed=0):
    x = np.asarray(x, dtype=np.float64)
    y = np.asarray(y, dtype=np.float64)
    x0 = np.floor(x)
    y0 = np.floor(y)
    fx = x - x0
    fy = y - y0
    ix = x0.astype(np.int64)
    iy = y0.astype(np.int64)

    def g(jx, jy, dx, dy):
        ang = _hash(jx, jy, seed).astype(np.float64) * (2.0 * math.pi / 4294967296.0)
        return np.cos(ang) * dx + np.sin(ang) * dy

    u = fx * fx * fx * (fx * (fx * 6.0 - 15.0) + 10.0)
    v = fy * fy * fy * (fy * (fy * 6.0 - 15.0) + 10.0)
    n00 = g(ix, iy, fx, fy)
    n10 = g(ix + 1, iy, fx - 1.0, fy)
    n01 = g(ix, iy + 1, fx, fy)
    n11 = g(ix + 1, iy + 1, fx - 1.0, fy)
    return ((n00 * (1 - u) + n10 * u) * (1 - v) + (n01 * (1 - u) + n11 * u) * v) * 1.5


def fbm2(x, y, seed=0, octaves=4, lac=2.03, gain=0.5):
    amp = 1.0
    f = 1.0
    tot = 0.0
    norm = 0.0
    for o in range(octaves):
        tot = tot + amp * perlin2(np.asarray(x) * f, np.asarray(y) * f, seed + o * 17)
        norm += amp
        amp *= gain
        f *= lac
    return tot / norm


def se_dist(x, y, cx, cy, a, b, n):
    """First-order signed distance to a superellipse (positive outside)."""
    dx = np.abs(np.asarray(x, dtype=np.float64) - cx) / a
    dy = np.abs(np.asarray(y, dtype=np.float64) - cy) / b
    rho = np.maximum((dx ** n + dy ** n) ** (1.0 / n), 1e-6)
    g = rho ** (1.0 - n) * np.sqrt((dx ** (n - 1) / a) ** 2 + (dy ** (n - 1) / b) ** 2)
    d = (rho - 1.0) / np.maximum(g, 1e-9)
    return np.maximum(d, -min(a, b))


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


def _lagoon(x, y, A, B, other):
    """Signed lagoon field (design units, + inside): a channel round the causeway segment AB
    that keeps LAGOON_CLEAR away from every other piece of road."""
    x = np.asarray(x, dtype=np.float64)
    y = np.asarray(y, dtype=np.float64)
    shp = x.shape
    xf, yf = x.ravel(), y.ravel()
    ab = B - A
    t = np.clip(((xf - A[0]) * ab[0] + (yf - A[1]) * ab[1]) / float(ab @ ab), 0.0, 1.0)
    d_seg = np.hypot(xf - (A[0] + t * ab[0]), yf - (A[1] + t * ab[1]))
    d_oth = np.empty(len(xf))
    for a in range(0, len(xf), 20000):
        d2 = (xf[a:a + 20000, None] - other[None, :, 0]) ** 2 + (yf[a:a + 20000, None] - other[None, :, 1]) ** 2
        d_oth[a:a + 20000] = np.sqrt(d2.min(axis=1))
    return np.minimum(LAGOON_HALF - d_seg, d_oth - LAGOON_CLEAR).reshape(shp)


class Track:
    """Closed centreline sampled every ~1.8 m (design units) with derived data."""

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

        # causeway = the straight nearest to the 5-6 back straight of the reference circuit
        # (not the longest one: the main straight is longer)
        mid = np.array(CAUSEWAY_MID)
        cands = [r for r in runs(ak < R(500.0)) if len(r) > 40]
        best = min(cands, key=lambda r: math.hypot(self.x[r[len(r) // 2]] - mid[0], self.y[r[len(r) // 2]] - mid[1]))
        i0, i1 = int(best[0]) + 10, int(best[-1]) - 10
        A = np.array([self.x[i0], self.y[i0]])
        B = np.array([self.x[i1], self.y[i1]])
        keep = np.ones(self.n, dtype=bool)
        keep[np.arange(i0 - 6, i1 + 7) % self.n] = False
        self.causeway = dict(i0=i0, i1=i1, A=A, B=B)
        self._other = np.stack([self.x[keep][::2], self.y[keep][::2]], axis=1)
        lg = _lagoon(self.x, self.y, A, B, self._other)
        deck = (lg > 0.0).astype(np.float64)
        for _ in range(3):
            deck = np.maximum(deck, np.maximum(np.roll(deck, 1), np.roll(deck, -1)))
        self.deck = deck > 0.5
        self.deck_f = smooth_periodic(deck, 18, passes=2)   # 0 land .. 1 deck (ramps are ~60 m)
        self.z = LAND_Z - (LAND_Z - DECK_Z) * smoothstep(0.0, 1.0, self.deck_f)

        self.bank = np.radians(3.0 * smoothstep(R(450.0), R(250.0), ak)
                               + 2.0 * smoothstep(R(250.0), R(120.0), ak)) * np.sign(self.kappa)
        self.bank = smooth_periodic(self.bank, 6, passes=2)
        self.corner = smoothstep(R(450.0), R(250.0), ak)     # 0 straight .. 1 corner
        self.kerb = smooth_periodic((ak > R(125.0)).astype(np.float64), 6, passes=1) > 0.05
        # start line is sample 0 of the trace; pit lane around it (metres)
        self.i_start = 0
        self.s_rel = ((self.s - self.s[0] + self.L_design / 2.0) % self.L_design) - self.L_design / 2.0
        rel_m = self.s_rel * sc
        self.pit = smoothstep(-300.0, -220.0, rel_m) * (1.0 - smoothstep(280.0, 360.0, rel_m))
        # clearance (half width of the graded corridor) and barrier offsets, metres
        pit_clear = 10.0 + 20.0 * self.pit
        self.clear_l = pit_clear if PIT_SIDE > 0 else np.full(self.n, 10.0)
        self.clear_r = np.full(self.n, 10.0) if PIT_SIDE > 0 else pit_clear
        self.bar_off = 7.6 + 1.3 * self.corner
        self.bar_off = self.bar_off * (1.0 - self.deck_f) + 6.35 * self.deck_f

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
        """Real-metre position at arc length s (design units), lateral offset to the left."""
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


def track():
    global _track, SCALE
    if _track is None:
        _track = Track()
        SCALE = TARGET_LENGTH / _track.L_design
    return _track


# --------------------------------------------------------------------------
# Terrain
# --------------------------------------------------------------------------
_bommies = None


def _bommie_list():
    """Coral bommies (lagoon mounds): design-unit centres, heights, sigmas."""
    global _bommies
    if _bommies is not None:
        return _bommies
    rng = np.random.default_rng(7)
    out = []
    tr = track()
    cw = tr.causeway
    mid = 0.5 * (cw["A"] + cw["B"])
    d = (cw["B"] - cw["A"]) / np.linalg.norm(cw["B"] - cw["A"])
    nrm = np.array([-d[1], d[0]])
    # gardens along the boardwalk on the lagoon side of the causeway
    for k, t in enumerate(np.linspace(-0.42, 0.42, 9)):
        p = mid + d * (t * np.linalg.norm(cw["B"] - cw["A"])) + nrm * (64.0 + 12.0 * (k % 2))
        out.append((float(p[0]), float(p[1]), 3.0, 12.0))
    tries = 0
    while len(out) < 46 and tries < 8000:
        tries += 1
        x = rng.uniform(-RING["a"], RING["a"])
        y = rng.uniform(-RING["b"], RING["b"])
        r = float(se_dist(x, y, RING["cx"], RING["cy"], RING["a"], RING["b"], RING["n"]))
        if r > -70.0 or r < -330.0:
            continue
        if float(_island_dist(x, y)) > -60.0:
            continue
        if any(math.hypot(x - c[0], y - c[1]) < 2.4 * c[3] for c in out):
            continue
        out.append((x, y, rng.uniform(1.4, 2.8), rng.uniform(9, 22)))
    _bommies = np.array(out)
    return _bommies


def _island_dist(x, y):
    """Signed land distance of the main island (design units, + on land)."""
    d = -se_dist(x, y, ISLAND["cx"], ISLAND["cy"], ISLAND["a"], ISLAND["b"], ISLAND["n"])
    return d + 20.0 * fbm2(x / 170.0, y / 170.0, seed=3, octaves=3) + 6.0 * fbm2(x / 55.0, y / 55.0, seed=4, octaves=2)


def lagoon(x, y):
    """Signed lagoon field in design units (+ inside the channel round the causeway)."""
    tr = track()
    cw = tr.causeway
    return _lagoon(x, y, cw["A"], cw["B"], tr._other)


def _terrain_base_design(x, y):
    """Ungraded terrain in design coordinates -> (h, shore, ring, reef, veg)."""
    x = np.asarray(x, dtype=np.float64)
    y = np.asarray(y, dtype=np.float64)
    tr = track()
    r = se_dist(x, y, RING["cx"], RING["cy"], RING["a"], RING["b"], RING["n"])
    h = smooth_interp(r, [-2500, -700, -260, -95, -38, 0, 26, 60, 125, 230, 520, 1600],
                      [-4.6, -4.3, -3.1, -1.7, -0.95, -0.55, -0.9, -3.6, -12.5, -31.0, -49.0, -76.0])
    crest = np.exp(-(r / 50.0) ** 2)
    h = h + 0.30 * fbm2(x / 38.0, y / 38.0, seed=11, octaves=3) * crest
    h = h + 0.7 * fbm2(x / 160.0, y / 160.0, seed=12, octaves=3) * smoothstep(-120.0, -350.0, r)
    h = h + 1.6 * fbm2(x / 60.0, y / 60.0, seed=13, octaves=3) * smoothstep(40.0, 150.0, r) * (1.0 - smoothstep(500.0, 1100.0, r))
    mound = np.zeros_like(h)
    for (bx, by, ba, bs) in _bommie_list():
        d2 = (x - bx) ** 2 + (y - by) ** 2
        mound = np.maximum(mound, ba * np.exp(-d2 / (2.0 * bs * bs)))
    h = h + mound * (h < -0.5)
    # main island
    d_main = _island_dist(x, y)
    beach = 0.032 * d_main
    t = smoothstep(45.0, 130.0, d_main)
    land_main = beach * (1 - t) + 3.0 * t
    land_main = land_main + 0.55 * fbm2(x / 55.0, y / 55.0, seed=21, octaves=3) * smoothstep(30.0, 120.0, d_main) \
        + 0.22 * fbm2(x / 14.0, y / 14.0, seed=22, octaves=2) * smoothstep(15.0, 60.0, d_main)
    h = smax(h, land_main)
    # lagoon channel round the causeway (boardwalk + overwater villas live in it)
    lg = _lagoon(x, y, tr.causeway["A"], tr.causeway["B"], tr._other)
    carve = smoothstep(-6.0, 4.0, lg) * (d_main > 0.0)
    floor = -0.40 - 1.5 * smoothstep(0.0, 30.0, lg)
    h = h * (1.0 - carve) + np.minimum(h, floor) * carve
    # signed distance to the land (island minus the lagoon channel); + on land
    land = np.minimum(d_main, -lg)
    veg = smoothstep(35.0, 100.0, land) * (0.55 + 0.45 * fbm2(x / 90.0, y / 90.0, seed=41, octaves=2))
    # masks
    crest_rock = np.exp(-(r / 70.0) ** 2)
    fore_rock = smoothstep(20.0, 70.0, r)
    bommie_rock = np.clip(mound / 1.2, 0.0, 1.0)
    patch = smoothstep(0.12, 0.42, fbm2(x / 130.0, y / 130.0, seed=31, octaves=2)) \
        * smoothstep(-430.0, -300.0, r) * (1.0 - smoothstep(-60.0, -35.0, r))
    reef = np.clip(np.maximum.reduce([crest_rock, fore_rock, bommie_rock, 0.55 * patch]), 0.0, 1.0) * (h < -0.2)
    return h, land, r, reef, np.clip(veg, 0.0, 1.0)


def _grade(x, y, h):
    """Blend the terrain towards the road surface near the track (real units in)."""
    tr = track()
    x = np.asarray(x, dtype=np.float64)
    y = np.asarray(y, dtype=np.float64)
    dist, idx, lat = tr.query(x, y)
    clear = np.where(lat > 0, tr.clear_l[idx], tr.clear_r[idx])
    w = (1.0 - smoothstep(clear, clear + 20.0, dist)) * (1.0 - tr.deck_f[idx])
    # follow the banked road plane (z = zc - lat*sin(bank)) so the sand never pokes through the
    # asphalt on the low side of a banked corner; past the corridor the plane is held level
    latc = np.clip(lat, -clear, clear)
    target = tr.z[idx] - latc * np.sin(tr.bank[idx]) - 0.20
    return h * (1.0 - w) + target * w


def terrain_info(x, y, graded=True):
    track()                      # makes sure SCALE is set before the design-unit conversion below
    x = np.asarray(x, dtype=np.float64)
    y = np.asarray(y, dtype=np.float64)
    h, shore, r, reef, veg = _terrain_base_design(x / SCALE, y / SCALE)
    if graded:
        h = _grade(x, y, h)
    return dict(h=h, shore=shore * SCALE, ring=r * SCALE, reef=reef, veg=veg)


def terrain(x, y):
    return terrain_info(x, y)["h"]


def terrain_base(x, y):
    return terrain_info(x, y, graded=False)["h"]


def shore_dist(x, y):
    return terrain_info(x, y, graded=False)["shore"]


def ring_dist(x, y):
    return terrain_info(x, y, graded=False)["ring"]


# --------------------------------------------------------------------------
# Graded tensor-grid axes
# --------------------------------------------------------------------------
def grid_axis(bands, lo, hi, fine=2.5, growth=1.06):
    """1-D coordinates (real metres): `fine` spacing inside every (a, b) band,
    geometrically growing spacing outside, up to lo / hi.

    bands must be sorted and non-overlapping.
    """
    xs = [bands[0][0]]
    for (a, b) in bands:
        while xs[-1] + fine < a - 1e-6:
            xs.append(xs[-1] + fine)
        if xs[-1] < a - 1e-6:
            xs.append(a)
        while xs[-1] + fine < b - 1e-6:
            xs.append(xs[-1] + fine)
        xs.append(b)
    step = fine
    while xs[-1] < hi:
        step *= growth
        xs.append(xs[-1] + step)
    step = fine
    left = [xs[0]]
    while left[-1] > lo:
        step *= growth
        left.append(left[-1] - step)
    return np.array(left[::-1][:-1] + xs)


def boardwalk_line(lat_m=27.0, z_deck=None):
    """Real-metre end points of the boardwalk that runs parallel to the causeway on its left
    (lagoon) side, from shore to shore.

    The deck sits at z_deck; the walk stops where the beach sand has risen to within 0.15 m of it.
    """
    tr = track()
    z_deck = DECK_Z if z_deck is None else z_deck
    A = tr.causeway["A"]
    B = tr.causeway["B"]
    d = (B - A) / np.linalg.norm(B - A)
    n = np.array([-d[1], d[0]])
    mid = 0.5 * (A + B)
    ln = float(np.linalg.norm(B - A))
    ts = np.linspace(-0.75, 0.75, 601)
    P = mid[None, :] + d[None, :] * (ts * ln)[:, None] + n[None, :] * (lat_m / SCALE)
    h = terrain(P[:, 0] * SCALE, P[:, 1] * SCALE)
    ok = h < z_deck - 0.15
    if not ok.any():
        raise RuntimeError("no lagoon water found along the boardwalk line")
    i0 = int(np.argmax(ok))
    i1 = len(ok) - 1 - int(np.argmax(ok[::-1]))
    return P[i0] * SCALE, P[i1] * SCALE


def shell_sites(count=5, min_sep=260.0):
    """Dry-sand spots (real metres) for the shell clusters.

    Scans the whole island for beach that is above the waterline, outside the graded track
    corridor and away from the boardwalk, then picks `count` well separated spots.
    """
    tr = track()
    xs = np.arange(-(ISLAND["a"] + 40.0), ISLAND["a"] + 40.0, 8.0)
    ys = np.arange(-(ISLAND["b"] + 40.0), ISLAND["b"] + 40.0, 8.0)
    X, Y = np.meshgrid(xs, ys)
    x = (X * SCALE).ravel()
    y = (Y * SCALE).ravel()
    info = terrain_info(x, y)
    dist, idx, lat = tr.query(x, y)
    clear = np.where(lat > 0, tr.clear_l[idx], tr.clear_r[idx])
    ja, jb = boardwalk_line()
    ja, jb = np.asarray(ja, dtype=np.float64), np.asarray(jb, dtype=np.float64)
    ab = jb - ja
    t = np.clip(((x - ja[0]) * ab[0] + (y - ja[1]) * ab[1]) / float(ab @ ab), 0.0, 1.0)
    d_jetty = np.hypot(x - (ja[0] + t * ab[0]), y - (ja[1] + t * ab[1]))
    ok = (info["h"] >= 0.45) & (info["h"] <= 1.6) & (info["shore"] >= 13.0) & (info["shore"] <= 28.0) \
        & (dist > clear + 8.0) & (d_jetty > 30.0)
    cand = np.flatnonzero(ok)
    if len(cand) < count:
        raise RuntimeError("only %d dry beach spots found for the shell clusters" % len(cand))
    # deterministic pick: one cluster per angular sector, nearest to the sector's middle bearing
    ang = np.arctan2(y[cand] - ISLAND["cy"] * SCALE, x[cand] - ISLAND["cx"] * SCALE)
    out = []
    for k in range(count):
        lo = -math.pi + 2 * math.pi * k / count
        hi = lo + 2 * math.pi / count
        sel = cand[(ang >= lo) & (ang < hi)]
        if len(sel) == 0:
            continue
        i = sel[np.argmin(np.abs(ang[(ang >= lo) & (ang < hi)] - 0.5 * (lo + hi)))]
        out.append((float(x[i]), float(y[i])))
    if len(out) < count:
        raise RuntimeError("could not spread %d shell clusters along the shoreline" % count)
    return out
