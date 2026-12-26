"""F40 road interior: dashboard, two-dial binnacle + triple aux gauges, steering
wheel, two bucket seats, console, bulkhead and door cards.

Left-hand drive (driver at +X). Black leather / charcoal alcantara / silver trim.
Plain steering-wheel pad and plain gauges: no crests, no lettering.

2026-12-26: driver compatibility is DEFERRED for the F40.  The cockpit is laid
out as a plain static interior under the reference 1.120 m roof and is no
longer solved around the reference driver (Dr_170, source/vehicles/tools/
ergonomics.py).  The seat push-back / lowering, the 80-90 mm cabin drop and the
pedal-box recess that only existed to seat Dr_170 are gone: the seat, steering
wheel and console sit at plain cabin proportions.  When the driver pass is
redone, re-solve this file against ergonomics.py and add the F40 back to the
driver pose / cockpit-fit checks.
"""
import bpy
import math
from mathutils import Vector, Matrix
from lib import (COL, deg, clamp, lerp, new_mesh, add_bevel, shade, make_box,
                 make_cylinder, make_uv_sphere, polyline_curve, frame_matrix)

# Cabin floor: the body shell's cockpit pocket floor sits at z = 0.085 (see
# body.py _cutter_cockpit); the carpet is 8 mm thick on top of it.
FLOOR_TOP = 0.093
CARPET_TOP = 0.093

