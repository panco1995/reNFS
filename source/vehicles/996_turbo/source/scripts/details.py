"""Exterior details for the 996 Turbo rebuild: bumpers, lights, mirrors, wing, exhaust.

No brand marks/logos anywhere: blank hood, blank centre caps, no badges or lettering.
"""
import bpy
import math
from mathutils import Vector, Matrix
from lib import (COL, deg, clamp, lerp, new_mesh, add_bevel, shade, make_box, make_box_matrix,
                 make_cylinder, make_uv_sphere, lathe, grid_mesh, rounded_rect_uv,
                 extrude_polygon, polyline_curve, frame_matrix, apply_modifier, select_only)


# ----------------------------------------------------------------------------
# Ray-cast helpers on the finished body shell
# ----------------------------------------------------------------------------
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
        return Vector((x, -2.20, z)), Vector((0, -1, 0))
    return loc, nrm


def rear_hit(bvh, x, z):
    loc, nrm, idx, dist = bvh.ray_cast(Vector((x, 4.0, z)), Vector((0, -1, 0)))
    if loc is None:
        return Vector((x, 2.19, z)), Vector((0, 1, 0))
    return loc, nrm


def side_patch(bvh, name, sx, yc, zc, ry, rz, offset, mat, col, nu=14, nv=10):
    def fn(u01, v01):
        u, v = 2 * u01 - 1, 2 * v01 - 1
        yy, zz = rounded_rect_uv(u, v, yc, zc, ry, rz)
        loc, nrm = side_hit(bvh, sx, yy, zz)
        if loc is None:
            return Vector((sx * 0.93, yy, zz))
        return Vector((loc.x + sx * offset, yy, zz))
    return grid_mesh(name, fn, nu, nv, col, mat, outward_hint=(sx, 0, 0.05))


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


def rod_between(name, p1, p2, radius, col, mat, segments=16, bevel=0.0):
    p1, p2 = Vector(p1), Vector(p2)
    d = p2 - p1
    obj = make_cylinder(name, radius, d.length, (0, 0, 0), col, mat, axis="Z",
                        segments=segments, bevel=bevel)
    obj.location = (p1 + p2) * 0.5
    obj.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
    return obj


def scale_loop(loop, f, cx, cy):
    return [(cx + (x - cx) * f, cy + (y - cy) * f) for (x, y) in loop]


# ----------------------------------------------------------------------------
# 996 "fried egg" headlights: teardrop clear lens conforming to the fender
# ----------------------------------------------------------------------------
HEADLIGHT_OUTLINE = [
    (0.380, -1.952), (0.450, -1.992), (0.545, -2.000), (0.640, -1.978),
    (0.715, -1.925), (0.748, -1.845), (0.752, -1.755), (0.735, -1.680),
    (0.700, -1.625), (0.660, -1.600), (0.605, -1.628), (0.550, -1.690),
    (0.495, -1.770), (0.430, -1.870),
]


