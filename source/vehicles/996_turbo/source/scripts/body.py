"""Body shell, wheel arches, greenhouse, glazing and roof details (996 Turbo)."""
import bpy
import math
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree
from lib import (COL, deg, clamp, lerp, hermite, catmull_chain, new_mesh,
                 ensure_outward, add_bevel, shade, apply_boolean_diff, make_cylinder,
                 grid_mesh, polyline_curve, frame_matrix, extrude_polygon, make_box)

# ----------------------------------------------------------------------------
# Reference-derived hard points (metres, +X left (L) / -X right (R), Y length front = -Y, Z up)
# 996 Turbo widebody: 1.951 x 4.436 x 1.276 m; wheelbase 2.360 m
# ----------------------------------------------------------------------------
Y_FRONT = -2.226
Y_REAR = 2.210
FRONT_AXLE = dict(y=-1.187, z=0.315, cx=0.7420, R=0.315, W=0.235, rimR=0.230, arch=0.346)
REAR_AXLE = dict(y=1.173, z=0.315, cx=0.7500, R=0.315, W=0.305, rimR=0.236, arch=0.348)

# (y, half-width, shoulder z, centerline z, fender-crest z, bottom z)
BODY_TABLE = [
    (-2.226, 0.640, 0.505, 0.455, 0.505, 0.130),
    (-2.180, 0.745, 0.545, 0.478, 0.550, 0.116),
    (-2.100, 0.825, 0.580, 0.515, 0.590, 0.108),
    (-2.000, 0.868, 0.618, 0.548, 0.632, 0.106),
    (-1.850, 0.905, 0.695, 0.600, 0.725, 0.105),
    (-1.650, 0.925, 0.755, 0.670, 0.790, 0.108),
    (-1.400, 0.932, 0.785, 0.716, 0.803, 0.105),
    (-1.187, 0.932, 0.800, 0.742, 0.806, 0.105),
    (-0.980, 0.925, 0.808, 0.810, 0.805, 0.105),
    (-0.720, 0.916, 0.818, 0.820, 0.820, 0.105),
    (-0.350, 0.910, 0.828, 0.828, 0.828, 0.105),
    (0.020, 0.910, 0.832, 0.832, 0.832, 0.105),
    (0.380, 0.915, 0.836, 0.836, 0.838, 0.105),
    (0.720, 0.928, 0.845, 0.845, 0.850, 0.105),
    (1.000, 0.934, 0.855, 0.855, 0.860, 0.105),
    (1.173, 0.934, 0.858, 0.860, 0.866, 0.105),
    (1.450, 0.930, 0.850, 0.858, 0.862, 0.108),
    (1.750, 0.910, 0.835, 0.850, 0.856, 0.115),
    (2.000, 0.868, 0.805, 0.830, 0.838, 0.135),
    (2.150, 0.805, 0.775, 0.805, 0.815, 0.165),
    (2.210, 0.720, 0.705, 0.740, 0.750, 0.205),
]
_BY = [r[0] for r in BODY_TABLE]
_BW = [r[1] for r in BODY_TABLE]
_BZS = [r[2] for r in BODY_TABLE]
_BZC = [r[3] for r in BODY_TABLE]
_BZF = [r[4] for r in BODY_TABLE]
_BZB = [r[5] for r in BODY_TABLE]

