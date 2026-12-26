"""Aerodynamic package, body vents, mirrors, rear wing, diffuser and exhaust."""
import bpy
import math
from mathutils import Vector, Matrix
from lib import (COL, deg, clamp, lerp, new_mesh, add_bevel, shade, make_box, make_box_matrix,
                 make_cylinder, make_uv_sphere, lathe, grid_mesh, rounded_rect_uv,
                 extrude_polygon, polyline_curve, frame_matrix, apply_modifier,
                 select_only, new_mesh as nm)


# ----------------------------------------------------------------------------
# Ray-casting helpers on the finished body shell
# ----------------------------------------------------------------------------
def _fallback(px, pz, sx):
    return None


def top_hit(bvh, x, y):
    loc, nrm, idx, dist = bvh.ray_cast(Vector((x, y, 3.0)), Vector((0, 0, -1)))
    return loc, nrm


def side_hit(bvh, sx, y, z):
    loc, nrm, idx, dist = bvh.ray_cast(Vector((sx * 3.0, y, z)), Vector((-sx, 0, 0)))
    if loc is None:
        return None, None
    return loc, nrm


def front_hit(bvh, x, z):
    loc, nrm, idx, dist = bvh.ray_cast(Vector((x, -4.0, z)), Vector((0, 1, 0)))
    if loc is None:
        return Vector((x, -2.430 + 0.10 * (x / 0.85) ** 2, z)), Vector((0, -1, 0))
    return loc, nrm


def rear_hit(bvh, x, z):
    loc, nrm, idx, dist = bvh.ray_cast(Vector((x, 4.0, z)), Vector((0, -1, 0)))
    if loc is None:
        return Vector((x, 2.418, z)), Vector((0, 1, 0))
    return loc, nrm


def side_patch(bvh, name, sx, yc, zc, ry, rz, offset, mat, col, nu=14, nv=10,
               shear=0.0, outward_hint=None):
    def fn(u01, v01):
        u, v = 2 * u01 - 1, 2 * v01 - 1
        yy, zz = rounded_rect_uv(u, v, yc, zc, ry, rz)
        yy += shear * (zz - zc)
        loc, nrm = side_hit(bvh, sx, yy, zz)
        if loc is None:
            return Vector((sx * 1.0, yy, zz))
        return Vector((loc.x + sx * offset, yy, zz))
    obj = grid_mesh(name, fn, nu, nv, col, mat, outward_hint=outward_hint or (sx, 0, 0.05))
    return obj


def front_patch(bvh, name, cx, cz, rx, rz, offset, mat, col, nu=14, nv=8):
    def fn(u01, v01):
        u, v = 2 * u01 - 1, 2 * v01 - 1
        xx, zz = rounded_rect_uv(u, v, cx, cz, rx, rz)
        loc, nrm = front_hit(bvh, xx, zz)
        return Vector((xx, loc.y - offset, zz))
    return grid_mesh(name, fn, nu, nv, col, mat, outward_hint=(0, -1, 0.05))


def front_slat(bvh, name, cx, cz, rx, half_h, mat, col, base=0.011, lift=0.013,
               nu=18, nv=4):
    """Raised grille slat across the nose: a blade with a rounded cross-section.

    `base` lifts the blade lips just proud of the dark intake mesh it mounts on
    and `lift` bulges the crown further out, so the slat catches sky highlights
    as real bar geometry instead of reading as a flat decal (the old slats were
    flat grids in the same black as the mesh behind them).
    """
    def fn(u01, v01):
        u, v = 2.0 * u01 - 1.0, 2.0 * v01 - 1.0
        xx = cx + rx * u
        zz = cz + half_h * v
        loc, nrm = front_hit(bvh, xx, zz)
        prof = max(0.0, 1.0 - v * v) ** 0.45
        return Vector((xx, loc.y - base - lift * prof, zz))
    return grid_mesh(name, fn, nu, nv, col, mat, outward_hint=(0, -1, 0.05))


def rear_patch(bvh, name, cx, cz, rx, rz, offset, mat, col, nu=14, nv=8):
    def fn(u01, v01):
        u, v = 2 * u01 - 1, 2 * v01 - 1
        xx, zz = rounded_rect_uv(u, v, cx, cz, rx, rz)
        loc, nrm = rear_hit(bvh, xx, zz)
        return Vector((xx, loc.y + offset, zz))
    return grid_mesh(name, fn, nu, nv, col, mat, outward_hint=(0, 1, 0.05))


