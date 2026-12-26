"""Model Y minimalist interior: floating landscape touchscreen, two-spoke-scroll
steering wheel (no instrument cluster), two front seats + three-seat rear bench,
high centre console, door cards and cargo area.

Left-hand drive (driver at +X). Black vegan leather / charcoal alcantara.
Plain steering pad and plain screen: no crests, no lettering.
"""
import bpy
import math
from mathutils import Vector, Matrix
from lib import (COL, deg, clamp, lerp, new_mesh, add_bevel, shade, make_box,
                 make_cylinder, make_uv_sphere, polyline_curve, frame_matrix)

# Driver ergonomics: the front seats are shifted forward and the yoke is moved
# back toward the driver so that the reference driver
# (source/vehicles/tools/ergonomics.py, Dr_170 with a low-profile helmet) reaches the
# 9:30 / 2:30 rim grips with 4 cm of arm margin and keeps 3 cm of headroom.
# Values solved with source/vehicles/tools/solve_cockpit_fit.py against this .blend.
SEAT_DY = -0.200
SEAT_DZ = 0.000
WHEEL_DY = 0.183          # yoke moved rearward; the column grows with it

# Seat frame, solved with source/vehicles/tools/solve_seat_frame.py against this .blend.
# Cushion surface 0.542 -> shoulder 1.144 -> head centre 1.364 (build frame).
# The backrest reaches 0.10 above the shoulder girdle, the headrest centre sits
# 0.02 below the head centre.
SEAT_BACK_CZ = 0.873       # backrest centre, build frame
SEAT_BACK_H = 0.737        # backrest box height (tilt included)
SEAT_HEAD_OFFSET = 0.508   # headrest offset along the tilted backrest axis

# Seat depth (2026-12-26): with the solved seat position the H point used to sit
# *inside* the backrest volume (backrest front face 0.06-0.11 m in front of the
# reference driver's spine axis).  The backrest group is pushed rearwards until
# its front face is 0.085 m behind that axis (driver asset: back surface 0.075 m
# + 0.010 m clearance); the backrest bolsters move outboard so the shoulders
# clear them.  Cushion and H point are untouched, so the solved reach and
# headroom stay valid.
SEAT_BACK_DY = 0.191
SEAT_BOLSTER_DX = 0.030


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
    tilt = deg(-15.0)

    def asm(o):
        o["assembly"] = "interior"
        return o

    asm(make_box(f"Interior_Seat_{tag}_Rail", (0.40, 0.50, 0.050), (x, 0.000, 0.360),
                 col, M["Carbon_Matte"], bevel=0.010))
    asm(make_box(f"Interior_Seat_{tag}_Cushion", (0.44, 0.500, 0.140), (x, 0.000, 0.455),
                 col, M["Leather_Black"], bevel=0.045, segs=3, rot=(deg(-4.0), 0, 0)))
    asm(make_box(f"Interior_Seat_{tag}_Insert_Cushion", (0.200, 0.420, 0.144),
                 (x, -0.006, 0.456), col, M["Alcantara_Charcoal"], bevel=0.030, segs=2,
                 rot=(deg(-4.0), 0, 0)))
    for s, sd in ((1, "L"), (-1, "R")):
        asm(make_box(f"Interior_Seat_{tag}_Bolster_Cushion_{sd}", (0.070, 0.450, 0.165),
                     (x + s * 0.200, 0.000, 0.492), col, M["Leather_Black"],
                     bevel=0.030, segs=2, rot=(deg(-4.0), 0, 0)))

    bc = Vector((x, 0.235, SEAT_BACK_CZ))
    asm(make_box(f"Interior_Seat_{tag}_Backrest", (0.440, 0.115, SEAT_BACK_H), bc,
                 col, M["Leather_Black"], bevel=0.040, segs=3, rot=(tilt, 0, 0)))
    asm(make_box(f"Interior_Seat_{tag}_Insert_Back", (0.200, 0.120, 0.547), bc,
                 col, M["Alcantara_Charcoal"], bevel=0.028, segs=2, rot=(tilt, 0, 0)))
    for s, sd in ((1, "L"), (-1, "R")):
        asm(make_box(f"Interior_Seat_{tag}_Bolster_Back_{sd}", (0.070, 0.140, 0.642),
                     (x + s * 0.200, 0.235, SEAT_BACK_CZ), col, M["Leather_Black"],
                     bevel=0.030, segs=2, rot=(tilt, 0, 0)))

    hb = bc + Matrix.Rotation(tilt, 3, "X") @ Vector((0, 0, SEAT_HEAD_OFFSET))
    asm(make_box(f"Interior_Seat_{tag}_Headrest", (0.260, 0.120, 0.160),
                 (x, hb.y, hb.z), col, M["Leather_Black"], bevel=0.040, segs=3,
                 rot=(tilt, 0, 0)))


