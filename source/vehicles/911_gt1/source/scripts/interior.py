"""Simplified but readable race interior: dash, gauges, wheel, bucket seats, harnesses, cage."""
import bpy
import math
from mathutils import Vector, Matrix
from lib import (COL, deg, clamp, lerp, new_mesh, add_bevel, shade, make_box, make_cylinder,
                 make_uv_sphere, polyline_curve, frame_matrix, add_bevel)

# Driver ergonomics: the GT1 greenhouse is raised (see body.py CANOPY_TABLE) and
# the front seats are moved forward / down so that the reference driver
# (source/vehicles/tools/ergonomics.py, Dr_170 with a low-profile helmet) reaches the
# 9:30 / 2:30 rim grips and keeps headroom under the new roof.
# Values solved with source/vehicles/tools/solve_cockpit_fit.py against this .blend.
SEAT_DY = -0.257
SEAT_DZ = -0.077
FLOOR_DZ = -0.040

# Seat frame, solved with source/vehicles/tools/solve_seat_frame.py against this .blend.
# Cushion surface 0.347 -> shoulder 0.951 -> head centre 1.171 (build frame).
# The backrest reaches 0.10 above the shoulder girdle, the headrest centre sits
# 0.02 below the head centre.
SEAT_BACK_CZ = 0.679       # backrest centre, build frame
SEAT_BACK_H = 0.742        # backrest box height (tilt included)
SEAT_HEAD_OFFSET = 0.507   # headrest offset along the tilted backrest axis

# Seat depth (2026-12-26): with the solved seat position the H point used to sit
# *inside* the backrest volume (backrest front face 0.06-0.11 m in front of the
# reference driver's spine axis).  The backrest group is pushed rearwards until
# its front face is 0.085 m behind that axis (driver asset: back surface 0.075 m
# + 0.010 m clearance); the backrest bolsters move outboard so the shoulders
# clear them.  Cushion and H point are untouched, so the solved reach and
# headroom stay valid.
SEAT_BACK_DY = 0.142
SEAT_BOLSTER_DX = 0.030
HARNESS_BAR_Z = 0.951      # shoulder height: the shoulder straps land here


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


def _circle_pts(radius, n=40, z=0.0):
    return [(radius * math.cos(2 * math.pi * i / n), radius * math.sin(2 * math.pi * i / n), z)
            for i in range(n)]


def build_seat(M, x, tag):
    col = COL["interior"]
    tilt = deg(-14.0)
    rl = "L" if x > 0 else "R"
    # seat rails
    rail = make_box(f"Interior_Seat_{tag}_Rail", (0.44, 0.50, 0.045), (x, -0.24, 0.212),
                    col, M["Carbon_Matte"], bevel=0.010)
    rail["assembly"] = "interior"
    # cushion
    cush = make_box(f"Interior_Seat_{tag}_Cushion", (0.42, 0.48, 0.105), (x, -0.24, 0.278),
                    col, M["Alcantara_Charcoal"], bevel=0.038, segs=3, rot=(deg(-4.0), 0, 0))
    cush["assembly"] = "interior"
    # red accent insert
    acc1 = make_box(f"Interior_Seat_{tag}_Accent_Cushion", (0.145, 0.42, 0.111), (x, -0.24, 0.279),
                    col, M["Accent_Red"], bevel=0.030, segs=2, rot=(deg(-4.0), 0, 0))
    acc1["assembly"] = "interior"
    # side bolsters of the cushion
    for s, sd in ((1, "L"), (-1, "R")):
        bol = make_box(f"Interior_Seat_{tag}_Bolster_Cushion_{sd}", (0.060, 0.43, 0.125),
                       (x + s * 0.203, -0.24, 0.305), col, M["Alcantara_Charcoal"],
                       bevel=0.028, segs=2, rot=(deg(-4.0), 0, 0))
        bol["assembly"] = "interior"
    # backrest + headrest (sized from the reference driver, see SEAT_BACK_*)
    bc = Vector((x, 0.020, SEAT_BACK_CZ))
    back = make_box(f"Interior_Seat_{tag}_Backrest", (0.42, 0.100, SEAT_BACK_H), (x, 0.020, SEAT_BACK_CZ),
                    col, M["Alcantara_Charcoal"], bevel=0.038, segs=3, rot=(tilt, 0, 0))
    back["assembly"] = "interior"
    acc2 = make_box(f"Interior_Seat_{tag}_Accent_Back", (0.145, 0.104, 0.574), (x, 0.020, SEAT_BACK_CZ),
                    col, M["Accent_Red"], bevel=0.030, segs=2, rot=(tilt, 0, 0))
    acc2["assembly"] = "interior"
    for s, sd in ((1, "L"), (-1, "R")):
        bol = make_box(f"Interior_Seat_{tag}_Bolster_Back_{sd}", (0.060, 0.125, 0.652),
                       (x + s * 0.203, 0.020, SEAT_BACK_CZ), col, M["Alcantara_Charcoal"],
                       bevel=0.028, segs=2, rot=(tilt, 0, 0))
        bol["assembly"] = "interior"
    hb = bc + Matrix.Rotation(tilt, 3, "X") @ Vector((0, 0, SEAT_HEAD_OFFSET))
    head = make_box(f"Interior_Seat_{tag}_Headrest", (0.255, 0.092, 0.135),
                    (x, hb.y, hb.z), col, M["Alcantara_Charcoal"], bevel=0.034, segs=3,
                    rot=(tilt, 0, 0))
    head["assembly"] = "interior"
    # yellow racing harness: shoulder straps + lap straps.  The shoulder
    # straps run from the harness bar (shoulder height) over the shoulder and
    # down to the lap anchor, so they are aimed at both ends.
    for s, sd in ((1, "L"), (-1, "R")):
        top = Vector((s * 0.073, 0.075, HARNESS_BAR_Z))          # harness bar
        bot = Vector((s * 0.073, -0.236, 0.336))                 # lap anchor
        mid = (top + bot) * 0.5
        d = top - bot
        pitch = math.atan2(d.y, d.z)
        mat_b = Matrix.Translation((x, mid.y, mid.z)) @ Matrix.Rotation(pitch, 4, "X")
        st = make_box(f"Interior_Seat_{tag}_Harness_Shoulder_{sd}", (0.043, 0.008, d.length),
                      (0, 0, 0), col, M["Harness_Yellow"], bevel=0.003, segs=1)
        st.matrix_world = mat_b
        st["assembly"] = "interior"
        mat_c = Matrix.Translation((x, -0.24, 0.278)) @ Matrix.Rotation(deg(-4.0), 4, "X") @ \
                Matrix.Translation((s * 0.073, 0.00, 0.0585))
        sl = make_box(f"Interior_Seat_{tag}_Harness_Lap_{sd}", (0.043, 0.30, 0.008),
                      (0, 0, 0), col, M["Harness_Yellow"], bevel=0.003, segs=1)
        sl.matrix_world = mat_c
        sl["assembly"] = "interior"


