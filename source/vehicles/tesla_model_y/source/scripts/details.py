"""Exterior details for the Tesla Model Y rebuild: lamps, bumper trims, cladding,
mirrors, charge port, pillars.

No brand marks/logos anywhere: blank hood, blank centre caps, plain tailgate
(no plate text), no badges or lettering.
"""
import bpy
import math
from mathutils import Vector, Matrix
from lib import (COL, deg, clamp, lerp, new_mesh, add_bevel, shade, make_box,
                 make_cylinder, make_uv_sphere, grid_mesh, rounded_rect_uv,
                 extrude_polygon, polyline_curve, frame_matrix)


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
        return Vector((x, -2.375, z)), Vector((0, -1, 0))
    return loc, nrm


def rear_hit(bvh, x, z):
    loc, nrm, idx, dist = bvh.ray_cast(Vector((x, 4.0, z)), Vector((0, -1, 0)))
    if loc is None:
        return Vector((x, 2.375, z)), Vector((0, 1, 0))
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


def rod_between(name, p1, p2, radius, col, mat, segments=16, bevel=0.0):
    p1, p2 = Vector(p1), Vector(p2)
    d = p2 - p1
    obj = make_cylinder(name, radius, d.length, (0, 0, 0), col, mat, axis="Z",
                        segments=segments, bevel=bevel)
    obj.location = (p1 + p2) * 0.5
    obj.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
    return obj


# ----------------------------------------------------------------------------
# Slim wrap-around LED headlights (top-projected on the nose corners)
# ----------------------------------------------------------------------------
HL_CX, HL_CY, HL_RX, HL_RY = 0.630, -2.235, 0.170, 0.050


def _hl_patch(bvh, name, sx, cx, cy, rx, ry, off, mat, col, nu=18, nv=8):
    def fn(u01, v01):
        u, v = 2 * u01 - 1, 2 * v01 - 1
        xx, yy = rounded_rect_uv(u, v, sx * cx, cy, rx, ry, p=5.0)
        loc, nrm = top_hit(bvh, xx, yy)
        z = loc.z if loc is not None else 0.70
        return Vector((xx, yy, z + off))
    return grid_mesh(name, fn, nu, nv, col, mat, outward_hint=(0, 0, 1))


def build_headlights(M, bvh):
    col = COL["lights"]
    for sx, side in ((1, "L"), (-1, "R")):
        # dark housing
        _hl_patch(bvh, f"Headlight_{side}_Housing", sx, HL_CX, HL_CY, HL_RX, HL_RY,
                  0.004, M["Trim_Black"], col, nu=22, nv=10)["assembly"] = "lights"
        # clear outer lens, gently domed
        def lens_fn(u01, v01, sx=sx):
            u, v = 2 * u01 - 1, 2 * v01 - 1
            xx, yy = rounded_rect_uv(u, v, sx * HL_CX, HL_CY, HL_RX - 0.006, HL_RY - 0.006, p=5.0)
            loc, nrm = top_hit(bvh, xx, yy)
            z = loc.z if loc is not None else 0.70
            edge = min(1.0, (abs(u) ** 3 + abs(v) ** 3) ** (1.0 / 3.0))
            return Vector((xx, yy, z + 0.009 + 0.008 * (1.0 - edge ** 2)))
        grid_mesh(f"Headlight_{side}_Lens", lens_fn, 24, 12, col, M["Headlight_Lens"],
                  outward_hint=(0, 0, 1))["assembly"] = "lights"
        # slim white LED daytime strip along the leading edge
        _hl_patch(bvh, f"Headlight_{side}_DRL", sx, HL_CX, HL_CY - 0.030, HL_RX - 0.024, 0.009,
                  0.012, M["DRL_Led"], col, nu=22, nv=4)["assembly"] = "lights"
        # two LED projector modules
        for tag, px in (("In", 0.545), ("Out", 0.705)):
            _hl_patch(bvh, f"Headlight_{side}_{tag}_Projector", sx, px, HL_CY + 0.008,
                      0.042, 0.018, 0.010, M["Headlight_Projector"], col, nu=12, nv=5
                      )["assembly"] = "lights"