def build_headlights(M, bvh):
    col = COL["lights"]
    for sx, side in ((1, "L"), (-1, "R")):
        outline = HEADLIGHT_OUTLINE
        n = len(outline)
        cx = sum(p[0] for p in outline) / n
        cy = sum(p[1] for p in outline) / n

        def proj(x, y, off):
            px = sx * x
            loc, nrm = top_hit(bvh, px, y)
            z = loc.z if loc is not None else 0.70
            return Vector((px, y, z + off))

        def scale_pts(f):
            return scale_loop(outline, f, cx, cy)

        # --- black rubber gasket ring --------------------------------------
        loop_a = outline
        loop_b = scale_pts(0.925)
        gv, gf = [], []
        for pts, off in ((loop_a, 0.004), (loop_b, 0.012)):
            for (x, y) in pts:
                gv.append(proj(x, y, off))
        for i in range(n):
            j = (i + 1) % n
            gf.append((i, j, n + j, n + i))
        gasket = new_mesh(f"Headlight_{side}_Gasket", gv, gf, col, M["Rubber_Trim"],
                          smooth=True, outward_hint=lambda c: Vector((c.x * 0.1, 0, 1)))
        gasket["assembly"] = "lights"

        # --- dark inner housing disc ---------------------------------------
        f_h = 0.86
        pts_h = scale_pts(f_h)
        hv = [proj(x, y, 0.007) for (x, y) in pts_h]
        hv.append(proj(cx, cy, 0.011))
        hf = [(i, (i + 1) % n, n) for i in range(n)]
        housing = new_mesh(f"Headlight_{side}_Housing", hv, hf, col, M["Headlight_Housing"],
                           smooth=True, outward_hint=(0, 0, 1))
        housing["assembly"] = "lights"

        # --- clear lens dome -------------------------------------------------
        rings = [(0.915, 0.014), (0.80, 0.022), (0.60, 0.029)]
        lv, lf = [], []
        for f, off in rings:
            for (x, y) in scale_pts(f):
                lv.append(proj(x, y, off))
        top_i = len(lv)
        lv.append(proj(cx, cy, 0.034))
        for r in range(len(rings) - 1):
            a0 = r * n
            b0 = (r + 1) * n
            for i in range(n):
                j = (i + 1) % n
                lf.append((a0 + i, a0 + j, b0 + j, b0 + i))
        last0 = (len(rings) - 1) * n
        for i in range(n):
            lf.append((last0 + i, last0 + (i + 1) % n, top_i))
        lens = new_mesh(f"Headlight_{side}_Lens", lv, lf, col, M["Headlight_Lens"],
                        smooth=True, outward_hint=(0, 0, 1))
        lens["assembly"] = "lights"

        # --- twin round lamp units + chrome bezels ---------------------------
        units = [("Low", 0.545, -1.855, 0.066), ("High", 0.632, -1.705, 0.050)]
        for tag, ux, uy, ur in units:
            px = sx * ux
            loc, nrm = top_hit(bvh, px, uy)
            if loc is None:
                loc = Vector((px, uy, 0.72))
                nrm = Vector((0, 0, 1))
            nrm = Vector(nrm).normalized()
            F = frame_matrix(loc + nrm * 0.012, nrm, x_hint=(1, 0, 0))
            e1 = F.to_3x3() @ Vector((1, 0, 0))
            e2 = F.to_3x3() @ Vector((0, 1, 0))
            ring_prof = [(-0.005, ur * 0.74), (-0.005, ur), (0.004, ur), (0.004, ur * 0.74)]
            bez = lathe(f"Headlight_{side}_{tag}_Bezel", ring_prof, 36, loc + nrm * 0.012,
                        nrm, e1, e2, col, M["Headlight_Reflector"], closed_profile=True,
                        smooth=True, recalc=True)
            bez["assembly"] = "lights"
            dome = make_uv_sphere(f"Headlight_{side}_{tag}_Reflector",
                                  (ur * 0.62, ur * 0.62, ur * 0.32),
                                  frame_matrix(loc + nrm * 0.010, nrm, x_hint=(1, 0, 0)),
                                  col, M["Headlight_Reflector"], segments=28, rings=14)
            dome["assembly"] = "lights"
            core = make_uv_sphere(f"Headlight_{side}_{tag}_Emitter",
                                  (ur * 0.30, ur * 0.30, ur * 0.22),
                                  frame_matrix(loc + nrm * 0.021, nrm, x_hint=(1, 0, 0)),
                                  col, M["Headlight_Projector"], segments=24, rings=12)
            core["assembly"] = "lights"

        # amber indicator strip inside the lens (front/inner corner)
        strip = top_patch(bvh, f"Headlight_{side}_Indicator", sx * 0.492, -1.948,
                          0.072, 0.026, 0.016, M["Indicator_Amber"], col, nu=14, nv=4)
        strip["assembly"] = "lights"