def build_rear_seats(M):
    col = COL["interior"]
    tilt = deg(-18.0)

    def asm(o):
        o["assembly"] = "interior"
        return o

    asm(make_box("Interior_RearSeat_Cushion", (1.260, 0.520, 0.140), (0.0, 0.940, 0.470),
                 col, M["Leather_Black"], bevel=0.045, segs=3, rot=(deg(-4.0), 0, 0)))
    asm(make_box("Interior_RearSeat_Insert", (1.040, 0.440, 0.144), (0.0, 0.934, 0.471),
                 col, M["Alcantara_Charcoal"], bevel=0.030, segs=2, rot=(deg(-4.0), 0, 0)))
    bc = Vector((0.0, 1.215, 0.790))
    asm(make_box("Interior_RearSeat_Backrest", (1.260, 0.115, 0.580), bc,
                 col, M["Leather_Black"], bevel=0.040, segs=3, rot=(tilt, 0, 0)))
    asm(make_box("Interior_RearSeat_Insert_Back", (1.040, 0.120, 0.430), bc,
                 col, M["Alcantara_Charcoal"], bevel=0.028, segs=2, rot=(tilt, 0, 0)))
    hb = bc + Matrix.Rotation(tilt, 3, "X") @ Vector((0, 0, 0.305))
    for hx, tag in ((0.420, "L"), (0.0, "C"), (-0.420, "R")):
        asm(make_box(f"Interior_RearSeat_Headrest_{tag}", (0.240, 0.110, 0.140),
                     (hx, hb.y, hb.z), col, M["Leather_Black"], bevel=0.038, segs=3,
                     rot=(tilt, 0, 0)))


def build_dashboard_and_screen(M):
    col = COL["interior"]

    def asm(o):
        o["assembly"] = "interior"
        return o

    # clean horizontal dash slab with a slim silver accent strip
    asm(make_box("Interior_Dashboard", (1.440, 0.240, 0.130), (0.0, -0.905, 0.955),
                 col, M["Alcantara_Charcoal"], bevel=0.045, segs=3))
    asm(make_box("Interior_Dashboard_Trim", (1.360, 0.020, 0.032), (0.0, -0.786, 0.940),
                 col, M["Interior_Silver"], bevel=0.006, segs=1))
    asm(make_box("Interior_Dashboard_Vent", (1.300, 0.016, 0.022), (0.0, -0.784, 0.982),
                 col, M["Trim_Black"], bevel=0.005, segs=1))
    asm(make_box("Interior_Footwell_Panel", (1.420, 0.030, 0.500), (0.0, -1.030, 0.610),
                 col, M["Interior_Plastic"], bevel=0.010, segs=1))
    asm(make_uv_sphere("Interior_Dash_Cowl", (0.660, 0.150, 0.045),
                       Matrix.Translation((0.0, -0.960, 0.955)), col,
                       M["Alcantara_Charcoal"], segments=40, rings=16))

    # central 15-inch landscape touchscreen on a short pedestal
    asm(make_box("Interior_Screen_Stand", (0.100, 0.090, 0.070), (0.0, -0.790, 0.985),
                 col, M["Interior_Plastic"], bevel=0.015, segs=2))
    srot = (deg(14.0), 0, 0)
    asm(make_box("Interior_Touchscreen_Bezel", (0.412, 0.016, 0.268), (0.0, -0.742, 1.010),
                 col, M["Trim_Black"], bevel=0.006, segs=2, rot=srot))
    asm(make_box("Interior_Touchscreen_Glass", (0.396, 0.006, 0.250), (0.0, -0.733, 1.012),
                 col, M["Screen_Glass"], bevel=0.003, segs=1, rot=srot))

    # slim side vents at the dash ends
    for sx, side in ((1, "L"), (-1, "R")):
        asm(make_box(f"Interior_SideVent_{side}", (0.060, 0.028, 0.034),
                     (sx * 0.690, -0.820, 0.985), col, M["Trim_Black"], bevel=0.008,
                     segs=1))


