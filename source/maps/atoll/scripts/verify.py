"""Acceptance checks on the delivered map.

    blender -b source/maps/atoll/atoll.blend --python source/maps/atoll/scripts/verify.py

Reads only the delivered files (no rebuild) and writes verify_report.json next to them.
Every check is derived from the confirmed brief; FAIL lines are the ones to fix.
"""
import json
import math
import os
import sys

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
REPO = os.path.abspath(os.path.join(ROOT, "..", "..", ".."))
MAP_ID = "atoll"
ASSET_DIR = os.path.join(REPO, "assets", "maps", MAP_ID)
ROAD_HALF = 6.0
TARGET_LENGTH = 4600.0
CHECKPOINT_COUNT = 12
GATE_OBJECTS = 13  # start/finish + CHECKPOINT_COUNT checkpoint banners / gantries

# Shared check runner / mesh helpers live in source/maps/lib/verify_kit.py
_LIB = os.path.abspath(os.path.join(HERE, "..", "..", "lib"))
if _LIB not in sys.path:
    sys.path.insert(0, _LIB)
from verify_kit import CheckRunner, world_verts, tri_count, nearest, check_start_lights  # noqa: E402
from palette import NAME_PREFIXES as MATERIAL_PREFIXES  # noqa: E402

V = CheckRunner()
check = V.check


# --------------------------------------------------------------------------
# centreline: a cyclic curve of ~4.6 km that matches the traced reference route
# --------------------------------------------------------------------------
cl = bpy.data.objects.get("Track_Centerline")
check("centerline_is_curve_object",
      cl is not None and cl.type == "CURVE" and cl.data.splines[0].use_cyclic_u,
      dict(type=cl.type if cl else None, cyclic=bool(cl.data.splines[0].use_cyclic_u) if cl else None))
pts = np.empty(len(cl.data.splines[0].points) * 4, dtype=np.float32)
cl.data.splines[0].points.foreach_get("co", pts)
C = pts.reshape(-1, 4)[:, :3].astype(np.float64)
seg = np.linalg.norm(np.roll(C, -1, axis=0) - C, axis=1)
length = float(seg.sum())
check("track_length_about_4_6km", abs(length - TARGET_LENGTH) < 15.0,
      dict(length_m=round(length, 2), samples=len(C), target_m=TARGET_LENGTH))
check("road_width_12m", abs(float(cl.get("road_width_m", 0.0)) - 12.0) < 0.01, dict(road_width_m=cl.get("road_width_m")))

with open(os.path.join(ROOT, "route_trace.json")) as f:
    route = json.load(f)
P = np.array(route["points"], dtype=np.float64)
x0, y0, x1, y1 = route["bbox"]
P[:, 0] -= 0.5 * (x0 + x1)
P[:, 1] = -(P[:, 1] - 0.5 * (y0 + y1))
scale = TARGET_LENGTH / float(np.linalg.norm(np.diff(np.vstack([P, P[:1]]), axis=0), axis=1).sum())
P *= scale
d = np.linalg.norm(P[:, None, :2] - C[None, :, :2], axis=2).min(axis=1)
check("centerline_matches_reference_route", float(d.max()) < 4.0,
      dict(max_deviation_m=round(float(d.max()), 3), mean_deviation_m=round(float(d.mean()), 3),
           trace_points=len(P), turns_in_trace=route.get("turns")))

t = np.roll(C, -1, axis=0) - np.roll(C, 1, axis=0)
t /= np.linalg.norm(t, axis=1)[:, None]
N = np.stack([-t[:, 1], t[:, 0]], axis=1)          # left normal (xy)
area = 0.5 * float(np.sum(C[:, 0] * np.roll(C[:, 1], -1) - np.roll(C[:, 0], -1) * C[:, 1]))
check("driving_direction_clockwise", area < 0.0, dict(signed_area_m2=round(area, 1)))

# --------------------------------------------------------------------------
# collections
# --------------------------------------------------------------------------
need = ["Track", "Kerbs", "Barriers", "Signage", "Props", "Vegetation", "Water", "Sky"]
have = [c.name for c in bpy.context.scene.collection.children]
check("eight_top_level_collections", all(n in have for n in need) and not [h for h in have if h not in need],
      dict(present={n: len(bpy.data.collections[n].all_objects) for n in need if n in bpy.data.collections},
           extra=[h for h in have if h not in need]))

# --------------------------------------------------------------------------
# nothing that Godot would silently drop: drivers, modifiers, actions, textures
# --------------------------------------------------------------------------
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
check("no_drivers_no_animation", not drivers and not animated,
      dict(drivers=drivers[:6], animated=animated[:6], actions=len(bpy.data.actions)))
mods = [(o.name, m.type) for o in bpy.data.objects for m in o.modifiers]
check("no_modifiers", not mods, dict(modifiers=mods[:8], objects_with_modifiers=len({m[0] for m in mods})))
check("no_textures_or_node_groups", not bpy.data.textures and not bpy.data.node_groups and not bpy.data.images,
      dict(textures=len(bpy.data.textures), node_groups=len(bpy.data.node_groups), images=len(bpy.data.images)))

