"""Body shell, wheel arches, greenhouse, glazing and roof details (F40 rebuild)."""
import bpy
import math
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree
from lib import (COL, deg, clamp, lerp, hermite, catmull_chain, new_mesh,
                 ensure_outward, add_bevel, shade, apply_boolean_diff, apply_boolean,
                 normalize_materials, make_cylinder, grid_mesh, polyline_curve,
                 frame_matrix, extrude_polygon, make_box)

# ----------------------------------------------------------------------------
# Published F40 dimensions (metres, +X left (L) / -X right (R), Y length front = -Y, Z up)
# 4.358 x 1.972 x 1.124 m; wheelbase 2.450 m; tracks 1.591 / 1.606 m
# ----------------------------------------------------------------------------
Y_FRONT = -2.187
Y_REAR = 2.187
# Reference six-view sheet (4374 mm overall, 1985 mm wide, 1120 mm high, 2450 mm
# wheelbase): the axles sit back of centre - front overhang 1044 mm, rear 858 mm.
FRONT_AXLE = dict(y=-1.143, z=0.322, cx=0.7955, R=0.322, W=0.235, rimR=0.216, arch=0.352)
REAR_AXLE = dict(y=1.307, z=0.333, cx=0.8030, R=0.333, W=0.335, rimR=0.220, arch=0.366)

# (y, half-width, shoulder z, centerline z, fender-crest z, sill z)
#
# Re-measured off the six-view sheet with the ground at the tyre contact patch
# (the first pass used the sill as the ground and came out 7% tall): the nose is
# a 0.18 m high blade, the bonnet climbs to a crest of 0.80 just ahead of the
# cowl, the waist at the doors is 0.915 between 0.992 front fenders and 0.986
# rear haunches, the rear deck flank band rides a uniform ~50 mm under the
# fastback glass edge (0.90 at y = 0.95, 0.87 at y = 1.307) and slides to a flat
# 0.84 tail with no crest of its own.  The sill
# (the bottom edge of the side seen in profile) sits at 0.112 under the cabin;
# the floor pan is 42 mm lower and hidden behind it.
BODY_TABLE = [
    (-2.187, 0.450, 0.150, 0.176, 0.180, 0.114),
    (-2.100, 0.600, 0.300, 0.395, 0.407, 0.148),
    (-2.040, 0.745, 0.360, 0.446, 0.458, 0.143),
    (-1.940, 0.815, 0.420, 0.497, 0.509, 0.132),
    (-1.840, 0.855, 0.465, 0.543, 0.555, 0.122),
    (-1.740, 0.892, 0.510, 0.589, 0.601, 0.115),
    (-1.640, 0.918, 0.550, 0.629, 0.641, 0.112),
    (-1.540, 0.944, 0.585, 0.665, 0.677, 0.112),
    (-1.440, 0.970, 0.615, 0.695, 0.707, 0.112),
    (-1.340, 0.980, 0.640, 0.721, 0.733, 0.112),
    (-1.240, 0.988, 0.660, 0.741, 0.753, 0.112),
    (-1.143, 0.992, 0.675, 0.756, 0.768, 0.112),
    (-1.040, 0.985, 0.690, 0.767, 0.779, 0.112),
    (-0.940, 0.978, 0.705, 0.787, 0.799, 0.112),
    (-0.840, 0.970, 0.710, 0.777, 0.789, 0.112),
    (-0.740, 0.962, 0.715, 0.760, 0.769, 0.112),
    (-0.640, 0.955, 0.720, 0.750, 0.753, 0.112),
    (-0.500, 0.940, 0.730, 0.766, 0.775, 0.112),
    (-0.350, 0.922, 0.740, 0.782, 0.790, 0.112),
    (-0.200, 0.916, 0.745, 0.790, 0.798, 0.112),
    (0.000, 0.915, 0.752, 0.798, 0.806, 0.112),
    (0.200, 0.916, 0.758, 0.804, 0.812, 0.112),
    (0.350, 0.918, 0.764, 0.811, 0.819, 0.112),
    (0.500, 0.920, 0.770, 0.822, 0.830, 0.112),
    (0.650, 0.940, 0.778, 0.840, 0.848, 0.112),
    (0.750, 0.952, 0.785, 0.856, 0.864, 0.112),
    (0.850, 0.962, 0.792, 0.880, 0.888, 0.111),
    (0.900, 0.966, 0.796, 0.890, 0.897, 0.111),
    (0.950, 0.970, 0.800, 0.892, 0.899, 0.110),
    (1.000, 0.974, 0.804, 0.890, 0.897, 0.110),
    (1.050, 0.977, 0.808, 0.886, 0.893, 0.111),
    (1.150, 0.982, 0.815, 0.876, 0.883, 0.112),
    (1.307, 0.986, 0.820, 0.862, 0.869, 0.114),
    (1.450, 0.984, 0.818, 0.844, 0.850, 0.118),
    (1.600, 0.966, 0.810, 0.840, 0.846, 0.124),
    (1.750, 0.938, 0.800, 0.836, 0.840, 0.132),
    (1.900, 0.935, 0.790, 0.836, 0.840, 0.142),
    (2.050, 0.905, 0.780, 0.838, 0.842, 0.152),
    (2.187, 0.870, 0.770, 0.840, 0.844, 0.162),
]
_BY = [r[0] for r in BODY_TABLE]
_BW = [r[1] for r in BODY_TABLE]
_BZS = [r[2] for r in BODY_TABLE]
_BZC = [r[3] for r in BODY_TABLE]
_BZF = [r[4] for r in BODY_TABLE]
_BZB = [r[5] for r in BODY_TABLE]

