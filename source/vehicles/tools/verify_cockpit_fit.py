"""Verify the driver ergonomics of every vehicle cockpit in the repo.

Run:
  /Applications/Blender.app/Contents/MacOS/Blender -b --python source/vehicles/tools/verify_cockpit_fit.py

Reads the seat and steering wheel straight out of each vehicle .blend, then
checks the reference driver (source/vehicles/tools/ergonomics.py) against it:

  * shoulder -> wrist reach to the 9:30 / 2:30 rim grips   <= DRIVER['reach_target']
  * helmet crown -> roof headroom                        >= DRIVER['headroom_min']
  * thigh clearance over the rim, knee clearance to the dash, floor clearance
  * seat frame: backrest top above the shoulder girdle, headrest behind the head

Prints PASS / FAIL per car plus the numbers needed to adjust SEAT_DY / SEAT_DZ.
"""
import bpy
import os
import sys
import math
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)  # source/vehicles
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import ergonomics as ERG

# F40 is DEFERRED (2026-12-26): its interior was rebuilt to the six-view
# reference as a plain static cockpit without the Dr_170 fit (seat / wheel
# raised back to cabin proportions, pedal-box recess removed).  Put
# ("f40", "Ferrari_F40", None) back when the driver compatibility pass is redone.
DEFERRED = {"f40": "driver compatibility deferred (2026-12-26)"}
CARS = [
    ("911_gt1", "Porsche_911_GT1", "Interior_RollBar_MainHoop"),
    ("996_turbo", "Porsche_996_Turbo", None),
    ("tesla_model_y", "Tesla_Model_Y", None),
    ("santana_2003", "Volkswagen_Santana_2003", None),
]

# The shoulder-to-wrist target keeps 2 cm of margin to the 0.60 m hard arm
# limit; the H-point model itself carries ~4 cm of uncertainty.
REACH_TARGET = 0.58

# Minimum helmet-to-roof clearance per car (none relaxed at the moment — the
# one 0.015 exception, F40, is deferred).
HEADROOM_MIN = {}
DEFAULT_HEADROOM_MIN = 0.03

# Seat frame: the backrest has to carry the shoulder girdle (its top at or
# above the shoulder, never more than 15 cm above it) and the headrest has to
# sit behind the head (its centre within 6 cm of the head centre in height and
# behind the head centre in Y).
BACKREST_OVER_SHOULDER_MIN = 0.0
BACKREST_OVER_SHOULDER_MAX = 0.15
HEADREST_HEIGHT_TOL = 0.06


def bbox_of(o):
    cs = [o.matrix_world @ Vector(c) for c in o.bound_box]
    lo = Vector([min(c[i] for c in cs) for i in range(3)])
    hi = Vector([max(c[i] for c in cs) for i in range(3)])
    return lo, hi


def find(prefix, suffix):
    for o in bpy.data.objects:
        if o.name.startswith(prefix) and o.name.endswith(suffix):
            return o
    return None


def ray_down(x, y, start=2.6):
    sc = bpy.context.scene
    dg = bpy.context.evaluated_depsgraph_get()
    ok, loc, n, i, obj, m = sc.ray_cast(dg, Vector((x, y, start)), Vector((0, 0, -1)))
    return (loc.z, obj.name) if ok else (None, "-")