# ----------------------------------------------------------------------------
# Front bumper: smooth EV nose, lower intake slot, air curtains, chin trim
# ----------------------------------------------------------------------------
def build_front(M, bvh):
    col = COL["front"]

    # lower black intake slot
    front_patch(bvh, "Front_Intake_Frame", 0.0, 0.368, 0.470, 0.050, 0.005,
                M["Trim_Black"], col, nu=24, nv=8)["assembly"] = "front"
    front_patch(bvh, "Front_Intake_Mesh", 0.0, 0.368, 0.440, 0.034, 0.009,
                M["Intake_Dark"], col, nu=24, nv=6)["assembly"] = "front"
    # two horizontal grille blades across the slot (was a bare black sticker)
    for k, zz in enumerate((0.352, 0.384)):
        front_slat(bvh, f"Front_Intake_Slat_{k + 1}", 0.0, zz, 0.424, 0.0060,
                   M["Intake_Slat"], col, nu=24)["assembly"] = "front"
    # vertical air curtains at the bumper corners
    for sx, side in ((1, "L"), (-1, "R")):
        front_patch(bvh, f"Front_AirCurtain_{side}_Frame", sx * 0.520, 0.455, 0.032, 0.085, 0.005,
                    M["Trim_Black"], col, nu=10, nv=8)["assembly"] = "front"
        front_patch(bvh, f"Front_AirCurtain_{side}_Mesh", sx * 0.520, 0.455, 0.019, 0.068, 0.009,
                    M["Intake_Dark"], col, nu=10, nv=7)["assembly"] = "front"
    # black lower bumper valance
    front_patch(bvh, "Front_Valance", 0.0, 0.262, 0.470, 0.040, 0.006,
                M["Trim_Black"], col, nu=22, nv=5)["assembly"] = "front"
    # slim chin lip under the nose
    half = [(0.0, -2.392), (0.28, -2.386), (0.48, -2.368), (0.615, -2.325),
            (0.680, -2.250), (0.640, -2.230), (0.500, -2.290), (0.26, -2.322), (0.0, -2.330)]
    loop = half + [(-x, y) for (x, y) in reversed(half[1:])]
    extrude_polygon("Front_Chin_Lip", loop, 0.196, 0.222, Matrix.Identity(4),
                    col, M["Trim_Black"], bevel=0.005, segs=2)["assembly"] = "front"


# ----------------------------------------------------------------------------
# Side details: arch cladding, sill cladding, door seams, flush handles,
# charge port, wipers
# ----------------------------------------------------------------------------
def arch_trim(bvh, name, sx, cx, cy, cz, arch, r0, r1, col, mat, a0=-10.0, a1=190.0,
              n=52, offset=0.007):
    verts, faces = [], []
    for i in range(n + 1):
        a = deg(lerp(a0, a1, i / n))
        for rr in (r0, r1):
            yy = cy + rr * math.cos(a)
            zz = cz + rr * math.sin(a)
            loc, nrm = side_hit(bvh, sx, yy, zz)
            xx = (loc.x if loc is not None else sx * 0.94) + sx * offset
            verts.append(Vector((xx, yy, zz)))
    for i in range(n):
        a = i * 2
        b = (i + 1) * 2
        faces.append((a, b, b + 1, a + 1))
    ob = new_mesh(name, verts, faces, col, mat, smooth=True,
                  outward_hint=lambda c: Vector((sx, 0, 0)))
    return ob


