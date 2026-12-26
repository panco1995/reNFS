"""Acceptance checks on the delivered cliff map.

    blender -b source/maps/cliff/cliff.blend --python source/maps/cliff/scripts/verify.py

Reads only the delivered files (no rebuild) and writes verify_report.json next to them.
Every check is derived from the confirmed brief: an **open** (point-to-point) switchback
coastal cliff stage, ~4.8 km, sea on the cliff side; mountain-road facilities (guardrail
on the mountain side, stone parapet on the sea side, gantries, signage, no pit / grid /
tyre walls), several different grades, coastal terrain (grass / rock / dry grass), open
ocean, coastline props (lighthouse, cottages, sea stacks, convex mirrors, delineators,
lookout).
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
MAP_ID = "cliff"
ASSET_DIR = os.path.join(REPO, "assets", "maps", MAP_ID)
ROAD_HALF = 6.0
TARGET_LENGTH = 4834.0
CHECKPOINT_COUNT = 12
GATE_OBJECTS = 14  # start/finish + CHECKPOINT_COUNT checkpoints + FINISH banner / gantry

_LIB = os.path.abspath(os.path.join(HERE, "..", "..", "lib"))
for p in (HERE, _LIB):
    if p not in sys.path:
        sys.path.insert(0, p)
from verify_kit import CheckRunner, world_verts, tri_count, nearest, check_start_lights  # noqa: E402
from palette import NAME_PREFIXES as MATERIAL_PREFIXES  # noqa: E402
from math_kit import runs, smooth_open  # noqa: E402
import layout as L  # noqa: E402

V = CheckRunner()
check = V.check


# --------------------------------------------------------------------------
# centreline: an OPEN curve of ~4.8 km (start and finish apart)
# --------------------------------------------------------------------------
cl = bpy.data.objects.get("Track_Centerline")
check("centerline_is_open_curve",
      cl is not None and cl.type == "CURVE" and not cl.data.splines[0].use_cyclic_u,
      dict(type=cl.type if cl else None, cyclic=bool(cl.data.splines[0].use_cyclic_u) if cl else None,
           points=len(cl.data.splines[0].points) if cl else 0))
pts = np.empty(len(cl.data.splines[0].points) * 4, dtype=np.float32)
cl.data.splines[0].points.foreach_get("co", pts)
C = pts.reshape(-1, 4)[:, :3].astype(np.float64)
seg = np.linalg.norm(C[1:] - C[:-1], axis=1)
length = float(seg.sum())
# horizontal (map-plane) length: what route.json publishes as length_m / s
hlen = float(np.linalg.norm(C[1:, :2] - C[:-1, :2], axis=1).sum())
check("track_length_about_4_8km", abs(length - TARGET_LENGTH) < 20.0,
      dict(length_m=round(length, 2), samples=len(C), target_m=TARGET_LENGTH))
check("road_width_12m", abs(float(cl.get("road_width_m", 0.0)) - 12.0) < 0.01, dict(road_width_m=cl.get("road_width_m")))
ends_gap = float(np.linalg.norm(C[-1, :2] - C[0, :2]))
check("route_ends_are_far_apart", ends_gap > 400.0,
      dict(start=[round(float(v), 1) for v in C[0]], finish=[round(float(v), 1) for v in C[-1]],
           gap_m=round(ends_gap, 1)))

t = np.empty_like(C)
t[1:-1] = C[2:] - C[:-2]
t[0] = C[1] - C[0]
t[-1] = C[-1] - C[-2]
t /= np.linalg.norm(t, axis=1)[:, None]
N = np.stack([-t[:, 1], t[:, 0]], axis=1)          # left normal (xy)
cum = np.concatenate([[0.0], np.cumsum(seg)])
cum_l = np.concatenate([[0.0], np.cumsum(np.linalg.norm(C[1:, :2] - C[:-1, :2], axis=1))])

## sea side per sample: +1 where the sea lies to the driver's left
dv_dl = N[:, 1] - L.shore_slope(C[:, 0]) * N[:, 0]
sea_side = np.where(dv_dl < 0.0, 1.0, -1.0)

# --------------------------------------------------------------------------
# elevation profile: climbs and descents with several different grades (open route)
# --------------------------------------------------------------------------
dz = C[1:, 2] - C[:-1, 2]
grade = dz / seg                                  # dz/ds per segment (len = n - 1)
gmax = float(grade.max())
gmin = float(grade.min())
frac_steep = float((np.abs(grade) > 0.05).mean())
gs = smooth_open(np.concatenate([grade, grade[-1:]]), 8)[:-1]
up_runs = runs(gs > 0.015, closed=False)
dn_runs = runs(gs < -0.015, closed=False)
climb_rise = [float(dz[r[r < len(dz)]].sum()) for r in up_runs]
descent_drop = [-float(dz[r[r < len(dz)]].sum()) for r in dn_runs]
climbs, descents = len(up_runs), len(dn_runs)
climb_max = max(climb_rise) if climb_rise else 0.0
zmin, zmax = float(C[:, 2].min()), float(C[:, 2].max())
check("elevation_profile_varied_grades",
      0.055 <= gmax <= 0.105 and -0.115 <= gmin <= -0.055 and frac_steep >= 0.22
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
# a cross-section row = the surface strip of ONE station: |lat| inside the flat road and
# |along-track offset| below a quarter of the sample spacing (sharp hairpins otherwise
# pull the neighbouring row's outer edge into this row's nearest-sample bucket)
alon = ((RV[:, :2] - C[idx, :2]) * t[idx, :2]).sum(1)
surf = (np.abs(lat) <= 5.80) & (np.abs(alon) <= 0.5)   # flat strip (the +-6.0 skirt drops away)
a_row = np.full(len(C), np.nan)
b_row = np.full(len(C), np.nan)
res = np.zeros(len(C))
for i in np.unique(idx[surf]):
    m = surf & (idx == i)
    if m.sum() < 3:
        continue
    A = np.stack([np.ones(m.sum()), lat[m]], axis=1)
    sol, *_ = np.linalg.lstsq(A, RV[m, 2], rcond=None)
    a_row[i], b_row[i] = sol
    res[i] = np.abs(A @ sol - RV[m, 2]).max()
ok_rows = ~np.isnan(a_row)
bank = np.degrees(np.arctan(np.abs(b_row[ok_rows])))
check("road_cross_section_planar", float(res[ok_rows].max()) < 0.01,
      dict(max_residual_m=round(float(res[ok_rows].max()), 5), rows=int(ok_rows.sum())))
row_z = a_row[ok_rows]
cs_z = C[ok_rows, 2]
z_dev = float(np.abs(row_z - cs_z).max())
idx_ok = np.flatnonzero(ok_rows)
seg_ok = np.linalg.norm(C[idx_ok[1:]] - C[idx_ok[:-1]], axis=1)
grade_row = np.abs(np.diff(row_z)) / np.maximum(seg_ok, 1e-6)
check("road_follows_elevation_profile", z_dev < 0.30 and float(grade_row.max()) < 0.12,
      dict(max_row_z_deviation_m=round(z_dev, 4), max_row_grade_pct=round(float(grade_row.max()) * 100.0, 2),
           rows_checked=int(ok_rows.sum())))
check("corner_banking_2_to_4_deg", 2.0 <= float(bank.max()) <= 4.5,
      dict(max_bank_deg=round(float(bank.max()), 3), rows_bank_ge_2deg=int((bank >= 2.0).sum()),
           rows_total=int(bank.size)))

# --------------------------------------------------------------------------
# kerbs / barriers (coastal set: guardrail mountain side, stone parapet sea side) / signage
# --------------------------------------------------------------------------
kerbs = bpy.data.objects.get("Track_Kerbs")
km = [m.name for m in kerbs.data.materials] if kerbs else []
check("kerbs_red_and_white", kerbs is not None and set(km) == {"Kerb_Red", "Kerb_White"},
      dict(tris=tri_count(kerbs.data) if kerbs else 0, materials=km))


def side_stats(ob, band_lo, band_hi):
    """Per-side coverage of an object's vertices relative to the centreline."""
    WV = world_verts(ob)
    wi = nearest(WV, C)
    wlat = ((WV[:, :2] - C[wi, :2]) * N[wi]).sum(1)
    sea_cov = np.zeros(len(C), dtype=bool)
    mtn_cov = np.zeros(len(C), dtype=bool)
    on_sea = wlat * sea_side[wi] > 0.0
    on_mtn = ~on_sea
    sea_cov[wi[on_sea]] = True
    mtn_cov[wi[on_mtn]] = True
    abslat = np.abs(wlat)
    in_band = float(((abslat > band_lo) & (abslat < band_hi)).mean())
    return dict(sea_coverage=round(float(sea_cov.mean()), 4), mountain_coverage=round(float(mtn_cov.mean()), 4),
                in_band=round(in_band, 4),
                lat_abs=[round(float(abslat.min()), 2), round(float(abslat.max()), 2)],
                verts=int(len(WV)))


