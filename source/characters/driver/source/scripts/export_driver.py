"""Export the driver asset to GLB for Godot.

  /Applications/Blender.app/Contents/MacOS/Blender -b --python \
      source/characters/driver/source/scripts/export_driver.py [-- car ...]

Outputs (assets/characters/driver_casual/):
    driver.glb             rigged rest A-pose: Driver_Rig (19 bones) +
                           Driver_Body / Driver_Helmet skinned meshes
    driver_<car>.glb       the same rig with the solved seated pose baked as the
                           *rest* pose, expressed in vehicle coordinates, so
                           Godot can parent it to the car with an identity
                           transform and no animation
    poses.json             the numbers behind every pose (also used by
                           docs/POSES.md)

The helmet is a separate skinned mesh, so a cockpit camera can hide the head by
hiding Driver_Helmet.
"""
import json
import os
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import lib          # noqa: E402
import poses        # noqa: E402
import verify_fit   # noqa: E402

SOURCE_DIR = os.path.dirname(HERE)
REPO = os.path.abspath(os.path.join(SOURCE_DIR, "..", "..", "..", ".."))
OUT_DIR = os.path.join(REPO, "assets", "characters", "driver_casual")
DRIVER_OBJECTS = ("Driver_Rig", "Driver_Body", "Driver_Helmet")


def export(path, rest_position):
    bpy.ops.object.select_all(action='DESELECT')
    for name in DRIVER_OBJECTS:
        o = bpy.data.objects.get(name)
        if o is None:
            raise RuntimeError("missing " + name)
        o.select_set(True)
    bpy.context.view_layer.objects.active = bpy.data.objects["Driver_Rig"]
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=path, export_format='GLB', use_selection=True,
        export_yup=True, export_apply=True, export_materials='EXPORT',
        export_skins=True, export_rest_position_armature=rest_position,
        export_animations=False)
    print(f"[DRIVER] {os.path.relpath(path, REPO)} "
          f"({os.path.getsize(path) / 1024:.0f} kB)")


def export_rest():
    bpy.ops.wm.open_mainfile(filepath=verify_fit.DRIVER_BLEND)
    export(os.path.join(OUT_DIR, "driver.glb"), rest_position=True)


def bake_pose_as_rest(objs, rig):
    """Turn the solved pose into the rig's rest pose.

    The exporter alone is not enough: with `export_rest_position_armature`
    off it writes the current pose as the joint transforms but keeps the
    A-pose inverse bind matrices, i.e. the file only renders correctly as long
    as the engine honours a bind pose that differs from the rest pose.  So the
    deformation is written into the vertices and the armature rest pose is
    replaced by the seated pose; binding and rest then agree and the skin
    deformation is the identity.
    """
    for name in ("Driver_Body", "Driver_Helmet"):
        o = objs[name]
        if o.matrix_world.to_translation().length > 1e-6:
            raise RuntimeError(name + " is not at the origin")
        dg = bpy.context.evaluated_depsgraph_get()
        baked = bpy.data.meshes.new_from_object(
            o.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
        old = o.data
        o.modifiers.clear()
        o.data = baked
        bpy.data.meshes.remove(old)
        baked.name = name
    if rig.matrix_world.to_translation().length > 1e-6:
        raise RuntimeError("Driver_Rig is not at the origin")

    bpy.ops.object.select_all(action='DESELECT')
    rig.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode='POSE')
    bpy.ops.pose.armature_apply(selected=False)
    bpy.ops.object.mode_set(mode='OBJECT')

    for name in ("Driver_Body", "Driver_Helmet"):
        o = objs[name]
        mod = o.modifiers.new("Armature", "ARMATURE")
        mod.object = rig
    bpy.context.view_layer.update()


def export_car(key, table):
    geom = poses.read_cockpit(key)
    objs = verify_fit.append_driver()
    rig = objs["Driver_Rig"]
    mats, info = poses.solve_pose(geom)
    poses.apply_pose(rig, mats)
    bpy.context.view_layer.update()

    bake_pose_as_rest(objs, rig)
    export(os.path.join(OUT_DIR, f"driver_{key}.glb"), rest_position=True)

    table[key] = {
        "seat_x": round(geom["seat_x"], 4),
        "cushion_top": round(geom["cushion_top"], 4),
        "recline_deg": round(math_deg(geom["recline"]), 2),
        "hip": [round(v, 4) for v in info["hip"]],
        "reach_L": round(info["reach_L"], 4),
        "reach_R": round(info["reach_R"], 4),
        "grip_err_L": round(info["grip_err_L"], 5),
        "grip_err_R": round(info["grip_err_R"], 5),
        "knee_L": [round(v, 4) for v in info["knee_L"]],
        "ankle_L": [round(v, 4) for v in info["ankle_L"]],
        "ankle_R": [round(v, 4) for v in info["ankle_R"]],
        "floor_L": round(info["floor_L"], 4),
        "floor_R": round(info["floor_R"], 4),
        "foot_pitch_L_deg": round(info["foot_pitch_L"], 1),
        "foot_pitch_R_deg": round(info["foot_pitch_R"], 1),
        "toe_L": [round(v, 4) for v in info["toe_L"]],
        "toe_R": [round(v, 4) for v in info["toe_R"]],
        "toe_over_L": round(info["toe_over_L"], 4),
        "toe_over_R": round(info["toe_over_R"], 4),
    }


def math_deg(r):
    import math
    return math.degrees(r)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    keys = argv or [k for k, _ in poses.CARS]
    export_rest()
    table = {}
    for key in keys:
        export_car(key, table)
    out = os.path.join(OUT_DIR, "poses.json")
    with open(out, "w") as fh:
        json.dump({"bones": [b.name for b in _bones()], "cars": table}, fh, indent=2)
    print(f"[DRIVER] {os.path.relpath(out, REPO)}")


def _bones():
    bpy.ops.wm.open_mainfile(filepath=verify_fit.DRIVER_BLEND)
    return list(bpy.data.objects["Driver_Rig"].data.bones)


if __name__ == "__main__":
    main()
