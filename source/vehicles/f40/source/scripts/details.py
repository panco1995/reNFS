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
        return Vector((x, -2.187, z)), Vector((0, -1, 0))
    return loc, nrm


def rear_hit(bvh, x, z):
    loc, nrm, idx, dist = bvh.ray_cast(Vector((x, 4.0, z)), Vector((0, -1, 0)))
    if loc is None:
        return Vector((x, 2.187, z)), Vector((0, 1, 0))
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


def side_wedge(bvh, name, sx, y0, y1, z0, z1, h0, h1, offset, mat, col, nu=14, nv=6):
    """Tapered side panel: half-height h0 at y0 growing to h1 at y1."""
    def fn(u01, v01):
        u = u01
        v = 2.0 * v01 - 1.0
        y = lerp(y0, y1, u)
        zc = lerp(z0, z1, u)
        h = lerp(h0, h1, u)
        z = zc + h * v
        loc, nrm = side_hit(bvh, sx, y, z)
        x = loc.x if loc is not None else sx * 0.90
        return Vector((x + sx * offset, y, z))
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
HL_CX, HL_CY = 0.690, -1.885      # lamp centre in plan (front view: x 0.55..0.88)
HL_ANG = math.radians(16.0)       # long axis raked along the fender corner
HL_RL, HL_RW = 0.136, 0.100       # half length / half width of the cover
HL_P = 10.0                       # superellipse exponent of the cover outline (boxy)


def _hl_xy(a, b, sx):
    """(a, b) in the lamp's own frame -> plan-view (x, y) on side sx."""
    c, s = math.cos(HL_ANG), math.sin(HL_ANG)
    return sx * (HL_CX + a * s + b * c), HL_CY + a * c - b * s


def _hl_patch(bvh, name, sx, ca, cb, ra, rb, off, mat, col, nu=16, nv=16, p=HL_P):
    def fn(u01, v01):
        u, v = 2 * u01 - 1, 2 * v01 - 1
        aa, bb = rounded_rect_uv(u, v, ca, cb, ra, rb, p=p)
        xx, yy = _hl_xy(aa, bb, sx)
        loc, nrm = top_hit(bvh, xx, yy)
        z = loc.z if loc is not None else 0.55
        return Vector((xx, yy, z + off))
    return grid_mesh(name, fn, nu, nv, col, mat, outward_hint=(0, 0, 1))


def _hl_ring_pts(bvh, sx, ca, cb, ra, rb, off, n=64, p=HL_P):
    pts = []
    for i in range(n):
        ang = 2 * math.pi * i / n
        cc, ss = math.cos(ang), math.sin(ang)
        k = max(abs(cc), abs(ss))
        aa, bb = rounded_rect_uv(cc / k, ss / k, ca, cb, ra, rb, p=p)
        xx, yy = _hl_xy(aa, bb, sx)
        loc, nrm = top_hit(bvh, xx, yy)
        z = loc.z if loc is not None else 0.55
        pts.append(Vector((xx, yy, z + off)))
    return pts


