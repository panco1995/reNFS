"""Round-trip check of the exported driver GLBs (export_driver.py).

For every exported file: import it into an empty scene and compare it with
what the build pipeline produces.

  driver.glb          rest A-pose, must match Driver.blend bone for bone
  driver_<car>.glb    the solved seated pose must come back as the *rest*
                      pose, in vehicle coordinates, so Godot can parent the
                      file to the car with an identity transform

Checked per file: object names (Driver_Rig / Driver_Body / Driver_Helmet),
bone count, skinning, mesh bbox and the world position of the joints that
poses.json records.

Run:
  /Applications/Blender.app/Contents/MacOS/Blender -b --python \
      source/characters/driver/source/scripts/verify_glb.py [-- car ...]
"""
import json
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import poses          # noqa: E402
import verify_fit     # noqa: E402

REPO = os.path.abspath(os.path.join(HERE, "..", "..", "..", "..", ".."))
OUT_DIR = os.path.join(REPO, "assets", "characters", "driver_casual")
BBOX_TOL = 0.002      # m, exporter/importer rounding only
JOINT_TOL = 0.002


def import_glb(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    return {o.name: o for o in bpy.data.objects}


def world_bbox(objs):
    dg = bpy.context.evaluated_depsgraph_get()
    lo = [1e9] * 3
    hi = [-1e9] * 3
    for o in objs:
        ev = o.evaluated_get(dg)
        me = ev.to_mesh()
        mw = o.matrix_world
        for v in me.vertices:
            p = mw @ v.co
            for i in range(3):
                lo[i] = min(lo[i], p[i])
                hi[i] = max(hi[i], p[i])
        ev.to_mesh_clear()
    return Vector(lo), Vector(hi)


def structure(objs, bones_expected):
    """Object names, bone count, skinning.  Returns a list of problems."""
    bad = []
    for name in ("Driver_Rig", "Driver_Body", "Driver_Helmet"):
        if name not in objs:
            bad.append(f"missing object {name}")
    if bad:
        return bad
    rig = objs["Driver_Rig"]
    if rig.type != "ARMATURE":
        bad.append(f"Driver_Rig is {rig.type}, not ARMATURE")
        return bad
    names = {b.name for b in rig.data.bones}
    missing = sorted(set(bones_expected) - names)
    if missing:
        bad.append("missing bones " + ", ".join(missing))
    extra = sorted(names - set(bones_expected))
    if extra:
        bad.append("unexpected bones " + ", ".join(extra))
    for name in ("Driver_Body", "Driver_Helmet"):
        o = objs[name]
        if o.type != "MESH":
            bad.append(f"{name} is {o.type}, not MESH")
            continue
        mods = [m for m in o.modifiers if m.type == "ARMATURE"]
        if not mods:
            bad.append(f"{name} has no armature modifier")
        elif mods[0].object is None or mods[0].object.name != "Driver_Rig":
            bad.append(f"{name} is not skinned to Driver_Rig")
        if not o.vertex_groups:
            bad.append(f"{name} has no vertex groups")
        if not o.data.materials:
            bad.append(f"{name} has no materials")
    return bad


def compare_bbox(tag, got, want):
    d = max(abs(got[0][i] - want[0][i]) for i in range(3))
    d = max(d, max(abs(got[1][i] - want[1][i]) for i in range(3)))
    flag = "OK" if d <= BBOX_TOL else "FAIL"
    print(f"  bbox 导入 x[{got[0].x:+.3f},{got[1].x:+.3f}] "
          f"y[{got[0].y:+.3f},{got[1].y:+.3f}] z[{got[0].z:+.3f},{got[1].z:+.3f}]")
    print(f"  bbox 管线 x[{want[0].x:+.3f},{want[1].x:+.3f}] "
          f"y[{want[0].y:+.3f},{want[1].y:+.3f}] z[{want[0].z:+.3f},{want[1].z:+.3f}]"
          f"  最大偏差 {d * 1000:.2f} mm  {flag}")
    return d <= BBOX_TOL


def joint(rig, bone):
    return rig.matrix_world @ rig.data.bones[bone].head_local


def check_rest(bones_expected):
    print("=== driver.glb (rest A-pose)")
    path = os.path.join(OUT_DIR, "driver.glb")
    objs = import_glb(path)
    bad = structure(objs, bones_expected)
    for b in bad:
        print("  " + b)
    if bad:
        return False
    got = world_bbox([objs["Driver_Body"], objs["Driver_Helmet"]])
    n_bones = len(objs["Driver_Rig"].data.bones)
    n_groups = (len(objs["Driver_Body"].vertex_groups),
                len(objs["Driver_Helmet"].vertex_groups))
    probe_bones = ("hips", "head", "hand.L", "foot.L", "foot.R")
    got_joints = {b: joint(objs["Driver_Rig"], b) for b in probe_bones}

    bpy.ops.wm.open_mainfile(filepath=verify_fit.DRIVER_BLEND)
    ref = {o.name: o for o in bpy.data.objects}
    want = world_bbox([ref["Driver_Body"], ref["Driver_Helmet"]])
    ok = compare_bbox("rest", got, want)
    # the rig must still be the build-time A-pose
    for bone in probe_bones:
        w = joint(ref["Driver_Rig"], bone)
        e = (got_joints[bone] - w).length
        if e > JOINT_TOL:
            print(f"  关节 {bone} 偏差 {e * 1000:.2f} mm  FAIL")
            ok = False
    print(f"  骨骼 {n_bones} 根，顶点组 Body {n_groups[0]} / Helmet {n_groups[1]}  "
          f"{'OK' if ok else 'FAIL'}")
    return ok


def check_car(key, bones_expected):
    print(f"=== driver_{key}.glb (seated pose baked as rest)")
    path = os.path.join(OUT_DIR, f"driver_{key}.glb")
    if not os.path.exists(path):
        print("  文件不存在  FAIL")
        return False

    # reference: the pipeline pose, evaluated inside the car scene
    geom = poses.read_cockpit(key)
    objs = verify_fit.append_driver()
    rig = objs["Driver_Rig"]
    mats, info = poses.solve_pose(geom)
    poses.apply_pose(rig, mats)
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    want = world_bbox([objs["Driver_Body"], objs["Driver_Helmet"]])
    want_joints = {
        "shin.L": Vector(info["knee_L"]),
        "foot.L": Vector(info["ankle_L"]),
        "foot.R": Vector(info["ankle_R"]),
    }
    del dg

    imp = import_glb(path)
    bad = structure(imp, bones_expected)
    for b in bad:
        print("  " + b)
    if bad:
        return False
    ok = compare_bbox(key, world_bbox([imp["Driver_Body"], imp["Driver_Helmet"]]), want)

    for bone, want_p in want_joints.items():
        g = joint(imp["Driver_Rig"], bone)
        e = (g - want_p).length
        flag = "OK" if e <= JOINT_TOL else "FAIL"
        print(f"  关节 {bone:8s} 导入 ({g.x:+.3f},{g.y:+.3f},{g.z:+.3f}) "
              f"解算 ({want_p.x:+.3f},{want_p.y:+.3f},{want_p.z:+.3f})  "
              f"偏差 {e * 1000:.2f} mm  {flag}")
        ok = ok and e <= JOINT_TOL

    # the baked pose must be the rest pose: no pose offset, no animation
    r = imp["Driver_Rig"]
    posed = 0.0
    for pb in r.pose.bones:
        m = pb.matrix_basis
        posed = max(posed, max(abs(m[i][j] - (1.0 if i == j else 0.0))
                               for i in range(4) for j in range(4)))
    flag = "OK" if posed < 1e-5 else "FAIL"
    print(f"  姿态偏移 {posed:.2e}（0 = 坐姿已烘成 rest）  {flag}")
    ok = ok and posed < 1e-5
    print(f"  骨骼 {len(r.data.bones)} 根  {'OK' if ok else 'FAIL'}")
    return ok


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    keys = argv or [k for k, _ in poses.CARS]
    with open(os.path.join(OUT_DIR, "poses.json")) as fh:
        bones = json.load(fh)["bones"]
    results = {"driver.glb": check_rest(bones)}
    for key in keys:
        results[key] = check_car(key, bones)
    print("\n" + "  ".join(f"{k}:{'PASS' if v else 'FAIL'}" for k, v in results.items()))
    print("ALL PASS" if all(results.values()) else "HAS FAILURES")


if __name__ == "__main__":
    main()