# ----------------------------------------------------------------------------
# Front bumper: intakes + lip spoiler + corner markers
# ----------------------------------------------------------------------------
def build_front(M, bvh):
    col = COL["front"]
    col_l = COL["lights"]
    # three lower intakes (996 Turbo wide bumper)
    front_patch(bvh, "Front_Intake_Center_Frame", 0.0, 0.305, 0.335, 0.090, 0.005,
                M["Trim_Black"], col, nu=20, nv=8)
    front_patch(bvh, "Front_Intake_Center_Mesh", 0.0, 0.305, 0.310, 0.070, 0.009,
                M["Intake_Dark"], col, nu=20, nv=7)
    for k, zz in enumerate((0.272, 0.305, 0.338)):
        front_slat(bvh, f"Front_Intake_Center_Slat_{k + 1}", 0.0, zz, 0.292, 0.0085,
                   M["Intake_Slat"], col, nu=20)
    for sx, side in ((1, "L"), (-1, "R")):
        front_patch(bvh, f"Front_Intake_{side}_Frame", sx * 0.590, 0.320, 0.130, 0.080, 0.005,
                    M["Trim_Black"], col, nu=16, nv=8)
        front_patch(bvh, f"Front_Intake_{side}_Mesh", sx * 0.590, 0.320, 0.112, 0.062, 0.009,
                    M["Intake_Dark"], col, nu=16, nv=7)
        for k, zz in enumerate((0.297, 0.343)):
            front_slat(bvh, f"Front_Intake_{side}_Slat_{k + 1}", sx * 0.590, zz,
                       0.098, 0.0075, M["Intake_Slat"], col, nu=16)
        # amber corner markers on the bumper sides
        side_patch(bvh, f"SideMarker_{side}_Frame", sx, -1.605, 0.540, 0.080, 0.026, 0.004,
                   M["Trim_Black"], col_l, nu=12, nv=4)
        side_patch(bvh, f"SideMarker_{side}_Lens", sx, -1.605, 0.540, 0.070, 0.019, 0.007,
                   M["Indicator_Amber"], col_l, nu=12, nv=4)

    # front lip spoiler wrapping the nose
    half = [(0.0, -2.234), (0.30, -2.228), (0.56, -2.202), (0.740, -2.142),
            (0.820, -2.052), (0.835, -1.952), (0.795, -1.926), (0.615, -1.996),
            (0.335, -2.102), (0.0, -2.122)]
    loop = half + [(-x, y) for (x, y) in reversed(half[1:])]
    plate = extrude_polygon("Front_Lip_Spoiler", loop, 0.100, 0.124, Matrix.Identity(4),
                            col, M["Trim_Black"], bevel=0.006, segs=2)
    plate["assembly"] = "front"


