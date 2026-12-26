"""Body shell, wheel arches, boxy three-box greenhouse, glazing and roof details
for the Santana 2003 rebuild (classic Passat-B2-derived Shanghai VW sedan).

Published figures used for calibration (mm): 4546 × 1710 × 1427, wheelbase 2548,
tracks 1414 / 1422, tyres 195/60 R14, steel wheels 6Jx14.
"""
import bpy
import math
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree
from lib import (COL, deg, clamp, lerp, hermite, catmull_chain, new_mesh,
                 ensure_outward, add_bevel, shade, apply_boolean_diff, make_cylinder,
                 grid_mesh, polyline_curve, frame_matrix, extrude_polygon, make_box)

# ----------------------------------------------------------------------------
# Published Santana 2003 dimensions (metres, +X left (L) / -X right (R), Y length front = -Y, Z up)
# 4.546 x 1.710 x 1.427 m; wheelbase 2.548 m; tracks 1.414 / 1.422 m
# 195/60 R14 tyres: R 0.295 m, rim R 0.178 m, width 0.195 m
# ----------------------------------------------------------------------------
Y_FRONT = -2.200
Y_REAR = 2.200
FRONT_AXLE = dict(y=-1.393, z=0.295, cx=0.7070, R=0.295, W=0.195, rimR=0.178, arch=0.352)
REAR_AXLE = dict(y=1.155, z=0.295, cx=0.7110, R=0.295, W=0.195, rimR=0.178, arch=0.352)

# (y, half-width, shoulder z, centerline z, fender-crest z, bottom z)
BODY_TABLE = [
    (-2.200, 0.770, 0.700, 0.660, 0.720, 0.310),
    (-2.124, 0.822, 0.758, 0.722, 0.778, 0.250),
    (-1.995, 0.845, 0.800, 0.768, 0.814, 0.218),
    (-1.812, 0.852, 0.832, 0.800, 0.848, 0.204),
    (-1.583, 0.855, 0.858, 0.828, 0.876, 0.197),
    (-1.393, 0.855, 0.876, 0.846, 0.898, 0.196),
    (-1.100, 0.855, 0.892, 0.868, 0.918, 0.196),
    (-0.800, 0.855, 0.906, 0.896, 0.934, 0.196),
    (-0.640, 0.855, 0.914, 0.912, 0.942, 0.196),
    (-0.300, 0.855, 0.920, 0.922, 0.948, 0.196),
    (0.200, 0.855, 0.925, 0.930, 0.952, 0.196),
    (0.700, 0.855, 0.930, 0.938, 0.958, 0.196),
    (1.155, 0.855, 0.934, 0.944, 0.964, 0.196),
    (1.477, 0.855, 0.938, 0.952, 0.970, 0.196),
    (1.758, 0.848, 0.936, 0.954, 0.966, 0.200),
    (1.992, 0.832, 0.922, 0.940, 0.948, 0.215),
    (2.132, 0.795, 0.898, 0.908, 0.916, 0.255),
    (2.200, 0.750, 0.856, 0.866, 0.868, 0.310),
]
_BY = [r[0] for r in BODY_TABLE]
_BW = [r[1] for r in BODY_TABLE]
_BZS = [r[2] for r in BODY_TABLE]
_BZC = [r[3] for r in BODY_TABLE]
_BZF = [r[4] for r in BODY_TABLE]
_BZB = [r[5] for r in BODY_TABLE]

