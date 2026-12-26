"""Body shell, wheel arches, greenhouse, glazing and roof details (Tesla Model Y rebuild)."""
import bpy
import math
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree
from lib import (COL, deg, clamp, lerp, hermite, catmull_chain, new_mesh,
                 ensure_outward, add_bevel, shade, apply_boolean_diff, make_cylinder,
                 grid_mesh, polyline_curve, frame_matrix, extrude_polygon, make_box)

# ----------------------------------------------------------------------------
# Published Model Y dimensions (metres, +X left (L) / -X right (R), Y length front = -Y, Z up)
# 4.750 x 1.921 x 1.624 m; wheelbase 2.890 m; tracks 1.636 / 1.634 m
# 255/45 R19 tires: R 0.356 m, rim R 0.242 m, width 0.255 m
# ----------------------------------------------------------------------------
Y_FRONT = -2.375
Y_REAR = 2.375
FRONT_AXLE = dict(y=-1.445, z=0.356, cx=0.8180, R=0.356, W=0.255, rimR=0.242, arch=0.432)
REAR_AXLE = dict(y=1.445, z=0.356, cx=0.8170, R=0.356, W=0.255, rimR=0.242, arch=0.432)

# (y, half-width, shoulder z, centerline z, fender-crest z, bottom z)
BODY_TABLE = [
    (-2.375, 0.630, 0.700, 0.640, 0.700, 0.225),
    (-2.300, 0.760, 0.745, 0.675, 0.752, 0.205),
    (-2.150, 0.855, 0.800, 0.720, 0.818, 0.192),
    (-1.900, 0.915, 0.858, 0.778, 0.880, 0.186),
    (-1.600, 0.940, 0.900, 0.830, 0.925, 0.184),
    (-1.250, 0.952, 0.930, 0.872, 0.958, 0.184),
    (-0.900, 0.956, 0.950, 0.905, 0.978, 0.184),
    (-0.550, 0.960, 0.962, 0.930, 0.992, 0.184),
    (-0.150, 0.9605, 0.972, 0.950, 1.000, 0.184),
    (0.250, 0.9605, 0.982, 0.965, 1.010, 0.184),
    (0.700, 0.960, 0.992, 0.975, 1.016, 0.184),
    (1.150, 0.959, 0.998, 0.982, 1.020, 0.184),
    (1.445, 0.958, 0.998, 0.982, 1.020, 0.186),
    (1.750, 0.954, 0.990, 0.970, 1.010, 0.194),
    (2.050, 0.942, 0.976, 0.948, 0.988, 0.212),
    (2.250, 0.910, 0.950, 0.915, 0.952, 0.248),
    (2.375, 0.845, 0.905, 0.860, 0.900, 0.310),
]
_BY = [r[0] for r in BODY_TABLE]
_BW = [r[1] for r in BODY_TABLE]
_BZS = [r[2] for r in BODY_TABLE]
_BZC = [r[3] for r in BODY_TABLE]
_BZF = [r[4] for r in BODY_TABLE]
_BZB = [r[5] for r in BODY_TABLE]

# (y, half-width, base z, roof/top z) — fastback crossover greenhouse
CANOPY_TABLE = [
    (-1.050, 0.760, 0.945, 0.972),
    (-0.900, 0.782, 0.948, 1.060),
    (-0.700, 0.802, 0.954, 1.210),
    (-0.480, 0.820, 0.960, 1.345),
    (-0.250, 0.835, 0.966, 1.460),
    (-0.020, 0.845, 0.972, 1.540),
    (0.200, 0.848, 0.978, 1.592),
    (0.420, 0.845, 0.984, 1.618),
    (0.640, 0.838, 0.990, 1.624),
    (0.860, 0.826, 0.994, 1.605),
    (1.080, 0.808, 0.996, 1.555),
    (1.300, 0.784, 0.996, 1.480),
    (1.520, 0.752, 0.992, 1.385),
    (1.730, 0.712, 0.986, 1.275),
    (1.900, 0.668, 0.978, 1.160),
    (2.040, 0.620, 0.968, 1.060),
    (2.160, 0.560, 0.955, 0.985),
]
_CY = [r[0] for r in CANOPY_TABLE]


