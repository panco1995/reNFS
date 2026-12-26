"""Tokyo city fabric: street pads, markings, blocks of buildings, landmarks, skyline.

Everything sits on the 140 m street lattice of layout.py:

  - `City_Blocks`          : raised sidewalk / block pads (top z = PAD_Z, `City_Pave`);
                             the four blocks on the inside of the R 22 street corners
                             are cut back round the corner arc so the road ribbon and
                             the kerbs stay clear of the pad
  - `City_Park_Pads`       : parks (top z = PAD_Z - 0.02, `City_Park_Ground`)
  - `City_Markings`        : dashed centre lines and intersection crosswalks on every
                             grid street that is not part of the race route
                             (`Track_Paint`, collection `Track`)
  - `City_Bldg_*`          : instanced building archetypes (towers / mid-rises / low
                             blocks) with lit window bands, neon blade signs, roof plant,
                             billboards, antennas and aviation beacons; every footprint
                             is kept clear of both the street-level route and the
                             elevated expressway corridor (checked with layout distances)
  - `TokyoTower`           : orange / white banded lattice landmark (~129 m)
  - `Skytree`              : tall cyan-lit band observation tower (~172 m)
  - `City_Station`         : the main station hall beside the start straight, with a lit
                             facade, entrance canopy, big screen and neon sign stack
  - `City_Skyline_*`       : distant instanced skyline blocks outside the street grid

All building archetypes are built once as shared mesh datablocks and instanced (object
names `City_Bldg_###`), so the unique mesh count stays small while the city reads dense.
"""
import math
import os
import sys

import numpy as np

_LIB = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "lib"))
if _LIB not in sys.path:
    sys.path.insert(0, _LIB)

import blender_kit as C  # noqa: E402
import palette as P  # noqa: E402

import layout as L  # noqa: E402
from math_kit import smoothstep  # noqa: E402

ELEV_CLEAR = 14.0           # m, deck half 6.95 + margin: buildings keep this far from the elevated route
ROUTE_CLEAR = 9.5           # m, road 6.0 + kerb 1.2 + 2.3 margin from the street-level route
PAD_BOTTOM = -0.80          # m, pad skirt bottom
CORNER_DC = 16.0            # m, arc centre inside the pad from a filleted pad corner
CORNER_R = 13.6             # m, kept quarter-disc radius (fillet 22 - 7.2 kerb - 1.2 margin)
SKYLINE_STEP = 160.0
SKYLINE_LIMIT = 1900.0

WIN_MATS = ["City_Window_Warm", "City_Window_Warm", "City_Window_Warm",
            "City_Window_Cool", "City_Window_Cool", "City_Window_White",
            "City_Glass", "City_Glass"]
NEON_MATS = ["City_Neon_Pink", "City_Neon_Cyan", "City_Neon_Yellow", "City_Neon_Red",
             "City_Neon_Green", "City_Neon_Purple", "City_Neon_Blue", "City_Neon_White"]
SCREEN_MATS = ["City_Screen_Cyan", "City_Screen_Pink", "City_Screen_Amber"]


# --------------------------------------------------------------------------
# geometry helper: per-geometry material table
# --------------------------------------------------------------------------
class _Geo:
    def __init__(self):
        self.mb = C.MB()
        self.mats = []

    def _mat(self, name):
        if name not in self.mats:
            self.mats.append(name)
        return self.mats.index(name)

    def box(self, center, size, mat, rot_z=0.0, matrix=None):
        self.mb.box(center, size, rot_z=rot_z, mat=self._mat(mat), matrix=matrix)

    def cyl(self, p0, p1, r0, r1=None, mat="City_Steel", sides=8, caps=True, matrix=None):
        self.mb.cyl(p0, p1, r0, r1, sides=sides, mat=self._mat(mat), caps=caps, matrix=matrix)

    def beam(self, p0, p1, w, mat, h=None):
        """Rectangular beam from p0 to p1 (cross-section w x h, h defaults to w)."""
        p0 = np.asarray(p0, dtype=np.float64)
        p1 = np.asarray(p1, dtype=np.float64)
        ax = p1 - p0
        ln = float(np.linalg.norm(ax))
        if ln < 1e-6:
            return
        ax = ax / ln
        ref = np.array([0.0, 0.0, 1.0]) if abs(ax[2]) < 0.95 else np.array([1.0, 0.0, 0.0])
        u = np.cross(ax, ref)
        u /= np.linalg.norm(u)
        w2 = np.cross(ax, u)
        hh = w if h is None else h
        v = []
        for t in (0.0, 1.0):
            c = p0 + ax * (ln * t)
            for su, sw in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                v.append(c + u * (0.5 * w * su) + w2 * (0.5 * hh * sw))
        f = [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)]
        self.mb.add(v, f, mat=self._mat(mat), smooth=False)

    def add(self, verts, faces, mat):
        self.mb.add(verts, faces, mat=self._mat(mat))

    def mesh(self, name, sharp=35.0):
        return self.mb.to_mesh(name, mats=[P.material(m) for m in self.mats], sharp_angle=sharp)