# (y, half-width, base z, roof/top z)
#
# Greenhouse per the reference side profile: windscreen base at y = -0.90 on the
# centreline (the cowl only sweeps back to -0.73 at the A-pillar feet, handled by
# WS_BASE_SWEEP, so the front view keeps a near-flat screen base right into the
# lower corners), flat roof at 1.120 from y = 0.15 to 0.30, then one continuous
# fastback: the backlight and its painted surround slide down to 0.86 at y = 1.57
# and dive steeply under the flat engine deck (0.84) so the junction is a crisp
# lip instead of two nearly coincident surfaces.
# The canopy - not the body shell - carries the whole rear silhouette; the shell
# top is held ~20 mm under the canopy's glass edge line so the buttress shoulders
# flank the glass instead of rising over it.  Base z sits ~15 mm inside the body
# top at the canopy side so the skin edge is buried in the shoulder.
CANOPY_TABLE = [
    (-0.920, 0.555, 0.770, 0.782),
    (-0.850, 0.598, 0.772, 0.792),
    (-0.750, 0.640, 0.774, 0.833),
    (-0.650, 0.672, 0.776, 0.878),
    (-0.550, 0.692, 0.778, 0.922),
    (-0.450, 0.706, 0.780, 0.962),
    (-0.350, 0.712, 0.782, 1.006),
    (-0.250, 0.712, 0.784, 1.049),
    (-0.150, 0.710, 0.786, 1.080),
    (-0.050, 0.706, 0.788, 1.110),
    (0.050, 0.700, 0.788, 1.119),
    (0.150, 0.694, 0.788, 1.120),
    (0.300, 0.686, 0.788, 1.120),
    (0.450, 0.672, 0.787, 1.116),
    (0.550, 0.658, 0.786, 1.104),
    (0.650, 0.640, 0.784, 1.092),
    (0.750, 0.615, 0.781, 1.078),
    (0.850, 0.585, 0.778, 1.050),
    (0.930, 0.558, 0.775, 1.036),
    (1.000, 0.545, 0.772, 1.017),
    (1.100, 0.526, 0.774, 0.994),
    (1.200, 0.506, 0.778, 0.967),
    (1.300, 0.486, 0.782, 0.937),
    (1.400, 0.466, 0.788, 0.910),
    (1.480, 0.450, 0.793, 0.888),
    (1.530, 0.438, 0.797, 0.874),
    (1.570, 0.428, 0.802, 0.856),
    (1.600, 0.420, 0.807, 0.830),
    (1.630, 0.412, 0.812, 0.790),
    (1.650, 0.408, 0.815, 0.760),
]
_CY = [r[0] for r in CANOPY_TABLE]


def body_params(y):
    return (hermite(y, _BY, _BW), hermite(y, _BY, _BZS), hermite(y, _BY, _BZC),
            hermite(y, _BY, _BZF), hermite(y, _BY, _BZB))