def build_steering_wheel(M):
    col = COL["interior"]

    def asm(o):
        o["assembly"] = "interior"
        return o

    wc = Vector((0.370, -0.560 + WHEEL_DY, 1.000))
    nsw = Vector((0.0, 0.94, 0.34)).normalized()
    F = frame_matrix(wc, nsw, x_hint=(1, 0, 0))
    R = 0.185
    asm(make_torus("Interior_SteeringWheel_Rim", R, 0.021, F, col, M["Leather_Black"]))

    # frame local +Y is down, so the bottom spoke uses +0.100 (6 o'clock)
    for tag, off, size in (("L", (0.098, 0.0), (0.140, 0.032, 0.020)),
                           ("R", (-0.098, 0.0), (0.140, 0.032, 0.020)),
                           ("Bottom", (0.0, 0.100), (0.032, 0.130, 0.020))):
        sp = make_box(f"Interior_SteeringWheel_Spoke_{tag}", size, (0, 0, 0), col,
                      M["Interior_Plastic"], bevel=0.008, segs=2)
        sp.matrix_world = F @ Matrix.Translation((off[0], off[1], -0.004))
        asm(sp)
    # blank leather hub pad
    pad = make_box("Interior_SteeringWheel_Hub", (0.148, 0.124, 0.052), (0, 0, 0), col,
                   M["Leather_Black"], bevel=0.028, segs=3)
    pad.matrix_world = F @ Matrix.Translation((0.0, 0.004, 0.004))
    asm(pad)
    # two scroll rollers on the left / right spokes
    for sx, tag in ((-1, "R"), (1, "L")):
        roller = make_cylinder(f"Interior_SteeringWheel_Scroll_{tag}", 0.012, 0.030,
                               (0, 0, 0), col, M["Interior_Silver"], axis="Y", segments=18)
        roller.matrix_world = F @ Matrix.Translation((sx * 0.092, 0.0, 0.012))
        asm(roller)
        # small spoke button cluster housing
        btn = make_box(f"Interior_SteeringWheel_Button_{tag}", (0.046, 0.040, 0.014),
                       (0, 0, 0), col, M["Interior_Plastic"], bevel=0.006, segs=2)
        btn.matrix_world = F @ Matrix.Translation((sx * 0.092, 0.0, 0.006))
        asm(btn)
    col_len = 0.260 + WHEEL_DY
    colm = make_cylinder("Interior_Steering_Column", 0.028, col_len, (0, 0, 0), col,
                         M["Interior_Plastic"], axis="Z", segments=20)
    colm.matrix_world = F @ Matrix.Translation((0, 0, -(col_len * 0.5 + 0.015)))
    asm(colm)
    # left / right column stalks (gear + indicator)
    for sx, tag in ((-1, "R"), (1, "L")):
        st = make_box(f"Interior_Column_Stalk_{tag}", (0.016, 0.130, 0.016), (0, 0, 0), col,
                      M["Trim_Black"], bevel=0.005, segs=1)
        st.matrix_world = F @ Matrix.Translation((sx * 0.085, 0.010, -0.145)) @ \
            Matrix.Rotation(deg(-12.0), 4, "X") @ Matrix.Translation((0, 0.060, 0))
        asm(st)


