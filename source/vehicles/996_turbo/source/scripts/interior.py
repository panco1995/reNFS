"""996 Turbo road interior: dashboard, five-dial cluster, steering wheel, seats.

Left-hand drive (driver at +X). Black leather / charcoal alcantara / silver trim.
Plain steering-wheel pad and plain gauges: no crests, no lettering.
"""
import bpy
import math
from mathutils import Vector, Matrix
from lib import (COL, deg, clamp, lerp, new_mesh, add_bevel, shade, make_box,
                 make_cylinder, make_uv_sphere, polyline_curve, frame_matrix)

# Driver ergonomics: the front seats are shifted so that the reference driver
# (source/vehicles/tools/ergonomics.py, Dr_170 with a low-profile helmet) reaches the
# 9:30 / 2:30 rim grips with 4 cm of arm margin and keeps 3 cm of headroom.
# Values solved with source/vehicles/tools/solve_cockpit_fit.py against this .blend.
SEAT_DY = -0.203
SEAT_DZ = -0.027

# Seat frame, solved with source/vehicles/tools/solve_seat_frame.py against this .blend.
# Cushion surface 0.342 -> shoulder 0.948 -> head centre 1.168 (build frame).
# The backrest reaches 0.10 above the shoulder girdle, the headrest centre sits
# 0.02 below the head centre.
SEAT_BACK_CZ = 0.675       # backrest centre, build frame
SEAT_BACK_H = 0.741        # backrest box height (tilt included)
SEAT_HEAD_OFFSET = 0.506   # headrest offset along the tilted backrest axis

# Seat depth (2026-12-26): with the solved seat position the H point used to sit
# *inside* the backrest volume (backrest front face 0.06-0.11 m in front of the
# reference driver's spine axis).  The backrest group is pushed rearwards until
# its front face is 0.085 m behind that axis (driver asset: back surface 0.075 m
# + 0.010 m clearance); the backrest bolsters move outboard so the shoulders
# clear them.  Cushion and H point are untouched, so the solved reach and
# headroom stay valid.
SEAT_BACK_DY = 0.186
SEAT_BOLSTER_DX = 0.030

# Footwell (2026-12-26): the reference driver's toes reached 0.07 m past the
# footwell panel with the foot at a natural pedal angle.  The panel moves
# 0.08 m forward and the carpet is extended to it.  No body change is needed:
# the front wheel-arch cutter already removes the shell in that region, so the
# recess is open (the wheel-well back wall at x = 0.498 is the outer limit).
FOOTWELL_DY = -0.080


def make_torus(name, R, r, matrix, col, mat, seg_major=56, seg_minor=14):
    verts, faces = [], []
    for i in range(seg_major):
        u = 2 * math.pi * i / seg_major
        for j in range(seg_minor):
            v = 2 * math.pi * j / seg_minor
            x = (R + r * math.cos(v)) * math.cos(u)
            y = (R + r * math.cos(v)) * math.sin(u)
            z = r * math.sin(v)
            verts.append((x, y, z))
    for i in range(seg_major):
        ni = (i + 1) % seg_major
        for j in range(seg_minor):
            nj = (j + 1) % seg_minor
            faces.append((i * seg_minor + j, ni * seg_minor + j,
                          ni * seg_minor + nj, i * seg_minor + nj))
    ob = new_mesh(name, verts, faces, col, mat, smooth=True, recalc=True)
    ob.matrix_world = matrix
    return ob


