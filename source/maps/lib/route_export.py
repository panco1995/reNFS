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
    closed = bool(getattr(tr, "closed", True))
    data = dict(
        length_m=tr.L_design * L.SCALE, road_width_m=2 * L.ROAD_HALF, samples=int(tr.n), ds_m=dsf,
        closed=closed, direction=("clockwise" if closed else "open"),
        up="+Z (glTF export converts to +Y up)",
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


def write_route_json(tr, map_id, out_path, spawn_back=None):
    """The route data the game reads: start line, spawn slot, checkpoints and the centreline,
    all in **Godot axes** (x = Blender x, y = Blender z, z = -Blender y — the glTF Y-up
    conversion).

    `start` is the start/finish line (gate 0, and where the gantry stands); `spawn` (optional,
    written when `spawn_back > 0`) is the grid slot `spawn_back` metres *behind* the line
    along the centreline — the game spawns the car there so it starts behind the gantry and
    crosses the line after the lights go out.  `spawn_back` defaults to the map's
    `layout.SPAWN_BACK_M` (0 = no `spawn` field; the car spawns on `start`, old behaviour).

    The game spawns on `spawn` (or `start`), turns the checkpoints into gates and draws the
    centreline on the minimap, so a wrong axis here is silent: the car appears underground
    or off the map.
    """
    S = L.SCALE
    if spawn_back is None:
        spawn_back = float(getattr(L, "SPAWN_BACK_M", 0.0))
    closed = bool(getattr(tr, "closed", True))
    P = np.stack([tr.x * S, tr.z, -tr.y * S], axis=1)              # Godot (x, y, z)
    n = len(P)
    if closed:
        tan = np.roll(P, -1, axis=0) - np.roll(P, 1, axis=0)
    else:
        # an open route has real ends: one-sided differences there (no wrap-around)
        tan = np.empty_like(P)
        tan[1:-1] = P[2:] - P[:-2]
        tan[0] = P[1] - P[0]
        tan[-1] = P[-1] - P[-2]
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
        fi = int(f) if closed else int(min(max(int(f), 0), n - 1))
        e = entry(fi)
        cps.append(dict(i=k + 1, s=round(float(tr.s[fi]) * S, 2), **e))

    data = dict(
        id=map_id,
        model=map_id + ".glb",
        source="blender:source/maps/%s" % map_id,
        length_m=round(float(tr.L_design) * S, 2),
        road_width_m=round(2 * L.ROAD_HALF, 2),
        closed=closed,
        spacing_m=round(float(tr.ds) * S, 3),
        axes="Godot: x, y (up), z",
        start=st,
        checkpoints=cps,
        centerline=[[round(float(v), 2) for v in p] for p in P],
    )

    if not closed:
        # point-to-point route: the finish line is the last centreline sample
        fin = entry(n - 1)
        fin["s"] = round(float(tr.s[n - 1]) * S, 2)
        fin["yaw"] = round(float(np.arctan2(-fin["tx"], -fin["tz"])), 5)
        data["finish"] = fin

    if spawn_back > 0.0:
        # interpolate the centreline `spawn_back` metres behind the start sample
        dsf = float(tr.ds) * S
        if closed:
            f = (i0 - float(spawn_back) / dsf) % n
            a = int(np.floor(f))
            b = (a + 1) % n
            s_m = (float(tr.s[i0]) * S - float(spawn_back)) % (float(tr.L_design) * S)
        else:
            f = max(i0 - float(spawn_back) / dsf, 0.0)
            a = int(min(max(int(np.floor(f)), 0), n - 2))
            b = a + 1
            s_m = max(float(tr.s[i0]) * S - float(spawn_back), 0.0)
        t = f - a
        pos = P[a] * (1.0 - t) + P[b] * t
        tv = tan[a] * (1.0 - t) + tan[b] * t
        tv /= np.linalg.norm(tv)
        data["spawn"] = dict(
            x=round(float(pos[0]), 3), y=round(float(pos[1]), 3), z=round(float(pos[2]), 3),
            tx=round(float(tv[0]), 5), tz=round(float(tv[2]), 5), s=round(float(s_m), 2),
            yaw=round(float(np.arctan2(-tv[0], -tv[2])), 5))

    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    with open(out_path, "w") as f:
        json.dump(data, f)
    return out_path


# Object types that are Blender-only helpers: they stay in the .blend but have no glTF
# primitive.  A CURVE (the `Track_Centerline` guide spline, which carries no bevel geometry)
# would otherwise be evaluated by the exporter into a mesh called "Mesh" with 0 primitives,
# logging `WARNING: Mesh 'Mesh' has no primitives and will be omitted.` on every export.
_NON_GLTF_TYPES = {"CURVE", "SURFACE", "FONT", "META", "CURVES", "POINTCLOUD", "VOLUME"}


def export_glb(path):
    """Game-ready glTF: geometry + flat materials + vertex colours, no lights / cameras / animation.

    Non-mesh helper objects (e.g. the `Track_Centerline` curve) are unlinked from their
    collections for the duration of the export and put back afterwards, so the exporter
    neither writes an empty node for them nor warns about a mesh with no primitives.
    """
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
    parked = []
    for ob in bpy.data.objects:
        if ob.type not in _NON_GLTF_TYPES or not ob.users_collection:
            continue
        cols = list(ob.users_collection)
        for c in cols:
            c.objects.unlink(ob)
        parked.append((ob, cols))
    try:
        bpy.ops.export_scene.gltf(**kw)
    finally:
        for ob, cols in parked:
            for c in cols:
                if ob.name not in c.objects:
                    c.objects.link(ob)
    return kw