def build_side_details(M, bvh):
    col_aero = COL["aero"]
    col_trim = COL["trim"]

    # black wheel arch cladding (all four corners)
    for axle, tag in ((None, "F"), (None, "R")):
        pass
    import body as body_mod
    for axle, tag in ((body_mod.FRONT_AXLE, "F"), (body_mod.REAR_AXLE, "R")):
        for sx, side in ((1, "L"), (-1, "R")):
            ob = arch_trim(bvh, f"ArchCladding_{tag}{side}", sx, axle["cx"], axle["y"],
                           axle["z"], axle["arch"], axle["arch"] + 0.004,
                           axle["arch"] + 0.062, col_aero, M["Trim_Black"])
            ob["assembly"] = "aero"

    for sx, side in ((1, "L"), (-1, "R")):
        # black lower sill cladding between the arches
        side_patch(bvh, f"SideSillCladding_{side}", sx, 0.000, 0.290, 0.930, 0.088, 0.010,
                   M["Trim_Black"], col_aero, nu=30, nv=6)["assembly"] = "aero"

        # door shut seams (front / B-pillar / rear / bottom)
        for tag, yy in (("Front", -0.900), ("Rear", 0.960)):
            pts = []
            for i in range(21):
                z = lerp(0.400, 0.952, i / 20)
                loc, nrm = side_hit(bvh, sx, yy, z)
                x = loc.x if loc is not None else sx * 0.92
                pts.append((x + sx * 0.004, yy, z))
            c = polyline_curve(f"DoorSeam_{side}_{tag}", pts, 0.0040, col_trim, M["Door_Seam"])
            c["assembly"] = "trim"
        pts = []
        for i in range(13):
            y = lerp(-0.900, 0.960, i / 12)
            loc, nrm = side_hit(bvh, sx, y, 0.400)
            x = loc.x if loc is not None else sx * 0.92
            pts.append((x + sx * 0.004, y, 0.400))
        c = polyline_curve(f"DoorSeam_{side}_Bottom", pts, 0.0040, col_trim, M["Door_Seam"])
        c["assembly"] = "trim"

        # flush black door handles (front + rear door)
        for tag, hy in (("Front", -0.360), ("Rear", 0.780)):
            side_patch(bvh, f"DoorHandle_{side}_{tag}", sx, hy, 0.900, 0.085, 0.019, 0.004,
                       M["Trim_Black"], col_trim, nu=14, nv=4)["assembly"] = "trim"

    # charge port flap on the right rear quarter
    side_patch(bvh, "ChargePort_Flap", -1, 1.700, 0.900, 0.072, 0.062, 0.004,
               M["Paint_Silver"], col_trim, nu=16, nv=12)["assembly"] = "trim"
    pts = []
    for i in range(33):
        a = 2 * math.pi * i / 32
        yy = 1.700 + 0.078 * math.cos(a)
        zz = 0.900 + 0.068 * math.sin(a)
        loc, nrm = side_hit(bvh, -1, yy, zz)
        x = loc.x if loc is not None else -0.92
        pts.append((x - 0.005, yy, zz))
    polyline_curve("ChargePort_Seam", pts, 0.0030, col_trim, M["Door_Seam"])["assembly"] = "trim"

    # two wipers parked along the cowl
    for sx, side in ((1, "L"), (-1, "R")):
        piv = body_mod.canopy_point(-1.030, sx * 0.18, 0.012)
        tip = body_mod.canopy_point(-1.002, sx * 0.66, 0.016)
        mid = (piv + tip) * 0.5 + Vector((0, -0.004, 0.006))
        arm = polyline_curve(f"Wiper_{side}_Arm", [piv, mid, tip], 0.0055, col_trim,
                             M["Trim_Black"], bevel_res=2)
        arm["assembly"] = "trim"
        b0 = body_mod.canopy_point(-1.012, sx * 0.24, 0.020)
        b1 = body_mod.canopy_point(-0.996, sx * 0.46, 0.020)
        b2 = body_mod.canopy_point(-0.984, sx * 0.68, 0.020)
        blade = polyline_curve(f"Wiper_{side}_Blade", [b0, b1, b2], 0.0070, col_trim,
                               M["Trim_Black"], bevel_res=2)
        blade["assembly"] = "trim"
        pv = make_cylinder(f"Wiper_{side}_Pivot", 0.010, 0.020,
                           (piv.x, piv.y, piv.z - 0.008), col_trim, M["Trim_Black"],
                           axis="Z", segments=14)
        pv["assembly"] = "trim"


# ----------------------------------------------------------------------------
# Side mirrors: body-coloured caps on black stalks with plain glass
# ----------------------------------------------------------------------------
def build_mirrors(M):
    col = COL["mirrors"]
    for sx, side in ((1, "L"), (-1, "R")):
        base = make_box(f"Mirror_{side}_Base", (0.060, 0.100, 0.028),
                        (sx * 0.900, -0.790, 0.996), col, M["Trim_Black"], bevel=0.010, segs=2)
        base["assembly"] = "mirrors"
        arm = rod_between(f"Mirror_{side}_Stalk", (sx * 0.904, -0.792, 1.002),
                          (sx * 0.962, -0.806, 1.036), 0.015, col, M["Trim_Black"], segments=18)
        arm["assembly"] = "mirrors"
        housing = make_box(f"Mirror_{side}_Housing", (0.082, 0.130, 0.090),
                           (sx * 0.998, -0.812, 1.052), col, M["Paint_Silver"],
                           bevel=0.028, segs=3)
        housing["assembly"] = "mirrors"
        bezel = make_box(f"Mirror_{side}_Bezel", (0.070, 0.014, 0.076),
                         (sx * 0.998, -0.744, 1.052), col, M["Trim_Black"],
                         bevel=0.012, segs=2)
        bezel["assembly"] = "mirrors"
        glass = make_box(f"Mirror_{side}_Glass", (0.058, 0.006, 0.064),
                         (sx * 0.998, -0.737, 1.052), col, M["Mirror_Glass"],
                         bevel=0.006, segs=1)
        glass["assembly"] = "mirrors"


