"""Dump the driver-station geometry of every vehicle as a markdown table.

Run:
  /Applications/Blender.app/Contents/MacOS/Blender -b --python source/vehicles/tools/dump_cockpit_table.py

This is the data source for the character asset's `poses.py`: seat placement,
steering wheel centre / axis / radius and the rim grip angles.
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

CARS = [
    ("911 GT1", "911_gt1", "Porsche_911_GT1"),
    ("996 Turbo", "996_turbo", "Porsche_996_Turbo"),
    # F40: driver compatibility deferred 2026-12-26 (static cockpit, not fitted to Dr_170)
    ("Model Y", "tesla_model_y", "Tesla_Model_Y"),
    ("桑塔纳 2003", "santana_2003", "Volkswagen_Santana_2003"),
]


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


print("| 车 | 座椅 x | 坐垫顶 Z | H 点 y | 靠背倾角 | 盘心 (x,y,z) | 盘轴法向 | 盘半径 | 握点角 |")
print("|---|---|---|---|---|---|---|---|---|")
for label, key, fn in CARS:
    path = os.path.join(ROOT, key, "source", fn + ".blend")
    bpy.ops.wm.open_mainfile(filepath=path)

    cushion = find("Interior_Seat_L_Cushion", "Cushion")
    backrest = find("Interior_Seat_L_Backrest", "")
    rim = bpy.data.objects.get("Interior_SteeringWheel_Rim")
    hub = bpy.data.objects.get("Interior_SteeringWheel_Hub")

    clo, chi = bbox_of(cushion)
    seat_x = (clo.x + chi.x) * 0.5
    recline = -math.degrees(backrest.rotation_euler.x)
    hip_y = chi.y - 0.04

    rlo, rhi = bbox_of(rim)
    wheel_c = (rlo + rhi) * 0.5
    axis = (hub.matrix_world.to_3x3() @ Vector((0, 0, 1))).normalized()
    radius = max((rhi.x - rlo.x), (rhi.y - rlo.y)) * 0.5 - 0.020
    tilt = math.degrees(math.acos(max(-1.0, min(1.0, axis.y))))

    print(f"| {label} | {seat_x:+.3f} | {chi.z:.3f} | {hip_y:+.3f} | {recline:.1f}° | "
          f"({wheel_c.x:.3f}, {wheel_c.y:.3f}, {wheel_c.z:.3f}) | "
          f"({axis.x:.2f}, {axis.y:.2f}, {axis.z:.2f}) | {radius:.3f} | "
          f"{math.degrees(ERG.DRIVER['grip_above_horizon']):.0f}° (9:30) |")
