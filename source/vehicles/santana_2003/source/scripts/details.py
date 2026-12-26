"""Exterior details for the Santana 2003 rebuild: clear compound headlamps,
black grille, wrap-around black bumpers with lower valance, rectangular tail
lamps, black side mouldings, pull-type black door handles, white side repeaters,
door mirrors, roof antenna, wipers, panel seams and undertray.

No brand marks/logos anywhere: plain grille, blank wheel caps, blank bonnets,
no badge, no lettering, no plate text.
"""
import bpy
import math
from mathutils import Vector, Matrix
from lib import (COL, deg, clamp, lerp, new_mesh, add_bevel, shade, make_box,
                 make_cylinder, make_uv_sphere, grid_mesh, rounded_rect_uv,
                 extrude_polygon, polyline_curve, frame_matrix)

Y_FRONT = -2.200
Y_REAR = 2.200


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
        return Vector((x, Y_FRONT, z)), Vector((0, -1, 0))
    return loc, nrm


def rear_hit(bvh, x, z):
    loc, nrm, idx, dist = bvh.ray_cast(Vector((x, 4.0, z)), Vector((0, -1, 0)))
    if loc is None:
        return Vector((x, Y_REAR, z)), Vector((0, 1, 0))
    return loc, nrm


def side_patch(bvh, name, sx, yc, zc, ry, rz, offset, mat, col, nu=14, nv=10, p=5.0):
    def fn(u01, v01):
        u, v = 2 * u01 - 1, 2 * v01 - 1
        yy, zz = rounded_rect_uv(u, v, yc, zc, ry, rz, p=p)
        loc, nrm = side_hit(bvh, sx, yy, zz)
        if loc is None:
            return Vector((sx * 0.93, yy, zz))
        return Vector((loc.x + sx * offset, yy, zz))
    return grid_mesh(name, fn, nu, nv, col, mat, outward_hint=(sx, 0, 0.05))


def front_patch(bvh, name, cx, cz, rx, rz, offset, mat, col, nu=14, nv=8, p=5.0):
    def fn(u01, v01):
        u, v = 2 * u01 - 1, 2 * v01 - 1
        xx, zz = rounded_rect_uv(u, v, cx, cz, rx, rz, p=p)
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


def rear_patch(bvh, name, cx, cz, rx, rz, offset, mat, col, nu=14, nv=8, p=5.0):
    def fn(u01, v01):
        u, v = 2 * u01 - 1, 2 * v01 - 1
        xx, zz = rounded_rect_uv(u, v, cx, cz, rx, rz, p=p)
        loc, nrm = rear_hit(bvh, xx, zz)
        return Vector((xx, loc.y + offset, zz))
    return grid_mesh(name, fn, nu, nv, col, mat, outward_hint=(0, 1, 0.05))


def top_patch(bvh, name, cx, cy, rx, ry, offset, mat, col, nu=12, nv=8, fallback_z=0.9):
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


def _mirror_band(outer_half, inner_half):
    """Closed C-shaped plan outline for a wrap-around bumper band."""
    outer = [(-x, y) for (x, y) in reversed(outer_half)] + outer_half[1:]
    inner = list(reversed(inner_half)) + [(-x, y) for (x, y) in reversed(inner_half)][1:]
    return outer + inner


