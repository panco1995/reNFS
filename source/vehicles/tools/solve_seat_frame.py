"""Solve the seat backrest / headrest frame from the reference driver.

The five cockpits were fitted to the reference driver (source/vehicles/tools/ergonomics.py)
by moving the seat as a whole, but the seats themselves were modelled with a
backrest that ends *below* the driver's shoulders - the headrest then floats far
behind the head.  This tool reads every .blend, applies the reference driver to
the seat that is actually in the file and prints the backrest height, the
backrest centre and the headrest offset that put the backrest top just above
the shoulders and the headrest right behind the head.

Run:
  /Applications/Blender.app/Contents/MacOS/Blender -b --python source/vehicles/tools/solve_seat_frame.py

Numbers are printed in the *build* frame (before the SEAT_DY / SEAT_DZ seat
shift is applied), because that is the frame the vehicle build scripts use.
"""
import bpy
import os
import re
import sys
import math
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)  # source/vehicles
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import ergonomics as ERG

CARS = [
    ("911_gt1", "Porsche_911_GT1"),
    ("996_turbo", "Porsche_996_Turbo"),
    # F40: driver compatibility deferred 2026-12-26 (static cockpit, not fitted to Dr_170)
    ("tesla_model_y", "Tesla_Model_Y"),
    ("santana_2003", "Volkswagen_Santana_2003"),
]

# The backrest reaches this far above the driver's shoulder girdle ...
BACKREST_OVER_SHOULDER = 0.10
# ... and the headrest centre sits this far below the head centre.
HEADREST_UNDER_HEAD = 0.02
# The backrest overlaps the cushion surface by this much at the bottom.
BACKREST_UNDER_CUSHION = 0.04


def read_seat_shift(key):
    """SEAT_DY / SEAT_DZ constants of a vehicle build script."""
    path = os.path.join(ROOT, key, "source", "scripts", "interior.py")
    out = {}
    with open(path, "r", encoding="utf-8") as fh:
        src = fh.read()
    for name in ("SEAT_DY", "SEAT_DZ", "FLOOR_DZ"):
        m = re.search(rf"^{name}\s*=\s*(-?[\d.]+)", src, re.M)
        out[name] = float(m.group(1)) if m else 0.0
    return out


def bbox_of(o):
    cs = [o.matrix_world @ Vector(c) for c in o.bound_box]
    lo = Vector([min(c[i] for c in cs) for i in range(3)])
    hi = Vector([max(c[i] for c in cs) for i in range(3)])
    return lo, hi


def find(prefix):
    for o in bpy.data.objects:
        if o.name.startswith(prefix):
            return o
    return None


def ray_down(x, y, start=2.6):
    sc = bpy.context.scene
    dg = bpy.context.evaluated_depsgraph_get()
    ok, loc, n, i, obj, m = sc.ray_cast(dg, Vector((x, y, start)), Vector((0, 0, -1)))
    return (loc.z, obj.name) if ok else (None, "-")


for key, fn in CARS:
    shift = read_seat_shift(key)
    path = os.path.join(ROOT, key, "source", fn + ".blend")
    bpy.ops.wm.open_mainfile(filepath=path)

    cush = find("Interior_Seat_L_Cushion")
    back = find("Interior_Seat_L_Backrest")
    head = find("Interior_Seat_L_Headrest")
    rim = bpy.data.objects.get("Interior_SteeringWheel_Rim")
    hub = bpy.data.objects.get("Interior_SteeringWheel_Hub")
    if not (cush and back and head and rim):
        print(f"=== {key}: missing seat parts")
        continue

    clo, chi = bbox_of(cush)
    seat_x = (clo.x + chi.x) * 0.5
    cushion_top = chi.z
    recline = -math.degrees(back.rotation_euler.x)
    recline = math.radians(recline if abs(recline) < 60 else 13.0)
    hip_y = chi.y - 0.04

    rlo, rhi = bbox_of(rim)
    wheel_c = (rlo + rhi) * 0.5
    axis = (hub.matrix_world.to_3x3() @ Vector((0, 0, 1))).normalized() if hub else Vector((0, 1, 0))
    radius = max((rhi.x - rlo.x), (rhi.y - rlo.y)) * 0.5 - 0.020

    cp = ERG.Cockpit(seat_x, chi.y - 0.25, 0.50, cushion_top, recline,
                     tuple(wheel_c), tuple(axis), radius, hip_y=hip_y)

    shoulder_z = cp.shoulder_axis()[2]
    head_z = cp.head_centre()[2]
    helmet_z = cp.helmet_top()

    back_bottom = cushion_top - BACKREST_UNDER_CUSHION
    back_top = shoulder_z + BACKREST_OVER_SHOULDER
    back_h = back_top - back_bottom
    back_cz = 0.5 * (back_top + back_bottom)

    # headrest centre, measured along the tilted backrest axis
    head_cz = head_z - HEADREST_UNDER_HEAD
    offset = (head_cz - back_cz) / math.cos(recline)

    hlo, hhi = bbox_of(head)
    bc = bbox_of(back)
    print(f"=== {key}   SEAT_DY {shift['SEAT_DY']:+.3f}  SEAT_DZ {shift['SEAT_DZ']:+.3f}")
    print(f"  坐垫顶 {cushion_top:.3f}  倾角 {math.degrees(recline):.1f}deg  "
          f"肩 z {shoulder_z:.3f}  头心 z {head_z:.3f}  头盔顶 {helmet_z:.3f}")
    print(f"  现状: 背高 {bc[1].z - bc[0].z:.3f} 背顶 {bc[1].z:.3f}  头枕 {hlo.z:.3f}..{hhi.z:.3f}"
          f"   (肩在背顶上方 {shoulder_z - bc[1].z:+.3f})")
    print(f"  目标: 背高 {back_h:.3f}  背中心z(成品) {back_cz:.3f}  背中心z(建模) {back_cz - shift['SEAT_DZ']:.3f}"
          f"  头顶 z {back_top:.3f}")
    print(f"        头枕中心z(成品) {head_cz:.3f}  头枕中心z(建模) {head_cz - shift['SEAT_DZ']:.3f}"
          f"  沿倾轴偏移 {offset:.3f}")
    # roof clearance over the backrest top
    bc_y = back.matrix_world.translation.y
    top_y = bc_y + (back_h * 0.5) * math.sin(recline)
    roof, obj = ray_down(seat_x, top_y)
    roof2, obj2 = ray_down(seat_x, cp.head_y())
    print(f"        背顶上方净空 {roof - back_top:+.3f} ({obj})   头顶上方净空 {roof2 - helmet_z:+.3f} ({obj2})")