def top_patch(bvh, name, cx, cy, rx, ry, offset, mat, col, nu=12, nv=8, fallback_z=0.5):
    def fn(u01, v01):
        u, v = 2 * u01 - 1, 2 * v01 - 1
        xx, yy = rounded_rect_uv(u, v, cx, cy, rx, ry)
        loc, nrm = top_hit(bvh, xx, yy)
        if loc is None:
            return Vector((xx, yy, fallback_z + offset))
        return Vector((xx, yy, loc.z + offset))
    return grid_mesh(name, fn, nu, nv, col, mat, outward_hint=(0, 0, 1))


def yz_frame(x_center, z0=-0.5, z1=0.5):
    """Local X->world Y, local Y->world Z, local Z->world X."""
    return Matrix(((0, 0, 1, x_center), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1)))


def rod_between(name, p1, p2, radius, col, mat, segments=20, bevel=0.0):
    p1, p2 = Vector(p1), Vector(p2)
    d = p2 - p1
    obj = make_cylinder(name, radius, d.length, (0, 0, 0), col, mat, axis="Z",
                        segments=segments, bevel=bevel)
    obj.location = (p1 + p2) * 0.5
    obj.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
    return obj


# ----------------------------------------------------------------------------
# Front splitter + front intakes
# ----------------------------------------------------------------------------
def build_splitter(M, bvh):
    col = COL["front"]
    half = [(0.0, -2.438), (0.30, -2.432), (0.56, -2.410), (0.78, -2.352),
            (0.93, -2.252), (1.000, -2.105), (1.006, -1.925), (0.86, -1.905),
            (0.58, -1.925), (0.28, -1.945)]
    loop = half + [(-x, y) for (x, y) in reversed(half[1:])]
    plate = extrude_polygon("Front_Splitter_Plate", loop, 0.070, 0.094, Matrix.Identity(4),
                            col, M["Carbon_Weave"], bevel=0.006, segs=2)
    plate["assembly"] = "front_aero"
    fence_poly = [(2.33, 0.068), (1.95, 0.068), (1.95, 0.195), (2.05, 0.214),
                  (2.26, 0.170), (2.34, 0.108)]
    for sx, side in ((1, "L"), (-1, "R")):
        f = extrude_polygon(f"Front_Splitter_Endplate_{side}",
                            [(-y, z) for (y, z) in fence_poly], -0.007, 0.007,
                            yz_frame(sx * 0.982), col, M["Carbon_Weave"], bevel=0.004, segs=2)
        f["assembly"] = "front_aero"
        # small dive-plane / canard on the outer face of the endplate
        cpoly = [(2.26, 0.155), (2.02, 0.148), (2.00, 0.128), (2.25, 0.118)]
        c = extrude_polygon(f"Front_Splitter_Canard_{side}", [(-y, z) for (y, z) in cpoly],
                            -0.006, 0.006, yz_frame(sx * 1.000), col, M["Carbon_Matte"],
                            bevel=0.003, segs=1)
        c["assembly"] = "front_aero"
        # support stays
        rod_between(f"Front_Splitter_Stay_{side}", (sx * 0.60, -2.385, 0.096),
                    (sx * 0.58, -2.372, 0.225), 0.008, col, M["Aluminum_Satin"],
                    segments=16, bevel=0.002)
        # low turning vane under the splitter
        v = make_box(f"Front_Splitter_Vane_{side}", (0.34, 0.028, 0.060),
                     (sx * 0.52, -2.34, 0.064), col, M["Carbon_Matte"], bevel=0.006,
                     rot=(0, 0, deg(sx * 18)))
        v["assembly"] = "front_aero"

    # lower front intakes on the nose
    #
    # The nose face turns up into the bonnet at z = 0.300 on the centreline and
    # rises with |x| (0.314 at x = 0.15, 0.346 at x = 0.36). The centre frame
    # used to reach z = 0.340: its top rows straddled that ridge, where the
    # Y-offset patch chords cut behind the body bulge (19 intersecting face
    # pairs at x = +/-0.22, z = 0.32-0.33). Keep the whole opening
    # (0.184 .. 0.292) under the ridge with 8 mm to spare.
    front_patch(bvh, "Front_Intake_Center_Frame", 0.0, 0.238, 0.360, 0.054, 0.006,
                M["Carbon_Weave"], col, nu=20, nv=8)
    front_patch(bvh, "Front_Intake_Center_Mesh", 0.0, 0.238, 0.338, 0.045, 0.011,
                M["Intake_Dark"], col, nu=20, nv=7)
    for k, zz in enumerate((0.211, 0.238, 0.265)):
        front_slat(bvh, f"Front_Intake_Center_Slat_{k + 1}", 0.0, zz, 0.316, 0.0090,
                   M["Intake_Slat"], col, nu=20)
    for sx, side in ((1, "L"), (-1, "R")):
        front_patch(bvh, f"Front_Intake_{side}_Frame", sx * 0.585, 0.252, 0.150, 0.066, 0.006,
                    M["Carbon_Weave"], col, nu=14, nv=7)
        front_patch(bvh, f"Front_Intake_{side}_Mesh", sx * 0.585, 0.252, 0.132, 0.050, 0.011,
                    M["Intake_Dark"], col, nu=14, nv=6)
        for k, zz in enumerate((0.236, 0.268)):
            front_slat(bvh, f"Front_Intake_{side}_Slat_{k + 1}", sx * 0.585, zz, 0.118, 0.0075,
                       M["Intake_Slat"], col, nu=14)