# ----------------------------------------------------------------------------
# Front: clear compound headlamps with white indicators, grille, bumper
# ----------------------------------------------------------------------------
def build_headlights(M, bvh):
    col = COL["lights"]
    for sx, side in ((1, "L"), (-1, "R")):
        def asm(o):
            o["assembly"] = "lights"
            return o
        # dark housing
        asm(front_patch(bvh, f"Headlight_{side}_Housing", sx * 0.545, 0.612, 0.182, 0.066,
                        0.004, M["Headlight_Housing"], col, nu=20, nv=8))
        # two round chrome reflector cups (low beam outer, high beam inner)
        asm(front_patch(bvh, f"Headlight_{side}_Reflector_Low", sx * 0.610, 0.612, 0.042, 0.042,
                        0.008, M["Headlight_Reflector"], col, nu=16, nv=10, p=2.0))
        asm(front_patch(bvh, f"Headlight_{side}_Reflector_High", sx * 0.480, 0.612, 0.038, 0.038,
                        0.008, M["Headlight_Reflector"], col, nu=16, nv=10, p=2.0))
        # white bulbs in the reflector cups
        asm(front_patch(bvh, f"Headlight_{side}_Bulb_Low", sx * 0.610, 0.612, 0.020, 0.020,
                        0.012, M["Headlight_Bulb"], col, nu=12, nv=8, p=2.0))
        asm(front_patch(bvh, f"Headlight_{side}_Bulb_High", sx * 0.480, 0.612, 0.018, 0.018,
                        0.012, M["Headlight_Bulb"], col, nu=12, nv=8, p=2.0))

        # clear outer lens, gently domed
        def lens_fn(u01, v01, sx=sx):
            u, v = 2 * u01 - 1, 2 * v01 - 1
            xx, zz = rounded_rect_uv(u, v, sx * 0.545, 0.612, 0.176, 0.061)
            loc, nrm = front_hit(bvh, xx, zz)
            edge = min(1.0, (abs(u) ** 3 + abs(v) ** 3) ** (1.0 / 3.0))
            return Vector((xx, loc.y - 0.013 - 0.005 * (1.0 - edge ** 2), zz))
        asm(grid_mesh(f"Headlight_{side}_Lens", lens_fn, 22, 12, col, M["Headlight_Lens"],
                      outward_hint=(0, -1, 0.05)))

        # clear / white front indicator segment at the outer end of the lamp
        asm(front_patch(bvh, f"Indicator_Front_{side}", sx * 0.694, 0.612, 0.026, 0.054,
                        0.018, M["Indicator_Clear"], col, nu=10, nv=8))


def build_front(M, bvh):
    col = COL["front"]

    def asm(o):
        o["assembly"] = "front"
        return o

    # black grille between the headlamps (plain slats, no emblem)
    #
    # The bonnet leading edge rolls over at z = 0.660 on the centreline (0.678
    # at x = 0.20, 0.700 at x = 0.345). The frame used to reach z = 0.682, so
    # its top chords straddled the roll and cut into the body (28 intersecting
    # face pairs at x = +/-0.19, z = 0.67-0.68). Keep the whole grille
    # (0.574 .. 0.652) under the roll with 8 mm to spare.
    asm(front_patch(bvh, "Front_Grille_Frame", 0.0, 0.613, 0.345, 0.039, 0.005,
                    M["Trim_Black"], col, nu=24, nv=8))
    asm(front_patch(bvh, "Front_Grille_Back", 0.0, 0.613, 0.328, 0.030, 0.009,
                    M["Intake_Dark"], col, nu=24, nv=8))
    for k, gz in enumerate((0.594, 0.613, 0.632)):
        asm(front_slat(bvh, f"Front_Grille_Slat_{k + 1}", 0.0, gz, 0.322, 0.0055,
                       M["Intake_Slat"], col, nu=24))

    # wrap-around black front bumper band (outer face reaches Y = -2.273)
    outer_half = [(0.0, -2.273), (0.30, -2.270), (0.52, -2.255), (0.68, -2.222),
                  (0.80, -2.165), (0.862, -2.090), (0.878, -2.000), (0.872, -1.920)]
    inner_half = [(0.0, -2.150), (0.35, -2.148), (0.60, -2.140), (0.740, -2.120),
                  (0.800, -2.060), (0.800, -1.980), (0.790, -1.890)]
    band = extrude_polygon("Front_Bumper_Band", _mirror_band(outer_half, inner_half),
                           0.290, 0.520, Matrix.Identity(4), col, M["Trim_Black"],
                           bevel=0.012, segs=2)
    asm(band)

    # lower intake slot on the bumper face
    asm(make_box("Front_Intake_Mesh", (0.72, 0.016, 0.075), (0.0, -2.270, 0.400),
                 col, M["Intake_Dark"], bevel=0.006, segs=2))
    for k, zz in enumerate((0.378, 0.422)):
        asm(make_box(f"Front_Intake_Slat_{k + 1}", (0.70, 0.008, 0.011), (0.0, -2.279, zz),
                     col, M["Intake_Slat"], bevel=0.003, segs=2))
    # black valance below the bumper
    asm(make_box("Front_Valance", (1.14, 0.095, 0.080), (0.0, -2.230, 0.250),
                 col, M["Trim_Black"], bevel=0.022, segs=2))