# (y, half-width, base z, roof/top z)
CANOPY_TABLE = [
    (-1.060, 0.560, 0.790, 0.802),
    (-0.950, 0.640, 0.800, 0.842),
    (-0.800, 0.700, 0.808, 0.930),
    (-0.600, 0.752, 0.815, 1.035),
    (-0.400, 0.778, 0.820, 1.125),
    (-0.220, 0.788, 0.824, 1.195),
    (-0.100, 0.790, 0.826, 1.240),
    (0.060, 0.790, 0.830, 1.266),
    (0.220, 0.785, 0.834, 1.275),
    (0.380, 0.775, 0.838, 1.260),
    (0.520, 0.768, 0.842, 1.212),
    (0.680, 0.748, 0.846, 1.110),
    (0.820, 0.712, 0.850, 0.990),
    (0.890, 0.688, 0.852, 0.925),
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
    nst = 101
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
    body = new_mesh("Body_Shell", verts, faces, col, M["Paint_Blue"], smooth=True,
                    sharp_angle=None, recalc=True)

    # cockpit opening under the greenhouse so the interior is real
    cockpit_cutter = make_box("_cutter_cockpit", (1.44, 1.76, 1.42), (0.0, -0.04, 0.85),
                              col, None, bevel=0.0)
    apply_boolean_diff(body, cockpit_cutter)

    # wheel arches
    for axle, col_name in ((FRONT_AXLE, "front"), (REAR_AXLE, "rear")):
        for sx in (-1, 1):
            cutter = make_cylinder(
                f"_cutter_{col_name}_{sx}", axle["arch"], 1.2,
                (sx * 0.80, axle["y"], axle["z"]), col, None, axis="X", segments=112)
            apply_boolean_diff(body, cutter)
    add_bevel(body, width=0.012, segments=3, angle=28.0, apply=True)
    shade(body, 44.0)
    body.data.materials.clear()
    body.data.materials.append(M["Paint_Blue"])
    for p in body.data.polygons:
        p.material_index = 0
    body.name = "Body_Shell"
    body.data.name = "Body_Shell"

    # dark wheel-well liners (upper partial arch shells) + inner backs
    for axle, col_name, tag in ((FRONT_AXLE, "front", "F"), (REAR_AXLE, "rear", "R")):
        for sx, side in ((1, "L"), (-1, "R")):
            cx = axle["cx"]
            u_in = -0.240 if tag == "F" else -0.290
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
        # single-sided is enough: materials render double sided (avoids glTF
        # "mesh not valid" warnings from duplicated opposite-winding tris)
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
    py = canopy_point(min(0.889, y + dy), t) - canopy_point(max(-1.059, y - dy), t)
    tc = clamp(t, -0.998, 0.998)
    pt = canopy_point(y, min(1.0, tc + dt)) - canopy_point(y, max(-1.0, tc - dt))
    n = pt.cross(py)
    if n.length < 1e-9:
        return Vector((0, 0, 1))
    n.normalize()
    if n.z < 0:
        n = -n
    return n


def rear_glass_halft(y):
    return lerp(0.860, 0.780, clamp((y - 0.500) / (0.890 - 0.500)))


SIDE_BOTTOM_S = 0.998
SIDE_TOP_S = 0.775
SIDE_FRONT = (-0.440, -0.190)   # (bottom s, top s) front edge of side glass
SIDE_REAR = (0.590, 0.430)      # (bottom s, top s) rear edge of side glass
# windscreen opening: a straight-sided trapezoid in canopy parameter t (wide at
# the cowl, narrow at the roof header). The old version divided a world-space
# half-width by w(y), which flared the screen out to the canopy shoulder at the
# cowl (clamped at 0.965) and left no A-pillar strip between screen and side
# glass. Solving the widest header half-width that still leaves a 60 mm visible
# pillar gives 0.655.
WS_Y0, WS_Y1 = -0.935, -0.150
WS_T_BASE = 0.900               # windscreen half-width in canopy t at the cowl
WS_T_TOP = 0.655                # windscreen half-width in canopy t at the header


def ws_half_t(y):
    """Half-width of the windscreen opening in canopy parameter t."""
    return lerp(WS_T_BASE, WS_T_TOP, clamp((y - WS_Y0) / (WS_Y1 - WS_Y0)))


def canopy_hole(y, t):
    s = abs(t)
    # windscreen (A-pillar strip left between this and the side window)
    # Skin holes are cut per grid cell, so their boundary can land up to half a
    # cell (5-10 mm) either side of the ideal edge; keep the hole edge on the
    # trim line so the jitter hides under the rubber tube instead of showing as
    # a stair-stepped skin fringe through the glass.
    if WS_Y0 + 0.008 < y < WS_Y1 - 0.008 and s < ws_half_t(y) - 0.004:
        return True
    # side windows
    if SIDE_TOP_S + 0.004 < s < SIDE_BOTTOM_S - 0.004:
        v = clamp((SIDE_BOTTOM_S - s) / (SIDE_BOTTOM_S - SIDE_TOP_S))
        front = lerp(SIDE_FRONT[0], SIDE_FRONT[1], v)
        rear = lerp(SIDE_REAR[0], SIDE_REAR[1], v)
        if front + 0.006 < y < rear - 0.006:
            return True
    # rear screen
    if 0.512 < y < 0.878:
        tm = max(0.10, rear_glass_halft(y) - 0.004)
        if s < tm:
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
    yf = lerp(SIDE_FRONT[0], SIDE_FRONT[1], v)
    yr = lerp(SIDE_REAR[0], SIDE_REAR[1], v)
    y = lerp(yf, yr, u)
    return canopy_point(y, sx * s, offset)


def build_canopy(M):
    col_glass = COL["glass"]
    col_body = COL["body"]
    col_trim = COL["trim"]

    # roof / pillar skin with window holes
    ny, nt = 128, 116
    ys = [lerp(-1.06, 0.89, j / ny) for j in range(ny + 1)]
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
    frame = new_mesh("Canopy_RoofAndPillars", verts, faces, col_body, M["Paint_Blue"],
                     smooth=True, outward_hint=lambda c: Vector((c.x, 0.0, c.z - 0.70)))

    # dark headliner just inside the painted roof / pillars (hides the silver inner face)
    hverts, hfaces = [], []
    for j, y in enumerate(ys):
        for i, t in enumerate(ts):
            hverts.append(canopy_point(y, t, -0.012))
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
        y = lerp(-0.955, -0.135, v)
        half = min(0.962, ws_half_t(y) + 0.010)
        t = lerp(-half, half, u)
        return canopy_point(y, t, 0.004)

    ws = grid_mesh("Windshield_Glass", ws_fn, 32, 26, col_glass, M["Glass_Windscreen"],
                   outward_hint=lambda c: Vector((c.x, -0.25, 0.9)))
    ws["assembly"] = "glass"

    # side windows
    for sx, side in ((1, "L"), (-1, "R")):
        def sw_fn(u, v, sx=sx):
            return side_win_point(sx, u, v, 0.006)
        sw = grid_mesh(f"SideWindow_{side}_Glass", sw_fn, 26, 12, col_glass,
                       M["Glass_Tinted"], outward_hint=lambda c: Vector((c.x, 0, 0.25)))
        sw["assembly"] = "glass"

    # rear screen (fastback)
    def rear_fn(u, v):
        y = lerp(0.500, 0.890, v)
        ht = rear_glass_halft(y)
        t = lerp(-ht, ht, u)
        return canopy_point(y, t, 0.005)

    rear = grid_mesh("RearWindow_Glass", rear_fn, 26, 22, col_glass, M["Glass_Tinted"],
                     outward_hint=lambda c: Vector((c.x, 0.5, 0.8)))
    rear["assembly"] = "glass"

    # rubber perimeter trims
    def edge_line(fn, per=18):
        return [fn(i / per) for i in range(per + 1)]

    wpts = []
    wpts += edge_line(lambda u: canopy_point(-0.948, lerp(-ws_half_t(-0.948), ws_half_t(-0.948), u), 0.009))
    wpts += edge_line(lambda u: canopy_point(lerp(-0.948, -0.142, u), ws_half_t(lerp(-0.948, -0.142, u)), 0.009))
    wpts += edge_line(lambda u: canopy_point(-0.142, lerp(ws_half_t(-0.142), -ws_half_t(-0.142), u), 0.009))
    wpts += edge_line(lambda u: canopy_point(lerp(-0.142, -0.948, u), -ws_half_t(lerp(-0.142, -0.948, u)), 0.009))
    polyline_curve("Windshield_Trim", wpts, 0.014, col_trim, M["Rubber_Trim"], cyclic=True)

    rpts = []
    rpts += edge_line(lambda u: canopy_point(0.506, lerp(-0.925, 0.925, u), 0.009))
    rpts += edge_line(lambda u: canopy_point(lerp(0.506, 0.886, u),
                                             rear_glass_halft(lerp(0.506, 0.886, u)) + 0.006, 0.009))
    rpts += edge_line(lambda u: canopy_point(0.886, lerp(0.814, -0.814, u), 0.009))
    rpts += edge_line(lambda u: canopy_point(lerp(0.886, 0.506, u),
                                             -rear_glass_halft(lerp(0.506, 0.886, u)) - 0.006, 0.009))
    polyline_curve("RearWindow_Trim", rpts, 0.012, col_trim, M["Rubber_Trim"], cyclic=True)

    for sx, side in ((1, "L"), (-1, "R")):
        spts = []
        spts += edge_line(lambda u: side_win_point(sx, u, 0.0, 0.009))
        spts += edge_line(lambda u: side_win_point(sx, 1.0, u, 0.009))
        spts += edge_line(lambda u: side_win_point(sx, 1.0 - u, 1.0, 0.009))
        spts += edge_line(lambda u: side_win_point(sx, 0.0, 1.0 - u, 0.009))
        polyline_curve(f"SideWindow_{side}_Trim", spts, 0.012, col_trim, M["Rubber_Trim"],
                       cyclic=True)
    return frame


def build_bvh(body):
    deps = bpy.context.evaluated_depsgraph_get()
    return BVHTree.FromObject(body, deps)