def body_params(y):
    return (hermite(y, _BY, _BW), hermite(y, _BY, _BZS), hermite(y, _BY, _BZC),
            hermite(y, _BY, _BZF), hermite(y, _BY, _BZB))


def body_half_section(y):
    w, zs, zc, zf, zb = body_params(y)
    top_ctl = [
        (0.0, zc),
        (0.22 * w, zc + 0.26 * (zf - zc) - 0.003),
        (0.46 * w, zc + 0.68 * (zf - zc)),
        (0.69 * w, zf),
        (0.865 * w, zs + 0.28 * (zf - zs)),
        (0.972 * w, zs + 0.012),
        (w, zs - 0.040),
    ]
    top = catmull_chain(top_ctl, 3)
    side_ctl = [
        top[-1],
        (w * 0.998, zs - 0.105),
        (w * 0.988, zb + 0.54 * (zs - zb)),
        (w * 0.945, zb + 0.055),
        (w * 0.885, zb + 0.008),
        (w * 0.77, zb),
        (0.0, zb),
    ]
    side = catmull_chain(side_ctl, 2)
    return top + side[1:]


def build_body_shell(M):
    col = COL["body"]
    nst = 105
    rings = []
    for i in range(nst):
        y = lerp(Y_FRONT, Y_REAR, i / (nst - 1))
        half = body_half_section(y)
        ring = [(x, y, z) for (x, z) in half]
        ring += [(-x, y, z) for (x, z) in reversed(half[1:-1])]
        rings.append(ring)
    nr = len(rings[0])
    verts = [p for ring in rings for p in ring]
    faces = []
    for i in range(nst - 1):
        a0 = i * nr
        b0 = (i + 1) * nr
        for j in range(nr):
            k = (j + 1) % nr
            faces.append((a0 + j, a0 + k, b0 + k, b0 + j))
    faces.append(tuple(reversed(range(nr))))
    last = (nst - 1) * nr
    faces.append(tuple(range(last, last + nr)))
    body = new_mesh("Body_Shell", verts, faces, col, M["Paint_Silver"], smooth=True,
                    sharp_angle=None, recalc=True)

    # cockpit + cargo openings under the greenhouse so the interior is real
    cockpit_cutter = make_box("_cutter_cockpit", (1.48, 2.10, 1.55), (0.0, 0.00, 1.08),
                              col, None, bevel=0.0)
    apply_boolean_diff(body, cockpit_cutter)
    cargo_cutter = make_box("_cutter_cargo", (1.06, 1.12, 1.55), (0.0, 1.58, 1.08),
                            col, None, bevel=0.0)
    apply_boolean_diff(body, cargo_cutter)

    # wheel arches (cutters trimmed to the fender depth so the hood is untouched)
    for axle, col_name in ((FRONT_AXLE, "front"), (REAR_AXLE, "rear")):
        for sx in (-1, 1):
            cutter = make_cylinder(
                f"_cutter_{col_name}_{sx}", axle["arch"], 0.66,
                (sx * (axle["cx"] + 0.05), axle["y"], axle["z"]), col, None,
                axis="X", segments=120)
            apply_boolean_diff(body, cutter)
    add_bevel(body, width=0.012, segments=3, angle=28.0, apply=True)
    shade(body, 44.0)
    body.data.materials.clear()
    body.data.materials.append(M["Paint_Silver"])
    for p in body.data.polygons:
        p.material_index = 0
    body.name = "Body_Shell"
    body.data.name = "Body_Shell"

    # dark wheel-well liners (upper partial arch shells) + inner backs
    for axle, col_name, tag in ((FRONT_AXLE, "front", "F"), (REAR_AXLE, "rear", "R")):
        for sx, side in ((1, "L"), (-1, "R")):
            cx = axle["cx"]
            u_in = -0.250
            u_out = axle["W"] * 0.5 + 0.008
            r = axle["arch"] - 0.004
            liner = _arch_shell(f"WheelWell_Liner_{tag}{side}", sx, cx, axle["y"], axle["z"],
                                r, u_in, u_out, COL["chassis"], M["Intake_Dark"])
            liner["assembly"] = "chassis"
            back = _arch_back(f"WheelWell_Back_{tag}{side}", sx, cx, axle["y"], axle["z"],
                              r - 0.010, u_in - 0.004, COL["chassis"], M["Intake_Dark"])
            back["assembly"] = "chassis"
    return body


