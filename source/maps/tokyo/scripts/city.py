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
CORNER_DC = L.PAD_CUT_DC    # m, arc centre inside the pad from a filleted pad corner
CORNER_R = L.PAD_CUT_R      # m, kept quarter-disc radius (fillet 22 - 7.2 kerb - 1.2 margin)
OUTER_CLEAR_MARGIN = 2.0    # m, outer-ring plots keep this far inside the ring pad
SKYLINE_STEP = 160.0
SKYLINE_LIMIT = 1900.0

WIN_MATS = ["City_Window_Warm", "City_Window_Warm", "City_Window_Warm",
            "City_Window_Cool", "City_Window_Cool", "City_Window_White",
            "City_Glass", "City_Glass"]
# window colour temperatures: (bright, dim) — the bluish `City_Window_TV` is the
# monitor glow on a few rooms; `City_Window_Dark` is the unlit pane (dark glass)
WIN_TONES = (
    ("City_Window_Warm", "City_Window_Warm_Dim"),
    ("City_Window_Cool", "City_Window_Cool_Dim"),
    ("City_Window_White", "City_Window_White_Dim"),
)
WIN_TV = "City_Window_TV"
WIN_DARK = "City_Window_Dark"
# Interior styles carried in the quad's COLOR.g (decoded by building_window.gdshader):
# (style + 0.5) / 4 -> 0.125 / 0.375 / 0.625 / 0.875
WIN_STYLE_BLINDS = 0        # office blinds part-drawn over the top
WIN_STYLE_CURTAIN = 1       # apartment curtains with a parted gap
WIN_STYLE_ROOM = 2          # ceiling lamp + dark furniture band
WIN_STYLE_SHOP = 3          # storefront: shelves / ceiling spots
WIN_STYLES_OFFICE = (WIN_STYLE_BLINDS, WIN_STYLE_BLINDS, WIN_STYLE_ROOM, WIN_STYLE_BLINDS)
WIN_STYLES_HOME = (WIN_STYLE_CURTAIN, WIN_STYLE_CURTAIN, WIN_STYLE_ROOM,
                   WIN_STYLE_CURTAIN, WIN_STYLE_BLINDS)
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

    def quad(self, verts, mat, uvs, colors):
        self.mb.add(verts, [(0, 1, 2, 3)], mat=self._mat(mat), uvs=[uvs], colors=colors)

    def window(self, cx, cy, zc, w, h, along_x, sgn, mat, seed, style):
        """One window pane as a UV + vertex-colour quad flush with the wall
        (replaces the old solid emissive box; `building_window.gdshader` draws the
        interior, frame, reflections and dirt from these channels).

        - winding: outward CCW for the face normal `n` (u_dir = n x UP)
        - UV = (u 0..1 across the pane, h / 2) — the shader reads UV.y > 0.5 as
          "window quad" and recovers the pane height in metres
        - COLOR = (seed, (style + 0.5) / 4, v01 [0 bottom / 1 top], 1)
        """
        n = np.array([0.0, sgn, 0.0]) if along_x else np.array([sgn, 0.0, 0.0])
        udir = np.array([n[1], -n[0], 0.0])            # n x UP
        up = np.array([0.0, 0.0, 1.0])
        c = np.array([cx, cy, zc], dtype=np.float64)
        p0 = c - udir * (w * 0.5) - up * (h * 0.5)
        p1 = p0 + up * h
        p2 = p1 + udir * w
        p3 = p0 + udir * w
        uv_v = h * 0.5
        st = (style + 0.5) * 0.25
        uvs = [(0.0, uv_v), (0.0, uv_v), (1.0, uv_v), (1.0, uv_v)]
        cols = [(seed, st, 0.0, 1.0), (seed, st, 1.0, 1.0),
                (seed, st, 1.0, 1.0), (seed, st, 0.0, 1.0)]
        self.quad([tuple(p0), tuple(p1), tuple(p2), tuple(p3)], mat, uvs, cols)

    def mesh(self, name, sharp=35.0):
        # force the UVMap / "Col" layers on every city mesh: the window shader reads them
        # as data channels and a missing layer would silently fall back to a flat colour
        return self.mb.to_mesh(name, mats=[P.material(m) for m in self.mats], sharp_angle=sharp,
                               force_uv=True, force_color=True)