# ----------------------------------------------------------------------------
# Side details: skirts, Turbo side intakes, door seams, handles, fuel door, wipers
# ----------------------------------------------------------------------------
def build_side_details(M, bvh):
    col_aero = COL["aero"]
    col_trim = COL["trim"]

    for sx, side in ((1, "L"), (-1, "R")):
        # black lower side skirt
        sk = side_patch(bvh, f"SideSkirt_{side}", sx, 0.000, 0.135, 0.840, 0.045, 0.014,
                        M["Trim_Black"], col_aero, nu=26, nv=6)
        sk["assembly"] = "aero"

        # Turbo side intake on the rear quarter, ahead of the rear wheel
        side_patch(bvh, f"SideIntake_{side}_Frame", sx, 0.705, 0.520, 0.115, 0.095, 0.006,
                   M["Trim_Black"], col_aero, nu=14, nv=8)
        side_patch(bvh, f"SideIntake_{side}_Mesh", sx, 0.705, 0.520, 0.095, 0.075, 0.010,
                   M["Intake_Dark"], col_aero, nu=14, nv=8)
        for k, zz in enumerate((0.488, 0.552)):
            sl = side_patch(bvh, f"SideIntake_{side}_Vane_{k + 1}", sx, 0.705, zz, 0.090, 0.010,
                            0.015, M["Paint_Blue"], col_aero, nu=12, nv=3)
            sl["assembly"] = "aero"

        # door shut seams (front / rear / bottom)
        for tag, yy in (("Front", -0.712), ("Rear", 0.585)):
            pts = []
            for i in range(21):
                z = lerp(0.205, 0.822, i / 20)
                loc, nrm = side_hit(bvh, sx, yy, z)
                x = loc.x if loc is not None else sx * 0.90
                pts.append((x + sx * 0.004, yy, z))
            c = polyline_curve(f"DoorSeam_{side}_{tag}", pts, 0.0045, col_trim, M["Door_Seam"])
            c["assembly"] = "trim"
        pts = []
        for i in range(13):
            y = lerp(-0.712, 0.585, i / 12)
            loc, nrm = side_hit(bvh, sx, y, 0.205)
            x = loc.x if loc is not None else sx * 0.90
            pts.append((x + sx * 0.004, y, 0.205))
        c = polyline_curve(f"DoorSeam_{side}_Bottom", pts, 0.0045, col_trim, M["Door_Seam"])
        c["assembly"] = "trim"

        # door handle
        loc, _ = side_hit(bvh, sx, 0.435, 0.775)
        hx = (loc.x if loc is not None else sx * 0.90) + sx * 0.010
        h = make_box(f"DoorHandle_{side}", (0.022, 0.155, 0.034), (hx, 0.435, 0.775),
                     col_trim, M["Trim_Black"], bevel=0.010, segs=2)
        h["assembly"] = "trim"

    # fuel filler door on the right front fender
    side_patch(bvh, "FuelDoor_Cap", -1, -0.980, 0.785, 0.070, 0.070, 0.004,
               M["Paint_Blue"], col_trim, nu=14, nv=10)["assembly"] = "trim"
    pts = []
    for i in range(33):
        a = 2 * math.pi * i / 32
        yy = -0.980 + 0.078 * math.cos(a)
        zz = 0.785 + 0.078 * math.sin(a)
        loc, nrm = side_hit(bvh, -1, yy, zz)
        x = loc.x if loc is not None else -0.90
        pts.append((x - 0.005, yy, zz))
    c = polyline_curve("FuelDoor_Seam", pts, 0.0035, col_trim, M["Door_Seam"])
    c["assembly"] = "trim"

    # two windscreen wipers parked on the glass, conforming to the canopy
    import body as body_mod
    for sx, side in ((1, "L"), (-1, "R")):
        piv = body_mod.canopy_point(-0.938, sx * 0.66, 0.009)
        tip = body_mod.canopy_point(-0.870, sx * 0.13, 0.014)
        mid = (piv + tip) * 0.5 + Vector((0, 0.004, 0.007))
        arm = polyline_curve(f"Wiper_{side}_Arm", [piv, mid, tip], 0.0060, col_trim,
                             M["Trim_Black"], bevel_res=2)
        arm["assembly"] = "trim"
        b0 = body_mod.canopy_point(-0.912, sx * 0.54, 0.018)
        b1 = body_mod.canopy_point(-0.888, sx * 0.34, 0.018)
        b2 = body_mod.canopy_point(-0.864, sx * 0.11, 0.018)
        blade = polyline_curve(f"Wiper_{side}_Blade", [b0, b1, b2], 0.0075, col_trim,
                               M["Trim_Black"], bevel_res=2)
        blade["assembly"] = "trim"
        pv = make_cylinder(f"Wiper_{side}_Pivot", 0.011, 0.020,
                           (piv.x, piv.y, piv.z - 0.006), col_trim, M["Trim_Black"],
                           axis="Z", segments=14)
        pv["assembly"] = "trim"