def build_headlights(M, bvh):
    col = COL["lights"]
    for sx, side in ((1, "L"), (-1, "R")):
        # thin black seal around the flush cover
        gpts = _hl_ring_pts(bvh, sx, 0.0, 0.0, HL_RL * 0.92, HL_RW * 0.94, 0.0025, 72)
        _asm(polyline_curve(f"Headlight_{side}_Gasket", gpts, 0.0060, col,
                            M["Rubber_Trim"], cyclic=True, bevel_res=3), "lights")

        # dark recessed housing and clear cover lens (slightly domed)
        _asm(_hl_patch(bvh, f"Headlight_{side}_Housing", sx, 0.0, 0.0,
                       HL_RL * 0.90, HL_RW * 0.92, 0.005, M["Headlight_Housing"],
                       col, nu=22, nv=18), "lights")

        def lens_fn(u01, v01, sx=sx):
            u, v = 2 * u01 - 1, 2 * v01 - 1
            aa, bb = rounded_rect_uv(u, v, 0.0, 0.0, HL_RL * 0.87, HL_RW * 0.89, p=HL_P)
            xx, yy = _hl_xy(aa, bb, sx)
            loc, nrm = top_hit(bvh, xx, yy)
            z = loc.z if loc is not None else 0.55
            edge = min(1.0, (abs(u) ** 3 + abs(v) ** 3) ** (1.0 / 3.0))
            dome = 0.009 * (1.0 - edge ** 2)
            return Vector((xx, yy, z + 0.011 + dome))
        lens = grid_mesh(f"Headlight_{side}_Lens", lens_fn, 26, 22, col,
                         M["Headlight_Lens"], outward_hint=(0, 0, 1))
        _asm(lens, "lights")

        # twin square lamp units behind the lens (front view: two grey squares per pod)
        units = [("Low", -0.050, 0.002, 0.052, 0.050, 0.008, 0.009),
                 ("High", 0.058, 0.002, 0.046, 0.048, 0.008, 0.009)]
        for tag, ua, ub, ura, urb, off_ref, off_em in units:
            _asm(_hl_patch(bvh, f"Headlight_{side}_{tag}_Reflector", sx, ua, ub,
                           ura, urb, off_ref, M["Headlight_Reflector"], col, nu=14, nv=16,
                           p=6.0), "lights")
            _asm(_hl_patch(bvh, f"Headlight_{side}_{tag}_Emitter", sx, ua, ub,
                           ura * 0.52, urb * 0.54, off_em, M["Headlight_Projector"],
                           col, nu=10, nv=12, p=6.0), "lights")
            rpts = _hl_ring_pts(bvh, sx, ua, ub, ura + 0.002, urb + 0.002, 0.0075, 44, p=6.0)
            _asm(polyline_curve(f"Headlight_{side}_{tag}_Ring", rpts, 0.0038, col,
                                M["Chrome"], cyclic=True, bevel_res=2), "lights")


# ----------------------------------------------------------------------------
# Front bumper: centre + side intakes, slats, chin splitter, corner markers
# ----------------------------------------------------------------------------
def build_front(M, bvh):
    col = COL["front"]
    col_l = COL["lights"]

    # wide centre radiator intake (reference front view: x +-0.50, z 0.12..0.27)
    # The nose ridge (where the front face turns up into the bonnet) sits at
    # z = 0.180 on the centreline; keeping the opening under z = 0.272 leaves
    # the whole frame on the raked nose face so the ray cast from -Y does not
    # land back on the bonnet top.
    # Offsets sit 3 mm further out than the other intakes: the nose plan-view
    # corner starts to curve back at |x| = 0.45, and the chord sag of the grid
    # at the frame's lower corners (grid cells 20 mm wide there) buried it in
    # the shell by 0.8 mm - a red sliver poked through the black frame.
    front_patch(bvh, "Front_Intake_Center_Frame", 0.0, 0.230, 0.500, 0.072, 0.008,
                M["Trim_Black"], col, nu=22, nv=8)["assembly"] = "front"
    front_patch(bvh, "Front_Intake_Center_Mesh", 0.0, 0.230, 0.474, 0.056, 0.012,
                M["Intake_Dark"], col, nu=22, nv=7)["assembly"] = "front"
    for k, zz in enumerate((0.186, 0.230, 0.274)):
        front_slat(bvh, f"Front_Intake_Center_Slat_{k + 1}", 0.0, zz, 0.452, 0.0085,
                   M["Intake_Slat"], col, nu=20, base=0.014)["assembly"] = "front"

    # two smaller brake / oil-cooler intakes either side of the nose
    for sx, side in ((1, "L"), (-1, "R")):
        front_patch(bvh, f"Front_Intake_{side}_Frame", sx * 0.732, 0.226, 0.112, 0.062, 0.005,
                    M["Trim_Black"], col, nu=16, nv=8)["assembly"] = "front"
        front_patch(bvh, f"Front_Intake_{side}_Mesh", sx * 0.732, 0.226, 0.094, 0.046, 0.009,
                    M["Intake_Dark"], col, nu=16, nv=7)["assembly"] = "front"
        for k, zz in enumerate((0.192, 0.260)):
            front_slat(bvh, f"Front_Intake_{side}_Slat_{k + 1}", sx * 0.732, zz,
                       0.082, 0.0075, M["Intake_Slat"], col, nu=14)["assembly"] = "front"
        # tall narrow amber side markers wrapping the front bumper corners
        # (reference front view: x 0.85..0.89, z 0.19..0.33)
        side_patch(bvh, f"SideMarker_{side}_Frame", sx, -1.720, 0.260, 0.034, 0.084, 0.004,
                   M["Trim_Black"], col_l, nu=12, nv=6)["assembly"] = "lights"
        side_patch(bvh, f"SideMarker_{side}_Lens", sx, -1.720, 0.260, 0.026, 0.074, 0.007,
                   M["Indicator_Amber"], col_l, nu=12, nv=6)["assembly"] = "lights"

    # low protruding chin splitter wrapping the nose
    half = [(0.0, -2.194), (0.30, -2.188), (0.52, -2.158), (0.660, -2.074),
            (0.762, -1.972), (0.822, -1.862), (0.786, -1.830), (0.640, -1.944),
            (0.420, -2.040), (0.0, -2.074)]
    loop = half + [(-x, y) for (x, y) in reversed(half[1:])]
    plate = extrude_polygon("Front_Lip_Spoiler", loop, 0.098, 0.126, Matrix.Identity(4),
                            col, M["Trim_Black"], bevel=0.006, segs=2)
    plate["assembly"] = "front"