# ----------------------------------------------------------------------------
# Hood vent + fender louvres + side intakes + skirts + door seams
# ----------------------------------------------------------------------------
def build_hood_and_side_details(M, bvh):
    col_aero = COL["aero"]
    col_trim = COL["trim"]
    # central black hood extractor panel
    top_patch(bvh, "Hood_Vent_Panel", 0.0, -1.815, 0.230, 0.142, 0.006,
              M["Carbon_Weave"], col_aero, nu=18, nv=12, fallback_z=0.53)
    for k in range(5):
        yy = -1.902 + k * 0.0435
        top_patch(bvh, f"Hood_Vent_Slat_{k + 1}", 0.0, yy, 0.188, 0.0105, 0.011,
                  M["Intake_Slat"], col_aero, nu=16, nv=3, fallback_z=0.53)
    # fender louvres
    for sx, side in ((1, "L"), (-1, "R")):
        for k in range(4):
            yy = -1.995 + k * 0.058
            top_patch(bvh, f"Fender_Louver_{side}_{k + 1}", sx * 0.715, yy, 0.083, 0.0135, 0.007,
                      M["Intake_Slat"], col_aero, nu=10, nv=3, fallback_z=0.62)
    # side intakes (front-wheel-aft + rear quarter, both like the reference car)
    for sx, side in ((1, "L"), (-1, "R")):
        # front wheel aft
        side_patch(bvh, f"SideIntake_Front_{side}_Frame", sx, -0.735, 0.415, 0.158, 0.130, 0.007,
                   M["Carbon_Weave"], col_aero, nu=14, nv=12)
        side_patch(bvh, f"SideIntake_Front_{side}_Duct", sx, -0.735, 0.415, 0.140, 0.112, 0.011,
                   M["Intake_Dark"], col_aero, nu=14, nv=10)
        for k, dy in enumerate((-0.055, 0.055)):
            side_patch(bvh, f"SideIntake_Front_{side}_Vane_{k + 1}", sx, -0.735 + dy, 0.415,
                       0.013, 0.102, 0.0155, M["Intake_Slat"], col_aero, nu=4, nv=10)
        # rear quarter, ahead of rear wheel
        side_patch(bvh, f"SideIntake_Rear_{side}_Frame", sx, 0.665, 0.475, 0.158, 0.118, 0.007,
                   M["Carbon_Weave"], col_aero, nu=14, nv=12)
        side_patch(bvh, f"SideIntake_Rear_{side}_Duct", sx, 0.665, 0.475, 0.140, 0.100, 0.011,
                   M["Intake_Dark"], col_aero, nu=14, nv=10)
        for k, dy in enumerate((-0.048, 0.048)):
            side_patch(bvh, f"SideIntake_Rear_{side}_Vane_{k + 1}", sx, 0.665 + dy, 0.475,
                       0.012, 0.090, 0.0155, M["Intake_Slat"], col_aero, nu=4, nv=10)
        # carbon side skirt blade
        side_patch(bvh, f"SideSkirt_{side}_Blade", sx, 0.02, 0.113, 0.92, 0.028, 0.012,
                   M["Carbon_Weave"], col_aero, nu=30, nv=3)
        # door seam line (ray-cast onto body)
        seam_pts = [(-0.530, 0.155), (-0.520, 0.320), (-0.495, 0.505), (-0.440, 0.615),
                    (-0.330, 0.650), (-0.120, 0.664), (0.110, 0.670), (0.280, 0.660),
                    (0.365, 0.610), (0.400, 0.500), (0.408, 0.320), (0.410, 0.155)]
        pts = []
        for (yy, zz) in seam_pts:
            loc, _ = side_hit(bvh, sx, yy, zz)
            if loc is None:
                continue
            pts.append((loc.x + sx * 0.0038, yy, zz))
        polyline_curve(f"DoorSeam_{side}", pts, 0.0030, col_trim, M["Door_Seam"], cyclic=True)
        # flush door handle
        side_patch(bvh, f"Door_Handle_{side}", sx, 0.085, 0.585, 0.060, 0.016, 0.008,
                   M["Carbon_Matte"], col_trim, nu=8, nv=4)
        # small fuel filler cap on the rear quarter
        side_patch(bvh, f"FuelFiller_Cap_{side}", sx, 0.47, 0.66, 0.060, 0.050, 0.006,
                   M["Aluminum_Satin"], col_trim, nu=12, nv=8)
        side_patch(bvh, f"FuelFiller_Ring_{side}", sx, 0.47, 0.66, 0.070, 0.059, 0.0045,
                   M["Rubber_Trim"], col_trim, nu=12, nv=8)