def build_dashboard_and_wheel(M):
    col = COL["interior"]
    dash = make_box("Interior_Dashboard", (1.22, 0.38, 0.135), (0.0, -1.045, 0.635),
                    col, M["Alcantara_Charcoal"], bevel=0.045, segs=3)
    dash["assembly"] = "interior"
    cowl = make_uv_sphere("Interior_Dash_Cowl", (0.60, 0.20, 0.058),
                          Matrix.Translation((0.0, -1.075, 0.705)), col,
                          M["Alcantara_Charcoal"], segments=40, rings=16)
    cowl["assembly"] = "interior"
    pod = make_uv_sphere("Interior_Instrument_Binnacle", (0.205, 0.095, 0.078),
                         Matrix.Translation((0.31, -0.955, 0.715)), col,
                         M["Alcantara_Charcoal"], segments=36, rings=16)
    pod["assembly"] = "interior"
    # two round gauges facing the driver
    n = Vector((0.0, 0.97, 0.24)).normalized()
    for k, (gx, rad) in enumerate(((0.375, 0.046), (0.245, 0.043))):
        origin = Vector((gx, -0.868, 0.716))
        F = frame_matrix(origin, n, x_hint=(1, 0, 0))
        face = make_cylinder(f"Interior_Gauge_{k + 1}_Face", rad, 0.008, (0, 0, 0), col,
                             M["Interior_GaugeFace"], axis="Z", segments=40, bevel=0.002)
        face.matrix_world = F
        face["assembly"] = "interior"
        ring_pts = [F @ Vector((rad * 1.06 * math.cos(2 * math.pi * i / 40),
                                rad * 1.06 * math.sin(2 * math.pi * i / 40), 0.006)) for i in range(40)]
        polyline_curve(f"Interior_Gauge_{k + 1}_Bezel", ring_pts, 0.0045, col, M["Chrome"], cyclic=True)
        nd = make_box(f"Interior_Gauge_{k + 1}_Needle", (0.004, rad * 0.88, 0.002), (0, 0, 0),
                      col, M["Interior_GaugeNeedle"])
        nd.matrix_world = F @ Matrix.Translation((0.010, rad * 0.30, 0.008)) @ Matrix.Rotation(deg(38 - k * 62), 4, "Z")
        nd["assembly"] = "interior"

    # steering wheel
    wc = Vector((0.31, -0.64, 0.66))
    nsw = Vector((0.0, 0.86, 0.50)).normalized()
    F = frame_matrix(wc, nsw, x_hint=(1, 0, 0))
    R = 0.165
    rim = make_torus("Interior_SteeringWheel_Rim", R, 0.019, F, col, M["Leather_Black"])
    rim["assembly"] = "interior"
    # 3 spokes
    spoke_specs = [("L", (0.088, 0.0), 0.0, (0.125, 0.030, 0.014)),
                   ("R", (-0.088, 0.0), 0.0, (0.125, 0.030, 0.014)),
                   ("Bottom", (0.0, 0.088), deg(90.0), (0.125, 0.030, 0.014))]
    for nm_, off, ang, size in spoke_specs:
        sp = make_box(f"Interior_SteeringWheel_Spoke_{nm_}", size, (0, 0, 0), col,
                      M["Metal_Dark"], bevel=0.008, segs=2)
        sp.matrix_world = F @ Matrix.Translation((off[0], off[1], -0.004)) @ Matrix.Rotation(ang, 4, "Z")
        sp["assembly"] = "interior"
    hub = make_cylinder("Interior_SteeringWheel_Hub", 0.050, 0.036, (0, 0, 0), col,
                        M["Carbon_Matte"], axis="Z", segments=32, bevel=0.006)
    hub.matrix_world = F @ Matrix.Translation((0, 0, -0.010))
    hub["assembly"] = "interior"
    marker = make_box("Interior_SteeringWheel_TopMarker", (0.030, 0.014, 0.008), (0, 0, 0),
                      col, M["Harness_Yellow"], bevel=0.003, segs=1)
    marker.matrix_world = F @ Matrix.Translation((0, -R, 0.014))
    marker["assembly"] = "interior"
    colm = make_cylinder("Interior_Steering_Column", 0.025, 0.24, (0, 0, 0), col,
                         M["Trim_Black"], axis="Z", segments=20)
    colm.matrix_world = F @ Matrix.Translation((0, 0, -0.14))
    colm["assembly"] = "interior"

    # centre console + shifter + handbrake
    cons = make_box("Interior_CenterConsole", (0.16, 0.82, 0.22), (0.0, -0.24, 0.265),
                    col, M["Carbon_Matte"], bevel=0.030, segs=2)
    cons["assembly"] = "interior"
    lever = make_cylinder("Interior_GearLever", 0.012, 0.16, (0.0, -0.30, 0.415), col,
                          M["Aluminum_Satin"], axis="Z", segments=20)
    lever["assembly"] = "interior"
    knob = make_uv_sphere("Interior_GearKnob", (0.030, 0.030, 0.032),
                          Matrix.Translation((0.0, -0.30, 0.500)), col, M["Leather_Black"],
                          segments=24, rings=12)
    knob["assembly"] = "interior"
    brake = make_box("Interior_Handbrake", (0.035, 0.200, 0.036), (0.052, -0.33, 0.385),
                     col, M["Aluminum_Satin"], bevel=0.012, segs=2,
                     rot=(deg(12.0), 0, deg(-6.0)))
    brake["assembly"] = "interior"
    # small switch panel on the console
    sw = make_box("Interior_SwitchPanel", (0.095, 0.16, 0.012), (0.0, -0.06, 0.382),
                  col, M["Carbon_Weave"], bevel=0.005, segs=1)
    sw["assembly"] = "interior"
    for k, yy in enumerate((-0.105, -0.06, -0.015)):
        tog = make_box(f"Interior_ToggleSwitch_{k + 1}", (0.010, 0.020, 0.024),
                       (0.0, yy, 0.398), col, M["Anodized_Red"] if k == 0 else M["Aluminum_Satin"],
                       bevel=0.003, segs=1)
        tog["assembly"] = "interior"