# --------------------------------------------------------------------------
# materials: flat Principled only
# --------------------------------------------------------------------------
allowed = {"ShaderNodeOutputMaterial", "ShaderNodeBsdfPrincipled"}
bad_mats = {}
for m in bpy.data.materials:
    if not m.use_nodes:
        continue
    extra = sorted({n.bl_idname for n in m.node_tree.nodes} - allowed)
    if extra:
        bad_mats[m.name] = extra
check("flat_principled_materials", not bad_mats,
      dict(materials=len(bpy.data.materials), with_extra_nodes=bad_mats))
named = sorted(m.name for m in bpy.data.materials)
check("material_names_prefixed", all(n.split("_")[0] in MATERIAL_PREFIXES for n in named),
      dict(materials=named))

# --------------------------------------------------------------------------
# collision meshes
# --------------------------------------------------------------------------
cols = {}
for n in ("COL_Road", "COL_Shoulder", "COL_Barrier", "COL_Terrain"):
    ob = bpy.data.objects.get(n)
    cols[n] = None if ob is None else dict(tris=tri_count(ob.data), hide_render=ob.hide_render,
                                           collision_prop=bool(ob.get("collision")))
check("collision_meshes", all(v and v["hide_render"] and v["collision_prop"] for v in cols.values()), cols)

# --------------------------------------------------------------------------
# road surface: planar cross-sections, no steps, banking 3-5 deg in the corners
# --------------------------------------------------------------------------
road = bpy.data.objects["Track_Road"]
RV = world_verts(road)          # 注意别叫 V —— 上面 V 是 CheckRunner
idx = nearest(RV, C)
lat = ((RV[:, :2] - C[idx, :2]) * N[idx]).sum(1)
surf = np.abs(lat) <= ROAD_HALF - 0.05
a_row = np.full(len(C), np.nan)
b_row = np.full(len(C), np.nan)
res = np.zeros(len(C))
for i in np.unique(idx[surf]):
    m = surf & (idx == i)
    A = np.stack([np.ones(m.sum()), lat[m]], axis=1)
    sol, *_ = np.linalg.lstsq(A, RV[m, 2], rcond=None)
    a_row[i], b_row[i] = sol
    res[i] = np.abs(A @ sol - RV[m, 2]).max()
ok_rows = ~np.isnan(a_row)
bank = np.degrees(np.arctan(np.abs(b_row[ok_rows])))
da = np.abs(np.diff(a_row[ok_rows]))
check("road_cross_section_planar", float(res[ok_rows].max()) < 0.01,
      dict(max_residual_m=round(float(res[ok_rows].max()), 5), rows=int(ok_rows.sum())))
check("road_no_steps", float(da.max()) < 0.15,
      dict(max_dz_between_rows_m=round(float(da.max()), 4),
           max_grade_pct=round(float(da.max() / np.median(seg)) * 100, 2), rows_checked=int(ok_rows.sum())))
check("corner_banking_3_to_5_deg", 3.0 <= float(bank.max()) <= 5.2,
      dict(max_bank_deg=round(float(bank.max()), 3), rows_bank_ge_3deg=int((bank >= 3.0).sum()),
           rows_total=int(bank.size)))
check("deck_over_water", float(C[:, 2].min()) > 0.5,
      dict(road_z_min=round(float(C[:, 2].min()), 3), road_z_max=round(float(C[:, 2].max()), 3)))

# --------------------------------------------------------------------------
# kerbs / barriers / signage
# --------------------------------------------------------------------------
kerbs = bpy.data.objects.get("Track_Kerbs")
km = [m.name for m in kerbs.data.materials] if kerbs else []
check("kerbs_red_and_white", kerbs is not None and set(km) == {"Kerb_Red", "Kerb_White"},
      dict(tris=tri_count(kerbs.data) if kerbs else 0, materials=km))
bars = sorted(o.name for o in bpy.data.collections["Barriers"].all_objects)
check("barriers", all(n in bars for n in ("Barrier_Guardrail", "Barrier_TireWall", "Barrier_PitWall", "Track_Deck_Rails")),
      dict(objects=bars))
gantries = sorted(o.name for o in bpy.data.collections["Signage"].all_objects
                  if o.name.startswith("Sign_Gantry_")
                  and not o.name.endswith(("_Banner", "_Hang")))
cps = [g for g in gantries if "CHECKPOINT" in g]
check("gantries_start_plus_12_checkpoints",
      len(cps) == CHECKPOINT_COUNT and len(gantries) == GATE_OBJECTS and any("START" in g for g in gantries),
      dict(gantries=gantries, checkpoints=len(cps), expected=CHECKPOINT_COUNT))