def build_seat(M, x, tag):
    col = COL["interior"]
    tilt = deg(-13.0)

    def asm(o):
        o["assembly"] = "interior"
        return o

    asm(make_box(f"Interior_Seat_{tag}_Rail", (0.40, 0.50, 0.040), (x, 0.03, 0.198),
                 col, M["Carbon_Matte"], bevel=0.010))
    asm(make_box(f"Interior_Seat_{tag}_Cushion", (0.44, 0.50, 0.105), (x, 0.020, 0.268),
                 col, M["Leather_Black"], bevel=0.038, segs=3, rot=(deg(-5.0), 0, 0)))
    asm(make_box(f"Interior_Seat_{tag}_Insert_Cushion", (0.20, 0.42, 0.109),
                 (x, 0.012, 0.269), col, M["Alcantara_Charcoal"], bevel=0.028, segs=2,
                 rot=(deg(-5.0), 0, 0)))
    for s, sd in ((1, "L"), (-1, "R")):
        asm(make_box(f"Interior_Seat_{tag}_Bolster_Cushion_{sd}", (0.070, 0.45, 0.130),
                     (x + s * 0.205, 0.020, 0.300), col, M["Leather_Black"],
                     bevel=0.030, segs=2, rot=(deg(-5.0), 0, 0)))

    bc = Vector((x, 0.245, SEAT_BACK_CZ))
    asm(make_box(f"Interior_Seat_{tag}_Backrest", (0.44, 0.105, SEAT_BACK_H), bc,
                 col, M["Leather_Black"], bevel=0.040, segs=3, rot=(tilt, 0, 0)))
    asm(make_box(f"Interior_Seat_{tag}_Insert_Back", (0.20, 0.110, 0.547), bc,
                 col, M["Alcantara_Charcoal"], bevel=0.028, segs=2, rot=(tilt, 0, 0)))
    for s, sd in ((1, "L"), (-1, "R")):
        asm(make_box(f"Interior_Seat_{tag}_Bolster_Back_{sd}", (0.070, 0.130, 0.656),
                     (x + s * 0.205, 0.245, SEAT_BACK_CZ), col, M["Leather_Black"],
                     bevel=0.030, segs=2, rot=(tilt, 0, 0)))

    hb = bc + Matrix.Rotation(tilt, 3, "X") @ Vector((0, 0, SEAT_HEAD_OFFSET))
    asm(make_box(f"Interior_Seat_{tag}_Headrest", (0.270, 0.110, 0.170),
                 (x, hb.y, hb.z), col, M["Leather_Black"], bevel=0.040, segs=3,
                 rot=(tilt, 0, 0)))


def _gauge_ticks(F, rad, col, mat, n=10):
    verts, faces = [], []
    for k in range(n):
        a = deg(225.0 - k * 270.0 / (n - 1))
        er = Vector((math.cos(a), math.sin(a), 0.0))
        et = Vector((-math.sin(a), math.cos(a), 0.0))
        r0, r1 = rad * 0.74, rad * 0.96
        w = 0.0020
        base = len(verts)
        for rr, ww in ((r0, -w), (r0, w), (r1, w), (r1, -w)):
            p = er * rr + et * ww
            verts.append(Vector((p.x, p.y, 0.010)))
        faces.append((base, base + 1, base + 2, base + 3))
    return new_mesh("_ticks", verts, faces, col, mat, smooth=False)