# (y, half-width, base z, roof/top z) — classic three-box greenhouse
CANOPY_TABLE = [
    (-0.680, 0.750, 0.900, 0.905),
    (-0.560, 0.768, 0.905, 0.995),
    (-0.440, 0.782, 0.910, 1.095),
    (-0.320, 0.793, 0.914, 1.190),
    (-0.200, 0.801, 0.917, 1.272),
    (-0.100, 0.806, 0.919, 1.332),
    (0.000, 0.810, 0.921, 1.378),
    (0.120, 0.812, 0.923, 1.410),
    (0.280, 0.813, 0.925, 1.427),
    (0.520, 0.812, 0.927, 1.427),
    (0.840, 0.808, 0.929, 1.424),
    (1.020, 0.799, 0.931, 1.400),
    (1.160, 0.792, 0.932, 1.345),
    (1.300, 0.780, 0.934, 1.240),
    (1.420, 0.765, 0.935, 1.140),
    (1.520, 0.748, 0.937, 1.058),
    (1.620, 0.722, 0.939, 0.988),
    (1.690, 0.707, 0.940, 0.958),
    (1.720, 0.695, 0.940, 0.945),
]
_CY = [r[0] for r in CANOPY_TABLE]
CAN_FLAT = 0.60          # flat roof fraction of half-width
CAN_P = 2.2              # falloff exponent
CAN_Q = 0.72             # shoulder roundness


def body_params(y):
    return (hermite(y, _BY, _BW), hermite(y, _BY, _BZS), hermite(y, _BY, _BZC),
            hermite(y, _BY, _BZF), hermite(y, _BY, _BZB))