bars = sorted(o.name for o in bpy.data.collections["Barriers"].all_objects)
check("cliff_barriers_set",
      bars == ["Barrier_Guardrail", "Barrier_Guardrail_Posts", "COL_Barrier", "Parapet_Sea", "RetainingWall"]
      and bpy.data.objects.get("Barrier_TireWall") is None
      and bpy.data.objects.get("Barrier_PitWall") is None
      and bpy.data.objects.get("Track_Deck_Rails") is None
      and bpy.data.objects.get("Pit_Building") is None,
      dict(objects=bars))

rail = bpy.data.objects.get("Barrier_Guardrail")
rail_detail = dict(present=rail is not None)
rail_ok = False
if rail is not None:
    rs = side_stats(rail, 7.0, 10.0)
    rail_detail = rs
    rail_ok = (rs["mountain_coverage"] > 0.98 and rs["sea_coverage"] < 0.06 and rs["in_band"] > 0.98)
check("guardrails_mountain_side_only", rail_ok, rail_detail)

posts = bpy.data.objects.get("Barrier_Guardrail_Posts")
check("guardrail_posts", posts is not None and tri_count(posts.data) >= 1500,
      dict(tris=tri_count(posts.data) if posts else 0))

parapet = bpy.data.objects.get("Parapet_Sea")
par_mat = [m.name for m in parapet.data.materials] if parapet else []
par_ok = False
par_detail = dict(present=parapet is not None, materials=par_mat,
                  tris=tri_count(parapet.data) if parapet else 0)