# ----------------------------------------------------------------------------
# Side details: rub strips, seams, handles, repeaters, wipers, antenna, cowl
# ----------------------------------------------------------------------------
def _arch_y(axle_y, axle_z, arch, z, margin=0.030):
    """Front edge of the wheel arch at height z (for door-seam trimming)."""
    dz = z - axle_z
    val = arch * arch - dz * dz
    if val <= 0.0:
        return axle_y
    return axle_y - math.sqrt(val) - margin


def build_side_details(M, bvh):
    col_ext = COL["exterior"]
    col_trim = COL["trim"]
    import body as body_mod

    for sx, side in ((1, "L"), (-1, "R")):
        def asm_t(o):
            o["assembly"] = "trim"
            return o
        def asm_e(o):
            o["assembly"] = "exterior"
            return o

        # black side moulding: front wing, doors, rear quarter
        for tag, cy, ry in (("Front", -1.830, 0.100), ("Door", -0.110, 0.860),
                            ("Rear", 1.690, 0.160)):
            asm_e(side_patch(bvh, f"SideRubStrip_{side}_{tag}", sx, cy, 0.620, ry, 0.026,
                             0.008, M["Trim_Black"], col_ext, nu=26 if tag == "Door" else 10,
                             nv=4))

        # door shut seams: front, B-pillar / rear (follows arch), bottom
        pts = []
        for i in range(17):
            z = lerp(0.350, 0.905, i / 16)
            loc, nrm = side_hit(bvh, sx, -0.680, z)
            x = loc.x if loc is not None else sx * 0.85
            pts.append((x + sx * 0.004, -0.680, z))
        asm_t(polyline_curve(f"DoorSeam_{side}_Front", pts, 0.0040, col_trim, M["Door_Seam"]))
        pts = []
        for i in range(19):
            z = lerp(0.360, 0.905, i / 18)
            yy = min(0.950, _arch_y(1.155, 0.295, 0.352, z))
            loc, nrm = side_hit(bvh, sx, yy, z)
            x = loc.x if loc is not None else sx * 0.85
            pts.append((x + sx * 0.004, yy, z))
        asm_t(polyline_curve(f"DoorSeam_{side}_Rear", pts, 0.0040, col_trim, M["Door_Seam"]))
        pts = []
        for i in range(15):
            y = lerp(-0.680, 0.950, i / 14)
            loc, nrm = side_hit(bvh, sx, y, 0.350)
            x = loc.x if loc is not None else sx * 0.85
            pts.append((x + sx * 0.004, y, 0.350))
        asm_t(polyline_curve(f"DoorSeam_{side}_Bottom", pts, 0.0040, col_trim, M["Door_Seam"]))
        pts = []
        for i in range(17):
            z = lerp(0.350, 0.905, i / 16)
            loc, nrm = side_hit(bvh, sx, 0.110, z)
            x = loc.x if loc is not None else sx * 0.85
            pts.append((x + sx * 0.004, 0.110, z))
        asm_t(polyline_curve(f"DoorSeam_{side}_Mid", pts, 0.0040, col_trim, M["Door_Seam"]))

        # pull-type black door handles (front + rear door)
        for tag, hy in (("Front", -0.210), ("Rear", 0.640)):
            asm_t(side_patch(bvh, f"DoorHandle_{side}_{tag}", sx, hy, 0.845, 0.085, 0.022,
                             0.008, M["Trim_Black"], col_trim, nu=14, nv=4))

        # white side repeater on the front wing behind the arch
        asm_t(side_patch(bvh, f"SideIndicator_{side}", sx, -0.860, 0.730, 0.050, 0.017,
                         0.007, M["Indicator_Clear"], col_trim, nu=12, nv=4))

        # wiper arm + blade parked along the cowl at the base of the windscreen
        piv = body_mod.canopy_point(-0.632, sx * 0.160, 0.018)
        mid = body_mod.canopy_point(-0.620, sx * 0.390, 0.018)
        tip = body_mod.canopy_point(-0.604, sx * 0.630, 0.018)
        asm_t(polyline_curve(f"Wiper_{side}_Arm", [piv, mid, tip], 0.0050, col_trim,
                             M["Trim_Black"], bevel_res=2))
        b0 = body_mod.canopy_point(-0.624, sx * 0.200, 0.022)
        b1 = body_mod.canopy_point(-0.614, sx * 0.400, 0.022)
        b2 = body_mod.canopy_point(-0.602, sx * 0.640, 0.022)
        asm_t(polyline_curve(f"Wiper_{side}_Blade", [b0, b1, b2], 0.0065, col_trim,
                             M["Trim_Black"], bevel_res=2))
        pv = make_cylinder(f"Wiper_{side}_Pivot", 0.010, 0.020,
                           (piv.x, piv.y, piv.z - 0.008), col_trim, M["Trim_Black"],
                           axis="Z", segments=14)
        asm_t(pv)

    # black cowl vent grille between the bonnet trailing edge and the canopy
    asm_e(top_patch(bvh, "Cowl_Vent_Grille", 0.0, -0.704, 0.520, 0.013, 0.004,
                    M["Trim_Black"], col_ext, nu=24, nv=4))
    asm_e(top_patch(bvh, "Cowl_Vent_Grille_Inner", 0.0, -0.704, 0.500, 0.006, 0.007,
                    M["Intake_Dark"], col_ext, nu=24, nv=4))

    # roof-mounted rear aerial (2003 model year position)
    base = body_mod.canopy_point(1.030, 0.0, 0.004)
    asm_e(make_cylinder("Antenna_Base", 0.014, 0.034, (base.x, base.y, base.z + 0.014),
                        col_ext, M["Trim_Black"], axis="Z", segments=16, radius2=0.010))
    top = Vector((base.x, base.y + 0.065, base.z + 0.390))
    asm_e(rod_between("Antenna_Mast", (base.x, base.y, base.z + 0.028), top, 0.0035,
                      col_ext, M["Trim_Black"], segments=10))