# --------------------------------------------------------------------------
# Block pads (with the corner cut on the four R 22 street corners)
# --------------------------------------------------------------------------
def _corner_cuts(tr):
    """Blocks whose pad must be cut back around a street-level fillet arc.

    Returns {(ix, iy): [(pad corner x, pad corner y, e_u, e_v), ...]} — the pad-local
    axes point into the block from the cut corner.  A block can carry two cuts (e.g. the
    block between two consecutive left-hand R 22 corners).
    """
    out = {}
    blocks = L.block_rects()
    for f in L.route_fillets():
        if f["R"] <= 0.0:
            continue
        ccx, ccy = float(f["centre"][0]), float(f["centre"][1])
        _, idx, _ = tr.query(np.array([ccx]), np.array([ccy]))
        if float(tr.z[int(idx[0])]) > L.STREET_GRADED_Z:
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
    return out


def _pad_with_cuts(mb, b, cuts, z_top, z_bot, dc=CORNER_DC, r=CORNER_R, nseg=12):
    """Pad over the block rect; every cut corner is replaced by a quarter disc (radius r
    around local (dc, dc)) reached through a 16 m square notch at that corner."""
    x0, x1, y0, y1 = b["x0"], b["x1"], b["y0"], b["y1"]

    def wbox(ax0, ax1, ay0, ay1):
        mb.box((0.5 * (ax0 + ax1), 0.5 * (ay0 + ay1), 0.5 * (z_bot + z_top)),
               (ax1 - ax0, ay1 - ay0, z_top - z_bot), mat=0)

    if not cuts:
        wbox(x0, x1, y0, y1)
        return
    # centre cell + four edge strips (everything except the 4 corner squares)
    wbox(x0 + dc, x1 - dc, y0 + dc, y1 - dc)
    wbox(x0, x0 + dc, y0 + dc, y1 - dc)
    wbox(x1 - dc, x1, y0 + dc, y1 - dc)
    wbox(x0 + dc, x1 - dc, y0, y0 + dc)
    wbox(x0 + dc, x1 - dc, y1 - dc, y1)
    cut_at = {(round(float(c[0]), 3), round(float(c[1]), 3)): c for c in cuts}
    for cx in (x0, x1):
        for cy in (y0, y1):
            key = (round(cx, 3), round(cy, 3))
            if key not in cut_at:
                ax0, ax1 = (cx, cx + dc) if cx == x0 else (cx - dc, cx)
                ay0, ay1 = (cy, cy + dc) if cy == y0 else (cy - dc, cy)
                wbox(ax0, ax1, ay0, ay1)
                continue
            _, _, eu, ev = cut_at[key]

            def w(u, v, cx=cx, cy=cy, eu=eu, ev=ev):
                return (cx + eu * u, cy + ev * v)

            ang = np.linspace(math.pi, 1.5 * math.pi, nseg + 1)
            cw = w(dc, dc)
            verts = [(cw[0], cw[1], z_top)]
            for a in ang:
                x, y = w(dc + r * math.cos(a), dc + r * math.sin(a))
                verts.append((x, y, z_top))
            for a in ang:
                x, y = w(dc + r * math.cos(a), dc + r * math.sin(a))
                verts.append((x, y, z_bot))
            faces = []
            for i in range(nseg):
                faces.append((0, 1 + i, 2 + i))                   # top fan
                a0, a1 = 1 + i, 2 + i
                b0, b1 = 1 + nseg + 1 + i, 1 + nseg + 2 + i
                faces.append((a0, a1, b1, b0))                    # arc side wall
            mb.add(verts, faces, mat=0, smooth=False)


# --------------------------------------------------------------------------
# Street markings: centre dashes + intersection crosswalks
# --------------------------------------------------------------------------
def build_markings(tr):
    """Dashed centre lines and zebra crossings on the grid streets away from the route."""
    segs = []                                    # (x0, y0, x1, y1) paint rectangles at z = 0.012
    dash_len, gap, half_w = 3.0, 6.0, 0.07
    arm = 12.0                                   # clear length from an intersection centre
    for x in L.XS:
        for j in range(len(L.YS) - 1):
            y = L.YS[j] + arm
            y1 = L.YS[j + 1] - arm
            while y + dash_len <= y1 + 1e-6:
                segs.append((x - half_w, y, x + half_w, y + dash_len))
                y += dash_len + gap
    for y in L.YS:
        for i in range(len(L.XS) - 1):
            x = L.XS[i] + arm
            x1 = L.XS[i + 1] - arm
            while x + dash_len <= x1 + 1e-6:
                segs.append((x, y - half_w, x + dash_len, y + half_w))
                x += dash_len + gap
    n_dash = len(segs)

    # intersection distances to the race route (skip every crossing the route drives over)
    inter = [(x, y) for x in L.XS for y in L.YS]
    ix = np.array([p[0] for p in inter])
    iy = np.array([p[1] for p in inter])
    idist, _, _ = tr.query(ix, iy)
    n_cw = 0
    bar_w, bar_gap, cw_lo, cw_hi = 0.44, 1.05, 7.0, 10.0
    for (x, y), d in zip(inter, idist):
        if float(d) < 26.0:
            continue
        offs = np.arange(-5.25, 5.26, bar_gap)
        for o in offs:
            # crosswalks over the N-S street (bars long in y) north and south of the junction
            segs.append((x + o - bar_w * 0.5, y + cw_lo, x + o + bar_w * 0.5, y + cw_hi))
            segs.append((x + o - bar_w * 0.5, y - cw_hi, x + o + bar_w * 0.5, y - cw_lo))
            # crosswalks over the E-W street (bars long in x) east and west of the junction
            segs.append((x + cw_lo, y + o - bar_w * 0.5, x + cw_hi, y + o + bar_w * 0.5))
            segs.append((x - cw_hi, y + o - bar_w * 0.5, x - cw_lo, y + o + bar_w * 0.5))
        n_cw += 4 * len(offs)

    # drop the dashes that lie on the race route (the road ribbon carries its own paint)
    cx = np.array([0.5 * (s[0] + s[2]) for s in segs[:n_dash]])
    cy = np.array([0.5 * (s[1] + s[3]) for s in segs[:n_dash]])
    dd, _, _ = tr.query(cx, cy)
    keep = dd > 10.0
    rects = [segs[i] for i in range(n_dash) if keep[i]] + segs[n_dash:]

    z = 0.012
    V = np.zeros((len(rects) * 4, 3), dtype=np.float64)
    F = np.arange(len(rects) * 4, dtype=np.int64).reshape(-1, 4)
    R = np.array(rects, dtype=np.float64)
    V[0::4] = np.stack([R[:, 0], R[:, 1], np.full(len(R), z)], axis=1)
    V[1::4] = np.stack([R[:, 2], R[:, 1], np.full(len(R), z)], axis=1)
    V[2::4] = np.stack([R[:, 2], R[:, 3], np.full(len(R), z)], axis=1)
    V[3::4] = np.stack([R[:, 0], R[:, 3], np.full(len(R), z)], axis=1)
    ob = C.make_mesh("City_Markings", V, F, "Track", mats=[P.material("Track_Paint")], smooth=False)
    return ob, dict(dashes=int(keep.sum()), crosswalk_quads=int(n_cw),
                    quads=int(len(rects)))


