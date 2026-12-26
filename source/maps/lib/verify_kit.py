"""Acceptance-check framework shared by model maps.

Extracted from source/maps/atoll/scripts/verify.py: PASS/FAIL printing, report JSON schema
(`{passed, failed, checks}`) and the mesh / nearest-point helpers.  The blocks the four maps
share word for word live here too:

  - `check_build_contract(runner)`: eight top-level collections -> nothing Godot would
    silently drop (drivers / animation / modifiers / textures) -> flat Principled materials
    -> palette-prefixed material names (emits six checks in that fixed order)
  - `check_collision_meshes(runner)`: the four `COL_*` collision sheets
  - `check_city_windows(runner)`: Blender-side gate for the procedural window data contract
    of `city_kit.Geo.window` (UV + `Col` colour layers on `City_Window_*` pane quads)

Map-specific checks stay in the map's verify.py.
"""
import json

import bpy
import numpy as np

from palette import NAME_PREFIXES as MATERIAL_PREFIXES


def world_verts(ob):
    me = ob.data
    co = np.empty(len(me.vertices) * 3, dtype=np.float32)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3).astype(np.float64)
    M = np.array(ob.matrix_world)
    return co @ M[:3, :3].T + M[:3, 3]


def tri_count(me):
    n = len(me.polygons)
    tot = np.empty(n, dtype=np.int32)
    me.polygons.foreach_get("loop_total", tot)
    return int((tot - 2).sum())


def nearest(P, C):
    """Index of the nearest centreline point for every row of P (chunked brute force)."""
    out = np.empty(len(P), dtype=np.int64)
    for a in range(0, len(P), 4096):
        d = P[a:a + 4096, None, :2] - C[None, :, :2]
        out[a:a + 4096] = np.argmin((d ** 2).sum(-1), axis=1)
    return out


## Start-gantry countdown lamps: `Sign_StartLight_01..NN` lenses on `Sign_StartLight_Housing`
## (material `Sign_Board_Black`), all in the `Signage` collection, material `Sign_StartLight`
## (flat dark red placeholder; Godot overrides the glow by node name, see start_lights.gd).
START_LIGHT_PREFIX = "Sign_StartLight_"
START_LIGHT_MATERIAL = "Sign_StartLight"
START_LIGHT_HOUSING = "Sign_StartLight_Housing"


def start_light_objects(objects):
    """Lamp lens objects of the start gantry (`Sign_StartLight_<digits>`), sorted by name."""
    out = []
    for o in objects:
        if o.name.startswith(START_LIGHT_PREFIX) and o.name[len(START_LIGHT_PREFIX):].isdigit():
            out.append(o)
    return sorted(out, key=lambda o: o.name)


def check_start_lights(objects, expected=5, near_xy=None, tol=20.0):
    """Contract check for the countdown lamps; returns (ok, detail) for `runner.check`.

    `near_xy` (optional): the start line (x, y) in Blender coordinates — the lamp bar
    centre must stay within `tol` metres of it (the lamps are built in world-baked mesh
    coordinates, so use the world-vertex bounding box, not the object origin).
    """
    lamps = start_light_objects(objects)
    housing = [o for o in objects if o.name == START_LIGHT_HOUSING]
    want_names = ["%s%02d" % (START_LIGHT_PREFIX, i + 1) for i in range(expected)]
    bad_mat = [o.name for o in lamps
               if [m.name for m in o.data.materials] != [START_LIGHT_MATERIAL]]
    bad_coll = [o.name for o in lamps
                if "Signage" not in [c.name for c in o.users_collection]]
    housing_mat = [m.name for m in housing[0].data.materials] if housing else []
    dist = None
    if near_xy is not None and lamps:
        pts = np.vstack([world_verts(o) for o in lamps])
        c = 0.5 * (pts.min(axis=0) + pts.max(axis=0))
        dist = float(np.hypot(c[0] - float(near_xy[0]), c[1] - float(near_xy[1])))
    ok = (len(lamps) == expected and [o.name for o in lamps] == want_names
          and len(housing) == 1 and housing_mat == ["Sign_Board_Black"]
          and not bad_mat and not bad_coll
          and (dist is None or dist <= tol))
    detail = dict(
        lamps=[o.name for o in lamps], expected=expected,
        materials=sorted({m.name for o in lamps for m in o.data.materials}),
        housing=[o.name for o in housing], housing_materials=housing_mat,
        bad_materials=bad_mat, bad_collections=bad_coll,
        start_offset_m=round(dist, 2) if dist is not None else None, tol_m=tol)
    return ok, detail


