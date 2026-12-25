"""Map deliverables export: centreline JSON, route.json (Godot axes) and the GLB itself.

Extracted from source/maps/atoll/scripts/build.py.  Needs the map's `layout` module on
sys.path (SCALE, ROAD_HALF, track()) and track_kit.checkpoint_positions().
"""
import json
import os

import bpy
import numpy as np

import layout as L
import track_kit as track


def write_centerline_json(tr, out_path):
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
    with open(out_path, "w") as f:
        json.dump(data, f)
    return out_path


def write_route_json(tr, map_id, out_path):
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
    st["s"] = round(float(tr.s[i0]) * S, 2)
    st["yaw"] = round(float(np.arctan2(-st["tx"], -st["tz"])), 5)

    cps = []
    for k, f in enumerate(track.checkpoint_positions(tr)):
        e = entry(int(f) % n)
        cps.append(dict(i=k + 1, s=round(float(tr.s[int(f) % n]) * S, 2), **e))

    data = dict(
        id=map_id,
        model=map_id + ".glb",
        source="blender:source/maps/%s" % map_id,
        length_m=round(float(tr.L_design) * S, 2),
        road_width_m=round(2 * L.ROAD_HALF, 2),
        closed=True,
        spacing_m=round(float(tr.ds) * S, 3),
        axes="Godot: x, y (up), z",
        start=st,
        checkpoints=cps,
        centerline=[[round(float(v), 2) for v in p] for p in P],
    )
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    with open(out_path, "w") as f:
        json.dump(data, f)
    return out_path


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