# ----------------------------------------------------------------------------
# Side details: skirts, side intakes, door seams, handles, fuel door, wipers
# ----------------------------------------------------------------------------
def build_side_details(M, bvh):
    col_aero = COL["aero"]
    col_trim = COL["trim"]

    for sx, side in ((1, "L"), (-1, "R")):
        # thin black lower rocker strip along the sill (reference keeps the
        # rocker body-coloured with only a narrow dark lip at the bottom edge)
        sk = side_patch(bvh, f"SideSkirt_{side}", sx, 0.110, 0.128, 0.760, 0.016, 0.012,
                        M["Trim_Black"], col_aero, nu=28, nv=6)
        sk["assembly"] = "aero"

        # upper side intake behind the door, under the beltline (reference side
        # view: y 0.47 -> 0.69, mouth 0.13 tall at z 0.60..0.73)
        side_wedge(bvh, f"SideIntake_{side}_Frame", sx, 0.468, 0.692, 0.674, 0.664,
                   0.006, 0.070, 0.004, M["Trim_Black"], col_aero, nu=16, nv=6)["assembly"] = "aero"
        side_wedge(bvh, f"SideIntake_{side}_Mesh", sx, 0.494, 0.676, 0.672, 0.664,
                   0.004, 0.056, 0.007, M["Intake_Dark"], col_aero, nu=16, nv=6)["assembly"] = "aero"
        # lower scallop feeding the engine bay ahead of the rear wheel arch
        # (reference: point at y 0.47, mouth at y 0.80 spanning z 0.25..0.41)
        side_wedge(bvh, f"SideIntakeLower_{side}_Frame", sx, 0.468, 0.795, 0.346, 0.330,
                   0.006, 0.082, 0.004, M["Trim_Black"], col_aero, nu=16, nv=6)["assembly"] = "aero"
        side_wedge(bvh, f"SideIntakeLower_{side}_Mesh", sx, 0.494, 0.778, 0.344, 0.330,
                   0.004, 0.066, 0.007, M["Intake_Dark"], col_aero, nu=16, nv=6)["assembly"] = "aero"

        # horizontal black side molding from the front arch to the rear arch
        # (reference side view: constant z = 0.458 line across door + quarter)
        mo = side_patch(bvh, f"SideMolding_{side}", sx, 0.075, 0.458, 0.850, 0.0055, 0.002,
                        M["Door_Seam"], col_trim, nu=30, nv=3)
        mo["assembly"] = "trim"

        # door shut seams: straight front edge, curved rear edge (the reference
        # door leans forward toward the sill) and a low bottom seam at z = 0.225
        DOOR_Z_BOT, DOOR_Z_TOP = 0.225, 0.742
        pts = []
        for i in range(17):
            z = lerp(DOOR_Z_BOT, DOOR_Z_TOP, i / 16)
            loc, nrm = side_hit(bvh, sx, -0.650, z)
            x = loc.x if loc is not None else sx * 0.90
            pts.append((x + sx * 0.004, -0.650, z))
        c = polyline_curve(f"DoorSeam_{side}_Front", pts, 0.0045, col_trim, M["Door_Seam"])
        c["assembly"] = "trim"
        rear_curve = [(0.500, 0.744), (0.494, 0.700), (0.486, 0.640), (0.474, 0.580),
                      (0.458, 0.520), (0.436, 0.460), (0.406, 0.400), (0.368, 0.345),
                      (0.322, 0.295), (0.272, 0.252), (0.232, 0.228)]
        pts = []
        for (yy, z) in rear_curve:
            loc, nrm = side_hit(bvh, sx, yy, z)
            x = loc.x if loc is not None else sx * 0.90
            pts.append((x + sx * 0.004, yy, z))
        c = polyline_curve(f"DoorSeam_{side}_Rear", pts, 0.0045, col_trim, M["Door_Seam"])
        c["assembly"] = "trim"
        pts = []
        for i in range(14):
            y = lerp(-0.650, 0.235, i / 13)
            loc, nrm = side_hit(bvh, sx, y, DOOR_Z_BOT)
            x = loc.x if loc is not None else sx * 0.90
            pts.append((x + sx * 0.004, y, DOOR_Z_BOT))
        c = polyline_curve(f"DoorSeam_{side}_Bottom", pts, 0.0045, col_trim, M["Door_Seam"])
        c["assembly"] = "trim"

        # flush black door handle near the rear of the door
        loc, _ = side_hit(bvh, sx, 0.360, 0.660)
        hx = (loc.x if loc is not None else sx * 0.90) + sx * 0.009
        h = make_box(f"DoorHandle_{side}", (0.020, 0.135, 0.030), (hx, 0.360, 0.660),
                     col_trim, M["Trim_Black"], bevel=0.009, segs=2)
        h["assembly"] = "trim"

        # four vertical engine-bay vent slots on the rear quarter panel
        for k in range(4):
            yy = 1.800 + k * 0.052
            sl = side_patch(bvh, f"QuarterVent_{side}_{k + 1}", sx, yy, 0.660, 0.014, 0.128,
                            0.004, M["Intake_Dark"], col_aero, nu=4, nv=10)
            sl["assembly"] = "aero"

    # round racing fuel filler on the right rear quarter, behind the side intake
    side_patch(bvh, "FuelDoor_Cap", -1, 1.470, 0.640, 0.062, 0.062, 0.004,
               M["Paint_Red"], col_trim, nu=16, nv=12)["assembly"] = "trim"
    pts = []
    for i in range(33):
        a = 2 * math.pi * i / 32
        yy = 1.470 + 0.068 * math.cos(a)
        zz = 0.640 + 0.068 * math.sin(a)
        loc, nrm = side_hit(bvh, -1, yy, zz)
        x = loc.x if loc is not None else -0.90
        pts.append((x - 0.005, yy, zz))
    c = polyline_curve("FuelDoor_Seam", pts, 0.0035, col_trim, M["Door_Seam"])
    c["assembly"] = "trim"

    # two windscreen wipers parked on the glass, conforming to the canopy
    import body as body_mod
    for sx, side in ((1, "L"), (-1, "R")):
        piv = body_mod.canopy_point(-0.876, sx * 0.60, 0.010)
        tip = body_mod.canopy_point(-0.828, sx * 0.16, 0.015)
        mid = (piv + tip) * 0.5 + Vector((0, 0.004, 0.007))
        arm = polyline_curve(f"Wiper_{side}_Arm", [piv, mid, tip], 0.0060, col_trim,
                             M["Trim_Black"], bevel_res=2)
        arm["assembly"] = "trim"
        # blades rest on the glass just above the cowl trim (follow the base line)
        b0 = body_mod.canopy_point(body_mod.ws_base_y(0.50) + 0.036, sx * 0.50, 0.019)
        b1 = body_mod.canopy_point(body_mod.ws_base_y(0.34) + 0.034, sx * 0.34, 0.019)
        b2 = body_mod.canopy_point(body_mod.ws_base_y(0.12) + 0.030, sx * 0.12, 0.019)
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
                        (sx * 0.892, -0.548, 0.744), col, M["Trim_Black"], bevel=0.009, segs=2)
        base["assembly"] = "mirrors"
        arm = rod_between(f"Mirror_{side}_Stalk", (sx * 0.896, -0.550, 0.756),
                          (sx * 0.934, -0.566, 0.838), 0.014, col, M["Trim_Black"], segments=18)
        arm["assembly"] = "mirrors"
        housing = make_box(f"Mirror_{side}_Housing", (0.086, 0.132, 0.110),
                           (sx * 0.946, -0.572, 0.862), col, M["Paint_Red"],
                           bevel=0.030, segs=3)
        housing["assembly"] = "mirrors"
        bezel = make_box(f"Mirror_{side}_Bezel", (0.072, 0.014, 0.094),
                         (sx * 0.946, -0.504, 0.862), col, M["Trim_Black"],
                         bevel=0.014, segs=2)
        bezel["assembly"] = "mirrors"
        glass = make_box(f"Mirror_{side}_Glass", (0.060, 0.006, 0.080),
                         (sx * 0.946, -0.497, 0.862), col, M["Mirror_Glass"],
                         bevel=0.006, segs=1)
        glass["assembly"] = "mirrors"