if parapet is not None:
    ps = side_stats(parapet, 7.0, 10.5)
    par_detail.update(ps)
    PW = world_verts(parapet)
    pi = nearest(PW, C)
    pdz = PW[:, 2] - C[pi, 2]
    par_detail.update(z_rel=[round(float(pdz.min()), 2), round(float(pdz.max()), 2)])
    par_ok = (par_mat == ["Prop_Stone_Parapet"] and ps["sea_coverage"] > 0.98
              and ps["mountain_coverage"] < 0.02 and ps["in_band"] > 0.98
              and 0.7 < float(pdz.max()) < 1.9)
check("stone_parapet_seaward_full_length", par_ok, par_detail)

wall = bpy.data.objects.get("RetainingWall")
w_mat = [m.name for m in wall.data.materials] if wall else []
wall_ok = False
wall_detail = dict(present=wall is not None, materials=w_mat,
                   tris=tri_count(wall.data) if wall else 0)
if wall is not None:
    ws = side_stats(wall, 8.0, 11.0)
    wall_detail.update(ws)
    WW = world_verts(wall)
    wi2 = nearest(WW, C)
    wdz = WW[:, 2] - C[wi2, 2]
    wall_detail.update(z_rel=[round(float(wdz.min()), 2), round(float(wdz.max()), 2)])
    wall_ok = (w_mat == ["Prop_Stone_Wall"] and ws["mountain_coverage"] > 0.98
               and ws["sea_coverage"] < 0.02 and ws["in_band"] > 0.98
               and 0.8 < float(wdz.max()) < 2.1)