def body_half_section(y):
    w, zs, zc, zf, zsil = body_params(y)
    # the floor pan sits 42 mm under the visible sill, hidden behind it so the
    # cockpit pocket can reach down to a realistic foot level
    zfl = max(0.070, zsil - 0.042)
    # widest point of the flank: just under the shoulder, but never below the
    # sill (the thin nose rows have zs - 0.040 < zsil and used to fold the
    # section inside-out, dragging the nose blade down to z = 0.045)
    z_hi = max(zs - 0.040, zsil + 0.010)
    dd = z_hi - zsil
    top_ctl = [
        (0.0, zc),
        (0.22 * w, zc + 0.26 * (zf - zc) - 0.003),
        (0.46 * w, zc + 0.68 * (zf - zc)),
        (0.69 * w, zf),
        (0.865 * w, zs + 0.28 * (zf - zs)),
        (0.972 * w, zs + 0.012),
        (w, z_hi),
    ]
    top = catmull_chain(top_ctl, 3)
    side_ctl = [
        top[-1],
        (w * 0.998, zsil + max(0.30 * dd, dd - 0.065)),
        (w * 0.990, zsil + 0.58 * dd),
        (w * 0.966, zsil + min(0.024, 0.35 * dd)),
        (w * 0.930, zsil + 0.005 * dd),
        (w * 0.862, zsil),
        (w * 0.812, zsil - 0.010),
        (w * 0.782, zfl + 0.006),
        (w * 0.748, zfl),
        (w * 0.68, zfl),
        (0.0, zfl),
    ]
    side = catmull_chain(side_ctl, 2)
    return top + side[1:]


# ----------------------------------------------------------------------------
# Door aperture (shared with details.py: seam curves and the handle hang off the
# same outline and follow the door when it swings)
# ----------------------------------------------------------------------------
DOOR_Y_FRONT = -0.650
DOOR_Z_BOT = 0.225
DOOR_Z_TOP = 0.744
# curved rear edge of the door (bottom -> top); the reference door leans
# forward toward the sill
DOOR_REAR_CURVE = [(0.500, 0.744), (0.494, 0.700), (0.486, 0.640), (0.474, 0.580),
                   (0.458, 0.520), (0.436, 0.460), (0.406, 0.400), (0.368, 0.345),
                   (0.322, 0.295), (0.272, 0.252), (0.232, 0.225)]
# flank slab carved out for the door: from x = 0.70 (inboard of the deepest
# point of the flank inside the outline — the shoulder roll at the front-top
# corner reaches x = 0.733) out past the skin (max 0.954)
DOOR_X_IN = 0.700
DOOR_X_OUT = 1.150
DOOR_HINGE_Z = 0.480


def door_outline_yz():
    """Closed (y, z) outline of the door aperture, counter-clockwise."""
    pts = [(DOOR_Y_FRONT, DOOR_Z_BOT), (DOOR_REAR_CURVE[-1][0], DOOR_Z_BOT)]
    pts += list(reversed(DOOR_REAR_CURVE))
    pts.append((DOOR_REAR_CURVE[0][0], DOOR_Z_TOP))
    pts.append((DOOR_Y_FRONT, DOOR_Z_TOP))
    return pts


# ----------------------------------------------------------------------------
# Hood vent pockets: two triangular NACA recesses in the bonnet
# ----------------------------------------------------------------------------
# Same triangle the old flat HoodVent_L/R patch covered: rear edge y = -1.440
# half-width 0.050, forward apex y = -1.585, centred on x = ±0.310.
HOOD_VENT_XC = 0.310
HOOD_VENT_Y0 = -1.440
HOOD_VENT_Y1 = -1.585
HOOD_VENT_HW = 0.050
HOOD_VENT_DEPTH = 0.026
# bonnet skin plane across the vent patch (probed on body_half_section):
# z falls 0.311 m/m toward the nose, rises 0.037 m/m outboard of the centreline
HOOD_VENT_Z0 = 0.6982
HOOD_VENT_DZ_DY = 0.311
HOOD_VENT_DZ_DX = 0.037


def hood_vent_floor_z(x, y):
    """Pocket floor height: 26 mm under the bonnet skin."""
    return (HOOD_VENT_Z0 + HOOD_VENT_DZ_DY * (y - HOOD_VENT_Y0)
            + HOOD_VENT_DZ_DX * (abs(x) - HOOD_VENT_XC) - HOOD_VENT_DEPTH)