def build_cage_and_floor(M):
    col = COL["interior"]
    hoop = [(-0.56, 0.06, 0.14), (-0.56, 0.06, 0.62), (-0.515, 0.06, 0.92),
            (-0.36, 0.06, 1.065), (0.0, 0.06, 1.09), (0.36, 0.06, 1.065),
            (0.515, 0.06, 0.92), (0.56, 0.06, 0.62), (0.56, 0.06, 0.14)]
    b1 = polyline_curve("Interior_RollBar_MainHoop", hoop, 0.019, col, M["Metal_Dark"],
                        cyclic=False, bevel_res=3)
    b1["assembly"] = "interior"
    bar = polyline_curve("Interior_RollBar_HarnessBar",
                         [(-0.55, 0.075, HARNESS_BAR_Z), (0.55, 0.075, HARNESS_BAR_Z)],
                         0.017, col, M["Metal_Dark"], cyclic=False, bevel_res=3)
    bar["assembly"] = "interior"
    # diagonal rear braces dropping to the rear deck area
    for sx, sd in ((1, "L"), (-1, "R")):
        diag = polyline_curve(f"Interior_RollBar_Brace_{sd}",
                              [(sx * 0.50, 0.08, 0.95), (sx * 0.46, 0.62, 0.90),
                               (sx * 0.44, 0.90, 0.80)], 0.016, col, M["Metal_Dark"],
                              cyclic=False, bevel_res=3)
        diag["assembly"] = "interior"
    tray = make_box("Interior_Floor_Tray", (1.24, 1.72, 0.030),
                    (0.0, -0.30, 0.150 + FLOOR_DZ),
                    col, M["Carbon_Matte"], bevel=0.012, segs=1)
    tray["assembly"] = "interior"
    tunnel = make_box("Interior_Transmission_Tunnel", (0.24, 1.35, 0.14), (0.0, -0.25, 0.220),
                      col, M["Carbon_Matte"], bevel=0.035, segs=2)
    tunnel["assembly"] = "interior"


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
    build_dashboard_and_wheel(M)
    build_shifted_seat(M, 0.30, "L")
    build_shifted_seat(M, -0.30, "R")
    build_cage_and_floor(M)
