"""Build the driver character asset: armature + skinned meshes + materials.

Run:
  /Applications/Blender.app/Contents/MacOS/Blender -b --python \
      source/characters/driver/source/scripts/build_driver.py

Writes source/characters/driver/source/Driver.blend (rest pose = A-pose).
Per-car poses are applied by poses.py / verify_fit.py, not here.
"""
import bpy
import bmesh
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import body as body_mod
import lib
import materials as mat_mod

SOURCE_DIR = os.path.dirname(HERE)
BLEND_PATH = os.path.join(SOURCE_DIR, "Driver.blend")


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for c in list(bpy.data.collections):
        bpy.data.collections.remove(c)


def build_armature(col):
    arm = bpy.data.armatures.new("Driver_Rig")
    obj = bpy.data.objects.new("Driver_Rig", arm)
    col.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    for name, head, tail, parent, hint in lib.bone_table():
        eb = arm.edit_bones.new(name)
        eb.head = head
        eb.tail = tail
        eb.align_roll(lib.frame(head, tail - head, hint).col[2].xyz)
        if parent:
            eb.parent = arm.edit_bones[parent]
            eb.use_connect = False
    bpy.ops.object.mode_set(mode="OBJECT")
    arm.display_type = "STICK"
    return obj


def make_object(name, mb, mats, col, rig):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([tuple(v) for v in mb.verts], [], [f[0] for f in mb.faces])
    mesh.update()
    for m in mats:
        mesh.materials.append(m)
    for poly, (_idx, mat) in zip(mesh.polygons, mb.faces):
        poly.material_index = mat
        poly.use_smooth = True

    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    mesh.set_sharp_from_angle(angle=math.radians(50.0))

    obj = bpy.data.objects.new(name, mesh)
    col.objects.link(obj)
    groups = {}
    for i, w in enumerate(mb.weights):
        for bone, val in w.items():
            if val <= 1e-6:
                continue
            g = groups.get(bone)
            if g is None:
                g = obj.vertex_groups.new(name=bone)
                groups[bone] = g
            g.add([i], val, "REPLACE")
    obj.parent = rig
    mod = obj.modifiers.new("Armature", "ARMATURE")
    mod.object = rig
    return obj


def main():
    clear_scene()
    sc = bpy.context.scene
    sc.unit_settings.system = "METRIC"
    sc.unit_settings.scale_length = 1.0

    col = bpy.data.collections.new("Driver")
    sc.collection.children.link(col)

    rig = build_armature(col)
    mats = mat_mod.make_materials()
    body, helmet = body_mod.build_all()
    objs = [make_object("Driver_Body", body, mats, col, rig),
            make_object("Driver_Helmet", helmet, mats, col, rig)]

    tris = 0
    lo = [1e9] * 3
    hi = [-1e9] * 3
    for o in objs:
        o.data.calc_loop_triangles()
        tris += len(o.data.loop_triangles)
        for v in o.data.vertices:
            for i in range(3):
                lo[i] = min(lo[i], v.co[i])
                hi[i] = max(hi[i], v.co[i])
    print(f"DRIVER: objects={len(objs)} verts={sum(len(o.data.vertices) for o in objs)} "
          f"tris={tris} bones={len(rig.data.bones)}")
    print(f"DRIVER: bbox x[{lo[0]:.3f},{hi[0]:.3f}] y[{lo[1]:.3f},{hi[1]:.3f}] "
          f"z[{lo[2]:.3f},{hi[2]:.3f}]  height={hi[2]:.3f}")
    print(f"DRIVER: helmet top z={lib.rest_joints()['helmet_top'].z:.3f} "
          f"(vertex {lib.rest_joints()['head_top'].z:.3f})")

    bpy.ops.wm.save_as_mainfile(filepath=BLEND_PATH)
    print("SAVED", BLEND_PATH)


main()