def _hood_vent_cutter(side, sx, M):
    xc = sx * HOOD_VENT_XC
    pts = [(xc - HOOD_VENT_HW, HOOD_VENT_Y0), (xc + HOOD_VENT_HW, HOOD_VENT_Y0),
           (xc, HOOD_VENT_Y1)]
    verts = [(x, y, hood_vent_floor_z(x, y)) for (x, y) in pts]
    verts += [(x, y, 1.0) for (x, y) in pts]
    faces = [(2, 1, 0), (3, 4, 5), (0, 1, 4, 3), (1, 2, 5, 4), (2, 0, 3, 5)]
    return new_mesh(f"_cutter_vent_{side}", verts, faces, COL["body"], M["Intake_Dark"],
                    smooth=False, recalc=True)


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

    # cockpit opening under the greenhouse so the interior is real.  The pocket
    # floor sits at z = 0.085 (15 mm above the floor pan), the carpet goes on
    # top of it at 0.093.  No pedal-box recess ahead of the tub: the 0.14 m
    # footwell cutter was only there to stretch the reference driver's legs
    # and the F40 driver fit is deferred (see interior.py).
    cockpit_cutter = make_box("_cutter_cockpit", (1.28, 1.450, 1.30), (0.0, -0.050, 0.735),
                              col, None, bevel=0.0)
    apply_boolean_diff(body, cockpit_cutter)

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

    # triangular hood vents: real shallow recesses (26 mm deep) cut into the
    # bonnet; the cutter's Intake_Dark is transferred onto the pocket floor and
    # walls, the transverse slats are built in details.build_hood_vents()
    for sx, side in ((1, "L"), (-1, "R")):
        apply_boolean(body, _hood_vent_cutter(side, sx, M), "DIFFERENCE", "TRANSFER")
    normalize_materials(body)
    shade(body, 44.0)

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