check("retaining_wall_mountain_side", wall_ok, wall_detail)

gantries = sorted(o.name for o in bpy.data.collections["Signage"].all_objects
                  if o.name.startswith("Sign_Gantry_")
                  and not o.name.endswith(("_Banner", "_Hang")))
cps = [g for g in gantries if "CHECKPOINT" in g]
check("gantries_start_plus_12_checkpoints",
      len(cps) == CHECKPOINT_COUNT and len(gantries) == GATE_OBJECTS
      and any("START" in g for g in gantries) and "Sign_Gantry_FINISH" in gantries,
      dict(gantries=gantries, checkpoints=len(cps), expected=CHECKPOINT_COUNT))
gantry_texts = [o.name for o in bpy.data.collections["Signage"].all_objects
                if o.name.startswith("Sign_Gantry_") and o.name.endswith("_Text")]

finish_g = bpy.data.objects.get("Sign_Gantry_FINISH")
finish_gap = None
if finish_g is not None:
    fbb = world_verts(finish_g).mean(axis=0)
    finish_gap = float(np.linalg.norm(fbb[:2] - C[-1, :2]))
check("finish_gantry_near_route_end", finish_gap is not None and finish_gap < 16.0,
      dict(distance_to_last_sample_m=round(finish_gap, 2) if finish_gap is not None else None))


def banner_mats(ob):
    return [m.name for m in ob.data.materials] if ob is not None else []


start_banner = bpy.data.objects.get("Sign_Gantry_START_FINISH_Banner")
cp_banner = bpy.data.objects.get(cps[0] + "_Banner") if cps else None
fin_banner = bpy.data.objects.get("Sign_Gantry_FINISH_Banner")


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
fc = banner_cover(fin_banner)


def full_bleed(cov):
    return (cov is not None and abs(cov["cover"] - 1.0) < 0.005
            and len(cov["colors"]) == 2 and cov["back_faces"] >= cov["front_faces"])


check("gantry_banners_no_text_full_bleed",
      not gantry_texts and start_banner is not None and cp_banner is not None and fin_banner is not None
      and banner_mats(start_banner) == ["Sign_Banner_White", "Sign_Banner_Blue", "Sign_Banner_Back"]
      and banner_mats(cp_banner) == ["Sign_Banner_White", "Sign_Banner_Blue", "Sign_Banner_Back"]
      and banner_mats(fin_banner) == ["Sign_Banner_White", "Sign_Banner_Blue", "Sign_Banner_Back"]
      and full_bleed(sc) and full_bleed(cc) and full_bleed(fc)
      and sc["width"] == cc["width"] == fc["width"] and sc["height"] == cc["height"] == fc["height"]
      and sc["colors"] == ["Sign_Banner_Blue", "Sign_Banner_White"]
      and cc["colors"] == ["Sign_Banner_Blue", "Sign_Banner_White"]
      and fc["colors"] == ["Sign_Banner_Blue", "Sign_Banner_White"],
      dict(gantry_texts=gantry_texts, start_materials=banner_mats(start_banner),
           checkpoint_materials=banner_mats(cp_banner), finish_materials=banner_mats(fin_banner),
           start_cover=sc, checkpoint_cover=cc, finish_cover=fc))