# ----------------------------------------------------------------------------
# Side mirrors (body colour, teardrop, plain glass, black base)
# ----------------------------------------------------------------------------
def build_mirrors(M):
    col = COL["mirrors"]
    for sx, side in ((1, "L"), (-1, "R")):
        base = make_box(f"Mirror_{side}_Base", (0.060, 0.105, 0.026),
                        (sx * 0.886, -0.312, 0.846), col, M["Trim_Black"], bevel=0.010, segs=2)
        base["assembly"] = "mirrors"
        arm = rod_between(f"Mirror_{side}_Stalk", (sx * 0.892, -0.315, 0.852),
                          (sx * 0.930, -0.330, 0.890), 0.015, col, M["Trim_Black"], segments=18)
        arm["assembly"] = "mirrors"
        housing = make_uv_sphere(f"Mirror_{side}_Housing", (0.046, 0.095, 0.060),
                                 Matrix.Translation((sx * 0.930, -0.336, 0.905)),
                                 col, M["Paint_Blue"], segments=36, rings=18)
        housing["assembly"] = "mirrors"
        bezel = make_uv_sphere(f"Mirror_{side}_Bezel", (0.037, 0.006, 0.047),
                               Matrix.Translation((sx * 0.930, -0.242, 0.905)),
                               col, M["Trim_Black"], segments=28, rings=12)
        bezel["assembly"] = "mirrors"
        glass = make_uv_sphere(f"Mirror_{side}_Glass", (0.031, 0.004, 0.040),
                               Matrix.Translation((sx * 0.930, -0.238, 0.905)),
                               col, M["Mirror_Glass"], segments=28, rings=12)
        glass["assembly"] = "mirrors"


# ----------------------------------------------------------------------------
# Engine lid grille + rear wing
# ----------------------------------------------------------------------------
def build_engine_lid_and_wing(M, bvh):
    col_aero = COL["aero"]
    col_wing = COL["wing"]

    # black slatted engine lid grille
    top_patch(bvh, "EngineLid_Grille_Frame", 0.0, 1.190, 0.430, 0.255, 0.004,
              M["Trim_Black"], col_aero, nu=22, nv=10)["assembly"] = "aero"
    top_patch(bvh, "EngineLid_Grille_Mesh", 0.0, 1.190, 0.392, 0.222, 0.007,
              M["Intake_Dark"], col_aero, nu=22, nv=10)["assembly"] = "aero"
    for k in range(7):
        cy = 0.972 + k * 0.062
        s = top_patch(bvh, f"EngineLid_Grille_Slat_{k + 1}", 0.0, cy, 0.365, 0.013, 0.014,
                      M["Intake_Slat"], col_aero, nu=20, nv=3)
        s["assembly"] = "aero"

    # fixed low Turbo rear spoiler (reference bbox X ±0.511, Y 1.675..2.188,
    # Z up to 0.899 - a ducktail-height fixed blade on two short uprights)
    blade_prof = [(1.735, 0.842), (1.800, 0.872), (1.980, 0.890), (2.140, 0.894),
                  (2.195, 0.878), (2.170, 0.862), (2.020, 0.852), (1.810, 0.842)]
    blade = extrude_polygon("RearWing_Blade", blade_prof, -0.502, 0.502, yz_frame(0.0),
                            col_wing, M["Paint_Blue"], bevel=0.008, segs=2)
    blade["assembly"] = "rear_wing"
    end_prof = [(1.765, 0.834), (1.778, 0.874), (2.130, 0.902), (2.192, 0.876),
                (2.165, 0.836), (1.985, 0.826)]
    for sx, side in ((1, "L"), (-1, "R")):
        ep = extrude_polygon(f"RearWing_Endplate_{side}", end_prof, -0.008, 0.008,
                             yz_frame(sx * 0.500), col_wing, M["Paint_Blue"],
                             bevel=0.004, segs=2)
        ep["assembly"] = "rear_wing"
        up_prof = [(1.805, 0.828), (1.995, 0.832), (1.965, 0.874), (1.870, 0.866)]
        up = extrude_polygon(f"RearWing_Upright_{side}", up_prof, -0.020, 0.020,
                             yz_frame(sx * 0.330), col_wing, M["Paint_Blue"],
                             bevel=0.007, segs=2)
        up["assembly"] = "rear_wing"
        foot = make_box(f"RearWing_Foot_{side}", (0.080, 0.150, 0.016),
                        (sx * 0.330, 1.900, 0.828), col_wing, M["Trim_Black"],
                        bevel=0.006, segs=2)
        foot["assembly"] = "rear_wing"