# ----------------------------------------------------------------------------
# Side mirrors: black caps on short stalks with plain glass
# ----------------------------------------------------------------------------
def build_mirrors(M):
    col = COL["mirrors"]
    for sx, side in ((1, "L"), (-1, "R")):
        def asm(o):
            o["assembly"] = "mirrors"
            return o
        base = make_box(f"Mirror_{side}_Base", (0.050, 0.095, 0.042),
                        (sx * 0.842, -0.548, 0.930), col, M["Trim_Black"], bevel=0.012, segs=2)
        asm(base)
        arm = rod_between(f"Mirror_{side}_Stalk", (sx * 0.850, -0.550, 0.948),
                          (sx * 0.938, -0.556, 0.968), 0.016, col, M["Trim_Black"], segments=18)
        asm(arm)
        housing = make_box(f"Mirror_{side}_Housing", (0.078, 0.128, 0.108),
                           (sx * 0.968, -0.560, 0.988), col, M["Trim_Black"],
                           bevel=0.030, segs=3)
        asm(housing)
        bezel = make_box(f"Mirror_{side}_Bezel", (0.066, 0.012, 0.092),
                         (sx * 0.968, -0.494, 0.988), col, M["Trim_Black"],
                         bevel=0.010, segs=2)
        asm(bezel)
        glass = make_box(f"Mirror_{side}_Glass", (0.054, 0.005, 0.076),
                         (sx * 0.968, -0.487, 0.988), col, M["Mirror_Glass"],
                         bevel=0.004, segs=1)
        asm(glass)