def _arch_shell(name, sx, cx, cy, cz, r, u_in, u_out, col, mat, a0=-24.0, a1=204.0, n=44):
    prof = [(u_in, r - 0.010), (u_in, r), (u_out, r), (u_out, r - 0.010)]
    verts, faces = [], []
    npf = len(prof)
    for i in range(n + 1):
        a = deg(lerp(a0, a1, i / n))
        for u, rr in prof:
            verts.append((sx * (cx + u), cy + rr * math.cos(a), cz + rr * math.sin(a)))
    for i in range(n):
        for k in range(npf):
            k2 = (k + 1) % npf
            faces.append((i * npf + k, i * npf + k2, (i + 1) * npf + k2, (i + 1) * npf + k))
    faces.append(tuple(reversed(range(npf))))
    faces.append(tuple(range(n * npf, (n + 1) * npf)))
    ob = new_mesh(name, verts, faces, col, mat, smooth=True, recalc=True)
    shade(ob, 38.0)
    return ob


def _arch_back(name, sx, cx, cy, cz, r, u, col, mat, a0=-24.0, a1=204.0, n=44):
    verts = [(sx * (cx + u), cy, cz)]
    for i in range(n + 1):
        a = deg(lerp(a0, a1, i / n))
        verts.append((sx * (cx + u), cy + r * math.cos(a), cz + r * math.sin(a)))
    faces = []
    for i in range(n):
        # 单面即可：材质默认双面渲染（use_backface_culling=False），
        # 重复的反向三角形会让 glTF 导出报 "mesh not valid"
        faces.append((0, 1 + i, 2 + i))
    return new_mesh(name, verts, faces, col, mat, smooth=True, recalc=False)


# ----------------------------------------------------------------------------
# Greenhouse / canopy
# ----------------------------------------------------------------------------
def canopy_params(y):
    return (hermite(y, _CY, [r[1] for r in CANOPY_TABLE]),
            hermite(y, _CY, [r[2] for r in CANOPY_TABLE]),
            hermite(y, _CY, [r[3] for r in CANOPY_TABLE]))


def canopy_point(y, t, offset=0.0):
    w, zb, zt = canopy_params(y)
    s = min(1.0, abs(t))
    x = w * t
    z = zb + (zt - zb) * max(0.0, 1.0 - s ** 3) ** 0.55
    p = Vector((x, y, z))
    if abs(offset) > 1e-9:
        p = p + canopy_normal(y, t) * offset
    return p


def canopy_normal(y, t):
    dy, dt = 1e-3, 1e-3
    py = canopy_point(min(2.159, y + dy), t) - canopy_point(max(-1.049, y - dy), t)
    tc = clamp(t, -0.998, 0.998)
    pt = canopy_point(y, min(1.0, tc + dt)) - canopy_point(y, max(-1.0, tc - dt))
    n = pt.cross(py)
    if n.length < 1e-9:
        return Vector((0, 0, 1))
    n.normalize()
    if n.z < 0:
        n = -n
    return n


SIDE_BOTTOM_S = 0.998
SIDE_TOP_S = 0.800
# front edge of the side glass as a (s, y) polyline following the A-pillar
SIDE_FRONT_PTS = [(0.998, -0.800), (0.950, -0.660), (0.900, -0.480),
                  (0.870, -0.320), (0.855, -0.160), (0.800, -0.140)]