# --------------------------------------------------------------------------
# Ground: pads, parks, markings
# --------------------------------------------------------------------------
def build_ground(tr):
    info = {}
    cuts = _corner_cuts(tr)
    mb = C.MB()
    mp = C.MB()
    n_pads = 0
    n_parks = 0
    n_cut_corners = 0
    for b in L.block_rects():
        cx = 0.5 * (b["x0"] + b["x1"])
        cy = 0.5 * (b["y0"] + b["y1"])
        sx = b["x1"] - b["x0"]
        sy = b["y1"] - b["y0"]
        bcuts = cuts.get((b["ix"], b["iy"]), [])
        if b["kind"] == "park":
            # park lawn sits 2 cm below the sidewalk pad
            _pad_with_cuts(mp, b, bcuts, L.PAD_Z - 0.02, PAD_BOTTOM)
            n_parks += 1
        else:
            _pad_with_cuts(mb, b, bcuts, L.PAD_Z, PAD_BOTTOM)
            n_pads += 1
            if bcuts:
                n_cut_corners += len(bcuts)
    mb.build("City_Blocks", "Props", [P.material("City_Pave")], sharp_angle=35)
    mp.build("City_Park_Pads", "Props", [P.material("City_Park_Ground")], sharp_angle=35)
    info["pads"] = n_pads
    info["park_pads"] = n_parks
    info["cut_blocks"] = len(cuts)
    info["cut_corners"] = n_cut_corners
    mk, mkinfo = build_markings(tr)
    info["markings"] = mkinfo
    return info


# --------------------------------------------------------------------------
# Building archetypes
# --------------------------------------------------------------------------
def _banded_body(g, sx, sy, base_z, top_z, floor_h, rng, body_mat, segs=2, lit=0.82,
                 margin=1.8, glow_top=None):
    """Body box with corner piers and one window band per floor on all four faces."""
    h = top_z - base_z
    g.box((0.0, 0.0, base_z + h * 0.5), (sx, sy, h), body_mat)
    for ax in (-1.0, 1.0):
        for ay in (-1.0, 1.0):
            g.box((ax * sx * 0.5, ay * sy * 0.5, base_z + h * 0.5), (1.2, 1.2, h), "City_Concrete_Dark")
    z = base_z + 0.9
    while z + floor_h * 0.85 <= top_z:
        zc = z + floor_h * 0.5
        bh = floor_h * 0.52
        dark_floor = rng.random() > lit
        faces = (
            (sx, True, -1.0, sy * 0.5),
            (sx, True, 1.0, sy * 0.5),
            (sy, False, -1.0, sx * 0.5),
            (sy, False, 1.0, sx * 0.5),
        )
        for span, along_x, sgn, off in faces:
            usable = span - 2.0 * margin
            sw = (usable - (segs - 1) * 0.35) / segs
            for k in range(segs):
                c = -usable * 0.5 + k * (sw + 0.35) + sw * 0.5
                mat = "City_Glass" if dark_floor else WIN_MATS[int(rng.integers(0, len(WIN_MATS)))]
                if along_x:
                    g.box((c, sgn * (off + 0.02), zc), (sw, 0.16, bh), mat)
                else:
                    g.box((sgn * (off + 0.02), c, zc), (0.16, sw, bh), mat)
        z += floor_h
    if glow_top:
        g.box((0.0, 0.0, top_z - 0.5), (sx + 0.34, sy + 0.34, 0.9), glow_top)


