"""Export the five reNFS-assets vehicle .blend files to game GLBs.

Run with Blender:
    /Applications/Blender.app/Contents/MacOS/Blender -b --python tools/export_vehicles.py
    (or: make vehicles)

Source repo defaults to ../reNFS-assets (override with RENFS_ASSETS_DIR).
Outputs:
    assets/vehicles/911_gt1/exports/GT1_game.glb
    assets/vehicles/996_turbo/exports/996_game.glb
    assets/vehicles/f40/exports/F40_game.glb
    assets/vehicles/tesla_model_y/exports/ModelY_game.glb
    assets/vehicles/santana_2003/exports/Santana_game.glb
    assets/vehicles/interior_camera.json   (copied verbatim)

Steps mirror each asset's docs/README_GAME_ASSET.md §7.2:
delete STUDIO, convert curves to mesh, apply rotation & scale (keep location so
wheel pivot positions stay in place), smart-UV unwrap, flatten procedural
material links to scalar values, export GLB (+Y up, materials embedded).
The .blend source file is never saved.
"""
import os
import shutil
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
ASSETS = os.environ.get("RENFS_ASSETS_DIR", os.path.join(os.path.dirname(ROOT), "reNFS-assets"))

VEHICLES = [
    ("assets/vehicles/911_gt1/exports/GT1_game.glb",
     "assets/vehicles/911_gt1/source/Porsche_911_GT1.blend"),
    ("assets/vehicles/996_turbo/exports/996_game.glb",
     "assets/vehicles/996_turbo/source/Porsche_996_Turbo.blend"),
    ("assets/vehicles/f40/exports/F40_game.glb",
     "assets/vehicles/f40/source/Ferrari_F40.blend"),
    ("assets/vehicles/tesla_model_y/exports/ModelY_game.glb",
     "assets/vehicles/tesla_model_y/source/Tesla_Model_Y.blend"),
    ("assets/vehicles/santana_2003/exports/Santana_game.glb",
     "assets/vehicles/santana_2003/source/Volkswagen_Santana_2003.blend"),
]

# The GT1 procedural carbon-weave material used a checker base color; after
# flattening links it falls back to a scalar average.
FLAT_BASE = {"Carbon_Weave": (0.010, 0.011, 0.014, 1.0)}

# 车内相机机位表：资产仓库是唯一来源，导出时**一并复制**到游戏仓库，
# 游戏侧直接读 assets/vehicles/interior_camera.json。
#
# 为什么不用手抄：机位是资产作者在 Blender 里量出来的（眼点、俯角、偏航），
# 手抄成 GDScript 常量一定会跟资产漂移 —— 资产一改机位，游戏这边就悄悄过期。
# 复制之后两边始终是同一份文件。
CAMERA_JSON_REL = "assets/vehicles/interior_camera.json"


def copy_camera_json():
    src = os.path.join(ASSETS, CAMERA_JSON_REL)
    dst = os.path.join(ROOT, CAMERA_JSON_REL)
    if not os.path.exists(src):
        print(f"[VEHICLES] skip {CAMERA_JSON_REL} (not in assets repo)")
        return
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    shutil.copyfile(src, dst)
    print(f"[VEHICLES] {CAMERA_JSON_REL} (copied)")


def export_one(blend_rel, out_rel):
    blend = os.path.join(ASSETS, blend_rel)
    out = os.path.join(ROOT, out_rel)
    if not os.path.exists(blend):
        raise SystemExit("missing blend: " + blend)
    bpy.ops.wm.open_mainfile(filepath=blend)

    # 1) drop the studio (cyclorama / lights / cameras)
    studio = bpy.data.collections.get("STUDIO")
    if studio:
        for obj in list(studio.all_objects):
            bpy.data.objects.remove(obj, do_unlink=True)

    # 2) curves -> meshes
    bpy.ops.object.select_all(action='DESELECT')
    curves = [o for o in bpy.data.objects if o.type == 'CURVE']
    for obj in curves:
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
    if curves:
        bpy.ops.object.convert(target='MESH')

    # 3) apply rotation & scale, keep object locations (wheel pivots)
    for obj in list(bpy.data.objects):
        if obj.type in {'MESH', 'EMPTY'}:
            bpy.ops.object.select_all(action='DESELECT')
            obj.select_set(True)
            bpy.context.view_layer.objects.active = obj
            bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # 4) smart UV unwrap every mesh (no textures yet, but ready for future baking)
    for obj in [o for o in bpy.data.objects if o.type == 'MESH']:
        bpy.ops.object.select_all(action='DESELECT')
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        if len(obj.data.uv_layers) == 0:
            obj.data.uv_layers.new(name="UVMap")
        bpy.ops.object.mode_set(mode='EDIT')
        bpy.ops.mesh.select_all(action='SELECT')
        bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.02)
        bpy.ops.object.mode_set(mode='OBJECT')

    # 5) flatten procedural material links to their scalar fallbacks
    for mat in bpy.data.materials:
        if not mat.use_nodes or not mat.node_tree:
            continue
        bsdf = mat.node_tree.nodes.get("Principled BSDF")
        if not bsdf:
            continue
        for key in ("Base Color", "Roughness", "Normal"):
            if key in bsdf.inputs:
                for link in list(bsdf.inputs[key].links):
                    mat.node_tree.links.remove(link)
        if mat.name in FLAT_BASE:
            bsdf.inputs["Base Color"].default_value = FLAT_BASE[mat.name]
        if mat.name == "Carbon_Weave":
            bsdf.inputs["Metallic"].default_value = 0.0
            bsdf.inputs["Roughness"].default_value = 0.62

    # 6) export GLB
    bpy.ops.object.select_all(action='SELECT')
    os.makedirs(os.path.dirname(out), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=out, export_format='GLB', use_selection=True,
        export_yup=True, export_apply=True, export_materials='EXPORT')
    size_mb = os.path.getsize(out) / (1024 * 1024)
    print(f"[VEHICLES] {out_rel} ({size_mb:.2f} MB)")
    return out


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    only = set(argv)
    copy_camera_json()
    for out_rel, blend_rel in VEHICLES:
        key = os.path.splitext(os.path.basename(out_rel))[0]
        if only and not any(a in key or a in blend_rel for a in only):
            continue
        export_one(blend_rel, out_rel)


if __name__ == "__main__":
    main()