# ----------------------------------------------------------------------------
# Mirrors
# ----------------------------------------------------------------------------
def build_mirrors(M):
    col = COL["mirrors"]
    for sx, side in ((1, "L"), (-1, "R")):
        hc = Vector((sx * 0.950, -1.125, 0.805))
        # white teardrop shell
        mtx = Matrix.Translation(hc) @ Matrix.Rotation(deg(-sx * 7.0), 4, "Z") @ \
              Matrix.Diagonal((0.079, 0.058, 0.047, 1.0))
        hs = make_uv_sphere(f"Mirror_{side}_Housing", (1, 1, 1), mtx, col, M["Paint_Yellow"],
                            segments=40, rings=20)
        hs["assembly"] = "mirrors"
        # mirror glass (faces rearwards, tilted slightly outward)
        n = Vector((sx * 0.16, 0.975, 0.06)).normalized()
        origin = hc + Vector((sx * 0.012, 0.047, 0.0))
        fr = frame_matrix(origin, n, x_hint=(1, 0, 0))
        circ = [(0.065 * math.cos(2 * math.pi * i / 36), 0.036 * math.sin(2 * math.pi * i / 36))
                for i in range(36)]
        bez = extrude_polygon(f"Mirror_{side}_Bezel", [(x * 1.12, y * 1.16) for (x, y) in circ],
                              -0.004, 0.001, fr, col, M["Trim_Black"], bevel=0.002, segs=2)
        bez["assembly"] = "mirrors"
        glass = extrude_polygon(f"Mirror_{side}_Glass", circ, 0.001, 0.004, fr, col,
                                M["Mirror_Glass"], bevel=0.001, segs=1)
        glass["assembly"] = "mirrors"
        # white aero stalk lofted from the shoulder to the housing
        stations = [
            (sx * 0.800, -1.090, 0.730, 0.060, 0.024),
            (sx * 0.865, -1.098, 0.742, 0.055, 0.021),
            (sx * 0.925, -1.112, 0.765, 0.048, 0.021),
            (sx * 0.956, -1.120, 0.790, 0.042, 0.024),
        ]
        verts, faces = [], []
        ns = 10
        for x, yc, zc, hy, hz in stations:
            for i in range(ns):
                a = 2 * math.pi * i / ns
                verts.append((x, yc + hy * math.cos(a), zc + hz * math.sin(a)))
        for s in range(len(stations) - 1):
            for i in range(ns):
                j = (i + 1) % ns
                a, b = s * ns + i, s * ns + j
                c, d = (s + 1) * ns + j, (s + 1) * ns + i
                faces.append((a, b, c, d))
        faces.append(tuple(range(ns)))
        last = (len(stations) - 1) * ns
        faces.append(tuple(reversed(range(last, last + ns))))
        st = new_mesh(f"Mirror_{side}_Stalk", verts, faces, col, M["Paint_Yellow"],
                      smooth=True, recalc=True)
        add_bevel(st, width=0.006, segments=2, angle=35.0)
        shade(st, 48.0)
        st["assembly"] = "mirrors"