def _roof(g, sx, sy, top_z, rng, plant=True):
    for sgn in (-1.0, 1.0):
        g.box((0.0, sgn * (sy * 0.5 - 0.25), top_z + 0.45), (sx, 0.5, 0.9), "City_Concrete_Dark")
        g.box((sgn * (sx * 0.5 - 0.25), 0.0, top_z + 0.45), (0.5, sy, 0.9), "City_Concrete_Dark")
    if plant:
        for _ in range(1 + int(rng.integers(0, 3))):
            w = float(rng.uniform(3.0, 6.5))
            d = float(rng.uniform(2.5, 5.0))
            px = float(rng.uniform(-0.5, 0.5)) * (sx - w - 3.0)
            py = float(rng.uniform(-0.5, 0.5)) * (sy - d - 3.0)
            g.box((px, py, top_z + 1.0), (w, d, 2.0), "City_Roof")


def _antenna(g, top_z, rng):
    h = float(rng.uniform(10.0, 15.0))
    g.cyl((0.0, 0.0, top_z), (0.0, 0.0, top_z + h), 0.34, 0.12, mat="City_Steel", sides=6)
    for z in (top_z + h * 0.45, top_z + h * 0.75):
        g.box((0.0, 0.0, z), (1.8, 0.14, 0.14), "City_Steel")
    g.box((0.0, 0.0, top_z + h + 0.35), (0.8, 0.8, 0.7), "City_Beacon_Red")


def _blade(g, sx, sy, rng, z_lo=4.5):
    """One projecting neon blade sign on a random face."""
    face = int(rng.integers(0, 4))
    hgt = float(rng.uniform(4.5, 8.0))
    zc = z_lo + hgt * 0.5 + float(rng.uniform(0.0, 4.0))
    neon = NEON_MATS[int(rng.integers(0, len(NEON_MATS)))]
    if face < 2:
        y = float(rng.uniform(-0.35, 0.35)) * (sy - 6.0)
        sgn = 1.0 if face == 0 else -1.0
        x = sgn * (sx * 0.5 + 0.55)
        g.box((x, y, zc), (1.0, 0.30, hgt + 0.3), "City_Sign_Dark")
        g.box((x + sgn * 0.05, y, zc), (0.86, 0.44, hgt - 0.2), neon)
    else:
        x = float(rng.uniform(-0.35, 0.35)) * (sx - 6.0)
        sgn = 1.0 if face == 2 else -1.0
        y = sgn * (sy * 0.5 + 0.55)
        g.box((x, y, zc), (0.30, 1.0, hgt + 0.3), "City_Sign_Dark")
        g.box((x, y + sgn * 0.05, zc), (0.44, 0.86, hgt - 0.2), neon)


def _shopfront(g, sx, sy, rng):
    """Glowing ground-floor shop band round the base of a low block."""
    for sgn in (-1.0, 1.0):
        m0 = "City_Window_Warm" if rng.random() < 0.7 else "City_Window_Cool"
        g.box((0.0, sgn * (sy * 0.5 + 0.04), 2.1), (sx - 3.0, 0.16, 2.4), m0)
        g.box((sgn * (sx * 0.5 + 0.04), 0.0, 2.1), (0.16, sy - 3.0, 2.4), m0)
    # shop canopy slab
    g.box((0.0, 0.0, 3.5), (sx + 0.8, sy + 0.8, 0.25), "City_Sign_Dark")


def _billboard(g, sx, sy, top_z, rng):
    """Roof billboard facing +-X (one lit screen panel in a dark frame)."""
    w, h = 12.0, 5.2
    zc = top_z + 3.6
    sgn = 1.0 if rng.random() < 0.5 else -1.0
    for dy in (-w * 0.34, w * 0.34):
        g.box((0.0, dy, top_z + 1.6), (0.5, 0.5, 3.2), "City_Steel")
    g.box((sgn * 0.35, 0.0, zc), (0.35, w + 1.0, h + 0.6), "City_Sign_Dark")
    g.box((sgn * 0.55, 0.0, zc), (0.20, w, h), SCREEN_MATS[int(rng.integers(0, len(SCREEN_MATS)))])