# Seat frame: fixed-back racing bucket with an integrated headrest pad.
# Cushion surface ~0.238 -> backrest top 0.903 -> headrest top ~1.099, which
# still clears the headliner (canopy top 1.120 minus the 12 mm lining).
SEAT_X = 0.330             # lateral seat centre (+X = car left)
SEAT_BACK_CZ = 0.530       # backrest centre
SEAT_BACK_H = 0.741        # backrest box height (tilt included)
SEAT_HEAD_OFFSET = 0.506   # headrest offset along the tilted backrest axis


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

    # fixed-back racing bucket with integrated headrest pad
    asm(make_box(f"Interior_Seat_{tag}_Rail", (0.38, 0.48, 0.032), (x, 0.030, 0.109),
                 col, M["Carbon_Matte"], bevel=0.008))
    asm(make_box(f"Interior_Seat_{tag}_Cushion", (0.42, 0.480, 0.096), (x, 0.020, 0.173),
                 col, M["Leather_Black"], bevel=0.030, segs=3, rot=(deg(-4.0), 0, 0)))
    asm(make_box(f"Interior_Seat_{tag}_Insert_Cushion", (0.190, 0.400, 0.100),
                 (x, 0.012, 0.174), col, M["Alcantara_Charcoal"], bevel=0.024, segs=2,
                 rot=(deg(-4.0), 0, 0)))
    for s, sd in ((1, "L"), (-1, "R")):
        asm(make_box(f"Interior_Seat_{tag}_Bolster_Cushion_{sd}", (0.065, 0.430, 0.120),
                     (x + s * 0.195, 0.020, 0.185), col, M["Leather_Black"],
                     bevel=0.026, segs=2, rot=(deg(-4.0), 0, 0)))

    bc = Vector((x, 0.240, SEAT_BACK_CZ))
    asm(make_box(f"Interior_Seat_{tag}_Backrest", (0.420, 0.105, SEAT_BACK_H), bc,
                 col, M["Leather_Black"], bevel=0.038, segs=3, rot=(tilt, 0, 0)))
    asm(make_box(f"Interior_Seat_{tag}_Insert_Back", (0.190, 0.110, 0.544), bc,
                 col, M["Alcantara_Charcoal"], bevel=0.026, segs=2, rot=(tilt, 0, 0)))
    for s, sd in ((1, "L"), (-1, "R")):
        asm(make_box(f"Interior_Seat_{tag}_Bolster_Back_{sd}", (0.065, 0.130, 0.642),
                     (x + s * 0.195, 0.240, SEAT_BACK_CZ), col, M["Leather_Black"],
                     bevel=0.028, segs=2, rot=(tilt, 0, 0)))

    hb = bc + Matrix.Rotation(tilt, 3, "X") @ Vector((0, 0, SEAT_HEAD_OFFSET))
    asm(make_box(f"Interior_Seat_{tag}_Headrest", (0.250, 0.110, 0.130),
                 (x, hb.y, hb.z), col, M["Leather_Black"], bevel=0.036, segs=3,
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


def _gauge(tag, F, local_origin, rad, col, M, nang, prefix="Interior_Gauge"):
    def asm(o):
        o["assembly"] = "interior"
        return o

    face = make_cylinder(f"{prefix}_{tag}_Face", rad, 0.008, (0, 0, 0), col,
                         M["Gauge_Face"], axis="Z", segments=40, bevel=0.002)
    face.matrix_world = F @ Matrix.Translation(local_origin + Vector((0, 0, 0.004)))
    asm(face)
    ring_pts = [F @ (local_origin + Vector((rad * 1.07 * math.cos(2 * math.pi * i / 40),
                                            rad * 1.07 * math.sin(2 * math.pi * i / 40),
                                            0.008))) for i in range(40)]
    bz = polyline_curve(f"{prefix}_{tag}_Bezel", ring_pts, 0.0045, col,
                        M["Chrome"], cyclic=True)
    asm(bz)
    nd = make_box(f"{prefix}_{tag}_Needle", (0.0035, rad * 0.84, 0.002),
                  (0, 0, 0), col, M["Gauge_Needle"])
    nd.matrix_world = F @ Matrix.Translation(local_origin + Vector((0, 0, 0.011))) @ \
        Matrix.Rotation(deg(nang), 4, "Z") @ Matrix.Translation((0, rad * 0.30, 0))
    asm(nd)
    ticks = _gauge_ticks(F, 1.0, col, M["Interior_Silver"])
    ticks.name = f"{prefix}_{tag}_Ticks"
    ticks.matrix_world = F @ Matrix.Translation(local_origin + Vector((0, 0, 0.002))) @ \
        Matrix.Diagonal((rad, rad, 1.0, 1.0))
    asm(ticks)
    hub = make_cylinder(f"{prefix}_{tag}_Hub", 0.0065, 0.010, (0, 0, 0), col,
                        M["Chrome"], axis="Z", segments=16)
    hub.matrix_world = F @ Matrix.Translation(local_origin + Vector((0, 0, 0.013)))
    asm(hub)


def build_dashboard_and_cluster(M):
    col = COL["interior"]

    def asm(o):
        o["assembly"] = "interior"
        return o

    # main crash pad + lower fascia + footwell cover
    asm(make_box("Interior_Dashboard", (1.280, 0.350, 0.145), (0.0, -0.700, 0.700),
                 col, M["Alcantara_Charcoal"], bevel=0.045, segs=3))
    asm(make_box("Interior_Dashboard_Fascia", (1.240, 0.060, 0.120), (0.0, -0.555, 0.560),
                 col, M["Interior_Plastic"], bevel=0.020, segs=2))
    # front bulkhead of the footwell: straight under the car's own pedal-box
    # wall (y = -0.760); with the driver recess gone there is no reason to push
    # it 140 mm forward into the body.
    asm(make_box("Interior_Footwell_Panel", (1.260, 0.030, 0.530),
                 (0.0, -0.757, 0.350),
                 col, M["Interior_Plastic"], bevel=0.010, segs=1))
    asm(make_uv_sphere("Interior_Dash_Cowl", (0.600, 0.100, 0.050),
                       Matrix.Translation((0.0, -0.665, 0.752)), col,
                       M["Alcantara_Charcoal"], segments=40, rings=16))

    # instrument binnacle with two large dials (driver side, left) — the hood
    # ellipsoid stays behind the dial planes so the dials are not swallowed.
    gx = 0.330
    asm(make_uv_sphere("Interior_Instrument_Binnacle", (0.250, 0.072, 0.070),
                       Matrix.Translation((gx, -0.610, 0.712)), col,
                       M["Alcantara_Charcoal"], segments=40, rings=16))

    n = Vector((0.0, 0.96, 0.28)).normalized()
    F = frame_matrix((gx, -0.516, 0.712), n, x_hint=(1, 0, 0))
    for tag, lx, rad, nang in (("Speedo", 0.058, 0.050, 120.0),
                               ("Tach", -0.058, 0.050, 40.0)):
        _gauge(tag, F, Vector((lx, 0.0, 0.0)), rad, col, M, nang)

    # centre stack: three auxiliary gauges, radio blank, climate knobs, vents
    asm(make_box("Interior_CenterStack", (0.240, 0.075, 0.300), (0.0, -0.525, 0.610),
                 col, M["Interior_Plastic"], bevel=0.020, segs=2))
    # aux gauge row sits just below the vents so the vent frames do not clip them
    n2 = Vector((0.0, 0.96, 0.28)).normalized()
    F2 = frame_matrix((0.0, -0.485, 0.694), n2, x_hint=(1, 0, 0))
    for tag, lx, rad, nang in (("OilPressure", -0.075, 0.030, -120.0),
                               ("Temp", 0.0, 0.030, 60.0),
                               ("Boost", 0.075, 0.030, -30.0)):
        _gauge(tag, F2, Vector((lx, 0.0, 0.0)), rad, col, M, nang,
               prefix="Interior_AuxGauge")

    asm(make_box("Interior_HeadUnit", (0.170, 0.018, 0.070), (0.0, -0.478, 0.615),
                 col, M["Carbon_Matte"], bevel=0.006, segs=1))
    for k, kx in enumerate((-0.070, 0.0, 0.070)):
        asm(make_cylinder(f"Interior_Climate_Knob_{k + 1}", 0.016, 0.020,
                          (kx, -0.478, 0.555), col, M["Interior_Silver"], axis="Y",
                          segments=24, bevel=0.003))
    for sx, side in ((1, "L"), (-1, "R")):
        asm(make_box(f"Interior_Vent_{side}_Frame", (0.100, 0.016, 0.030),
                     (sx * 0.092, -0.478, 0.744), col, M["Trim_Black"], bevel=0.006,
                     segs=1))
        for k, zz in enumerate((0.734, 0.754)):
            asm(make_box(f"Interior_Vent_{side}_Slat_{k + 1}", (0.084, 0.010, 0.006),
                         (sx * 0.092, -0.471, zz), col, M["Interior_Silver"],
                         bevel=0.002, segs=1))
        asm(make_box(f"Interior_SideVent_{side}", (0.075, 0.028, 0.050),
                     (sx * 0.545, -0.560, 0.748), col, M["Trim_Black"], bevel=0.008,
                     segs=1))


def build_steering_wheel(M):
    col = COL["interior"]

    def asm(o):
        o["assembly"] = "interior"
        return o

    # Steering wheel hub at the natural dash height: the rim top (z ~0.79)
    # sits just over the crash pad (z 0.7725) instead of hanging 80 mm below
    # it, and the dials stay readable over the rim from the cockpit eye.
    wc = Vector((0.330, -0.235, 0.610))
    nsw = Vector((0.0, 0.90, 0.42)).normalized()
    F = frame_matrix(wc, nsw, x_hint=(1, 0, 0))
    R = 0.168
    asm(make_torus("Interior_SteeringWheel_Rim", R, 0.019, F, col, M["Leather_Black"]))

    # frame local +Y is down, so the bottom spoke uses +0.090 (6 o'clock)
    for tag, off, size in (("L", (0.088, 0.0), (0.125, 0.030, 0.018)),
                           ("R", (-0.088, 0.0), (0.125, 0.030, 0.018)),
                           ("Bottom", (0.0, 0.090), (0.030, 0.115, 0.018))):
        sp = make_box(f"Interior_SteeringWheel_Spoke_{tag}", size, (0, 0, 0), col,
                      M["Interior_Plastic"], bevel=0.008, segs=2)
        sp.matrix_world = F @ Matrix.Translation((off[0], off[1], -0.004))
        asm(sp)
    for tag, off, size in (("L", (0.088, 0.0), (0.105, 0.013, 0.006)),
                           ("R", (-0.088, 0.0), (0.105, 0.013, 0.006)),
                           ("Bottom", (0.0, 0.090), (0.013, 0.098, 0.006))):
        ins = make_box(f"Interior_SteeringWheel_SpokeInsert_{tag}", size, (0, 0, 0), col,
                       M["Interior_Silver"], bevel=0.003, segs=1)
        ins.matrix_world = F @ Matrix.Translation((off[0], off[1], 0.006))
        asm(ins)
    pad = make_box("Interior_SteeringWheel_Hub", (0.135, 0.115, 0.050), (0, 0, 0), col,
                   M["Leather_Black"], bevel=0.026, segs=3)
    pad.matrix_world = F @ Matrix.Translation((0.0, 0.004, 0.004))
    asm(pad)
    ring = make_box("Interior_SteeringWheel_HubTrim", (0.143, 0.123, 0.010), (0, 0, 0), col,
                    M["Interior_Silver"], bevel=0.004, segs=1)
    ring.matrix_world = F @ Matrix.Translation((0.0, 0.004, -0.019))
    asm(ring)
    colm = make_cylinder("Interior_Steering_Column", 0.026, 0.240, (0, 0, 0), col,
                         M["Interior_Plastic"], axis="Z", segments=20)
    colm.matrix_world = F @ Matrix.Translation((0, 0, -0.135))
    asm(colm)


def build_console_and_floor(M):
    col = COL["interior"]

    def asm(o):
        o["assembly"] = "interior"
        return o

    # carpet, tunnel, centre console.  The carpet sits on the shell's pocket
    # floor (0.085) and runs from the footwell panel back to the bulkhead.
    asm(make_box("Interior_Floor_Carpet", (1.240, 1.500, 0.008),
                 (0.0, -0.100, CARPET_TOP - 0.004),
                 col, M["Interior_Carpet"], bevel=0.003, segs=1))
    asm(make_box("Interior_Transmission_Tunnel", (0.220, 1.300, 0.130), (0.0, -0.080, 0.158),
                 col, M["Interior_Carpet"], bevel=0.030, segs=2))
    asm(make_box("Interior_CenterConsole", (0.180, 0.560, 0.190), (0.0, -0.165, 0.188),
                 col, M["Interior_Plastic"], bevel=0.030, segs=2))

    # open-gate shifter: chrome gate plate, leather boot, lever, plain sphere knob
    asm(make_box("Interior_GearGate_Plate", (0.110, 0.130, 0.006), (0.0, -0.250, 0.286),
                 col, M["Aluminum_Satin"], bevel=0.003, segs=1))
    asm(make_cylinder("Interior_GearBoot", 0.050, 0.070, (0.0, -0.250, 0.306), col,
                      M["Leather_Black"], axis="Z", segments=28, radius2=0.018))
    asm(make_cylinder("Interior_GearLever", 0.010, 0.140, (0.0, -0.250, 0.373), col,
                      M["Aluminum_Satin"], axis="Z", segments=20))
    asm(make_uv_sphere("Interior_GearKnob", (0.031, 0.031, 0.033),
                       Matrix.Translation((0.0, -0.250, 0.450)), col, M["Leather_Black"],
                       segments=28, rings=14))
    # handbrake on the tunnel side of the console
    asm(make_box("Interior_Handbrake", (0.034, 0.185, 0.036), (0.072, -0.290, 0.288),
                 col, M["Leather_Black"], bevel=0.012, segs=2, rot=(deg(12.0), 0, deg(-4.0))))
    asm(make_cylinder("Interior_Handbrake_Button", 0.008, 0.020, (0.072, -0.383, 0.310),
                      col, M["Chrome"], axis="Y", segments=14))


def build_rear_bulkhead(M):
    col = COL["interior"]

    def asm(o):
        o["assembly"] = "interior"
        return o

    # fixed firewall / bulkhead behind the two seats (engine bay beyond)
    bh_h = 0.870 - FLOOR_TOP
    asm(make_box("Interior_Rear_Bulkhead", (1.260, 0.050, bh_h),
                 (0.0, 0.645, (0.870 + FLOOR_TOP) * 0.5),
                 col, M["Interior_Carpet"], bevel=0.012, segs=1))
    tr_h = 0.800 - FLOOR_TOP
    asm(make_box("Interior_Bulkhead_Trim", (1.180, 0.030, tr_h),
                 (0.0, 0.616, (0.800 + FLOOR_TOP) * 0.5),
                 col, M["Alcantara_Charcoal"], bevel=0.012, segs=1))


def build_door_cards(M):
    col = COL["interior"]
    for sx, side in ((1, "L"), (-1, "R")):
        card_h = 0.780 - FLOOR_TOP
        card = make_box(f"Interior_DoorCard_{side}", (0.028, 0.900, card_h),
                        (sx * 0.622, -0.055, (0.780 + FLOOR_TOP) * 0.5),
                        col, M["Interior_Plastic"], bevel=0.015, segs=2)
        card["assembly"] = "interior"
        arm = make_box(f"Interior_DoorArmrest_{side}", (0.060, 0.360, 0.050),
                       (sx * 0.590, -0.020, 0.470), col, M["Leather_Black"],
                       bevel=0.018, segs=2)
        arm["assembly"] = "interior"
        pull = make_box(f"Interior_DoorPull_{side}", (0.020, 0.110, 0.022),
                        (sx * 0.582, -0.220, 0.545), col, M["Interior_Silver"],
                        bevel=0.006, segs=1)
        pull["assembly"] = "interior"
        cap = make_box(f"Interior_DoorCap_{side}", (0.030, 0.900, 0.045),
                       (sx * 0.622, -0.055, 0.752), col, M["Alcantara_Charcoal"],
                       bevel=0.012, segs=1)
        cap["assembly"] = "interior"


def build_all(M):
    build_dashboard_and_cluster(M)
    build_steering_wheel(M)
    build_console_and_floor(M)
    build_seat(M, SEAT_X, "L")
    build_seat(M, -SEAT_X, "R")
    build_rear_bulkhead(M)
    build_door_cards(M)