SIDE_REAR_PTS = [(0.998, 1.560), (0.940, 1.550), (0.900, 1.490),
                 (0.860, 1.360), (0.820, 1.220), (0.800, 1.140)]
# windscreen opening: a straight-sided trapezoid in canopy parameter t (wide at
# the cowl, narrow at the roof header) - replacing the old world-space
# half-width that flared the screen out to the canopy shoulder at the cowl and
# left no A-pillar. 0.745 keeps a 60 mm visible pillar next to the side glass.
WS_T_BASE = 0.900               # windscreen half-width in canopy t at the cowl
WS_T_TOP = 0.745                # windscreen half-width in canopy t at the header
ROOF_T = 0.680                  # glass roof half-width in canopy parameter t
WS_Y0, WS_Y1 = -1.040, -0.170
ROOF_Y0, ROOF_Y1 = -0.125, 1.460
REAR_Y0, REAR_Y1 = 1.500, 2.145


def _poly_s(s, pts):
    if s >= pts[0][0]:
        return pts[0][1]
    for (s0, y0), (s1, y1) in zip(pts, pts[1:]):
        if s >= s1:
            t = (s0 - s) / max(1e-6, s0 - s1)
            return lerp(y0, y1, t)
    return pts[-1][1]


def side_front(s):
    return _poly_s(s, SIDE_FRONT_PTS)


def side_rear(s):
    return _poly_s(s, SIDE_REAR_PTS)


def ws_half_t(y):
    """Half-width of the windscreen opening in canopy parameter t."""
    return lerp(WS_T_BASE, WS_T_TOP, clamp((y - WS_Y0) / (WS_Y1 - WS_Y0)))


def rear_glass_halft(y):
    return lerp(0.740, 0.560, clamp((y - REAR_Y0) / (REAR_Y1 - REAR_Y0)))


def canopy_hole(y, t):
    s = abs(t)
    # windscreen
    # Skin holes are cut per grid cell, so their boundary can land up to half a
    # cell (5-10 mm) either side of the ideal edge; keep the hole edge on the
    # trim line so the jitter hides under the rubber tube instead of showing as
    # a stair-stepped skin fringe through the glass.
    if WS_Y0 + 0.008 < y < WS_Y1 - 0.008 and s < ws_half_t(y) - 0.004:
        return True
    # panoramic glass roof
    if ROOF_Y0 + 0.008 < y < ROOF_Y1 - 0.008 and s < ROOF_T - 0.004:
        return True
    # side windows
    if SIDE_TOP_S + 0.004 < s < SIDE_BOTTOM_S - 0.004:
        front = side_front(s)
        rear = side_rear(s)
        if front + 0.006 < y < rear - 0.006:
            return True
    # rear glass (tailgate)
    if REAR_Y0 + 0.008 < y < REAR_Y1 - 0.008:
        ht = rear_glass_halft(y) - 0.004
        if s < ht:
            return True
    return False


def canopy_hole_pad(y, t, pad_y=0.030, pad_t=0.030):
    """canopy_hole() widened for the inner headliner.

    The lining's opening is made bigger than the skin's so its edge tucks behind
    the skin/trim instead of showing through the glass as a stair-stepped
    silhouette.
    """
    return (canopy_hole(y, t) or canopy_hole(y + pad_y, t) or canopy_hole(y - pad_y, t)
            or canopy_hole(y, t + pad_t) or canopy_hole(y, t - pad_t))


def side_win_point(sx, u, v, offset=0.0):
    """u: 0 front -> 1 rear, v: 0 bottom -> 1 top."""
    s = lerp(SIDE_BOTTOM_S, SIDE_TOP_S, v)
    yf = side_front(s)
    yr = side_rear(s)
    y = lerp(yf, yr, u)
    return canopy_point(y, sx * s, offset)


