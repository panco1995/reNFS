"""Acceptance checks on the delivered alpine map.

    blender -b source/maps/alpine/alpine.blend --python source/maps/alpine/scripts/verify.py

Reads only the delivered files (no rebuild) and writes verify_report.json next to them.
Every check is derived from the confirmed brief: Zandvoort route traced from the
reference image, mountain-road facilities (guardrails + gantries + signage, no pit / grid /
tyre walls), elevation profile with several different grades, alpine terrain + conifers.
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
MAP_ID = "alpine"
ASSET_DIR = os.path.join(REPO, "assets", "maps", MAP_ID)
ROAD_HALF = 6.0
TARGET_LENGTH = 4400.0
CHECKPOINT_COUNT = 12
GATE_OBJECTS = 13  # start/finish + CHECKPOINT_COUNT checkpoint banners / gantries

_LIB = os.path.abspath(os.path.join(HERE, "..", "..", "lib"))
if _LIB not in sys.path:
    sys.path.insert(0, _LIB)
from verify_kit import CheckRunner, world_verts, tri_count, nearest, check_start_lights  # noqa: E402
from palette import NAME_PREFIXES as MATERIAL_PREFIXES  # noqa: E402
from math_kit import runs, smooth_periodic  # noqa: E402

V = CheckRunner()
check = V.check


# --------------------------------------------------------------------------
# centreline: a cyclic curve of ~4.4 km that matches the traced reference route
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
# horizontal (map-plane) length: what route.json publishes as length_m / s
hlen = float(np.linalg.norm(np.roll(C[:, :2], -1, axis=0) - C[:, :2], axis=1).sum())
check("track_length_about_4_4km", abs(length - TARGET_LENGTH) < 15.0,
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
           trace_points=len(P), corners_in_trace=len(route.get("corners", []))))

t = np.roll(C, -1, axis=0) - np.roll(C, 1, axis=0)
t /= np.linalg.norm(t, axis=1)[:, None]
N = np.stack([-t[:, 1], t[:, 0]], axis=1)          # left normal (xy)
area = 0.5 * float(np.sum(C[:, 0] * np.roll(C[:, 1], -1) - np.roll(C[:, 0], -1) * C[:, 1]))
check("driving_direction_clockwise", area < 0.0, dict(signed_area_m2=round(area, 1)))

# --------------------------------------------------------------------------
# elevation profile: mountain road with several different grades, closed loop
# --------------------------------------------------------------------------
dz = np.roll(C[:, 2], -1) - C[:, 2]
grade = dz / seg                                          # dz/ds per sample
gmax = float(grade.max())
gmin = float(grade.min())
frac_steep = float((np.abs(grade) > 0.05).mean())
# count climbs / descents: contiguous runs of smoothed grade above / below 1.5 %
gs = smooth_periodic(grade, 8)
up_runs = runs(gs > 0.015, closed=True)
dn_runs = runs(gs < -0.015, closed=True)
climb_rise = [float(dz[r].sum()) for r in up_runs]
descent_drop = [-float(dz[r].sum()) for r in dn_runs]
climbs, descents = len(up_runs), len(dn_runs)
climb_max = max(climb_rise) if climb_rise else 0.0
zmin, zmax = float(C[:, 2].min()), float(C[:, 2].max())
check("elevation_profile_varied_grades",
      0.055 <= gmax <= 0.105 and -0.105 <= gmin <= -0.055 and frac_steep >= 0.22
      and climbs >= 2 and descents >= 2 and climb_max >= 30.0 and (zmax - zmin) >= 50.0,
      dict(z_min=round(zmin, 2), z_max=round(zmax, 2), relief_m=round(zmax - zmin, 2),
           grade_max_pct=round(gmax * 100.0, 2), grade_min_pct=round(gmin * 100.0, 2),
           steep_gt5pct=round(frac_steep, 3), climbs=climbs, descents=descents,
           climb_rise_m=[round(v, 1) for v in climb_rise],
           descent_drop_m=[round(v, 1) for v in descent_drop]))
check("road_above_sea_level", zmin > 20.0, dict(road_z_min=round(zmin, 2), road_z_max=round(zmax, 2)))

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
# road surface: planar cross-sections, no steps, banking, grade follows the profile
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
check("road_cross_section_planar", float(res[ok_rows].max()) < 0.01,
      dict(max_residual_m=round(float(res[ok_rows].max()), 5), rows=int(ok_rows.sum())))
# row height vs. the centreline profile: the road surface follows the designed grade
row_z = a_row[ok_rows]
cs_z = C[ok_rows, 2]
z_dev = float(np.abs(row_z - cs_z).max())
grade_row = np.abs(np.diff(row_z)) / seg[ok_rows][:-1]
check("road_follows_elevation_profile", z_dev < 0.30 and float(grade_row.max()) < 0.12,
      dict(max_row_z_deviation_m=round(z_dev, 4), max_row_grade_pct=round(float(grade_row.max()) * 100.0, 2),
           rows_checked=int(ok_rows.sum())))
check("corner_banking_2_to_4_deg", 2.0 <= float(bank.max()) <= 4.5,
      dict(max_bank_deg=round(float(bank.max()), 3), rows_bank_ge_2deg=int((bank >= 2.0).sum()),
           rows_total=int(bank.size)))

# --------------------------------------------------------------------------
# kerbs / barriers (mountain set: continuous guardrails, no pit / tyre walls / deck) / signage
# --------------------------------------------------------------------------
kerbs = bpy.data.objects.get("Track_Kerbs")
km = [m.name for m in kerbs.data.materials] if kerbs else []
check("kerbs_red_and_white", kerbs is not None and set(km) == {"Kerb_Red", "Kerb_White"},
      dict(tris=tri_count(kerbs.data) if kerbs else 0, materials=km))
bars = sorted(o.name for o in bpy.data.collections["Barriers"].all_objects)
check("mountain_barriers_guardrail_only",
      bars == ["Barrier_Guardrail", "Barrier_Guardrail_Posts", "COL_Barrier"]
      and bpy.data.objects.get("Barrier_TireWall") is None
      and bpy.data.objects.get("Barrier_PitWall") is None
      and bpy.data.objects.get("Track_Deck_Rails") is None
      and bpy.data.objects.get("Pit_Building") is None,
      dict(objects=bars))
rail = bpy.data.objects.get("Barrier_Guardrail")
rail_ok = False
rail_detail = dict(present=rail is not None)
if rail is not None:
    GV = world_verts(rail)
    gi = nearest(GV, C)
    glat = ((GV[:, :2] - C[gi, :2]) * N[gi]).sum(1)
    # both sides carry a rail at (almost) every sample: count samples with vertices on each side
    side_l = np.zeros(len(C), dtype=bool)
    side_r = np.zeros(len(C), dtype=bool)
    side_l[gi[glat > 0]] = True
    side_r[gi[glat < 0]] = True
    cov_l = float(side_l.mean())
    cov_r = float(side_r.mean())
    near_rail = (np.abs(glat) > 7.0) & (np.abs(glat) < 10.0)
    rail_ok = cov_l > 0.98 and cov_r > 0.98 and float(near_rail.mean()) > 0.98
    rail_detail = dict(samples=int(len(C)), left_coverage=round(cov_l, 4), right_coverage=round(cov_r, 4),
                       lat_abs_min=round(float(np.abs(glat).min()), 2), lat_abs_max=round(float(np.abs(glat).max()), 2),
                       in_rail_band=round(float(near_rail.mean()), 4))
check("guardrails_both_sides_full_lap", rail_ok, rail_detail)
# seam closure: on this loop the road / guardrail masks cover every sample, so the
# swept ribbon has to have a face row joining the last sample back to sample 0 (= the
# start line).  An open sweep over arange(n) drops that row: a one-sample gap you can
# see through to the terrain at the start line (the collision sheet stays closed, so
# the car still drives over it).
def _seam_closed(ob):
    vi = nearest(world_verts(ob), C)
    last = len(C) - 1
    for p in ob.data.polygons:
        s = {int(vi[v]) for v in p.vertices}
        if last in s and 0 in s:
            return True
    return False


seam = dict(road=_seam_closed(road), guardrail=rail is not None and _seam_closed(rail))
check("loop_meshes_join_at_seam", all(seam.values()), seam)
posts = bpy.data.objects.get("Barrier_Guardrail_Posts")
check("guardrail_posts", posts is not None and tri_count(posts.data) >= 2000,
      dict(tris=tri_count(posts.data) if posts else 0))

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
    """Checker face coverage: front quads tile the banner edge to edge with two chequer
    colours, back face gridded too (cloth wind shader bends both sides together)."""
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
    w = float(fv[..., 1].max() - fv[..., 1].min())
    h = float(fv[..., 2].max() - fv[..., 2].min())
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
           checkpoint_materials=banner_mats(cp_banner), start_cover=sc, checkpoint_cover=cc))
_start_ok, _start_detail = check_start_lights(bpy.data.objects, near_xy=C[0][:2])
check("start_gantry_countdown_lights", _start_ok, _start_detail)

# start/finish band on the route start sample; no grid slots / markings on a mountain trail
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
grid_objs = [o.name for o in bpy.data.objects
             if o.name == "Track_Markings" or o.name.startswith("Track_SlotNum_")]
check("no_grid_slots_on_trail", not grid_objs, dict(grid_objects=grid_objs))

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
# terrain: alpine grass / rock / snow layers with the masks vertex colour
# --------------------------------------------------------------------------
ter = bpy.data.objects.get("Terrain_Alpine_Range")
tm = [m.name for m in ter.data.materials] if ter else []
masks_ok = False
ter_detail = dict(present=ter is not None, materials=tm, tris=tri_count(ter.data) if ter else 0)
if ter is not None and tm == ["Terrain_Grass", "Terrain_Rock", "Terrain_Snow"]:
    mi = np.zeros(len(ter.data.polygons), dtype=np.int32)
    ter.data.polygons.foreach_get("material_index", mi)
    cnt = [int((mi == k).sum()) for k in range(3)]
    ca = ter.data.color_attributes.get("masks")
    if ca is not None:
        col = np.zeros(len(ter.data.vertices) * 4, dtype=np.float32)
        ca.data.foreach_get("color", col)
        col = col.reshape(-1, 4)
        ter_detail.update(mask_attr=True,
                          rock_max=round(float(col[:, 0].max()), 3), veg_max=round(float(col[:, 1].max()), 3),
                          snow_max=round(float(col[:, 2].max()), 3), alpha_min=round(float(col[:, 3].min()), 3),
                          mask_means=[round(float(col[:, k].mean()), 3) for k in range(3)])
        masks_ok = (col[:, 3].min() > 0.99 and col[:, 0].max() > 0.7 and col[:, 1].max() > 0.7
                    and col[:, 2].max() > 0.7)
    ter_detail["face_counts"] = cnt
    zv = np.empty(len(ter.data.vertices) * 3, dtype=np.float32)
    ter.data.vertices.foreach_get("co", zv)
    tv = zv.reshape(-1, 3).astype(np.float64)
    ter_detail["z_min"] = round(float(tv[:, 2].min()), 2)
    ter_detail["z_max"] = round(float(tv[:, 2].max()), 2)
    ter_detail["extent_x"] = [round(float(tv[:, 0].min()), 0), round(float(tv[:, 0].max()), 0)]
    ter_detail["extent_y"] = [round(float(tv[:, 1].min()), 0), round(float(tv[:, 1].max()), 0)]
    faces_ok = all(c > 0 for c in cnt) and cnt[0] > cnt[1] > 0 and cnt[2] < cnt[1]
else:
    faces_ok = False
check("alpine_terrain_three_layers", masks_ok and faces_ok and ter_detail.get("z_min", -1) > 20.0
      and ter_detail.get("z_max", 0) > 260.0,
      ter_detail)

# --------------------------------------------------------------------------
# tunnels: two rock tunnels the route drives through (liner / portals / lamps /
# rock cap + headwalls), clear of the gantries and with the collision corridor cut
# --------------------------------------------------------------------------
TUNNEL_OBJECTS = ("Tunnel_Liner", "Tunnel_Portals", "Tunnel_Lamps", "Tunnel_Cap", "Tunnel_Headwalls")
tun = {n: bpy.data.objects.get(n) for n in TUNNEL_OBJECTS}
tun_mats = {n: sorted(m.name for m in o.data.materials) if o is not None else None for n, o in tun.items()}
tun_cols = {n: [c.name for c in o.users_collection] if o is not None else None for n, o in tun.items()}
check("alpine_tunnel_structures",
      all(o is not None and o.type == "MESH" for o in tun.values())
      and tun_mats["Tunnel_Liner"] == ["Tunnel_Concrete"]
      and tun_mats["Tunnel_Lamps"] == ["Tunnel_Lamp"]
      and tun_mats["Tunnel_Cap"] == ["Terrain_Rock"]
      and tun_mats["Tunnel_Headwalls"] == ["Terrain_Rock"]
      and set(tun_mats["Tunnel_Portals"] or []) == {"Tunnel_Concrete", "Tunnel_Concrete_Dark", "Tunnel_Portal"}
      and all(c == ["Props"] for c in tun_cols.values()),
      dict(materials=tun_mats, collections=tun_cols))

cum = np.concatenate([[0.0], np.cumsum(seg)])   # arc length at each centreline sample
tun_ok = False
tun_detail = dict(present=tun["Tunnel_Liner"] is not None)
if tun["Tunnel_Liner"] is not None and tun["Tunnel_Lamps"] is not None:
    LV = world_verts(tun["Tunnel_Liner"])
    li = nearest(LV, C)
    llat = ((LV[:, :2] - C[li, :2]) * N[li]).sum(1)
    lz = LV[:, 2] - C[li, 2]
    covered = np.unique(li)
    gaps = np.where(np.diff(covered) > 1)[0]
    runs_s = []
    st = covered[0]
    for g in gaps:
        runs_s.append((float(cum[st]), float(cum[covered[g]])))
        st = covered[g + 1]
    runs_s.append((float(cum[st]), float(cum[covered[-1]])))
    runs_s = [r for r in runs_s if r[1] - r[0] > 20.0]
    lv = world_verts(tun["Tunnel_Lamps"])
    lp = nearest(lv, C)
    lplat = np.abs(((lv[:, :2] - C[lp, :2]) * N[lp]).sum(1))
    lpz = lv[:, 2] - C[lp, 2]
    tun_detail.update(
        spans=[[round(a, 1), round(b, 1)] for a, b in runs_s],
        wall_half=round(float(np.abs(llat).max()), 2), roof_clear=round(float(lz.max()), 2),
        floor_depth=round(float(lz.min()), 2),
        lamp_verts=len(lv), lamp_lat=[round(float(lplat.min()), 2), round(float(lplat.max()), 2)],
        lamp_z=[round(float(lpz.min()), 2), round(float(lpz.max()), 2)],
    )
    spans = runs_s
    tun_ok = (len(spans) == 2
              and all(b - a >= 130.0 for a, b in spans)
              and abs(np.abs(llat).max() - 9.6) < 0.15
              and abs(lz.max() - 7.9) < 0.15
              and lz.min() < -0.5
              and len(lv) >= 100 and lplat.max() < 5.0 and lpz.min() > 6.0)
else:
    spans = []
check("tunnel_geometry_and_lamps", tun_ok, tun_detail)

gate_s = []
for g in gantries:
    o = bpy.data.objects.get(g)
    if o is None:
        continue
    bb = np.array([list(o.matrix_world @ __import__("mathutils").Vector(c)) for c in o.bound_box])
    j = int(np.argmin(((C[:, :2] - bb.mean(axis=0)[:2]) ** 2).sum(1)))
    gate_s.append(float(cum[j]))
clear = all(abs(gs - (a + b) * 0.5) > (b - a) * 0.5 + 15.0 for gs in gate_s for a, b in spans)
check("tunnel_spans_clear_of_gates",
      bool(spans) and len(gate_s) == GATE_OBJECTS and clear
      and all(b <= float(cum[-1]) for _, b in spans)
      and all(spans[i][1] < spans[i + 1][0] for i in range(len(spans) - 1)),
      dict(spans=[[round(a, 1), round(b, 1)] for a, b in spans],
           gate_s=[round(x, 1) for x in sorted(gate_s)],
           min_gate_gap_m=round(min((min(abs(gs - a), abs(gs - b)) for gs in gate_s for a, b in spans)), 1) if spans else None))

col_ob = bpy.data.objects.get("COL_Terrain")
col_clear = False
col_detail = dict(present=col_ob is not None)
if col_ob is not None and spans:
    CW = world_verts(col_ob)
    cme = col_ob.data
    cnv = np.zeros(len(cme.polygons), dtype=np.int64)
    cme.polygons.foreach_get("loop_total", cnv)
    cloops = np.empty(len(cme.loops), dtype=np.int64)
    cme.loops.foreach_get("vertex_index", cloops)
    cstarts = np.zeros(len(cme.polygons), dtype=np.int64)
    cstarts[1:] = np.cumsum(cnv)[:-1]
    cc = np.array([CW[cloops[cstarts[p]:cstarts[p] + cnv[p]]].mean(axis=0) for p in range(len(cme.polygons))])
    cidx = nearest(cc, C)
    clat = ((cc[:, :2] - C[cidx, :2]) * N[cidx]).sum(1)
    cdz = cc[:, 2] - C[cidx, 2]
    cs = cum[cidx]
    bad_quads = 0
    for a, b in spans:
        m = (cs > a - 8.0) & (cs < b + 8.0) & (np.abs(clat) < 10.0) & (cdz > 2.5)
        bad_quads += int(m.sum())
    col_detail.update(corridor_quads_above_road=bad_quads, col_quads=int(len(cc)))
    col_clear = bad_quads == 0
check("tunnel_collision_corridor_clear", col_clear, col_detail)

lamp_mat = bpy.data.materials.get("Tunnel_Lamp")
lamp_em = None
if lamp_mat is not None and lamp_mat.use_nodes:
    pr = next((n for n in lamp_mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
    if pr is not None:
        lamp_em = float(pr.inputs["Emission Strength"].default_value)
check("tunnel_lamps_emissive", lamp_em is not None and lamp_em >= 2.0, dict(emission_strength=lamp_em))

# --------------------------------------------------------------------------
# scenery: snow poles / chalets / pasture fences / hay bales / log stacks / signposts
# --------------------------------------------------------------------------
scenery_groups = {
    "Pole_Snow_": dict(min_n=200, min_lat=8.0, no_tunnel=True),
    "Chalet_": dict(min_n=5, min_lat=18.0, no_tunnel=True),
    "Fence_": dict(min_n=40, min_lat=12.0, no_tunnel=True),
    "Hay_": dict(min_n=10, min_lat=12.0, no_tunnel=True),
    "Logs_": dict(min_n=4, min_lat=12.0, no_tunnel=True),
    "TrailSign_": dict(min_n=3, min_lat=7.5, no_tunnel=True),
}
sc_detail = {}
sc_ok = True
for pref, rule in scenery_groups.items():
    objs = [o for o in bpy.data.objects if o.name.startswith(pref) and o.type == "MESH"]
    n = len(objs)
    min_lat = 1e9
    sides = set()
    clash = 0
    cols = set()
    for o in objs:
        cols.update(c.name for c in o.users_collection)
        W = world_verts(o)
        oi = nearest(W, C)
        la = ((W[:, :2] - C[oi, :2]) * N[oi]).sum(1)
        min_lat = min(min_lat, float(np.abs(la).min()))
        sides.add("L" if float(la.mean()) > 0.0 else "R")
        ss = cum[oi]
        inside = np.zeros(len(W), dtype=bool)
        for a, b in spans:
            inside |= (ss > a - 2.0) & (ss < b + 2.0)
        if inside.mean() > 0.5:
            clash += 1
    sc_detail[pref.rstrip("_")] = dict(n=n, min_lat=round(min_lat, 2) if n else None,
                                       sides=sorted(sides), tunnel_clash=clash, collections=sorted(cols))
    sc_ok = sc_ok and n >= rule["min_n"] and min_lat >= rule["min_lat"] and clash == 0 \
        and cols == {"Props"}
sc_ok = sc_ok and len(sc_detail["Pole_Snow"]["sides"]) == 2
check("alpine_scenery_props", sc_ok, sc_detail)

# --------------------------------------------------------------------------
# vegetation: conifers / broadleaf / shrubs / grass, wind weights, clear of the road
# --------------------------------------------------------------------------
veg = bpy.data.collections["Vegetation"]
veg_objs = [o for o in veg.all_objects if o.type == "MESH"]
pines = [o for o in veg_objs if o.name.startswith("Pine_")]
trees = [o for o in veg_objs if o.name.startswith("Tree_")]
shrubs = [o for o in veg_objs if o.name.startswith("Shrub_")]
grass = [o for o in veg_objs if o.name.startswith("Grass_")]
src_meshes = {o.data.name for o in veg_objs}
wind = {o.data.name for o in veg_objs if "Wind" in o.data.color_attributes}
pines_tm = {m.name for o in pines for m in o.data.materials} if pines else set()
check("alpine_flora_species",
      len(pines) >= 300 and len(trees) >= 40 and len(shrubs) >= 200 and len(grass) >= 400
      and pines_tm == {"Pine_Trunk", "Pine_Needle"},
      dict(pines=len(pines), trees=len(trees), shrubs=len(shrubs), grass=len(grass),
           pine_materials=sorted(pines_tm), source_meshes=sorted(src_meshes)))
check("wind_weights_are_vertex_colours", wind == src_meshes and bool(wind),
      dict(meshes_with_wind_attribute=len(wind), of=len(src_meshes), sample=sorted(wind)[:3]))

viol = 0
min_lat = 1e9
worst = None
for o in veg_objs + [x for x in bpy.data.objects if x.name.startswith("Rock_") and x.type == "MESH"]:
    W = world_verts(o)
    oi = int(np.argmin(((C[:, :2] - np.array(o.matrix_world.translation[:2])) ** 2).sum(1)))
    lo, hi = max(0, oi - 60), min(len(C), oi + 61)
    j = lo + np.argmin(((W[:, None, :2] - C[None, lo:hi, :2]) ** 2).sum(-1), axis=1)
    la = ((W[:, :2] - C[j, :2]) * N[j]).sum(1)
    inside = np.abs(la) < ROAD_HALF + 1.5
    if inside.any():
        viol += int(inside.sum())
        worst = o.name
    min_lat = min(min_lat, float(np.abs(la).min()))
check("vegetation_and_rocks_clear_of_driving_line", viol == 0,
      dict(vertices_inside_road_corridor=viol, min_lateral_m=round(min_lat, 2), worst=worst,
           limit_lat_m=ROAD_HALF + 1.5))

# --------------------------------------------------------------------------
# props: granite boulders
# --------------------------------------------------------------------------
rocks = [o for o in bpy.data.objects if o.name.startswith("Rock_") and o.type == "MESH"]
rock_mats = {m.name for o in rocks for m in o.data.materials} if rocks else set()
check("granite_boulders", len(rocks) >= 80 and rock_mats == {"Rock_Granite"},
      dict(rocks=len(rocks), materials=sorted(rock_mats),
           tris=sum(tri_count(o.data) for o in rocks)))

# nothing from the atoll-only set may sneak in
atoll_only = [o.name for o in bpy.data.objects
              if o.name.startswith(("Coral_", "Fish_", "Shell_", "Villa_", "Palm_", "Banana_",
                                    "Pandanus_", "Beach_", "Boat_", "Kayak_", "Boardwalk", "Pit_"))]
water_objs = [o.name for o in bpy.data.objects if o.name.startswith("Water_")]
water_mats = [m.name for m in bpy.data.materials if m.name.startswith("Water_")]
check("no_sea_or_beach_props", not atoll_only and not water_objs and not water_mats,
      dict(atoll_objects=atoll_only[:6], water_objects=water_objs, water_materials=water_mats))

# --------------------------------------------------------------------------
# deliverables on disk
# --------------------------------------------------------------------------
glb = os.path.join(ASSET_DIR, MAP_ID + ".glb")
cjson = os.path.join(ROOT, "track_centerline.json")
route_json = os.path.join(ASSET_DIR, MAP_ID + ".route.json")
check("glb_exported", os.path.isfile(glb) and os.path.getsize(glb) > 500_000,
      dict(path=glb, size_mb=round(os.path.getsize(glb) / 1e6, 2) if os.path.isfile(glb) else None))
check("centerline_json_exported", os.path.isfile(cjson),
      dict(path=cjson, size_kb=round(os.path.getsize(cjson) / 1e3, 1) if os.path.isfile(cjson) else None))

if os.path.isfile(route_json):
    with open(route_json) as f:
        rt = json.load(f)
    GP = np.array(rt["centerline"], dtype=np.float64)
    want = np.stack([C[:, 0], C[:, 2], -C[:, 1]], axis=1)
    dev = float(np.abs(GP - want).max()) if len(GP) == len(want) else 1e9
    st = rt["start"]
    s_dev = float(np.linalg.norm(np.array([st["x"], st["y"], st["z"]]) - want[0]))
    cp_idx = []
    if os.path.isfile(cjson):
        with open(cjson) as f:
            cp_idx = json.load(f).get("checkpoint_indices", [])
    cp_dev = 1e9
    if len(cp_idx) == len(rt["checkpoints"]) and len(cp_idx) > 0:
        cp_dev = max(float(np.linalg.norm(
            np.array([c["x"], c["y"], c["z"]]) - want[int(j)])) for j, c in zip(cp_idx, rt["checkpoints"]))
    spw = rt.get("spawn")
    spawn_dev = 0.0
    spawn_back = 0.0
    spawn_yaw_ok = True
    spawn_ok = True
    if spw:
        p = np.array([spw["x"], spw["y"], spw["z"]], dtype=np.float64)
        ab = np.roll(want, -1, axis=0) - want
        ap = p[None, :] - want
        tt = np.clip((ap * ab).sum(1) / np.maximum((ab ** 2).sum(1), 1e-12), 0.0, 1.0)
        closest = want + tt[:, None] * ab
        dist = np.linalg.norm(closest - p, axis=1)
        j = int(np.argmin(dist))
        spawn_dev = float(dist[j])
        spawn_back = (float(st["s"]) - float(spw.get("s", 0.0))) % float(rt["length_m"])
        seg_t = ab[j] / max(float(np.linalg.norm(ab[j])), 1e-9)
        fwd = np.array([float(spw.get("tx", 0.0)), 0.0, float(spw.get("tz", 1.0))])
        spawn_yaw_ok = bool(np.linalg.norm(fwd) > 0.0
                            and float(np.dot(fwd / np.linalg.norm(fwd), seg_t)) > 0.99)
        spawn_ok = spawn_dev < 0.05 and 0.0 < spawn_back < 200.0 and spawn_yaw_ok
    check("route_json_in_godot_axes",
          dev < 0.02 and s_dev < 0.05 and cp_dev < 0.05 and "s" in st and
          len(rt["checkpoints"]) == CHECKPOINT_COUNT == len(cp_idx) and rt["closed"] and
          abs(rt["length_m"] - hlen) < 2.0 and abs(rt["road_width_m"] - 12.0) < 0.01 and spawn_ok and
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