gantry_texts = [o.name for o in bpy.data.collections["Signage"].all_objects
                if o.name.startswith("Sign_Gantry_") and o.name.endswith("_Text")]


def banner_mats(ob):
    return [m.name for m in ob.data.materials] if ob is not None else []


start_banner = bpy.data.objects.get("Sign_Gantry_START_FINISH_Banner")
cp_banner = bpy.data.objects.get(cps[0] + "_Banner") if cps else None


def banner_cover(ob):
    """Checker face coverage: the front quads must tile the whole banner rectangle edge
    to edge (no trim / blank margin) with exactly two chequer colours, and the back face
    must be gridded too (so the cloth wind shader bends both sides together)."""
    if ob is None:
        return None
    me = ob.data
    back = len(me.materials) - 1
    front = [p for p in me.polygons if p.material_index != back]
    rear = [p for p in me.polygons if p.material_index == back]
    if not front or not rear:
        return None
    vs = np.array([v.co[:] for v in me.vertices])
    fv = np.array([vs[list(p.vertices)] for p in front])
    w = float(fv[..., 1].max() - fv[..., 1].min())      # local y = lateral
    h = float(fv[..., 2].max() - fv[..., 2].min())      # local z = height
    area = float(sum(p.area for p in front))
    return dict(width=round(w, 3), height=round(h, 3),
                cover=round(area / (w * h), 4) if w * h > 0 else 0.0,
                colors=sorted({me.materials[p.material_index].name for p in front}),
                front_faces=len(front), back_faces=len(rear))


sc = banner_cover(start_banner)
cc = banner_cover(cp_banner)


def full_bleed(cov):
    return (cov is not None and abs(cov["cover"] - 1.0) < 0.005
            and len(cov["colors"]) == 2 and cov["back_faces"] >= cov["front_faces"])


check("gantry_banners_no_text_full_bleed",
      not gantry_texts and start_banner is not None and cp_banner is not None
      and banner_mats(start_banner) == ["Sign_Banner_White", "Sign_Banner_Blue", "Sign_Banner_Back"]
      and banner_mats(cp_banner) == ["Sign_Banner_White", "Sign_Banner_Blue", "Sign_Banner_Back"]
      and full_bleed(sc) and full_bleed(cc)
      and sc["width"] == cc["width"] and sc["height"] == cc["height"]
      and sc["colors"] == ["Sign_Banner_Blue", "Sign_Banner_White"]
      and cc["colors"] == ["Sign_Banner_Blue", "Sign_Banner_White"],
      dict(gantry_texts=gantry_texts, start_materials=banner_mats(start_banner),
           checkpoint_materials=banner_mats(cp_banner),
           start_cover=sc, checkpoint_cover=cc))
_start_ok, _start_detail = check_start_lights(bpy.data.objects, near_xy=C[0][:2])
check("start_gantry_countdown_lights", _start_ok, _start_detail)
markings = bpy.data.objects.get("Track_Markings")
marking_mats = [m.name for m in markings.data.materials] if markings else []
# The painted start/finish line must sit exactly on the route start sample (route.json
# `start`, gate 0, the StartFinish Area3D): same sample `i_start`, full road width,
# 0.45 m band.  It is a plain white band — the blue/white chequer stays on the gantry
# banners only (checked above: banners keep the two-colour full-bleed chequer).
start_line = bpy.data.objects.get("Track_StartLine")
sl_mats = [m.name for m in start_line.data.materials] if start_line else []
sl_detail = dict(materials=sl_mats, tris=tri_count(start_line.data) if start_line else 0)
sl_ok = start_line is not None and sl_mats == ["Track_Paint"]
if sl_ok:
    SL = world_verts(start_line)
    cen = SL.mean(axis=0)
    lat_sl = ((SL[:, :2] - C[0][:2]) * N[0]).sum(1)
    tan_dir = t[0]
    tan_sl = ((SL[:, :2] - C[0][:2]) * tan_dir[:2]).sum(1)
    sl_detail.update(
        centroid_error_m=round(float(np.linalg.norm(cen[:2] - C[0][:2])), 4),
        width_m=round(float(lat_sl.max() - lat_sl.min()), 3),
        band_m=round(float(tan_sl.max() - tan_sl.min()), 3),
        z_offset_m=round(float(cen[2] - C[0][2]), 4),
    )
    sl_ok = (sl_detail["centroid_error_m"] < 0.04
             and abs(sl_detail["width_m"] - 12.0) < 0.05
             and abs(sl_detail["band_m"] - 0.45) < 0.03
             and abs(sl_detail["z_offset_m"] - 0.012) < 0.02)
check("start_line_painted_at_route_start", sl_ok, sl_detail)
check("ground_markings_paint_only", markings is not None and marking_mats == ["Track_Paint"],
      dict(materials=marking_mats, tris=tri_count(markings.data) if markings else 0))
