"""Reusable race-track furniture for model maps.

Road, kerbs, guardrails, tyre walls, pit wall / lane, deck rails, markings, gantries,
signage, collision meshes and the pit building — all plain geometry with flat Principled
materials so the result survives a glTF export.  Extracted from
source/maps/atoll/scripts/track.py.

Dependencies (provided by the map):
  - a `layout` module on sys.path exposing Track objects (see source/maps/lib/README.md)
    plus SCALE, ROAD_HALF, KERB_W, PIT_SIDE and terrain(x, y);
  - checkpoint count defaults to CHECKPOINT_COUNT (12); override the module attribute or
    pass count= to checkpoint_positions().
"""
import math

import bpy
import numpy as np
from mathutils import Matrix, Vector

import blender_kit as C
import layout as L
import palette as P
from math_kit import runs

S = 1.0
ROAD_HALF = L.ROAD_HALF
KERB_W = L.KERB_W
MARGIN = 0.02
# Number of checkpoint gates along the route (start/finish is separate — gate 0 in route.json).
CHECKPOINT_COUNT = 12


# --------------------------------------------------------------------------
# Frames / sweeps
# --------------------------------------------------------------------------
def is_open(tr):
    """True for a point-to-point route (`tr.closed == False`); loops default to closed."""
    return not bool(getattr(tr, "closed", True))


def idx(tr, f):
    """Sample index for a fractional sample position: wrapped on a loop, clamped when open."""
    i = int(f) if is_open(tr) else int(f) % tr.n
    if is_open(tr):
        i = min(max(i, 0), tr.n - 1)
    return i


def _loop_closed(tr, mask):
    """`closed` flag for a ribbon swept over one `run` from `runs(mask, closed=True)`.

    On a closed loop `runs` returns a bare arange(n) (no repeated index 0) when the mask
    covers the whole loop, so an open sweep drops the row that joins the last sample
    back to sample 0 — a one-sample gap at the seam (alpine's road / guardrails missed
    the start line).  Multi-run loops already list n-1 -> 0 explicitly and must stay
    open: closing them would chord across the gap between the runs.
    """
    return bool(mask.all()) and not is_open(tr)


def frame(tr, f):
    """Interpolated centreline frame at fractional sample index f (real units)."""
    f = np.asarray(f, dtype=np.float64)
    n = tr.n
    if is_open(tr):
        # clamp to the route, then measure t from the *clamped* i0 so f == n - 1
        # resolves to the last sample (t = 1) instead of wrapping back to n - 2
        f = np.clip(f, 0.0, float(n - 1))
        i0 = np.clip(np.floor(f).astype(int), 0, n - 2)
        i1 = i0 + 1
        t = f - i0
    else:
        i0 = np.floor(f).astype(int) % n
        i1 = (i0 + 1) % n
        t = f - np.floor(f)

    def lerp(a):
        return a[i0] * (1 - t) + a[i1] * t

    x = lerp(tr.x) * L.SCALE
    y = lerp(tr.y) * L.SCALE
    z = lerp(tr.z)
    nx = lerp(tr.nx)
    ny = lerp(tr.ny)
    ln = np.hypot(nx, ny)
    nx = nx / ln
    ny = ny / ln
    s = lerp(tr.s) * L.SCALE
    return dict(x=x, y=y, z=z, nx=nx, ny=ny, tx=ny, ty=-nx, bank=lerp(tr.bank), s=s)


def pts(tr, f, lat, dz=0.0):
    """Points at lateral offset `lat` (real m, + left) and height `dz` above the banked road plane."""
    fr = frame(tr, f)
    lat = np.asarray(lat, dtype=np.float64)
    dz = np.asarray(dz, dtype=np.float64)
    col = (slice(None),) + (None,) * (lat.ndim - 1)
    return np.stack([fr["x"][col] + fr["nx"][col] * lat, fr["y"][col] + fr["ny"][col] * lat,
                     fr["z"][col] - lat * np.sin(fr["bank"][col]) + dz], axis=-1)


def ribbon(tr, f, lat, dz, closed=False, u0=None):
    """Quad strip swept along samples f.  lat/dz broadcast to (n, K).  Returns V, F, UV."""
    f = np.asarray(f, dtype=np.float64)
    n = len(f)
    lat = np.asarray(lat, dtype=np.float64)
    dz = np.asarray(dz, dtype=np.float64)
    K = lat.shape[-1]
    lat = np.broadcast_to(lat, (n, K))
    dz = np.broadcast_to(dz, (n, K))
    P = pts(tr, f, lat, dz).reshape(-1, 3)
    fr = frame(tr, f)
    s = fr["s"]
    nj = n if closed else n - 1
    j = np.arange(nj)[:, None]
    k = np.arange(K - 1)[None, :]
    jn = (j + 1) % n
    F = np.stack([j * K + k, jn * K + k, jn * K + k + 1, j * K + k + 1], axis=-1).reshape(-1, 4)
    u = lat if u0 is None else lat - np.asarray(u0)
    v = s.copy()
    if closed:
        u = np.concatenate([u, u[:1]], axis=0)
        v = np.concatenate([v, [v[0] + tr.L_design * L.SCALE]])
    jf = np.arange(nj)
    jn1 = jf + 1
    uv = np.stack([
        np.stack([u[jf][:, :-1], v[jf][:, None] + 0 * u[jf][:, :-1]], -1),
        np.stack([u[jn1][:, :-1], v[jn1][:, None] + 0 * u[jn1][:, :-1]], -1),
        np.stack([u[jn1][:, 1:], v[jn1][:, None] + 0 * u[jn1][:, 1:]], -1),
        np.stack([u[jf][:, 1:], v[jf][:, None] + 0 * u[jf][:, 1:]], -1),
    ], axis=2).reshape(-1, 4, 2)
    return P, F, uv