# ----------------------------------------------------------------------------
# Rear wing
# ----------------------------------------------------------------------------
def _wing_top_z(x, y):
    c = clamp((y - 2.072) / 0.352, 0.0, 1.0)
    zmean = 0.927 + 0.045 * c + 0.007 * math.sin(math.pi * c)
    yt = 5 * 0.13 * 0.352 * (0.2969 * math.sqrt(max(c, 0.0)) - 0.1260 * c -
                             0.3516 * c * c + 0.2843 * c ** 3 - 0.1015 * c ** 4)
    arch = 0.005 * (1.0 - (x / 1.02) ** 2)
    return zmean + yt + arch


def build_rear_wing(M):
    col = COL["wing"]
    # main plane airfoil
    chord_pts = [0.0, 0.003, 0.01, 0.025, 0.05, 0.09, 0.15, 0.22, 0.30, 0.40,
                 0.50, 0.60, 0.70, 0.80, 0.90, 1.0]
    upper, lower = [], []
    for c in chord_pts:
        y = 2.072 + 0.352 * c
        zmean = 0.927 + 0.045 * c + 0.007 * math.sin(math.pi * c)
        yt = 5 * 0.13 * 0.352 * (0.2969 * math.sqrt(max(c, 0.0)) - 0.1260 * c -
                                 0.3516 * c * c + 0.2843 * c ** 3 - 0.1015 * c ** 4)
        upper.append((y, zmean + yt))
        lower.append((y, zmean - yt))
    profile = upper + list(reversed(lower[1:-1]))
    span_x = [-1.02, -0.80, -0.45, -0.15, 0.15, 0.45, 0.80, 1.02]
    verts = []
    for x in span_x:
        arch = 0.005 * (1.0 - (x / 1.02) ** 2)
        for (y, z) in profile:
            verts.append((x, y, z + arch))
    nprof = len(profile)
    faces = []
    for s in range(len(span_x) - 1):
        for i in range(nprof):
            j = (i + 1) % nprof
            a, b = s * nprof + i, s * nprof + j
            c, d = (s + 1) * nprof + j, (s + 1) * nprof + i
            faces.append((a, b, c, d))
    faces.append(tuple(range(nprof)))
    last = (len(span_x) - 1) * nprof
    faces.append(tuple(reversed(range(last, last + nprof))))
    wing = new_mesh("RearWing_MainPlane", verts, faces, col, M["Carbon_Weave"],
                    smooth=True, recalc=True)
    shade(wing, 55.0)
    wing["assembly"] = "rear_wing"

    # endplates
    ep = [(2.030, 0.875), (2.075, 0.848), (2.398, 0.862), (2.432, 0.908),
          (2.430, 0.966), (2.385, 0.992), (2.095, 0.992), (2.042, 0.966)]
    for sx, side in ((1, "L"), (-1, "R")):
        e = extrude_polygon(f"RearWing_Endplate_{side}", ep, -0.008, 0.008,
                            yz_frame(sx * 1.018), col, M["Carbon_Weave"], bevel=0.005, segs=2)
        e["assembly"] = "rear_wing"
        # small vertical endplate fence detail
        e2 = extrude_polygon(f"RearWing_EndplateRib_{side}",
                             [(2.08, 0.968), (2.38, 0.968), (2.39, 0.990), (2.10, 0.990)],
                             -0.006, 0.006, yz_frame(sx * 1.028), col, M["Carbon_Matte"],
                             bevel=0.003, segs=1)
        e2["assembly"] = "rear_wing"

    # two swan-neck uprights
    strut = [(1.975, 0.700), (2.095, 0.700), (2.345, 0.925), (2.312, 0.957),
             (2.180, 0.917), (2.045, 0.775)]
    for sx, side in ((1, "L"), (-1, "R")):
        st = extrude_polygon(f"RearWing_Strut_{side}", strut, -0.020, 0.020,
                             yz_frame(sx * 0.46), col, M["Carbon_Weave"], bevel=0.008, segs=2)
        st["assembly"] = "rear_wing"
        # foot plate + two bolts
        foot = make_box(f"RearWing_StrutFoot_{side}", (0.115, 0.215, 0.030),
                        (sx * 0.46, 2.040, 0.722), col, M["Carbon_Matte"], bevel=0.012, segs=2,
                        rot=(deg(-7.0), 0, 0))
        foot["assembly"] = "rear_wing"
        for k, dy in enumerate((-0.065, 0.065)):
            b = make_cylinder(f"RearWing_FootBolt_{side}_{k + 1}", 0.012, 0.012,
                              (sx * 0.46, 2.040 + dy, 0.744 + dy * 0.122), col,
                              M["Aluminum_Satin"], axis="Z", segments=6, bevel=0.002)
            b["assembly"] = "rear_wing"
        # swan-neck gusset on the wing underside
        g = extrude_polygon(f"RearWing_StrutGusset_{side}",
                            [(2.205, 0.913), (2.345, 0.924), (2.34, 0.945), (2.24, 0.940)],
                            -0.028, 0.028, yz_frame(sx * 0.46), col, M["Carbon_Matte"],
                            bevel=0.004, segs=1)
        g["assembly"] = "rear_wing"