def build_canopy(M):
    col_glass = COL["glass"]
    col_body = COL["body"]
    col_trim = COL["trim"]

    # roof / pillar skin with window holes
    ny, nt = 160, 124
    ys = [lerp(-1.050, 2.160, j / ny) for j in range(ny + 1)]
    ts = [lerp(-1.0, 1.0, i / nt) for i in range(nt + 1)]
    verts, vidx = [], {}
    for j, y in enumerate(ys):
        for i, t in enumerate(ts):
            vidx[(j, i)] = len(verts)
            verts.append(canopy_point(y, t))
    faces = []
    for j in range(ny):
        for i in range(nt):
            yc = 0.5 * (ys[j] + ys[j + 1])
            tc = 0.5 * (ts[i] + ts[i + 1])
            if canopy_hole(yc, tc):
                continue
            a, b = vidx[(j, i)], vidx[(j, i + 1)]
            c, d = vidx[(j + 1, i + 1)], vidx[(j + 1, i)]
            faces.append((a, b, c, d))
    frame = new_mesh("Canopy_RoofAndPillars", verts, faces, col_body, M["Paint_Silver"],
                     smooth=True, outward_hint=lambda c: Vector((c.x, 0.0, c.z - 0.95)))

    # dark headliner just inside the painted roof / pillars / rails
    hverts, hfaces = [], []
    for j, y in enumerate(ys):
        for i, t in enumerate(ts):
            hverts.append(canopy_point(y, t, -0.014))
    for j in range(ny):
        for i in range(nt):
            yc = 0.5 * (ys[j] + ys[j + 1])
            tc = 0.5 * (ts[i] + ts[i + 1])
            if canopy_hole_pad(yc, tc):
                continue
            a, b = vidx[(j, i)], vidx[(j, i + 1)]
            c, d = vidx[(j + 1, i + 1)], vidx[(j + 1, i)]
            hfaces.append((a, d, c, b))
    headliner = new_mesh("Canopy_Headliner", hverts, hfaces, COL["interior"],
                         M["Alcantara_Charcoal"], smooth=True)
    headliner["assembly"] = "interior"

    # windscreen
    def ws_fn(u, v):
        y = lerp(WS_Y0 + 0.002, WS_Y1 - 0.002, v)
        half = min(0.960, ws_half_t(y) + 0.010)
        t = lerp(-half, half, u)
        return canopy_point(y, t, 0.004)

    ws = grid_mesh("Windshield_Glass", ws_fn, 36, 26, col_glass, M["Glass_Windscreen"],
                   outward_hint=lambda c: Vector((c.x, -0.4, 0.9)))
    ws["assembly"] = "glass"

    # panoramic glass roof panel
    def roof_fn(u, v):
        y = lerp(ROOF_Y0 + 0.002, ROOF_Y1 - 0.002, v)
        t = lerp(-ROOF_T - 0.004, ROOF_T + 0.004, u)
        return canopy_point(y, t, 0.004)

    roofg = grid_mesh("RoofGlass_Panel", roof_fn, 26, 34, col_glass, M["Glass_Tinted"],
                      outward_hint=lambda c: Vector((0.0, 0.0, 1.0)))
    roofg["assembly"] = "glass"

    # side windows
    for sx, side in ((1, "L"), (-1, "R")):
        def sw_fn(u, v, sx=sx):
            return side_win_point(sx, u, v, 0.006)
        sw = grid_mesh(f"SideWindow_{side}_Glass", sw_fn, 40, 14, col_glass,
                       M["Glass_Tinted"], outward_hint=lambda c: Vector((c.x, 0, 0.2)))
        sw["assembly"] = "glass"

    # rear tailgate glass
    def rear_fn(u, v):
        y = lerp(REAR_Y0 + 0.002, REAR_Y1 - 0.002, v)
        ht = rear_glass_halft(y)
        t = lerp(-ht, ht, u)
        return canopy_point(y, t, 0.005)

    rear = grid_mesh("RearWindow_Glass", rear_fn, 28, 26, col_glass, M["Glass_Tinted"],
                     outward_hint=lambda c: Vector((c.x, 0.6, 0.7)))
    rear["assembly"] = "glass"

    # black perimeter trims
    def edge_line(fn, per=22):
        return [fn(i / per) for i in range(per + 1)]

    # windscreen surround
    wpts = []
    wpts += edge_line(lambda u: canopy_point(WS_Y0 + 0.004,
                                             lerp(-ws_half_t(WS_Y0 + 0.004), ws_half_t(WS_Y0 + 0.004), u), 0.010))
    wpts += edge_line(lambda u: canopy_point(lerp(WS_Y0 + 0.004, WS_Y1 - 0.004, u),
                                             ws_half_t(lerp(WS_Y0 + 0.004, WS_Y1 - 0.004, u)), 0.010))
    wpts += edge_line(lambda u: canopy_point(WS_Y1 - 0.004,
                                             lerp(ws_half_t(WS_Y1 - 0.004), -ws_half_t(WS_Y1 - 0.004), u), 0.010))
    wpts += edge_line(lambda u: canopy_point(lerp(WS_Y1 - 0.004, WS_Y0 + 0.004, u),
                                             -ws_half_t(lerp(WS_Y1 - 0.004, WS_Y0 + 0.004, u)), 0.010))
    polyline_curve("Windshield_Trim", wpts, 0.015, col_trim, M["Rubber_Trim"], cyclic=True)

    # glass roof surround
    rpts = []
    rpts += edge_line(lambda u: canopy_point(ROOF_Y0 + 0.004, lerp(-ROOF_T, ROOF_T, u), 0.010))
    rpts += edge_line(lambda u: canopy_point(lerp(ROOF_Y0 + 0.004, ROOF_Y1 - 0.004, u), ROOF_T, 0.010))
    rpts += edge_line(lambda u: canopy_point(ROOF_Y1 - 0.004, lerp(ROOF_T, -ROOF_T, u), 0.010))
    rpts += edge_line(lambda u: canopy_point(lerp(ROOF_Y1 - 0.004, ROOF_Y0 + 0.004, u), -ROOF_T, 0.010))
    polyline_curve("RoofGlass_Trim", rpts, 0.013, col_trim, M["Rubber_Trim"], cyclic=True)

    # rear window surround
    gpts = []
    gpts += edge_line(lambda u: canopy_point(REAR_Y0 + 0.004,
                                             lerp(-rear_glass_halft(REAR_Y0 + 0.004), rear_glass_halft(REAR_Y0 + 0.004), u), 0.010))
    gpts += edge_line(lambda u: canopy_point(lerp(REAR_Y0 + 0.004, REAR_Y1 - 0.004, u),
                                             rear_glass_halft(lerp(REAR_Y0 + 0.004, REAR_Y1 - 0.004, u)) + 0.004, 0.010))
    gpts += edge_line(lambda u: canopy_point(REAR_Y1 - 0.004,
                                             lerp(rear_glass_halft(REAR_Y1 - 0.004), -rear_glass_halft(REAR_Y1 - 0.004), u), 0.010))
    gpts += edge_line(lambda u: canopy_point(lerp(REAR_Y1 - 0.004, REAR_Y0 + 0.004, u),
                                             -rear_glass_halft(lerp(REAR_Y1 - 0.004, REAR_Y0 + 0.004, u)) - 0.004, 0.010))
    polyline_curve("RearWindow_Trim", gpts, 0.013, col_trim, M["Rubber_Trim"], cyclic=True)

    # side window surrounds
    for sx, side in ((1, "L"), (-1, "R")):
        spts = []
        spts += edge_line(lambda u: side_win_point(sx, u, 0.0, 0.010))
        spts += edge_line(lambda u: side_win_point(sx, 1.0, u, 0.010))
        spts += edge_line(lambda u: side_win_point(sx, 1.0 - u, 1.0, 0.010))
        spts += edge_line(lambda u: side_win_point(sx, 0.0, 1.0 - u, 0.010))
        polyline_curve(f"SideWindow_{side}_Trim", spts, 0.012, col_trim, M["Rubber_Trim"],
                       cyclic=True)
    return frame


def build_bvh(body):
    deps = bpy.context.evaluated_depsgraph_get()
    return BVHTree.FromObject(body, deps)