class Rib:
    """Accumulates ribbon pieces into one mesh."""

    def __init__(self):
        self.V = []
        self.F = []
        self.uv = []
        self.m = []
        self.n = 0

    def add(self, piece, mat):
        P, F, uv = piece
        mat = np.asarray(mat)
        if mat.ndim == 1 and len(mat) > 1 and len(mat) != len(F):
            mat = np.tile(mat, len(F) // len(mat))
        self.V.append(P)
        self.F.append(F + self.n)
        self.uv.append(uv)
        self.m.append(np.broadcast_to(np.asarray(mat), (len(F),)).copy())
        self.n += len(P)

    def build(self, name, coll_name, mats, smooth=True, sharp_angle=None):
        V = np.vstack(self.V)
        F = np.vstack(self.F)
        uv = np.vstack(self.uv)
        m = np.concatenate(self.m)
        return C.make_mesh(name, V, F, coll_name, mats=mats, face_mat=m, uv=uv, smooth=smooth, sharp_angle=sharp_angle)


def mirror(lat, dz, side):
    """Mirror a cross-section for the right-hand side, keeping outward normals."""
    if side > 0:
        return lat, dz
    return -np.asarray(lat)[..., ::-1], np.asarray(dz)[..., ::-1]


def matrix_at(tr, f, lat=0.0, dz=0.0):
    """4x4 with local X = forward, Y = left, Z = up at a track frame."""
    fr = frame(tr, np.array([f]))
    p = pts(tr, np.array([f]), lat, dz)[0]
    M = Matrix(((fr["tx"][0], fr["nx"][0], 0.0, p[0]),
                (fr["ty"][0], fr["ny"][0], 0.0, p[1]),
                (0.0, 0.0, 1.0, p[2]),
                (0.0, 0.0, 0.0, 1.0)))
    return M


def stripe_mats(n_rows, faces_per_row, period=1):
    """Material index per face for a ribbon that alternates colour every `period` rows."""
    row = (np.arange(n_rows) // period) % 2
    return np.repeat(row, faces_per_row)


class UVQ:
    """Accumulates UV-mapped quads."""

    def __init__(self):
        self.V = []
        self.F = []
        self.uv = []
        self.m = []

    def quad(self, p0, p1, p2, p3, mat=0, uv=((0, 0), (1, 0), (1, 1), (0, 1))):
        b = len(self.V)
        self.V.extend([tuple(map(float, p)) for p in (p0, p1, p2, p3)])
        self.F.append((b, b + 1, b + 2, b + 3))
        self.uv.extend(uv)
        self.m.append(mat)

    def build(self, name, coll_name, mats):
        return C.make_mesh(name, self.V, self.F, coll_name, mats=mats, face_mat=self.m,
                           uv=np.array(self.uv).reshape(-1, 4, 2), smooth=False)


# --------------------------------------------------------------------------
# Materials (flat Principled, named for the Godot side)
# --------------------------------------------------------------------------
def build_materials():
    return P.track_materials()


# --------------------------------------------------------------------------
# Builders
# --------------------------------------------------------------------------
def build_road(tr, mats):
    rib = Rib()
    deck = tr.deck
    # land runs (open section with skirts) and deck runs (closed section)
    for is_deck in (False, True):
        mask = deck == is_deck
        for run in runs(mask, closed=not is_open(tr)):
            if len(run) < 2:
                continue
            d = 0.5 if is_deck else 0.8
            lat = [-ROAD_HALF, -ROAD_HALF, -5.75, -5.55, 5.55, 5.75, ROAD_HALF, ROAD_HALF]
            dz = [-d, 0, 0, 0, 0, 0, 0, -d]
            if is_deck:
                lat.append(-ROAD_HALF)
                dz.append(-d)
            base = 2 if is_deck else 0
            # 木桥段甲板的两个竖直侧面 + 底面用 Timber_Dark（slot 3）：米制 UV 的 u = 横向米数
            # 在侧面（lat 恒为 +-ROAD_HALF）不变，用桥面贴图会被抽成竖条；换成三平面的深色木作
            # 与横梁 / 桥桩同料，侧面读作连续木裙边。陆地段的裙边埋在地下，保持原样。
            seg = [3, base, 1, base, 1, base, 3, 3] if is_deck else [base, base, 1, base, 1, base, base]
            rib.add(ribbon(tr, run, lat, dz, closed=_loop_closed(tr, mask)), seg)
    return rib.build("Track_Road", "Track",
                     [mats["asphalt"], mats["paint"], mats["deck"], mats["timber_dark"]], sharp_angle=35)


def build_kerbs(tr, mats):
    """Red / white kerbs: one colour per row of faces (row length = one centreline sample)."""
    rib = Rib()
    for side in (1, -1):
        for run in runs(tr.kerb, closed=not is_open(tr)):
            if len(run) < 3:
                continue
            n = len(run)
            taper = np.minimum(1.0, np.minimum(np.arange(n), np.arange(n - 1, -1, -1)) / 4.0)
            lat = np.array([ROAD_HALF, ROAD_HALF + 0.55, ROAD_HALF + KERB_W, ROAD_HALF + KERB_W])
            dz = np.stack([0 * taper, 0.045 * taper, 0.015 * taper, -0.8 + 0 * taper], axis=1)
            lat2, dz2 = mirror(lat, dz, side)
            rib.add(ribbon(tr, run, lat2, dz2, u0=side * ROAD_HALF), stripe_mats(n - 1, 3))
    return rib.build("Track_Kerbs", "Kerbs", [mats["kerb_red"], mats["kerb_white"]], sharp_angle=50)


def build_guardrails(tr, mats, side_masks=None):
    """W-beam guardrails.  `side_masks`: optional {+1: bool[n], -1: bool[n]} restricting
    each side to the samples that carry a rail (the cliff map runs the rail on the
    mountain side only and puts a stone parapet on the sea side); default both sides."""
    mb = C.MB()
    rib = Rib()
    prof_lat = np.array([0.0, -0.08, 0.0, -0.08, 0.0, 0.04, 0.04, 0.0])
    prof_dz = np.array([0.42, 0.50, 0.60, 0.70, 0.78, 0.78, 0.42, 0.42])
    count = 0
    for side in (1, -1):
        mask = (~tr.deck) & ((tr.pit < 0.002) if side > 0 else np.ones(tr.n, dtype=bool))
        if side_masks is not None and side in side_masks:
            mask = mask & side_masks[side]
        for run in runs(mask, closed=not is_open(tr)):
            if len(run) < 2:
                continue
            base = tr.bar_off[run]
            lat = base[:, None] + prof_lat[None, :]
            dz = np.broadcast_to(prof_dz, lat.shape)
            lat2, dz2 = mirror(lat, dz, side)
            rib.add(ribbon(tr, run, lat2, dz2, closed=_loop_closed(tr, mask)), 0)
            for f in run[::2]:
                M = matrix_at(tr, f, side * (float(tr.bar_off[f]) + 0.10), -0.05)
                mb.box((0, 0, 0), (0.10, 0.07, 1.75), mat=0, matrix=M)
                count += 1
    rail = rib.build("Barrier_Guardrail", "Barriers", [mats["steel"]], sharp_angle=30)
    posts = mb.build("Barrier_Guardrail_Posts", "Barriers", [mats["steel"]])
    return rail, posts, count


def build_tire_walls(tr, mats):
    """Tyre walls on the outside of the tight corners, banded black / white by geometry."""
    rib = Rib()
    tight = np.abs(tr.kappa) > 1.0 / (70.0 / L.SCALE)      # real radius under 70 m
    for _ in range(4):
        tight = tight | np.roll(tight, 1) | np.roll(tight, -1)
    hs = np.array([0.0, 0.08, 0.15, 0.22, 0.30, 0.38, 0.45, 0.52, 0.60, 0.68, 0.75, 0.82, 0.90])
    bf = np.array([0.78, 1.0, 0.82, 0.78, 1.0, 0.82, 0.78, 1.0, 0.82, 0.78, 1.0, 0.82, 0.72])
    length = 0.0
    for sign in (1, -1):
        side = -sign                                   # outside of the turn
        mask = tight & (np.sign(tr.kappa) == sign) & ~tr.deck
        for run in runs(mask, closed=not is_open(tr)):
            if len(run) < 4:
                continue
            sub = (run[:, None] + np.array([0.0, 0.5])[None, :]).ravel()
            sub = np.append(sub, run[-1] + 1.0)
            bulge = np.append(np.tile(np.array([0.27, 0.34]), len(run)), 0.27)
            bo_ext = np.append(tr.bar_off, tr.bar_off[0] if not is_open(tr) else tr.bar_off[-1])
            base = np.interp(sub, np.arange(tr.n + 1), bo_ext)
            n = len(sub)
            lat = (base - 0.74)[:, None] + bulge[:, None] * bf[None, :]
            dz = np.broadcast_to(hs, lat.shape)
            lat = np.concatenate([lat, (base - 0.12)[:, None] + 0 * lat[:, :1]], axis=1)
            dz = np.concatenate([dz, np.full((n, 1), 0.90)], axis=1)
            lat2, dz2 = mirror(lat, dz, side)
            rib.add(ribbon(tr, sub, lat2, dz2, u0=0.0), stripe_mats(n - 1, 13, period=2))
            length += len(run) * tr.ds * L.SCALE
    ob = rib.build("Barrier_TireWall", "Barriers", [mats["tire"], mats["tire_band"]], sharp_angle=60)
    return ob, length


def build_pit_wall(tr, mats):
    rib = Rib()
    mask = (tr.pit > 0.999) & (np.abs(tr.s_rel) < 400.0)
    for run in runs(mask, closed=not is_open(tr)):
        lat = 7.6 + np.array([0.0, 0.0, 0.35, 0.35, 0.0])
        dz = np.array([-0.4, 1.0, 1.0, -0.4, -0.4])
        rib.add(ribbon(tr, run, lat, dz), 0)
    return rib.build("Barrier_PitWall", "Barriers", [mats["concrete"]], sharp_angle=30)


# street-circuit barrier cross-section (left side; mirrored for the right side): 0.6 m
# plinth sunk 0.65 m into the sidewalk + 0.6 m striped panel + steel cap, 1.04 m tall
BARRIER_PROF_LAT = np.array([-0.30, -0.30, -0.22, -0.10, -0.10, 0.10, 0.10, 0.22, 0.30, 0.30])
BARRIER_PROF_DZ = np.array([-0.65, 0.32, 0.42, 0.44, 1.04, 1.04, 0.44, 0.42, 0.32, -0.65])
# column -> material slot: 0 plinth / 1 white panel / 2 red panel / 3 steel cap
BARRIER_COL_MAT = np.array([0, 0, 0, 1, 3, 1, 0, 0, 0], dtype=np.int64)
BARRIER_STRIPE_COLS = (3, 5)


def build_race_barriers(tr, mats, mask=None, name="RaceBarrier", coll="Barriers", scale=1.0,
                        prof_lat=None, prof_dz=None, col_mat=None, stripe_cols=None,
                        stripe_every=2, closed=None, sharp_angle=30):
    """Visible race barrier swept along the samples where `mask` is true (default: every
    sample that is not `tr.deck` / `tr.elev`), standing on the collision line `tr.bar_off`.

    `mats` is the 4-slot table [plinth, white panel, red panel, cap]; the striped panel
    columns (`stripe_cols`, default the two panel side columns) alternate between slots
    1 and 2 every `stripe_every` samples.  Returns `(object, info)` with the same info
    keys the tokyo barrier builder reported (runs / length_m / height_m / plinth_w /
    top_dz_min / top_dz_max)."""
    if mask is None:
        mask = ~(tr.elev if hasattr(tr, "elev") else tr.deck)
    prof_lat = BARRIER_PROF_LAT if prof_lat is None else np.asarray(prof_lat, dtype=np.float64)
    prof_dz = BARRIER_PROF_DZ if prof_dz is None else np.asarray(prof_dz, dtype=np.float64)
    col_mat = BARRIER_COL_MAT if col_mat is None else np.asarray(col_mat, dtype=np.int64)
    stripe_cols = BARRIER_STRIPE_COLS if stripe_cols is None else tuple(stripe_cols)
    if closed is None:
        closed = not is_open(tr)
    rib = Rib()
    n_runs = 0
    n_len = 0.0
    dsf = tr.ds * scale
    for side in (1, -1):
        for run in runs(mask, closed=closed):
            if len(run) < 2:
                continue
            run = np.asarray(run, dtype=np.int64)
            nr = len(run) - 1                   # multi-run loop: never close across the gap
            mat = np.tile(col_mat, (nr, 1))
            stripe = ((np.arange(nr) // stripe_every) % 2)
            for c in stripe_cols:
                mat[:, c] = np.where(stripe == 0, 1, 2)
            base = tr.bar_off[run]
            lat = base[:, None] + prof_lat[None, :]
            dz = np.broadcast_to(prof_dz, lat.shape)
            lat2, dz2 = mirror(lat, dz, side)
            rib.add(ribbon(tr, run, lat2, dz2), mat.reshape(-1))
            n_runs += 1
            n_len += len(run) * dsf
    ob = rib.build(name, coll, mats, sharp_angle=sharp_angle)
    return ob, dict(runs=n_runs, length_m=round(float(n_len), 1),
                    height_m=round(float(prof_dz.max()), 2),
                    plinth_w=round(float(prof_lat.max() - prof_lat.min()), 2),
                    top_dz_min=float(prof_dz.min()), top_dz_max=float(prof_dz.max()))


def build_deck_structure(tr, mats):
    """Timber rails on the deck edges, piles, cross beams, stringers and edge girders.

    DECK_Z is only 1.0 m above the water, so the whole substructure is kept above z = 0.4.
    The cross beams stop at +-6.15 m and frame into a longitudinal edge girder at the deck
    edge (lat 5.98..6.20, z 0.38..0.72 abs) so no beam end pokes out past the deck as a
    floating stub: from the side the girder hides the beam ends, from below they meet its
    inner face.
    """
    rib = Rib()
    mb = C.MB()
    for side in (1, -1):
        for run in runs(tr.deck, closed=not is_open(tr)):
            if len(run) < 2:
                continue
            for (lat, dz) in [(np.array([6.02, 6.02, 6.27, 6.27, 6.02]), np.array([0.0, 0.2, 0.2, 0.0, 0.0])),
                              (np.array([6.22, 6.22, 6.32, 6.32, 6.22]), np.array([0.50, 0.60, 0.60, 0.50, 0.50])),
                              (np.array([6.22, 6.22, 6.32, 6.32, 6.22]), np.array([0.95, 1.05, 1.05, 0.95, 0.95]))]:
                lat2, dz2 = mirror(lat, dz, side)
                rib.add(ribbon(tr, run, lat2, dz2), 0)
            for f in run[::2]:
                M = matrix_at(tr, f, side * 6.27, 0.52)
                mb.box((0, 0, 0), (0.14, 0.14, 1.06), mat=0, matrix=M)
    for run in runs(tr.deck, closed=not is_open(tr)):
        if len(run) < 2:
            continue
        for sgn in (1, -1):
            # longitudinal stringers at +-4.6 (0.30 x 0.35) and the edge girder at the deck
            # edge (0.22 x 0.34, z 0.38..0.72 abs): the girder top tucks up behind the deck
            # skirt, its bottom sits below the cross beams (z 0.40..0.70)
            for (lat, dz) in [
                (np.array([4.45, 4.45, 4.75, 4.75, 4.45]), np.array([-0.55, -0.2, -0.2, -0.55, -0.55])),
                (np.array([5.98, 5.98, 6.20, 6.20, 5.98]), np.array([-0.62, -0.28, -0.28, -0.62, -0.62])),
            ]:
                lat2, dz2 = mirror(lat, dz, sgn)
                rib.add(ribbon(tr, run, lat2, dz2), 0)
        for f in run[::4]:
            fr = frame(tr, np.array([f]))
            zc = float(fr["z"][0])
            M = matrix_at(tr, f, 0.0, -0.45)
            mb.box((0, 0, 0), (0.35, 12.3, 0.30), mat=0, matrix=M)
            for sgn in (1, -1):
                p = pts(tr, np.array([f]), sgn * 4.6)[0]
                bed = float(L.terrain(p[0], p[1]))
                mb.cyl((p[0], p[1], bed - 0.8), (p[0], p[1], zc - 0.55), 0.24, 0.22, sides=8, mat=0)
    rails = rib.build("Track_Deck_Rails", "Barriers", [mats["timber"]], sharp_angle=30)
    piles = mb.build("Track_Deck_Piles", "Track", [mats["timber_dark"]])
    return rails, piles


def build_pit_lane(tr, mats):
    rib = Rib()
    for run in runs(tr.pit > 0.002, closed=not is_open(tr)):
        if len(run) < 2:
            continue
        w = 6.0 + 10.0 * tr.pit[run]
        lat = np.stack([np.full(len(run), ROAD_HALF), w - 0.22, w - 0.02, w], axis=1)
        dz = np.stack([0 * w, 0 * w, 0 * w, -0.7 + 0 * w], axis=1)
        rib.add(ribbon(tr, run, lat, dz), [0, 1, 0])
    return rib.build("Track_PitLane", "Track", [mats["asphalt"], mats["paint"]], sharp_angle=35)


def build_markings(tr, mats, grid=True):
    """Ground markings: the start/finish line, the 12 staggered grid slots and their numbers.

    All of it is anchored to `tr.i_start` (the same sample `route.json` writes as `start`,
    gate 0 and the `StartFinish` Area3D sit there) and the first grid row sits
    `layout.SPAWN_BACK_M` metres behind the line — the exact distance `route_export`
    walks back along the centreline to write the `spawn` slot.  That keeps the painted
    geometry, the car spawn and the finish-line plane on one set of numbers; `verify.py`
    checks the painted line's centroid / width against the route start sample.

    The start line is a plain white band (not a chequer): the blue/white chequer lives on
    all 13 gantry banners (start and checkpoints share one design), so a second chequer on
    the asphalt would double up the motif.  Grid slot numbers are baked font meshes in the
    same white paint, lying flat on the banked road plane, readable by the approaching
    driver.
    """
    f0 = tr.i_start
    dsf = tr.ds * L.SCALE
    paint = mats["paint"]

    # --- start/finish line: a plain white band full road width, centred on sample i_start
    band = 0.45
    uql = UVQ()
    p = pts(tr, np.array([f0 - band / 2 / dsf, f0 + band / 2 / dsf]),
            np.array([[-ROAD_HALF, ROAD_HALF]]), 0.012)
    uql.quad(p[0, 0], p[1, 0], p[1, 1], p[0, 1], mat=0)
    line = uql.build("Track_StartLine", "Track", [paint])
    if is_open(tr):
        # point-to-point route: a matching white band marks the finish sample (last one);
        # there are no grid slots on a stage route (the car starts from the start line)
        uqf = UVQ()
        # the band ends exactly on the last sample (the route cannot continue past it)
        pf = pts(tr, np.array([tr.n - 1 - band / dsf, tr.n - 1]),
                 np.array([[-ROAD_HALF, ROAD_HALF]]), 0.012)
        uqf.quad(pf[0, 0], pf[1, 0], pf[1, 1], pf[0, 1], mat=0)
        finish_line = uqf.build("Track_FinishLine", "Track", [paint])
        return [line, finish_line]
    if not grid:
        # 山路 / 无发车格的地图：只画起跑横带，不发 Track_Markings / 格号
        return [line]

    # --- grid slots: 12 staggered boxes behind the line, row 1 aligned with `spawn`
    slot0 = float(getattr(L, "SPAWN_BACK_M", 8.0))
    if slot0 <= 0.0:
        slot0 = 8.0
    uq = UVQ()
    for k in range(12):
        fs = f0 - (slot0 + 8.0 * k) / dsf
        if is_open(tr) and fs < 0.6:
            continue
        lat = 2.6 if k % 2 == 0 else -2.6
        d = 0.15
        for (a0, a1, b0, b1) in [(lat - 1.2, lat + 1.2, 0.0, d), (lat - 1.2, lat - 1.2 + d, -1.6, 0.0), (lat + 1.2 - d, lat + 1.2, -1.6, 0.0)]:
            fa = fs + b0 / dsf
            fb = fs + b1 / dsf
            p = pts(tr, np.array([fa, fb]), np.array([[a0, a1]]), 0.012)
            uq.quad(p[0, 0], p[1, 0], p[1, 1], p[0, 1], mat=0)
        # slot number, flat on the banked road plane, centred in the box
        fnum = fs - 0.8 / dsf
        fr = frame(tr, np.array([fnum]))
        pn = pts(tr, np.array([fnum]), np.array([lat]), 0.012)[0]
        tx, ty = float(fr["tx"][0]), float(fr["ty"][0])
        nx, ny = float(fr["nx"][0]), float(fr["ny"][0])
        bn = float(fr["bank"][0])
        zb = Vector((nx * math.sin(bn), ny * math.sin(bn), math.cos(bn))).normalized()
        yb = Vector((tx, ty, 0.0)).normalized()
        xb = yb.cross(zb)
        Mn = Matrix(((xb.x, yb.x, zb.x, float(pn[0])),
                     (xb.y, yb.y, zb.y, float(pn[1])),
                     (xb.z, yb.z, zb.z, float(pn[2])),
                     (0.0, 0.0, 0.0, 1.0)))
        _text("Track_SlotNum_%02d" % (k + 1), "%02d" % (k + 1), Mn, 0.80, paint, coll_name="Track")
    grid = uq.build("Track_Markings", "Track", [paint])
    _flush_texts()
    return [line, grid]


# --------------------------------------------------------------------------
# Signage
# --------------------------------------------------------------------------
_TEXT_JOBS = []


def _text(name, body, M, size, mat, coll_name="Signage"):
    """Queue a text label; converted to a mesh in _flush_texts (glTF cannot carry font objects)."""
    _TEXT_JOBS.append((name, body, M, size, mat, coll_name))
    return name


def _flush_texts():
    """One depsgraph pass for every queued label, then font curve -> mesh."""
    tmp = []
    for (name, body, M, size, mat, coll_name) in _TEXT_JOBS:
        cu = bpy.data.curves.new(name + "_src", "FONT")
        cu.body = body
        cu.align_x = "CENTER"
        cu.align_y = "CENTER"
        cu.size = size
        cu.extrude = 0.0
        cu.resolution_u = 4
        ob = bpy.data.objects.new(name + "_src", cu)
        C.link(ob, coll_name)
        tmp.append((name, ob, cu, M, mat, coll_name))
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    made = []
    for (name, ob, cu, M, mat, coll_name) in tmp:
        me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
        me.name = name
        me.materials.clear()
        me.materials.append(mat)
        new = bpy.data.objects.new(name, me)
        new.matrix_world = M
        C.link(new, coll_name)
        made.append(new)
    for (name, ob, cu, M, mat, coll_name) in tmp:
        bpy.data.objects.remove(ob)
        bpy.data.curves.remove(cu)
    _TEXT_JOBS.clear()
    return made


def _facing_matrix(tr, f, lat, dz):
    """Text/board frame: local X = driver's left->right, Y = up, Z = towards the approaching driver."""
    fr = frame(tr, np.array([f]))
    p = pts(tr, np.array([f]), lat, dz)[0]
    nx, ny, tx, ty = fr["nx"][0], fr["ny"][0], fr["tx"][0], fr["ty"][0]
    return Matrix(((-nx, 0.0, -tx, p[0]), (-ny, 0.0, -ty, p[1]), (0.0, 1.0, 0.0, p[2]), (0.0, 0.0, 0.0, 1.0)))


def build_gantry(tr, f, label, mats, start=False):
    mb = C.MB()
    fi = idx(tr, f)
    deck = bool(tr.deck[fi])
    # On the deck the truss legs stand on the timber deck itself, inside the edge fence:
    # the 0.5 m leg cluster spans half +- 0.295, so half = 5.70 puts the outer tube at
    # 5.995 (clear of the fence's inner face at 6.02) and the whole cluster on the 12 m
    # deck.  Legs stop on the deck surface (z = 0) instead of being buried to -0.6.
    half = 5.70 if deck else float(tr.bar_off[fi]) + 0.9
    leg_z0 = 0.0 if deck else -0.6
    M = matrix_at(tr, f, 0.0, 0.0)
    top, bot = 7.1, 6.3
    r = 0.045
    for sgn in (1, -1):
        y = sgn * half
        if deck:
            mb.box((0.0, y, 0.045), (0.60, 0.60, 0.08), mat=0, matrix=M)  # base plate on the planks
        for dx in (-0.25, 0.25):
            for dy in (-0.25, 0.25):
                mb.cyl((dx, y + dy, leg_z0), (dx, y + dy, top), r, sides=6, mat=0, matrix=M, caps=False)
        for z in np.arange(0.0, top, 1.0):
            c = [(-0.25, y - 0.25), (0.25, y - 0.25), (0.25, y + 0.25), (-0.25, y + 0.25)]
            for a in range(4):
                p0 = c[a]
                p1 = c[(a + 1) % 4]
                mb.cyl((p0[0], p0[1], z), (p1[0], p1[1], z), r * 0.7, sides=5, mat=0, matrix=M, caps=False)
                if z + 1.0 <= top:
                    mb.cyl((p0[0], p0[1], z), (p1[0], p1[1], z + 1.0), r * 0.6, sides=5, mat=0, matrix=M, caps=False)
    ys = np.linspace(-half, half, int(2 * half / 1.0) + 1)
    for dx in (-0.25, 0.25):
        for z in (bot, top):
            mb.cyl((dx, -half, z), (dx, half, z), r, sides=6, mat=0, matrix=M, caps=False)
    for a, y in enumerate(ys):
        mb.cyl((-0.25, y, bot), (-0.25, y, top), r * 0.7, sides=5, mat=0, matrix=M, caps=False)
        mb.cyl((0.25, y, bot), (0.25, y, top), r * 0.7, sides=5, mat=0, matrix=M, caps=False)
        mb.cyl((-0.25, y, bot), (0.25, y, bot), r * 0.7, sides=5, mat=0, matrix=M, caps=False)
        mb.cyl((-0.25, y, top), (0.25, y, top), r * 0.7, sides=5, mat=0, matrix=M, caps=False)
        if a + 1 < len(ys):
            mb.cyl((-0.25, y, bot), (-0.25, ys[a + 1], top), r * 0.6, sides=5, mat=0, matrix=M, caps=False)
            mb.cyl((0.25, y, top), (0.25, ys[a + 1], bot), r * 0.6, sides=5, mat=0, matrix=M, caps=False)
    name = "Sign_Gantry_" + label
    ob = mb.build(name, "Signage", [mats["steel"]])
    # banner: front faces the approaching driver (local -X), back is plain grey.
    # No text on the banner.  The chequer grid *is* the banner: square 0.55 m cells,
    # 2 rows filling the 1.10 m height exactly, `cols` columns -> 11.0 m wide on atoll,
    # flush to every edge (no trim / margins — the pattern touches the border).
    # Start/finish and checkpoints share the same blue & white chequer — the countdown
    # light panel on the truss is what tells the start gantry apart.
    # The sheet is subdivided (4x4 sub-quads per cell, 0.1375 m) and the back face is
    # gridded too, so the Godot cloth shader (scripts/game/banner.gdshader) bends it
    # like fabric instead of wobbling a coarse card — the hem wave and the flutter on
    # the free bottom edge stay smooth up close.
    uq = UVQ()
    z1 = 6.15
    rows = 2
    cell = 0.55                                     # square cells
    bh = rows * cell                                # 1.10 m: two rows fill the height exactly
    z0 = z1 - bh
    x = -0.28
    cols = max(2, int(min(2 * half - 1.4, 11.5) / cell + 1e-6))
    bw = cols * cell                                # 11.0 m on atoll — the grid IS the banner
    sub = 4
    nx, ny = cols * sub, rows * sub
    ban_mats = [mats["banner_white"], mats["banner_cp"], mats["banner_back"]]
    for j in range(ny):
        za, zb = z0 + j * bh / ny, z0 + (j + 1) * bh / ny
        for i in range(nx):
            ya, yb = -bw / 2 + i * bw / nx, -bw / 2 + (i + 1) * bw / nx
            ck = ((i // sub) + (j // sub)) % 2
            uq.quad((x, yb, za), (x, ya, za), (x, ya, zb), (x, yb, zb), mat=ck)
    xb = x + 0.02                                   # back face 2 cm behind (thin cloth, not a slab)
    for j in range(ny):
        za, zb = z0 + j * bh / ny, z0 + (j + 1) * bh / ny
        for i in range(nx):
            ya, yb = -bw / 2 + i * bw / nx, -bw / 2 + (i + 1) * bw / nx
            uq.quad((xb, ya, za), (xb, yb, za), (xb, yb, zb), (xb, ya, zb), mat=2)
    ban = uq.build(name + "_Banner", "Signage", ban_mats)
    ban.matrix_world = M
    if start:
        # Countdown light panel on the start/finish gantry: 5 round lenses on a black
        # housing bolted to the front face of the truss beam — *above* the banner and
        # centred on the road, the way real start gantries carry their light panel —
        # facing the approaching driver (local -X, the same side as the banner).  Each
        # lens is its own object so Godot can light them one by one by node name
        # (`Sign_StartLight_01..05`, see scripts/game/start_lights.gd); the placeholder
        # material is flat dark red — the glow is applied on the Godot side.
        n_lamps = 5
        lamp_gap = 0.62
        lens_r = 0.20
        lz = 0.5 * (bot + top)                           # light centre = truss beam centre (6.70 m)
        lw = (n_lamps - 1) * lamp_gap + 2 * (lens_r + 0.26)
        lh = 0.68                                        # housing height (beam is 0.8 m tall)
        hx = -0.21                                       # housing centre: front face at -0.36, 8 cm proud of the banner (-0.28)
        hb = C.MB()
        hb.box((hx, 0.0, lz), (0.30, lw, lh), mat=0, matrix=M)
        hb.build("Sign_StartLight_Housing", "Signage", [mats["board_black"]])
        for i in range(n_lamps):
            y = (i - (n_lamps - 1) / 2.0) * lamp_gap
            lb = C.MB()
            lb.cyl((hx - 0.165, y, lz), (hx - 0.13, y, lz), lens_r, sides=20, mat=0, matrix=M, caps=True)
            lb.build("Sign_StartLight_%02d" % (i + 1), "Signage", [mats["start_light"]])
        # the panel stays inside the beam height (clear of the banner top) and well inside the banner width
        assert z1 < lz - lh / 2 and lz + lh / 2 < top, \
            "light panel (z %.2f..%.2f) must sit between banner top (%.2f) and beam top (%.2f)" % (lz - lh / 2, lz + lh / 2, z1, top)
        assert lw < bw - 0.4, "start light bar (%.2f m) wider than the banner (%.2f m)" % (lw, bw)
    # hanging hardware: 9 steel straps from the banner's top edge up into the truss beam
    # — the sheet reads as hung cloth instead of floating in front of the truss
    # (no bottom batten: a grey bar under the chequer read as a stray plank)
    hg = C.MB()
    for hy in np.linspace(-bw / 2 + 0.35, bw / 2 - 0.35, 9):
        hg.box((-0.29, float(hy), 6.225), (0.05, 0.09, 0.19), mat=0, matrix=M)
    hg.build(name + "_Hang", "Signage", [mats["steel"]])
    return ob, ban


def corner_list(tr, thr=None):
    """Corners tighter than `thr` (real-metre radius, default 100 m) as (entry, exit, sign, min radius)."""
    thr = 1.0 / (100.0 / L.SCALE) if thr is None else thr
    tight = np.abs(tr.kappa) > thr
    out = []
    for run in runs(tight, closed=not is_open(tr)):
        if len(run) < 6:
            continue
        mid = run[len(run) // 2]
        out.append((run[0], run[-1], float(np.sign(tr.kappa[mid])), float(1.0 / max(np.abs(tr.kappa[run]).max(), 1e-6))))
    return out


def checkpoint_positions(tr, count=None):
    """Evenly spaced checkpoints, nudged to the straightest nearby spot (never inside the pit lane)."""
    count = CHECKPOINT_COUNT if count is None else count
    out = []
    kmax = 1.0 / (250.0 / L.SCALE)
    for k in range(1, count + 1):
        target = k * tr.n / (count + 1.0)
        if is_open(tr):
            cand = np.clip(np.arange(int(target) - 30, int(target) + 31), 0, tr.n - 1)
            fallback = int(min(max(round(target), 0), tr.n - 1))
        else:
            cand = np.arange(int(target) - 30, int(target) + 31) % tr.n
            fallback = int(round(target)) % tr.n
        ok = (np.abs(tr.kappa[cand]) < kmax) & (tr.pit[cand] < 0.3)
        j = int(cand[ok][np.argmin(np.abs(cand[ok] - target))]) if ok.any() else fallback
        out.append(float(j))
    return out


def _chevron(uq, M, x0, yc, h, w, t, direction):
    """Two quads forming a '>' / '<' chevron on an arrow board (board frame, +Z towards the driver)."""
    p = [(x0, yc + h), (x0 + t, yc + h), (x0 + t + w, yc), (x0 + w, yc), (x0 + t, yc - h), (x0, yc - h)]
    if direction < 0:
        p = [(-px, py) for (px, py) in p]
    for idx in ((0, 3, 2, 1), (3, 5, 4, 2)):
        q = [p[i] for i in idx]
        area = sum(q[i][0] * q[(i + 1) % 4][1] - q[(i + 1) % 4][0] * q[i][1] for i in range(4))
        if area < 0:
            q = q[::-1]
        uq.quad(*[M @ Vector((px, py, 0.02)) for (px, py) in q], mat=1)


def build_signage(tr, mats):
    info = {"gantries": [], "distance_boards": 0, "arrow_boards": 0, "corners": []}
    cps = [("START_FINISH", float(tr.i_start), True)]
    for k, f in enumerate(checkpoint_positions(tr)):
        cps.append(("CHECKPOINT_%02d" % (k + 1), f, False))
    if is_open(tr):
        # point-to-point route: the FINISH banner stands just before the last sample
        cps.append(("FINISH", float(tr.n - 1) - 8.0 / (tr.ds * L.SCALE), False))
    for label, f, start in cps:
        build_gantry(tr, f, label, mats, start=start)
        info["gantries"].append(label)
        if start:
            info["start_lights"] = 5
    mb = C.MB()
    uq = UVQ()
    dsf = tr.ds * L.SCALE
    for (a, b, sign, rmin) in corner_list(tr):
        side = -sign                                   # outside of the turn
        info["corners"].append(dict(entry=float(a * dsf), exit=float(b * dsf), direction="L" if sign > 0 else "R",
                                    min_radius=rmin * L.SCALE))
        deck = bool(tr.deck[a])
        for dist in (150, 100, 50):
            f = a - dist / dsf
            if is_open(tr) and f < 0.5:
                continue
            fi = idx(tr, f)
            if tr.deck[fi] or tr.pit[fi] > 0.3:
                continue
            lat = side * (float(tr.bar_off[fi]) + 1.3)
            M = _facing_matrix(tr, f, lat, 0.0)
            # _facing_matrix 的局部系是 Y 朝上（不是 Blender 的 Z 朝上）：白板挂在立柱之间
            # 1.35 m 高处、z 与立柱齐平（-0.025..+0.025），文字在 z=+0.03 贴着板面
            mb.box((0, 1.35, 0.0), (1.5, 0.95, 0.05), mat=0, matrix=M)
            for dx in (-0.6, 0.6):
                mb.box((dx, 0.75, -0.05), (0.07, 2.3, 0.07), mat=1, matrix=M)
            _text("Sign_Dist_%d_%d" % (int(a * dsf), dist), str(dist),
                  M @ Matrix.Translation((0.0, 1.35, 0.03)), 0.62, mats["text_dark"])
            info["distance_boards"] += 1
        f = a + 3.0
        while f < b - 2:
            fi = idx(tr, f)
            if not tr.deck[fi]:
                # 牌宽 1.9 m / 立柱在 ±0.8 m：中心要退到 bar_off + 1.25，内侧立柱（+0.45）
                # 与牌面内缘（+0.30）才都在护栏带（bar_off -0.08..+0.15）外
                lat = side * (float(tr.bar_off[fi]) + 1.25)
                M = _facing_matrix(tr, f, lat, 0.0)
                w, h = 1.9, 0.75
                uq.quad(*[M @ Vector(c) for c in ((-w / 2, 1.0, 0.0), (w / 2, 1.0, 0.0), (w / 2, 1.0 + h, 0.0), (-w / 2, 1.0 + h, 0.0))],
                        mat=0)
                # sign > 0 = left-hander: the arrow must point to the driver's left (-X of the board)
                for x0 in (-0.62, 0.05):
                    _chevron(uq, M, x0, 1.0 + h / 2, 0.28, 0.42, 0.28, -1 if sign > 0 else 1)
                for dx in (-0.8, 0.8):
                    mb.box((dx, 0.75, -0.04), (0.07, 2.0, 0.07), mat=1, matrix=M)
                info["arrow_boards"] += 1
            f += 7.0
    mb.build("Sign_Board_Frames", "Signage", [mats["banner_white"], mats["steel"]])
    uq.build("Sign_Arrow_Boards", "Signage", [mats["board_black"], mats["arrow_yellow"]])
    _flush_texts()
    return info


def build_collision(tr):
    objs = []
    n = tr.n
    f = np.arange(n, dtype=float)
    P, F, _ = ribbon(tr, f, np.array([-ROAD_HALF, ROAD_HALF]), 0.0, closed=not is_open(tr))
    objs.append(C.make_mesh("COL_Road", P, F, "Track", smooth=False))
    rib = Rib()
    for side in (1, -1):
        bo = tr.bar_off
        lat = np.stack([np.full(n, ROAD_HALF), bo], axis=1)
        # dz is relative to the banked road plane, so this matches the graded sand on both sides
        dz = np.stack([np.full(n, -0.05), np.full(n, -0.10)], axis=1)
        lat2, dz2 = mirror(lat, dz, side)
        rib.add(ribbon(tr, f, lat2, dz2, closed=not is_open(tr)), 0)
    objs.append(rib.build("COL_Shoulder", "Kerbs", None, smooth=False))
    rib = Rib()
    for side in (1, -1):
        bo = tr.bar_off
        lat = np.stack([bo, bo], axis=1)
        dz = np.stack([np.full(n, -0.3), np.full(n, 1.2)], axis=1)
        lat2, dz2 = mirror(lat, dz, side)
        rib.add(ribbon(tr, f, lat2, dz2, closed=not is_open(tr)), 0)
    objs.append(rib.build("COL_Barrier", "Barriers", None, smooth=False))
    for ob in objs:
        ob.hide_render = True
        ob.display_type = "WIRE"
        ob["collision"] = True
    return objs


def build_centerline(tr):
    cu = bpy.data.curves.new("Track_Centerline", "CURVE")
    cu.dimensions = "3D"
    sp = cu.splines.new("POLY")
    sp.points.add(tr.n - 1)
    co = np.stack([tr.x * L.SCALE, tr.y * L.SCALE, tr.z, np.ones(tr.n)], axis=1)
    sp.points.foreach_set("co", co.ravel())
    sp.use_cyclic_u = not is_open(tr)
    ob = bpy.data.objects.new("Track_Centerline", cu)
    ob["length_m"] = tr.L_design * L.SCALE
    ob["road_width_m"] = 2 * ROAD_HALF
    C.link(ob, "Track")
    return ob


def build_pit_building(tr, mats):
    """Pit garage block on the pit side of the main straight (L.PIT_SIDE = +1 -> left / north).

    Local frame: +X along the pit lane (80 m), -Y faces the pit lane (front), +Z up.
    The shell is a long concrete wall with ten roller shutters, a glazed clerestory band and
    a flat metal roof; all the relief (pilasters, belt course, shutter canopy, curtain-wall
    mullions, door frames / roller boxes / number plates, roof parapet + standing seams +
    plant, downpipes, side service doors and louvres) is extra solids so it survives the
    flat-material glTF export.  The lived-in props (tyre stacks, tool chests, gas bottles,
    roof AC units, timing tower + screens, flag poles) are separate objects built by
    `build_pit_details()` in the same local frame.
    """
    mb = C.MB()
    f = tr.i_start + 50.0 / (tr.ds * L.SCALE)
    M = matrix_at(tr, f, 22.0, 0.0)
    WALL, GLASS, ROOF, DOOR, TRIM, SIGN = range(6)
    # label frame: plane XY -> local XZ, facing local -Y (the pit lane), +Z up, reads left->right
    R_front = Matrix(((1.0, 0.0, 0.0, 0.0), (0.0, 0.0, -1.0, 0.0), (0.0, 1.0, 0.0, 0.0), (0.0, 0.0, 0.0, 1.0)))

    # --- shell --------------------------------------------------------------- wall y -4.5..4.5, z -0.15..3.75
    mb.box((0, 0, 1.8), (80.0, 9.0, 3.9), mat=WALL, matrix=M)
    mb.box((0, 0, 4.7), (79.0, 8.6, 1.9), mat=GLASS, matrix=M)          # glazed band: z 3.75..5.65
    mb.box((0, -0.6, 5.8), (83.0, 11.5, 0.3), mat=ROOF, matrix=M)       # roof slab: z 5.65..5.95
    for k in range(10):
        x = -36.0 + k * 8.0
        mb.box((x, -4.53, 1.45), (5.6, 0.08, 3.1), mat=DOOR, matrix=M)  # shutter panel: z -0.1..3.0

    # --- pilasters between the shutters + corner posts -----------------------
    pier_x = [-32.0 + 8.0 * k for k in range(9)]
    for x in pier_x:
        mb.box((x, -4.68, 1.8), (0.95, 0.38, 3.9), mat=WALL, matrix=M)
        mb.box((x, -4.72, 0.15), (1.15, 0.46, 0.5), mat=WALL, matrix=M)
    for sgn in (-1.0, 1.0):
        mb.box((sgn * 40.0, -4.66, 1.8), (0.6, 0.48, 3.9), mat=WALL, matrix=M)
        mb.box((sgn * 40.0, -4.72, 0.15), (0.78, 0.58, 0.5), mat=WALL, matrix=M)

    # --- belt course at the top of the wall (z 3.64..3.86) -------------------
    mb.box((0, 0, 3.75), (80.8, 9.4, 0.22), mat=TRIM, matrix=M)

    # --- continuous canopy over the shutters (y -5.9..-4.4, z 3.48..3.62) ----
    mb.box((0, -5.15, 3.55), (81.6, 1.5, 0.14), mat=TRIM, matrix=M)
    mb.box((0, -5.86, 3.55), (81.8, 0.12, 0.30), mat=TRIM, matrix=M)
    for sgn in (-1.0, 1.0):
        mb.box((sgn * 40.85, -5.15, 3.55), (0.12, 1.5, 0.30), mat=TRIM, matrix=M)
    for x in pier_x + [-40.0, 40.0]:
        mb.cyl((x, -5.78, 3.46), (x, -4.86, 2.80), 0.055, sides=6, mat=TRIM, matrix=M, caps=False)
        mb.box((x, -4.84, 3.42), (0.16, 0.44, 0.16), mat=TRIM, matrix=M)
        mb.box((x, -4.84, 2.82), (0.22, 0.16, 0.26), mat=TRIM, matrix=M)
    mb.box((0, -5.93, 3.55), (7.0, 0.06, 0.46), mat=SIGN, matrix=M)
    _text("Pit_Name_Text", "PIT BUILDING", M @ Matrix.Translation((0.0, -5.965, 3.55)) @ R_front,
          0.26, mats["text_light"], coll_name="Props")

    # --- glazed band: end posts, mullions on the bay axes, transoms ----------
    for sgn in (-1.0, 1.0):
        mb.box((sgn * 39.5, -4.34, 4.7), (0.34, 0.30, 1.9), mat=TRIM, matrix=M)
    for k in range(19):
        mb.box((-36.0 + 4.0 * k, -4.34, 4.7), (0.18, 0.26, 1.9), mat=TRIM, matrix=M)
    mb.box((0, -4.34, 3.94), (79.0, 0.22, 0.14), mat=TRIM, matrix=M)
    mb.box((0, -4.34, 5.53), (79.0, 0.22, 0.22), mat=TRIM, matrix=M)

    # --- shutter doors: jambs, roller box, threshold, number plate -----------
    for k in range(10):
        x = -36.0 + k * 8.0
        for sgn in (-1.0, 1.0):
            mb.box((x + sgn * 2.91, -4.62, 1.55), (0.22, 0.26, 3.4), mat=TRIM, matrix=M)
        mb.box((x, -4.64, 3.22), (6.04, 0.42, 0.46), mat=TRIM, matrix=M)
        mb.box((x, -4.56, 0.0), (5.6, 0.24, 0.07), mat=TRIM, matrix=M)
        mb.box((x, -4.86, 3.22), (0.86, 0.05, 0.36), mat=SIGN, matrix=M)
        _text("Pit_Door_Num_%02d" % (k + 1), "%02d" % (k + 1),
              M @ Matrix.Translation((x, -4.895, 3.22)) @ R_front, 0.24, mats["text_light"], coll_name="Props")

    # --- roof: eave fascia, parapet + coping, standing seams, plant ----------
    mb.box((0, -0.6, 5.74), (83.4, 11.9, 0.26), mat=TRIM, matrix=M)
    mb.box((0, -6.0, 6.18), (82.26, 0.26, 0.5), mat=WALL, matrix=M)
    mb.box((0, 4.8, 6.18), (82.26, 0.26, 0.5), mat=WALL, matrix=M)
    mb.box((0, -6.0, 6.46), (82.5, 0.34, 0.12), mat=TRIM, matrix=M)
    mb.box((0, 4.8, 6.46), (82.5, 0.34, 0.12), mat=TRIM, matrix=M)
    for sgn in (-1.0, 1.0):
        mb.box((sgn * 41.0, -0.6, 6.18), (0.26, 11.06, 0.5), mat=WALL, matrix=M)
        mb.box((sgn * 41.0, -0.6, 6.46), (0.34, 11.14, 0.12), mat=TRIM, matrix=M)
    for k in range(51):
        mb.box((-40.0 + 1.6 * k, -0.6, 5.98), (0.09, 9.8, 0.07), mat=ROOF, matrix=M)
    for x in (-24.0, 0.0, 24.0):
        mb.box((x, 1.5, 6.33), (2.8, 1.9, 0.8), mat=TRIM, matrix=M)
        mb.cyl((x - 0.55, 1.5, 6.72), (x - 0.55, 1.5, 6.82), 0.5, sides=10, mat=ROOF, matrix=M)
        for dz in (-0.22, 0.0, 0.22):
            mb.box((x, 0.545, 6.33 + dz), (1.9, 0.07, 0.1), mat=ROOF, matrix=M)
    for x in (-34.0, -18.0, -10.0, 10.0, 18.0, 34.0):
        mb.cyl((x, -1.5, 5.93), (x, -1.5, 6.35), 0.08, sides=6, mat=TRIM, matrix=M, caps=False)
        mb.cyl((x, -1.5, 6.35), (x, -1.5, 6.42), 0.17, sides=8, mat=TRIM, matrix=M)

    # --- downpipes on alternate piers ----------------------------------------
    for x in (-32.0, -16.0, 0.0, 16.0, 32.0):
        mb.cyl((x, -4.95, 0.02), (x, -4.95, 3.48), 0.09, sides=6, mat=TRIM, matrix=M, caps=False)
        mb.box((x, -4.95, 3.34), (0.32, 0.28, 0.36), mat=TRIM, matrix=M)
        for z in (1.0, 2.3):
            mb.box((x, -4.95, z), (0.26, 0.24, 0.09), mat=TRIM, matrix=M)

    # --- end walls: service door + louvre ------------------------------------
    for sgn in (-1.0, 1.0):
        x = sgn * 40.0
        mb.box((x, 1.2, 1.05), (0.12, 0.95, 2.1), mat=DOOR, matrix=M)
        for sy in (-0.525, 0.525):
            mb.box((x + sgn * 0.03, 1.2 + sy, 1.05), (0.2, 0.1, 2.24), mat=TRIM, matrix=M)
        mb.box((x + sgn * 0.03, 1.2, 2.19), (0.2, 1.15, 0.12), mat=TRIM, matrix=M)
        mb.box((x + sgn * 0.08, 0.86, 1.14), (0.06, 0.08, 0.14), mat=TRIM, matrix=M)
        mb.box((x, -1.5, 2.52), (0.1, 2.0, 1.05), mat=DOOR, matrix=M)
        for sz in (-0.555, 0.555):
            mb.box((x + sgn * 0.03, -1.5, 2.52 + sz), (0.16, 2.16, 0.1), mat=TRIM, matrix=M)
        for sy in (-1.03, 1.03):
            mb.box((x + sgn * 0.03, -1.5 + sy, 2.52), (0.16, 0.1, 1.21), mat=TRIM, matrix=M)

    _flush_texts()
    building = mb.build("Pit_Building", "Props",
                        [mats["wall"], mats["glass"], mats["roof"], mats["door"], mats["trim"], mats["banner_cp"]])
    build_pit_details(M, mats)
    return building


def _banner_ribbon(mb, M, x0, y0, z0, z1, width, wobble, thick, mat_a, mat_b):
    """Vertical hanging banner with a gentle wave across its width.

    Built as a thin double-sided ribbon (front / back / bottom hem / two side edges) so
    the columns alternate colours without slits between them; `wobble` is one y offset per
    column boundary (n_strips + 1 values), `thick` the cloth thickness.
    """
    n = len(wobble) - 1
    xs = [x0 + width * j / n for j in range(n + 1)]
    ys = [y0 + wobble[j] for j in range(n + 1)]
    h = thick * 0.5
    for j in range(n):
        xa, xb = xs[j], xs[j + 1]
        m = mat_a if j % 2 == 0 else mat_b
        yaf, ybf = ys[j] - h, ys[j + 1] - h
        mb.add([(xa, yaf, z0), (xb, ybf, z0), (xb, ybf, z1), (xa, yaf, z1)],
               [(0, 1, 2, 3)], mat=m, matrix=M)
        yab, ybb = ys[j] + h, ys[j + 1] + h
        mb.add([(xa, yab, z1), (xb, ybb, z1), (xb, ybb, z0), (xa, yab, z0)],
               [(0, 1, 2, 3)], mat=m, matrix=M)
        mb.add([(xa, yaf, z0), (xa, yab, z0), (xb, ybb, z0), (xb, ybf, z0)],
               [(0, 1, 2, 3)], mat=m, matrix=M)
    m_end = mat_a if (n - 1) % 2 == 0 else mat_b
    mb.add([(xs[0], ys[0] - h, z0), (xs[0], ys[0] + h, z0),
            (xs[0], ys[0] + h, z1), (xs[0], ys[0] - h, z1)], [(0, 1, 2, 3)], mat=m_end, matrix=M)
    mb.add([(xs[-1], ys[-1] - h, z0), (xs[-1], ys[-1] + h, z0),
            (xs[-1], ys[-1] + h, z1), (xs[-1], ys[-1] - h, z1)], [(0, 1, 2, 3)], mat=m_end, matrix=M)


def build_pit_details(M, mats):
    """Lived-in details for the pit block, in the same local frame `M` as build_pit_building
    (+X along the pit lane, -Y faces the pit lane, +Z up).

    Separate objects so each can be checked / retextured on its own:
      - Pit_TireStacks      10 tyre piles beside the shutters (alternating sides)
      - Pit_GarageClutter   10 tool chests + 20 gas bottles at the doors (opposite side)
      - Pit_RoofUnits       6 AC condensers on the rear of the roof
      - Pit_TimingTower     timing tower on the roof front edge (mast, beacon, screen bezels)
      - Pit_TimingScreen_01/02  two glass screens (runtime laps / best-lap hook-up later)
      - Pit_Flags           4 flag poles on the front parapet with long vertical banners
    """
    out = {}

    # --- tyre stacks beside the shutters (alternate sides of each door) ------
    mb = C.MB()
    for k in range(10):
        x = -36.0 + k * 8.0 + (3.55 if k % 2 == 0 else -3.55)
        y = -5.35 + (0.04 if k % 2 else -0.03)
        z = 0.0
        for j in range(3 + k % 3):                      # 3 / 4 / 5 tyres
            r = 0.37 if (j + k) % 2 == 0 else 0.345
            p = Vector((x + (0.03 if (j + 2 * k) % 3 == 0 else -0.025),
                        y + (0.025 if (j + k) % 2 else -0.02), z))
            mb.cyl(p, p + Vector((0, 0, 0.105)), r - 0.035, r, sides=9, mat=0, matrix=M)
            mb.cyl(p + Vector((0, 0, 0.105)), p + Vector((0, 0, 0.22)), r, r - 0.035,
                   sides=9, mat=0, matrix=M)
            z += 0.24
    out["Pit_TireStacks"] = mb.build("Pit_TireStacks", "Props", [mats["tire"]])

    # --- garage clutter: tool chest + gas bottles ----------------------------
    mb = C.MB()
    for k in range(10):
        door = -36.0 + k * 8.0
        sx = -1.0 if k % 2 == 0 else 1.0                # opposite side to the tyre stack
        x = door + sx * 3.25
        mb.box((x, -5.22, 0.36), (0.85, 0.55, 0.72), mat=0, matrix=M)          # chest body
        mb.box((x, -5.22, 0.77), (0.90, 0.60, 0.10), mat=1, matrix=M)          # red lid
        for z in (0.23, 0.47):
            mb.box((x, -5.505, z), (0.55, 0.035, 0.05), mat=1, matrix=M)       # drawer pulls
        for yb in (-5.30, -5.64):
            bx = door + sx * 2.42
            mb.cyl((bx, yb, 0.0), (bx, yb, 0.95), 0.13, sides=8, mat=1, matrix=M)
            mb.cyl((bx, yb, 0.95), (bx, yb, 1.09), 0.055, sides=6, mat=0, matrix=M)
    out["Pit_GarageClutter"] = mb.build("Pit_GarageClutter", "Props",
                                        [mats["trim"], mats["kerb_red"]])

    # --- roof AC condensers ---------------------------------------------------
    mb = C.MB()
    for x in (-30.0, -18.0, -6.0, 6.0, 18.0, 30.0):
        mb.box((x, 3.3, 6.30), (1.6, 1.05, 0.70), mat=0, matrix=M)             # casing
        mb.cyl((x, 3.3, 6.66), (x, 3.3, 6.79), 0.44, sides=12, mat=1, caps=False, matrix=M)
        mb.cyl((x, 3.3, 6.66), (x, 3.3, 6.72), 0.36, sides=10, mat=0, matrix=M)  # fan hub
        for i in range(5):
            mb.box((x, 2.757, 6.08 + 0.12 * i), (1.15, 0.05, 0.07), mat=1, matrix=M)
    out["Pit_RoofUnits"] = mb.build("Pit_RoofUnits", "Props", [mats["trim"], mats["roof"]])

    # --- timing tower on the roof front edge ----------------------------------
    mb = C.MB()
    mb.box((0.0, -2.8, 8.0), (3.2, 1.4, 4.1), mat=0, matrix=M)                 # shaft
    mb.box((0.0, -2.8, 6.10), (3.5, 1.7, 0.30), mat=1, matrix=M)               # plinth
    mb.box((0.0, -2.8, 10.16), (3.45, 1.65, 0.22), mat=1, matrix=M)            # coping
    for sgn in (-1.0, 1.0):
        mb.box((sgn * 1.51, -3.52, 8.0), (0.18, 0.08, 4.1), mat=1, matrix=M)   # front pilasters
        mb.box((sgn * 0.85, -3.51, 8.6), (1.48, 0.06, 1.04), mat=1, matrix=M)  # screen bezels
    mb.box((0.0, -3.53, 7.80), (3.3, 0.10, 0.16), mat=1, matrix=M)             # belt under screens
    mb.box((0.0, -3.53, 9.55), (2.6, 0.08, 0.30), mat=2, matrix=M)             # red header band
    mb.cyl((-1.2, -2.35, 10.27), (-1.2, -2.35, 11.50), 0.05, sides=6, mat=1,
           caps=False, matrix=M)
    mb.cyl((-1.2, -2.35, 11.50), (-1.2, -2.35, 11.66), 0.11, sides=8, mat=2, matrix=M)
    mb.box((-1.2, -2.35, 10.95), (0.70, 0.05, 0.05), mat=1, matrix=M)          # cross arm
    out["Pit_TimingTower"] = mb.build("Pit_TimingTower", "Props",
                                      [mats["wall"], mats["trim"], mats["kerb_red"]])

    # --- two screens in front of the tower (runtime lap readouts later) -------
    for i, sx in enumerate((-0.85, 0.85)):
        mb = C.MB()
        mb.box((sx, -3.59, 8.6), (1.36, 0.10, 0.92), mat=0, matrix=M)
        name = "Pit_TimingScreen_%02d" % (i + 1)
        out[name] = mb.build(name, "Props", [mats["glass"]])

    # --- flag poles on the roof front parapet ---------------------------------
    mb = C.MB()
    for x in (-36.0, -20.0, 20.0, 36.0):
        mb.cyl((x, -5.95, 6.42), (x, -5.95, 9.55), 0.06, sides=6, mat=2, matrix=M)
        mb.cyl((x, -5.95, 9.55), (x, -5.95, 9.68), 0.10, sides=8, mat=2, matrix=M)
        mb.box((x + 0.42, -5.95, 9.45), (0.74, 0.05, 0.05), mat=2, matrix=M)   # arm
        _banner_ribbon(mb, M, x + 0.16, -5.95, 7.575, 9.425, 0.55,
                       (0.0, 0.06, 0.085, 0.045, 0.01), 0.02, 0, 1)
    out["Pit_Flags"] = mb.build("Pit_Flags", "Props",
                                [mats["banner_cp"], mats["banner_white"], mats["trim"]])
    return out


def build_track():
    tr = L.track()
    assert L.PIT_SIDE == 1, "pit lane geometry is authored for the left side of the main straight"
    M = build_materials()
    out = {}
    out["road"] = build_road(tr, M)
    out["kerbs"] = build_kerbs(tr, M)
    rail, posts, nposts = build_guardrails(tr, M)
    out["tire_wall"], out["tire_wall_len"] = build_tire_walls(tr, M)
    out["pit_wall"] = build_pit_wall(tr, M)
    out["deck_rails"], out["deck_piles"] = build_deck_structure(tr, M)
    out["pit_lane"] = build_pit_lane(tr, M)
    out["markings"] = build_markings(tr, M)
    out["signage"] = build_signage(tr, M)
    out["collision"] = build_collision(tr)
    out["centerline"] = build_centerline(tr)
    out["pit_building"] = build_pit_building(tr, M)
    out["materials"] = M
    out["guardrail_posts"] = nposts
    dsf = tr.ds * L.SCALE
    out["stats"] = dict(
        length=tr.L_design * L.SCALE, width=2 * ROAD_HALF, samples=tr.n,
        min_radius=float(1.0 / np.abs(tr.kappa).max()) * L.SCALE,
        bank_max_deg=float(np.degrees(np.abs(tr.bank).max())),
        kerb_len=float(tr.kerb.sum() * dsf), deck_len=float(tr.deck.sum() * dsf),
        z_min=float(tr.z.min()), z_max=float(tr.z.max()), tire_wall_len=out["tire_wall_len"],
        guardrail_posts=nposts)
    return out
