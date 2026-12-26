"""Body shell, wheel arches, greenhouse, glazing and roof details."""
import bpy
import math
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree
from lib import (COL, deg, clamp, lerp, hermite, catmull_chain, new_mesh,
                 ensure_outward, add_bevel, shade, apply_boolean_diff, make_cylinder,
                 grid_mesh, polyline_curve, new_mesh as _nm, frame_matrix,
                 extrude_polygon)

# ----------------------------------------------------------------------------
# Reference-derived hard points (metres, X width, Y length with front = -Y, Z up)
# ----------------------------------------------------------------------------
Y_FRONT = -2.425
Y_REAR = 2.425
FRONT_AXLE = dict(y=-1.280, z=0.331, cx=0.8450, R=0.331, W=0.275, rim=0.236, arch=0.382)
REAR_AXLE = dict(y=1.345, z=0.340, cx=0.8480, R=0.340, W=0.315, rim=0.245, arch=0.396)

# (y, half-width, shoulder z, centerline z, fender-crest z, bottom z)
BODY_TABLE = [
    (-2.425, 0.580, 0.355, 0.300, 0.350, 0.155),
    (-2.360, 0.700, 0.420, 0.375, 0.425, 0.140),
    (-2.220, 0.840, 0.500, 0.455, 0.520, 0.125),
    (-2.020, 0.945, 0.565, 0.520, 0.605, 0.112),
    (-1.780, 0.990, 0.642, 0.575, 0.675, 0.105),
    (-1.550, 1.010, 0.690, 0.615, 0.722, 0.104),
    (-1.280, 1.020, 0.725, 0.640, 0.752, 0.104),
    (-1.000, 1.000, 0.712, 0.655, 0.736, 0.104),
    (-0.720, 0.970, 0.700, 0.662, 0.714, 0.104),
    (-0.350, 0.955, 0.688, 0.665, 0.698, 0.104),
    (0.020, 0.960, 0.694, 0.670, 0.704, 0.104),
    (0.380, 0.980, 0.707, 0.688, 0.728, 0.104),
    (0.720, 1.005, 0.733, 0.720, 0.775, 0.104),
    (1.020, 1.022, 0.773, 0.765, 0.825, 0.104),
    (1.345, 1.032, 0.802, 0.792, 0.860, 0.104),
    (1.660, 1.022, 0.790, 0.782, 0.842, 0.104),
    (1.950, 0.998, 0.740, 0.735, 0.785, 0.110),
    (2.200, 0.960, 0.690, 0.680, 0.715, 0.130),
    (2.360, 0.905, 0.650, 0.635, 0.660, 0.180),
    (2.425, 0.840, 0.600, 0.585, 0.605, 0.235),
]
_BY = [r[0] for r in BODY_TABLE]
_BW = [r[1] for r in BODY_TABLE]
_BZS = [r[2] for r in BODY_TABLE]
_BZC = [r[3] for r in BODY_TABLE]
_BZF = [r[4] for r in BODY_TABLE]
_BZB = [r[5] for r in BODY_TABLE]