# 12 slot numbers in the same white paint, flat on the road, centred in their boxes
# (row 1 at SPAWN_BACK_M = 8 m behind the line, then every 8 m, lateral ±2.6 m)
s_cum = np.concatenate([[0.0], np.cumsum(seg)])
nums = [bpy.data.objects.get("Track_SlotNum_%02d" % (k + 1)) for k in range(12)]
num_bad = []
for k, o in enumerate(nums):
    if o is None or o.type != "MESH" or [m.name for m in o.data.materials] != ["Track_Paint"]:
        num_bad.append("missing")
        continue
    p = np.array(o.matrix_world.translation[:3], dtype=np.float64)
    idx = int(nearest(p[None, :], C)[0])
    lat_s = float((((p - C[idx])[:2]) * N[idx]).sum())
    back = float((length - s_cum[idx]) % length)
    want_lat = 2.6 if k % 2 == 0 else -2.6
    want_back = 8.0 + 8.0 * k + 0.8
    # two-digit labels ("01".."12"): a bare "1" collapses to an 8 cm vertical bar in
    # Bfont and reads as a scratch — keep the glyph run wide enough to be legible
    W = world_verts(o)
    xd = np.array(o.matrix_world, dtype=np.float64)[:3, 0]
    xd /= np.linalg.norm(xd)
    glyph_w = float((W @ xd).max() - (W @ xd).min())
    if (abs(lat_s - want_lat) > 0.35 or abs(((back - want_back + length / 2) % length) - length / 2) > 2.2
            or not (0.25 <= glyph_w <= 0.80)):
        num_bad.append(o.name)
check("grid_slot_numbers", not num_bad, dict(numbers=12, bad=num_bad))
texts = [o for o in bpy.data.collections["Signage"].all_objects if o.name.endswith("_Text") or o.name.startswith("Sign_Dist_")]
check("sign_text_is_mesh", texts and all(o.type == "MESH" for o in texts),
      dict(text_objects=len(texts), curves=[o.name for o in texts if o.type != "MESH"][:4]))
arrows = bpy.data.objects.get("Sign_Arrow_Boards")
check("distance_and_arrow_boards",
      bpy.data.objects.get("Sign_Board_Frames") is not None and arrows is not None
      and {m.name for m in arrows.data.materials} == {"Sign_Board_Black", "Sign_Arrow_Yellow"},
      dict(distance_texts=len([o for o in texts if o.name.startswith("Sign_Dist_")]),
           arrow_board_tris=tri_count(arrows.data) if arrows else 0,
           arrow_materials=[m.name for m in arrows.data.materials] if arrows else None))

# --------------------------------------------------------------------------
# vegetation: 3 palm poses, every species carries wind weights as a colour attribute,
# nothing overhangs the driving line
# --------------------------------------------------------------------------
veg = bpy.data.collections["Vegetation"]
veg_objs = [o for o in veg.all_objects if o.type == "MESH"]
palms = [o for o in veg_objs if o.name.startswith("Palm_")]
shrubs = [o for o in veg_objs if o.name.startswith("Shrub_")]
trees = [o for o in veg_objs if o.name.startswith("Tree_")]
bananas = [o for o in veg_objs if o.name.startswith("Banana_")]
pandanus = [o for o in veg_objs if o.name.startswith("Pandanus_")]
grass = [o for o in veg_objs if o.name.startswith("Grass_")]
poses = sorted({o.data.name.split("_")[1] for o in palms})
src_meshes = {o.data.name for o in veg_objs}
wind = {o.data.name for o in veg_objs if "Wind" in o.data.color_attributes}
check("three_palm_poses", len(poses) >= 3,
      dict(poses=poses, palm_instances=len(palms), shrub_instances=len(shrubs),
           tree_instances=len(trees), banana_instances=len(bananas),
           pandanus_instances=len(pandanus), grass_instances=len(grass),
           source_meshes=sorted(src_meshes)))
check("wind_weights_are_vertex_colours", wind == src_meshes and bool(wind),
      dict(meshes_with_wind_attribute=len(wind), of=len(src_meshes), sample=sorted(wind)[:3]))

viol = 0
min_lat = 1e9
worst = None
for o in veg_objs:
    W = world_verts(o)
    oi = int(np.argmin(((C[:, :2] - np.array(o.matrix_world.translation[:2])) ** 2).sum(1)))
    lo, hi = max(0, oi - 60), min(len(C), oi + 61)
    j = lo + np.argmin(((W[:, None, :2] - C[None, lo:hi, :2]) ** 2).sum(-1), axis=1)
    la = ((W[:, :2] - C[j, :2]) * N[j]).sum(1)
    inside = np.abs(la) < ROAD_HALF + 1.5          # at any height: nothing may overhang the road
    if inside.any():
        viol += int(inside.sum())
        worst = o.name
    min_lat = min(min_lat, float(np.abs(la).min()))