# --------------------------------------------------------------------------
# Block pads (with the corner cut on the four R 22 street corners)
# --------------------------------------------------------------------------
def _corner_cuts(tr):
    """Blocks whose pad is cut back around a street-level fillet arc (shared with
    layout.pad_on, so street props never stand in a cut-out corner)."""
    return L.corner_cuts()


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
def _cell_window(rng, occ, prev_lit, tone, bright_p=0.42):
    """One window cell of a face row: dark, dim, bright or TV glow.

    `occ` is the floor's occupancy (0 = empty floor); the lit probability is scaled by
    whether the previous cell on the row was lit (Markov chain), so lit rooms come in
    runs with dark gaps between them instead of an even checkerboard.  ``tone`` is the
    floor's dominant colour temperature.  Returns (material | None, kind) with kind in
    ("off", "dim", "bright", "tv"); an off cell gets the dark-glass pane.
    """
    p = occ * (1.45 if prev_lit else 0.55)
    if rng.random() >= p:
        return None, "off"
    r = rng.random()
    if r < 0.07:
        return WIN_TV, "tv"                         # TV / monitor glow, bluish and soft
    if r < 0.86:
        base, dim = WIN_TONES[tone]
    else:
        base, dim = WIN_TONES[int(rng.integers(0, len(WIN_TONES)))]
    if rng.random() < bright_p:
        return base, "bright"
    return dim, "dim"


def _win_style(rng, kind, styles):
    """Interior style for a cell: a TV cell is always a lamp-lit room, otherwise one of
    the caller's style set (office floors lean blinds, apartments lean curtains)."""
    if kind == "tv":
        return WIN_STYLE_ROOM
    return styles[int(rng.integers(0, len(styles)))]


def _banded_body(g, sx, sy, base_z, top_z, floor_h, rng, body_mat, segs=2, lit=0.82,
                 margin=1.8, glow_top=None, fins=0, belt_every=4, gap=0.62):
    """Body box with corner piers, a full curtain-wall grid of window quads on every floor
    of all four faces, a dark spandrel line at every floor, optional vertical mullion fins
    and belt courses every few floors.

    Every cell is a UV + vertex-colour quad (`_Geo.window`): lit cells pick dim / bright /
    TV glow on a per-face Markov chain, unlit cells get the dark-glass pane so the daytime
    facade reads as a glass curtain wall instead of bare wall.  Blind / curtain / ceiling
    lamp / frame detail is drawn in `building_window.gdshader` (no overlay geometry).
    `segs` sets the density (2 -> 12 cells per face, 3 -> 18)."""
    h = top_z - base_z
    g.box((0.0, 0.0, base_z + h * 0.5), (sx, sy, h), body_mat)
    for ax in (-1.0, 1.0):
        for ay in (-1.0, 1.0):
            g.box((ax * sx * 0.5, ay * sy * 0.5, base_z + h * 0.5), (1.5, 1.5, h), "City_Concrete_Dark")
    if fins > 0:
        fin_mat = "City_Concrete_Light" if body_mat != "City_Concrete_Light" else "City_Concrete"
        for span, along_x, off in ((sx, True, sy * 0.5), (sy, False, sx * 0.5)):
            for sgn in (-1.0, 1.0):
                for k in range(fins):
                    c = (-0.5 + (k + 0.5) / fins) * (span - 2.4)
                    if along_x:
                        g.box((c, sgn * (off + 0.12), base_z + h * 0.5), (0.34, 0.48, h), fin_mat)
                    else:
                        g.box((sgn * (off + 0.12), c, base_z + h * 0.5), (0.48, 0.34, h), fin_mat)
    ncell = max(6, int(segs * 6))
    faces = (
        (sx, True, -1.0, sy * 0.5),
        (sx, True, 1.0, sy * 0.5),
        (sy, False, -1.0, sx * 0.5),
        (sy, False, 1.0, sx * 0.5),
    )
    z = base_z + 0.9
    while z + floor_h * 0.85 <= top_z:
        zc = z + floor_h * 0.46
        bh = floor_h * 0.46
        dark_floor = rng.random() > lit
        occ = 0.0 if dark_floor else float(rng.uniform(0.55, 1.0)) * lit * 0.78
        tone = int(rng.integers(0, len(WIN_TONES)))
        for span, along_x, sgn, off in faces:
            usable = span - 2.0 * margin
            # dark spandrel shadow line at the floor boundary
            if along_x:
                g.box((0.0, sgn * (off + 0.04), z - floor_h * 0.05), (usable + 1.2, 0.10, 0.18),
                      "City_Concrete_Dark")
            else:
                g.box((sgn * (off + 0.04), 0.0, z - floor_h * 0.05), (0.10, usable + 1.2, 0.18),
                      "City_Concrete_Dark")
            cw = usable / ncell
            ww = max(0.7, cw - gap)
            prev = False
            for k in range(ncell):
                c = -usable * 0.5 + (k + 0.5) * cw
                mat, kind = _cell_window(rng, occ, prev, tone)
                prev = kind != "off"
                style = _win_style(rng, kind, WIN_STYLES_OFFICE)
                seed = float(rng.random())
                if along_x:
                    g.window(c, sgn * (off + 0.07), zc, ww, bh, True, sgn,
                             mat or WIN_DARK, seed, style)
                else:
                    g.window(sgn * (off + 0.07), c, zc, ww, bh, False, sgn,
                             mat or WIN_DARK, seed, style)
        z += floor_h
    if belt_every:
        zb = base_z + floor_h * belt_every
        while zb < top_z - 1.0:
            g.box((0.0, 0.0, zb), (sx + 0.32, sy + 0.32, 0.28), "City_Concrete_Dark")
            zb += floor_h * belt_every
    if glow_top:
        g.box((0.0, 0.0, top_z - 0.5), (sx + 0.34, sy + 0.34, 0.9), glow_top)


