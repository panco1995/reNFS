"""Body shell, wheel arches, greenhouse, glazing and roof details (F40 rebuild)."""
import bpy
import math
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree
from lib import (COL, deg, clamp, lerp, hermite, catmull_chain, new_mesh,
                 ensure_outward, add_bevel, shade, apply_boolean_diff, make_cylinder,
                 grid_mesh, polyline_curve, frame_matrix, extrude_polygon, make_box)

# ----------------------------------------------------------------------------
# Published F40 dimensions (metres, +X left (L) / -X right (R), Y length front = -Y, Z up)
# 4.358 x 1.972 x 1.124 m; wheelbase 2.450 m; tracks 1.591 / 1.606 m
# ----------------------------------------------------------------------------
Y_FRONT = -2.179
Y_REAR = 2.179
FRONT_AXLE = dict(y=-1.230, z=0.322, cx=0.7955, R=0.322, W=0.235, rimR=0.216, arch=0.352)
REAR_AXLE = dict(y=1.220, z=0.333, cx=0.8030, R=0.333, W=0.335, rimR=0.220, arch=0.366)

# (y, half-width, shoulder z, centerline z, fender-crest z, bottom z)
BODY_TABLE = [
    (-2.179, 0.660, 0.400, 0.350, 0.400, 0.135),
    (-2.120, 0.760, 0.442, 0.382, 0.442, 0.118),
    (-2.020, 0.845, 0.486, 0.415, 0.490, 0.108),
    (-1.880, 0.905, 0.538, 0.452, 0.552, 0.104),
    (-1.700, 0.945, 0.606, 0.502, 0.630, 0.102),
    (-1.470, 0.968, 0.672, 0.552, 0.702, 0.102),
    (-1.230, 0.976, 0.722, 0.602, 0.752, 0.102),
    (-0.980, 0.978, 0.758, 0.678, 0.784, 0.102),
    (-0.700, 0.975, 0.788, 0.758, 0.800, 0.102),
    (-0.380, 0.972, 0.812, 0.802, 0.820, 0.102),
    (-0.020, 0.970, 0.828, 0.822, 0.834, 0.102),
    (0.360, 0.972, 0.843, 0.838, 0.848, 0.102),
    (0.720, 0.980, 0.856, 0.850, 0.862, 0.104),
    (1.050, 0.986, 0.863, 0.856, 0.868, 0.106),
    (1.220, 0.986, 0.866, 0.858, 0.870, 0.108),
    (1.480, 0.984, 0.864, 0.856, 0.866, 0.112),
    (1.740, 0.976, 0.855, 0.846, 0.858, 0.120),
    (1.960, 0.952, 0.836, 0.822, 0.840, 0.136),
    (2.110, 0.910, 0.806, 0.788, 0.810, 0.160),
    (2.179, 0.858, 0.772, 0.750, 0.776, 0.186),
]
_BY = [r[0] for r in BODY_TABLE]
_BW = [r[1] for r in BODY_TABLE]
_BZS = [r[2] for r in BODY_TABLE]
_BZC = [r[3] for r in BODY_TABLE]
_BZF = [r[4] for r in BODY_TABLE]
_BZB = [r[5] for r in BODY_TABLE]

