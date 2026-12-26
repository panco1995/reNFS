"""Santana 2003 interior: dark grey moulded dashboard with silver instrument
surround (two round dials, red needles), centre stack with radio / vents /
HVAC knobs, four-spoke steering wheel (blank pad, no crest), 5-speed manual
gearbox lever, handbrake, two front seats + three-seat rear bench in patterned
grey fabric with vinyl bolsters, door cards with wind-up window cranks, floor
carpet, parcel shelf and interior mirror.

Left-hand drive (driver at +X). No lettering or brand marks anywhere.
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
SEAT_DY = -0.125
SEAT_DZ = -0.027

# Seat frame, solved with source/vehicles/tools/solve_seat_frame.py against this .blend.
# Cushion surface 0.505 -> shoulder 1.109 -> head centre 1.329 (build frame).
# The backrest reaches 0.10 above the shoulder girdle, the headrest centre sits
# 0.02 below the head centre.
SEAT_BACK_CZ = 0.837       # backrest centre, build frame
SEAT_BACK_H = 0.738        # backrest box height (tilt included)
SEAT_HEAD_OFFSET = 0.507   # headrest offset along the tilted backrest axis

# Seat depth (2026-12-26): with the solved seat position the H point used to sit
# *inside* the backrest volume (backrest front face 0.06-0.11 m in front of the
# reference driver's spine axis).  The backrest group is pushed rearwards until
# its front face is 0.085 m behind that axis (driver asset: back surface 0.075 m
# + 0.010 m clearance); the backrest bolsters move outboard so the shoulders
# clear them.  Cushion and H point are untouched, so the solved reach and
# headroom stay valid.
SEAT_BACK_DY = 0.157
SEAT_BOLSTER_DX = 0.030

# Footwell (2026-12-26): the reference driver needs 0.90 m between the H point
# and the pedal box; the original firewall only gave 0.63 m, so the legs could
# not fold at all.  The pedal box moves 0.36 m forward into a recess cut into
# the body ahead of the cowl (body.py _cutter_footwell) and the carpet is
# extended to it.  The recess stops at FOOTWELL_TOP, level with the bottom of
# the lower fascia, so the cowl and the hood are untouched.
FOOTWELL_DY = -0.360
FOOTWELL_TOP = 0.600

# Dashboard depth (2026-12-26): with the hands on the 9:30 / 2:30 rim grips the
# rim and the gloves used to sit *inside* the cluster bezel and the dash face.
# The dash is 100 mm shallower and the whole face group (cluster, centre stack,
# vents, radio, glovebox) moves 100 mm forward, which leaves 40 mm between the
# rim and the cluster.  The lower fascia is raised to FOOTWELL_TOP so the shin
# clears it.
DASH_FACE_DY = -0.100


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


def build_front_seat(M, x, tag):
    col = COL["interior"]
    tilt = deg(-14.0)

    def asm(o):
        o["assembly"] = "interior"
        return o

    asm(make_box(f"Interior_Seat_{tag}_Rail", (0.36, 0.46, 0.045), (x, -0.060, 0.315),
                 col, M["Interior_Plastic"], bevel=0.010))
    asm(make_box(f"Interior_Seat_{tag}_Cushion", (0.46, 0.500, 0.145), (x, -0.060, 0.415),
                 col, M["Interior_Vinyl"], bevel=0.045, segs=3, rot=(deg(-4.0), 0, 0)))
    asm(make_box(f"Interior_Seat_{tag}_Insert_Cushion", (0.220, 0.420, 0.150),
                 (x, -0.065, 0.416), col, M["Interior_Fabric"], bevel=0.028, segs=2,
                 rot=(deg(-4.0), 0, 0)))
    for s, sd in ((1, "L"), (-1, "R")):
        asm(make_box(f"Interior_Seat_{tag}_Bolster_Cushion_{sd}", (0.075, 0.460, 0.170),
                     (x + s * 0.215, -0.060, 0.452), col, M["Interior_Vinyl"],
                     bevel=0.030, segs=2, rot=(deg(-4.0), 0, 0)))

    bc = Vector((x, 0.205, SEAT_BACK_CZ))
    asm(make_box(f"Interior_Seat_{tag}_Backrest", (0.460, 0.115, SEAT_BACK_H), bc,
                 col, M["Interior_Vinyl"], bevel=0.040, segs=3, rot=(tilt, 0, 0)))
    asm(make_box(f"Interior_Seat_{tag}_Insert_Back", (0.220, 0.120, 0.541), bc,
                 col, M["Interior_Fabric"], bevel=0.028, segs=2, rot=(tilt, 0, 0)))
    for s, sd in ((1, "L"), (-1, "R")):
        asm(make_box(f"Interior_Seat_{tag}_Bolster_Back_{sd}", (0.075, 0.140, 0.639),
                     (x + s * 0.215, 0.205, SEAT_BACK_CZ), col, M["Interior_Vinyl"],
                     bevel=0.030, segs=2, rot=(tilt, 0, 0)))

    hb = bc + Matrix.Rotation(tilt, 3, "X") @ Vector((0, 0, SEAT_HEAD_OFFSET))
    asm(make_box(f"Interior_Seat_{tag}_Headrest", (0.250, 0.110, 0.150),
                 (x, hb.y, hb.z), col, M["Interior_Vinyl"], bevel=0.038, segs=3,
                 rot=(tilt, 0, 0)))


def build_rear_seats(M):
    col = COL["interior"]
    tilt = deg(-18.0)

    def asm(o):
        o["assembly"] = "interior"
        return o

    asm(make_box("Interior_RearSeat_Cushion", (1.280, 0.500, 0.140), (0.0, 0.700, 0.415),
                 col, M["Interior_Vinyl"], bevel=0.045, segs=3, rot=(deg(-4.0), 0, 0)))
    asm(make_box("Interior_RearSeat_Insert", (1.040, 0.420, 0.146), (0.0, 0.694, 0.416),
                 col, M["Interior_Fabric"], bevel=0.028, segs=2, rot=(deg(-4.0), 0, 0)))
    bc = Vector((0.0, 0.950, 0.760))
    asm(make_box("Interior_RearSeat_Backrest", (1.280, 0.115, 0.560), bc,
                 col, M["Interior_Vinyl"], bevel=0.040, segs=3, rot=(tilt, 0, 0)))
    asm(make_box("Interior_RearSeat_Insert_Back", (1.040, 0.120, 0.420), bc,
                 col, M["Interior_Fabric"], bevel=0.028, segs=2, rot=(tilt, 0, 0)))
    hb = bc + Matrix.Rotation(tilt, 3, "X") @ Vector((0, 0, 0.330))
    for hx, tag in ((0.420, "L"), (0.0, "C"), (-0.420, "R")):
        asm(make_box(f"Interior_RearSeat_Headrest_{tag}", (0.240, 0.105, 0.140),
                     (hx, hb.y, hb.z), col, M["Interior_Vinyl"], bevel=0.036, segs=3,
                     rot=(tilt, 0, 0)))


def _gauge(M, col, name, cx, cz, r, needle_deg):
    def asm(o):
        o["assembly"] = "interior"
        return o
    # dial faces sit 14 mm in front of the cluster surround panel (y -0.346)
    face = make_cylinder(f"{name}_Face", r, 0.008, (cx, -0.340, cz), col,
                         M["Gauge_Face"], axis="Y", segments=36)
    asm(face)
    ring = make_torus(f"{name}_Ring", r + 0.001, 0.006,
                      Matrix.Translation((cx, -0.335, cz)) @ Matrix.Rotation(deg(90.0), 4, "X"),
                      col, M["Interior_Silver"], seg_major=40, seg_minor=10)
    asm(ring)
    hub = make_cylinder(f"{name}_Hub", 0.010, 0.010, (cx, -0.332, cz), col,
                        M["Interior_Silver"], axis="Y", segments=16)
    asm(hub)
    ang = deg(needle_deg)
    L = r * 0.86
    nx = cx + 0.5 * L * math.sin(ang)
    nz = cz + 0.5 * L * math.cos(ang)
    needle = make_box(f"{name}_Needle", (0.006, 0.006, L), (nx, -0.329, nz), col,
                      M["Gauge_Needle"], bevel=0.0, rot=(0.0, ang, 0.0))
    asm(needle)


def build_dashboard(M):
    col = COL["interior"]

    def asm(o):
        o["assembly"] = "interior"
        return o

    # one-piece dark moulded dashboard + lower fascia.  The dash is 100 mm
    # shallower than the original 260 mm so that the face group can move
    # forward (DASH_FACE_DY) without poking through the windscreen base; the
    # lower fascia starts at FOOTWELL_TOP so the shin clears it.
    asm(make_box("Interior_Dashboard", (1.420, 0.160, 0.160), (0.0, -0.550, 0.905),
                 col, M["Interior_Vinyl"], bevel=0.042, segs=3))
    asm(make_box("Interior_Dash_Lower", (1.380, 0.070, 0.230), (0.0, -0.575, 0.715),
                 col, M["Interior_Plastic"], bevel=0.020, segs=2))

    # everything below belongs to the dash face and moves forward together
    before = set(bpy.data.objects)
    asm(make_box("Interior_Dash_CenterStack", (0.340, 0.020, 0.230), (0.0, -0.366, 0.905),
                 col, M["Interior_Plastic"], bevel=0.012, segs=2))
    # passenger glovebox lid
    asm(make_box("Interior_Glovebox_Lid", (0.360, 0.016, 0.115), (-0.360, -0.360, 0.885),
                 col, M["Interior_Plastic"], bevel=0.012, segs=2))

    # instrument cluster: hood, silver surround (2003 silver-faced cluster)
    asm(make_box("Interior_Cluster_Hood", (0.420, 0.170, 0.035), (0.370, -0.465, 1.002),
                 col, M["Interior_Vinyl"], bevel=0.018, segs=2))
    asm(make_box("Interior_Cluster_Bezel", (0.380, 0.020, 0.140), (0.370, -0.365, 0.930),
                 col, M["Interior_Silver"], bevel=0.022, segs=2))
    asm(make_box("Interior_Cluster_Surround", (0.340, 0.012, 0.108), (0.370, -0.352, 0.930),
                 col, M["Gauge_Face"], bevel=0.010, segs=2))
    _gauge(M, col, "Interior_Gauge_Speedo", 0.462, 0.930, 0.046, 125.0)
    _gauge(M, col, "Interior_Gauge_Tacho", 0.278, 0.930, 0.040, -150.0)
    for k, gx in enumerate((0.320, 0.370, 0.420)):
        asm(make_box(f"Interior_Gauge_Small_{k + 1}", (0.012, 0.008, 0.012),
                     (gx, -0.333, 0.982), col, M["Gauge_Needle"], bevel=0.002, segs=1))

    # centre vents, radio head unit, HVAC knobs
    for sx, tag in ((-1, "R"), (1, "L")):
        asm(make_box(f"Interior_CenterVent_{tag}", (0.105, 0.018, 0.050),
                     (sx * 0.082, -0.356, 0.985), col, M["Trim_Black"], bevel=0.006, segs=1))
    asm(make_box("Interior_Radio_Head", (0.210, 0.016, 0.064), (0.0, -0.354, 0.920),
                 col, M["Trim_Black"], bevel=0.008, segs=2))
    asm(make_box("Interior_Radio_Display", (0.120, 0.006, 0.026), (0.0, -0.345, 0.924),
                 col, M["Gauge_Face"], bevel=0.002, segs=1))
    for sx, tag in ((-1, "R"), (1, "L")):
        asm(make_cylinder(f"Interior_Radio_Knob_{tag}", 0.012, 0.016,
                          (sx * 0.082, -0.342, 0.920), col, M["Interior_Silver"],
                          axis="Y", segments=16))
    for k, kx in enumerate((-0.100, 0.0, 0.100)):
        asm(make_cylinder(f"Interior_HVAC_Knob_{k + 1}", 0.019, 0.016,
                          (kx, -0.354, 0.845), col, M["Interior_Plastic"], axis="Y",
                          segments=20))
        asm(make_box(f"Interior_HVAC_Knob_{k + 1}_Mark", (0.004, 0.004, 0.014),
                     (kx, -0.344, 0.851), col, M["Interior_Silver"], bevel=0.001, segs=1))

    T = Matrix.Translation((0.0, DASH_FACE_DY, 0.0))
    for o in bpy.data.objects:
        if o not in before:
            o.matrix_world = T @ o.matrix_world


def build_steering_wheel(M):
    col = COL["interior"]

    def asm(o):
        o["assembly"] = "interior"
        return o

    # steering wheel hub sits ~45 mm below the cluster centre so the dials are
    # seen in the upper opening instead of behind the horizontal spokes
    wc = Vector((0.370, -0.330, 0.885))
    nsw = Vector((0.0, 0.94, 0.34)).normalized()
    F = frame_matrix(wc, nsw, x_hint=(1, 0, 0))
    R = 0.190
    asm(make_torus("Interior_SteeringWheel_Rim", R, 0.020, F, col, M["Interior_Vinyl"]))

    # four spokes: two horizontal, two angled downwards
    for sx, tag in ((-1, "R"), (1, "L")):
        sp = make_box(f"Interior_SteeringWheel_Spoke_{tag}", (0.150, 0.034, 0.020),
                      (0, 0, 0), col, M["Interior_Plastic"], bevel=0.008, segs=2)
        sp.matrix_world = F @ Matrix.Translation((sx * 0.100, 0.0, -0.004))
        asm(sp)
    # frame local +Y is down, so the two angled spokes use +0.835
    for sx, tag, dy in ((-1, "LowR", 0.835), (1, "LowL", 0.835)):
        dx = sx * 0.550
        n = math.hypot(dx, dy)
        dx, dy = dx / n, dy / n
        ang = math.atan2(-dx, dy)
        sp = make_box(f"Interior_SteeringWheel_Spoke_{tag}", (0.034, 0.135, 0.020),
                      (0, 0, 0), col, M["Interior_Plastic"], bevel=0.008, segs=2)
        sp.matrix_world = F @ Matrix.Translation((dx * 0.112, dy * 0.112, -0.006)) @ \
            Matrix.Rotation(ang, 4, "Z")
        asm(sp)

    # plain blank horn pad (no crest or lettering)
    pad = make_box("Interior_SteeringWheel_Hub", (0.135, 0.115, 0.048), (0, 0, 0), col,
                   M["Interior_Plastic"], bevel=0.026, segs=3)
    pad.matrix_world = F @ Matrix.Translation((0.0, 0.004, 0.006))
    asm(pad)

    colm = make_cylinder("Interior_Steering_Column", 0.030, 0.300, (0, 0, 0), col,
                         M["Interior_Plastic"], axis="Z", segments=20)
    colm.matrix_world = F @ Matrix.Translation((0, 0, -0.165))
    asm(colm)

    # indicator + wiper column stalks
    for sx, tag in ((-1, "R"), (1, "L")):
        st = make_box(f"Interior_Column_Stalk_{tag}", (0.016, 0.130, 0.016), (0, 0, 0), col,
                      M["Trim_Black"], bevel=0.005, segs=1)
        st.matrix_world = F @ Matrix.Translation((sx * 0.085, 0.010, -0.150)) @ \
            Matrix.Rotation(deg(-10.0), 4, "X") @ Matrix.Translation((0, 0.060, 0))
        asm(st)


def build_console_and_floor(M):
    col = COL["interior"]

    def asm(o):
        o["assembly"] = "interior"
        return o

    # cockpit carpet + firewall trim panel.  The carpet reaches forward into the
    # pedal-box recess and the firewall closes the recess (FOOTWELL_DY).
    asm(make_box("Interior_Floor_Carpet", (1.360, 2.060, 0.030), (0.0, 0.050, 0.285),
                 col, M["Interior_Carpet"], bevel=0.010, segs=1))
    asm(make_box("Interior_Firewall_Panel", (1.400, 0.024, 0.340),
                 (0.0, -0.596 + FOOTWELL_DY - 0.012, 0.430),
                 col, M["Interior_Plastic"], bevel=0.010, segs=1))

    # centre tunnel with 5-speed manual lever and handbrake
    asm(make_box("Interior_CenterConsole", (0.200, 1.120, 0.220), (0.0, 0.050, 0.400),
                 col, M["Interior_Plastic"], bevel=0.030, segs=2))
    asm(make_cylinder("Interior_GearLever_Boot", 0.040, 0.070, (0.0, -0.180, 0.545),
                      col, M["Interior_Vinyl"], axis="Z", segments=24, radius2=0.022))
    asm(make_cylinder("Interior_GearLever_Shaft", 0.010, 0.150, (0.0, -0.180, 0.630),
                      col, M["Interior_Silver"], axis="Z", segments=16))
    asm(make_uv_sphere("Interior_GearLever_Knob", (0.025, 0.025, 0.032),
                       Matrix.Translation((0.0, -0.180, 0.705)), col,
                       M["Interior_Vinyl"], segments=24, rings=14))
    asm(make_box("Interior_Handbrake_Boot", (0.055, 0.160, 0.040), (0.060, 0.240, 0.520),
                 col, M["Interior_Vinyl"], bevel=0.014, segs=2))
    hb = make_box("Interior_Handbrake_Lever", (0.022, 0.175, 0.022), (0.060, 0.270, 0.580),
                  col, M["Interior_Plastic"], bevel=0.006, segs=1, rot=(deg(-18.0), 0, 0))
    asm(hb)
    asm(make_box("Interior_Handbrake_Grip", (0.032, 0.095, 0.032), (0.060, 0.330, 0.590),
                 col, M["Interior_Vinyl"], bevel=0.012, segs=2, rot=(deg(-18.0), 0, 0)))

    # parcel shelf under the rear window
    asm(make_box("Interior_Rear_ParcelShelf", (1.260, 0.130, 0.022), (0.0, 1.060, 0.935),
                 col, M["Interior_Plastic"], bevel=0.010, segs=1))

    # interior rear-view mirror
    asm(make_cylinder("Interior_Mirror_Stem", 0.008, 0.070, (0.0, -0.192, 1.242),
                      col, M["Interior_Plastic"], axis="Z", segments=12))
    asm(make_box("Interior_RearView_Mirror", (0.200, 0.022, 0.050), (0.0, -0.200, 1.195),
                 col, M["Interior_Plastic"], bevel=0.020, segs=2))
    asm(make_box("Interior_RearView_Mirror_Glass", (0.180, 0.004, 0.040),
                 (0.0, -0.187, 1.195), col, M["Mirror_Glass"], bevel=0.004, segs=1))


def build_door_cards(M):
    col = COL["interior"]
    for sx, side in ((1, "L"), (-1, "R")):
        def asm(o):
            o["assembly"] = "interior"
            return o
        asm(make_box(f"Interior_DoorCard_{side}", (0.026, 1.560, 0.440),
                     (sx * 0.700, 0.130, 0.600), col, M["Interior_Plastic"],
                     bevel=0.012, segs=2))
        asm(make_box(f"Interior_DoorCard_Upper_{side}", (0.028, 1.560, 0.150),
                     (sx * 0.698, 0.130, 0.795), col, M["Interior_Fabric"],
                     bevel=0.012, segs=2))
        asm(make_box(f"Interior_DoorArmrest_{side}", (0.062, 0.560, 0.050),
                     (sx * 0.672, 0.100, 0.685), col, M["Interior_Vinyl"],
                     bevel=0.018, segs=2))
        # manual wind-up window crank
        asm(make_cylinder(f"Interior_WindowCrank_{side}_Hub", 0.016, 0.014,
                          (sx * 0.680, -0.220, 0.560), col, M["Interior_Plastic"],
                          axis="X", segments=18))
        asm(make_box(f"Interior_WindowCrank_{side}_Arm", (0.012, 0.016, 0.085),
                     (sx * 0.664, -0.220, 0.600), col, M["Interior_Plastic"],
                     bevel=0.005, segs=1))
        asm(make_cylinder(f"Interior_WindowCrank_{side}_Knob", 0.012, 0.030,
                          (sx * 0.650, -0.220, 0.645), col, M["Interior_Plastic"],
                          axis="X", segments=14))


def build_shifted_seat(M, x, tag):
    """Build a front seat and move it to the ergonomically solved position.

    The backrest group (backrest, insert / accent, bolsters, headrest, shoulder
    harness) is pushed rearwards by SEAT_BACK_DY and the bolsters outboard by
    SEAT_BOLSTER_DX, see the constants above.
    """
    before = set(bpy.data.objects)
    build_front_seat(M, x, tag)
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
    build_dashboard(M)
    build_steering_wheel(M)
    build_console_and_floor(M)
    build_shifted_seat(M, 0.370, "L")
    build_shifted_seat(M, -0.370, "R")
    build_rear_seats(M)
    build_door_cards(M)