# ----------------------------------------------------------------------------
# Tail lights, rear valance, diffuser and exhaust
# ----------------------------------------------------------------------------
def build_rear(M, bvh):
    col_l = COL["lights"]
    col_d = COL["diffuser"]
    col_e = COL["exhaust"]

    for sx, side in ((1, "L"), (-1, "R")):
        # wrap-around tail light: side section + three-segment rear cluster
        side_patch(bvh, f"TailLight_{side}_SideFrame", sx, 1.955, 0.705, 0.135, 0.074, 0.004,
                   M["Trim_Black"], col_l, nu=12, nv=6)["assembly"] = "lights"
        side_patch(bvh, f"TailLight_{side}_SideLens", sx, 1.955, 0.705, 0.118, 0.056, 0.007,
                   M["Tail_Red"], col_l, nu=12, nv=6)["assembly"] = "lights"
        rear_patch(bvh, f"TailLight_{side}_Frame", sx * 0.635, 0.700, 0.225, 0.082, 0.004,
                   M["Trim_Black"], col_l, nu=18, nv=7)["assembly"] = "lights"
        rear_patch(bvh, f"TailLight_{side}_Red", sx * 0.712, 0.700, 0.115, 0.060, 0.008,
                   M["Tail_Red"], col_l, nu=14, nv=6)["assembly"] = "lights"
        rear_patch(bvh, f"TailLight_{side}_Amber", sx * 0.560, 0.700, 0.038, 0.056, 0.008,
                   M["Tail_Amber"], col_l, nu=10, nv=6)["assembly"] = "lights"
        rear_patch(bvh, f"TailLight_{side}_Reverse", sx * 0.482, 0.700, 0.030, 0.054, 0.008,
                   M["Tail_Clear"], col_l, nu=10, nv=6)["assembly"] = "lights"
        # rear bumper reflectors
        rear_patch(bvh, f"Rear_Reflector_{side}", sx * 0.640, 0.325, 0.080, 0.018, 0.005,
                   M["Tail_Red"], col_d, nu=10, nv=4)["assembly"] = "rear_diffuser"

    # black lower valance section (above the diffuser lip, around the exhausts)
    rear_patch(bvh, "Rear_Valance_Panel", 0.0, 0.225, 0.710, 0.070, 0.005,
               M["Trim_Black"], col_d, nu=26, nv=8)["assembly"] = "rear_diffuser"
    diff_prof = [(1.960, 0.150), (2.205, 0.175), (2.205, 0.215), (1.960, 0.188)]
    ramp = extrude_polygon("Rear_Diffuser_Lip", diff_prof, -0.720, 0.720, yz_frame(0.0),
                           col_d, M["Carbon_Matte"], bevel=0.007, segs=2)
    ramp["assembly"] = "rear_diffuser"
    for k, xx in enumerate((-0.560, -0.280, 0.0, 0.280, 0.560)):
        fin = make_box(f"Rear_Diffuser_Fin_{k + 1}", (0.016, 0.190, 0.085),
                       (xx, 2.105, 0.185), col_d, M["Carbon_Matte"], bevel=0.004, segs=1,
                       rot=(deg(-12.0), 0, 0))
        fin["assembly"] = "rear_diffuser"

    # twin round exhaust tips (reference X ±0.625, Z 0.217..0.283)
    for sx, side in ((1, "L"), (-1, "R")):
        tip = make_cylinder(f"Exhaust_{side}_Tip", 0.048, 0.120, (sx * 0.600, 2.165, 0.252),
                            col_e, M["Chrome"], axis="Y", segments=36, bevel=0.004)
        tip["assembly"] = "exhaust"
        inner = make_cylinder(f"Exhaust_{side}_Throat", 0.038, 0.114, (sx * 0.600, 2.170, 0.252),
                              col_e, M["Intake_Dark"], axis="Y", segments=32)
        inner["assembly"] = "exhaust"
        pipe = make_cylinder(f"Exhaust_{side}_Pipe", 0.030, 0.720, (sx * 0.600, 1.780, 0.240),
                             col_e, M["Aluminum_Satin"], axis="Y", segments=24)
        pipe["assembly"] = "exhaust"
        hang = make_box(f"Exhaust_{side}_Hanger", (0.030, 0.060, 0.045),
                        (sx * 0.600, 1.450, 0.250), col_e, M["Aluminum_Satin"],
                        bevel=0.006, segs=1)
        hang["assembly"] = "exhaust"