def body_half_section(y):
    w, zs, zc, zf, zb = body_params(y)
    top_ctl = [
        (0.0, zc),
        (0.22 * w, zc + 0.26 * (zf - zc) - 0.002),
        (0.46 * w, zc + 0.68 * (zf - zc)),
        (0.69 * w, zf),
        (0.865 * w, zs + 0.30 * (zf - zs)),
        (0.968 * w, zs + 0.016),
        (w, zs - 0.030),
    ]
    top = catmull_chain(top_ctl, 3)
    side_ctl = [
        top[-1],
        (w * 0.998, zs - 0.090),
        (w * 0.995, zb + 0.56 * (zs - zb)),
        (w * 0.975, zb + 0.10),
        (w * 0.930, zb + 0.012),
        (w * 0.80, zb),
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
    body = new_mesh("Body_Shell", verts, faces, col, M["Paint_Black"], smooth=True,
                    sharp_angle=None, recalc=True)

    # cockpit tub under the greenhouse (firewall -0.62 to rear bulkhead 1.12)
    cockpit_cutter = make_box("_cutter_cockpit", (1.44, 1.74, 1.32), (0.0, 0.25, 0.92),
                              col, None, bevel=0.0)
    apply_boolean_diff(body, cockpit_cutter)

    # pedal-box recess ahead of the cockpit tub: the reference driver needs
    # 0.90 m between the H point and the pedal box and the original firewall
    # only gave 0.63 m, so the legs could not fold.  The recess keeps the full
    # tub width and stops at the lower fascia, so the cowl and the hood stay
    # untouched (see interior.py FOOTWELL_DY / FOOTWELL_TOP).
    footwell_cutter = make_box("_cutter_footwell", (1.44, 0.36, 0.34), (0.0, -0.80, 0.43),
                               col, None, bevel=0.0)
    apply_boolean_diff(body, footwell_cutter)

    # wheel arches (cutters trimmed to the fender depth so the hood/deck is untouched)
    for axle, col_name in ((FRONT_AXLE, "front"), (REAR_AXLE, "rear")):
        for sx in (-1, 1):
            cutter = make_cylinder(
                f"_cutter_{col_name}_{sx}", axle["arch"], 0.62,
                (sx * (axle["cx"] + 0.05), axle["y"], axle["z"]), col, None,
                axis="X", segments=120)
            apply_boolean_diff(body, cutter)
    add_bevel(body, width=0.011, segments=3, angle=26.0, apply=True)
    shade(body, 38.0)
    body.data.materials.clear()
    body.data.materials.append(M["Paint_Black"])
    for p in body.data.polygons:
        p.material_index = 0
    body.name = "Body_Shell"
    body.data.name = "Body_Shell"

    # dark wheel-well liners (upper partial arch shells) + inner backs
    for axle, col_name, tag in ((FRONT_AXLE, "front", "F"), (REAR_AXLE, "rear", "R")):
        for sx, side in ((1, "L"), (-1, "R")):
            cx = axle["cx"]
            u_in = -0.200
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
# Greenhouse / canopy (boxy three-box sedan roof + pillars)
# ----------------------------------------------------------------------------
def canopy_params(y):
    return (hermite(y, _CY, [r[1] for r in CANOPY_TABLE]),
            hermite(y, _CY, [r[2] for r in CANOPY_TABLE]),
            hermite(y, _CY, [r[3] for r in CANOPY_TABLE]))


def _canopy_g(s):
    """Height fraction 0..1 across the half-width (flat roof, rounded shoulder)."""
    s = min(1.0, abs(s))
    if s <= CAN_FLAT:
        return 1.0
    t = (s - CAN_FLAT) / (1.0 - CAN_FLAT)
    return (1.0 - t ** CAN_P) ** CAN_Q


def canopy_point(y, t, offset=0.0):
    w, zb, zt = canopy_params(y)
    s = min(1.0, abs(t))
    x = w * t
    z = zb + (zt - zb) * _canopy_g(s)
    p = Vector((x, y, z))
    if abs(offset) > 1e-9:
        p = p + canopy_normal(y, t) * offset
    return p


def canopy_normal(y, t):
    dy, dt = 1e-3, 1e-3
    py = canopy_point(min(1.719, y + dy), t) - canopy_point(max(-0.679, y - dy), t)
    tc = clamp(t, -0.998, 0.998)
    pt = canopy_point(y, min(1.0, tc + dt)) - canopy_point(y, max(-1.0, tc - dt))
    n = pt.cross(py)
    if n.length < 1e-9:
        return Vector((0, 0, 1))
    n.normalize()
    if n.z < 0:
        n = -n
    return n


SIDE_BOTTOM_S = 0.995
SIDE_TOP_S = 0.775
B_FRONT_Y = 0.055
B_REAR_Y = 0.165
# front edge of the side glass as a (s, y) polyline following the A-pillar
SIDE_FRONT_PTS = [(0.995, -0.610), (0.960, -0.520), (0.900, -0.400),
                  (0.845, -0.280), (0.805, -0.170), (0.775, -0.085)]
SIDE_REAR_PTS = [(0.995, 1.560), (0.955, 1.500), (0.905, 1.400),
                 (0.855, 1.280), (0.805, 1.130), (0.775, 0.980)]
# windscreen opening: a straight-sided trapezoid in canopy parameter t (see
# 996 body.py) - the old world-space half-width flared the screen into the
# canopy shoulder and swallowed the A-pillar. 0.695 keeps a 60 mm pillar.
WS_T_BASE = 0.900               # windscreen half-width in canopy t at the cowl
WS_T_TOP = 0.695                # windscreen half-width in canopy t at the header
WS_Y0, WS_Y1 = -0.640, -0.170
REAR_Y0, REAR_Y1 = 1.170, 1.570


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
    return lerp(0.756, 0.840, clamp((y - REAR_Y0) / (REAR_Y1 - REAR_Y0)))


def canopy_hole(y, t):
    s = abs(t)
    # windscreen
    # Skin holes are cut per grid cell, so their boundary can land up to half a
    # cell (5-10 mm) either side of the ideal edge; keep the hole edge on the
    # trim line so the jitter hides under the rubber tube instead of showing as
    # a stair-stepped skin fringe through the glass.
    if WS_Y0 + 0.008 < y < WS_Y1 - 0.008 and s < ws_half_t(y) - 0.004:
        return True
    # side windows (front door + rear door, split by the B pillar)
    if SIDE_TOP_S + 0.004 < s < SIDE_BOTTOM_S - 0.004:
        front = side_front(s)
        rear = side_rear(s)
        if front + 0.006 < y < B_FRONT_Y - 0.006:
            return True
        if B_REAR_Y + 0.006 < y < rear - 0.006:
            return True
    # rear window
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


def side_front_win_point(sx, u, v, offset=0.0):
    """u: 0 front edge -> 1 B-pillar, v: 0 bottom -> 1 top."""
    s = lerp(SIDE_BOTTOM_S, SIDE_TOP_S, v)
    yf = side_front(s)
    y = lerp(yf, B_FRONT_Y, u)
    return canopy_point(y, sx * s, offset)


def side_rear_win_point(sx, u, v, offset=0.0):
    """u: 0 B-pillar -> 1 rear edge, v: 0 bottom -> 1 top."""
    s = lerp(SIDE_BOTTOM_S, SIDE_TOP_S, v)
    yr = side_rear(s)
    y = lerp(B_REAR_Y, yr, u)
    return canopy_point(y, sx * s, offset)


def build_canopy(M):
    col_glass = COL["glass"]
    col_body = COL["body"]
    col_trim = COL["trim"]

    # roof / pillar skin with window holes
    ny, nt = 152, 128
    ys = [lerp(-0.680, 1.720, j / ny) for j in range(ny + 1)]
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
    frame = new_mesh("Canopy_RoofAndPillars", verts, faces, col_body, M["Paint_Black"],
                     smooth=True, outward_hint=lambda c: Vector((c.x, 0.0, c.z - 0.92)))

    # grey fabric headliner just inside the painted roof / pillars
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
                         M["Interior_Fabric"], smooth=True)
    headliner["assembly"] = "interior"

    # windscreen
    def ws_fn(u, v):
        y = lerp(WS_Y0 + 0.002, WS_Y1 - 0.002, v)
        half = min(0.950, ws_half_t(y) + 0.008)
        t = lerp(-half, half, u)
        return canopy_point(y, t, 0.004)

    ws = grid_mesh("Windshield_Glass", ws_fn, 34, 24, col_glass, M["Glass_Windscreen"],
                   outward_hint=lambda c: Vector((c.x, -0.4, 0.9)))
    ws["assembly"] = "glass"

    # rear window
    def rear_fn(u, v):
        y = lerp(REAR_Y0 + 0.002, REAR_Y1 - 0.002, v)
        ht = rear_glass_halft(y)
        t = lerp(-ht, ht, u)
        return canopy_point(y, t, 0.005)

    rear = grid_mesh("RearWindow_Glass", rear_fn, 30, 24, col_glass, M["Glass_Tinted"],
                     outward_hint=lambda c: Vector((c.x, 0.6, 0.7)))
    rear["assembly"] = "glass"

    # side windows (front + rear door per side)
    for sx, side in ((1, "L"), (-1, "R")):
        sw_f = grid_mesh(f"SideWindow_Front_{side}_Glass",
                         lambda u, v, sx=sx: side_front_win_point(sx, u, v, 0.006),
                         26, 14, col_glass, M["Glass_Tinted"],
                         outward_hint=lambda c: Vector((c.x, 0, 0.2)))
        sw_f["assembly"] = "glass"
        sw_r = grid_mesh(f"SideWindow_Rear_{side}_Glass",
                         lambda u, v, sx=sx: side_rear_win_point(sx, u, v, 0.006),
                         26, 14, col_glass, M["Glass_Tinted"],
                         outward_hint=lambda c: Vector((c.x, 0, 0.2)))
        sw_r["assembly"] = "glass"

    # black perimeter trims ----------------------------------------------------
    def edge_line(fn, per=22):
        return [fn(i / per) for i in range(per + 1)]

    # windscreen surround
    wpts = []
    wpts += edge_line(lambda u: canopy_point(WS_Y0 + 0.004,
                                             lerp(-ws_half_t(WS_Y0 + 0.004), ws_half_t(WS_Y0 + 0.004), u), 0.009))
    wpts += edge_line(lambda u: canopy_point(lerp(WS_Y0 + 0.004, WS_Y1 - 0.004, u),
                                             ws_half_t(lerp(WS_Y0 + 0.004, WS_Y1 - 0.004, u)), 0.009))
    wpts += edge_line(lambda u: canopy_point(WS_Y1 - 0.004,
                                             lerp(ws_half_t(WS_Y1 - 0.004), -ws_half_t(WS_Y1 - 0.004), u), 0.009))
    wpts += edge_line(lambda u: canopy_point(lerp(WS_Y1 - 0.004, WS_Y0 + 0.004, u),
                                             -ws_half_t(lerp(WS_Y1 - 0.004, WS_Y0 + 0.004, u)), 0.009))
    polyline_curve("Windshield_Trim", wpts, 0.014, col_trim, M["Rubber_Trim"], cyclic=True)

    # rear window surround
    gpts = []
    gpts += edge_line(lambda u: canopy_point(REAR_Y0 + 0.004,
                                             lerp(-rear_glass_halft(REAR_Y0 + 0.004), rear_glass_halft(REAR_Y0 + 0.004), u), 0.009))
    gpts += edge_line(lambda u: canopy_point(lerp(REAR_Y0 + 0.004, REAR_Y1 - 0.004, u),
                                             rear_glass_halft(lerp(REAR_Y0 + 0.004, REAR_Y1 - 0.004, u)) + 0.004, 0.009))
    gpts += edge_line(lambda u: canopy_point(REAR_Y1 - 0.004,
                                             lerp(rear_glass_halft(REAR_Y1 - 0.004), -rear_glass_halft(REAR_Y1 - 0.004), u), 0.009))
    gpts += edge_line(lambda u: canopy_point(lerp(REAR_Y1 - 0.004, REAR_Y0 + 0.004, u),
                                             -rear_glass_halft(lerp(REAR_Y1 - 0.004, REAR_Y0 + 0.004, u)) - 0.004, 0.009))
    polyline_curve("RearWindow_Trim", gpts, 0.013, col_trim, M["Rubber_Trim"], cyclic=True)

    # side window surrounds (front + rear)
    for sx, side in ((1, "L"), (-1, "R")):
        fpts = []
        fpts += edge_line(lambda u: side_front_win_point(sx, u, 0.0, 0.008))
        fpts += edge_line(lambda u: side_front_win_point(sx, 1.0, u, 0.008))
        fpts += edge_line(lambda u: side_front_win_point(sx, 1.0 - u, 1.0, 0.008))
        fpts += edge_line(lambda u: side_front_win_point(sx, 0.0, 1.0 - u, 0.008))
        polyline_curve(f"SideWindow_Front_{side}_Trim", fpts, 0.012, col_trim,
                       M["Rubber_Trim"], cyclic=True)
        rpts = []
        rpts += edge_line(lambda u: side_rear_win_point(sx, u, 0.0, 0.008))
        rpts += edge_line(lambda u: side_rear_win_point(sx, 1.0, u, 0.008))
        rpts += edge_line(lambda u: side_rear_win_point(sx, 1.0 - u, 1.0, 0.008))
        rpts += edge_line(lambda u: side_rear_win_point(sx, 0.0, 1.0 - u, 0.008))
        polyline_curve(f"SideWindow_Rear_{side}_Trim", rpts, 0.012, col_trim,
                       M["Rubber_Trim"], cyclic=True)

        # black B-pillar applique patch between the two side windows
        def bp_fn(u, v, sx=sx):
            s = lerp(SIDE_BOTTOM_S - 0.006, SIDE_TOP_S + 0.004, v)
            y = lerp(B_FRONT_Y - 0.008, B_REAR_Y + 0.008, u)
            return canopy_point(y, sx * s, 0.007)
        bp = grid_mesh(f"SideGlass_BPillar_{side}_Trim", bp_fn, 4, 14, col_trim,
                       M["Trim_Black"], outward_hint=(sx, 0, 0.2))
        bp["assembly"] = "trim"

        # roof drip rail running along the roof edge
        dpts = []
        for i in range(41):
            y = lerp(-0.100, 1.020, i / 40)
            dpts.append(canopy_point(y, sx * 0.760, 0.008))
        polyline_curve(f"RoofDripRail_{side}", dpts, 0.008, col_trim, M["Trim_Black"],
                       bevel_res=2)["assembly"] = "trim"
    return frame


def build_bvh(body):
    deps = bpy.context.evaluated_depsgraph_get()
    return BVHTree.FromObject(body, deps)