# ----------------------------------------------------------------------------
# Glasshouse black B/C pillar trims + tailgate spoiler lip
# ----------------------------------------------------------------------------
def build_glasshouse_trims(M):
    col = COL["trim"]
    import body as body_mod
    for sx, side in ((1, "L"), (-1, "R")):
        for tag, yy in (("B", 0.100), ("C", 1.080)):
            pts = []
            for i in range(13):
                s = lerp(body_mod.SIDE_BOTTOM_S - 0.010, body_mod.SIDE_TOP_S + 0.010, i / 12)
                pts.append(body_mod.canopy_point(yy, sx * s, 0.009))
            c = polyline_curve(f"SideGlass_{tag}Pillar_{side}_Trim", pts, 0.020,
                               col, M["Trim_Black"], bevel_res=2)
            c["assembly"] = "trim"

    # tailgate roof spoiler lip hugging the crown of the rear glass header
    def lip_fn(u, v):
        t = lerp(-0.640, 0.640, u)
        y = lerp(1.505, 1.600, v)
        off = 0.006 + 0.020 * math.sin(math.pi * v)
        return body_mod.canopy_point(y, t, off)
    lip = grid_mesh("Tailgate_Spoiler", lip_fn, 26, 6, COL["aero"], M["Trim_Black"],
                    outward_hint=lambda c: Vector((0.0, 0.6, 0.8)))
    lip["assembly"] = "aero"


# ----------------------------------------------------------------------------
# Rear: full-width LED tail light bar, clear reverses, black lower bumper
# ----------------------------------------------------------------------------
def build_rear(M, bvh):
    col_l = COL["lights"]
    col_d = COL["diffuser"]

    # slim full-width tail light bar in a black surround
    rear_patch(bvh, "TailLight_Bar_Frame", 0.0, 0.835, 0.730, 0.044, 0.004,
               M["Trim_Black"], col_l, nu=30, nv=6)["assembly"] = "lights"
    rear_patch(bvh, "TailLight_Bar_Lens", 0.0, 0.835, 0.706, 0.030, 0.008,
               M["Tail_Red"], col_l, nu=30, nv=6)["assembly"] = "lights"
    for sx, side in ((1, "L"), (-1, "R")):
        rear_patch(bvh, f"TailLight_{side}_Reverse", sx * 0.230, 0.835, 0.055, 0.014, 0.011,
                   M["Tail_Clear"], col_l, nu=10, nv=4)["assembly"] = "lights"
        # wrap-around corner section on the rear quarter
        side_patch(bvh, f"TailLight_{side}_WrapFrame", sx, 2.255, 0.845, 0.115, 0.034, 0.004,
                   M["Trim_Black"], col_l, nu=14, nv=5)["assembly"] = "lights"
        side_patch(bvh, f"TailLight_{side}_WrapLens", sx, 2.252, 0.845, 0.100, 0.022, 0.008,
                   M["Tail_Red"], col_l, nu=14, nv=5)["assembly"] = "lights"
        # rear bumper reflectors
        rear_patch(bvh, f"Rear_Reflector_{side}", sx * 0.600, 0.462, 0.060, 0.012, 0.007,
                   M["Tail_Red"], col_d, nu=10, nv=4)["assembly"] = "rear_diffuser"

    # black lower bumper cladding + slim diffuser lip
    rear_patch(bvh, "Rear_Bumper_Cladding", 0.0, 0.425, 0.760, 0.098, 0.005,
               M["Trim_Black"], col_d, nu=28, nv=8)["assembly"] = "rear_diffuser"
    rear_patch(bvh, "Rear_Diffuser_Insert", 0.0, 0.375, 0.640, 0.040, 0.008,
               M["Carbon_Matte"], col_d, nu=24, nv=5)["assembly"] = "rear_diffuser"

    # tailgate shut seam across the rear deck
    pts = []
    for i in range(17):
        x = lerp(-0.760, 0.760, i / 16)
        loc, _ = top_hit(bvh, x, 2.300)
        z = (loc.z if loc is not None else 0.90) + 0.003
        pts.append((x, 2.300, z))
    polyline_curve("Tailgate_Seam", pts, 0.0035, COL["trim"], M["Door_Seam"])["assembly"] = "trim"