# start/finish band on the route start sample; no grid slots / markings on a stage route
start_line = bpy.data.objects.get("Track_StartLine")
sl_mats = [m.name for m in start_line.data.materials] if start_line else []
sl_detail = dict(materials=sl_mats, tris=tri_count(start_line.data) if start_line else 0)
sl_ok = start_line is not None and sl_mats == ["Track_Paint"]
start_centroid = None
if sl_ok:
    SL = world_verts(start_line)
    cen = SL.mean(axis=0)
    start_centroid = cen
    j = int(np.argmin(((C[:, :2] - cen[:2]) ** 2).sum(1)))
    lat_sl = ((SL[:, :2] - C[j, :2]) * N[j]).sum(1)
    tan_sl = ((SL[:, :2] - C[j, :2]) * t[j, :2]).sum(1)
    sl_detail.update(
        sample_index=j,
        centroid_error_m=round(float(np.linalg.norm(cen[:2] - C[j, :2])), 4),
        width_m=round(float(lat_sl.max() - lat_sl.min()), 3),
        band_m=round(float(tan_sl.max() - tan_sl.min()), 3),
        z_offset_m=round(float(cen[2] - C[j, 2]), 4),
    )
    sl_ok = (sl_detail["centroid_error_m"] < 0.04
             and abs(sl_detail["width_m"] - 12.0) < 0.05
             and abs(sl_detail["band_m"] - 0.45) < 0.03
             and abs(sl_detail["z_offset_m"] - 0.012) < 0.02)
check("start_line_painted_at_route_start", sl_ok, sl_detail)

_start_ok, _start_detail = check_start_lights(
    bpy.data.objects, near_xy=(start_centroid[:2] if start_centroid is not None else C[0][:2]))
check("start_gantry_countdown_lights", _start_ok, _start_detail)

fin_line = bpy.data.objects.get("Track_FinishLine")
fl_mats = [m.name for m in fin_line.data.materials] if fin_line else []
fl_detail = dict(materials=fl_mats, tris=tri_count(fin_line.data) if fin_line else 0)
fl_ok = fin_line is not None and fl_mats == ["Track_Paint"]
if fl_ok:
    FL = world_verts(fin_line)
    cen = FL.mean(axis=0)
    j = int(np.argmin(((C[:, :2] - cen[:2]) ** 2).sum(1)))
    lat_fl = ((FL[:, :2] - C[j, :2]) * N[j]).sum(1)
    tan_fl = ((FL[:, :2] - C[j, :2]) * t[j, :2]).sum(1)
    fl_detail.update(
        sample_index=j, samples=len(C),
        end_error_m=round(float(np.linalg.norm(cen[:2] - C[-1, :2])), 3),
        width_m=round(float(lat_fl.max() - lat_fl.min()), 3),
        band_m=round(float(tan_fl.max() - tan_fl.min()), 3),
        z_offset_m=round(float(cen[2] - C[j, 2]), 4),
    )
    # the band ends on the last sample: its centroid sits half a band behind it
    fl_ok = (j == len(C) - 1 and abs(fl_detail["end_error_m"] - 0.225) < 0.06
             and abs(fl_detail["width_m"] - 12.0) < 0.05
             and abs(fl_detail["band_m"] - 0.45) < 0.03
             and abs(fl_detail["z_offset_m"] - 0.012) < 0.02)
check("finish_line_painted_at_route_end", fl_ok, fl_detail)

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
# terrain: coastal grass / rock / dry grass layers with the masks vertex colour
# --------------------------------------------------------------------------
ter = bpy.data.objects.get("Terrain_Coast_Range")
tm = [m.name for m in ter.data.materials] if ter else []
masks_ok = False
ter_detail = dict(present=ter is not None, materials=tm, tris=tri_count(ter.data) if ter else 0)
if ter is not None and tm == ["Terrain_Grass", "Terrain_Rock", "Terrain_DryGrass"]:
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
                          dry_max=round(float(col[:, 2].max()), 3), alpha_min=round(float(col[:, 3].min()), 3),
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
    faces_ok = all(c > 0 for c in cnt) and cnt[1] > cnt[2] > cnt[0]
    sea_floor_ok = ter_detail["z_min"] < 0.0 and ter_detail["z_max"] > 260.0
else:
    faces_ok = False
    sea_floor_ok = False
check("cliff_terrain_three_layers", masks_ok and faces_ok and sea_floor_ok, ter_detail)