class CheckRunner:
    """Collects PASS/FAIL checks, prints them and writes the report JSON."""

    def __init__(self):
        self.report = {}
        self.failed = []

    def check(self, name, passed, detail):
        self.report[name] = dict(ok=bool(passed), detail=detail)
        if not passed:
            self.failed.append(name)
        print(("PASS  " if passed else "FAIL  ") + name + " :: " + json.dumps(detail, ensure_ascii=False, default=str))

    def finish(self, out_path):
        data = dict(passed=len(self.report) - len(self.failed), failed=self.failed, checks=self.report)
        with open(out_path, "w") as f:
            json.dump(data, f, indent=1, default=str)
        print("\n[verify] %d checks, %d failed -> %s" % (len(self.report), len(self.failed), out_path))
        return data


# --------------------------------------------------------------------------
# Export contract every model map shares (same six checks, same order, same detail)
# --------------------------------------------------------------------------
TOP_COLLECTIONS = ("Track", "Kerbs", "Barriers", "Signage", "Props", "Vegetation", "Water", "Sky")
COLLISION_MESHES = ("COL_Road", "COL_Shoulder", "COL_Barrier", "COL_Terrain")


def check_build_contract(runner, prefixes=None, collections=TOP_COLLECTIONS):
    """Six shared checks, in the order the four maps have always written them:

      eight_top_level_collections, no_drivers_no_animation, no_modifiers,
      no_textures_or_node_groups, flat_principled_materials, material_names_prefixed

    `prefixes` defaults to `palette.NAME_PREFIXES` (first `_`-separated word of every
    material name).  The order matters: it is the order of the report JSON.
    """
    prefixes = MATERIAL_PREFIXES if prefixes is None else prefixes
    need = list(collections)
    have = [c.name for c in bpy.context.scene.collection.children]
    runner.check("eight_top_level_collections", all(n in have for n in need) and not [h for h in have if h not in need],
                 dict(present={n: len(bpy.data.collections[n].all_objects) for n in need if n in bpy.data.collections},
                      extra=[h for h in have if h not in need]))

    # nothing that Godot would silently drop: drivers, modifiers, actions, textures
    ids = []
    for coll in (bpy.data.objects, bpy.data.materials, bpy.data.worlds, bpy.data.node_groups, bpy.data.lights,
                 bpy.data.scenes, bpy.data.curves, bpy.data.textures, bpy.data.meshes):
        ids.extend(list(coll))
    drivers = []
    animated = []
    for idb in ids:
        for label, ad in ((idb.name, getattr(idb, "animation_data", None)),
                          (idb.name + ".node_tree", getattr(getattr(idb, "node_tree", None), "animation_data", None))):
            if ad:
                drivers.extend([(label, fc.data_path) for fc in ad.drivers])
                animated.append(label)
    runner.check("no_drivers_no_animation", not drivers and not animated,
                 dict(drivers=drivers[:6], animated=animated[:6], actions=len(bpy.data.actions)))
    mods = [(o.name, m.type) for o in bpy.data.objects for m in o.modifiers]
    runner.check("no_modifiers", not mods, dict(modifiers=mods[:8], objects_with_modifiers=len({m[0] for m in mods})))
    runner.check("no_textures_or_node_groups", not bpy.data.textures and not bpy.data.node_groups and not bpy.data.images,
                 dict(textures=len(bpy.data.textures), node_groups=len(bpy.data.node_groups), images=len(bpy.data.images)))

    # materials: flat Principled only
    allowed = {"ShaderNodeOutputMaterial", "ShaderNodeBsdfPrincipled"}
    bad_mats = {}
    for m in bpy.data.materials:
        if not m.use_nodes:
            continue
        extra = sorted({n.bl_idname for n in m.node_tree.nodes} - allowed)
        if extra:
            bad_mats[m.name] = extra
    runner.check("flat_principled_materials", not bad_mats,
                 dict(materials=len(bpy.data.materials), with_extra_nodes=bad_mats))
    named = sorted(m.name for m in bpy.data.materials)
    runner.check("material_names_prefixed", all(n.split("_")[0] in prefixes for n in named),
                 dict(materials=named))