# (y, half-width, base z, roof/top z)
CANOPY_TABLE = [
    (-1.440, 0.560, 0.632, 0.648),
    (-1.300, 0.578, 0.640, 0.744),
    (-1.050, 0.600, 0.648, 0.888),
    (-0.800, 0.615, 0.652, 1.032),
    (-0.550, 0.625, 0.655, 1.216),
    (-0.300, 0.632, 0.660, 1.237),
    (-0.050, 0.634, 0.665, 1.246),
    (0.200, 0.630, 0.678, 1.240),
    (0.420, 0.612, 0.700, 1.212),
    (0.640, 0.582, 0.730, 1.102),
    (0.850, 0.532, 0.758, 0.945),
    (1.040, 0.455, 0.778, 0.835),
    (1.200, 0.360, 0.780, 0.790),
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
    nst = 97
    half_n = None
    rings = []
    for i in range(nst):
        y = lerp(Y_FRONT, Y_REAR, i / (nst - 1))
        half = body_half_section(y)
        half_n = len(half)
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
    body = new_mesh("Body_Shell", verts, faces, col, M["Paint_Yellow"], smooth=True,
                    sharp_angle=None, recalc=True)

    # open the cockpit tub under the greenhouse so the interior is real (not a white
    # deck under the glass): cut a clean bath-tub opening between the sills
    from lib import make_box
    cockpit_cutter = make_box("_cutter_cockpit", (1.14, 1.66, 1.36), (0.0, -0.45, 0.82),
                              col, None, bevel=0.0)
    apply_boolean_diff(body, cockpit_cutter)

    # cut wheel arches with cylinder booleans
    for axle, col_name in ((FRONT_AXLE, "front"), (REAR_AXLE, "rear")):
        for sx in (-1, 1):
            cutter = make_cylinder(
                f"_cutter_{col_name}_{sx}", axle["arch"], 1.2,
                (sx * 0.80, axle["y"], axle["z"]), col, None, axis="X", segments=112)
            apply_boolean_diff(body, cutter)
    add_bevel(body, width=0.012, segments=3, angle=28.0, apply=True)
    shade(body, 44.0)
    body.data.materials.clear()
    body.data.materials.append(M["Paint_Yellow"])
    for p in body.data.polygons:
        p.material_index = 0
    body.name = "Body_Shell"
    body.data.name = "Body_Shell"

    # dark wheel-well liners: partial thin arch shells (upper ~224 deg only, so they
    # never dip below the ground plane) with open outer ends, leaving spokes and brakes
    # visible from outside
    for axle, col_name, tag in ((FRONT_AXLE, "front", "F"), (REAR_AXLE, "rear", "R")):
        for sx, side in ((1, "L"), (-1, "R")):
            cx = axle["cx"]
            u_in = -0.300
            u_out = axle["W"] * 0.5 + (0.006 if tag == "F" else 0.010)
            r = axle["arch"] - 0.004
            liner = _arch_shell(f"WheelWell_Liner_{tag}{side}", sx, cx, axle["y"], axle["z"],
                                r, u_in, u_out, COL["chassis"], M["Intake_Dark"])
            liner["assembly"] = "chassis"
            back = _arch_back(f"WheelWell_Back_{tag}{side}", sx, cx, axle["y"], axle["z"],
                              r - 0.010, u_in - 0.004, COL["chassis"], M["Intake_Dark"])
            back["assembly"] = "chassis"
    return body


def _arch_shell(name, sx, cx, cy, cz, r, u_in, u_out, col, mat, a0=-24.0, a1=204.0, n=44):
    """Partial (upper) lathe of a thin closed rectangular profile around the X axis."""
    from lib import deg, lerp, new_mesh, shade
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
    """Partial fan closing the inner end of the wheel-well liner."""
    from lib import deg, lerp, new_mesh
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
    py = canopy_point(min(1.19, y + dy), t) - canopy_point(max(-1.43, y - dy), t)
    tc = clamp(t, -0.998, 0.998)
    pt = canopy_point(y, min(1.0, tc + dt)) - canopy_point(y, max(-1.0, tc - dt))
    n = pt.cross(py)
    if n.length < 1e-9:
        return Vector((0, 0, 1))
    n.normalize()
    if n.z < 0:
        n = -n
    return n


SIDE_BOTTOM_S = 0.992
SIDE_TOP_S = 0.775

# --- windscreen opening ----------------------------------------------------
# Canopy-parameter `t` trapezoid: wide at the cowl, narrow at the roof header.
# The old rectangle (|t| < 0.822 for every station) ran the screen edge right
# up to the side glass, leaving a ~1 cm A-pillar that the overlapping glass
# panes hid completely. Solving the widest header half-width that still leaves
# a 60 mm visible pillar between the screen edge and the side glass gives 0.635.
WS_Y0, WS_Y1 = -1.348, -0.462
WS_T_BASE = 0.900
WS_T_TOP = 0.635


def ws_half_t(y):
    """Half-width of the windscreen opening in canopy parameter t."""
    return lerp(WS_T_BASE, WS_T_TOP, clamp((y - WS_Y0) / (WS_Y1 - WS_Y0)))


def side_front(s):
    """Front (y) of the side glass at canopy side parameter s."""
    v = (SIDE_BOTTOM_S - s) / (SIDE_BOTTOM_S - SIDE_TOP_S)
    return lerp(-0.706, -0.502, v)


def side_rear(s):
    """Rear (y) of the side glass at canopy side parameter s."""
    v = (SIDE_BOTTOM_S - s) / (SIDE_BOTTOM_S - SIDE_TOP_S)
    return lerp(0.307, 0.102, v)


def canopy_hole(y, t):
    s = abs(t)
    # Skin holes are cut per grid cell, so their boundary can land up to half a
    # cell (5-10 mm) either side of the ideal edge. Keep the hole edge right at
    # the trim line (HOLE_IN) so that jitter stays under the rubber tube instead
    # of showing as a stair-stepped skin fringe through the glass.
    if WS_Y0 + 0.008 < y < WS_Y1 - 0.008 and s < ws_half_t(y) - 0.004:
        return True
    # side windows
    if 0.781 < s < 0.986:
        if side_front(s) + 0.006 < y < side_rear(s) - 0.006:
            return True
    # rear louver / engine cover panel (opaque panel hides the hole edge)
    if 0.556 < y < 1.044 and s < 0.706:
        return True
    return False


def side_win_point(sx, u, v, offset=0.0):
    """u: 0 front -> 1 rear, v: 0 bottom -> 1 top."""
    s = lerp(SIDE_BOTTOM_S, SIDE_TOP_S, v)
    yf = side_front(s)
    yr = lerp(0.307, 0.102, v)
    y = lerp(yf, yr, u)
    return canopy_point(y, sx * s, offset)


def build_canopy(M):
    col_glass = COL["glass"]
    col_body = COL["body"]
    col_trim = COL["trim"]

    # --- white roof / pillar skeleton with window holes --------------------
    ny, nt = 124, 116
    ys = [lerp(-1.44, 1.20, j / ny) for j in range(ny + 1)]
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
    frame = new_mesh("Canopy_RoofAndPillars", verts, faces, col_body, M["Paint_Yellow"],
                     smooth=True, outward_hint=lambda c: Vector((c.x, 0.0, c.z - 0.63)))
    frame.name = "Canopy_RoofAndPillars"

    # --- windscreen ---------------------------------------------------------
    def ws_fn(u, v):
        y = lerp(WS_Y0, WS_Y1, v)
        half = min(0.985, ws_half_t(y) + 0.010)
        return canopy_point(y, lerp(-half, half, u), 0.004)

    ws = grid_mesh("Windshield_Glass", ws_fn, 30, 30, col_glass, M["Glass_Windscreen"],
                   outward_hint=lambda c: Vector((c.x, -0.2, 0.9)))
    ws["assembly"] = "glass"

    # --- side windows -------------------------------------------------------
    for sx, side in ((1, "L"), (-1, "R")):
        def sw_fn(u, v, sx=sx):
            return side_win_point(sx, u, v, 0.006)
        sw = grid_mesh(f"SideWindow_{side}_Glass", sw_fn, 26, 12, col_glass,
                       M["Glass_Tinted"], outward_hint=lambda c: Vector((c.x, 0, 0.25)))
        sw["assembly"] = "glass"

    # --- rear deck / engine cover louver panel ------------------------------
    def rear_fn(u, v):
        t = lerp(-0.745, 0.745, u)
        y = lerp(0.518, 1.088, v)
        return canopy_point(y, t, 0.004)

    rear = grid_mesh("EngineCover_LouverPanel", rear_fn, 24, 22, COL["aero"], M["Carbon_Weave"],
                     outward_hint=lambda c: Vector((c.x, 0.3, 0.8)))
    rear["assembly"] = "aero"
    # raised louver slats following the rear slope
    for k, y0 in enumerate((0.575, 0.648, 0.721, 0.794, 0.867, 0.940, 1.007)):
        verts_s, faces_s = [], []
        nt_s = 16
        cols_idx = []
        for t in [lerp(-0.64, 0.64, i / nt_s) for i in range(nt_s + 1)]:
            base = canopy_point(y0, t, 0.006)
            top = canopy_point(y0 + 0.022, t, 0.026)
            toe = canopy_point(y0 + 0.048, t, 0.005)
            a = len(verts_s)
            verts_s += [base, top, toe]
            cols_idx.append((a, a + 1, a + 2))
        for i in range(nt_s):
            a, b, c = cols_idx[i]
            a2, b2, c2 = cols_idx[i + 1]
            faces_s += [(a, a2, b2, b), (b, b2, c2, c)]
        slat = new_mesh(f"EngineCover_Louver_{k + 1:02d}", verts_s, faces_s, COL["aero"],
                        M["Carbon_Matte"], smooth=True,
                        outward_hint=lambda c: Vector((0.0, 0.45, 0.9)))
        slat["assembly"] = "aero"

    # --- rubber / black perimeter trims ------------------------------------
    def edge_line(param_fn, per=18):
        return [param_fn(i / per) for i in range(per + 1)]

    # windscreen perimeter
    wpts = []
    wpts += edge_line(lambda u: canopy_point(WS_Y0, lerp(-ws_half_t(WS_Y0), ws_half_t(WS_Y0), u), 0.009))
    wpts += edge_line(lambda u: canopy_point(lerp(WS_Y0, WS_Y1, u), ws_half_t(lerp(WS_Y0, WS_Y1, u)), 0.009))
    wpts += edge_line(lambda u: canopy_point(WS_Y1, lerp(ws_half_t(WS_Y1), -ws_half_t(WS_Y1), u), 0.009))
    wpts += edge_line(lambda u: canopy_point(lerp(WS_Y1, WS_Y0, u), -ws_half_t(lerp(WS_Y1, WS_Y0, u)), 0.009))
    polyline_curve("Windshield_Trim", wpts, 0.015, col_trim, M["Rubber_Trim"], cyclic=True)
    # rear panel perimeter
    rpts = []
    rpts += edge_line(lambda u: canopy_point(0.518, lerp(-0.745, 0.745, u), 0.008))
    rpts += edge_line(lambda u: canopy_point(lerp(0.518, 1.088, u), 0.745, 0.008))
    rpts += edge_line(lambda u: canopy_point(1.088, lerp(0.745, -0.745, u), 0.008))
    rpts += edge_line(lambda u: canopy_point(lerp(1.088, 0.518, u), -0.745, 0.008))
    polyline_curve("EngineCover_Trim", rpts, 0.010, col_trim, M["Rubber_Trim"], cyclic=True)
    for sx, side in ((1, "L"), (-1, "R")):
        spts = []
        spts += edge_line(lambda u: side_win_point(sx, u, 0.0, 0.010))
        spts += edge_line(lambda u: side_win_point(sx, 1.0, u, 0.010))
        spts += edge_line(lambda u: side_win_point(sx, 1.0 - u, 1.0, 0.010))
        spts += edge_line(lambda u: side_win_point(sx, 0.0, 1.0 - u, 0.010))
        polyline_curve(f"SideWindow_{side}_Trim", spts, 0.013, col_trim, M["Rubber_Trim"],
                       cyclic=True)

    # --- black sunstrip banner (blank, no brand lettering) ------------------
    def banner_fn(u, v):
        y = lerp(-0.662, WS_Y1, v)
        half = min(0.985, ws_half_t(y) + 0.004)
        return canopy_point(y, lerp(-half, half, u), 0.010)

    grid_mesh("Windshield_Sunstrip", banner_fn, 24, 4, col_glass, M["Banner_Black"],
              outward_hint=lambda c: Vector((0, -0.3, 0.9)))
    return frame


def build_roof_scoop(M):
    """Roof intake blister.

    The blister is authored relative to the canopy crown (offsets in metres from
    the roof surface) so that it stays seated on the roof whatever the
    greenhouse height is - the GT1 roof is raised to fit the reference driver.
    Station offsets: (y, half-width, below roof, above roof).
    """
    col = COL["aero"]
    stations = [
        (-0.360, 0.150, -0.030, 0.036),
        (-0.220, 0.162, -0.030, 0.030),
        (0.000, 0.155, -0.030, 0.024),
        (0.220, 0.138, -0.030, 0.021),
        (0.400, 0.105, -0.030, 0.017),
        (0.470, 0.058, -0.030, 0.004),
    ]
    nseg = 20
    verts, faces = [], []
    for y, w, dlo, dhi in stations:
        crown = canopy_params(y)[2]
        zb, zt = crown + dlo, crown + dhi
        zm = 0.5 * (zb + zt)
        hh = 0.5 * (zt - zb)
        for i in range(nseg):
            a = 2 * math.pi * i / nseg
            cu, sv = math.cos(a), math.sin(a)
            x = w * math.copysign(abs(cu) ** 0.58, cu)
            z = zm + hh * math.copysign(abs(sv) ** 0.62, sv)
            verts.append((x, y, z))
    ns = len(stations)
    for s in range(ns - 1):
        for i in range(nseg):
            j = (i + 1) % nseg
            a, b = s * nseg + i, s * nseg + j
            c, d = (s + 1) * nseg + j, (s + 1) * nseg + i
            faces.append((a, b, c, d))
    faces.append(tuple(range(nseg)))
    last = (ns - 1) * nseg
    faces.append(tuple(reversed(range(last, last + nseg))))
    scoop = new_mesh("RoofScoop_Carbon", verts, faces, col, M["Carbon_Weave"],
                     smooth=True, recalc=True)
    add_bevel(scoop, width=0.010, segments=2, angle=35.0)
    shade(scoop, 48.0)
    scoop["assembly"] = "aero"

    # black intake mouth at the front of the scoop, centred on the exposed
    # nose band (roof surface -> scoop lip) so the opening stays fully visible
    y_mouth = -0.366
    crown = canopy_params(y_mouth)[2]
    nose_top = crown + stations[0][3]
    mz = 0.5 * (crown + nose_top)
    n = Vector((0, -0.97, 0.24)).normalized()
    fr = frame_matrix((0, y_mouth, mz), n, x_hint=(1, 0, 0))
    rx, rz = 0.105, 0.015
    pts = []
    for i in range(40):
        a = 2 * math.pi * i / 40
        pts.append((rx * math.cos(a), rz * math.sin(a)))
    mouth = extrude_polygon("RoofScoop_IntakeMouth", pts, 0.0, 0.006, fr, col,
                            M["Intake_Dark"], bevel=0.0)
    mouth["assembly"] = "aero"
    # two slim vertical strakes across the intake mouth
    for k, xo in enumerate((-0.040, 0.040)):
        vm = fr @ Matrix.Translation((xo, 0.0, 0.005)) @ Matrix.Diagonal((0.008, 0.0135, 0.004, 1.0))
        v = new_mesh(f"RoofScoop_Vane_{k + 1}", [(-1, -1, -1), (1, -1, -1), (1, 1, -1), (-1, 1, -1),
                                                (-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1)],
                     [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)],
                     col, M["Carbon_Matte"], smooth=True, recalc=True)
        v.matrix_world = vm
        v["assembly"] = "aero"

    # roof antenna (short whip on the rear deck)
    crown = canopy_params(0.520)[2]
    ant = make_cylinder("Roof_Antenna", 0.0045, 0.142, (0, 0.520, crown - 0.014), COL["trim"],
                        M["Trim_Black"], axis="Z", segments=12)
    ant["assembly"] = "trim"
    make_cylinder("Roof_Antenna_Base", 0.017, 0.020, (0, 0.520, crown - 0.005), COL["trim"],
                  M["Carbon_Matte"], axis="Z", segments=24)


def build_bvh(body):
    deps = bpy.context.evaluated_depsgraph_get()
    return BVHTree.FromObject(body, deps)