def _archetypes():
    rng = np.random.default_rng(2026)
    arch = []

    def add(kind, name, sx, sy, h, body, floor_h, segs, antenna=False, setback=False,
            blades=0, billboard=False, shopfront=False, glow_top=None, lit=0.82):
        g = _Geo()
        base = 4.4
        g.box((0.0, 0.0, 2.2), (sx + 0.6, sy + 0.6, 4.4), "City_Concrete_Dark")
        if setback:
            z_mid = base + (h - base) * 0.62
            _banded_body(g, sx, sy, base, z_mid, floor_h, rng, body, segs, lit=lit)
            _roof(g, sx, sy, z_mid, rng, plant=False)
            ux, uy = sx * 0.72, sy * 0.72
            _banded_body(g, ux, uy, z_mid, h, floor_h, rng, body, segs, lit=lit, glow_top=glow_top)
            _roof(g, ux, uy, h, rng, plant=True)
            rx, ry = ux, uy
        else:
            _banded_body(g, sx, sy, base, h, floor_h, rng, body, segs, lit=lit, glow_top=glow_top)
            _roof(g, sx, sy, h, rng, plant=True)
            rx, ry = sx, sy
        if antenna:
            _antenna(g, h, rng)
        for _ in range(blades):
            _blade(g, rx, ry, rng)
        if billboard:
            _billboard(g, rx, ry, h, rng)
        if shopfront:
            _shopfront(g, rx, ry, rng)
        arch.append(dict(kind=kind, mesh=g.mesh(name), sx=sx, sy=sy, h=h))

    # towers (18..30 floors)
    add("tower", "City_Bldg_Tower_1", 32.0, 32.0, 112.0, "City_Glass_Blue", 3.7, 2, antenna=True, lit=0.80)
    add("tower", "City_Bldg_Tower_2", 36.0, 28.0, 88.0, "City_Concrete", 3.6, 3, lit=0.78)
    add("tower", "City_Bldg_Tower_3", 28.0, 28.0, 140.0, "City_Glass", 3.8, 2, antenna=True,
        glow_top="City_Tower_Cyan", lit=0.76)
    add("tower", "City_Bldg_Tower_4", 34.0, 30.0, 76.0, "City_Concrete_Light", 3.6, 3, billboard=True, lit=0.80)
    add("tower", "City_Bldg_Tower_5", 26.0, 26.0, 100.0, "City_Glass_Blue", 3.7, 2, antenna=True,
        setback=True, lit=0.78)
    # mid-rises (8..13 floors)
    add("mid", "City_Bldg_Mid_1", 34.0, 28.0, 44.0, "City_Concrete", 3.8, 2, blades=1, lit=0.84)
    add("mid", "City_Bldg_Mid_2", 30.0, 30.0, 38.0, "City_Concrete_Light", 3.8, 2, blades=2, lit=0.82)
    add("mid", "City_Bldg_Mid_3", 36.0, 26.0, 50.0, "City_Glass", 3.9, 2, blades=1, billboard=True, lit=0.80)
    add("mid", "City_Bldg_Mid_4", 28.0, 26.0, 34.0, "City_Concrete", 3.8, 3, blades=2, lit=0.84)
    # low blocks (3..5 floors, glowing shopfronts)
    add("low", "City_Bldg_Low_1", 30.0, 24.0, 16.0, "City_Concrete", 4.0, 2, blades=2, shopfront=True, lit=0.86)
    add("low", "City_Bldg_Low_2", 26.0, 22.0, 13.0, "City_Concrete_Light", 4.0, 2, blades=2,
        shopfront=True, billboard=True, lit=0.86)
    add("low", "City_Bldg_Low_3", 32.0, 26.0, 19.0, "City_Concrete_Dark", 4.0, 3, blades=3, shopfront=True, lit=0.84)
    add("low", "City_Bldg_Low_4", 22.0, 22.0, 11.0, "City_Concrete", 3.8, 2, blades=1, shopfront=True, lit=0.86)
    return arch


# --------------------------------------------------------------------------
# Landmarks
# --------------------------------------------------------------------------
def _tokyo_tower_mesh():
    """Orange / white banded lattice tower, ~129 m (origin at the base centre)."""
    g = _Geo()
    levels = [(0.0, 21.0), (16.0, 16.5), (40.0, 11.5), (62.0, 8.5), (76.0, 7.2),
              (90.0, 5.6), (104.0, 4.6), (112.0, 3.2), (120.0, 1.7), (128.0, 0.6)]
    corners = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
    # footings
    for ax, ay in corners:
        g.box((ax * 19.0, ay * 19.0, 1.4), (7.0, 7.0, 2.8), "City_Concrete_Dark")
    # legs, ring beams and X braces
    for i in range(len(levels) - 1):
        z0, h0 = levels[i]
        z1, h1 = levels[i + 1]
        band = "City_Tower_Red" if i % 2 == 0 else "City_Tower_White"
        brace = "City_Tower_Orange" if i % 2 == 1 else "City_Tower_White"
        for ax, ay in corners:
            g.beam((ax * h0, ay * h0, z0), (ax * h1, ay * h1, z1), 1.35, band)
        for k in range(4):
            ax0, ay0 = corners[k]
            ax1, ay1 = corners[(k + 1) % 4]
            g.beam((ax0 * h1, ay0 * h1, z1), (ax1 * h1, ay1 * h1, z1), 0.75,
                   "City_Tower_Orange" if z1 >= 76.0 else band)
            g.beam((ax0 * h0, ay0 * h0, z0), (ax1 * h1, ay1 * h1, z1), 0.42, brace)
            g.beam((ax1 * h0, ay1 * h0, z0), (ax0 * h1, ay0 * h1, z1), 0.42, brace)
    # main observation deck (z 77..86)
    g.cyl((0.0, 0.0, 77.0), (0.0, 0.0, 82.0), 14.6, 14.6, mat="City_Tower_White", sides=8)
    g.cyl((0.0, 0.0, 82.0), (0.0, 0.0, 86.0), 14.0, 13.0, mat="City_Tower_Red", sides=8)
    g.cyl((0.0, 0.0, 78.2), (0.0, 0.0, 80.6), 15.0, 15.0, mat="City_Window_Warm", sides=8, caps=False)
    g.cyl((0.0, 0.0, 76.4), (0.0, 0.0, 77.0), 15.2, 15.2, mat="City_Tower_Orange", sides=8, caps=False)
    # top observation deck (z 104.5..110)
    g.cyl((0.0, 0.0, 104.5), (0.0, 0.0, 110.0), 9.4, 8.6, mat="City_Tower_Steel", sides=8)
    g.cyl((0.0, 0.0, 105.6), (0.0, 0.0, 107.6), 9.8, 9.8, mat="City_Window_Warm", sides=8, caps=False)
    g.cyl((0.0, 0.0, 109.6), (0.0, 0.0, 110.4), 9.2, 9.2, mat="City_Tower_Orange", sides=8, caps=False)
    # mast + beacons
    g.cyl((0.0, 0.0, 128.0), (0.0, 0.0, 133.0), 0.5, 0.22, mat="City_Tower_Steel", sides=6)
    g.box((0.0, 0.0, 128.6), (1.6, 1.6, 1.4), "City_Beacon_Red")
    g.box((0.0, 0.0, 133.4), (1.0, 1.0, 1.0), "City_Beacon_Red")
    return g.mesh("TokyoTower_Geo", sharp=40.0)


