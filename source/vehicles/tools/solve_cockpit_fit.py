"""Solve the driver-seat placement for every vehicle cockpit in the repo.

Run:  /Applications/Blender.app/Contents/MacOS/Blender -b --python source/vehicles/tools/solve_cockpit_fit.py

Reads each vehicle .blend, derives the seat / wheel geometry, asks
`ergonomics.solve_seat_shift` for the placement, applies it to the real seat
objects and reports collisions and clearances.  Prints the numbers that go
into each vehicle's `interior.py` as SEAT_DY / SEAT_DZ.
"""
import bpy
import os
import sys
import math
from mathutils import Vector, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)  # source/vehicles
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import ergonomics as ERG

# key, blend file, seat_x, cushion_y, cushion_len, cushion_top, recline(deg),
# hip_y, wheel_centre, wheel_axis, wheel_radius
CARS = [
    ("911_gt1", "Porsche_911_GT1", 0.300, -0.240, 0.480, 0.3305, 14.0, 0.0015,
     (0.310, -0.640, 0.660), (0, 0.86, 0.50), 0.165),
    ("996_turbo", "Porsche_996_Turbo", 0.365, 0.020, 0.500, 0.3205, 13.0, 0.2238,
     (0.365, -0.345, 0.655), (0, 0.90, 0.42), 0.172),
    ("f40", "Ferrari_F40", 0.330, 0.020, 0.480, 0.3280, 13.0, 0.2188,
     (0.330, -0.235, 0.650), (0, 0.90, 0.42), 0.168),
    ("tesla_model_y", "Tesla_Model_Y", 0.370, 0.000, 0.500, 0.5250, 15.0, 0.2095,
     (0.370, -0.560, 1.000), (0, 0.94, 0.34), 0.185),
    ("santana_2003", "Volkswagen_Santana_2003", 0.370, -0.060, 0.500, 0.4875, 14.0, 0.1792,
     (0.370, -0.330, 0.885), (0, 0.94, 0.34), 0.190),
]


def bbox(objs):
    cs = []
    for o in objs:
        for c in o.bound_box:
            cs.append(o.matrix_world @ Vector(c))
    lo = Vector([min(c[i] for c in cs) for i in range(3)])
    hi = Vector([max(c[i] for c in cs) for i in range(3)])
    return lo, hi


def ray_down(x, y, start=2.5):
    sc = bpy.context.scene
    dg = bpy.context.evaluated_depsgraph_get()
    ok, loc, n, i, obj, m = sc.ray_cast(dg, Vector((x, y, start)), Vector((0, 0, -1)))
    return (loc.z, obj.name) if ok else (None, "-")


def floor_top(x, y):
    """Interior floor height under the driver, ignoring the seat itself."""
    z, name = ray_down(x, y)
    if z is None:
        return None
    if name.startswith("Interior_Seat_"):
        z2, n2 = ray_down(x, y, z - 0.002)
        return z2
    return z


for key, fn, seat_x, cush_y, cush_len, cush_top, recl, hip_y, wc, wa, wr in CARS:
    path = os.path.join(ROOT, key, "source", fn + ".blend")
    bpy.ops.wm.open_mainfile(filepath=path)

    seat_objs = [o for o in bpy.data.objects if o.name.startswith("Interior_Seat_")]
    cushion = [o for o in seat_objs if "Cushion" in o.name]
    rails = [o for o in seat_objs if "Rail" in o.name]
    backrest = [o for o in seat_objs if "Backrest" in o.name]

    cp = ERG.Cockpit(seat_x, cush_y, cush_len, cush_top, math.radians(recl), wc, wa, wr,
                     hip_y=hip_y)

    def roof_at_shift(dy, _cp=cp, _x=seat_x):
        z, name = ray_down(_x, _cp.head_y(dy))
        return z

    res = ERG.solve_seat_shift(cp, roof_at_shift)
    print(f"\n=== {key}")
    if not res["ok"]:
        print(f"  !! {res['reason']}  (前移 0.40 m 仍不足)")
        print(f"     现状肩→腕 左 {cp.reach(0,0)[0]:.3f}")
        continue
    dy, dz = res["dy"], res["dz"]
    print(f"  现状 肩→腕 左 {cp.reach(0,0)[0]:.3f} / 右 {cp.reach(0,0)[1]:.3f}"
          f"   坐垫顶 {cp.cushion_top:.3f}")
    print(f"  解算 SEAT_DY={dy:+.3f}  SEAT_DZ={dz:+.3f}")
    print(f"  修正后 肩→腕 左 {res['reach_left']:.3f} / 右 {res['reach_right']:.3f}  (上限 {ERG.DRIVER['arm_max']})")
    print(f"  坐垫顶 {cp.cushion_top+dz:.3f}  头盔顶 {res['helmet_top']:.3f}"
          f"  顶棚 {res.get('roof_height'):.3f}  净空 {res.get('headroom'):+.3f}")
    print(f"  H点 {tuple(round(v,3) for v in res['hip'])}")
    print(f"  肩L {tuple(round(v,3) for v in res['shoulder_left'])}  握点L {tuple(round(v,3) for v in res['grip_left'])}")
    print(f"  头心 {tuple(round(v,3) for v in res['head_centre'])}  眼位 {tuple(round(v,3) for v in res['eye'])}")

    # apply and measure the real geometry
    T = Matrix.Translation((0.0, dy, dz))
    for o in seat_objs:
        o.matrix_world = T @ o.matrix_world
    bpy.context.view_layer.update()

    lo, hi = bbox(seat_objs)
    rb = bbox([bpy.data.objects["Interior_SteeringWheel_Rim"]]) if "Interior_SteeringWheel_Rim" in bpy.data.objects else None
    cushion_bbox = bbox(cushion)
    fl = floor_top(seat_x, hip_y + dy)
    rl = bbox(rails)[0].z if rails else None
    cage = [o for o in bpy.data.objects if "RollBar" in o.name]
    cb = bbox(cage) if cage else None
    print(f"  座椅 y[{lo.y:+.3f},{hi.y:+.3f}] z[{lo.z:+.3f},{hi.z:+.3f}]")
    if rb:
        print(f"  轮缘 y[{rb[0].y:+.3f},{rb[1].y:+.3f}] z[{rb[0].z:+.3f},{rb[1].z:+.3f}]"
              f" | 坐垫前端→轮缘后缘 {cushion_bbox[0].y-rb[1].y:+.3f}"
              f" | 大腿净空 {rb[0].z-cushion_bbox[1].z:+.3f}")
    if rl is not None:
        print(f"  滑轨底 z={rl:+.3f}  地板 z={fl if fl is None else round(fl,3)}"
              f"  →  {'滑轨低于地板 %.3f，需压低地板' % (fl-rl) if fl is not None and rl < fl else '滑轨在地板之上 ✓'}")
    if cb:
        print(f"  防滚架 y[{cb[0].y:+.3f},{cb[1].y:+.3f}] | 靠背后表面→架 {cb[0].y-hi.y:+.3f}")
