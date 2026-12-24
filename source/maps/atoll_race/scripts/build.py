"""Build the atoll race map and export it for Godot.

    blender -b --factory-startup --python source/maps/atoll_race/scripts/build.py -- [--save]
        [--render name ...] [--samples N] [--res WxH]

--save writes:
    source/maps/atoll_race/atoll_race.blend               editable Blender source
    source/maps/atoll_race/track_centerline.json          centreline, Blender coordinates (+Z up)
    assets/maps/atoll_race/atoll_race.glb                 the map model Godot imports
    assets/maps/atoll_race/atoll_race.route.json          route data the game reads (Godot axes)
"""
import json
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import bpy  # noqa: E402
import numpy as np  # noqa: E402

import buildings  # noqa: E402
import common as C  # noqa: E402
import flora  # noqa: E402
import layout as L  # noqa: E402
import props  # noqa: E402
import scene_setup  # noqa: E402
import terrain  # noqa: E402
import track  # noqa: E402
import water  # noqa: E402

ROOT = os.path.dirname(HERE)                      # source/maps/atoll_race
REPO = os.path.abspath(os.path.join(ROOT, "..", "..", ".."))
MAP_ID = "atoll_race"
ASSET_DIR = os.path.join(REPO, "assets", "maps", MAP_ID)
RENDER_DIR = os.path.join(ROOT, "renders")
BLEND_PATH = os.path.join(ROOT, MAP_ID + ".blend")
GLB_PATH = os.path.join(ASSET_DIR, MAP_ID + ".glb")
ROUTE_JSON = os.path.join(ASSET_DIR, MAP_ID + ".route.json")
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
    sc = C.reset_scene()
    tr = L.track()
    manifest = {"scale_m_per_design_unit": L.SCALE}

    ob, st = terrain.build_terrain()
    manifest["terrain"] = st
    print("[build] terrain %.1fs" % (time.time() - t0))

    tk = track.build_track()
    manifest["track"] = tk["stats"]
    manifest["track"]["signage"] = tk["signage"]
    print("[build] track %.1fs" % (time.time() - t0))

    wt, wst = water.build_water()
    manifest["water"] = wst
    print("[build] water %.1fs" % (time.time() - t0))

    manifest["props"] = props.build_props(tr, tk["materials"])
    print("[build] props %.1fs" % (time.time() - t0))
    manifest["flora"] = flora.build_flora(tr)
    print("[build] flora %.1fs" % (time.time() - t0))
    manifest["buildings"] = buildings.build_buildings(tr, tk["materials"])
    print("[build] buildings %.1fs" % (time.time() - t0))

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
    """Centreline samples (metres, Z up) for building a Path3D / AI racing line in Godot."""
    dsf = tr.ds * L.SCALE
    data = dict(
        length_m=tr.L_design * L.SCALE, road_width_m=2 * L.ROAD_HALF, samples=int(tr.n), ds_m=dsf,
        direction="clockwise", up="+Z (glTF export converts to +Y up)",
        note="x/y/z are the centreline in Blender coordinates; bank_deg > 0 leans the road to the left",
        points=[[round(float(x) * L.SCALE, 3), round(float(y) * L.SCALE, 3), round(float(z), 3)]
                for x, y, z in zip(tr.x, tr.y, tr.z)],
        bank_deg=[round(float(v), 3) for v in np.degrees(tr.bank)],
        deck=[int(v) for v in tr.deck],
        kerb=[int(v) for v in tr.kerb],
        checkpoint_indices=[int(v) for v in track.checkpoint_positions(tr)],
    )
    with open(CENTERLINE_JSON, "w") as f:
        json.dump(data, f)
    return CENTERLINE_JSON


def write_route_json(tr):
    """The route data the game reads: start line, checkpoints and the centreline, all in
    **Godot axes** (x = Blender x, y = Blender z, z = -Blender y — the glTF Y-up conversion).

    The game spawns on `start`, turns the checkpoints into gates and draws the centreline on
    the minimap, so a wrong axis here is silent: the car appears underground or off the map.
    """
    S = L.SCALE
    P = np.stack([tr.x * S, tr.z, -tr.y * S], axis=1)              # Godot (x, y, z)
    n = len(P)
    tan = np.roll(P, -1, axis=0) - np.roll(P, 1, axis=0)
    tan /= np.linalg.norm(tan, axis=1)[:, None]

    def entry(i):
        return dict(x=round(float(P[i, 0]), 3), y=round(float(P[i, 1]), 3), z=round(float(P[i, 2]), 3),
                    tx=round(float(tan[i, 0]), 5), tz=round(float(tan[i, 2]), 5))

    i0 = int(tr.i_start)
    st = entry(i0)
    st["yaw"] = round(float(np.arctan2(-st["tx"], -st["tz"])), 5)

    cps = []
    for k, f in enumerate(track.checkpoint_positions(tr)):
        e = entry(int(f) % n)
        cps.append(dict(i=k + 1, s=round(float(tr.s[int(f) % n]) * S, 2), **e))

    data = dict(
        id=MAP_ID,
        model=MAP_ID + ".glb",
        source="blender:source/maps/%s" % MAP_ID,
        length_m=round(float(tr.L_design) * S, 2),
        road_width_m=round(2 * L.ROAD_HALF, 2),
        closed=True,
        spacing_m=round(float(tr.ds) * S, 3),
        axes="Godot: x, y (up), z",
        start=st,
        checkpoints=cps,
        centerline=[[round(float(v), 2) for v in p] for p in P],
    )
    os.makedirs(ASSET_DIR, exist_ok=True)
    with open(ROUTE_JSON, "w") as f:
        json.dump(data, f)
    return ROUTE_JSON


def export_glb(path):
    """Game-ready glTF: geometry + flat materials + vertex colours, no lights / cameras / animation."""
    avail = set(bpy.ops.export_scene.gltf.get_rna_type().properties.keys())
    want = dict(filepath=path, export_format="GLB", use_selection=False, export_apply=False,
                export_yup=True, export_texcoords=True, export_normals=True, export_materials="EXPORT",
                export_vertex_color="ACTIVE", export_all_vertex_colors=True, export_active_vertex_color_when_no_material=True,
                export_cameras=False, export_lights=False, export_extras=True, export_animations=False,
                export_skins=False, export_morph=False)
    kw = {k: v for k, v in want.items() if k in avail}
    missing = sorted(set(want) - avail)
    if missing:
        print("[export] options not available in this Blender build, skipped:", missing)
    bpy.ops.export_scene.gltf(**kw)
    return kw


def main():
    opt = parse_args()
    sc, tr, manifest = build_scene(opt)
    with open(os.path.join(ROOT, "build_manifest.json"), "w") as f:
        json.dump(manifest, f, indent=1, default=str)

    if opt["save"]:
        os.makedirs(ASSET_DIR, exist_ok=True)
        # no atoll_race.blend1 backup next to the deliverable on every rebuild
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