def build_console_and_floor(M):
    col = COL["interior"]

    def asm(o):
        o["assembly"] = "interior"
        return o

    # cockpit carpet + cargo floor
    asm(make_box("Interior_Floor_Carpet", (1.440, 2.060, 0.025), (0.0, -0.010, 0.322),
                 col, M["Interior_Carpet"], bevel=0.010, segs=1))
    asm(make_box("Interior_Cargo_Floor", (1.040, 1.060, 0.035), (0.0, 1.580, 0.465),
                 col, M["Interior_Carpet"], bevel=0.010, segs=1))

    # high floating centre console bridge with armrest, wireless pad, cup holders
    asm(make_box("Interior_CenterConsole", (0.240, 1.020, 0.280), (0.0, -0.330, 0.480),
                 col, M["Interior_Plastic"], bevel=0.035, segs=2))
    asm(make_box("Interior_Console_Armrest", (0.220, 0.340, 0.070), (0.0, 0.050, 0.655),
                 col, M["Leather_Black"], bevel=0.022, segs=2))
    asm(make_box("Interior_Wireless_Pad", (0.180, 0.190, 0.010), (0.0, -0.600, 0.628),
                 col, M["Alcantara_Charcoal"], bevel=0.006, segs=1))
    for k, kx in enumerate((-0.055, 0.055)):
        asm(make_cylinder(f"Interior_CupHolder_{k + 1}", 0.040, 0.016, (kx, -0.400, 0.626),
                          col, M["Trim_Black"], axis="Z", segments=24))
        asm(make_cylinder(f"Interior_CupHolder_{k + 1}_Well", 0.033, 0.018, (kx, -0.400, 0.614),
                          col, M["Intake_Dark"], axis="Z", segments=24))


def build_cargo(M):
    col = COL["interior"]

    def asm(o):
        o["assembly"] = "interior"
        return o

    # cargo side trims + tailgate sill
    for sx, side in ((1, "L"), (-1, "R")):
        asm(make_box(f"Interior_Cargo_Side_{side}", (0.030, 1.040, 0.420),
                     (sx * 0.505, 1.590, 0.640), col, M["Interior_Carpet"],
                     bevel=0.012, segs=1))
    asm(make_box("Interior_Cargo_Sill", (1.040, 0.100, 0.060), (0.0, 2.090, 0.500),
                 col, M["Interior_Plastic"], bevel=0.015, segs=2))


def build_door_cards(M):
    col = COL["interior"]
    for sx, side in ((1, "L"), (-1, "R")):
        card = make_box(f"Interior_DoorCard_{side}", (0.028, 1.580, 0.440),
                        (sx * 0.722, -0.150, 0.600), col, M["Interior_Plastic"],
                        bevel=0.015, segs=2)
        card["assembly"] = "interior"
        upper = make_box(f"Interior_DoorCard_Upper_{side}", (0.030, 1.580, 0.160),
                         (sx * 0.722, -0.150, 0.885), col, M["Alcantara_Charcoal"],
                         bevel=0.014, segs=2)
        upper["assembly"] = "interior"
        arm = make_box(f"Interior_DoorArmrest_{side}", (0.066, 0.620, 0.052),
                       (sx * 0.690, -0.160, 0.760), col, M["Leather_Black"],
                       bevel=0.018, segs=2)
        arm["assembly"] = "interior"
        pull = make_box(f"Interior_DoorPull_{side}", (0.020, 0.110, 0.022),
                        (sx * 0.680, -0.420, 0.860), col, M["Interior_Silver"],
                        bevel=0.006, segs=1)
        pull["assembly"] = "interior"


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
    build_dashboard_and_screen(M)
    build_steering_wheel(M)
    build_console_and_floor(M)
    build_shifted_seat(M, 0.370, "L")
    build_shifted_seat(M, -0.370, "R")
    build_rear_seats(M)
    build_cargo(M)
    build_door_cards(M)