def _punched_windows(g, sx, sy, base_z, top_z, floor_h, rng, body_mat="City_Concrete",
                     pitch=3.5, win_w=1.6, win_h=1.45, lit=0.82, margin=2.4):
    """Punched concrete block: the body box + corner piers, then individual windows in a
    grid on all four faces — a dark reveal plate, the pane as a UV + vertex-colour quad
    (lit dim / bright / TV glow, or the dark-glass pane when the room is off) and a
    projecting sill under every row.  Interior detail (blinds / curtains / frame) comes
    from building_window.gdshader."""
    h = top_z - base_z
    g.box((0.0, 0.0, base_z + h * 0.5), (sx, sy, h), body_mat)
    for ax in (-1.0, 1.0):
        for ay in (-1.0, 1.0):
            g.box((ax * sx * 0.5, ay * sy * 0.5, base_z + h * 0.5), (1.5, 1.5, h),
                  "City_Concrete_Dark")
    z = base_z + 1.15
    faces = ((sx, True, -1.0, sy * 0.5), (sx, True, 1.0, sy * 0.5),
             (sy, False, -1.0, sx * 0.5), (sy, False, 1.0, sx * 0.5))
    while z + win_h <= top_z - 1.0:
        dark_floor = rng.random() > lit
        occ = 0.0 if dark_floor else float(rng.uniform(0.55, 1.0)) * lit * 0.80
        tone = int(rng.integers(0, len(WIN_TONES)))
        zc = z + win_h * 0.5
        for span, along_x, sgn, off in faces:
            usable = span - 2.0 * margin
            n = int(usable // pitch)
            if n < 1:
                continue
            total_w = n * win_w + (n - 1) * (pitch - win_w)
            c0 = -total_w * 0.5 + win_w * 0.5
            # projecting sill ledge under the window row (catches the sun in daylight)
            if along_x:
                g.box((0.0, sgn * (off + 0.09), z - 0.09), (total_w + 0.9, 0.18, 0.19),
                      "City_Concrete_Dark")
            else:
                g.box((sgn * (off + 0.09), 0.0, z - 0.09), (0.18, total_w + 0.9, 0.19),
                      "City_Concrete_Dark")
            prev = False
            for k in range(n):
                c = c0 + k * pitch
                mat, kind = _cell_window(rng, occ, prev, tone)
                prev = kind != "off"
                style = _win_style(rng, kind, WIN_STYLES_HOME)
                seed = float(rng.random())
                if along_x:
                    g.box((c, sgn * (off + 0.01), zc), (win_w + 0.30, 0.08, win_h + 0.30),
                          "City_Sign_Dark")
                    g.window(c, sgn * (off + 0.11), zc, win_w, win_h, True, sgn,
                             mat or WIN_DARK, seed, style)
                else:
                    g.box((sgn * (off + 0.01), c, zc), (0.08, win_w + 0.30, win_h + 0.30),
                          "City_Sign_Dark")
                    g.window(sgn * (off + 0.11), c, zc, win_w, win_h, False, sgn,
                             mat or WIN_DARK, seed, style)
        z += floor_h


def _balcony_window(rng):
    """Balcony door glazing: dark glass, dim / bright window tone or rare TV glow.
    Returns (material, style)."""
    r = rng.random()
    if r < 0.34:
        return WIN_DARK, WIN_STYLE_CURTAIN
    if r < 0.43:
        return WIN_TV, WIN_STYLE_ROOM
    base, dim = WIN_TONES[int(rng.choice([0, 0, 0, 1, 1, 2]))]
    style = WIN_STYLES_HOME[int(rng.integers(0, len(WIN_STYLES_HOME)))]
    return (base if rng.random() < 0.40 else dim), style


def _balconies(g, sx, sy, base_z, top_z, floor_h, rng, face=None):
    """Stacked apartment balconies with solid parapets on one face."""
    if face is None:
        face = int(rng.integers(0, 4))
    depth = 0.85
    z = base_z + floor_h
    while z + 1.6 <= top_z - 0.4:
        if rng.random() < 0.86:
            if face < 2:
                sgn = 1.0 if face == 0 else -1.0
                span = sy - 4.0
                g.box((sgn * (sx * 0.5 + depth * 0.5), 0.0, z + 0.07), (depth, span, 0.14), "City_Concrete_Light")
                g.box((sgn * (sx * 0.5 + depth - 0.05), 0.0, z + 0.58), (0.08, span, 0.88), "City_Concrete_Dark")
                dw = min(span - 1.2, 2.4)
                mat, style = _balcony_window(rng)
                dc = float(rng.uniform(-0.2, 0.2)) * max(0.0, span - dw - 1.0)
                g.window(sgn * (sx * 0.5 + 0.07), dc, z + 1.05, dw, 1.50, False, sgn,
                         mat, float(rng.random()), style)
            else:
                sgn = 1.0 if face == 2 else -1.0
                span = sx - 4.0
                g.box((0.0, sgn * (sy * 0.5 + depth * 0.5), z + 0.07), (span, depth, 0.14), "City_Concrete_Light")
                g.box((0.0, sgn * (sy * 0.5 + depth - 0.05), z + 0.58), (span, 0.08, 0.88), "City_Concrete_Dark")
                dw = min(span - 1.2, 2.4)
                mat, style = _balcony_window(rng)
                dc = float(rng.uniform(-0.2, 0.2)) * max(0.0, span - dw - 1.0)
                g.window(dc, sgn * (sy * 0.5 + 0.07), z + 1.05, dw, 1.50, True, sgn,
                         mat, float(rng.random()), style)
        z += floor_h


def _roof(g, sx, sy, top_z, rng, plant=True, tank=True):
    """Parapet rim + mechanical penthouse with louvres + roof plant + water tank."""
    for sgn in (-1.0, 1.0):
        g.box((0.0, sgn * (sy * 0.5 - 0.25), top_z + 0.5), (sx, 0.5, 1.0), "City_Concrete_Dark")
        g.box((sgn * (sx * 0.5 - 0.25), 0.0, top_z + 0.5), (0.5, sy, 1.0), "City_Concrete_Dark")
    if plant:
        pw = min(12.0, max(4.0, sx * 0.32))
        pd = min(10.0, max(3.6, sy * 0.28))
        px = float(rng.uniform(-0.5, 0.5)) * max(0.0, sx - pw - 5.0)
        py = float(rng.uniform(-0.5, 0.5)) * max(0.0, sy - pd - 5.0)
        ph = float(rng.uniform(2.6, 3.6))
        g.box((px, py, top_z + ph * 0.5), (pw, pd, ph), "City_Roof")
        g.box((px, py, top_z + ph + 0.12), (pw + 0.5, pd + 0.5, 0.24), "City_Concrete_Dark")
        nl = max(2, int(pd // 1.6))
        for k in range(nl):                       # louvre slats on the +x face
            zz = top_z + 0.7 + k * 0.6
            if zz < top_z + ph - 0.2:
                g.box((px + pw * 0.5 + 0.04, py, zz), (0.10, pd * 0.72, 0.22), "City_Sign_Dark")
        # stair bulkhead
        g.box((px - pw * 0.5 - 1.6, py - pd * 0.3, top_z + 1.1), (2.6, 2.4, 2.2), "City_Concrete_Light")
        g.box((px - pw * 0.5 - 1.6, py - pd * 0.3 - 1.22, top_z + 0.9), (1.0, 0.08, 1.8), "City_Sign_Dark")
        # roof AC boxes
        for _ in range(1 + int(rng.integers(0, 3))):
            w = float(rng.uniform(2.4, 4.6))
            d = float(rng.uniform(1.8, 3.2))
            ax = float(rng.uniform(-0.5, 0.5)) * max(0.0, sx - w - 4.0)
            ay = float(rng.uniform(-0.5, 0.5)) * max(0.0, sy - d - 4.0)
            g.box((ax, ay, top_z + 0.7), (w, d, 1.4), "City_Steel")
            g.cyl((ax, ay, top_z + 1.4), (ax, ay, top_z + 1.55), min(w, d) * 0.28, sides=8, mat="City_Sign_Dark")
    if tank:
        r = min(2.0, max(1.2, min(sx, sy) * 0.075))
        tx = float(rng.uniform(-0.5, 0.5)) * max(0.0, sx - 2 * r - 4.0)
        ty = float(rng.uniform(-0.5, 0.5)) * max(0.0, sy - 2 * r - 4.0)
        for ox in (-1.0, 1.0):
            for oy in (-1.0, 1.0):
                g.box((tx + ox * r * 0.55, ty + oy * r * 0.55, top_z + 0.75), (0.22, 0.22, 1.5), "City_Steel")
        g.cyl((tx, ty, top_z + 1.5), (tx, ty, top_z + 1.5 + 2.4 * r), r, r, sides=10, mat="City_Roof")
        g.cyl((tx, ty, top_z + 1.5 + 2.4 * r), (tx, ty, top_z + 1.9 + 2.4 * r), r * 0.9, r * 0.2, sides=10,
              mat="City_Steel")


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


def _billboard(g, sx, sy, top_z, rng):
    """Roof billboard facing +-X (one lit screen panel in a dark frame)."""
    w, h = 12.0, 5.2
    zc = top_z + 3.6
    sgn = 1.0 if rng.random() < 0.5 else -1.0
    for dy in (-w * 0.34, w * 0.34):
        g.box((0.0, dy, top_z + 1.6), (0.5, 0.5, 3.2), "City_Steel")
    g.box((sgn * 0.35, 0.0, zc), (0.35, w + 1.0, h + 0.6), "City_Sign_Dark")
    g.box((sgn * 0.55, 0.0, zc), (0.20, w, h), SCREEN_MATS[int(rng.integers(0, len(SCREEN_MATS)))])


def _shop_bays(g, span, along_x, sgn, off, rng, z0=1.0, bay_h=2.35, margin=1.5,
               pitch=5.2, gap=1.1, sign_p=0.30, sign_z=None):
    """Row of separate shopfront bays replacing the old single glowing band: each bay is
    its own storefront glazing quad (dark glass / dim / bright, warm / cool / white) with a
    dark pier gap between neighbours, and a few small neon sign boards over the bays.
    The storefront interior (shelves, ceiling spots, door frame) is drawn by
    building_window.gdshader (style 3)."""
    usable = span - 2.0 * margin
    n = max(1, int(round((usable + gap) / pitch)))
    p = (usable + gap) / n
    bw = p - gap
    total = n * p - gap
    c0 = -total * 0.5 + bw * 0.5
    zc = z0 + bay_h * 0.5
    for k in range(n):
        c = c0 + k * p
        if rng.random() < 0.24:
            mat = WIN_DARK                        # closed / dark shop
        else:
            base, dim = WIN_TONES[int(rng.choice([0, 0, 0, 1, 1, 2]))]
            mat = base if rng.random() < 0.46 else dim
        sign = (sign_z is not None and rng.random() < sign_p)
        sw = min(bw * 0.78, 3.4)
        seed = float(rng.random())
        if along_x:
            g.window(c, sgn * (off + 0.08), zc, bw, bay_h, True, sgn, mat, seed, WIN_STYLE_SHOP)
            if sign:
                g.box((c, sgn * (off + 0.10), sign_z), (sw, 0.12, 0.42),
                      NEON_MATS[int(rng.integers(0, len(NEON_MATS)))])
        else:
            g.window(sgn * (off + 0.08), c, zc, bw, bay_h, False, sgn, mat, seed, WIN_STYLE_SHOP)
            if sign:
                g.box((sgn * (off + 0.10), c, sign_z), (0.12, sw, 0.42),
                      NEON_MATS[int(rng.integers(0, len(NEON_MATS)))])


def _podium(g, sx, sy, h0, rng, shopfront=True):
    """Two-storey retail podium: wider than the shaft, a row of separate shop bays on all
    four faces (with a few neon boards), projecting cornice and an entrance canopy with a
    neon edge."""
    w, d = sx + 3.2, sy + 3.2
    g.box((0.0, 0.0, h0 * 0.5), (w, d, h0), "City_Concrete_Dark")
    g.box((0.0, 0.0, h0 + 0.22), (w + 1.0, d + 1.0, 0.44), "City_Concrete_Light")
    if shopfront:
        for sgn in (-1.0, 1.0):
            _shop_bays(g, w, True, sgn, d * 0.5, rng, z0=1.0, bay_h=2.35, sign_z=3.56)
            _shop_bays(g, d, False, sgn, w * 0.5, rng, z0=1.0, bay_h=2.35, sign_z=3.56)
        g.box((w * 0.5 + 1.1, 0.0, h0 - 0.9), (2.2, d * 0.42, 0.26), "City_Steel")
        g.box((w * 0.5 + 2.15, 0.0, h0 - 0.9), (0.12, d * 0.44, 0.34), "City_Neon_Cyan")
        # awning strips over the shop band
        for sgn in (-1.0, 1.0):
            g.box((0.0, sgn * (d * 0.5 + 0.45), 3.85), (w - 4.0, 0.85, 0.12), "City_Sign_Dark")
            g.box((sgn * (w * 0.5 + 0.45), 0.0, 3.85), (0.85, d - 4.0, 0.12), "City_Sign_Dark")


def _sign_stack(g, sx, sy, rng, count=3, z0=5.2):
    """Vertical stack of small projecting neon signs on one corner of the facade."""
    face = int(rng.integers(0, 4))
    z = z0
    for _ in range(count):
        hgt = float(rng.uniform(1.3, 2.4))
        neon = NEON_MATS[int(rng.integers(0, len(NEON_MATS)))]
        if face < 2:
            sgn = 1.0 if face == 0 else -1.0
            y = sgn * (sy * 0.5 - 1.5)
            x = sgn * (sx * 0.5 + 0.75)
            g.box((x, y, z + hgt * 0.5), (1.3, 0.26, hgt), "City_Sign_Dark")
            g.box((x + sgn * 0.04, y, z + hgt * 0.5), (1.06, 0.40, hgt - 0.26), neon)
        else:
            sgn = 1.0 if face == 2 else -1.0
            x = sgn * (sx * 0.5 - 1.5)
            y = sgn * (sy * 0.5 + 0.75)
            g.box((x, y, z + hgt * 0.5), (0.26, 1.3, hgt), "City_Sign_Dark")
            g.box((x, y + sgn * 0.04, z + hgt * 0.5), (0.40, 1.06, hgt - 0.26), neon)
        z += hgt + float(rng.uniform(0.4, 1.2))


def _archetypes():
    rng = np.random.default_rng(2026)
    arch = []

    def add(kind, name, sx, sy, h, body, floor_h, segs=2, antenna=False, setback=False,
            blades=0, sign_stack=0, billboard=False, shopfront=True, podium=True,
            glow_top=None, lit=0.82, fins=0, punched=False, balconies=False,
            pitch=3.5, win_w=1.6, win_h=1.45, tank=True, bleed=None):
        g = _Geo()
        base = 4.6
        if podium:
            _podium(g, sx, sy, base, rng, shopfront=shopfront)
        else:
            g.box((0.0, 0.0, base * 0.5), (sx + 0.8, sy + 0.8, base), "City_Concrete_Dark")

        def shaft(ax, ay, z0, z1, top_glow=None):
            if punched:
                _punched_windows(g, ax, ay, z0, z1, floor_h, rng, body, pitch, win_w, win_h,
                                 lit=lit)
            else:
                _banded_body(g, ax, ay, z0, z1, floor_h, rng, body, segs, lit=lit,
                             glow_top=top_glow, fins=fins)

        if setback:
            z_mid = base + (h - base) * 0.60
            shaft(sx, sy, base, z_mid)
            _roof(g, sx, sy, z_mid, rng, plant=False, tank=False)
            ux, uy = sx * 0.72, sy * 0.72
            shaft(ux, uy, z_mid, h, top_glow=glow_top)
            _roof(g, ux, uy, h, rng, plant=True, tank=tank)
            rx, ry = ux, uy
        else:
            shaft(sx, sy, base, h, top_glow=glow_top)
            _roof(g, sx, sy, h, rng, plant=True, tank=tank)
            rx, ry = sx, sy
        if balconies:
            _balconies(g, rx, ry, base, h, floor_h, rng)
        if antenna:
            _antenna(g, h, rng)
        for _ in range(blades):
            _blade(g, rx, ry, rng)
        if sign_stack:
            _sign_stack(g, rx, ry, rng, count=sign_stack)
        if billboard:
            _billboard(g, rx, ry, h, rng)
        if bleed is None:
            bleed = 2.6 if podium else 1.8
        arch.append(dict(kind=kind, mesh=g.mesh(name), sx=sx, sy=sy, h=h, bleed=bleed))

    # towers (18..34 floors): curtain-wall shafts with mullion fins, retail podiums
    add("tower", "City_Bldg_Tower_1", 34.0, 34.0, 118.0, "City_Glass_Blue", 3.7, 2,
        antenna=True, fins=3, blades=2, lit=0.80)
    add("tower", "City_Bldg_Tower_2", 38.0, 30.0, 92.0, "City_Concrete", 3.6, 3,
        punched=True, billboard=True, blades=1, pitch=3.8, win_w=1.75, win_h=1.50, lit=0.78)
    add("tower", "City_Bldg_Tower_3", 30.0, 30.0, 142.0, "City_Glass", 3.8, 2,
        antenna=True, fins=4, glow_top="City_Tower_Cyan", lit=0.76)
    add("tower", "City_Bldg_Tower_4", 36.0, 32.0, 80.0, "City_Concrete_Light", 3.6, 3,
        punched=True, billboard=True, blades=2, pitch=3.9, win_w=1.80, win_h=1.50, lit=0.80)
    add("tower", "City_Bldg_Tower_5", 30.0, 28.0, 104.0, "City_Glass_Blue", 3.7, 2,
        antenna=True, setback=True, fins=2, blades=1, lit=0.78)
    # mid-rises (8..14 floors): punched concrete / finned glass / balconied apartments
    add("mid", "City_Bldg_Mid_1", 34.0, 28.0, 46.0, "City_Concrete", 3.8, 2,
        punched=True, blades=1, sign_stack=2, lit=0.84)
    add("mid", "City_Bldg_Mid_2", 32.0, 30.0, 40.0, "City_Concrete_Light", 3.8, 2,
        punched=True, balconies=True, sign_stack=2, lit=0.82)
    add("mid", "City_Bldg_Mid_3", 36.0, 28.0, 52.0, "City_Glass", 3.9, 2,
        fins=3, billboard=True, blades=1, lit=0.80)
    add("mid", "City_Bldg_Mid_4", 30.0, 28.0, 36.0, "City_Concrete", 3.8, 3,
        punched=True, balconies=True, sign_stack=3, lit=0.84)
    add("mid", "City_Bldg_Mid_5", 34.0, 26.0, 44.0, "City_Concrete_Dark", 3.8, 2,
        fins=3, billboard=True, sign_stack=2, glow_top="City_Tower_Orange", lit=0.82)
    # low blocks (3..5 floors, glowing shop pods, dense signage)
    add("low", "City_Bldg_Low_1", 32.0, 26.0, 17.0, "City_Concrete", 4.0, 2,
        punched=True, blades=2, pitch=3.6, win_w=1.70, win_h=1.55, lit=0.86)
    add("low", "City_Bldg_Low_2", 28.0, 24.0, 14.0, "City_Concrete_Light", 4.0, 2,
        punched=True, blades=1, sign_stack=2, pitch=3.4, win_w=1.55, win_h=1.50, lit=0.86)
    add("low", "City_Bldg_Low_3", 34.0, 28.0, 20.0, "City_Concrete_Dark", 4.0, 3,
        punched=True, blades=3, sign_stack=2, pitch=3.8, win_w=1.70, win_h=1.55, lit=0.84)
    add("low", "City_Bldg_Low_4", 24.0, 24.0, 12.0, "City_Concrete", 3.8, 2,
        punched=True, sign_stack=2, pitch=3.2, win_w=1.50, win_h=1.50, lit=0.86)
    add("low", "City_Bldg_Low_5", 36.0, 26.0, 18.0, "City_Concrete_Light", 4.0, 2,
        punched=True, billboard=True, blades=2, pitch=3.8, win_w=1.70, win_h=1.55, lit=0.85)
    add("low", "City_Bldg_Low_6", 30.0, 22.0, 15.0, "City_Concrete_Dark", 4.0, 2,
        punched=True, sign_stack=3, blades=1, pitch=3.4, win_w=1.55, win_h=1.50, lit=0.86)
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


def build_buildings(tr, arch=None):
    info = {"buildings": 0, "plots": 0, "skipped_route": 0, "skipped_empty": 0, "by_kind": {}}
    if arch is None:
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
        hx = (a["sx"] if rot % 2 == 0 else a["sy"]) + 2.0 * a["bleed"]
        hy = (a["sy"] if rot % 2 == 0 else a["sx"]) + 2.0 * a["bleed"]
        jx = float(rng.uniform(-1.0, 1.0)) * max(0.0, 0.5 * (pl["pw"] - hx) - 2.5)
        jy = float(rng.uniform(-1.0, 1.0)) * max(0.0, 0.5 * (pl["ph"] - hy) - 2.5)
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
# Outer perimeter ring: raised sidewalk plinth + a ring of buildings
# --------------------------------------------------------------------------
def build_outer(tr, arch):
    """Raised perimeter plinth round the outside of the grid + outer building ring.

    Fixes the empty plain beside the outer streets (the start straight's west side was
    bare flat ground) and gives the outer-side street props a real sidewalk to stand on.
    Buildings reuse the `City_Bldg_*` archetype meshes (no extra unique meshes) under
    `City_OuterBldg_###`; every footprint is kept clear of both route layers and stays
    inside the fine terrain rectangle.
    """
    info = {"pad_rects": 0, "plots": 0, "buildings": 0, "skipped_route": 0, "skipped_empty": 0, "by_kind": {}}
    mb = C.MB()
    for x0, x1, y0, y1 in L.outer_pad_rects():
        mb.box((0.5 * (x0 + x1), 0.5 * (y0 + y1), 0.5 * (L.PAD_Z + PAD_BOTTOM)),
               (x1 - x0, y1 - y0, L.PAD_Z - PAD_BOTTOM), mat=0)
        info["pad_rects"] += 1
    mb.build("City_Outer_Pads", "Props", [P.material("City_Pave")], sharp_angle=35)

    rng = np.random.default_rng(5151)
    plots = L.outer_plots()
    info["plots"] = len(plots)
    picks = []
    for pl in plots:
        if rng.random() < 0.14:
            info["skipped_empty"] += 1
            continue
        # lower, more residential ring: mostly mid / low with the odd tower
        r = rng.random()
        kind = "tower" if r < 0.20 else ("mid" if r < 0.64 else "low")
        pool = [a for a in arch if a["kind"] == kind]
        a = pool[int(rng.integers(0, len(pool)))]
        rot = int(rng.integers(0, 4))
        hx = (a["sx"] if rot % 2 == 0 else a["sy"]) + 2.0 * a["bleed"]
        hy = (a["sy"] if rot % 2 == 0 else a["sx"]) + 2.0 * a["bleed"]
        jx = float(rng.uniform(-1.0, 1.0)) * max(0.0, 0.5 * (pl["pw"] - hx) - OUTER_CLEAR_MARGIN)
        jy = float(rng.uniform(-1.0, 1.0)) * max(0.0, 0.5 * (pl["ph"] - hy) - OUTER_CLEAR_MARGIN)
        picks.append(dict(a=a, rot=rot, bx=pl["px"] + jx, by=pl["py"] + jy, hx=hx, hy=hy,
                          zs=float(rng.uniform(0.82, 1.10))))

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
        C.instance("City_OuterBldg_%03d" % n, p["a"]["mesh"], (p["bx"], p["by"], L.PAD_Z - 0.06),
                   rot_z=p["rot"] * 0.5 * math.pi, scale=(1.0, 1.0, p["zs"]), coll_name="Props")
        info["buildings"] += 1
        info["by_kind"][p["a"]["kind"]] = info["by_kind"].get(p["a"]["kind"], 0) + 1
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
    arch = _archetypes()
    info["buildings"] = build_buildings(tr, arch)
    info["outer"] = build_outer(tr, arch)
    info["skyline"] = build_skyline(tr)
    return info