def build_dashboard_and_cluster(M):
    col = COL["interior"]

    def asm(o):
        o["assembly"] = "interior"
        return o

    # main crash pad + lower fascia + footwell cover
    asm(make_box("Interior_Dashboard", (1.40, 0.36, 0.150), (0.0, -0.700, 0.700),
                 col, M["Alcantara_Charcoal"], bevel=0.050, segs=3))
    asm(make_box("Interior_Dashboard_Fascia", (1.36, 0.07, 0.130), (0.0, -0.545, 0.545),
                 col, M["Interior_Plastic"], bevel=0.020, segs=2))
    asm(make_box("Interior_Footwell_Panel", (1.40, 0.030, 0.480),
                 (0.0, -0.905 + FOOTWELL_DY, 0.380),
                 col, M["Interior_Plastic"], bevel=0.010, segs=1))
    cowl = asm(make_uv_sphere("Interior_Dash_Cowl", (0.66, 0.21, 0.058),
                              Matrix.Translation((0.0, -0.735, 0.772)), col,
                              M["Alcantara_Charcoal"], segments=40, rings=16))

    # instrument binnacle (driver side, left) — hood shell behind the dials:
    # its front surface stays behind the gauge planes and it sits low enough
    # for the cluster to be visible above/through the steering-wheel opening.
    gx = 0.365
    asm(make_uv_sphere("Interior_Instrument_Binnacle", (0.275, 0.080, 0.082),
                       Matrix.Translation((gx, -0.585, 0.720)), col,
                       M["Alcantara_Charcoal"], segments=40, rings=16))

    n = Vector((0.0, 0.96, 0.28)).normalized()
    F = frame_matrix((gx, -0.495, 0.720), n, x_hint=(1, 0, 0))
    dials = [("Tach", 0.000, 0.047, 40.0), ("Speedo", 0.101, 0.042, 120.0),
             ("OilPressure", -0.101, 0.042, -60.0), ("Temp", 0.176, 0.033, 150.0),
             ("Fuel", -0.176, 0.033, -30.0)]
    for tag, lx, rad, nang in dials:
        local_origin = Vector((lx, 0.0, 0.0))
        face = make_cylinder(f"Interior_Gauge_{tag}_Face", rad, 0.008, (0, 0, 0), col,
                             M["Gauge_Face"], axis="Z", segments=40, bevel=0.002)
        face.matrix_world = F @ Matrix.Translation(local_origin + Vector((0, 0, 0.004)))
        asm(face)
        ring_pts = [F @ (local_origin + Vector((rad * 1.07 * math.cos(2 * math.pi * i / 40),
                                                rad * 1.07 * math.sin(2 * math.pi * i / 40),
                                                0.008))) for i in range(40)]
        bz = polyline_curve(f"Interior_Gauge_{tag}_Bezel", ring_pts, 0.0045, col,
                            M["Chrome"], cyclic=True)
        asm(bz)
        nd = make_box(f"Interior_Gauge_{tag}_Needle", (0.0035, rad * 0.84, 0.002),
                      (0, 0, 0), col, M["Gauge_Needle"])
        nd.matrix_world = F @ Matrix.Translation(local_origin + Vector((0, 0, 0.011))) @ \
            Matrix.Rotation(deg(nang), 4, "Z") @ Matrix.Translation((0, rad * 0.30, 0))
        asm(nd)
        ticks = _gauge_ticks(F, 1.0, col, M["Interior_Silver"])
        ticks.name = f"Interior_Gauge_{tag}_Ticks"
        # scale the unit ticks mesh to this dial radius and move to its centre
        ticks.matrix_world = F @ Matrix.Translation(local_origin + Vector((0, 0, 0.002))) @ \
            Matrix.Diagonal((rad, rad, 1.0, 1.0))
        asm(ticks)
        hub = make_cylinder(f"Interior_Gauge_{tag}_Hub", 0.0065, 0.010, (0, 0, 0), col,
                            M["Chrome"], axis="Z", segments=16)
        hub.matrix_world = F @ Matrix.Translation(local_origin + Vector((0, 0, 0.013)))
        asm(hub)

    # centre stack: vents, head unit, climate knobs
    asm(make_box("Interior_CenterStack", (0.320, 0.080, 0.340), (0.0, -0.545, 0.600),
                 col, M["Interior_Plastic"], bevel=0.020, segs=2))
    asm(make_box("Interior_HeadUnit", (0.190, 0.020, 0.085), (0.0, -0.499, 0.690),
                 col, M["Carbon_Matte"], bevel=0.006, segs=1))
    for k, kx in enumerate((-0.070, 0.0, 0.070)):
        asm(make_cylinder(f"Interior_Climate_Knob_{k + 1}", 0.017, 0.020,
                          (kx, -0.492, 0.610), col, M["Interior_Silver"], axis="Y",
                          segments=24, bevel=0.003))
    for sx, side in ((1, "L"), (-1, "R")):
        asm(make_box(f"Interior_Vent_{side}_Frame", (0.105, 0.016, 0.048),
                     (sx * 0.095, -0.497, 0.748), col, M["Trim_Black"], bevel=0.006,
                     segs=1))
        for k, zz in enumerate((0.738, 0.758)):
            asm(make_box(f"Interior_Vent_{side}_Slat_{k + 1}", (0.088, 0.010, 0.006),
                         (sx * 0.095, -0.490, zz), col, M["Interior_Silver"],
                         bevel=0.002, segs=1))
        asm(make_box(f"Interior_SideVent_{side}", (0.085, 0.030, 0.055),
                     (sx * 0.590, -0.520, 0.742), col, M["Trim_Black"], bevel=0.008,
                     segs=1))


