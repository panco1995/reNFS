"""City building kit: geometry helper, procedural window quads and 16 building archetypes.

Extracted from source/maps/tokyo/scripts/city.py so any map with a street grid can
`import city_kit` and get the same buildings without copying code.  No map layout lives
here: the map supplies plot positions, rotations, heights-to-ground and clearance checks
(`build_buildings` / `build_outer` stay in the map's own city script).

Everything uses the `City_*` materials from palette.py (windows, neon, concrete, roof,
steel, screen, glass); Godot's `MapMaterials.WINDOW` table swaps the `City_Window_*`
materials for `building_window.gdshader`.

Window data contract (Blender -> Godot, checked by tools/test_model_map.gd):

  - every window pane is a 2-triangle quad flush with the wall (`Geo.window`), not a
    solid box; the pane's mesh must carry a UV layer and a `Col` colour layer
    (`Geo.mesh()` calls `blender_kit.MB.to_mesh(..., force_uv=True, force_color=True)`)
  - UV = (u 0..1 across the pane, h / 2): the shader reads `UV.y > 0.5` as "window quad"
    and recovers the pane height in metres (`UV.y * 2`)
  - COLOR = (seed, (style + 0.5) / 4, v01 [0 bottom / 1 top], 1): seed drives the pane's
    brightness jitter / dirt pattern, COLOR.g picks the interior style
    (0 blinds / 1 curtain / 2 ceiling lamp / 3 storefront shelves)
  - winding: outward CCW for the face normal
  - meshes without those channels (landmark boxes / cylinders) still work: the shader
    falls back to virtual window cells derived from the mesh-local coordinates
"""
import math

import numpy as np

import blender_kit as C
import palette as P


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
class Geo:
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
        (not a solid box; `building_window.gdshader` draws the interior, frame,
        reflections and dirt from these channels).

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
# Window cells (lit pattern + interior style)
# --------------------------------------------------------------------------
def cell_window(rng, occ, prev_lit, tone, bright_p=0.42):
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


def win_style(rng, kind, styles):
    """Interior style for a cell: a TV cell is always a lamp-lit room, otherwise one of
    the caller's style set (office floors lean blinds, apartments lean curtains)."""
    if kind == "tv":
        return WIN_STYLE_ROOM
    return styles[int(rng.integers(0, len(styles)))]