# ----------------------------------------------------------------------------
# Rear: rectangular wrap-around tail lamps, black bumper, reflectors, exhaust
# ----------------------------------------------------------------------------
def build_rear(M, bvh):
    col_l = COL["lights"]
    col_d = COL["diffuser"]

    for sx, side in ((1, "L"), (-1, "R")):
        def asm_l(o):
            o["assembly"] = "lights"
            return o
        asm_l(rear_patch(bvh, f"TailLight_{side}_Frame", sx * 0.545, 0.700, 0.190, 0.086,
                         0.005, M["Trim_Black"], col_l, nu=20, nv=8))
        asm_l(rear_patch(bvh, f"TailLight_{side}_Lens", sx * 0.545, 0.700, 0.178, 0.074,
                         0.009, M["Tail_Red"], col_l, nu=20, nv=8))
        asm_l(rear_patch(bvh, f"TailLight_{side}_Reverse", sx * 0.470, 0.700, 0.050, 0.064,
                         0.013, M["Tail_Clear"], col_l, nu=12, nv=8))
        asm_l(rear_patch(bvh, f"TailLight_{side}_Indicator", sx * 0.630, 0.700, 0.038, 0.064,
                         0.013, M["Tail_Amber"], col_l, nu=10, nv=8))
        # corner wrap onto the rear quarter
        asm_l(side_patch(bvh, f"TailLight_{side}_WrapFrame", sx, 2.115, 0.700, 0.056, 0.078,
                         0.004, M["Trim_Black"], col_l, nu=14, nv=8))
        asm_l(side_patch(bvh, f"TailLight_{side}_WrapLens", sx, 2.115, 0.700, 0.046, 0.068,
                         0.008, M["Tail_Red"], col_l, nu=14, nv=8))
        # red reflectors on the rear bumper
        ref = make_box(f"Rear_Reflector_{side}", (0.095, 0.012, 0.024),
                       (sx * 0.600, 2.236, 0.400), col_d, M["Tail_Red"], bevel=0.004, segs=1)
        ref["assembly"] = "rear_diffuser"

    # wrap-around black rear bumper band (outer face reaches Y = +2.273)
    outer_half = [(0.0, 2.273), (0.28, 2.270), (0.48, 2.255), (0.64, 2.222),
                  (0.77, 2.170), (0.845, 2.100), (0.872, 2.010), (0.868, 1.900)]
    inner_half = [(0.0, 2.150), (0.33, 2.148), (0.57, 2.140), (0.715, 2.115),
                  (0.782, 2.060), (0.790, 1.990), (0.785, 1.850)]
    band = extrude_polygon("Rear_Bumper_Band", _mirror_band(outer_half, inner_half),
                           0.290, 0.520, Matrix.Identity(4), col_d, M["Trim_Black"],
                           bevel=0.012, segs=2)
    band["assembly"] = "rear_diffuser"

    # single exhaust with polished tailpipe (left-hand side)
    pipe = make_cylinder("Exhaust_Pipe", 0.024, 0.72, (0.420, 1.800, 0.235), col_d,
                         M["Aluminum_Satin"], axis="Y", segments=20)
    pipe["assembly"] = "rear_diffuser"
    tip = make_cylinder("Exhaust_Tip", 0.031, 0.160, (0.420, 2.200, 0.235), col_d,
                        M["Chrome"], axis="Y", segments=24, bevel=0.004)
    tip["assembly"] = "rear_diffuser"
    bore = make_cylinder("Exhaust_Tip_Bore", 0.024, 0.012, (0.420, 2.2805, 0.235), col_d,
                         M["Intake_Dark"], axis="Y", segments=20)
    bore["assembly"] = "rear_diffuser"


def build_chassis(M):
    col = COL["chassis"]

    def asm(o):
        o["assembly"] = "chassis"
        return o

    asm(make_box("Chassis_Undertray", (1.58, 4.04, 0.018), (0.0, 0.00, 0.190),
                 col, M["Underbody"], bevel=0.008, segs=2))
    for sx, side in ((1, "L"), (-1, "R")):
        asm(make_box(f"Chassis_SideRail_{side}", (0.055, 2.36, 0.072),
                     (sx * 0.610, 0.00, 0.218), col, M["Underbody"], bevel=0.010, segs=2))