check("vegetation_clear_of_driving_line", viol == 0,
      dict(vertices_inside_road_corridor=viol, min_lateral_m=round(min_lat, 2), worst=worst,
           limit_lat_m=ROAD_HALF + 1.5))

# --------------------------------------------------------------------------
# props: shells, villas, corals, fish, rocks
# --------------------------------------------------------------------------
shells = [o for o in bpy.data.objects if o.get("shell_kind")]
kinds = {}
for o in shells:
    kinds[o.get("shell_kind")] = kinds.get(o.get("shell_kind"), 0) + 1
check("shells_15_three_kinds", len(shells) >= 15 and len(kinds) >= 3, dict(total=len(shells), kinds=kinds))
villas = [o.name for o in bpy.data.objects if o.get("villa")]
bw = bpy.data.objects.get("Boardwalk")
check("overwater_villas_5plus", len(villas) >= 5 and bw is not None, dict(villas=villas, boardwalk=bool(bw)))
corals = [o.name for o in bpy.data.objects if o.name.startswith("Coral_") and o.type == "MESH"
          and not o.name.startswith(("Coral_Brain_1", "Coral_Brain_2", "Coral_Brain_3",
                                     "Coral_Staghorn_1", "Coral_Staghorn_2", "Coral_Staghorn_3",
                                     "Coral_Fan_1", "Coral_Fan_2"))]
coral_kinds = {}
for n in corals:
    k = n.split("_")[1]
    coral_kinds[k] = coral_kinds.get(k, 0) + 1
check("corals_three_kinds", all(k in coral_kinds for k in ("Brain", "Staghorn", "Fan")), dict(counts=coral_kinds))
schools = [o for o in bpy.data.objects if o.name.startswith("Fish_School_")]
# The swim shader reads COLOR (side axis: rgb * 2 - 1) and UV (u = tail weight, v = phase)
# — glTF drops an un-exported colour attribute and the fish freeze solid silently.
def _fish_swim_data(o):
    me = o.data
    ca = me.color_attributes.get("Swim")
    if ca is None or len(me.uv_layers) == 0:
        return None
    col = np.zeros(len(me.vertices) * 4, dtype=np.float32)
    ca.data.foreach_get("color", col)
    col = col.reshape(-1, 4)
    side = col[:, :3] * 2.0 - 1.0
    return dict(side_len_min=round(float(np.linalg.norm(side, axis=1).min()), 3),
                side_len_max=round(float(np.linalg.norm(side, axis=1).max()), 3))