# ----------------------------------------------------------------------------
# Engine lid louvre grille + signature high rear wing
# ----------------------------------------------------------------------------
def canopy_patch(name, y0, y1, th_fn, off, mat, col, nu=22, nv=8):
    """Patch laid on the greenhouse skin: y in [y0, y1], |t| <= th_fn(y)."""
    import body as body_mod

    def fn(u01, v01):
        y = lerp(y0, y1, v01)
        th = th_fn(y)
        t = lerp(-th, th, u01)
        return body_mod.canopy_point(y, t, off)

    return grid_mesh(name, fn, nu, nv, col, mat, outward_hint=(0, 0.35, 0.9))


def build_engine_lid_and_wing(M, bvh):
    col_aero = COL["aero"]
    col_wing = COL["wing"]

    # black slatted engine cover seen through the backlight (reference top and
    # rear views: the louvre panel fills the hatch, the deck behind stays red).
    # The backlight now runs the whole fastback to y = 1.44, so the louvres do too.
    canopy_patch("EngineLid_Grille_Frame", 0.580, 1.340, lambda y: 0.720, -0.006,
                 M["Trim_Black"], col_aero, nu=22, nv=30)["assembly"] = "aero"
    canopy_patch("EngineLid_Grille_Mesh", 0.600, 1.320, lambda y: 0.690, -0.010,
                 M["Intake_Dark"], col_aero, nu=22, nv=30)["assembly"] = "aero"
    for k in range(19):
        cy = 0.626 + k * 0.0370
        s = canopy_patch(f"EngineLid_Grille_Slat_{k + 1}", cy - 0.012, cy + 0.012,
                         lambda y: 0.650, -0.002, M["Intake_Slat"], col_aero, nu=22, nv=3)
        s["assembly"] = "aero"

    # high-mounted fixed wing: cambered blade carried by two tall endplates that
    # drop onto the rear fenders (no inboard uprights in the reference rear view).
    # Side profile: endplate leading edge runs 0.90 at y = 1.70, 1.04 at 1.80,
    # 1.08 at 1.90 up to 1.128 at the tail; blade top holds 1.114 to the tip.
    blade_prof = [(1.822, 1.022), (1.880, 1.040), (1.980, 1.078), (2.090, 1.108),
                  (2.186, 1.122), (2.190, 1.104), (2.090, 1.090), (1.980, 1.058),
                  (1.880, 1.014), (1.824, 1.002)]
    blade = extrude_polygon("RearWing_Blade", blade_prof, -0.782, 0.782, yz_frame(0.0),
                            col_wing, M["Paint_Red"], bevel=0.008, segs=2)
    blade["assembly"] = "rear_wing"
    end_prof = [(1.660, 0.842), (1.700, 0.902), (1.750, 0.978), (1.800, 1.038),
                (1.860, 1.066), (1.930, 1.088), (2.010, 1.110), (2.086, 1.120),
                (2.166, 1.120), (2.196, 1.102), (2.190, 0.884), (2.120, 0.862),
                (2.020, 0.838), (1.880, 0.836), (1.740, 0.838), (1.660, 0.838)]
    for sx, side in ((1, "L"), (-1, "R")):
        ep = extrude_polygon(f"RearWing_Endplate_{side}", end_prof, -0.013, 0.013,
                             yz_frame(sx * 0.790), col_wing, M["Paint_Red"],
                             bevel=0.004, segs=2)
        ep["assembly"] = "rear_wing"