def build_chassis(M):
    col = COL["chassis"]
    floor = make_box("Chassis_Undertray", (1.72, 3.88, 0.016), (0.0, -0.02, 0.074),
                     col, M["Carbon_Matte"], bevel=0.008, segs=2)
    floor["assembly"] = "chassis"
    for sx, side in ((1, "L"), (-1, "R")):
        rail = make_box(f"Chassis_SideRail_{side}", (0.055, 2.60, 0.070),
                        (sx * 0.700, 0.00, 0.105), col, M["Carbon_Matte"], bevel=0.010, segs=2)
        rail["assembly"] = "chassis"


def build_hood_seam(M, bvh):
    """Panel shut line around the blank hood (no panel gap geometry cut)."""
    col = COL["trim"]
    pts = []
    # right side, rear -> front
    for i in range(15):
        y = lerp(-0.985, -1.940, i / 14)
        loc, _ = top_hit(bvh, -0.600, y)
        z = (loc.z if loc is not None else 0.78) + 0.003
        pts.append((-0.600, y, z))
    # front arc (right -> left), nose-most at centerline
    for i in range(11):
        th = lerp(math.pi, 0.0, i / 10)
        x = 0.600 * math.cos(th)
        y = -1.940 - 0.098 * math.sin(th)
        loc, _ = top_hit(bvh, x, y)
        z = (loc.z if loc is not None else 0.60) + 0.003
        pts.append((x, y, z))
    # left side, front -> rear
    for i in range(15):
        y = lerp(-1.940, -0.985, i / 14)
        loc, _ = top_hit(bvh, 0.600, y)
        z = (loc.z if loc is not None else 0.78) + 0.003
        pts.append((0.600, y, z))
    # rear edge across the cowl
    for i in range(1, 12):
        x = lerp(0.600, -0.600, i / 12)
        loc, _ = top_hit(bvh, x, -0.985)
        z = (loc.z if loc is not None else 0.80) + 0.003
        pts.append((x, -0.985, z))
    c = polyline_curve("Hood_Seam", pts, 0.0035, col, M["Door_Seam"], cyclic=True)
    c["assembly"] = "trim"
    return c


# ----------------------------------------------------------------------------
# License plates (front + rear, real 440 x 140 mm tablet)
#
# The mesh only carries the plate shape: Godot swaps Plate_Base for the number
# texture (CarPlate) and tools/export_vehicles.py gives Plate_* a planar 0..1 UV.
# y = outermost surface inside the plate rectangle (rear Body_Shell +2.210 /
# front centre intake slats -2.240) + 11 mm (10 mm plate + 6 mm air gap).
# ----------------------------------------------------------------------------
def build_plates(M):
    col = COL["trim"]
    mat = M["Plate_Base"]
    rear = make_box("Plate_Rear", (0.44, 0.010, 0.14), (0.0, 2.221, 0.50), col, mat, bevel=0.004, segs=2)
    rear["assembly"] = "plate"
    front = make_box("Plate_Front", (0.44, 0.010, 0.14), (0.0, -2.251, 0.30), col, mat, bevel=0.004, segs=2)
    front["assembly"] = "plate"