swim = [_fish_swim_data(o) for o in schools]
check("fish_schools_with_swim_data",
      len(schools) >= 3 and all(s is not None for s in swim)
      and min(s["side_len_min"] for s in swim) > 0.95 and max(s["side_len_max"] for s in swim) < 1.05,
      dict(schools=len(schools), fish=sum(tri_count(o.data) // 44 for o in schools),
           swim=[swim[0]] if swim else [], missing=[o.name for o, s in zip(schools, swim) if s is None]))
rocks = [o for o in bpy.data.objects if o.name.startswith("Rock_") and o.type == "MESH"]
check("shore_rocks", len(rocks) >= 20, dict(rocks=len(rocks)))

# beach life props (lib/beach_kit.py placements): boats / kayaks / surfboards /
# umbrellas + towels / lagoon buoys / boardwalk life rings + crates
beach = {}
for key, pfx in (("boats", "Boat_"), ("kayaks", "Kayak_"), ("surfboards", "Beach_Surfboard_"),
                 ("umbrellas", "Beach_Umbrella_"), ("towels", "Beach_Towel_"),
                 ("buoys", "Beach_Buoy_"), ("life_rings", "Beach_LifeRing_"),
                 ("crates", "Beach_Crate_")):
    beach[key] = [o for o in bpy.data.objects if o.name.startswith(pfx) and o.type == "MESH"]
beach_min = dict(boats=4, kayaks=3, surfboards=2, umbrellas=8, towels=8, buoys=10,
                 life_rings=5, crates=6)
check("beach_life_props",
      all(len(beach[k]) >= v for k, v in beach_min.items()),
      dict(counts={k: len(v) for k, v in beach.items()}, minimum=beach_min,
           tris=sum(tri_count(o.data) for v in beach.values() for o in v)))

# --------------------------------------------------------------------------
# pit block details (lib/track_kit.py::build_pit_details — separate Props objects)
# --------------------------------------------------------------------------
pit_bld = bpy.data.objects.get("Pit_Building")
PIT_DETAIL = ["Pit_TireStacks", "Pit_GarageClutter", "Pit_RoofUnits", "Pit_TimingTower",
              "Pit_TimingScreen_01", "Pit_TimingScreen_02", "Pit_Flags"]
pit_want_mats = {
    "Pit_TireStacks": ["Barrier_TireWall"],
    "Pit_GarageClutter": ["Pit_Trim", "Kerb_Red"],
    "Pit_RoofUnits": ["Pit_Trim", "Pit_Roof"],
    "Pit_TimingTower": ["Pit_Wall", "Pit_Trim", "Kerb_Red"],
    "Pit_TimingScreen_01": ["Pit_Glass"],
    "Pit_TimingScreen_02": ["Pit_Glass"],
    "Pit_Flags": ["Sign_Banner_Blue", "Sign_Banner_White", "Pit_Trim"],
}
pit_ob = {n: bpy.data.objects.get(n) for n in PIT_DETAIL}


def _runs(proj, gap):
    """Number of runs of 1-D projections separated by more than `gap` metres."""
    if len(proj) == 0:
        return 0
    s = np.sort(np.asarray(proj, dtype=np.float64))
    return 1 + int((np.diff(s) > gap).sum())


pit_present = pit_bld is not None and all(
    o is not None and o.type == "MESH" and "Props" in [c.name for c in o.users_collection]
    for o in pit_ob.values())
ZG = U_LANE = N_FRONT = PIT_C = None
if pit_bld is not None and pit_bld.type == "MESH":
    _PV = world_verts(pit_bld)
    PIT_C = 0.5 * (_PV.min(axis=0) + _PV.max(axis=0))
    _pid = int(nearest(PIT_C[None, :], C)[0])
    U_LANE = np.array([t[_pid][0], t[_pid][1], 0.0], dtype=np.float64)
    U_LANE /= np.linalg.norm(U_LANE)
    N_FRONT = np.array([-N[_pid][0], -N[_pid][1], 0.0], dtype=np.float64)
    N_FRONT /= np.linalg.norm(N_FRONT)
    ZG = float(_PV[:, 2].min()) + 0.15   # shell bottom is local z -0.15 → ZG = local z 0

pit_ok = False
pit_detail = dict(present=pit_present, missing=[n for n, o in pit_ob.items() if o is None])
if pit_present and ZG is not None:
    DV = {n: world_verts(pit_ob[n]) for n in PIT_DETAIL}
    zmin = {n: round(float(DV[n][:, 2].min()) - ZG, 3) for n in PIT_DETAIL}
    zmax = {n: round(float(DV[n][:, 2].max()) - ZG, 3) for n in PIT_DETAIL}
    tris = {n: tri_count(pit_ob[n].data) for n in PIT_DETAIL}
    bad_mats = [n for n in PIT_DETAIL
                if [m.name for m in pit_ob[n].data.materials] != pit_want_mats[n]]
    far = [n for n in PIT_DETAIL
           if float(np.linalg.norm(DV[n].mean(axis=0) - PIT_C)) >= 45.0]
    ground = lambda n: DV[n][DV[n][:, 2] < ZG + 0.03]
    clusters = dict(
        tyre_pairs=_runs(DV["Pit_TireStacks"] @ U_LANE, 4.0),      # two piles flanking each mid pier
        roof_units=_runs(DV["Pit_RoofUnits"] @ U_LANE, 4.0),
        flag_poles=_runs(DV["Pit_Flags"] @ U_LANE, 5.0),
    )
    clutter_span = round(float(np.ptp(ground("Pit_GarageClutter") @ U_LANE)), 2)
    fl = pit_ob["Pit_Flags"].data
    ftm = [m.name for m in fl.materials]
    bidx = [i for i, n in enumerate(ftm) if n.startswith("Sign_Banner_")]
    bpoly = [p for p in fl.polygons if p.material_index in bidx]
    bset = set()
    for p in bpoly:
        bset.update(p.vertices)
    bz = DV["Pit_Flags"][sorted(bset), 2] - ZG if bset else np.zeros(1)
    flag_faces = dict(count=len(bpoly), height=round(float(bz.max() - bz.min()), 3),
                      colors=sorted({ftm[p.material_index] for p in bpoly}))
    pit_ok = (
        not bad_mats and not far
        and clusters["tyre_pairs"] == 5 and clutter_span > 75.0
        and clusters["roof_units"] == 6 and clusters["flag_poles"] == 4
        and abs(zmin["Pit_TireStacks"]) < 0.02 and abs(zmax["Pit_TireStacks"] - 1.18) < 0.03
        and abs(zmin["Pit_GarageClutter"]) < 0.02 and abs(zmax["Pit_GarageClutter"] - 1.09) < 0.03
        and abs(zmin["Pit_RoofUnits"] - 5.95) < 0.03 and abs(zmax["Pit_RoofUnits"] - 6.79) < 0.04
        and abs(zmin["Pit_TimingTower"] - 5.95) < 0.03 and abs(zmax["Pit_TimingTower"] - 11.66) < 0.05
        and abs(zmin["Pit_Flags"] - 6.42) < 0.03 and abs(zmax["Pit_Flags"] - 9.68) < 0.04
        and tris["Pit_TireStacks"] >= 2200 and tris["Pit_GarageClutter"] >= 1300
        and tris["Pit_RoofUnits"] >= 700 and tris["Pit_TimingTower"] >= 140
        and tris["Pit_Flags"] >= 300
        and flag_faces["count"] >= 48 and abs(flag_faces["height"] - 1.85) < 0.04
        and flag_faces["colors"] == ["Sign_Banner_Blue", "Sign_Banner_White"])
    pit_detail.update(tris=tris, clusters=clusters, clutter_span=clutter_span,
                      zmin=zmin, zmax=zmax, bad_materials=bad_mats,
                      far_from_building=far, flags=flag_faces)
check("pit_details", pit_ok, pit_detail)

# timing tower screens: two 1.36 × 0.92 m glass plates side by side on the tower front
s1, s2 = pit_ob.get("Pit_TimingScreen_01"), pit_ob.get("Pit_TimingScreen_02")
scr_ok = False
scr_detail = {}
if (s1 is not None and s2 is not None and s1.type == "MESH" and s2.type == "MESH"
        and ZG is not None and pit_present):
    v1, v2 = world_verts(s1), world_verts(s2)
    c1, c2 = v1.mean(axis=0), v2.mean(axis=0)
    us = c2 - c1
    us[2] = 0.0
    sep = float(np.linalg.norm(us))
    if sep > 1e-6:
        us /= sep
        ns = np.cross(us, np.array([0.0, 0.0, 1.0]))
        panels = {}
        for nm, vv, cc in (("Pit_TimingScreen_01", v1, c1), ("Pit_TimingScreen_02", v2, c2)):
            dv = vv - cc
            panels[nm] = dict(
                width=round(float(np.ptp(dv @ us)), 3),
                height=round(float(np.ptp(dv[:, 2])), 3),
                thick=round(float(np.ptp(dv @ ns)), 3),
                tris=tri_count(pit_ob[nm].data),
                mats=[m.name for m in pit_ob[nm].data.materials],
            )
        pair_c = 0.5 * (c1 + c2)
        tower = None
        tv = world_verts(pit_ob["Pit_TimingTower"])
        tc = 0.5 * (tv.min(axis=0) + tv.max(axis=0))
        tower = dict(
            lateral=round(float((pair_c - tc) @ U_LANE), 3),
            front=round(float((pair_c - tc) @ N_FRONT), 3),
            top=round(float(tv[:, 2].max() - ZG), 3),
        )
        scr_detail = dict(separation=round(sep, 3), dz=round(float(abs(c1[2] - c2[2])), 4),
                          z_local=round(float(pair_c[2] - ZG), 3),
                          panels=panels, tower=tower)
        scr_ok = (
            all(p["mats"] == ["Pit_Glass"] for p in panels.values())
            and all(p["tris"] == 12
                    and abs(p["width"] - 1.36) < 0.02
                    and abs(p["height"] - 0.92) < 0.02
                    and abs(p["thick"] - 0.10) < 0.02
                    for p in panels.values())
            and abs(sep - 1.70) < 0.03 and abs(c1[2] - c2[2]) < 0.02
            and abs(pair_c[2] - ZG - 8.6) < 0.05
            and abs(tower["lateral"]) < 0.05
            and 0.60 < tower["front"] < 0.95 and tower["top"] > 11.0)
check("pit_timing_screens", scr_ok, scr_detail)

# --------------------------------------------------------------------------
# water
# --------------------------------------------------------------------------
w = bpy.data.objects.get("Water_Surface")
wm = [m.name for m in w.data.materials] if w else []
check("static_water_surface", w is not None and not w.modifiers and set(wm) == {"Water_Lagoon", "Water_Ocean"},
      dict(materials=wm, modifiers=[m.type for m in w.modifiers] if w else None,
           tris=tri_count(w.data) if w else 0))
# 顶点波浪：顶点色 Wave 的 R 是波幅权重（浅水 0 / 水道 1 / 加密块边缘渐隐到 0）。
# 缺这个属性的话 Godot 里 COLOR 是白的（权重 1），整张粗网格都会被位移 —— 静默出错。
wa = w.data.color_attributes.get("Wave") if w else None
wav = None
if wa is not None:
    wav = np.zeros(len(w.data.vertices) * 4, dtype=np.float32)
    wa.data.foreach_get("color", wav)
    wav = wav.reshape(-1, 4)[:, 0]
check("water_wave_weight_attr", wa is not None and float(wav.min()) <= 0.02 and float(wav.max()) >= 0.9,
      dict(attr=wa.name if wa else None,
           wmin=round(float(wav.min()), 3) if wa else None,
           wmax=round(float(wav.max()), 3) if wa else None,
           nonzero=int((wav > 0.01).sum()) if wa else 0))

# --------------------------------------------------------------------------
# deliverables on disk
# --------------------------------------------------------------------------
glb = os.path.join(ASSET_DIR, MAP_ID + ".glb")
cjson = os.path.join(ROOT, "track_centerline.json")
route_json = os.path.join(ASSET_DIR, MAP_ID + ".route.json")
check("glb_exported", os.path.isfile(glb) and os.path.getsize(glb) > 1_000_000,
      dict(path=glb, size_mb=round(os.path.getsize(glb) / 1e6, 2) if os.path.isfile(glb) else None))
check("centerline_json_exported", os.path.isfile(cjson),
      dict(path=cjson, size_kb=round(os.path.getsize(cjson) / 1e3, 1) if os.path.isfile(cjson) else None))

# The game reads the route in Godot axes (x, y up, z = -Blender y).  A wrong axis does not
# raise an error in the game — the car just spawns underground or the minimap draws a
# mirrored track — so the conversion is checked against the centreline here.
if os.path.isfile(route_json):
    with open(route_json) as f:
        rt = json.load(f)
    GP = np.array(rt["centerline"], dtype=np.float64)
    want = np.stack([C[:, 0], C[:, 2], -C[:, 1]], axis=1)
    dev = float(np.abs(GP - want).max()) if len(GP) == len(want) else 1e9
    st = rt["start"]
    s_dev = float(np.linalg.norm(np.array([st["x"], st["y"], st["z"]]) - want[int(cl.get("start_index", 0))]))
    cp_idx = []
    if os.path.isfile(cjson):
        with open(cjson) as f:
            cp_idx = json.load(f).get("checkpoint_indices", [])
    cp_dev = 1e9
    if len(cp_idx) == len(rt["checkpoints"]) and len(cp_idx) > 0:
        cp_dev = max(float(np.linalg.norm(
            np.array([c["x"], c["y"], c["z"]]) - want[int(j)])) for j, c in zip(cp_idx, rt["checkpoints"]))
    # optional spawn slot (grid position behind the start line): must sit on the centreline
    # polyline, point the same way as the tangent, and be behind the line by a sane distance
    spw = rt.get("spawn")
    spawn_dev = 0.0
    spawn_back = 0.0
    spawn_yaw_ok = True
    if spw:
        p = np.array([spw["x"], spw["y"], spw["z"]], dtype=np.float64)
        ab = np.roll(want, -1, axis=0) - want
        ap = p[None, :] - want
        t = np.clip((ap * ab).sum(1) / np.maximum((ab ** 2).sum(1), 1e-12), 0.0, 1.0)
        closest = want + t[:, None] * ab
        dist = np.linalg.norm(closest - p, axis=1)
        j = int(np.argmin(dist))
        spawn_dev = float(dist[j])
        spawn_back = (float(st["s"]) - float(spw.get("s", 0.0))) % float(rt["length_m"])
        seg_t = ab[j] / max(float(np.linalg.norm(ab[j])), 1e-9)
        fwd = np.array([float(spw.get("tx", 0.0)), 0.0, float(spw.get("tz", 1.0))])
        spawn_yaw_ok = bool(np.linalg.norm(fwd) > 0.0
                            and float(np.dot(fwd / np.linalg.norm(fwd), seg_t)) > 0.99)
        spawn_ok = spawn_dev < 0.05 and 0.0 < spawn_back < 200.0 and spawn_yaw_ok
    else:
        spawn_ok = True
    check("route_json_in_godot_axes",
          dev < 0.02 and s_dev < 0.05 and cp_dev < 0.05 and "s" in st and
          len(rt["checkpoints"]) == CHECKPOINT_COUNT == len(cp_idx) and rt["closed"] and
          abs(rt["length_m"] - length) < 2.0 and abs(rt["road_width_m"] - 12.0) < 0.01 and spawn_ok and
          (not spw or abs(spawn_back - 8.0) < 0.25),
          dict(points=len(GP), axis_error_m=round(dev, 4), start_error_m=round(s_dev, 4),
               checkpoint_error_m=round(cp_dev, 4), checkpoints=len(rt["checkpoints"]),
               centerline_checkpoints=len(cp_idx), length_m=rt["length_m"],
               has_spawn=bool(spw), spawn_error_m=round(spawn_dev, 4),
               spawn_back_m=round(spawn_back, 2), spawn_yaw_ok=spawn_yaw_ok))
else:
    check("route_json_in_godot_axes", False, dict(path=route_json, exists=False))

# --------------------------------------------------------------------------
# budget
# --------------------------------------------------------------------------
meshes = [o for o in bpy.data.objects if o.type == "MESH" and not o.name.startswith("COL_")]
uniq = {}
for o in meshes:
    uniq[o.data.name] = tri_count(o.data)
inst = sum(uniq[o.data.name] for o in meshes)
check("instancing_and_budget", len(uniq) < len(meshes) and inst < 5_000_000,
      dict(mesh_objects=len(meshes), unique_meshes=len(uniq), unique_tris=int(sum(uniq.values())),
           instanced_tris=int(inst),
           collision_tris=sum(tri_count(o.data) for o in bpy.data.objects if o.name.startswith("COL_"))))

V.finish(os.path.join(ROOT, "verify_report.json"))
