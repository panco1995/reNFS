"""Export the five vehicle .blend files (source/vehicles/) to game GLBs.

Run with Blender:
    /Applications/Blender.app/Contents/MacOS/Blender -b --python tools/export_vehicles.py
    (or: make vehicles)

Source models live in this repo under source/vehicles/<asset>/source/*.blend
(override the root with RENFS_ASSETS_DIR if needed).
Outputs:
    assets/vehicles/911_gt1/exports/GT1_game.glb
    assets/vehicles/996_turbo/exports/996_game.glb
    assets/vehicles/f40/exports/F40_game.glb
    assets/vehicles/tesla_model_y/exports/ModelY_game.glb
    assets/vehicles/santana_2003/exports/Santana_game.glb

Steps mirror each asset's docs/README_GAME_ASSET.md §7.2:
delete STUDIO, convert curves to mesh, apply rotation & scale (keep location so
wheel pivot positions stay in place), smart-UV unwrap, flatten procedural
material links to scalar values, export GLB (+Y up, materials embedded).
The .blend source file is never saved.
"""
import os
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
ASSETS = os.environ.get("RENFS_ASSETS_DIR", os.path.join(ROOT, "source", "vehicles"))

VEHICLES = [
    ("assets/vehicles/911_gt1/exports/GT1_game.glb",
     "911_gt1/source/Porsche_911_GT1.blend"),
    ("assets/vehicles/996_turbo/exports/996_game.glb",
     "996_turbo/source/Porsche_996_Turbo.blend"),
    ("assets/vehicles/f40/exports/F40_game.glb",
     "f40/source/Ferrari_F40.blend"),
    ("assets/vehicles/tesla_model_y/exports/ModelY_game.glb",
     "tesla_model_y/source/Tesla_Model_Y.blend"),
    ("assets/vehicles/santana_2003/exports/Santana_game.glb",
     "santana_2003/source/Volkswagen_Santana_2003.blend"),
]

# The GT1 procedural carbon-weave material used a checker base color; after
# flattening links it falls back to a scalar average.
FLAT_BASE = {"Carbon_Weave": (0.010, 0.011, 0.014, 1.0)}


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

    # 4b) license plates: planar UV across the plate face (u = viewer's left→right,
    #     v = bottom→top in Blender, i.e. v=1 at the top; glTF export flips v so
    #     Godot sees v=0 at the top of the number texture). The plate number
    #     texture is generated in Godot (CarPlate); smart-project UVs would
    #     scatter the islands and smear the number.
    for obj in [o for o in bpy.data.objects if o.type == 'MESH' and o.name.startswith("Plate_")]:
        me = obj.data
        uv = me.uv_layers.active or me.uv_layers.new(name="UVMap")
        xs = [(obj.matrix_world @ v.co).x for v in me.vertices]
        zs = [(obj.matrix_world @ v.co).z for v in me.vertices]
        x0, x1, z0, z1 = min(xs), max(xs), min(zs), max(zs)
        rear = obj.name.endswith("_Rear")
        for loop in me.loops:
            co = obj.matrix_world @ me.vertices[loop.vertex_index].co
            u = (x1 - co.x) / (x1 - x0) if rear else (co.x - x0) / (x1 - x0)
            uv.data[loop.index].uv = (u, (co.z - z0) / (z1 - z0))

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
    for out_rel, blend_rel in VEHICLES:
        key = os.path.splitext(os.path.basename(out_rel))[0]
        if only and not any(a in key or a in blend_rel for a in only):
            continue
        export_one(blend_rel, out_rel)


if __name__ == "__main__":
    main()