def build_steering_wheel(M):
    col = COL["interior"]

    def asm(o):
        o["assembly"] = "interior"
        return o

    wc = Vector((0.365, -0.345, 0.655))
    nsw = Vector((0.0, 0.90, 0.42)).normalized()
    F = frame_matrix(wc, nsw, x_hint=(1, 0, 0))
    R = 0.172
    asm(make_torus("Interior_SteeringWheel_Rim", R, 0.019, F, col, M["Leather_Black"]))

    # frame local +Y is down, so the bottom spoke uses +0.092 (6 o'clock)
    for tag, off, size in (("L", (0.090, 0.0), (0.130, 0.032, 0.020)),
                           ("R", (-0.090, 0.0), (0.130, 0.032, 0.020)),
                           ("Bottom", (0.0, 0.092), (0.032, 0.120, 0.020))):
        sp = make_box(f"Interior_SteeringWheel_Spoke_{tag}", size, (0, 0, 0), col,
                      M["Interior_Plastic"], bevel=0.008, segs=2)
        sp.matrix_world = F @ Matrix.Translation((off[0], off[1], -0.004))
        asm(sp)
    for tag, off, size in (("L", (0.090, 0.0), (0.110, 0.014, 0.007)),
                           ("R", (-0.090, 0.0), (0.110, 0.014, 0.007)),
                           ("Bottom", (0.0, 0.092), (0.014, 0.100, 0.007))):
        ins = make_box(f"Interior_SteeringWheel_SpokeInsert_{tag}", size, (0, 0, 0), col,
                       M["Interior_Silver"], bevel=0.003, segs=1)
        ins.matrix_world = F @ Matrix.Translation((off[0], off[1], 0.007))
        asm(ins)
    pad = make_box("Interior_SteeringWheel_Hub", (0.140, 0.118, 0.052), (0, 0, 0), col,
                   M["Leather_Black"], bevel=0.026, segs=3)
    pad.matrix_world = F @ Matrix.Translation((0.0, 0.004, 0.004))
    asm(pad)
    ring = make_box("Interior_SteeringWheel_HubTrim", (0.148, 0.126, 0.010), (0, 0, 0), col,
                    M["Interior_Silver"], bevel=0.004, segs=1)
    ring.matrix_world = F @ Matrix.Translation((0.0, 0.004, -0.020))
    asm(ring)
    colm = make_cylinder("Interior_Steering_Column", 0.026, 0.230, (0, 0, 0), col,
                         M["Interior_Plastic"], axis="Z", segments=20)
    colm.matrix_world = F @ Matrix.Translation((0, 0, -0.132))
    asm(colm)


def build_console_and_floor(M):
    col = COL["interior"]

    def asm(o):
        o["assembly"] = "interior"
        return o

    # carpet, tunnel, centre console, armrest.  The carpet reaches forward into
    # the pedal-box recess (FOOTWELL_DY).
    asm(make_box("Interior_Floor_Carpet", (1.38, 1.75, 0.025), (0.0, -0.125, 0.165),
                 col, M["Interior_Carpet"], bevel=0.010, segs=1))
    asm(make_box("Interior_Transmission_Tunnel", (0.240, 1.46, 0.160), (0.0, -0.14, 0.240),
                 col, M["Interior_Carpet"], bevel=0.030, segs=2))
    asm(make_box("Interior_CenterConsole", (0.190, 0.740, 0.200), (0.0, -0.160, 0.300),
                 col, M["Interior_Plastic"], bevel=0.030, segs=2))
    asm(make_box("Interior_Console_Armrest", (0.170, 0.270, 0.060), (0.0, 0.115, 0.418),
                 col, M["Leather_Black"], bevel=0.020, segs=2))

    # six-speed lever with leather boot + plain sphere knob
    asm(make_cylinder("Interior_GearBoot", 0.055, 0.085, (0.0, -0.205, 0.395), col,
                      M["Leather_Black"], axis="Z", segments=28, radius2=0.020))
    asm(make_cylinder("Interior_GearLever", 0.010, 0.150, (0.0, -0.205, 0.455), col,
                      M["Aluminum_Satin"], axis="Z", segments=20))
    asm(make_uv_sphere("Interior_GearKnob", (0.031, 0.031, 0.033),
                       Matrix.Translation((0.0, -0.205, 0.525)), col, M["Leather_Black"],
                       segments=28, rings=14))
    # handbrake
    asm(make_box("Interior_Handbrake", (0.034, 0.185, 0.036), (0.075, -0.275, 0.400),
                 col, M["Leather_Black"], bevel=0.012, segs=2, rot=(deg(12.0), 0, deg(-4.0))))
    asm(make_cylinder("Interior_Handbrake_Button", 0.008, 0.020, (0.075, -0.368, 0.422),
                      col, M["Chrome"], axis="Y", segments=14))


