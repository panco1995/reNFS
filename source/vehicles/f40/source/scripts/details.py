"""Exterior details for the F40 rebuild: bumpers, lights, mirrors, wing, exhaust.

No brand marks/logos anywhere: blank hood, blank centre caps, plain tail panel
and steering pad, no badges or lettering.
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
        return Vector((x, -2.179, z)), Vector((0, -1, 0))
    return loc, nrm


def rear_hit(bvh, x, z):
    loc, nrm, idx, dist = bvh.ray_cast(Vector((x, 4.0, z)), Vector((0, -1, 0)))
    if loc is None:
        return Vector((x, 2.179, z)), Vector((0, 1, 0))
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


def _asm(obj, tag):
    obj["assembly"] = tag
    return obj


# ----------------------------------------------------------------------------
# F40 headlights: rectangular clear-covered units flush in the front wings
# ----------------------------------------------------------------------------
HL_CX, HL_CY, HL_RX, HL_RY = 0.560, -1.800, 0.180, 0.190


def _hl_patch(bvh, name, sx, cx, cy, rx, ry, off, mat, col, nu=16, nv=16):
    def fn(u01, v01):
        u, v = 2 * u01 - 1, 2 * v01 - 1
        xx, yy = rounded_rect_uv(u, v, sx * cx, cy, rx, ry, p=5.0)
        loc, nrm = top_hit(bvh, xx, yy)
        z = loc.z if loc is not None else 0.55
        return Vector((xx, yy, z + off))
    return grid_mesh(name, fn, nu, nv, col, mat, outward_hint=(0, 0, 1))


def _hl_ring_pts(bvh, sx, cx, cy, rx, ry, off, n=64):
    pts = []
    for i in range(n):
        a = 2 * math.pi * i / n
        cc, ss = math.cos(a), math.sin(a)
        # superellipse (p ~ 5) boundary
        xx = sx * cx + rx * (1 if cc >= 0 else -1) * abs(cc) ** 0.55
        yy = cy + ry * (1 if ss >= 0 else -1) * abs(ss) ** 0.55
        loc, nrm = top_hit(bvh, xx, yy)
        z = loc.z if loc is not None else 0.55
        pts.append(Vector((xx, yy, z + off)))
    return pts


def build_headlights(M, bvh):
    col = COL["lights"]
    for sx, side in ((1, "L"), (-1, "R")):
        # black rubber gasket ring around the cover
        gpts = _hl_ring_pts(bvh, sx, HL_CX, HL_CY, HL_RX + 0.012, HL_RY + 0.012, 0.004, 72)
        _asm(polyline_curve(f"Headlight_{side}_Gasket", gpts, 0.011, col,
                            M["Rubber_Trim"], cyclic=True, bevel_res=3), "lights")

        # thin body-coloured bezel ring just inside the gasket
        bpts = _hl_ring_pts(bvh, sx, HL_CX, HL_CY, HL_RX - 0.004, HL_RY - 0.004, 0.007, 64)
        _asm(polyline_curve(f"Headlight_{side}_Bezel", bpts, 0.005, col,
                            M["Interior_Silver"], cyclic=True, bevel_res=2), "lights")

        # dark inner housing and clear cover lens (slightly domed)
        _asm(_hl_patch(bvh, f"Headlight_{side}_Housing", sx, HL_CX, HL_CY,
                       HL_RX - 0.006, HL_RY - 0.006, 0.005, M["Headlight_Housing"],
                       col, nu=22, nv=18), "lights")

        def lens_fn(u01, v01, sx=sx):
            u, v = 2 * u01 - 1, 2 * v01 - 1
            xx, yy = rounded_rect_uv(u, v, sx * HL_CX, HL_CY, HL_RX - 0.008, HL_RY - 0.008, p=5.0)
            loc, nrm = top_hit(bvh, xx, yy)
            z = loc.z if loc is not None else 0.55
            edge = min(1.0, (abs(u) ** 3 + abs(v) ** 3) ** (1.0 / 3.0))
            dome = 0.013 * (1.0 - edge ** 2)
            return Vector((xx, yy, z + 0.011 + dome))
        lens = grid_mesh(f"Headlight_{side}_Lens", lens_fn, 26, 22, col,
                         M["Headlight_Lens"], outward_hint=(0, 0, 1))
        _asm(lens, "lights")

        # twin rectangular lamp units behind the lens: outboard low beam, inboard high beam
        units = [("Low", 0.645, -1.790, 0.066, 0.140, 0.008, 0.009),
                 ("High", 0.475, -1.800, 0.060, 0.132, 0.008, 0.009)]
        for tag, ux, uy, urx, ury, off_ref, off_em in units:
            _asm(_hl_patch(bvh, f"Headlight_{side}_{tag}_Reflector", sx, ux, uy,
                           urx, ury, off_ref, M["Headlight_Reflector"], col, nu=14, nv=16),
                 "lights")
            _asm(_hl_patch(bvh, f"Headlight_{side}_{tag}_Emitter", sx, ux, uy,
                           urx * 0.44, ury * 0.48, off_em, M["Headlight_Projector"],
                           col, nu=10, nv=12), "lights")
            rpts = _hl_ring_pts(bvh, sx, ux, uy, urx + 0.002, ury + 0.002, 0.0075, 44)
            _asm(polyline_curve(f"Headlight_{side}_{tag}_Ring", rpts, 0.0042, col,
                                M["Chrome"], cyclic=True, bevel_res=2), "lights")


# ----------------------------------------------------------------------------
# Front bumper: centre + side intakes, slats, chin splitter, corner markers
# ----------------------------------------------------------------------------
def build_front(M, bvh):
    col = COL["front"]
    col_l = COL["lights"]

    # wide centre radiator intake
    #
    # The nose ridge (where the front face turns up into the bonnet) sits at
    # z = 0.351 on the centreline and rises with |x| (0.361 at x = 0.15). The
    # frame used to reach z = 0.366: its top rows climbed over the ridge where
    # a ray cast from -Y lands back on the (nearly horizontal) bonnet instead of
    # the nose face, so the 5 mm Y-offset collapsed to ~2.4 mm normal clearance
    # and the patch cut through the body - 36 intersecting face pairs showed up
    # as ragged black z-fighting just above the plate. Keep the whole opening
    # (0.228 .. 0.344) under the ridge with 7 mm to spare.
    front_patch(bvh, "Front_Intake_Center_Frame", 0.0, 0.286, 0.340, 0.058, 0.005,
                M["Trim_Black"], col, nu=22, nv=8)["assembly"] = "front"
    front_patch(bvh, "Front_Intake_Center_Mesh", 0.0, 0.286, 0.318, 0.044, 0.009,
                M["Intake_Dark"], col, nu=22, nv=7)["assembly"] = "front"
    for k, zz in enumerate((0.252, 0.286, 0.320)):
        front_slat(bvh, f"Front_Intake_Center_Slat_{k + 1}", 0.0, zz, 0.298, 0.0085,
                   M["Intake_Slat"], col, nu=20)["assembly"] = "front"

    # two smaller brake / oil-cooler intakes either side of the nose
    for sx, side in ((1, "L"), (-1, "R")):
        front_patch(bvh, f"Front_Intake_{side}_Frame", sx * 0.530, 0.286, 0.086, 0.070, 0.005,
                    M["Trim_Black"], col, nu=16, nv=8)["assembly"] = "front"
        front_patch(bvh, f"Front_Intake_{side}_Mesh", sx * 0.530, 0.286, 0.070, 0.054, 0.009,
                    M["Intake_Dark"], col, nu=16, nv=7)["assembly"] = "front"
        for k, zz in enumerate((0.268, 0.304)):
            front_slat(bvh, f"Front_Intake_{side}_Slat_{k + 1}", sx * 0.530, zz,
                       0.060, 0.0075, M["Intake_Slat"], col, nu=14)["assembly"] = "front"
        # amber side markers on the bumper corners
        side_patch(bvh, f"SideMarker_{side}_Frame", sx, -1.930, 0.410, 0.078, 0.026, 0.004,
                   M["Trim_Black"], col_l, nu=12, nv=4)["assembly"] = "lights"
        side_patch(bvh, f"SideMarker_{side}_Lens", sx, -1.930, 0.410, 0.066, 0.018, 0.007,
                   M["Indicator_Amber"], col_l, nu=12, nv=4)["assembly"] = "lights"

    # low protruding chin splitter wrapping the nose
    half = [(0.0, -2.220), (0.30, -2.214), (0.55, -2.196), (0.730, -2.156),
            (0.818, -2.076), (0.852, -1.985), (0.802, -1.958), (0.662, -2.028),
            (0.420, -2.086), (0.0, -2.106)]
    loop = half + [(-x, y) for (x, y) in reversed(half[1:])]
    plate = extrude_polygon("Front_Lip_Spoiler", loop, 0.104, 0.132, Matrix.Identity(4),
                            col, M["Trim_Black"], bevel=0.006, segs=2)
    plate["assembly"] = "front"


# ----------------------------------------------------------------------------
# Side details: skirts, side intakes, door seams, handles, fuel door, wipers
# ----------------------------------------------------------------------------
def build_side_details(M, bvh):
    col_aero = COL["aero"]
    col_trim = COL["trim"]

    for sx, side in ((1, "L"), (-1, "R")):
        # black lower side skirt between the two wheel arches
        sk = side_patch(bvh, f"SideSkirt_{side}", sx, 0.000, 0.148, 0.830, 0.046, 0.013,
                        M["Trim_Black"], col_aero, nu=28, nv=6)
        sk["assembly"] = "aero"

        # large side intake ahead of the rear wheel, feeding the engine bay
        side_patch(bvh, f"SideIntake_{side}_Frame", sx, 0.705, 0.635, 0.152, 0.096, 0.004,
                   M["Trim_Black"], col_aero, nu=16, nv=8)["assembly"] = "aero"
        side_patch(bvh, f"SideIntake_{side}_Mesh", sx, 0.705, 0.635, 0.130, 0.076, 0.007,
                   M["Intake_Dark"], col_aero, nu=16, nv=8)["assembly"] = "aero"
        for k, zz in enumerate((0.598, 0.672)):
            side_patch(bvh, f"SideIntake_{side}_Vane_{k + 1}", sx, 0.705, zz, 0.124, 0.011,
                       0.010, M["Interior_Silver"], col_aero, nu=14, nv=3)["assembly"] = "aero"

        # door shut seams (front / rear / bottom)
        for tag, yy in (("Front", -0.640), ("Rear", 0.500)):
            pts = []
            for i in range(21):
                z = lerp(0.215, 0.800, i / 20)
                loc, nrm = side_hit(bvh, sx, yy, z)
                x = loc.x if loc is not None else sx * 0.90
                pts.append((x + sx * 0.004, yy, z))
            c = polyline_curve(f"DoorSeam_{side}_{tag}", pts, 0.0045, col_trim, M["Door_Seam"])
            c["assembly"] = "trim"
        pts = []
        for i in range(13):
            y = lerp(-0.640, 0.500, i / 12)
            loc, nrm = side_hit(bvh, sx, y, 0.215)
            x = loc.x if loc is not None else sx * 0.90
            pts.append((x + sx * 0.004, y, 0.215))
        c = polyline_curve(f"DoorSeam_{side}_Bottom", pts, 0.0045, col_trim, M["Door_Seam"])
        c["assembly"] = "trim"

        # flush black door handle near the rear of the door
        loc, _ = side_hit(bvh, sx, 0.360, 0.742)
        hx = (loc.x if loc is not None else sx * 0.90) + sx * 0.009
        h = make_box(f"DoorHandle_{side}", (0.020, 0.135, 0.030), (hx, 0.360, 0.742),
                     col_trim, M["Trim_Black"], bevel=0.009, segs=2)
        h["assembly"] = "trim"

    # round racing fuel filler on the right rear quarter, behind the side intake
    side_patch(bvh, "FuelDoor_Cap", -1, 1.500, 0.790, 0.062, 0.062, 0.004,
               M["Paint_Red"], col_trim, nu=16, nv=12)["assembly"] = "trim"
    pts = []
    for i in range(33):
        a = 2 * math.pi * i / 32
        yy = 1.500 + 0.068 * math.cos(a)
        zz = 0.790 + 0.068 * math.sin(a)
        loc, nrm = side_hit(bvh, -1, yy, zz)
        x = loc.x if loc is not None else -0.90
        pts.append((x - 0.005, yy, zz))
    c = polyline_curve("FuelDoor_Seam", pts, 0.0035, col_trim, M["Door_Seam"])
    c["assembly"] = "trim"

    # two windscreen wipers parked on the glass, conforming to the canopy
    import body as body_mod
    for sx, side in ((1, "L"), (-1, "R")):
        piv = body_mod.canopy_point(-0.728, sx * 0.66, 0.010)
        tip = body_mod.canopy_point(-0.618, sx * 0.12, 0.015)
        mid = (piv + tip) * 0.5 + Vector((0, 0.004, 0.007))
        arm = polyline_curve(f"Wiper_{side}_Arm", [piv, mid, tip], 0.0060, col_trim,
                             M["Trim_Black"], bevel_res=2)
        arm["assembly"] = "trim"
        b0 = body_mod.canopy_point(-0.672, sx * 0.54, 0.019)
        b1 = body_mod.canopy_point(-0.648, sx * 0.36, 0.019)
        b2 = body_mod.canopy_point(-0.626, sx * 0.14, 0.019)
        blade = polyline_curve(f"Wiper_{side}_Blade", [b0, b1, b2], 0.0075, col_trim,
                               M["Trim_Black"], bevel_res=2)
        blade["assembly"] = "trim"
        pv = make_cylinder(f"Wiper_{side}_Pivot", 0.011, 0.020,
                           (piv.x, piv.y, piv.z - 0.006), col_trim, M["Trim_Black"],
                           axis="Z", segments=14)
        pv["assembly"] = "trim"


# ----------------------------------------------------------------------------
# Side mirrors: small body-coloured rectangular housings on short stalks
# ----------------------------------------------------------------------------
def build_mirrors(M):
    col = COL["mirrors"]
    for sx, side in ((1, "L"), (-1, "R")):
        base = make_box(f"Mirror_{side}_Base", (0.055, 0.090, 0.024),
                        (sx * 0.886, -0.430, 0.826), col, M["Trim_Black"], bevel=0.009, segs=2)
        base["assembly"] = "mirrors"
        arm = rod_between(f"Mirror_{side}_Stalk", (sx * 0.890, -0.432, 0.832),
                          (sx * 0.930, -0.448, 0.864), 0.014, col, M["Trim_Black"], segments=18)
        arm["assembly"] = "mirrors"
        housing = make_box(f"Mirror_{side}_Housing", (0.078, 0.120, 0.086),
                           (sx * 0.944, -0.452, 0.884), col, M["Paint_Red"],
                           bevel=0.026, segs=3)
        housing["assembly"] = "mirrors"
        bezel = make_box(f"Mirror_{side}_Bezel", (0.066, 0.014, 0.072),
                         (sx * 0.944, -0.388, 0.884), col, M["Trim_Black"],
                         bevel=0.012, segs=2)
        bezel["assembly"] = "mirrors"
        glass = make_box(f"Mirror_{side}_Glass", (0.054, 0.006, 0.060),
                         (sx * 0.944, -0.381, 0.884), col, M["Mirror_Glass"],
                         bevel=0.006, segs=1)
        glass["assembly"] = "mirrors"


# ----------------------------------------------------------------------------
# Engine lid louvre grille + signature high rear wing
# ----------------------------------------------------------------------------
def build_engine_lid_and_wing(M, bvh):
    col_aero = COL["aero"]
    col_wing = COL["wing"]

    # black slatted engine cover between the rear screen and the wing
    top_patch(bvh, "EngineLid_Grille_Frame", 0.0, 1.370, 0.510, 0.350, 0.004,
              M["Trim_Black"], col_aero, nu=24, nv=14)["assembly"] = "aero"
    top_patch(bvh, "EngineLid_Grille_Mesh", 0.0, 1.370, 0.468, 0.312, 0.007,
              M["Intake_Dark"], col_aero, nu=24, nv=14)["assembly"] = "aero"
    for k in range(11):
        cy = 1.058 + k * 0.0624
        s = top_patch(bvh, f"EngineLid_Grille_Slat_{k + 1}", 0.0, cy, 0.446, 0.013, 0.014,
                      M["Intake_Slat"], col_aero, nu=22, nv=3)
        s["assembly"] = "aero"

    # high-mounted fixed wing: cambered blade, tall endplates, two uprights
    blade_prof = [(1.845, 1.042), (1.875, 1.072), (1.990, 1.084), (2.150, 1.092),
                  (2.182, 1.080), (2.175, 1.064), (2.050, 1.062), (1.890, 1.052)]
    blade = extrude_polygon("RearWing_Blade", blade_prof, -0.782, 0.782, yz_frame(0.0),
                            col_wing, M["Paint_Red"], bevel=0.008, segs=2)
    blade["assembly"] = "rear_wing"
    end_prof = [(1.805, 0.985), (1.820, 1.060), (1.900, 1.104), (2.120, 1.116),
                (2.192, 1.094), (2.186, 1.028), (2.030, 0.992), (1.880, 0.978)]
    for sx, side in ((1, "L"), (-1, "R")):
        ep = extrude_polygon(f"RearWing_Endplate_{side}", end_prof, -0.009, 0.009,
                             yz_frame(sx * 0.790), col_wing, M["Paint_Red"],
                             bevel=0.004, segs=2)
        ep["assembly"] = "rear_wing"
        up_prof = [(1.865, 0.842), (1.975, 0.842), (1.960, 1.052), (1.900, 1.048)]
        up = extrude_polygon(f"RearWing_Upright_{side}", up_prof, -0.019, 0.019,
                             yz_frame(sx * 0.545), col_wing, M["Paint_Red"],
                             bevel=0.007, segs=2)
        up["assembly"] = "rear_wing"
        foot = make_box(f"RearWing_Foot_{side}", (0.090, 0.150, 0.018),
                        (sx * 0.545, 1.920, 0.842), col_wing, M["Trim_Black"],
                        bevel=0.006, segs=2)
        foot["assembly"] = "rear_wing"


# ----------------------------------------------------------------------------
# Tail lights, rear valance, diffuser and twin central exhaust
# ----------------------------------------------------------------------------
def build_rear(M, bvh):
    col_l = COL["lights"]
    col_d = COL["diffuser"]
    col_e = COL["exhaust"]

    # full-width black tail panel (plain mesh, no lettering)
    rear_patch(bvh, "Rear_TailPanel_Upper", 0.0, 0.605, 0.770, 0.092, 0.004,
               M["Trim_Black"], col_l, nu=28, nv=10)["assembly"] = "lights"
    rear_patch(bvh, "Rear_TailPanel_Mesh", 0.0, 0.605, 0.300, 0.060, 0.007,
               M["Intake_Dark"], col_l, nu=18, nv=8)["assembly"] = "lights"

    # four round tail lamps (two per side) + small clear reverse lamps inboard
    for sx, side in ((1, "L"), (-1, "R")):
        for tag, lx, rad, lens_mat in (("Outer", 0.652, 0.070, M["Tail_Red"]),
                                       ("Inner", 0.488, 0.062, M["Tail_Red"])):
            x = sx * lx
            loc, _ = rear_hit(bvh, x, 0.605)
            yb = loc.y if loc is not None else 2.179
            back = make_cylinder(f"TailLight_{side}_{tag}_Frame", rad + 0.014, 0.020,
                                 (x, yb + 0.006, 0.605), col_l, M["Trim_Black"],
                                 axis="Y", segments=40)
            back["assembly"] = "lights"
            bez = make_cylinder(f"TailLight_{side}_{tag}_Bezel", rad + 0.007, 0.022,
                                (x, yb + 0.010, 0.605), col_l, M["Chrome"],
                                axis="Y", segments=40, bevel=0.003)
            bez["assembly"] = "lights"
            lens = make_cylinder(f"TailLight_{side}_{tag}_Lens", rad, 0.018,
                                 (x, yb + 0.016, 0.605), col_l, lens_mat,
                                 axis="Y", segments=40, bevel=0.004)
            lens["assembly"] = "lights"
        # clear reverse lamp between the inner lamp and the centre mesh
        xr = sx * 0.360
        loc, _ = rear_hit(bvh, xr, 0.605)
        yb = loc.y if loc is not None else 2.179
        rev_ring = make_cylinder(f"TailLight_{side}_Reverse_Bezel", 0.028, 0.018,
                                 (xr, yb + 0.008, 0.605), col_l, M["Chrome"],
                                 axis="Y", segments=28)
        rev_ring["assembly"] = "lights"
        rev = make_cylinder(f"TailLight_{side}_Reverse_Lens", 0.022, 0.016,
                            (xr, yb + 0.014, 0.605), col_l, M["Tail_Clear"],
                            axis="Y", segments=28)
        rev["assembly"] = "lights"

    # black lower valance panel
    rear_patch(bvh, "Rear_Valance_Panel", 0.0, 0.300, 0.740, 0.082, 0.005,
               M["Trim_Black"], col_d, nu=26, nv=8)["assembly"] = "rear_diffuser"

    # diffuser ramp + five fins
    diff_prof = [(1.980, 0.165), (2.198, 0.185), (2.198, 0.222), (1.980, 0.200)]
    ramp = extrude_polygon("Rear_Diffuser_Lip", diff_prof, -0.700, 0.700, yz_frame(0.0),
                           col_d, M["Carbon_Matte"], bevel=0.007, segs=2)
    ramp["assembly"] = "rear_diffuser"
    for k, xx in enumerate((-0.560, -0.280, 0.0, 0.280, 0.560)):
        fin = make_box(f"Rear_Diffuser_Fin_{k + 1}", (0.016, 0.185, 0.085),
                       (xx, 2.100, 0.185), col_d, M["Carbon_Matte"], bevel=0.004, segs=1,
                       rot=(deg(-12.0), 0, 0))
        fin["assembly"] = "rear_diffuser"

    # twin central round exhaust tips (F40 signature layout)
    for sx, side in ((1, "L"), (-1, "R")):
        tip = make_cylinder(f"Exhaust_{side}_Tip", 0.048, 0.115, (sx * 0.185, 2.160, 0.268),
                            col_e, M["Chrome"], axis="Y", segments=36, bevel=0.004)
        tip["assembly"] = "exhaust"
        inner = make_cylinder(f"Exhaust_{side}_Throat", 0.038, 0.110, (sx * 0.185, 2.165, 0.268),
                              col_e, M["Intake_Dark"], axis="Y", segments=32)
        inner["assembly"] = "exhaust"
        pipe = make_cylinder(f"Exhaust_{side}_Pipe", 0.030, 0.620, (sx * 0.185, 1.790, 0.255),
                             col_e, M["Aluminum_Satin"], axis="Y", segments=24)
        pipe["assembly"] = "exhaust"
        hang = make_box(f"Exhaust_{side}_Hanger", (0.030, 0.060, 0.045),
                        (sx * 0.185, 1.520, 0.265), col_e, M["Aluminum_Satin"],
                        bevel=0.006, segs=1)
        hang["assembly"] = "exhaust"


def build_chassis(M):
    col = COL["chassis"]
    # The undertray sits 20 mm lower than before: with the cabin floor pan
    # raised (see interior.py FLOOR_DZ) the panel would otherwise cut through
    # the carpet and the seat rails.
    floor = make_box("Chassis_Undertray", (1.74, 3.92, 0.016), (0.0, -0.02, 0.070),
                     col, M["Carbon_Matte"], bevel=0.008, segs=2)
    floor["assembly"] = "chassis"
    for sx, side in ((1, "L"), (-1, "R")):
        rail = make_box(f"Chassis_SideRail_{side}", (0.055, 2.66, 0.070),
                        (sx * 0.715, 0.00, 0.102), col, M["Carbon_Matte"],
                        bevel=0.010, segs=2)
        rail["assembly"] = "chassis"


def build_hood_seam(M, bvh):
    """Panel shut line around the blank front lid, between the headlight pods."""
    col = COL["trim"]
    pts = []
    # right side, cowl -> rear of headlight
    for i in range(13):
        y = lerp(-0.800, -1.480, i / 12)
        loc, _ = top_hit(bvh, -0.560, y)
        z = (loc.z if loc is not None else 0.80) + 0.003
        pts.append((-0.560, y, z))
    # diagonal inboard of the right headlight
    for i in range(7):
        t = i / 6
        x = lerp(-0.560, -0.338, t)
        y = lerp(-1.480, -1.560, t)
        loc, _ = top_hit(bvh, x, y)
        z = (loc.z if loc is not None else 0.62) + 0.003
        pts.append((x, y, z))
    # left straight run to the nose arc
    for i in range(10):
        y = lerp(-1.560, -1.870, i / 9)
        loc, _ = top_hit(bvh, -0.338, y)
        z = (loc.z if loc is not None else 0.52) + 0.003
        pts.append((-0.338, y, z))
    # front arc (right -> left), nose-most at centreline
    for i in range(11):
        th = lerp(math.pi, 0.0, i / 10)
        x = 0.338 * math.cos(th)
        y = -1.870 - 0.082 * math.sin(th)
        loc, _ = top_hit(bvh, x, y)
        z = (loc.z if loc is not None else 0.46) + 0.003
        pts.append((x, y, z))
    # left side, front -> rear
    for i in range(10):
        y = lerp(-1.870, -1.560, i / 9)
        loc, _ = top_hit(bvh, 0.338, y)
        z = (loc.z if loc is not None else 0.52) + 0.003
        pts.append((0.338, y, z))
    for i in range(7):
        t = i / 6
        x = lerp(0.338, 0.560, t)
        y = lerp(-1.560, -1.480, t)
        loc, _ = top_hit(bvh, x, y)
        z = (loc.z if loc is not None else 0.62) + 0.003
        pts.append((x, y, z))
    for i in range(13):
        y = lerp(-1.480, -0.800, i / 12)
        loc, _ = top_hit(bvh, 0.560, y)
        z = (loc.z if loc is not None else 0.80) + 0.003
        pts.append((0.560, y, z))
    # rear edge across the cowl
    for i in range(1, 12):
        x = lerp(0.560, -0.560, i / 12)
        loc, _ = top_hit(bvh, x, -0.800)
        z = (loc.z if loc is not None else 0.82) + 0.003
        pts.append((x, -0.800, z))
    c = polyline_curve("Hood_Seam", pts, 0.0035, col, M["Door_Seam"], cyclic=True)
    c["assembly"] = "trim"
    return c


# ----------------------------------------------------------------------------
# License plates (front + rear, real 440 x 140 mm tablet)
#
# The mesh only carries the plate shape: Godot swaps Plate_Base for the number
# texture (CarPlate) and tools/export_vehicles.py gives Plate_* a planar 0..1 UV.
# y = outermost surface inside the plate rectangle (rear tail panel +2.183 /
# front centre grille slats -2.193) + 11 mm (10 mm plate + 6 mm air gap).
# ----------------------------------------------------------------------------
def build_plates(M):
    col = COL["trim"]
    mat = M["Plate_Base"]
    rear = make_box("Plate_Rear", (0.44, 0.010, 0.14), (0.0, 2.194, 0.455), col, mat, bevel=0.004, segs=2)
    rear["assembly"] = "plate"
    front = make_box("Plate_Front", (0.44, 0.010, 0.14), (0.0, -2.204, 0.27), col, mat, bevel=0.004, segs=2)
    front["assembly"] = "plate"