# (y, half-width, base z, roof/top z)
#
# The roof line is raised 105 mm at the crown (tapered to nothing at the
# windscreen base and at the tail): the reference driver (Dr_170) only fits
# under the original 1.124 m roof with the seat on the floor pan, and that
# puts the cabin floor *below* the chassis undertray - the underbody panel
# then cuts through the carpet.  Raising the greenhouse lets the seat, the
# floor pan and the console go back up to a sane height (see interior.py
# SEAT_DZ / FLOOR_DZ), exactly like the GT1 greenhouse raise.
CANOPY_TABLE = [
    (-0.760, 0.540, 0.778, 0.790),
    (-0.680, 0.590, 0.790, 0.815),
    (-0.560, 0.632, 0.802, 0.894),
    (-0.400, 0.672, 0.814, 0.990),
    (-0.240, 0.698, 0.824, 1.076),
    (-0.060, 0.712, 0.832, 1.150),
    (0.120, 0.714, 0.838, 1.202),
    (0.280, 0.706, 0.844, 1.227),
    (0.440, 0.692, 0.848, 1.216),
    (0.600, 0.668, 0.850, 1.176),
    (0.760, 0.635, 0.850, 1.104),
    (0.900, 0.598, 0.848, 1.000),
    (0.990, 0.570, 0.846, 0.905),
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
    body = new_mesh("Body_Shell", verts, faces, col, M["Paint_Red"], smooth=True,
                    sharp_angle=None, recalc=True)

    # cockpit opening under the greenhouse so the interior is real
    cockpit_cutter = make_box("_cutter_cockpit", (1.28, 1.45, 1.30), (0.0, -0.05, 0.82),
                              col, None, bevel=0.0)
    apply_boolean_diff(body, cockpit_cutter)

    # pedal-box recess ahead of the cockpit tub: the reference driver's legs are
    # almost straight in this low seat and need 0.14 m more footwell than the
    # original panel position allowed.  The recess keeps the full tub width and
    # stops at the top of the footwell panel, so the cowl and the hood stay
    # untouched (see interior.py FOOTWELL_DY).
    footwell_cutter = make_box("_cutter_footwell", (1.28, 0.14, 0.445), (0.0, -0.845, 0.3925),
                               col, None, bevel=0.0)
    apply_boolean_diff(body, footwell_cutter)

    # wheel arches
    for axle, col_name in ((FRONT_AXLE, "front"), (REAR_AXLE, "rear")):
        for sx in (-1, 1):
            cutter = make_cylinder(
                f"_cutter_{col_name}_{sx}", axle["arch"], 0.62,
                (sx * (axle["cx"] + 0.05), axle["y"], axle["z"]), col, None,
                axis="X", segments=112)
            apply_boolean_diff(body, cutter)
    add_bevel(body, width=0.012, segments=3, angle=28.0, apply=True)
    shade(body, 44.0)
    body.data.materials.clear()
    body.data.materials.append(M["Paint_Red"])
    for p in body.data.polygons:
        p.material_index = 0
    body.name = "Body_Shell"
    body.data.name = "Body_Shell"

    # dark wheel-well liners (upper partial arch shells) + inner backs
    for axle, col_name, tag in ((FRONT_AXLE, "front", "F"), (REAR_AXLE, "rear", "R")):
        for sx, side in ((1, "L"), (-1, "R")):
            cx = axle["cx"]
            u_in = -0.235 if tag == "F" else -0.285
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
    py = canopy_point(min(0.989, y + dy), t) - canopy_point(max(-0.759, y - dy), t)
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
    return lerp(0.845, 0.760, clamp((y - 0.480) / (0.895 - 0.480)))


SIDE_BOTTOM_S = 0.998
SIDE_TOP_S = 0.700
# front edge of the side glass as a (s, y) polyline following the A-pillar;
# it stays outside the windscreen opening so a real pillar strip remains
SIDE_FRONT_PTS = [(0.998, -0.600), (0.940, -0.500), (0.880, -0.420),
                  (0.840, -0.300), (0.810, -0.200), (0.790, -0.110),
                  (0.750, -0.085), (0.700, -0.045)]
SIDE_REAR = (0.480, 0.360)      # (bottom s, top s) rear edge of side glass
# windscreen opening: a straight-sided trapezoid in canopy parameter t (see
# 996 body.py) - the old world-space half-width flared the screen into the
# canopy shoulder and swallowed the A-pillar. 0.620 keeps a 60 mm pillar.
WS_Y0, WS_Y1 = -0.735, -0.105
WS_T_BASE = 0.900               # windscreen half-width in canopy t at the cowl
WS_T_TOP = 0.620                # windscreen half-width in canopy t at the header


def side_front(s):
    """Front (y) of the side glass at canopy side parameter s."""
    pts = SIDE_FRONT_PTS
    if s >= pts[0][0]:
        return pts[0][1]
    for (s0, y0), (s1, y1) in zip(pts, pts[1:]):
        if s >= s1:
            t = (s0 - s) / max(1e-6, s0 - s1)
            return lerp(y0, y1, t)
    return pts[-1][1]


def side_rear(s):
    v = clamp((SIDE_BOTTOM_S - s) / (SIDE_BOTTOM_S - SIDE_TOP_S))
    return lerp(SIDE_REAR[0], SIDE_REAR[1], v)


def ws_half_t(y):
    """Half-width of the windscreen opening in canopy parameter t."""
    return lerp(WS_T_BASE, WS_T_TOP, clamp((y - WS_Y0) / (WS_Y1 - WS_Y0)))


def canopy_hole(y, t):
    s = abs(t)
    # windscreen
    # Skin holes are cut per grid cell, so their boundary can land up to half a
    # cell (5-10 mm) either side of the ideal edge; keep the hole edge on the
    # trim line so the jitter hides under the rubber tube instead of showing as
    # a stair-stepped skin fringe through the glass.
    if WS_Y0 + 0.008 < y < WS_Y1 - 0.008 and s < ws_half_t(y) - 0.004:
        return True
    # side windows
    if SIDE_TOP_S + 0.004 < s < SIDE_BOTTOM_S - 0.004:
        front = side_front(s)
        rear = side_rear(s)
        if front + 0.006 < y < rear - 0.006:
            return True
    # rear screen
    if 0.500 < y < 0.880:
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
    yf = side_front(s)
    yr = side_rear(s)
    y = lerp(yf, yr, u)
    return canopy_point(y, sx * s, offset)


def build_canopy(M):
    col_glass = COL["glass"]
    col_body = COL["body"]
    col_trim = COL["trim"]

    # roof / pillar skin with window holes
    ny, nt = 128, 116
    ys = [lerp(-0.760, 0.990, j / ny) for j in range(ny + 1)]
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
    frame = new_mesh("Canopy_RoofAndPillars", verts, faces, col_body, M["Paint_Red"],
                     smooth=True, outward_hint=lambda c: Vector((c.x, 0.0, c.z - 0.70)))

    # dark headliner just inside the painted roof / pillars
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
        y = lerp(-0.750, -0.098, v)
        half = min(0.958, ws_half_t(y) + 0.010)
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

    # rear screen
    def rear_fn(u, v):
        y = lerp(0.488, 0.892, v)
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
    wpts += edge_line(lambda u: canopy_point(-0.744, lerp(-ws_half_t(-0.744), ws_half_t(-0.744), u), 0.009))
    wpts += edge_line(lambda u: canopy_point(lerp(-0.744, -0.112, u), ws_half_t(lerp(-0.744, -0.112, u)), 0.009))
    wpts += edge_line(lambda u: canopy_point(-0.112, lerp(ws_half_t(-0.112), -ws_half_t(-0.112), u), 0.009))
    wpts += edge_line(lambda u: canopy_point(lerp(-0.112, -0.744, u), -ws_half_t(lerp(-0.112, -0.744, u)), 0.009))
    polyline_curve("Windshield_Trim", wpts, 0.014, col_trim, M["Rubber_Trim"], cyclic=True)

    rpts = []
    rpts += edge_line(lambda u: canopy_point(0.492, lerp(-0.845, 0.845, u), 0.009))
    rpts += edge_line(lambda u: canopy_point(lerp(0.492, 0.886, u),
                                             rear_glass_halft(lerp(0.492, 0.886, u)) + 0.006, 0.009))
    rpts += edge_line(lambda u: canopy_point(0.886, lerp(0.766, -0.766, u), 0.009))
    rpts += edge_line(lambda u: canopy_point(lerp(0.886, 0.492, u),
                                             -rear_glass_halft(lerp(0.886, 0.492, u)) - 0.006, 0.009))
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