# --------------------------------------------------------------------------
# sea: one flat `Water_Ocean` plane at z = 0, below the whole road
# --------------------------------------------------------------------------
wat = bpy.data.objects.get("Water_Surface")
wm = [m.name for m in wat.data.materials] if wat else []
wat_detail = dict(present=wat is not None, materials=wm, tris=tri_count(wat.data) if wat else 0)
wat_ok = False
if wat is not None:
    WVt = world_verts(wat)
    wat_detail.update(z_min=round(float(WVt[:, 2].min()), 3), z_max=round(float(WVt[:, 2].max()), 3),
                      extent_x=[round(float(WVt[:, 0].min()), 0), round(float(WVt[:, 0].max()), 0)],
                      extent_y=[round(float(WVt[:, 1].min()), 0), round(float(WVt[:, 1].max()), 0)],
                      wave_attr="Wave" in wat.data.color_attributes)
    # the sea must reach the cliff foot along the whole route (v < 0 everywhere south of it)
    south = float(WVt[:, 1].min()) < float(L.shore_y(0.0)) - 200.0
    wat_ok = (wm == ["Water_Ocean"] and "Wave" in wat.data.color_attributes
              and abs(float(WVt[:, 2].max())) < 1e-3 and abs(float(WVt[:, 2].min())) < 1e-3
              and south and float(WVt[:, 2].max()) < zmin)
check("sea_surface_ocean_only", wat_ok, wat_detail)

# --------------------------------------------------------------------------
# scenery: coast houses / delineators / convex mirrors / lighthouse / lookout
# --------------------------------------------------------------------------
scenery_groups = {
    "CoastHouse_": dict(min_n=3, min_lat=14.0),
    "Delineator_": dict(min_n=150, min_lat=7.5),
    "Mirror_": dict(min_n=10, min_lat=8.5),
}
sc_detail = {}
sc_ok = True
for pref, rule in scenery_groups.items():
    objs = [o for o in bpy.data.objects if o.name.startswith(pref) and o.type == "MESH"]
    n = len(objs)
    min_lat = 1e9
    clash = 0
    colsets = set()
    for o in objs:
        colsets.update(c.name for c in o.users_collection)
        W = world_verts(o)
        oi = nearest(W, C)
        la = ((W[:, :2] - C[oi, :2]) * N[oi]).sum(1)
        min_lat = min(min_lat, float(np.abs(la).min()))
        if (np.abs(la) < ROAD_HALF + 0.4).any():
            clash += 1
    sc_detail[pref.rstrip("_")] = dict(n=n, min_lat=round(min_lat, 2) if n else None,
                                       road_clash=clash, collections=sorted(colsets))
    sc_ok = sc_ok and n >= rule["min_n"] and min_lat >= rule["min_lat"] and clash == 0 \
        and colsets == {"Props"}
check("cliff_scenery_props", sc_ok, sc_detail)

# convex mirrors must stand at the tight corners (the 15 m hairpins)
hd = np.arctan2(t[:, 1], t[:, 0])
kap = np.zeros(len(C))
kap[1:-1] = np.abs(np.angle(np.exp(1j * (hd[2:] - hd[:-2])))) / np.maximum(seg[:-1] + seg[1:], 1e-6)
tight = kap > 1.0 / 30.0
tight_runs = [r for r in runs(tight, closed=False) if len(r) >= 4]
mirrors = [o for o in bpy.data.objects if o.name.startswith("Mirror_") and o.type == "MESH"]
tight_idx = np.flatnonzero(tight)
mir_bad = 0
mir_gap = 0.0
for o in mirrors:
    pos = np.array(o.matrix_world.translation[:2])
    dmin = float(np.linalg.norm(C[tight_idx, :2] - pos[None, :], axis=1).min())
    mir_gap = max(mir_gap, dmin)
    if dmin > 26.0:
        mir_bad += 1
mir_mats = sorted({m.name for o in mirrors for m in o.data.materials}) if mirrors else []
check("convex_mirrors_at_hairpins",
      len(mirrors) >= len(tight_runs) and mir_bad == 0
      and mir_mats == ["Prop_Mirror_Frame", "Prop_Mirror_Glass", "Prop_Mirror_Post"],
      dict(mirrors=len(mirrors), tight_corner_runs=len(tight_runs), max_gap_to_corner_m=round(mir_gap, 1),
           materials=mir_mats))