# --------------------------------------------------------------------------
# Building parts
# --------------------------------------------------------------------------
def banded_body(g, sx, sy, base_z, top_z, floor_h, rng, body_mat, segs=2, lit=0.82,
                margin=1.8, glow_top=None, fins=0, belt_every=4, gap=0.62):
    """Body box with corner piers, a full curtain-wall grid of window quads on every floor
    of all four faces, a dark spandrel line at every floor, optional vertical mullion fins
    and belt courses every few floors.

    Every cell is a UV + vertex-colour quad (`Geo.window`): lit cells pick dim / bright /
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
                mat, kind = cell_window(rng, occ, prev, tone)
                prev = kind != "off"
                style = win_style(rng, kind, WIN_STYLES_OFFICE)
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


def fin_gaps(n, fins):
    """Gap indices between window `k` and `k + 1` of a row of `n` windows that get a
    pilaster.  Kept symmetric about the row centre: paired gaps from the outside in, plus
    the centre gap when the gap count is odd and `fins` is odd (an even gap count has no
    centre gap, so it only takes pairs)."""
    gaps = n - 1
    if gaps < 1 or fins < 1:
        return []
    k = min(fins, gaps)
    idxs = []
    if gaps % 2 == 1 and k % 2 == 1:
        idxs.append(gaps // 2)
    need = k // 2
    if need == 0 and not idxs:
        need = 1
    for r in range(need):
        idxs += [r, gaps - 1 - r]
    return sorted(idxs)


def punched_windows(g, sx, sy, base_z, top_z, floor_h, rng, body_mat="City_Concrete",
                    pitch=3.5, win_w=1.6, win_h=1.45, lit=0.82, margin=2.4,
                    fins=0, belt=True):
    """Punched concrete block: the body box + corner piers, then individual windows in a
    grid on all four faces — a dark reveal plate, the pane as a UV + vertex-colour quad
    (lit dim / bright / TV glow, or the dark-glass pane when the room is off), a
    projecting sill under every row and a projecting hood above every window.  On top of
    that the facade gets real relief: a floor-slab belt course under every window row
    (`belt`) and, with `fins > 0`, full-height pilasters in the wall piers between windows
    (`fin_gaps`).  Interior detail (blinds / curtains / frame) comes from
    building_window.gdshader.

    `belt` / `fins` only add trim boxes — they never touch the rng, so the window lit
    pattern and style of a given seed stay identical whatever trim is asked for."""
    h = top_z - base_z
    trim = "City_Concrete" if body_mat == "City_Concrete_Light" else "City_Concrete_Light"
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
        if belt:
            # projecting floor-slab line wrapping the shaft, just below the sill row
            g.box((0.0, 0.0, z - 0.30), (sx + 0.30, sy + 0.30, 0.20), trim)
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
                mat, kind = cell_window(rng, occ, prev, tone)
                prev = kind != "off"
                style = win_style(rng, kind, WIN_STYLES_HOME)
                seed = float(rng.random())
                if along_x:
                    g.box((c, sgn * (off + 0.01), zc), (win_w + 0.30, 0.08, win_h + 0.30),
                          "City_Sign_Dark")
                    g.box((c, sgn * (off + 0.10), z + win_h + 0.10),
                          (win_w + 0.46, 0.24, 0.16), trim)
                    g.window(c, sgn * (off + 0.11), zc, win_w, win_h, True, sgn,
                             mat or WIN_DARK, seed, style)
                else:
                    g.box((sgn * (off + 0.01), c, zc), (0.08, win_w + 0.30, win_h + 0.30),
                          "City_Sign_Dark")
                    g.box((sgn * (off + 0.10), c, z + win_h + 0.10),
                          (0.24, win_w + 0.46, 0.16), trim)
                    g.window(sgn * (off + 0.11), c, zc, win_w, win_h, False, sgn,
                             mat or WIN_DARK, seed, style)
            if fins > 0:
                for j in fin_gaps(n, fins):
                    c = c0 + (j + 0.5) * pitch
                    if along_x:
                        g.box((c, sgn * (off + 0.12), base_z + h * 0.5),
                              (0.34, 0.44, h), trim)
                    else:
                        g.box((sgn * (off + 0.12), c, base_z + h * 0.5),
                              (0.44, 0.34, h), trim)
        z += floor_h


def balcony_window(rng):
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


def balconies(g, sx, sy, base_z, top_z, floor_h, rng, face=None):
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
                mat, style = balcony_window(rng)
                dc = float(rng.uniform(-0.2, 0.2)) * max(0.0, span - dw - 1.0)
                g.window(sgn * (sx * 0.5 + 0.07), dc, z + 1.05, dw, 1.50, False, sgn,
                         mat, float(rng.random()), style)
            else:
                sgn = 1.0 if face == 2 else -1.0
                span = sx - 4.0
                g.box((0.0, sgn * (sy * 0.5 + depth * 0.5), z + 0.07), (span, depth, 0.14), "City_Concrete_Light")
                g.box((0.0, sgn * (sy * 0.5 + depth - 0.05), z + 0.58), (span, 0.08, 0.88), "City_Concrete_Dark")
                dw = min(span - 1.2, 2.4)
                mat, style = balcony_window(rng)
                dc = float(rng.uniform(-0.2, 0.2)) * max(0.0, span - dw - 1.0)
                g.window(dc, sgn * (sy * 0.5 + 0.07), z + 1.05, dw, 1.50, True, sgn,
                         mat, float(rng.random()), style)
        z += floor_h


def roof(g, sx, sy, top_z, rng, plant=True, tank=True):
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


def antenna(g, top_z, rng):
    h = float(rng.uniform(10.0, 15.0))
    g.cyl((0.0, 0.0, top_z), (0.0, 0.0, top_z + h), 0.34, 0.12, mat="City_Steel", sides=6)
    for z in (top_z + h * 0.45, top_z + h * 0.75):
        g.box((0.0, 0.0, z), (1.8, 0.14, 0.14), "City_Steel")
    g.box((0.0, 0.0, top_z + h + 0.35), (0.8, 0.8, 0.7), "City_Beacon_Red")


def blade(g, sx, sy, rng, z_lo=4.5):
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


def billboard(g, sx, sy, top_z, rng):
    """Roof billboard facing +-X (one lit screen panel in a dark frame)."""
    w, h = 12.0, 5.2
    zc = top_z + 3.6
    sgn = 1.0 if rng.random() < 0.5 else -1.0
    for dy in (-w * 0.34, w * 0.34):
        g.box((0.0, dy, top_z + 1.6), (0.5, 0.5, 3.2), "City_Steel")
    g.box((sgn * 0.35, 0.0, zc), (0.35, w + 1.0, h + 0.6), "City_Sign_Dark")
    g.box((sgn * 0.55, 0.0, zc), (0.20, w, h), SCREEN_MATS[int(rng.integers(0, len(SCREEN_MATS)))])


def low_extras(g, sx, sy, base_z, top_z, floor_h, win_h, rng, roof=True):
    """Street-level extras for low blocks, to break up the plain box: 2..3 wall-mounted AC
    condensers tucked in the spandrel bands beside the corner piers (between the window
    rows, never over glass), two corner downpipes, and with `roof` a rooftop signboard
    frame on a 55 % roll — three steel posts, a dark panel facing ±X/±Y and a lit neon
    border along its top and bottom edge."""
    h = top_z - base_z
    row0 = base_z + 1.15
    nband = max(1, int((top_z - row0 - win_h) // floor_h))
    for _ in range(2 + int(rng.integers(0, 2))):
        face = int(rng.integers(0, 4))
        band = int(rng.integers(0, nband))
        zc = row0 + band * floor_h + win_h + 0.42 * (floor_h - win_h)
        ax = 1.0 if rng.random() < 0.5 else -1.0
        if face < 2:
            sgn = 1.0 if face == 0 else -1.0
            x = ax * (sx * 0.5 - 0.95)
            g.box((x, sgn * (sy * 0.5 + 0.20), zc), (0.95, 0.40, 0.64), "City_Steel")
            g.cyl((x, sgn * (sy * 0.5 + 0.40), zc), (x, sgn * (sy * 0.5 + 0.44), zc),
                  0.24, sides=8, mat="City_Sign_Dark")
        else:
            sgn = 1.0 if face == 2 else -1.0
            y = ax * (sy * 0.5 - 0.95)
            g.box((sgn * (sx * 0.5 + 0.20), y, zc), (0.40, 0.95, 0.64), "City_Steel")
            g.cyl((sgn * (sx * 0.5 + 0.40), y, zc), (sgn * (sx * 0.5 + 0.44), y, zc),
                  0.24, sides=8, mat="City_Sign_Dark")
    pipes = ((1.0, 1.0), (-1.0, -1.0)) if rng.random() < 0.5 else ((1.0, -1.0), (-1.0, 1.0))
    for ax, ay in pipes:
        g.box((ax * (sx * 0.5 + 0.07), ay * (sy * 0.5 - 1.05), base_z + h * 0.5),
              (0.14, 0.14, h), "City_Steel")
    if roof and rng.random() < 0.55:
        along_x = rng.random() < 0.5
        sgn = 1.0 if rng.random() < 0.5 else -1.0
        span = sx if along_x else sy
        sw = min(9.5, max(4.5, span * 0.5))
        sh = 2.3
        zb = top_z + 1.5
        off = (sy if along_x else sx) * 0.5 - 1.15
        neon = NEON_MATS[int(rng.integers(0, len(NEON_MATS)))]
        pz = top_z + (zb - top_z + sh) * 0.5
        for t in (-0.42, 0.0, 0.42):
            if along_x:
                g.box((t * sw, sgn * off, pz), (0.22, 0.22, zb - top_z + sh), "City_Steel")
            else:
                g.box((sgn * off, t * sw, pz), (0.22, 0.22, zb - top_z + sh), "City_Steel")
        zc = zb + sh * 0.5
        if along_x:
            g.box((0.0, sgn * off, zc), (sw, 0.24, sh), "City_Sign_Dark")
            for zz in (zb + sh + 0.02, zb - 0.02):
                g.box((0.0, sgn * (off + 0.04), zz), (sw + 0.10, 0.30, 0.14), neon)
        else:
            g.box((sgn * off, 0.0, zc), (0.24, sw, sh), "City_Sign_Dark")
            for zz in (zb + sh + 0.02, zb - 0.02):
                g.box((sgn * (off + 0.04), 0.0, zz), (0.30, sw + 0.10, 0.14), neon)


def shop_bays(g, span, along_x, sgn, off, rng, z0=0.32, bay_h=2.56, margin=1.5,
              pitch=5.2, gap=1.1, sign_p=0.30, sign_z=None, frame=True):
    """Row of separate shopfront bays: each bay is its own storefront glazing quad (dark
    glass / dim / bright, warm / cool / white) with a dark pier gap between neighbours, and
    a few small neon sign boards over the bays.  The storefront interior (shelves, ceiling
    spots, door frame) is drawn by building_window.gdshader (style 3).

    With `frame` every bay also gets real street-level relief: two metal jambs, a centre
    mullion, a roller-shutter housing over the glazing and a 0.12 m entrance step at the
    pavement line.  The default sill `z0` sits just above the kerb so the shopfront now
    reaches down to the street instead of floating a metre up a blank plinth."""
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
            if frame:
                for jx in (-1.0, 1.0):
                    g.box((c + jx * (bw * 0.5 + 0.02), sgn * (off + 0.12), zc),
                          (0.16, 0.26, bay_h + 0.12), "City_Steel")
                g.box((c, sgn * (off + 0.08), zc), (0.09, 0.22, bay_h), "City_Steel")
                g.box((c, sgn * (off + 0.12), z0 + bay_h + 0.12), (bw + 0.26, 0.32, 0.24),
                      "City_Steel")
                g.box((c, sgn * (off + 0.20), z0 - 0.20), (bw + 0.34, 0.44, 0.12),
                      "City_Concrete")
        else:
            g.window(sgn * (off + 0.08), c, zc, bw, bay_h, False, sgn, mat, seed, WIN_STYLE_SHOP)
            if sign:
                g.box((sgn * (off + 0.10), c, sign_z), (0.12, sw, 0.42),
                      NEON_MATS[int(rng.integers(0, len(NEON_MATS)))])
            if frame:
                for jx in (-1.0, 1.0):
                    g.box((sgn * (off + 0.12), c + jx * (bw * 0.5 + 0.02), zc),
                          (0.26, 0.16, bay_h + 0.12), "City_Steel")
                g.box((sgn * (off + 0.08), c, zc), (0.22, 0.09, bay_h), "City_Steel")
                g.box((sgn * (off + 0.12), c, z0 + bay_h + 0.12), (0.32, bw + 0.26, 0.24),
                      "City_Steel")
                g.box((sgn * (off + 0.20), c, z0 - 0.20), (0.44, bw + 0.34, 0.12),
                      "City_Concrete")


def podium(g, sx, sy, h0, rng, shopfront=True):
    """Two-storey retail podium: wider than the shaft, a row of separate shop bays on all
    four faces (with a few neon boards), a moulded cornice with a dark coping line on top
    and an entrance canopy with a neon edge."""
    w, d = sx + 3.2, sy + 3.2
    g.box((0.0, 0.0, h0 * 0.5), (w, d, h0), "City_Concrete_Dark")
    # lower cornice step, light cornice slab, dark coping band on top (three relief lines)
    g.box((0.0, 0.0, h0 - 0.09), (w + 0.58, d + 0.58, 0.18), "City_Concrete")
    g.box((0.0, 0.0, h0 + 0.22), (w + 1.0, d + 1.0, 0.44), "City_Concrete_Light")
    g.box((0.0, 0.0, h0 + 0.50), (w + 1.16, d + 1.16, 0.12), "City_Concrete_Dark")
    if shopfront:
        for sgn in (-1.0, 1.0):
            shop_bays(g, w, True, sgn, d * 0.5, rng, sign_z=3.56)
            shop_bays(g, d, False, sgn, w * 0.5, rng, sign_z=3.56)
        g.box((w * 0.5 + 1.1, 0.0, h0 - 0.9), (2.2, d * 0.42, 0.26), "City_Steel")
        g.box((w * 0.5 + 2.15, 0.0, h0 - 0.9), (0.12, d * 0.44, 0.34), "City_Neon_Cyan")
        # two posts carrying the entrance canopy down to the pavement
        for py in (-1.0, 1.0):
            g.box((w * 0.5 + 2.0, py * d * 0.18, 1.815), (0.14, 0.14, 3.51), "City_Steel")
        # awning strips over the shop band, each on a pair of steel brackets
        for sgn in (-1.0, 1.0):
            g.box((0.0, sgn * (d * 0.5 + 0.45), 3.85), (w - 4.0, 0.85, 0.12), "City_Sign_Dark")
            g.box((sgn * (w * 0.5 + 0.45), 0.0, 3.85), (0.85, d - 4.0, 0.12), "City_Sign_Dark")
            for t in (-0.32, 0.32):
                g.beam((t * (w - 4.0), sgn * (d * 0.5 + 0.03), 3.15),
                       (t * (w - 4.0), sgn * (d * 0.5 + 0.78), 3.80), 0.10, "City_Steel", h=0.14)
                g.beam((sgn * (w * 0.5 + 0.03), t * (d - 4.0), 3.15),
                       (sgn * (w * 0.5 + 0.78), t * (d - 4.0), 3.80), 0.10, "City_Steel", h=0.14)


def sign_stack(g, sx, sy, rng, count=3, z0=5.2):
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


# --------------------------------------------------------------------------
# Street pieces: block pads with corner cuts, grid street markings, skyline blocks
# --------------------------------------------------------------------------
def pad_with_cuts(mb, b, cuts, z_top, z_bot, dc=16.0, r=13.6, nseg=12):
    """Pad over the block rect `b` (`x0/x1/y0/y1`) into `mb`; every cut corner in `cuts`
    is replaced by a quarter disc (radius `r` around local (`dc`, `dc`) inside the block,
    the arc centre `dc` in from the pad corner) reached through a `dc` square notch at
    that corner.  `cuts` entries are `(corner_x, corner_y, eu, ev)` where `eu/ev` (+1/-1)
    point into the block from the cut corner.  Corner squares without a cut stay solid."""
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


def grid_street_markings(tr, xs, ys, arm=12.0, dash_len=3.0, gap=6.0, half_w=0.07,
                         crosswalk_clear=26.0, route_clear=10.0, bar_w=0.44, bar_gap=1.05,
                         cw_lo=7.0, cw_hi=10.0, z=0.012, name="City_Markings",
                         paint="Track_Paint", coll="Track"):
    """Dashed centre lines and zebra crossings on a street grid (grid lines `xs`, `ys`),
    skipping every intersection within `crosswalk_clear` of the race route and dropping
    the dashes within `route_clear` of it (the road ribbon carries its own paint).

    One flat mesh of UV-less paint quads at z = `z` in material `paint`, collection
    `coll`, mesh `name`.  Returns `(object, dict(dashes, crosswalk_quads, quads))`."""
    segs = []                                    # (x0, y0, x1, y1) paint rectangles at z
    for x in xs:
        for j in range(len(ys) - 1):
            y = ys[j] + arm
            y1 = ys[j + 1] - arm
            while y + dash_len <= y1 + 1e-6:
                segs.append((x - half_w, y, x + half_w, y + dash_len))
                y += dash_len + gap
    for y in ys:
        for i in range(len(xs) - 1):
            x = xs[i] + arm
            x1 = xs[i + 1] - arm
            while x + dash_len <= x1 + 1e-6:
                segs.append((x, y - half_w, x + dash_len, y + half_w))
                x += dash_len + gap
    n_dash = len(segs)

    # intersection distances to the race route (skip every crossing the route drives over)
    inter = [(x, y) for x in xs for y in ys]
    ix = np.array([p[0] for p in inter])
    iy = np.array([p[1] for p in inter])
    idist, _, _ = tr.query(ix, iy)
    n_cw = 0
    for (x, y), d in zip(inter, idist):
        if float(d) < crosswalk_clear:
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

    # drop the dashes that lie on the race route
    cx = np.array([0.5 * (s[0] + s[2]) for s in segs[:n_dash]])
    cy = np.array([0.5 * (s[1] + s[3]) for s in segs[:n_dash]])
    dd, _, _ = tr.query(cx, cy)
    keep = dd > route_clear
    rects = [segs[i] for i in range(n_dash) if keep[i]] + segs[n_dash:]

    V = np.zeros((len(rects) * 4, 3), dtype=np.float64)
    F = np.arange(len(rects) * 4, dtype=np.int64).reshape(-1, 4)
    R = np.array(rects, dtype=np.float64)
    V[0::4] = np.stack([R[:, 0], R[:, 1], np.full(len(R), z)], axis=1)
    V[1::4] = np.stack([R[:, 2], R[:, 1], np.full(len(R), z)], axis=1)
    V[2::4] = np.stack([R[:, 2], R[:, 3], np.full(len(R), z)], axis=1)
    V[3::4] = np.stack([R[:, 0], R[:, 3], np.full(len(R), z)], axis=1)
    ob = C.make_mesh(name, V, F, coll, mats=[P.material(paint)], smooth=False)
    return ob, dict(dashes=int(keep.sum()), crosswalk_quads=int(n_cw), quads=int(len(rects)))


def taper_block(g, cx, cy, w, d, tw, td, z0, z1, mat):
    """Tapered roof block (a frustum with four sloped sides): w x d at z0 shrinking to
    tw x td at z1.  Bottom is left open — it sits on the roof."""
    b = ((cx - w * 0.5, cy - d * 0.5, z0), (cx + w * 0.5, cy - d * 0.5, z0),
         (cx + w * 0.5, cy + d * 0.5, z0), (cx - w * 0.5, cy + d * 0.5, z0))
    t = ((cx - tw * 0.5, cy - td * 0.5, z1), (cx + tw * 0.5, cy - td * 0.5, z1),
         (cx + tw * 0.5, cy + td * 0.5, z1), (cx - tw * 0.5, cy + td * 0.5, z1))
    g.add(list(b) + list(t),
          [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (4, 5, 6, 7)], mat)


def gable_block(g, cx, cy, w, d, z0, zr, mat):
    """Gable (pitched) roof block: w x d base at z0 with a ridge along X at zr — two sloped
    roof planes and two triangular gable ends.  Bottom is left open."""
    x0, x1 = cx - w * 0.5, cx + w * 0.5
    y0, y1 = cy - d * 0.5, cy + d * 0.5
    g.add([(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0),
           (x0, cy, zr), (x1, cy, zr)],
          [(0, 1, 5, 4), (2, 3, 4, 5), (3, 0, 4), (1, 2, 5)], mat)


def skyline_meshes(rng, count=3, sx0=30.0, sx_step=6.0, sy0=30.0, sy_step=4.0,
                   h0=72.0, h_step=24.0, floor_start=14.0, band_h=1.5, top_margin=6.0,
                   band_w=0.35, step_range=(7.0, 11.0), mast_h=14.0,
                   body_mats=("City_Concrete_Dark", "City_Roof", "City_Glass_Blue"),
                   name_fmt="City_Skyline_Mesh_%d", sharp=35.0):
    """Distant skyline silhouettes: `count` tower blocks with horizontal window bands (one
    `WIN_MATS` band every 7..11 m, seeded by `rng`), and a real roof line instead of a flat
    box: parapet rim, an off-centre service room with a water tank, a crown that alternates
    per block (tapered frustum / gabled ridge / stepped two-stage cap), roof cap, mast and
    beacon.

    `rng` call order is part of the output: per block first one `rng.integers(0, len(WIN_MATS))`
    + one `rng.uniform(*step_range)` per band, then the service-room draws (`uniform` x3 for
    position and height).  Returns a list of dict(mesh, sx, sy, h) the caller instances
    around its map."""
    arch = []
    for k in range(count):
        g = Geo()
        sx = sx0 + sx_step * k
        sy = sy0 + sy_step * k
        h = h0 + h_step * k
        g.box((0.0, 0.0, h * 0.5), (sx, sy, h), body_mats[k % len(body_mats)])
        z = floor_start
        while z < h - top_margin:
            mat = WIN_MATS[int(rng.integers(0, len(WIN_MATS)))]
            g.box((0.0, 0.0, z), (sx + band_w, sy + band_w, band_h), mat)
            z += float(rng.uniform(step_range[0], step_range[1]))
        # parapet rim round the roof edge (占掉原来的平顶盒盖)
        pc, ph = 0.9, 1.7
        for sgn in (-1.0, 1.0):
            g.box((0.0, sgn * (sy * 0.5 - pc * 0.5), h + ph * 0.5), (sx, pc, ph),
                  "City_Concrete_Dark")
            g.box((sgn * (sx * 0.5 - pc * 0.5), 0.0, h + ph * 0.5), (pc, sy, ph),
                  "City_Concrete_Dark")
        # off-centre service room + water tank in the roof corner outside the crown footprint
        qx = 1.0 if rng.random() < 0.5 else -1.0
        qy = 1.0 if rng.random() < 0.5 else -1.0
        pw, pd = sx * 0.20, sy * 0.20
        px, py = qx * (sx * 0.5 - 0.92 - pw * 0.5), qy * (sy * 0.5 - 0.92 - pd * 0.5)
        phh = float(rng.uniform(4.5, 6.5))
        g.box((px, py, h + phh * 0.5), (pw, pd, phh), "City_Roof")
        g.box((px, py, h + phh + 0.16), (pw + 0.3, pd + 0.3, 0.32), "City_Concrete_Dark")
        tr = min(2.4, max(1.4, min(sx, sy) * 0.06))
        tx, ty = -qx * sx * 0.32, qy * sy * 0.34
        g.cyl((tx, ty, h), (tx, ty, h + 4.2), tr, tr, sides=8, mat="City_Roof")
        g.cyl((tx, ty, h + 4.2), (tx, ty, h + 4.6), tr, tr * 0.25, sides=8, mat="City_Steel")
        # crown: tapered / gabled / stepped, alternating so the three horizon silhouettes differ
        style = k % 3
        if style == 0:
            cz1 = h + 13.0
            taper_block(g, 0.0, 0.0, sx * 0.50, sy * 0.46, sx * 0.22, sy * 0.18, h, cz1, "City_Roof")
            top = cz1 + 0.2
        elif style == 1:
            cz1 = h + 11.0
            gable_block(g, 0.0, 0.0, sx * 0.50, sy * 0.78, h, cz1, "City_Roof")
            top = cz1
        else:
            cz1 = h + 5.0
            cz2 = h + 14.0
            taper_block(g, 0.0, 0.0, sx * 0.48, sy * 0.44, sx * 0.34, sy * 0.30, h, cz1, "City_Roof")
            taper_block(g, 0.0, 0.0, sx * 0.34, sy * 0.30, sx * 0.12, sy * 0.10, cz1, cz2, "City_Roof")
            top = cz2 + 0.1
        g.box((0.0, 0.0, top + 0.15), (sx * 0.16, sy * 0.16, 0.6), "City_Roof")
        g.cyl((0.0, 0.0, top + 0.3), (0.0, 0.0, top + 0.3 + mast_h), 0.34, 0.12,
              mat="City_Steel", sides=6)
        g.box((0.0, 0.0, top + 0.3 + mast_h + 0.5), (0.9, 0.9, 0.9), "City_Beacon_Red")
        arch.append(dict(mesh=g.mesh(name_fmt % (k + 1), sharp=sharp), sx=sx, sy=sy, h=h))
    return arch


# --------------------------------------------------------------------------
# 19 building archetypes (shared meshes; map places + rotates + scales them)
# --------------------------------------------------------------------------
def archetypes():
    """Build the 19 shared `City_Bldg_*` archetype meshes (5 towers / 5 mid-rises / 9 low
    blocks) and return dicts `{kind, mesh, sx, sy, h, bleed}`.  Deterministic: the seed and
    the rng call order are fixed, so rebuilds give identical geometry."""
    rng = np.random.default_rng(2026)
    arch = []

    def add(kind, name, sx, sy, h, body, floor_h, segs=2, antenna_=False, setback=False,
            blades=0, sign_stack_=0, billboard_=False, shopfront=True, podium_=True,
            glow_top=None, lit=0.82, fins=0, punched=False, balconies_=False,
            pitch=3.5, win_w=1.6, win_h=1.45, tank=True, bleed=None, low_extras_=False):
        g = Geo()
        base = 4.6
        z_mid = None
        if podium_:
            podium(g, sx, sy, base, rng, shopfront=shopfront)
        else:
            g.box((0.0, 0.0, base * 0.5), (sx + 0.8, sy + 0.8, base), "City_Concrete_Dark")

        def shaft(ax, ay, z0, z1, top_glow=None):
            if punched:
                punched_windows(g, ax, ay, z0, z1, floor_h, rng, body, pitch, win_w, win_h,
                                lit=lit, fins=fins)
            else:
                banded_body(g, ax, ay, z0, z1, floor_h, rng, body, segs, lit=lit,
                            glow_top=top_glow, fins=fins)

        if setback:
            z_mid = base + (h - base) * 0.60
            shaft(sx, sy, base, z_mid)
            roof(g, sx, sy, z_mid, rng, plant=False, tank=False)
            ux, uy = sx * 0.72, sy * 0.72
            shaft(ux, uy, z_mid, h, top_glow=glow_top)
            roof(g, ux, uy, h, rng, plant=True, tank=tank)
            rx, ry = ux, uy
        else:
            shaft(sx, sy, base, h, top_glow=glow_top)
            roof(g, sx, sy, h, rng, plant=True, tank=tank)
            rx, ry = sx, sy
        if balconies_:
            balconies(g, rx, ry, base, h, floor_h, rng)
        if low_extras_:
            if setback:
                low_extras(g, sx, sy, base, z_mid, floor_h, win_h, rng, roof=False)
                low_extras(g, rx, ry, z_mid, h, floor_h, win_h, rng)
            else:
                low_extras(g, rx, ry, base, h, floor_h, win_h, rng)
        if antenna_:
            antenna(g, h, rng)
        for _ in range(blades):
            blade(g, rx, ry, rng)
        if sign_stack_:
            sign_stack(g, rx, ry, rng, count=sign_stack_)
        if billboard_:
            billboard(g, rx, ry, h, rng)
        if bleed is None:
            bleed = 2.6 if podium_ else 1.8
        arch.append(dict(kind=kind, mesh=g.mesh(name), sx=sx, sy=sy, h=h, bleed=bleed))

    # towers (18..34 floors): curtain-wall shafts with mullion fins, retail podiums
    add("tower", "City_Bldg_Tower_1", 34.0, 34.0, 118.0, "City_Glass_Blue", 3.7, 2,
        antenna_=True, fins=3, blades=2, lit=0.80)
    add("tower", "City_Bldg_Tower_2", 38.0, 30.0, 92.0, "City_Concrete", 3.6, 3,
        punched=True, billboard_=True, blades=1, pitch=3.8, win_w=1.75, win_h=1.50, lit=0.78)
    add("tower", "City_Bldg_Tower_3", 30.0, 30.0, 142.0, "City_Glass", 3.8, 2,
        antenna_=True, fins=4, glow_top="City_Tower_Cyan", lit=0.76)
    add("tower", "City_Bldg_Tower_4", 36.0, 32.0, 80.0, "City_Concrete_Light", 3.6, 3,
        punched=True, billboard_=True, blades=2, pitch=3.9, win_w=1.80, win_h=1.50, lit=0.80)
    add("tower", "City_Bldg_Tower_5", 30.0, 28.0, 104.0, "City_Glass_Blue", 3.7, 2,
        antenna_=True, setback=True, fins=2, blades=1, lit=0.78)
    # mid-rises (8..14 floors): punched concrete / finned glass / balconied apartments
    add("mid", "City_Bldg_Mid_1", 34.0, 28.0, 46.0, "City_Concrete", 3.8, 2,
        punched=True, blades=1, sign_stack_=2, lit=0.84)
    add("mid", "City_Bldg_Mid_2", 32.0, 30.0, 40.0, "City_Concrete_Light", 3.8, 2,
        punched=True, balconies_=True, sign_stack_=2, lit=0.82)
    add("mid", "City_Bldg_Mid_3", 36.0, 28.0, 52.0, "City_Glass", 3.9, 2,
        fins=3, billboard_=True, blades=1, lit=0.80)
    add("mid", "City_Bldg_Mid_4", 30.0, 28.0, 36.0, "City_Concrete", 3.8, 3,
        punched=True, balconies_=True, sign_stack_=3, lit=0.84)
    add("mid", "City_Bldg_Mid_5", 34.0, 26.0, 44.0, "City_Concrete_Dark", 3.8, 2,
        fins=3, billboard_=True, sign_stack_=2, glow_top="City_Tower_Orange", lit=0.82)
    # low blocks (3..5 floors, glowing shop pods, dense signage)
    add("low", "City_Bldg_Low_1", 32.0, 26.0, 17.0, "City_Concrete", 4.0, 2,
        punched=True, blades=2, fins=2, pitch=3.6, win_w=1.70, win_h=1.55, lit=0.86,
        low_extras_=True)
    add("low", "City_Bldg_Low_2", 28.0, 24.0, 14.0, "City_Concrete_Light", 4.0, 2,
        punched=True, blades=1, sign_stack_=2, fins=2, pitch=3.4, win_w=1.55, win_h=1.50,
        lit=0.86, low_extras_=True)
    add("low", "City_Bldg_Low_3", 34.0, 28.0, 20.0, "City_Concrete_Dark", 4.0, 3,
        punched=True, blades=3, sign_stack_=2, fins=3, pitch=3.8, win_w=1.70, win_h=1.55,
        lit=0.84, low_extras_=True)
    add("low", "City_Bldg_Low_4", 24.0, 24.0, 14.0, "City_Concrete", 3.8, 2,
        punched=True, sign_stack_=2, fins=1, pitch=3.2, win_w=1.50, win_h=1.50, lit=0.86,
        low_extras_=True)
    add("low", "City_Bldg_Low_5", 36.0, 26.0, 18.0, "City_Concrete_Light", 4.0, 2,
        punched=True, billboard_=True, blades=2, fins=3, pitch=3.8, win_w=1.70, win_h=1.55,
        lit=0.85, low_extras_=True)
    add("low", "City_Bldg_Low_6", 30.0, 22.0, 15.0, "City_Concrete_Dark", 4.0, 2,
        punched=True, sign_stack_=3, blades=1, fins=2, pitch=3.4, win_w=1.55, win_h=1.50,
        lit=0.86, low_extras_=True)
    # low block variety: narrow row house / balconied apartment / stepped-back third storey
    add("low", "City_Bldg_Low_7", 18.0, 30.0, 16.0, "City_Concrete_Dark", 3.2, 2,
        punched=True, blades=1, sign_stack_=2, fins=2, pitch=2.8, win_w=1.30, win_h=1.35,
        lit=0.86, tank=False, low_extras_=True)
    add("low", "City_Bldg_Low_8", 30.0, 24.0, 16.0, "City_Concrete_Light", 3.8, 2,
        punched=True, balconies_=True, sign_stack_=2, fins=2, pitch=3.4, win_w=1.55,
        win_h=1.50, lit=0.84, low_extras_=True)
    add("low", "City_Bldg_Low_9", 26.0, 22.0, 18.0, "City_Concrete", 3.6, 2,
        punched=True, setback=True, blades=1, sign_stack_=2, fins=2, pitch=3.0, win_w=1.40,
        win_h=1.40, lit=0.85, tank=False, low_extras_=True)
    return arch