# ----------------------------------------------------------------------------
# Tail lights, rear valance, diffuser and twin central exhaust
# ----------------------------------------------------------------------------
def build_rear(M, bvh):
    col_l = COL["lights"]
    col_d = COL["diffuser"]
    col_e = COL["exhaust"]

    # full-width black tail panel between 0.51 and 0.79 (plain mesh, no lettering)
    rear_patch(bvh, "Rear_TailPanel_Upper", 0.0, 0.650, 0.840, 0.136, 0.004,
               M["Trim_Black"], col_l, nu=28, nv=10)["assembly"] = "lights"
    rear_patch(bvh, "Rear_TailPanel_Mesh", 0.0, 0.650, 0.270, 0.056, 0.007,
               M["Intake_Dark"], col_l, nu=18, nv=8)["assembly"] = "lights"

    # four round tail lamps (amber outer pair doubles as the rear indicators) +
    # small clear reverse lamps inboard
    for sx, side in ((1, "L"), (-1, "R")):
        for tag, lx, rad, lens_mat in (("Outer", 0.720, 0.076, M["Indicator_Amber"]),
                                       ("Inner", 0.530, 0.060, M["Tail_Red"])):
            x = sx * lx
            loc, _ = rear_hit(bvh, x, 0.650)
            yb = loc.y if loc is not None else 2.187
            back = make_cylinder(f"TailLight_{side}_{tag}_Frame", rad + 0.014, 0.020,
                                 (x, yb + 0.006, 0.650), col_l, M["Trim_Black"],
                                 axis="Y", segments=40)
            back["assembly"] = "lights"
            bez = make_cylinder(f"TailLight_{side}_{tag}_Bezel", rad + 0.007, 0.022,
                                (x, yb + 0.010, 0.650), col_l, M["Chrome"],
                                axis="Y", segments=40, bevel=0.003)
            bez["assembly"] = "lights"
            lens = make_cylinder(f"TailLight_{side}_{tag}_Lens", rad, 0.018,
                                 (x, yb + 0.016, 0.650), col_l, lens_mat,
                                 axis="Y", segments=40, bevel=0.004)
            lens["assembly"] = "lights"
        # clear reverse lamp between the inner lamp and the centre mesh
        xr = sx * 0.380
        loc, _ = rear_hit(bvh, xr, 0.650)
        yb = loc.y if loc is not None else 2.187
        rev_ring = make_cylinder(f"TailLight_{side}_Reverse_Bezel", 0.026, 0.018,
                                 (xr, yb + 0.008, 0.650), col_l, M["Chrome"],
                                 axis="Y", segments=28)
        rev_ring["assembly"] = "lights"
        rev = make_cylinder(f"TailLight_{side}_Reverse_Lens", 0.020, 0.016,
                            (xr, yb + 0.014, 0.650), col_l, M["Tail_Clear"],
                            axis="Y", segments=28)
        rev["assembly"] = "lights"

    # black exhaust housing in the bumper centre (reference: x +-0.17, z 0.22..0.37)
    rear_patch(bvh, "Rear_Valance_Panel", 0.0, 0.293, 0.168, 0.073, 0.005,
               M["Trim_Black"], col_d, nu=18, nv=8)["assembly"] = "rear_diffuser"

    # diffuser ramp + five fins
    diff_prof = [(1.900, 0.078), (2.198, 0.100), (2.198, 0.170), (1.900, 0.140)]
    ramp = extrude_polygon("Rear_Diffuser_Lip", diff_prof, -0.690, 0.690, yz_frame(0.0),
                           col_d, M["Carbon_Matte"], bevel=0.007, segs=2)
    ramp["assembly"] = "rear_diffuser"
    for k, xx in enumerate((-0.552, -0.276, 0.0, 0.276, 0.552)):
        fin = make_box(f"Rear_Diffuser_Fin_{k + 1}", (0.016, 0.215, 0.088),
                       (xx, 2.060, 0.128), col_d, M["Carbon_Matte"], bevel=0.004, segs=1,
                       rot=(deg(-12.0), 0, 0))
        fin["assembly"] = "rear_diffuser"

    # three central round exhaust tips, nearly touching (x = -0.10 / 0 / +0.10)
    for tag, xx in (("L", -0.100), ("C", 0.0), ("R", 0.100)):
        tip = make_cylinder(f"Exhaust_{tag}_Tip", 0.048, 0.115, (xx, 2.158, 0.293),
                            col_e, M["Chrome"], axis="Y", segments=36, bevel=0.004)
        tip["assembly"] = "exhaust"
        inner = make_cylinder(f"Exhaust_{tag}_Throat", 0.038, 0.110, (xx, 2.163, 0.293),
                              col_e, M["Intake_Dark"], axis="Y", segments=32)
        inner["assembly"] = "exhaust"
        pipe = make_cylinder(f"Exhaust_{tag}_Pipe", 0.030, 0.620, (xx, 1.790, 0.293),
                             col_e, M["Aluminum_Satin"], axis="Y", segments=24)
        pipe["assembly"] = "exhaust"
        hang = make_box(f"Exhaust_{tag}_Hanger", (0.030, 0.060, 0.045),
                        (xx, 1.520, 0.304), col_e, M["Aluminum_Satin"], bevel=0.006, segs=1)
        hang["assembly"] = "exhaust"