# ----------------------------------------------------------------------------
# Rear valance, diffuser, exhausts
# ----------------------------------------------------------------------------
def build_rear_lower(M, bvh):
    col_d = COL["diffuser"]
    col_e = COL["exhaust"]
    # black rear valance conforming to the tail
    rear_patch(bvh, "Rear_Valance", 0.0, 0.300, 0.845, 0.082, 0.007, M["Carbon_Weave"],
               col_d, nu=26, nv=8)

    # angled diffuser ramp
    ramp_poly = [(1.93, 0.094), (2.428, 0.288), (2.428, 0.316), (1.93, 0.122)]
    ramp = extrude_polygon("Rear_Diffuser_Ramp", ramp_poly, 0.0, 1.72,
                           yz_frame(-0.86), col_d, M["Carbon_Weave"], bevel=0.007, segs=2)
    ramp["assembly"] = "rear_diffuser"
    # vertical strakes / fins
    fin_poly = [(2.035, 0.100), (2.432, 0.286), (2.432, 0.372), (2.245, 0.300),
                (2.070, 0.160), (2.015, 0.125)]
    for k, xx in enumerate((-0.84, -0.56, -0.28, 0.0, 0.28, 0.56, 0.84)):
        fin = extrude_polygon(f"Rear_Diffuser_Fin_{k + 1}", fin_poly, -0.0075, 0.0075,
                              yz_frame(xx), col_d, M["Carbon_Matte"], bevel=0.004, segs=1)
        fin["assembly"] = "rear_diffuser"
    # two small rear tow-hook / tie-down loops under the valance
    for sx, side in ((1, "L"), (-1, "R")):
        rod_between(f"Rear_TieDown_{side}", (sx * 0.55, 2.30, 0.205), (sx * 0.55, 2.39, 0.24),
                    0.010, col_d, M["Aluminum_Satin"], segments=14)

    # twin exhaust tips
    prof = [(-0.090, 0.038), (-0.090, 0.045), (0.050, 0.045), (0.070, 0.047),
            (0.073, 0.0445), (0.073, 0.039), (0.058, 0.0365), (-0.090, 0.0365)]
    for sx, side in ((1, "L"), (-1, "R")):
        origin = (sx * 0.212, 2.362, 0.318)
        tip = lathe(f"Exhaust_Tip_{side}", prof, 48, origin, (0, 1, 0), (1, 0, 0), (0, 0, 1),
                    col_e, M["Chrome"], closed_profile=True, smooth=True, recalc=True)
        shade(tip, 45.0)
        tip["assembly"] = "exhaust"
        # dark inner throat
        throat = make_cylinder(f"Exhaust_Inner_{side}", 0.034, 0.010, (sx * 0.212, 2.388, 0.318),
                               col_e, M["Intake_Dark"], axis="Y", segments=32)
        throat["assembly"] = "exhaust"
        # connecting pipe under the car
        pipe = make_cylinder(f"Exhaust_Pipe_{side}", 0.031, 0.90, (sx * 0.212, 1.90, 0.318),
                             col_e, M["Aluminum_Satin"], axis="Y", segments=24)
        pipe["assembly"] = "exhaust"
        # clamp collar
        clamp = make_cylinder(f"Exhaust_Clamp_{side}", 0.043, 0.030, (sx * 0.212, 2.285, 0.318),
                              col_e, M["Chrome"], axis="Y", segments=32, bevel=0.003)
        clamp["assembly"] = "exhaust"
        # hanger rods
        rod_between(f"Exhaust_Hanger_{side}", (sx * 0.212, 2.25, 0.345),
                    (sx * 0.30, 2.27, 0.40), 0.007, col_e, M["Metal_Dark"], segments=12)