def _skytree_mesh():
    """Tall lit-band observation tower, ~172 m (origin at the base centre)."""
    g = _Geo()
    for k in range(3):
        th = math.radians(90.0 + 120.0 * k)
        p0 = (20.0 * math.cos(th), 20.0 * math.sin(th), 0.0)
        p1 = (5.6 * math.cos(th), 5.6 * math.sin(th), 30.0)
        g.beam(p0, p1, 2.8, "City_Tower_Steel")
        g.box((p0[0], p0[1], 1.1), (5.4, 5.4, 2.2), "City_Concrete_Dark")
    g.cyl((0.0, 0.0, 0.0), (0.0, 0.0, 30.0), 4.6, 4.2, mat="City_Tower_Steel", sides=10)
    g.cyl((0.0, 0.0, 30.0), (0.0, 0.0, 92.0), 5.4, 3.6, mat="City_Tower_Steel", sides=12)
    for z, r in ((38.0, 5.05), (50.0, 4.65), (62.0, 4.25), (74.0, 3.85)):
        g.cyl((0.0, 0.0, z), (0.0, 0.0, z + 1.1), r + 0.18, r + 0.18, mat="City_Tower_Cyan", sides=12, caps=False)
    # lower observation deck (z 92..102)
    g.cyl((0.0, 0.0, 92.0), (0.0, 0.0, 102.0), 12.2, 11.2, mat="City_Tower_Steel", sides=16)
    g.cyl((0.0, 0.0, 94.4), (0.0, 0.0, 97.6), 12.5, 12.5, mat="City_Window_Cool", sides=16, caps=False)
    g.cyl((0.0, 0.0, 91.6), (0.0, 0.0, 92.5), 12.7, 12.7, mat="City_Tower_Cyan", sides=16, caps=False)
    g.cyl((0.0, 0.0, 101.4), (0.0, 0.0, 102.2), 11.7, 11.7, mat="City_Tower_Cyan", sides=16, caps=False)
    # upper shaft + upper deck (z 124..133)
    g.cyl((0.0, 0.0, 102.0), (0.0, 0.0, 124.0), 3.4, 2.8, mat="City_Tower_Steel", sides=12)
    g.cyl((0.0, 0.0, 112.0), (0.0, 0.0, 113.0), 3.5, 3.5, mat="City_Tower_Cyan", sides=12, caps=False)
    g.cyl((0.0, 0.0, 124.0), (0.0, 0.0, 133.0), 10.0, 9.4, mat="City_Tower_Steel", sides=16)
    g.cyl((0.0, 0.0, 126.0), (0.0, 0.0, 129.2), 10.3, 10.3, mat="City_Window_Cool", sides=16, caps=False)
    g.cyl((0.0, 0.0, 123.6), (0.0, 0.0, 124.4), 10.5, 10.5, mat="City_Tower_Cyan", sides=16, caps=False)
    g.cyl((0.0, 0.0, 132.4), (0.0, 0.0, 133.2), 9.8, 9.8, mat="City_Tower_Cyan", sides=16, caps=False)
    # mast (z 133..172)
    g.cyl((0.0, 0.0, 133.0), (0.0, 0.0, 172.0), 2.3, 0.35, mat="City_Tower_Steel", sides=8)
    for z, r in ((142.0, 1.95), (152.0, 1.5), (162.0, 1.05)):
        g.cyl((0.0, 0.0, z), (0.0, 0.0, z + 1.0), r + 0.16, r + 0.16, mat="City_Tower_Cyan", sides=8, caps=False)
    g.box((0.0, 0.0, 172.5), (1.2, 1.2, 1.2), "City_Beacon_Red")
    return g.mesh("Skytree_Geo", sharp=40.0)