def _door_cutter(name, sx, M, mat):
    """Prism over the door outline in (y, z), spanning the flank slab."""
    pts = door_outline_yz()
    xc = sx * 0.5 * (DOOR_X_IN + DOOR_X_OUT)
    # local X -> world Y, local Y -> world Z, local Z -> world X
    frame = Matrix(((0, 0, 1, xc), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
    h = 0.5 * (DOOR_X_OUT - DOOR_X_IN)
    return extrude_polygon(name, pts, -h, h, frame, COL["body"], mat, bevel=0.0, segs=1)


def build_doors(M, bvh):
    """Cut the door apertures out of Body_Shell and lift out Door_L / Door_R.

    Runs after build_bvh (the BVH is a snapshot of the closed shell, so the trim
    ray-casts still see the flank) and before details.build_side_details, which
    parents the seam curves and the door handle to the hinge empties.  Each door
    is a copy of the finished shell intersected with the door prism; the hinge
    empty sits on the front edge (vertical axis) so rotating it swings the door.
    """
    body = bpy.data.objects["Body_Shell"]
    col = COL["body"]
    for sx, side in ((1, "L"), (-1, "R")):
        loc, nrm, idx, dist = bvh.ray_cast(Vector((sx * 3.0, DOOR_Y_FRONT, DOOR_HINGE_Z)),
                                           Vector((-sx, 0, 0)))
        hinge_x = loc.x if loc is not None else sx * 0.90
        hinge = bpy.data.objects.new(f"Door_{side}_Hinge", None)
        col.objects.link(hinge)
        hinge.empty_display_type = "PLAIN_AXES"
        hinge.empty_display_size = 0.12
        hinge.location = (hinge_x, DOOR_Y_FRONT, DOOR_HINGE_Z)
        hinge["assembly"] = "body"

        door = body.copy()
        door.data = body.data.copy()
        col.objects.link(door)
        door.name = f"Door_{side}"
        door.data.name = f"Door_{side}"
        # paint on the outer skin; Trim_Black lands on the cut edge and the
        # flat inner face (door inner trim when the door swings open)
        apply_boolean(door, _door_cutter(f"_cutter_door_slab_{side}", sx, M, M["Trim_Black"]),
                      "INTERSECT", "TRANSFER")
        normalize_materials(door)
        shade(door, 44.0)
        door.parent = hinge
        door.matrix_parent_inverse = Matrix.Identity(4)
        door.location = -Vector(hinge.location)
        door["assembly"] = "body"

        # open the aperture in the shell; recess walls become dark jambs
        apply_boolean(body, _door_cutter(f"_cutter_door_{side}", sx, M, M["Trim_Black"]),
                      "DIFFERENCE", "TRANSFER")
    normalize_materials(body)
    shade(body, 44.0)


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
    z = zb + (zt - zb) * max(0.0, 1.0 - s ** 5) ** 0.42
    p = Vector((x, y, z))
    if abs(offset) > 1e-9:
        p = p + canopy_normal(y, t) * offset
    return p


def canopy_normal(y, t):
    dy, dt = 1e-3, 1e-3
    py = canopy_point(min(1.649, y + dy), t) - canopy_point(max(-0.919, y - dy), t)
    tc = clamp(t, -0.998, 0.998)
    pt = canopy_point(y, min(1.0, tc + dt)) - canopy_point(y, max(-1.0, tc - dt))
    n = pt.cross(py)
    if n.length < 1e-9:
        return Vector((0, 0, 1))
    n.normalize()
    if n.z < 0:
        n = -n
    return n


REAR_GLASS_T = 0.860            # widest backlight half width in canopy t
REAR_GLASS_Y1 = 1.440           # rear edge at the centreline
REAR_GLASS_CORNER = 0.105       # rounded rear corners: the edge pulls forward by this at |t| = T


def rear_glass_y0(t):
    """Front edge (y) of the backlight at canopy parameter t.

    Over the roof (|t| < 0.70) it is the straight roof/glass seam at y = 0.50;
    outboard of that it follows the side glass rear edge down the buttress so
    the backlight wraps around the tail (reference rear + side views).
    """
    return max(0.503, side_rear(min(0.998, abs(t))) + 0.036)


def rear_glass_y1(t):
    """Rear edge (y) of the backlight: centre at REAR_GLASS_Y1, rounded corners."""
    v = min(1.0, abs(t) / REAR_GLASS_T)
    return REAR_GLASS_Y1 - REAR_GLASS_CORNER * v ** 4


def rear_win_in(y, t):
    s = abs(t)
    if s > REAR_GLASS_T - 0.004 or y >= rear_glass_y1(t) - 0.006:
        return False
    return y > rear_glass_y0(t) + 0.004


SIDE_BOTTOM_S = 0.998
SIDE_TOP_S = 0.700
# front edge of the side glass as a (s, y) polyline following the A-pillar; it
# stays outside the windscreen opening so a real pillar strip remains
SIDE_FRONT_PTS = [(0.998, -0.600), (0.940, -0.520), (0.880, -0.440),
                  (0.820, -0.350), (0.770, -0.260), (0.730, -0.180),
                  (0.700, -0.105)]
SIDE_REAR = (0.800, 0.480)      # (bottom y, top y) rear edge of side glass
# windscreen opening: a trapezoid in canopy parameter t whose base follows the
# cowl (y = -0.90 on the centreline, -0.73 at the A-pillar feet) and whose
# header sits at y = -0.06.  The reference front view shows the screen bottom
# running almost level all the way into the lower corners (z 0.78 at the
# centre, ~0.81 at the corner), so the sweep is short (0.17) and shallow
# (power 2.4) while the base is wide (t = 0.95): the corners reach out to
# x = 0.615 and the glass fills the corners instead of leaving a red wedge.
WS_Y0, WS_Y1 = -0.900, -0.060
WS_T_BASE = 0.950               # windscreen half-width in canopy t at the cowl
WS_T_TOP = 0.580                # windscreen half-width in canopy t at the header
WS_BASE_SWEEP = 0.170           # cowl sweep-back at the pillar feet
WS_BASE_POW = 2.4               # plan curvature of the cowl line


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


def ws_base_y(t):
    """y of the windscreen base curve at lateral canopy parameter t."""
    return WS_Y0 + WS_BASE_SWEEP * (min(1.0, abs(t) / WS_T_BASE)) ** WS_BASE_POW


def ws_half_t(y):
    """Half-width of the windscreen opening in canopy parameter t at y."""
    ybot = WS_Y0 + WS_BASE_SWEEP
    if y >= ybot:
        f = clamp((y - ybot) / (WS_Y1 - ybot))
        return lerp(WS_T_BASE, WS_T_TOP, f)
    return WS_T_BASE


def ws_in(y, t):
    s = abs(t)
    if y >= WS_Y1 or s >= WS_T_BASE:
        return False
    ybot = WS_Y0 + WS_BASE_SWEEP
    if y >= ybot:
        return s < ws_half_t(y)
    return y > ws_base_y(t)


def canopy_hole(y, t):
    s = abs(t)
    # windscreen
    # Skin holes are cut per grid cell, so their boundary can land up to half a
    # cell (5-10 mm) either side of the ideal edge; keep the hole edge on the
    # trim line so the jitter hides under the rubber tube instead of showing as
    # a stair-stepped skin fringe through the glass.
    if ws_in(y, t) and ws_in(y, (s + 0.004)) and y < WS_Y1 - 0.008:
        return True
    # side windows
    if SIDE_TOP_S + 0.004 < s < SIDE_BOTTOM_S - 0.004:
        front = side_front(s)
        rear = side_rear(s)
        if front + 0.006 < y < rear - 0.006:
            return True
    # rear screen
    if (0.500 < y < rear_glass_y1(t) - 0.008 and s < REAR_GLASS_T - 0.006
            and y > rear_glass_y0(t) + 0.008):
        return True
    return False


def _canopy_opening_loops():
    """Ideal window boundaries in canopy (y, t) parameter space.

    One closed polyline per opening (windscreen, both side windows, rear
    screen), sampled densely; the margins match canopy_hole() exactly.  The
    canopy grid is cut cell by cell, so any opening edge that crosses the grid
    diagonally (windscreen A-pillar sides, swept cowl corners, side-glass front
    edge) comes out as a ~1.5 cm staircase unless the boundary vertices are
    snapped onto these loops.
    """
    loops = []

    # windscreen: header -> -t side -> swept cowl -> +t side -> header
    top = WS_Y1 - 0.008
    yb = WS_Y0 + WS_BASE_SWEEP
    s_corner = WS_T_BASE - 0.004
    n, m = 24, 96
    loop = []
    for i in range(n + 1):
        y = lerp(top, yb, i / n)
        loop.append((y, -min(s_corner, ws_half_t(y) - 0.004)))
    for i in range(1, m):
        s = lerp(-s_corner, s_corner, i / m)
        loop.append((ws_base_y(abs(s) + 0.004), s))
    for i in range(n + 1):
        y = lerp(yb, top, i / n)
        loop.append((y, min(s_corner, ws_half_t(y) - 0.004)))
    s_top = min(s_corner, ws_half_t(top) - 0.004)
    for i in range(1, n):
        loop.append((top, lerp(s_top, -s_top, i / n)))
    loops.append(loop)

    # side windows: bottom edge -> rear edge -> top edge -> A-pillar edge
    for sx in (1, -1):
        s_bot = SIDE_BOTTOM_S - 0.004
        s_top = SIDE_TOP_S + 0.004
        n, m = 20, 40
        loop = []
        y0, y1 = side_front(s_bot) + 0.006, side_rear(s_bot) - 0.006
        for i in range(n + 1):
            loop.append((lerp(y0, y1, i / n), sx * s_bot))
        for i in range(1, m + 1):
            s = lerp(s_bot, s_top, i / m)
            loop.append((side_rear(s) - 0.006, sx * s))
        y0, y1 = side_rear(s_top) - 0.006, side_front(s_top) + 0.006
        for i in range(1, n + 1):
            loop.append((lerp(y0, y1, i / n), sx * s_top))
        for i in range(1, m):
            s = lerp(s_top, s_bot, i / m)
            loop.append((side_front(s) + 0.006, sx * s))
        loops.append(loop)

    # rear screen: lower edge -> +t edge -> upper edge -> -t edge
    S = REAR_GLASS_T - 0.006
    n, m = 40, 32
    loop = []
    for i in range(n + 1):
        t = lerp(-S, S, i / n)
        loop.append((rear_glass_y0(t) + 0.008, t))
    lo, hi = rear_glass_y0(S) + 0.008, rear_glass_y1(S) - 0.008
    for i in range(1, m + 1):
        loop.append((lerp(lo, hi, i / m), S))
    for i in range(1, n + 1):
        t = lerp(S, -S, i / n)
        loop.append((rear_glass_y1(t) - 0.008, t))
    lo, hi = rear_glass_y0(-S) + 0.008, rear_glass_y1(-S) - 0.008
    for i in range(1, m):
        loop.append((lerp(hi, lo, i / m), -S))
    loops.append(loop)
    return loops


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
    ny, nt = 172, 116
    ys = [lerp(-0.920, 1.650, j / ny) for j in range(ny + 1)]
    ts = [lerp(-1.0, 1.0, i / nt) for i in range(nt + 1)]
    hole = [[False] * nt for _ in range(ny)]
    for j in range(ny):
        yc = 0.5 * (ys[j] + ys[j + 1])
        for i in range(nt):
            tc = 0.5 * (ts[i] + ts[i + 1])
            hole[j][i] = canopy_hole(yc, tc)

    # Snap grid vertices that touch both cut and kept cells onto the ideal
    # opening loops: the per-cell cut alone leaves a ~15 mm staircase wherever
    # an opening edge crosses the grid diagonally (windscreen A-pillar sides,
    # swept cowl corners, side-glass front edge), showing as red saw-teeth
    # through the glass and as a dark saw-toothed fringe from the cabin.
    # Shared boundary vertices move together, so kept cells stay watertight and
    # their edge follows the opening line exactly.
    samples = [pt for lp in _canopy_opening_loops() for pt in lp]
    snapped = {}
    for j in range(ny + 1):
        y = ys[j]
        w = canopy_params(y)[0]
        for i in range(nt + 1):
            states = [hole[cj][ci] for cj, ci in ((j - 1, i - 1), (j - 1, i), (j, i - 1), (j, i))
                      if 0 <= cj < ny and 0 <= ci < nt]
            if not states or all(states) or not any(states):
                continue
            t = ts[i]
            best, best_d = None, 1e9
            for ly, lt in samples:
                d = (y - ly) ** 2 + ((t - lt) * w) ** 2
                if d < best_d:
                    best_d, best = d, (ly, lt)
            snapped[(j, i)] = best

    def _grid_point(j, i, offset=0.0):
        py, pt = snapped.get((j, i), (ys[j], ts[i]))
        return canopy_point(py, pt, offset)

    # both the skin and the inner lining use the same opening and the same
    # snapped boundary, so the lining edge hides right behind the skin edge
    # under the trim tube instead of leaving a ring of bare red skin or a
    # stair-stepped lining silhouette inside the cabin
    verts = [_grid_point(j, i) for j in range(ny + 1) for i in range(nt + 1)]
    hverts = [_grid_point(j, i, -0.012) for j in range(ny + 1) for i in range(nt + 1)]
    faces, hfaces = [], []
    for j in range(ny):
        for i in range(nt):
            if hole[j][i]:
                continue
            a, b = j * (nt + 1) + i, j * (nt + 1) + i + 1
            c, d = (j + 1) * (nt + 1) + i + 1, (j + 1) * (nt + 1) + i
            out = []
            for k in (a, b, c, d):
                if not out or (verts[k] - verts[out[-1]]).length > 1e-7:
                    out.append(k)
            if len(out) > 1 and (verts[out[0]] - verts[out[-1]]).length <= 1e-7:
                out.pop()
            if len(out) < 3:
                continue
            faces.append(tuple(out))
            hfaces.append(tuple(reversed(out)))
    frame = new_mesh("Canopy_RoofAndPillars", verts, faces, col_body, M["Paint_Red"],
                     smooth=True, outward_hint=lambda c: Vector((c.x, 0.0, c.z - 0.70)))

    # dark headliner just inside the painted roof / pillars
    headliner = new_mesh("Canopy_Headliner", hverts, hfaces, COL["interior"],
                         M["Alcantara_Charcoal"], smooth=True)
    headliner["assembly"] = "interior"

    # windscreen (ruled grid: base follows the swept cowl curve, sides run to
    # the header corners)
    def ws_fn(u, v):
        t0 = lerp(-WS_T_BASE, WS_T_BASE, u)
        t1 = t0 * (WS_T_TOP / WS_T_BASE)
        y = lerp(ws_base_y(t0), WS_Y1, v)
        t = lerp(t0, t1, v)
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

    # rear screen (wraps the buttress: front edge follows the side glass, the
    # rear edge runs the whole fastback down to the engine deck)
    def rear_fn(u, v):
        t = lerp(-REAR_GLASS_T, REAR_GLASS_T, u)
        y0 = rear_glass_y0(t) + 0.010
        y = lerp(y0, rear_glass_y1(t) - 0.006, v)
        return canopy_point(y, t, 0.005)

    rear = grid_mesh("RearWindow_Glass", rear_fn, 26, 40, col_glass, M["Glass_Tinted"],
                     outward_hint=lambda c: Vector((c.x, 0.5, 0.8)))
    rear["assembly"] = "glass"

    # rubber perimeter trims
    def edge_line(fn, per=18):
        return [fn(i / per) for i in range(per + 1)]

    # Closed perimeter loop: base (swept cowl) -> +t side (A-pillar foot to
    # header) -> header -> -t side (header back to A-pillar foot).  The hole is
    # cut per grid cell, so the boundary staircase sits up to ~10 mm off the
    # ideal line; every trim edge must sit on that line (tube r 13 mm at +6 mm
    # covers +-11.5 mm on the skin) or the red skin fringe shows through the
    # glass.  The side edges were previously missing (the base line was
    # appended twice) which left both A-pillar staircases bare and made the
    # cyclic closure draw a diagonal chord across the windscreen.
    WS_TRIM_OFFSET = 0.006
    WS_TRIM_R = 0.013
    wper = 18
    yb = ws_base_y(WS_T_BASE)       # cowl at the A-pillar feet (y = -0.73)
    yh = WS_Y1 + 0.008              # header line, 8 mm past the glass edge
    wpts = []
    for i in range(wper + 1):       # base: t from -WS_T_BASE to +WS_T_BASE
        t = lerp(-WS_T_BASE, WS_T_BASE, i / wper)
        wpts.append(canopy_point(ws_base_y(t), t, WS_TRIM_OFFSET))
    for i in range(1, wper + 1):    # +t side: cowl corner -> header corner
        f = i / wper
        wpts.append(canopy_point(lerp(yb, yh, f), lerp(WS_T_BASE, WS_T_TOP, f), WS_TRIM_OFFSET))
    for i in range(1, wper + 1):    # header: t from +WS_T_TOP to -WS_T_TOP
        t = lerp(WS_T_TOP, -WS_T_TOP, i / wper)
        wpts.append(canopy_point(yh, t, WS_TRIM_OFFSET))
    for i in range(1, wper):        # -t side: header corner -> cowl corner (closed by cyclic)
        f = i / wper
        wpts.append(canopy_point(lerp(yh, yb, f), lerp(-WS_T_TOP, -WS_T_BASE, f), WS_TRIM_OFFSET))
    polyline_curve("Windshield_Trim", wpts, WS_TRIM_R, col_trim, M["Rubber_Trim"], cyclic=True)

    rpts = []
    for i in range(19):
        t = lerp(-REAR_GLASS_T, REAR_GLASS_T, i / 18)
        rpts.append(canopy_point(rear_glass_y0(t) - 0.006, t, 0.009))
    rpts += edge_line(lambda u: canopy_point(
        lerp(rear_glass_y0(REAR_GLASS_T) - 0.006, rear_glass_y1(REAR_GLASS_T) + 0.006, u),
        REAR_GLASS_T + 0.010, 0.009), 26)
    for i in range(27):
        t = lerp(REAR_GLASS_T, -REAR_GLASS_T, i / 26)
        rpts.append(canopy_point(rear_glass_y1(t) + 0.006, t, 0.009))
    rpts += edge_line(lambda u: canopy_point(
        lerp(rear_glass_y1(REAR_GLASS_T) + 0.006, rear_glass_y0(REAR_GLASS_T) - 0.006, u),
        -REAR_GLASS_T - 0.010, 0.009), 26)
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
    """Snapshot BVH of the body skin (taken before the door apertures are cut,
    so every trim ray-cast still sees the closed flank)."""
    me = body.data
    verts = [tuple(v.co) for v in me.vertices]
    polys = [tuple(p.vertices) for p in me.polygons]
    return BVHTree.FromPolygons(verts, polys)
