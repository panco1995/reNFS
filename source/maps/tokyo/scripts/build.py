"""Build the tokyo night city race map and export it for Godot.

    blender -b --factory-startup --python source/maps/tokyo/scripts/build.py -- [--save]
        [--render name ...] [--samples N] [--res WxH]

--save writes:
    source/maps/tokyo/tokyo.blend            editable Blender source
    source/maps/tokyo/track_centerline.json   centreline, Blender coordinates (+Z up)
    assets/maps/tokyo/tokyo.glb               the map model Godot imports
    assets/maps/tokyo/tokyo.route.json        route data the game reads (Godot axes)
"""
import json
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
_LIB = os.path.abspath(os.path.join(HERE, "..", "..", "lib"))
if _LIB not in sys.path:
    sys.path.insert(0, _LIB)

import bpy  # noqa: E402
import numpy as np  # noqa: E402

import barriers  # noqa: E402
import blender_kit as C  # noqa: E402
import city  # noqa: E402
import expressway  # noqa: E402
import flora  # noqa: E402
import layout as L  # noqa: E402
import props  # noqa: E402
import route_export  # noqa: E402
import scene_setup  # noqa: E402
import terrain  # noqa: E402
import track as T  # noqa: E402

ROOT = os.path.dirname(HERE)                      # source/maps/tokyo
REPO = os.path.abspath(os.path.join(ROOT, "..", "..", ".."))
MAP_ID = "tokyo"
ASSET_DIR = os.path.join(REPO, "assets", "maps", MAP_ID)
RENDER_DIR = os.path.join(ROOT, "renders")
BLEND_PATH = os.path.join(ROOT, MAP_ID + ".blend")
GLB_PATH = os.path.join(ASSET_DIR, MAP_ID + ".glb")
ROUTE_OUT = os.path.join(ASSET_DIR, MAP_ID + ".route.json")
CENTERLINE_JSON = os.path.join(ROOT, "track_centerline.json")


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    opt = {"save": False, "render": [], "samples": 48, "res": (1280, 720)}
    i = 0
    while i < len(argv):
        a = argv[i]
        if a == "--save":
            opt["save"] = True
        elif a == "--render":
            opt["render"].append(argv[i + 1])
            i += 1
        elif a == "--samples":
            opt["samples"] = int(argv[i + 1])
            i += 1
        elif a == "--res":
            w, h = argv[i + 1].lower().split("x")
            opt["res"] = (int(w), int(h))
            i += 1
        i += 1
    return opt


def build_scene(opt):
    t0 = time.time()
    sc = C.reset_scene("TokyoRaceMap")
    tr = L.track()
    manifest = {"scale_m_per_design_unit": L.SCALE}

    ob, st = terrain.build_terrain()
    manifest["terrain"] = st
    print("[build] terrain %.1fs" % (time.time() - t0))

    tk = T.build_track()
    manifest["track"] = tk["stats"]
    manifest["track"]["signage"] = tk["signage"]
    print("[build] track %.1fs" % (time.time() - t0))

    ex = expressway.build_expressway(tr)
    manifest["expressway"] = ex["info"]
    print("[build] expressway %.1fs" % (time.time() - t0))

    rb, rb_info = barriers.build_race_barriers(tr)
    manifest["race_barrier"] = rb_info
    print("[build] race barriers %.1fs" % (time.time() - t0))

    ct = city.build_city(tr)
    manifest["city"] = ct
    print("[build] city %.1fs" % (time.time() - t0))

    manifest["props"] = props.build_props(tr)
    print("[build] props %.1fs" % (time.time() - t0))
    manifest["flora"] = flora.build_flora(tr)
    print("[build] flora %.1fs" % (time.time() - t0))

    scene_setup.build_world()
    scene_setup.build_sun()
    cams = scene_setup.build_cameras(tr)
    scene_setup.setup_render(samples=opt["samples"], res=opt["res"])
    print("[build] scene setup %.1fs" % (time.time() - t0))

    drivers = C.check_drivers()
    manifest["drivers"] = len(drivers)
    manifest["bad_drivers"] = drivers
    print("[build] drivers: %d non-simple/invalid" % len(drivers), drivers[:5])
    meshes = [o for o in bpy.data.objects if o.type == "MESH" and not o.name.startswith("COL_")]
    manifest["objects"] = len(bpy.data.objects)
    manifest["mesh_objects"] = len(meshes)
    seen = set()
    uniq = 0
    for o in meshes:
        if o.data.name not in seen:
            seen.add(o.data.name)
            uniq += C.tri_count(o)
    manifest["unique_meshes"] = len(seen)
    manifest["unique_tris"] = int(uniq)
    manifest["instanced_tris"] = int(sum(C.tri_count(o) for o in meshes))
    manifest["col_tris"] = int(sum(C.tri_count(o) for o in bpy.data.objects if o.name.startswith("COL_")))
    manifest["collections"] = {c.name: len(c.all_objects) for c in sc.collection.children}
    manifest["materials"] = sorted(m.name for m in bpy.data.materials)
    manifest["cameras"] = sorted(cams)
    return sc, tr, manifest


def write_centerline_json(tr):
    return route_export.write_centerline_json(tr, CENTERLINE_JSON)


def write_route_json(tr):
    return route_export.write_route_json(tr, MAP_ID, ROUTE_OUT)


export_glb = route_export.export_glb


def main():
    opt = parse_args()
    sc, tr, manifest = build_scene(opt)
    with open(os.path.join(ROOT, "build_manifest.json"), "w") as f:
        json.dump(manifest, f, indent=1, default=str)

    if opt["save"]:
        os.makedirs(ASSET_DIR, exist_ok=True)
        bpy.context.preferences.filepaths.save_version = 0
        bpy.ops.wm.save_as_mainfile(filepath=BLEND_PATH, compress=True)
        print("[build] saved", BLEND_PATH)
        print("[build] centreline ->", write_centerline_json(tr))
        print("[build] route ->", write_route_json(tr))
        t1 = time.time()
        export_glb(GLB_PATH)
        print("[export] %s  %.1f MB  %.1fs" % (GLB_PATH, os.path.getsize(GLB_PATH) / 1e6, time.time() - t1))

    os.makedirs(RENDER_DIR, exist_ok=True)
    for name in opt["render"]:
        cam = scene_setup.RENDER_PRESETS.get(name)
        if cam is None or cam not in bpy.data.objects:
            print("unknown preset", name)
            continue
        sc.camera = bpy.data.objects[cam]
        sc.cycles.samples = opt["samples"]
        sc.render.filepath = os.path.join(RENDER_DIR, name + ".png")
        t1 = time.time()
        bpy.ops.render.render(write_still=True)
        print("[render] %s cam=%s %.1fs" % (name, cam, time.time() - t1))


if __name__ == "__main__":
    main()