def _station_mesh():
    """Main station hall (origin at the hall centre, +x east, +y north, west = facade)."""
    g = _Geo()
    g.box((0.0, 0.0, 0.6), (56.0, 104.0, 1.2), "City_Concrete_Dark")
    g.box((0.0, 0.0, 8.1), (52.0, 100.0, 15.0), "City_Concrete")
    g.box((0.0, 0.0, 15.9), (58.0, 106.0, 1.0), "City_Roof")
    g.box((0.0, 0.0, 16.9), (22.0, 72.0, 0.9), "City_Concrete_Light")
    for dy in (-30.0, 30.0):
        g.box((10.0, dy, 17.6), (6.0, 9.0, 1.6), "City_Roof")
    # west facade: glazed bays between steel mullions
    for k in range(10):
        y = -45.0 + k * 10.0
        mat = ("City_Window_Warm", "City_Window_Cool", "City_Glass_Blue")[k % 3]
        g.box((-26.25, y, 8.6), (0.5, 7.6, 10.4), mat)
    for k in range(11):
        y = -50.0 + k * 10.0
        g.box((-26.7, y, 8.4), (1.0, 0.8, 15.2), "City_Steel")
    for z in (3.4, 8.6, 13.6):
        g.box((-26.6, 0.0, z), (0.9, 100.0, 0.7), "City_Steel")
    # east / north / south facades: horizontal window bands
    for z in (5.6, 9.2, 12.6):
        g.box((26.2, 0.0, z), (0.5, 94.0, 1.9), "City_Glass_Blue")
    for sgn in (-1.0, 1.0):
        for z in (5.6, 9.2, 12.6):
            g.box((0.0, sgn * 50.2, z), (46.0, 0.5, 1.9), "City_Glass_Blue")
    # entrance canopy + columns + neon edge
    g.box((-30.6, 0.0, 5.2), (8.6, 36.0, 0.6), "City_Steel")
    for dy in (-15.5, -5.5, 5.5, 15.5):
        g.cyl((-34.4, dy, 0.0), (-34.4, dy, 5.0), 0.36, 0.32, mat="City_Steel", sides=8)
    g.box((-34.9, 0.0, 5.75), (0.35, 35.0, 0.35), "City_Neon_Cyan")
    # big screen over the entrance
    g.box((-26.35, 0.0, 11.9), (0.5, 28.6, 5.8), "City_Screen_Dark")
    g.box((-26.62, 0.0, 11.9), (0.28, 27.0, 4.6), "City_Screen_Cyan")
    # rooftop name band
    g.box((-26.9, 0.0, 17.3), (0.55, 47.0, 2.1), "City_Sign_Dark")
    g.box((-27.25, 0.0, 17.3), (0.30, 45.6, 1.4), "City_Neon_White")
    # neon sign stack on the north-west corner
    for k, (dy, zc, hgt, mat) in enumerate(((38.5, 10.0, 7.0, "City_Neon_Pink"),
                                            (43.0, 10.5, 6.0, "City_Neon_Yellow"),
                                            (47.0, 9.8, 5.2, "City_Neon_Green"))):
        g.box((-27.2, dy, zc), (1.5, 0.34, hgt + 0.3), "City_Sign_Dark")
        g.box((-27.2, dy, zc), (1.25, 0.50, hgt - 0.2), mat)
    return g.mesh("City_Station_Geo", sharp=40.0)


# --------------------------------------------------------------------------
# Buildings
# --------------------------------------------------------------------------
def _min_dist(X, Y, px, py):
    X = np.asarray(X, dtype=np.float64).ravel()
    Y = np.asarray(Y, dtype=np.float64).ravel()
    out = np.full(len(X), 1e9)
    px = np.asarray(px, dtype=np.float64)
    py = np.asarray(py, dtype=np.float64)
    for a in range(0, len(X), 1024):
        b = min(a + 1024, len(X))
        d2 = (X[a:b, None] - px[None, :]) ** 2 + (Y[a:b, None] - py[None, :]) ** 2
        out[a:b] = np.sqrt(d2.min(axis=1))
    return out