def build_chassis(M):
    col = COL["chassis"]
    # the floor pan is at z = 0.070 (see body.py body_half_section); the tray
    # hangs just under it, inboard of the visible sill so it reads as underbody
    floor = make_box("Chassis_Undertray", (1.58, 3.90, 0.014), (0.0, -0.02, 0.068),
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

    def add(x, y, fallback):
        loc, _ = top_hit(bvh, x, y)
        z = (loc.z if loc is not None else fallback) + 0.003
        pts.append((x, y, z))

    # right side, cowl -> rear of headlight
    for i in range(13):
        add(-0.520, lerp(-0.930, -1.680, i / 12), 0.80)
    # diagonal inboard of the right headlight
    for i in range(7):
        t = i / 6
        add(lerp(-0.520, -0.360, t), lerp(-1.680, -1.800, t), 0.62)
    # straight run to the nose arc
    for i in range(10):
        add(-0.360, lerp(-1.800, -1.990, i / 9), 0.50)
    # front arc (right -> left), nose-most at centreline
    for i in range(11):
        th = lerp(math.pi, 0.0, i / 10)
        x = 0.360 * math.cos(th)
        y = -1.990 - 0.032 * math.sin(th)
        add(x, y, 0.44)
    # left side, front -> rear
    for i in range(10):
        add(0.360, lerp(-1.990, -1.800, i / 9), 0.50)
    for i in range(7):
        t = i / 6
        add(lerp(0.360, 0.520, t), lerp(-1.800, -1.680, t), 0.62)
    for i in range(13):
        add(0.520, lerp(-1.680, -0.930, i / 12), 0.80)
    # rear edge across the cowl
    for i in range(1, 12):
        add(lerp(0.520, -0.520, i / 12), -0.930, 0.82)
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
def build_plates(M, bvh):
    col = COL["trim"]
    mat = M["Plate_Base"]
    # rear: 400 x 110 mm tablet under the exhaust housing, clear of the diffuser
    rear = make_box("Plate_Rear", (0.40, 0.010, 0.11), (0.0, 2.203, 0.210), col, mat,
                    bevel=0.004, segs=2)
    rear["assembly"] = "plate"
    # front: sits on the centre intake slats instead of floating ahead of the nose
    loc, _ = front_hit(bvh, 0.0, 0.230)
    front = make_box("Plate_Front", (0.40, 0.010, 0.11), (0.0, loc.y - 0.026, 0.232),
                     col, mat, bevel=0.004, segs=2)
    front["assembly"] = "plate"

def build_hood_vents(M, bvh):
    """Two small triangular NACA vents on the bonnet (reference front / 3/4 views)."""
    col = COL["aero"]
    for sx, side in ((1, "L"), (-1, "R")):
        xc = sx * 0.310

        def fn(u01, v01, xc=xc):
            u = u01                      # 0 = rear edge, 1 = forward apex
            y = lerp(-1.440, -1.585, u)
            hw = 0.050 * (1.0 - u)
            x = xc + hw * (2.0 * v01 - 1.0)
            loc, _ = top_hit(bvh, x, y)
            z = (loc.z if loc is not None else 0.70) + 0.004
            return Vector((x, y, z))

        v = grid_mesh(f"HoodVent_{side}", fn, 14, 6, col, M["Intake_Dark"],
                      outward_hint=(0, 0, 1))
        v["assembly"] = "aero"