def check_collision_meshes(runner, names=COLLISION_MESHES):
    """The four hidden `COL_*` collision sheets exist, are hidden from render and carry the
    `collision` custom property the Godot importer reads."""
    cols = {}
    for n in names:
        ob = bpy.data.objects.get(n)
        cols[n] = None if ob is None else dict(tris=tri_count(ob.data), hide_render=ob.hide_render,
                                               collision_prop=bool(ob.get("collision")))
    runner.check("collision_meshes", all(v and v["hide_render"] and v["collision_prop"] for v in cols.values()), cols)


# --------------------------------------------------------------------------
# Procedural window data contract (city_kit.Geo.window -> building_window.gdshader)
# --------------------------------------------------------------------------
WINDOW_MATERIAL_PREFIX = "City_Window_"
WINDOW_STYLES = (0.125, 0.375, 0.625, 0.875)     # COLOR.g = (style + 0.5) / 4


def check_city_windows(runner, prefix=WINDOW_MATERIAL_PREFIX, name="city_windows_uv_colour_contract"):
    """Every face on a `City_Window_*` material must be one of two things:

      - a **window pane quad** (uv.y > 0.5 on all four corners; `Geo.window`): 4 corners,
        UV = (0 or 1 across, pane height / 2), COLOR = (seed in [0, 1], (style + 0.5) / 4,
        v01 0 bottom / 1 top, 1), horizontal face normal pointing away from the mesh centre
      - a **fallback face**: all corner UVs (0, 0) — landmark boxes / cylinder bands the
        Godot shader draws with virtual window cells instead of the UV contract

    The mesh must carry a UV layer and the `Col` colour layer (`Geo.mesh` forces both).
    Meshes are checked in their local space (archetypes are instanced with a z scale)."""
    styles = np.array(WINDOW_STYLES, dtype=np.float64)
    n_meshes = 0
    n_quads = 0
    n_fallback = 0
    bad_total = 0
    bad_samples = []
    bad_meshes = []
    seen_styles = set()
    for me in bpy.data.meshes:
        slots = [i for i, m in enumerate(me.materials) if m is not None and m.name.startswith(prefix)]
        if not slots:
            continue
        n_meshes += 1
        npoly = len(me.polygons)
        pmat = np.empty(npoly, dtype=np.int32)
        me.polygons.foreach_get("material_index", pmat)
        sel = np.flatnonzero(np.isin(pmat, slots))
        if len(sel) == 0:
            continue
        uvl = me.uv_layers.active
        ca = me.color_attributes.get("Col")
        if uvl is None or ca is None:
            bad_meshes.append(me.name)
            bad_total += len(sel)
            continue

        nv = len(me.vertices)
        co = np.empty(nv * 3, dtype=np.float32)
        me.vertices.foreach_get("co", co)
        co = co.reshape(-1, 3).astype(np.float64)
        nl = len(me.loops)
        lv = np.empty(nl, dtype=np.int32)
        me.loops.foreach_get("vertex_index", lv)
        tot = np.empty(npoly, dtype=np.int32)
        me.polygons.foreach_get("loop_total", tot)
        lstart = np.empty(npoly, dtype=np.int32)
        me.polygons.foreach_get("loop_start", lstart)
        uvt = np.empty(nl * 2, dtype=np.float32)
        uvl.data.foreach_get("uv", uvt)
        uv = uvt.reshape(-1, 2).astype(np.float64)
        if ca.domain == "POINT":
            ct = np.empty(nv * 4, dtype=np.float32)
            ca.data.foreach_get("color", ct)
            col_loop = ct.reshape(-1, 4).astype(np.float64)[lv]
        else:
            ct = np.empty(nl * 4, dtype=np.float32)
            ca.data.foreach_get("color", ct)
            col_loop = ct.reshape(-1, 4).astype(np.float64)

        isq = tot[sel] == 4
        q = sel[isq]
        lq = lstart[q][:, None] + np.arange(4)[None, :]
        quv = uv[lq]
        qwin = (quv[..., 1] > 0.5).all(axis=1)
        qfb = (~qwin) & (np.abs(quv[..., 1]).max(axis=1) <= 1e-6)
        n_quads += int(qwin.sum())
        n_fallback += int(qfb.sum())

        # non-quads and quads with a half-written UV contract are never valid
        bad_faces = [(int(i), ["not_a_quad_or_fallback"]) for i in sel[~isq]]
        bad_faces += [(int(q[i]), ["partial_uv_height"]) for i in np.flatnonzero(~qwin & ~qfb)]

        if qwin.any():
            iw = np.flatnonzero(qwin)
            lw = lq[iw]
            p = co[lv[lw]]                          # (k, 4, 3) local corners
            cuv = uv[lw]
            ccl = col_loop[lw]
            h = p[..., 2].max(axis=1) - p[..., 2].min(axis=1)
            uvy = cuv[..., 1]
            ux = np.sort(cuv[..., 0], axis=1)
            r, g, b, a = ccl[..., 0], ccl[..., 1], ccl[..., 2], ccl[..., 3]
            gmid = g.mean(axis=1)
            sidx = np.argmin(np.abs(gmid[:, None] - styles[None, :]), axis=1)
            nrm = np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0])
            nlen = np.linalg.norm(nrm, axis=1)
            nrm = nrm / np.maximum(nlen, 1e-12)[:, None]
            center = 0.5 * (co.min(axis=0) + co.max(axis=0))
            outward = (nrm * (p.mean(axis=1) - center[None, :])).sum(axis=1)
            bsort = np.sort(b, axis=1)
            ztop = np.where(b > 0.5, p[..., 2], -1e30).max(axis=1)
            zbot = np.where(b <= 0.5, p[..., 2], 1e30).min(axis=1)
            conds = {
                "uv_height_even": (uvy.max(axis=1) - uvy.min(axis=1)) < 1e-3,
                "uv_height_is_pane_half": np.abs(uvy.mean(axis=1) - h * 0.5) < 2e-3,
                "uv_u_0_0_1_1": ((np.abs(ux[:, 0]) < 1e-4) & (np.abs(ux[:, 1]) < 1e-4)
                                 & (np.abs(ux[:, 2] - 1.0) < 1e-4) & (np.abs(ux[:, 3] - 1.0) < 1e-4)),
                "col_seed_0_1": ((r.min(axis=1) >= -1e-4) & (r.max(axis=1) <= 1.0 + 1e-4)
                                 & ((r.max(axis=1) - r.min(axis=1)) < 1e-4)),
                "col_style": (((g.max(axis=1) - g.min(axis=1)) < 1e-4)
                              & (np.abs(gmid - styles[sidx]) < 5e-3)),
                "col_v01_top_higher": ((np.abs(bsort[:, 0]) < 1e-4) & (np.abs(bsort[:, 1]) < 1e-4)
                                       & (np.abs(bsort[:, 2] - 1.0) < 1e-4) & (np.abs(bsort[:, 3] - 1.0) < 1e-4)
                                       & (ztop > zbot)),
                "col_alpha_1": np.abs(a - 1.0).max(axis=1) < 1e-3,
                "normal_horizontal": np.abs(nrm[:, 2]) < 0.01,
                "normal_outward": outward > 0.0,
            }
            ok = np.ones(len(iw), dtype=bool)
            for v in conds.values():
                ok &= v
            seen_styles.update(int(s) for s in sidx[ok])
            for i in np.flatnonzero(~ok):
                bad_faces.append((int(q[iw[i]]),
                                  [k for k, v in conds.items() if not v[i]]))
        if bad_faces:
            bad_total += len(bad_faces)
            for pi, why in bad_faces[:max(0, 6 - len(bad_samples))]:
                bad_samples.append([me.name, pi, why])

    detail = dict(
        meshes=n_meshes, window_quads=n_quads, fallback_faces=n_fallback,
        styles=sorted(seen_styles), bad=bad_total, bad_meshes=bad_meshes[:6],
        bad_samples=bad_samples,
    )
    runner.check(name, bad_total == 0 and n_quads > 0, detail)