def build_buildings(tr):
    info = {"buildings": 0, "plots": 0, "skipped_route": 0, "skipped_empty": 0, "by_kind": {}}
    arch = _archetypes()

    L.clear_zones_reset()
    for (ix, iy), lm in L.LANDMARKS.items():
        cx = 0.5 * (L.XS[ix] + L.XS[ix + 1])
        cy = 0.5 * (L.YS[iy] + L.YS[iy + 1])
        L.add_clear_zone(cx, cy, lm["clear_r"])

    # --- candidate plots: 2 x 2 per city block --------------------------------
    rng = np.random.default_rng(4242)
    plots = []
    for b in L.block_rects():
        if b["kind"] != "city":
            continue
        x0 = b["x0"] + L.BUILD_MARGIN
        x1 = b["x1"] - L.BUILD_MARGIN
        y0 = b["y0"] + L.BUILD_MARGIN
        y1 = b["y1"] - L.BUILD_MARGIN
        pw = (x1 - x0) * 0.5
        ph = (y1 - y0) * 0.5
        for i in range(2):
            for j in range(2):
                px = x0 + (i + 0.5) * pw
                py = y0 + (j + 0.5) * ph
                plots.append(dict(px=px, py=py, pw=pw, ph=ph,
                                  dens=float(L.fbm2(px / 260.0, py / 260.0, seed=43, octaves=2))))
    info["plots"] = len(plots)

    # --- choose archetype and offset per plot ---------------------------------
    picks = []
    for pl in plots:
        if rng.random() < 0.07:
            info["skipped_empty"] += 1
            continue
        p_tower = 0.16 + 0.42 * float(smoothstep(-0.18, 0.22, pl["dens"]))
        r = rng.random()
        kind = "tower" if r < p_tower else ("mid" if r < p_tower + 0.44 else "low")
        pool = [a for a in arch if a["kind"] == kind]
        a = pool[int(rng.integers(0, len(pool)))]
        rot = int(rng.integers(0, 4))
        hx, hy = (a["sx"], a["sy"]) if rot % 2 == 0 else (a["sy"], a["sx"])
        jx = float(rng.uniform(-1.0, 1.0)) * max(0.0, 0.5 * (pl["pw"] - hx) - 3.0)
        jy = float(rng.uniform(-1.0, 1.0)) * max(0.0, 0.5 * (pl["ph"] - hy) - 3.0)
        bx, by = pl["px"] + jx, pl["py"] + jy
        picks.append(dict(a=a, rot=rot, bx=bx, by=by, hx=hx, hy=hy,
                          zs=float(rng.uniform(0.88, 1.18))))

    # --- clearance: 5 footprint points against street-level + elevated route ---
    pts = []
    for p in picks:
        for sx_, sy_ in ((0.0, 0.0), (-1, -1), (1, -1), (1, 1), (-1, 1)):
            pts.append((p["bx"] + sx_ * p["hx"] * 0.5, p["by"] + sy_ * p["hy"] * 0.5))
    PX = np.array([p[0] for p in pts])
    PY = np.array([p[1] for p in pts])
    sl = tr.z <= L.STREET_GRADED_Z
    d_sl = _min_dist(PX, PY, tr.x[sl], tr.y[sl])
    d_el = _min_dist(PX, PY, tr.x[~sl], tr.y[~sl]) if (~sl).any() else np.full(len(PX), 1e9)
    ok = ((d_sl > ROUTE_CLEAR) & (d_el > ELEV_CLEAR)).reshape(-1, 5).all(axis=1)

    for p, good in zip(picks, ok):
        if not good:
            info["skipped_route"] += 1
            continue
        n = info["buildings"]
        C.instance("City_Bldg_%03d" % n, p["a"]["mesh"], (p["bx"], p["by"], L.PAD_Z - 0.06),
                   rot_z=p["rot"] * 0.5 * math.pi, scale=(1.0, 1.0, p["zs"]), coll_name="Props")
        info["buildings"] += 1
        info["by_kind"][p["a"]["kind"]] = info["by_kind"].get(p["a"]["kind"], 0) + 1

    # --- landmarks -------------------------------------------------------------
    def place(name, mesh, loc, rot_z=0.0):
        C.instance(name, mesh, loc, rot_z=rot_z, coll_name="Props")

    for (ix, iy), lm in L.LANDMARKS.items():
        cx = 0.5 * (L.XS[ix] + L.XS[ix + 1])
        cy = 0.5 * (L.YS[iy] + L.YS[iy + 1])
        z = L.PAD_Z - 0.04
        if lm["name"] == "TokyoTower":
            place("TokyoTower", _tokyo_tower_mesh(), (cx, cy, z))
        elif lm["name"] == "Skytree":
            place("Skytree", _skytree_mesh(), (cx, cy, z))
        elif lm["name"] == "Station":
            place("City_Station", _station_mesh(), (cx, cy, z))
    info["landmarks"] = [lm["name"] for lm in L.LANDMARKS.values()]
    info["clear_zones"] = len(L.CLEAR_ZONES)
    return info


# --------------------------------------------------------------------------
# Distant skyline (outside the street grid)
# --------------------------------------------------------------------------
def build_skyline(tr):
    rng = np.random.default_rng(909)
    arch = []
    bodies = ("City_Concrete_Dark", "City_Roof", "City_Glass_Blue")
    for k in range(3):
        g = _Geo()
        sx = 30.0 + 6.0 * k
        sy = 30.0 + 4.0 * k
        h = 72.0 + 24.0 * k
        g.box((0.0, 0.0, h * 0.5), (sx, sy, h), bodies[k])
        z = 14.0
        while z < h - 6.0:
            mat = WIN_MATS[int(rng.integers(0, len(WIN_MATS)))]
            g.box((0.0, 0.0, z), (sx + 0.35, sy + 0.35, 1.5), mat)
            z += float(rng.uniform(7.0, 11.0))
        g.box((0.0, 0.0, h + 0.3), (sx * 0.6, sy * 0.6, 0.7), "City_Roof")
        g.cyl((0.0, 0.0, h), (0.0, 0.0, h + 14.0), 0.34, 0.12, mat="City_Steel", sides=6)
        g.box((0.0, 0.0, h + 14.5), (0.9, 0.9, 0.9), "City_Beacon_Red")
        arch.append(dict(mesh=g.mesh("City_Skyline_Mesh_%d" % (k + 1), sharp=35.0), sx=sx, sy=sy, h=h))

    limits = (-L.CITY_FINE[0], L.CITY_FINE[1], -L.CITY_FINE[2], L.CITY_FINE[3])
    n = 0
    xs = np.arange(-SKYLINE_LIMIT, SKYLINE_LIMIT + 1.0, SKYLINE_STEP)
    for x in xs:
        for y in xs:
            if abs(x) < abs(limits[0]) + 60.0 and abs(y) < abs(limits[2]) + 60.0:
                continue                              # inside the street grid: real buildings live there
            if math.hypot(x, y) > SKYLINE_LIMIT:
                continue
            if rng.random() > 0.46:
                continue
            a = arch[int(rng.integers(0, len(arch)))]
            zs = float(rng.uniform(0.75, 1.65))
            rot = float(rng.integers(0, 4)) * 0.5 * math.pi
            C.instance("City_Skyline_%03d" % n, a["mesh"],
                       (float(x) + float(rng.uniform(-25.0, 25.0)),
                        float(y) + float(rng.uniform(-25.0, 25.0)), -0.4),
                       rot_z=rot, scale=(1.0, 1.0, zs), coll_name="Props")
            n += 1
    return dict(skyline=n, archetypes=len(arch))


def build_city(tr):
    info = {}
    info["ground"] = build_ground(tr)
    info["buildings"] = build_buildings(tr)
    info["skyline"] = build_skyline(tr)
    return info