def build_chassis(M):
    col = COL["chassis"]
    floor = make_box("Chassis_Undertray", (1.70, 4.18, 0.016), (0.0, -0.02, 0.200),
                     col, M["Carbon_Matte"], bevel=0.008, segs=2)
    floor["assembly"] = "chassis"
    for sx, side in ((1, "L"), (-1, "R")):
        rail = make_box(f"Chassis_SideRail_{side}", (0.055, 2.60, 0.070),
                        (sx * 0.720, 0.00, 0.228), col, M["Carbon_Matte"],
                        bevel=0.010, segs=2)
        rail["assembly"] = "chassis"


def build_hood_seam(M, bvh):
    """Panel shut line around the blank frunk hood."""
    col = COL["trim"]
    pts = []
    # right side, cowl -> front of the fender
    for i in range(13):
        y = lerp(-0.995, -1.900, i / 12)
        x = lerp(-0.740, -0.700, i / 12)
        loc, _ = top_hit(bvh, x, y)
        z = (loc.z if loc is not None else 0.90) + 0.003
        pts.append((x, y, z))
    # diagonal inboard of the right headlight
    for i in range(7):
        t = i / 6
        x = lerp(-0.700, -0.430, t)
        y = lerp(-1.900, -2.120, t)
        loc, _ = top_hit(bvh, x, y)
        z = (loc.z if loc is not None else 0.74) + 0.003
        pts.append((x, y, z))
    # left straight run to the nose arc
    for i in range(8):
        y = lerp(-2.120, -2.235, i / 7)
        loc, _ = top_hit(bvh, -0.430, y)
        z = (loc.z if loc is not None else 0.70) + 0.003
        pts.append((-0.430, y, z))
    # front arc (right -> left), nose-most at centreline
    for i in range(11):
        th = lerp(math.pi, 0.0, i / 10)
        x = 0.430 * math.cos(th)
        y = -2.235 - 0.045 * math.sin(th)
        loc, _ = top_hit(bvh, x, y)
        z = (loc.z if loc is not None else 0.68) + 0.003
        pts.append((x, y, z))
    # left side, front -> rear
    for i in range(8):
        y = lerp(-2.235, -2.120, i / 7)
        loc, _ = top_hit(bvh, 0.430, y)
        z = (loc.z if loc is not None else 0.70) + 0.003
        pts.append((0.430, y, z))
    for i in range(7):
        t = i / 6
        x = lerp(0.430, 0.700, t)
        y = lerp(-2.120, -1.900, t)
        loc, _ = top_hit(bvh, x, y)
        z = (loc.z if loc is not None else 0.74) + 0.003
        pts.append((x, y, z))
    for i in range(13):
        y = lerp(-1.900, -0.995, i / 12)
        x = lerp(0.700, 0.740, i / 12)
        loc, _ = top_hit(bvh, x, y)
        z = (loc.z if loc is not None else 0.90) + 0.003
        pts.append((x, y, z))
    # rear edge across the cowl
    for i in range(1, 12):
        x = lerp(0.740, -0.740, i / 12)
        loc, _ = top_hit(bvh, x, -0.995)
        z = (loc.z if loc is not None else 0.92) + 0.003
        pts.append((x, -0.995, z))
    c = polyline_curve("Hood_Seam", pts, 0.0035, col, M["Door_Seam"], cyclic=True)
    c["assembly"] = "trim"
    return c


# ----------------------------------------------------------------------------
# License plates (front + rear, real 440 x 140 mm tablet)
#
# The mesh only carries the plate shape: Godot swaps Plate_Base for the number
# texture (CarPlate) and tools/export_vehicles.py gives Plate_* a planar 0..1 UV.
# y = Body_Shell face inside the plate rectangle (+2.375 rear / -2.375 front)
# +/- 11 mm (10 mm plate + 6 mm air gap).
# ----------------------------------------------------------------------------
def build_plates(M):
    col = COL["trim"]
    mat = M["Plate_Base"]
    rear = make_box("Plate_Rear", (0.44, 0.010, 0.14), (0.0, 2.386, 0.62), col, mat, bevel=0.004, segs=2)
    rear["assembly"] = "plate"
    front = make_box("Plate_Front", (0.44, 0.010, 0.14), (0.0, -2.386, 0.51), col, mat, bevel=0.004, segs=2)
    front["assembly"] = "plate"