def build_rear_cabin(M):
    col = COL["interior"]

    def asm(o):
        o["assembly"] = "interior"
        return o

    # 2+2 rear bench + two individual backs
    asm(make_box("Interior_RearSeat_Cushion", (0.92, 0.34, 0.095), (0.0, 0.560, 0.270),
                 col, M["Leather_Black"], bevel=0.036, segs=3, rot=(deg(-4.0), 0, 0)))
    for sx, side in ((1, "L"), (-1, "R")):
        asm(make_box(f"Interior_RearSeat_Back_{side}", (0.400, 0.085, 0.420),
                     (sx * 0.245, 0.672, 0.475), col, M["Leather_Black"],
                     bevel=0.032, segs=3, rot=(deg(-17.0), 0, 0)))
        asm(make_box(f"Interior_RearSeat_Insert_{side}", (0.190, 0.090, 0.320),
                     (sx * 0.245, 0.668, 0.475), col, M["Alcantara_Charcoal"],
                     bevel=0.024, segs=2, rot=(deg(-17.0), 0, 0)))

    # rear bulkhead + parcel shelf under the fastback glass (engine is behind)
    asm(make_box("Interior_Rear_Bulkhead", (1.400, 0.040, 0.600), (0.0, 0.822, 0.450),
                 col, M["Interior_Carpet"], bevel=0.012, segs=1))
    asm(make_box("Interior_Parcel_Shelf", (1.380, 0.200, 0.030), (0.0, 0.790, 0.742),
                 col, M["Interior_Carpet"], bevel=0.010, segs=1))


def build_door_cards(M):
    col = COL["interior"]
    for sx, side in ((1, "L"), (-1, "R")):
        card = make_box(f"Interior_DoorCard_{side}", (0.030, 0.860, 0.500),
                        (sx * 0.700, -0.060, 0.500), col, M["Interior_Plastic"],
                        bevel=0.015, segs=2)
        card["assembly"] = "interior"
        arm = make_box(f"Interior_DoorArmrest_{side}", (0.070, 0.420, 0.050),
                       (sx * 0.665, 0.000, 0.610), col, M["Leather_Black"],
                       bevel=0.018, segs=2)
        arm["assembly"] = "interior"
        pull = make_box(f"Interior_DoorPull_{side}", (0.020, 0.120, 0.022),
                        (sx * 0.655, -0.220, 0.700), col, M["Interior_Silver"],
                        bevel=0.006, segs=1)
        pull["assembly"] = "interior"
        cap = make_box(f"Interior_DoorCap_{side}", (0.030, 0.860, 0.045),
                       (sx * 0.700, -0.060, 0.768), col, M["Alcantara_Charcoal"],
                       bevel=0.012, segs=1)
        cap["assembly"] = "interior"


def build_shifted_seat(M, x, tag):
    """Build a front seat and move it to the ergonomically solved position.

    The backrest group (backrest, insert / accent, bolsters, headrest, shoulder
    harness) is pushed rearwards by SEAT_BACK_DY and the bolsters outboard by
    SEAT_BOLSTER_DX, see the constants above.
    """
    before = set(bpy.data.objects)
    build_seat(M, x, tag)
    new = [o for o in bpy.data.objects if o not in before]
    for o in new:
        nm = o.name
        dy, dx = 0.0, 0.0
        if any(k in nm for k in ("_Backrest", "_Insert_Back", "_Accent_Back",
                                 "_Harness_Shoulder", "_Headrest")):
            dy = SEAT_BACK_DY
        elif "_Bolster_Back" in nm:
            dy = SEAT_BACK_DY
            dx = SEAT_BOLSTER_DX if nm.endswith("_L") else -SEAT_BOLSTER_DX
        if dy or dx:
            o.matrix_world = Matrix.Translation((dx, dy, 0.0)) @ o.matrix_world
    T = Matrix.Translation((0.0, SEAT_DY, SEAT_DZ))
    for o in new:
        o.matrix_world = T @ o.matrix_world


def build_all(M):
    build_dashboard_and_cluster(M)
    build_steering_wheel(M)
    build_console_and_floor(M)
    build_shifted_seat(M, 0.365, "L")
    build_shifted_seat(M, -0.365, "R")
    build_rear_cabin(M)
    build_door_cards(M)