def build_hood_seam(M, bvh):
    """Panel shut line around the blank bonnet."""
    col = COL["trim"]
    pts = []
    # right side, cowl -> front
    for i in range(12):
        y = lerp(-0.705, -1.920, i / 11)
        loc, _ = top_hit(bvh, -0.675, y)
        z = (loc.z if loc is not None else 0.90) + 0.003
        pts.append((-0.675, y, z))
    # diagonal to inboard of the right headlamp
    for i in range(6):
        t = i / 5
        x = lerp(-0.675, -0.500, t)
        y = lerp(-1.920, -2.130, t)
        loc, _ = top_hit(bvh, x, y)
        z = (loc.z if loc is not None else 0.80) + 0.003
        pts.append((x, y, z))
    # nose arc (right -> left)
    for i in range(9):
        th = lerp(math.pi, 0.0, i / 8)
        x = 0.500 * math.cos(th)
        y = -2.130 - 0.045 * math.sin(th)
        loc, _ = top_hit(bvh, x, y)
        z = (loc.z if loc is not None else 0.76) + 0.003
        pts.append((x, y, z))
    # left side, front -> cowl
    for i in range(1, 6):
        t = i / 5
        x = lerp(0.500, 0.675, t)
        y = lerp(-2.130, -1.920, t)
        loc, _ = top_hit(bvh, x, y)
        z = (loc.z if loc is not None else 0.80) + 0.003
        pts.append((x, y, z))
    for i in range(12):
        y = lerp(-1.920, -0.705, i / 11)
        loc, _ = top_hit(bvh, 0.675, y)
        z = (loc.z if loc is not None else 0.90) + 0.003
        pts.append((0.675, y, z))
    # rear edge across the cowl
    for i in range(1, 10):
        x = lerp(0.675, -0.675, i / 10)
        loc, _ = top_hit(bvh, x, -0.705)
        z = (loc.z if loc is not None else 0.91) + 0.003
        pts.append((x, -0.705, z))
    c = polyline_curve("Hood_Seam", pts, 0.0035, col, M["Door_Seam"], cyclic=True)
    c["assembly"] = "trim"
    return c


def build_trunk_seam(M, bvh):
    """Panel shut line around the blank boot lid on the rear deck."""
    col = COL["trim"]
    pts = []
    for i in range(8):
        y = lerp(1.745, 2.120, i / 7)
        loc, _ = top_hit(bvh, -0.655, y)
        z = (loc.z if loc is not None else 0.95) + 0.003
        pts.append((-0.655, y, z))
    for i in range(1, 10):
        x = lerp(-0.655, 0.655, i / 9)
        loc, _ = top_hit(bvh, x, 2.120)
        z = (loc.z if loc is not None else 0.93) + 0.003
        pts.append((x, 2.120, z))
    for i in range(1, 8):
        y = lerp(2.120, 1.745, i / 7)
        loc, _ = top_hit(bvh, 0.655, y)
        z = (loc.z if loc is not None else 0.95) + 0.003
        pts.append((0.655, y, z))
    for i in range(1, 10):
        x = lerp(0.655, -0.655, i / 9)
        loc, _ = top_hit(bvh, x, 1.745)
        z = (loc.z if loc is not None else 0.96) + 0.003
        pts.append((x, 1.745, z))
    c = polyline_curve("Trunk_Seam", pts, 0.0035, col, M["Door_Seam"], cyclic=True)
    c["assembly"] = "trim"
    return c


# ----------------------------------------------------------------------------
# License plates (front + rear, real 440 x 140 mm tablet)
#
# The mesh only carries the plate shape: Godot swaps Plate_Base for the number
# texture (CarPlate) and tools/export_vehicles.py gives Plate_* a planar 0..1 UV.
# y = outermost surface inside the plate rectangle (rear Body_Shell boot lid
# +2.200 / front centre intake mesh -2.278) + 11 mm (10 mm plate + 6 mm gap).
# ----------------------------------------------------------------------------
def build_plates(M):
    col = COL["trim"]
    mat = M["Plate_Base"]
    rear = make_box("Plate_Rear", (0.44, 0.010, 0.14), (0.0, 2.211, 0.62), col, mat, bevel=0.004, segs=2)
    rear["assembly"] = "plate"
    front = make_box("Plate_Front", (0.44, 0.010, 0.14), (0.0, -2.289, 0.40), col, mat, bevel=0.004, segs=2)
    front["assembly"] = "plate"