# lighthouse: tall, banded, lit lantern room, standing on the coast
lh = bpy.data.objects.get("Lighthouse")
lh_mats = [m.name for m in lh.data.materials] if lh else []
lh_detail = dict(present=lh is not None, materials=lh_mats)
lh_ok = False
lantern_em = None
if lh is not None:
    LW = world_verts(lh)
    lp = np.array(lh.matrix_world.translation[:2])
    shore_v = float(lp[1] - float(L.shore_y(lp[0])))
    lh_detail.update(z_min=round(float(LW[:, 2].min()), 2), z_max=round(float(LW[:, 2].max()), 2),
                     height_m=round(float(LW[:, 2].max() - LW[:, 2].min()), 2),
                     coast_v_m=round(shore_v, 1))
    lantern = bpy.data.materials.get("Prop_Lighthouse_Lantern")
    if lantern is not None and lantern.use_nodes:
        pr = next((n for n in lantern.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if pr is not None:
            lantern_em = float(pr.inputs["Emission Strength"].default_value)
    lh_detail["lantern_emission"] = lantern_em
    lh_ok = (sorted(lh_mats) == ["Prop_Lighthouse_Lantern", "Prop_Lighthouse_Red",
                                 "Prop_Lighthouse_Stone", "Prop_Lighthouse_White"]
             and lh_detail["height_m"] >= 26.0 and abs(shore_v) < 25.0
             and float(LW[:, 2].max()) > 45.0
             and lantern_em is not None and lantern_em >= 2.0)
check("lighthouse_on_the_coast", lh_ok, lh_detail)

houses = [o for o in bpy.data.objects if o.name.startswith("CoastHouse_") and o.type == "MESH"]
house_mats = sorted({m.name for o in houses for m in o.data.materials}) if houses else []
check("coast_houses",
      3 <= len(houses) <= 4 and house_mats == ["Prop_Chalet_Stone", "Prop_CoastHouse_Door",
                                               "Prop_CoastHouse_Glass", "Prop_CoastHouse_Roof",
                                               "Prop_CoastHouse_Wall"],
      dict(houses=len(houses), materials=house_mats,
           tris=sum(tri_count(o.data) for o in houses)))

look = bpy.data.objects.get("Lookout")
look_mats = [m.name for m in look.data.materials] if look else []
look_ok = False
look_detail = dict(present=look is not None, materials=look_mats)
if look is not None:
    lpos = np.array(look.matrix_world.translation[:3])
    it = int(np.argmax(C[:, 2]))
    d_top = float(np.linalg.norm(lpos[:2] - C[it, :2]))
    look_detail.update(pos=[round(float(v), 1) for v in lpos], distance_to_pass_m=round(d_top, 1),
                       pass_s_m=round(float(cum_l[it]), 1))
    look_ok = (sorted(look_mats) == ["Prop_Lookout_Deck", "Prop_Lookout_Rail", "Prop_Lookout_Scope"]
               and d_top < 45.0 and abs(lpos[2] - float(C[it, 2])) < 3.0)
check("lookout_at_the_pass", look_ok, look_detail)

# sea stacks / shore rocks
rocks = [o for o in bpy.data.objects if o.name.startswith("CoastRock_") and o.type == "MESH"]
rock_mats = sorted({m.name for o in rocks for m in o.data.materials}) if rocks else []
rocks_in_sea = sum(1 for o in rocks if float(o.matrix_world.translation[2]) < -1.0)
check("sea_stacks_and_coast_rocks",
      len(rocks) >= 200 and rock_mats == ["Rock_Coast"] and rocks_in_sea >= 40,
      dict(rocks=len(rocks), in_sea=rocks_in_sea, materials=rock_mats,
           tris=sum(tri_count(o.data) for o in rocks)))

# nothing from the atoll-only set may sneak in (boats, coral, palms, villas, pits)
atoll_only = [o.name for o in bpy.data.objects
              if o.name.startswith(("Coral_", "Fish_", "Shell_", "Villa_", "Palm_", "Banana_",
                                    "Pandanus_", "Beach_", "Boat_", "Kayak_", "Boardwalk", "Pit_",
                                    "Reef_"))]
check("no_beach_or_atoll_props", not atoll_only, dict(atoll_objects=atoll_only[:6]))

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
check("cliff_flora_species",
      len(pines) >= 300 and len(trees) >= 40 and len(shrubs) >= 200 and len(grass) >= 400
      and pines_tm == {"Pine_Trunk", "Pine_Needle"},
      dict(pines=len(pines), trees=len(trees), shrubs=len(shrubs), grass=len(grass),
           pine_materials=sorted(pines_tm), source_meshes=sorted(src_meshes)))
check("wind_weights_are_vertex_colours", wind == src_meshes and bool(wind),
      dict(meshes_with_wind_attribute=len(wind), of=len(src_meshes), sample=sorted(wind)[:3]))

viol = 0
min_lat = 1e9
worst = None
for o in veg_objs + [x for x in bpy.data.objects
                     if x.name.startswith(("Rock_", "CoastRock_")) and x.type == "MESH"]:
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
    # the start line sits at `start.s` metres along the route (not sample 0)
    i_start = int(round(float(st["s"]) / float(rt["spacing_m"])))
    s_dev = float(np.linalg.norm(np.array([st["x"], st["y"], st["z"]]) - want[i_start]))
    s_track_err = abs(float(st["s"]) - float(cum_l[i_start]))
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
        ab = want[1:] - want[:-1]
        ap = p[None, :] - want[:-1]
        tt = np.clip((ap * ab).sum(1) / np.maximum((ab ** 2).sum(1), 1e-12), 0.0, 1.0)
        closest = want[:-1] + tt[:, None] * ab
        dist = np.linalg.norm(closest - p, axis=1)
        j = int(np.argmin(dist))
        spawn_dev = float(dist[j])
        spawn_back = float(st["s"]) - float(spw.get("s", 0.0))
        seg_t = ab[j] / max(float(np.linalg.norm(ab[j])), 1e-9)
        fwd = np.array([float(spw.get("tx", 0.0)), 0.0, float(spw.get("tz", 1.0))])
        spawn_yaw_ok = bool(np.linalg.norm(fwd) > 0.0
                            and float(np.dot(fwd / np.linalg.norm(fwd), seg_t)) > 0.99)
        spawn_ok = spawn_dev < 0.05 and 0.0 < spawn_back < 200.0 and spawn_yaw_ok
    fin = rt.get("finish")
    fin_dev = 1e9
    if fin:
        fin_dev = float(np.linalg.norm(np.array([fin["x"], fin["y"], fin["z"]]) - want[-1]))
    check("route_json_in_godot_axes",
          dev < 0.02 and s_dev < 0.05 and cp_dev < 0.05 and "s" in st and s_track_err < 1.5 and
          len(rt["checkpoints"]) == CHECKPOINT_COUNT == len(cp_idx) and rt["closed"] is False and
          abs(rt["length_m"] - hlen) < 2.0 and abs(rt["road_width_m"] - 12.0) < 0.01 and spawn_ok and
          (not spw or abs(spawn_back - 8.0) < 0.25) and
          fin is not None and fin_dev < 0.05 and abs(float(fin.get("s", -1.0)) - float(rt["length_m"])) < 1.0,
          dict(points=len(GP), axis_error_m=round(dev, 4), start_error_m=round(s_dev, 4),
               start_sample=i_start, start_s_err_m=round(s_track_err, 3),
               checkpoint_error_m=round(cp_dev, 4), checkpoints=len(rt["checkpoints"]),
               centerline_checkpoints=len(cp_idx), length_m=rt["length_m"], closed=rt.get("closed"),
               has_spawn=bool(spw), spawn_error_m=round(spawn_dev, 4),
               spawn_back_m=round(spawn_back, 2), spawn_yaw_ok=spawn_yaw_ok,
               finish_error_m=round(fin_dev, 4), finish_s=(fin or {}).get("s")))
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