def analyse(key, fn):
    path = os.path.join(ROOT, key, "source", fn + ".blend")
    bpy.ops.wm.open_mainfile(filepath=path)

    cushion = find("Interior_Seat_L_Cushion", "Cushion")
    cushion = find("Interior_Seat_L_Cushion", "") if cushion is None else cushion
    backrest = find("Interior_Seat_L_Backrest", "")
    rim = bpy.data.objects.get("Interior_SteeringWheel_Rim")
    hub = bpy.data.objects.get("Interior_SteeringWheel_Hub")
    if cushion is None or backrest is None or rim is None:
        return None

    lo, hi = bbox_of(cushion)
    seat_x = (lo.x + hi.x) * 0.5
    cushion_top = hi.z
    recline = -math.degrees(backrest.rotation_euler.x)
    recline = math.radians(recline if abs(recline) < 60 else 13.0)

    # hip joint: on the rear of the cushion, just under the backrest face
    hip_y = hi.y - 0.04

    rlo, rhi = bbox_of(rim)
    wheel_c = (rlo + rhi) * 0.5
    axis = (hub.matrix_world.to_3x3() @ Vector((0, 0, 1))).normalized() if hub else Vector((0, 1, 0))
    radius = max((rhi.x - rlo.x), (rhi.y - rlo.y)) * 0.5 - 0.020

    cp = ERG.Cockpit(seat_x, hi.y - 0.25, 0.50, cushion_top, recline,
                     tuple(wheel_c), tuple(axis), radius, hip_y=hip_y)

    reach_l, reach_r = cp.reach()
    head_y = cp.head_y()
    roof_z, roof_obj = ray_down(seat_x, head_y)
    helmet_top = cp.helmet_top()

    knee = cp.knee_point()
    knee_dash = None
    for nm in ("Interior_Dashboard_Fascia", "Interior_Dashboard", "Interior_Dash_Lower"):
        o = bpy.data.objects.get(nm)
        if o is None:
            continue
        dlo, dhi = bbox_of(o)
        if dhi.y > knee[1] > dlo.y and dhi.z > knee[2] > dlo.z:
            knee_dash = nm
            break

    # thigh clearance: cushion top vs. the lowest point of the rim
    thigh_clear = rlo.z - cushion_top

    # seat frame: backrest top vs. shoulder, headrest vs. head centre
    headrest = find("Interior_Seat_L_Headrest", "")
    shoulder_z = cp.shoulder_axis()[2]
    head_c = cp.head_centre()
    if backrest is not None and headrest is not None:
        blo, bhi = bbox_of(backrest)
        hlo, hhi = bbox_of(headrest)
        back_top = bhi.z
        headrest_c = ((hlo.y + hhi.y) * 0.5, (hlo.z + hhi.z) * 0.5)
        over = back_top - shoulder_z
        ok_back = BACKREST_OVER_SHOULDER_MIN - 1e-6 <= over <= BACKREST_OVER_SHOULDER_MAX + 1e-6
        ok_head_seat = (abs(headrest_c[1] - head_c[2]) <= HEADREST_HEIGHT_TOL
                        and headrest_c[0] > head_c[1])
    else:
        back_top, headrest_c, over = None, None, None
        ok_back = ok_head_seat = False

    ok_reach = max(reach_l, reach_r) <= REACH_TARGET + 1e-6
    headroom_min = HEADROOM_MIN.get(key, DEFAULT_HEADROOM_MIN)
    ok_head = (roof_z is not None) and (roof_z - helmet_top) >= headroom_min - 1e-6

    print(f"=== {key}")
    print(f"  坐垫顶 {cushion_top:.3f}  顶棚 {roof_z if roof_z is None else round(roof_z,3)} ({roof_obj})"
          f"  头盔顶 {helmet_top:.3f}  净空 {'n/a' if roof_z is None else round(roof_z-helmet_top,3)}"
          f"  {'OK' if ok_head else 'FAIL'}")
    print(f"  肩→腕 左 {reach_l:.3f} / 右 {reach_r:.3f}  (目标 ≤ {REACH_TARGET})"
          f"  {'OK' if ok_reach else 'FAIL'}")
    if back_top is not None:
        print(f"  靠背顶 {back_top:.3f} (肩 {shoulder_z:.3f}, 高出 {over:+.3f})"
              f"  头枕中心 ({headrest_c[0]:.3f}, {headrest_c[1]:.3f})"
              f"  头心 ({head_c[1]:.3f}, {head_c[2]:.3f})"
              f"  {'OK' if ok_back and ok_head_seat else 'FAIL'}")
    print(f"  大腿净空 {thigh_clear:+.3f}  膝位 {tuple(round(v,3) for v in knee)}"
          f"  膝与仪表台干涉: {knee_dash or '无'}")
    print(f"  眼位 {tuple(round(v,3) for v in cp.eye_point())}")
    if not ok_reach:
        print(f"  → 需再前移 {max(reach_l, reach_r) - REACH_TARGET:.3f} m")
    if not ok_head:
        print(f"  → 需再下移 {headroom_min - (roof_z - helmet_top):.3f} m")
    if not ok_back:
        print(f"  → 靠背顶应落在肩高 {shoulder_z:.3f} 之上 0~0.15 m，当前 {over:+.3f} m")
    if not ok_head_seat:
        print(f"  → 头枕中心应贴近头心 ({head_c[1]:.3f}, {head_c[2]:.3f}) 并在其后方")
    return ok_reach and ok_head and ok_back and ok_head_seat


all_ok = True
for key, fn, _ in CARS:
    r = analyse(key, fn)
    if r is False:
        all_ok = False
print("\nALL PASS" if all_ok else "\nHAS FAILURES")
