"""Acceptance checks on the delivered tokyo night city map.

    blender -b source/maps/tokyo/tokyo.blend --python source/maps/tokyo/scripts/verify.py

Reads only the delivered files (no rebuild) and writes verify_report.json next to them.
Every check is derived from the confirmed brief: a **closed** ~4.7 km Tokyo city circuit
with an elevated expressway section (~11 m deck), **visible street-circuit barriers**
(`City_RaceBarrier` at the `COL_Barrier` line on every street-level sample; the elevated
deck carries concrete parapets), street lattice with block pads / parks / lit buildings /
neon / landmarks (Tokyo Tower, Skytree-style tower, main station), an outer perimeter
ring of sidewalk plinth + buildings, dense street life (lamps, signals, vending, trees,
utility poles + wires, parked cars, bus shelters, benches / bins / cabinets / signs) and
lots of night lights (emissive palette materials).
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
MAP_ID = "tokyo"
ASSET_DIR = os.path.join(REPO, "assets", "maps", MAP_ID)
ROAD_HALF = 6.0
TARGET_LENGTH = 4726.0
ELEV_Z = 11.0
CHECKPOINT_COUNT = 12
GATE_OBJECTS = 13  # start/finish + CHECKPOINT_COUNT checkpoints (closed loop: no FINISH gate)

_LIB = os.path.abspath(os.path.join(HERE, "..", "..", "lib"))
for p in (HERE, _LIB):
    if p not in sys.path:
        sys.path.insert(0, p)
from verify_kit import CheckRunner, world_verts, tri_count, nearest, check_start_lights  # noqa: E402
from palette import NAME_PREFIXES as MATERIAL_PREFIXES  # noqa: E402
from math_kit import runs, smooth_periodic  # noqa: E402
import layout as L  # noqa: E402

V = CheckRunner()
check = V.check


def street_level_dist(PX, PY):
    """Planar distance of points to the nearest street-level route sample."""
    sl = SL_MASK
    X = np.asarray(PX, dtype=np.float64).ravel()
    Y = np.asarray(PY, dtype=np.float64).ravel()
    out = np.full(len(X), 1e9)
    px = C[sl, 0]
    py = C[sl, 1]
    for a in range(0, len(X), 1024):
        b = min(a + 1024, len(X))
        d2 = (X[a:b, None] - px[None, :]) ** 2 + (Y[a:b, None] - py[None, :]) ** 2
        out[a:b] = np.sqrt(d2.min(axis=1))
    return out.reshape(np.shape(PX))


def elev_level_dist(PX, PY):
    """Planar distance of points to the nearest elevated route sample."""
    X = np.asarray(PX, dtype=np.float64).ravel()
    Y = np.asarray(PY, dtype=np.float64).ravel()
    out = np.full(len(X), 1e9)
    px = C[~SL_MASK, 0]
    py = C[~SL_MASK, 1]
    for a in range(0, len(X), 1024):
        b = min(a + 1024, len(X))
        d2 = (X[a:b, None] - px[None, :]) ** 2 + (Y[a:b, None] - py[None, :]) ** 2
        out[a:b] = np.sqrt(d2.min(axis=1))
    return out.reshape(np.shape(PX))


# --------------------------------------------------------------------------
# centreline: a cyclic curve of ~4.7 km (closed city circuit)
# --------------------------------------------------------------------------
cl = bpy.data.objects.get("Track_Centerline")
check("centerline_is_curve_object",
      cl is not None and cl.type == "CURVE" and cl.data.splines[0].use_cyclic_u,
      dict(type=cl.type if cl else None, cyclic=bool(cl.data.splines[0].use_cyclic_u) if cl else None))
pts = np.empty(len(cl.data.splines[0].points) * 4, dtype=np.float32)
cl.data.splines[0].points.foreach_get("co", pts)
C = pts.reshape(-1, 4)[:, :3].astype(np.float64)       # NOTE: do not shadow V (the CheckRunner)
seg = np.linalg.norm(np.roll(C, -1, axis=0) - C, axis=1)
length = float(seg.sum())
hlen = float(np.linalg.norm(np.roll(C[:, :2], -1, axis=0) - C[:, :2], axis=1).sum())
check("track_length_about_4_7km", abs(length - TARGET_LENGTH) < 20.0,
      dict(length_m=round(length, 2), samples=len(C), target_m=TARGET_LENGTH))
check("road_width_12m", abs(float(cl.get("road_width_m", 0.0)) - 12.0) < 0.01, dict(road_width_m=cl.get("road_width_m")))

t = np.roll(C, -1, axis=0) - np.roll(C, 1, axis=0)
t /= np.linalg.norm(t, axis=1)[:, None]
N = np.stack([-t[:, 1], t[:, 0]], axis=1)          # left normal (xy)
cum = np.concatenate([[0.0], np.cumsum(seg)])
area = 0.5 * float(np.sum(C[:, 0] * np.roll(C[:, 1], -1) - np.roll(C[:, 0], -1) * C[:, 1]))
check("driving_direction_clockwise", area < 0.0, dict(signed_area_m2=round(area, 1)))

SL_MASK = C[:, 2] <= L.STREET_GRADED_Z
EL_MASK = ~SL_MASK

# --------------------------------------------------------------------------
# elevation profile: flat city streets + elevated expressway with ramps
# --------------------------------------------------------------------------
dz = np.roll(C[:, 2], -1) - C[:, 2]
grade = dz / seg
gmax = float(grade.max())
gmin = float(grade.min())
gs = smooth_periodic(grade, 8)
up_runs = runs(gs > 0.015, closed=True)
dn_runs = runs(gs < -0.015, closed=True)
climb_rise = [float(dz[r].sum()) for r in up_runs]
descent_drop = [-float(dz[r].sum()) for r in dn_runs]
zmin, zmax = float(C[:, 2].min()), float(C[:, 2].max())
deck_frac = float((C[:, 2] > ELEV_Z - 0.5).mean())
check("elevation_city_streets_plus_expressway",
      abs(zmin) < 0.05 and 10.0 <= zmax <= 12.0 and deck_frac > 0.25 and 0.035 <= gmax <= 0.075
      and -0.075 <= gmin <= -0.035 and len(up_runs) == 1 and len(dn_runs) == 1
      and climb_rise[0] >= 9.5 and descent_drop[0] >= 9.5,
      dict(z_min=round(zmin, 2), z_max=round(zmax, 2), deck_fraction=round(deck_frac, 3),
           grade_max_pct=round(gmax * 100.0, 2), grade_min_pct=round(gmin * 100.0, 2),
           climbs=len(up_runs), descents=len(dn_runs),
           climb_rise_m=round(max(climb_rise), 2) if climb_rise else 0.0,
           descent_drop_m=round(max(descent_drop), 2) if descent_drop else 0.0))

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
# night lights: the emissive palette entries are actually in the delivered map
# --------------------------------------------------------------------------
emissive = {}
for m in bpy.data.materials:
    if not m.use_nodes:
        continue
    bsdf = next((n for n in m.node_tree.nodes if n.bl_idname == "ShaderNodeBsdfPrincipled"), None)
    if bsdf is None:
        continue
    es = float(bsdf.inputs["Emission Strength"].default_value)
    if es > 0.5:
        emissive[m.name] = round(es, 2)
want_lights = {"City_Window_Warm", "City_Window_Cool", "City_Window_White", "City_Neon_Pink",
               "City_Neon_Cyan", "City_Neon_Yellow", "City_Lamp_Warm", "City_Lamp_Cool",
               "City_Signal_Red", "City_Signal_Green", "City_Beacon_Red", "City_Tower_Orange",
               "City_Tower_Cyan", "City_Screen_Cyan"}
missing_lights = sorted(want_lights - set(emissive))
check("city_night_lights_emissive",
      not missing_lights and len(emissive) >= 18 and all(1.0 <= e <= 6.0 for e in emissive.values())
      and all(n.startswith("City_") for n in emissive),
      dict(emissive=emissive, missing=missing_lights))

# --------------------------------------------------------------------------
# collision meshes (the invisible barrier stays: no guardrail mesh on this map)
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
RV = world_verts(road)
idx = nearest(RV, C)
lat = ((RV[:, :2] - C[idx, :2]) * N[idx]).sum(1)
alon = ((RV[:, :2] - C[idx, :2]) * t[idx, :2]).sum(1)
surf = (np.abs(lat) <= 5.80) & (np.abs(alon) <= 0.5)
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
# kerbs / no guardrails / signage
# --------------------------------------------------------------------------
kerbs = bpy.data.objects.get("Track_Kerbs")
km = [m.name for m in kerbs.data.materials] if kerbs else []
check("kerbs_red_and_white", kerbs is not None and set(km) == {"Kerb_Red", "Kerb_White"},
      dict(tris=tri_count(kerbs.data) if kerbs else 0, materials=km))

bars = sorted(o.name for o in bpy.data.collections["Barriers"].all_objects)
guard_like = [o.name for o in bpy.data.objects
              if "Guardrail" in o.name or "TireWall" in o.name or "PitWall" in o.name]
rb = bpy.data.objects.get("City_RaceBarrier")
rb_detail = dict(present=rb is not None, barriers=bars, guardrail_like=guard_like)
rb_ok = (bars == ["COL_Barrier", "City_RaceBarrier"] and not guard_like
         and bpy.data.objects.get("Pit_Building") is None
         and rb is not None and rb.type == "MESH")
if rb is not None and rb.type == "MESH":
    RVM = world_verts(rb)
    ri = nearest(RVM, C)
    rlat = ((RVM[:, :2] - C[ri, :2]) * N[ri]).sum(1)
    rz = RVM[:, 2] - C[ri, 2]
    rmat = sorted(m.name for m in rb.data.materials)
    rb_cols = sorted(c.name for c in rb.users_collection)
    cov_l = np.zeros(len(C), dtype=bool)
    cov_r = np.zeros(len(C), dtype=bool)
    cov_l[ri[rlat > 0]] = True
    cov_r[ri[rlat < 0]] = True
    street = SL_MASK & (C[:, 2] < 0.05)
    high = C[:, 2] > 1.0
    tr_ref = L.track()
    line_err = np.abs(np.abs(rlat) - tr_ref.bar_off[ri])
    rb_detail.update(
        materials=rmat, collections=rb_cols, tris=tri_count(rb.data),
        lat_abs=[round(float(np.abs(rlat).min()), 2), round(float(np.abs(rlat).max()), 2)],
        z_rel=[round(float(rz.min()), 2), round(float(rz.max()), 2)],
        cover_street_l=round(float(cov_l[street].mean()), 4),
        cover_street_r=round(float(cov_r[street].mean()), 4),
        cover_high=round(float((cov_l[high] | cov_r[high]).mean()), 4) if high.any() else 0.0,
        max_line_error_m=round(float(line_err.max()), 3),
    )
    rb_ok = (rb_ok and rmat == ["City_Barrier_Red", "City_Barrier_White", "City_Parapet", "City_Steel"]
             and rb_cols == ["Barriers"]
             and float(np.abs(rlat).min()) > 5.85 and float(np.abs(rlat).max()) < 8.7
             and float(rz.min()) <= -0.55 and 0.90 <= float(rz.max()) <= 1.45
             and float(cov_l[street].mean()) > 0.97 and float(cov_r[street].mean()) > 0.97
             and (float((cov_l[high] | cov_r[high]).mean()) < 0.03 if high.any() else True)
             and float(line_err.max()) < 0.5)
check("city_visible_race_barriers", rb_ok, rb_detail)


def _seam_closed(ob):
    vi = nearest(world_verts(ob), C)
    last = len(C) - 1
    for p in ob.data.polygons:
        s = {int(vi[v]) for v in p.vertices}
        if last in s and 0 in s:
            return True
    return False


seam = dict(road=_seam_closed(road))
check("loop_meshes_join_at_seam", all(seam.values()), seam)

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

# start/finish band on the route start sample (s = 70 m, not the seam at s = 0)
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
        sample_index=j, s_m=round(float(cum[j]), 2),
        centroid_error_m=round(float(np.linalg.norm(cen[:2] - C[j, :2])), 4),
        width_m=round(float(lat_sl.max() - lat_sl.min()), 3),
        band_m=round(float(tan_sl.max() - tan_sl.min()), 3),
        z_offset_m=round(float(cen[2] - C[j, 2]), 4),
    )
    sl_ok = (abs(sl_detail["s_m"] - 70.0) < 0.3
             and sl_detail["centroid_error_m"] < 0.04
             and abs(sl_detail["width_m"] - 12.0) < 0.05
             and abs(sl_detail["band_m"] - 0.45) < 0.03
             and abs(sl_detail["z_offset_m"] - 0.012) < 0.02)
check("start_line_painted_at_route_start", sl_ok, sl_detail)
_start_ok, _start_detail = check_start_lights(
    bpy.data.objects, near_xy=(start_centroid[:2] if start_centroid is not None else C[0][:2]))
check("start_gantry_countdown_lights", _start_ok, _start_detail)

grid_objs = [o.name for o in bpy.data.objects
             if o.name == "Track_Markings" or o.name.startswith("Track_SlotNum_")]
check("no_grid_slots_on_city_circuit", not grid_objs, dict(grid_objects=grid_objs))

texts = [o for o in bpy.data.collections["Signage"].all_objects
         if o.name.endswith("_Text") or o.name.startswith("Sign_Dist_")]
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
# terrain: city asphalt / pavement / park layers with the masks vertex colour
# --------------------------------------------------------------------------
ter = bpy.data.objects.get("Terrain_City_Ground")
tm = [m.name for m in ter.data.materials] if ter else []
masks_ok = False
ter_detail = dict(present=ter is not None, materials=tm, tris=tri_count(ter.data) if ter else 0)
if ter is not None and tm == ["Terrain_City_Road", "Terrain_City_Pave", "Terrain_City_Park"]:
    mi = np.zeros(len(ter.data.polygons), dtype=np.int32)
    ter.data.polygons.foreach_get("material_index", mi)
    cnt = [int((mi == k).sum()) for k in range(3)]
    ca = ter.data.color_attributes.get("masks")
    if ca is not None:
        col = np.zeros(len(ter.data.vertices) * 4, dtype=np.float32)
        ca.data.foreach_get("color", col)
        col = col.reshape(-1, 4)
        ter_detail.update(mask_attr=True,
                          road_max=round(float(col[:, 0].max()), 3),
                          pave_max=round(float(col[:, 1].max()), 3),
                          park_max=round(float(col[:, 2].max()), 3),
                          alpha_min=round(float(col[:, 3].min()), 3),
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
    faces_ok = all(c > 0 for c in cnt)
else:
    faces_ok = False
check("city_terrain_three_layers",
      masks_ok and faces_ok and -0.40 <= ter_detail.get("z_min", 1.0) <= -0.15
      and ter_detail.get("z_max", 1.0) <= 0.01
      and ter_detail.get("extent_x", [0, 0])[1] >= 2000.0 and ter_detail.get("extent_y", [0, 0])[1] >= 2000.0,
      ter_detail)

# --------------------------------------------------------------------------
# elevated expressway: deck + parapets + piers + markings + gantry pedestals
# --------------------------------------------------------------------------
EX_OBJS = ("City_Expressway_Deck", "City_Expressway_Parapet", "City_Expressway_Piers",
           "City_Expressway_Markings", "City_Gantry_Piers")
ex = {n: bpy.data.objects.get(n) for n in EX_OBJS}
ex_mats = {n: sorted(m.name for m in o.data.materials) if o is not None else None for n, o in ex.items()}
ex_cols = {n: sorted(c.name for c in o.users_collection) if o is not None else None for n, o in ex.items()}
check("expressway_structures",
      all(o is not None and o.type == "MESH" for o in ex.values())
      and ex_mats["City_Expressway_Deck"] == ["City_Bridge"]
      and ex_mats["City_Expressway_Parapet"] == ["City_Parapet"]
      and ex_mats["City_Expressway_Piers"] == ["City_Pier"]
      and ex_mats["City_Expressway_Markings"] == ["Track_Paint"]
      and ex_mats["City_Gantry_Piers"] == ["City_Pier"]
      and all(c == ["Track"] for c in ex_cols.values()),
      dict(materials=ex_mats, collections=ex_cols))

ex_ok = False
ex_detail = dict(present=ex["City_Expressway_Deck"] is not None)
if ex["City_Expressway_Deck"] is not None and ex["City_Expressway_Parapet"] is not None:
    DV = world_verts(ex["City_Expressway_Deck"])
    di = nearest(DV, C)
    dlat = ((DV[:, :2] - C[di, :2]) * N[di]).sum(1)
    dzr = DV[:, 2] - C[di, 2]
    cov = np.zeros(len(C), dtype=bool)
    cov[di] = True
    deck_cov = float(cov[EL_MASK].mean())
    PV = world_verts(ex["City_Expressway_Parapet"])
    pi = nearest(PV, C)
    plat = np.abs(((PV[:, :2] - C[pi, :2]) * N[pi]).sum(1))
    pzr = PV[:, 2] - C[pi, 2]
    pcov = np.zeros(len(C), dtype=bool)
    pcov[pi] = True
    side_l = np.zeros(len(C), dtype=bool)
    side_r = np.zeros(len(C), dtype=bool)
    pl = ((PV[:, :2] - C[pi, :2]) * N[pi]).sum(1)
    side_l[pi[pl > 0]] = True
    side_r[pi[pl < 0]] = True
    WV = world_verts(ex["City_Expressway_Piers"])
    wz_min, wz_max = float(WV[:, 2].min()), float(WV[:, 2].max())
    GV = world_verts(ex["City_Gantry_Piers"])
    ex_detail.update(
        deck_samples_covered=round(deck_cov, 4),
        deck_lat=[round(float(np.abs(dlat).max()), 2)],
        deck_z_rel=[round(float(dzr.min()), 2), round(float(dzr.max()), 2)],
        deck_level_cov=round(float(cov[SL_MASK].mean()), 4),
        parapet_lat=[round(float(plat.min()), 2), round(float(plat.max()), 2)],
        parapet_z_rel=[round(float(pzr.min()), 2), round(float(pzr.max()), 2)],
        parapet_cover=[round(float(side_l[EL_MASK].mean()), 4), round(float(side_r[EL_MASK].mean()), 4)],
        parapet_cover_ground=round(float(pcov[SL_MASK].mean()), 4),
        piers_tris=tri_count(ex["City_Expressway_Piers"].data),
        piers_z=[round(wz_min, 2), round(wz_max, 2)],
        gantry_piers_tris=tri_count(ex["City_Gantry_Piers"].data),
        gantry_piers_z=[round(float(GV[:, 2].min()), 2), round(float(GV[:, 2].max()), 2)],
    )
    ex_ok = (deck_cov > 0.98 and float(cov[SL_MASK].mean()) < 0.05
             and float(np.abs(dlat).max()) <= 7.05
             and -2.40 <= float(dzr.min()) <= -1.50 and float(dzr.max()) <= 0.30
             and 6.30 <= float(plat.min()) <= 6.40 and 6.80 <= float(plat.max()) <= 6.95
             and 0.80 <= float(pzr.max()) <= 1.05
             and float(side_l[EL_MASK].mean()) > 0.98 and float(side_r[EL_MASK].mean()) > 0.98
             and float(pcov[SL_MASK].mean()) < 0.02
             and tri_count(ex["City_Expressway_Piers"].data) > 2000 and wz_min < -0.5 and wz_max < 9.6
             and tri_count(ex["City_Gantry_Piers"].data) > 100 and float(GV[:, 2].min()) < -0.5)
check("expressway_deck_parapets_piers", ex_ok, ex_detail)

# --------------------------------------------------------------------------
# city blocks: pads + parks, corner cut on the R 22 street corners, markings
# --------------------------------------------------------------------------
pads = bpy.data.objects.get("City_Blocks")
ppads = bpy.data.objects.get("City_Park_Pads")
pads_mats = [m.name for m in pads.data.materials] if pads else []
park_mats = [m.name for m in ppads.data.materials] if ppads else []
pad_detail = dict(pads_present=pads is not None, park_present=ppads is not None,
                  pads_materials=pads_mats, park_materials=park_mats,
                  pads_tris=tri_count(pads.data) if pads else 0,
                  park_tris=tri_count(ppads.data) if ppads else 0)
pad_ok = (pads is not None and ppads is not None and pads_mats == ["City_Pave"]
          and park_mats == ["City_Park_Ground"])
if pad_ok:
    BV = world_verts(pads)
    pad_detail["z_range"] = [round(float(BV[:, 2].min()), 2), round(float(BV[:, 2].max()), 2)]
    dmin = float(street_level_dist(BV[:, 0], BV[:, 1]).min())
    pad_detail["min_dist_street_route_m"] = round(dmin, 3)
    # corner cut: each street-level R 22 fillet has a pad quarter-disc vertex near r = 13.6
    cuts_ok = True
    cut_r = []
    for f in L.route_fillets():
        if f["R"] <= 0.0 or f["R"] > 30.0:
            continue                                  # only the tight R 22 street corners cut pads
        ccx, ccy = float(f["centre"][0]), float(f["centre"][1])
        fj = int(nearest(np.array([[ccx, ccy, 0.0]]), C)[0])
        if float(C[fj, 2]) > L.STREET_GRADED_Z:
            continue                                  # elevated fillet: no pad cut
        dd = np.hypot(BV[:, 0] - ccx, BV[:, 1] - ccy)
        near = BV[(np.abs(BV[:, 2] - L.PAD_Z) < 0.02) & (dd < 14.6)]
        if len(near) == 0:
            cuts_ok = False
            cut_r.append(None)
            continue
        cut_r.append(round(float(dd[dd < 14.6].max()), 2))
    pad_detail["corner_disc_radii"] = cut_r
    # the on-ramp foot lifts off the street and its deck lip covers the pad corner by a few
    # decimetres; any *uncut* R 22 corner would put the pad corner ~0.4..2 m onto the road
    pad_ok = pad_ok and dmin > 5.5 and cuts_ok and abs(float(BV[:, 2].max()) - L.PAD_Z) < 0.01
    pad_ok = pad_ok and all(r is not None and 12.8 <= r <= 14.4 for r in cut_r)
check("city_blocks_parks_and_corner_cuts", pad_ok, pad_detail)

mk = bpy.data.objects.get("City_Markings")
mk_mats = [m.name for m in mk.data.materials] if mk else []
mk_cols = sorted(c.name for c in mk.users_collection) if mk else []
mk_ok = False
mk_detail = dict(present=mk is not None, materials=mk_mats, collections=mk_cols,
                 tris=tri_count(mk.data) if mk else 0)
if mk is not None:
    MV = world_verts(mk)
    mk_detail["z_range"] = [round(float(MV[:, 2].min()), 3), round(float(MV[:, 2].max()), 3)]
    mk_detail["min_dist_street_route_m"] = round(float(street_level_dist(MV[:, 0], MV[:, 1]).min()), 2)
    mk_detail["min_dist_elev_route_m"] = round(float(elev_level_dist(MV[:, 0], MV[:, 1]).min()), 2)
    mk_ok = (mk_mats == ["Track_Paint"] and mk_cols == ["Track"]
             and tri_count(mk.data) >= 4000
             and abs(float(MV[:, 2].min()) - 0.012) < 0.005 and abs(float(MV[:, 2].max()) - 0.012) < 0.005
             and float(street_level_dist(MV[:, 0], MV[:, 1]).min()) > 8.4
             and float(elev_level_dist(MV[:, 0], MV[:, 1]).min()) > 8.4)
check("city_markings_off_the_route", mk_ok, mk_detail)

# --------------------------------------------------------------------------
# buildings: instanced archetypes, clear of both route layers and the grid edge
# --------------------------------------------------------------------------
blds = [o for o in bpy.data.objects if o.name.startswith("City_Bldg_") and o.type == "MESH"]
uniq_meshes = sorted({o.data.name for o in blds})
bl_detail = dict(buildings=len(blds), unique_meshes=len(uniq_meshes),
                 mesh_names=uniq_meshes[:16], tris_instanced=int(sum(tri_count(o.data) for o in blds)))
bl_ok = len(blds) >= 180 and 10 <= len(uniq_meshes) <= 18
if blds:
    corners = []
    for o in blds:
        bb = np.array([list(o.matrix_world @ __import__("mathutils").Vector(c)) for c in o.bound_box])
        corners.append(bb)
    BB = np.vstack(corners)
    d_sl = float(street_level_dist(BB[:, 0], BB[:, 1]).min())
    d_el = float(elev_level_dist(BB[:, 0], BB[:, 1]).min())
    bl_detail["min_dist_street_route_m"] = round(d_sl, 2)
    bl_detail["min_dist_elev_route_m"] = round(d_el, 2)
    bl_detail["x_extent"] = [round(float(BB[:, 0].min()), 0), round(float(BB[:, 0].max()), 0)]
    bl_detail["y_extent"] = [round(float(BB[:, 1].min()), 0), round(float(BB[:, 1].max()), 0)]
    in_grid = (BB[:, 0].min() >= L.XS[0] and BB[:, 0].max() <= L.XS[-1]
               and BB[:, 1].min() >= L.YS[0] and BB[:, 1].max() <= L.YS[-1])
    bl_detail["in_grid"] = bool(in_grid)
    # the archetype materials include the lit window / neon palette
    bmats = {m.name for o in blds for m in o.data.materials if m is not None}
    bl_detail["has_window_mats"] = bool({"City_Window_Warm", "City_Neon_Pink"} <= bmats)
    bl_ok = bl_ok and d_sl > 8.3 and d_el > 12.7 and in_grid and bl_detail["has_window_mats"]
check("city_buildings_instanced_clear", bl_ok, bl_detail)

# --------------------------------------------------------------------------
# outer perimeter ring: sidewalk plinth + ring of buildings outside the grid
# --------------------------------------------------------------------------
op = bpy.data.objects.get("City_Outer_Pads")
oblds = [o for o in bpy.data.objects if o.name.startswith("City_OuterBldg_") and o.type == "MESH"]
ou_detail = dict(pad_present=op is not None, buildings=len(oblds))
ou_ok = (op is not None and op.type == "MESH" and len(oblds) >= 60)
if op is not None and op.type == "MESH":
    OPM = [m.name for m in op.data.materials]
    OV = world_verts(op)
    ou_detail.update(pad_materials=OPM, pad_tris=tri_count(op.data),
                     pad_z=[round(float(OV[:, 2].min()), 2), round(float(OV[:, 2].max()), 2)],
                     pad_x=[round(float(OV[:, 0].min()), 0), round(float(OV[:, 0].max()), 0)],
                     pad_y=[round(float(OV[:, 1].min()), 0), round(float(OV[:, 1].max()), 0)],
                     pad_min_dist_street=round(float(street_level_dist(OV[:, 0], OV[:, 1]).min()), 2))
    ou_ok = (ou_ok and OPM == ["City_Pave"]
             and abs(float(OV[:, 2].max()) - L.PAD_Z) < 0.01 and float(OV[:, 2].min()) < -0.5
             and float(OV[:, 0].min()) < L.XS[0] and float(OV[:, 0].max()) > L.XS[-1]
             and float(OV[:, 1].min()) < L.YS[0] and float(OV[:, 1].max()) > L.YS[-1]
             and float(street_level_dist(OV[:, 0], OV[:, 1]).min()) > 5.5)
if oblds:
    corners = []
    for o in oblds:
        corners.append(np.array([list(o.matrix_world @ __import__("mathutils").Vector(c))
                                 for c in o.bound_box]))
    OK = np.vstack(corners)
    o_sl = float(street_level_dist(OK[:, 0], OK[:, 1]).min())
    o_el = float(elev_level_dist(OK[:, 0], OK[:, 1]).min())
    o_out = bool(((np.abs(OK[:, 0]) > L.XS[-1]) | (np.abs(OK[:, 1]) > L.YS[-1])).all())
    o_in_fine = bool(OK[:, 0].min() >= L.CITY_FINE[0] and OK[:, 0].max() <= L.CITY_FINE[1]
                     and OK[:, 1].min() >= L.CITY_FINE[2] and OK[:, 1].max() <= L.CITY_FINE[3])
    same_meshes = all(o.data.name in set(uniq_meshes) for o in oblds)
    ou_detail.update(min_dist_street_route_m=round(o_sl, 2), min_dist_elev_route_m=round(o_el, 2),
                     all_outside_grid=o_out, inside_fine_terrain=o_in_fine,
                     reuse_archetype_meshes=bool(same_meshes),
                     unique_meshes=len({o.data.name for o in oblds}))
    ou_ok = ou_ok and o_sl > 8.3 and o_el > 12.7 and o_out and o_in_fine and same_meshes
check("city_outer_ring", ou_ok, ou_detail)

# --------------------------------------------------------------------------
# landmarks: Tokyo Tower, Skytree, main station
# --------------------------------------------------------------------------
lm_detail = {}
lm_ok = True
for name, lm_name, h_lo, h_hi, mat in (("TokyoTower", "TokyoTower", 126.0, 136.0, "City_Tower_Orange"),
                                       ("Skytree", "Skytree", 168.0, 177.0, "City_Tower_Cyan"),
                                       ("City_Station", "Station", 15.0, 21.0, "City_Screen_Cyan")):
    ob = bpy.data.objects.get(name)
    d = dict(present=ob is not None)
    ok = ob is not None and ob.type == "MESH"
    if ok:
        WV = world_verts(ob)
        mats = [m.name for m in ob.data.materials]
        loc = np.array(ob.matrix_world.translation)
        d.update(z_max=round(float(WV[:, 2].max()), 2), materials=mats,
                 location=[round(float(loc[0]), 1), round(float(loc[1]), 1)],
                 tris=tri_count(ob.data))
        # must stand on its landmark block centre
        want = None
        for (ix, iy), lm in L.LANDMARKS.items():
            if lm["name"] == lm_name:
                want = (0.5 * (L.XS[ix] + L.XS[ix + 1]), 0.5 * (L.YS[iy] + L.YS[iy + 1]))
        d["block_centre_error_m"] = round(float(np.hypot(loc[0] - want[0], loc[1] - want[1])), 3) if want else None
        ok = (h_lo <= float(WV[:, 2].max()) <= h_hi and mat in mats
              and d["block_centre_error_m"] is not None and d["block_centre_error_m"] < 0.5)
    lm_detail[name] = d
    lm_ok = lm_ok and ok
check("city_landmarks", lm_ok, lm_detail)

# --------------------------------------------------------------------------
# skyline + flora in the parks + street props
# --------------------------------------------------------------------------
sk = [o for o in bpy.data.objects if o.name.startswith("City_Skyline_") and o.type == "MESH"]
sk_detail = dict(skyline=len(sk), unique_meshes=len({o.data.name for o in sk}))
sk_ok = len(sk) >= 100 and len({o.data.name for o in sk}) <= 4
if sk:
    locs = np.array([list(o.matrix_world.translation) for o in sk])
    inside = ((np.abs(locs[:, 0]) < 700.0) & (np.abs(locs[:, 1]) < 840.0)).sum()
    sk_detail["inside_grid"] = int(inside)
    sk_detail["max_radius"] = round(float(np.hypot(locs[:, 0], locs[:, 1]).max()), 0)
    sk_ok = sk_ok and inside == 0 and sk_detail["max_radius"] <= 2000.0
check("city_skyline_outside_grid", sk_ok, sk_detail)

parks = [b for b in L.block_rects() if b["kind"] == "park"]
veg_names = ("Tree_", "Pine_", "Shrub_", "Grass_")
veg = [o for o in bpy.data.collections["Vegetation"].all_objects if o.name.startswith(veg_names)]
fl_detail = dict(total=len(veg), parks=len(parks))
fl_ok = False
if veg and parks:
    locs = np.array([list(o.matrix_world.translation) for o in veg])
    in_park = np.zeros(len(veg), dtype=bool)
    for b in parks:
        in_park |= ((locs[:, 0] > b["x0"] + 0.5) & (locs[:, 0] < b["x1"] - 0.5)
                    & (locs[:, 1] > b["y0"] + 0.5) & (locs[:, 1] < b["y1"] - 0.5))
    fl_detail["counts"] = {k: len([o for o in veg if o.name.startswith(k)]) for k in veg_names}
    fl_detail["in_park_fraction"] = round(float(in_park.mean()), 4)
    fl_detail["min_dist_route_m"] = round(float(street_level_dist(locs[:, 0], locs[:, 1]).min()), 2)
    fl_ok = (fl_detail["in_park_fraction"] > 0.999 and fl_detail["min_dist_route_m"] > 8.0
             and fl_detail["counts"]["Tree_"] >= 40 and fl_detail["counts"]["Pine_"] >= 15
             and fl_detail["counts"]["Shrub_"] >= 60 and fl_detail["counts"]["Grass_"] >= 400)
check("city_park_flora", fl_ok, fl_detail)

lamps = [o for o in bpy.data.objects if o.name.startswith("City_Lamp_") and o.type == "MESH"
         and not o.name.startswith("City_Lamp_Mesh_")]
sigs = [o for o in bpy.data.objects if o.name.startswith("City_Signal_") and o.type == "MESH"
        and not o.name.startswith("City_Signal_Mesh_")]
vend = [o for o in bpy.data.objects if o.name.startswith("City_Vending_") and o.type == "MESH"
        and not o.name.startswith("City_Vending_Mesh_")]
pr_detail = dict(lamps=len(lamps), signals=len(sigs), vending=len(vend))
pr_ok = len(lamps) >= 600 and len(sigs) >= 100 and len(vend) >= 40
if lamps and sigs and vend:
    allp = np.array([list(o.matrix_world.translation) for o in lamps + sigs + vend])
    pr_detail["z_range"] = [round(float(allp[:, 2].min()), 2), round(float(allp[:, 2].max()), 2)]
    pr_detail["min_dist_route_m"] = round(float(street_level_dist(allp[:, 0], allp[:, 1]).min()), 2)
    pr_detail["street_clear_m"] = round(float(L.street_distance(allp[:, 0], allp[:, 1]).min()), 2)
    lamp_mats = {m.name for o in lamps for m in o.data.materials if m is not None}
    sig_mats = {m.name for o in sigs for m in o.data.materials if m is not None}
    pr_detail["lamp_mats"] = sorted(lamp_mats)
    pr_detail["signal_mats"] = sorted(sig_mats)
    pr_ok = (pr_ok and abs(float(allp[:, 2].min()) - L.PAD_Z) < 0.02 and abs(float(allp[:, 2].max()) - L.PAD_Z) < 0.02
             and pr_detail["street_clear_m"] > 7.4 and pr_detail["min_dist_route_m"] > 7.9
             and {"City_Lamp_Warm", "City_Lamp_Cool"} <= lamp_mats
             and {"City_Signal_Red", "City_Signal_Green"} <= sig_mats)
check("city_street_props", pr_ok, pr_detail)

# --------------------------------------------------------------------------
# street props stand on real sidewalk pads (no floating lamps) + street life
# --------------------------------------------------------------------------
prop_prefixes = ("City_Lamp_", "City_Signal_", "City_Vending_", "City_StreetTree_",
                 "City_Pole_", "City_BusStop_", "City_Bench_", "City_Bin_",
                 "City_UtilityBox_", "City_RoadSign_")
pobs = [o for o in bpy.data.objects if o.type == "MESH" and "_Mesh" not in o.name
        and o.name.startswith(prop_prefixes)]
pad_detail = dict(props=len(pobs))
pad_ok = len(pobs) >= 1500
if pobs:
    ploc = np.array([list(o.matrix_world.translation) for o in pobs])
    off_pad = [o.name for o, p in zip(pobs, ploc) if not L.pad_on(p[0], p[1])]
    zdev = float(np.abs(ploc[:, 2] - L.PAD_Z).max())
    pad_detail.update(off_pad=len(off_pad), off_pad_examples=off_pad[:8],
                      max_z_dev=round(zdev, 3),
                      min_dist_street_route_m=round(float(street_level_dist(ploc[:, 0], ploc[:, 1]).min()), 2))
    pad_ok = pad_ok and not off_pad and zdev < 0.06
check("city_props_on_sidewalk_pads", pad_ok, pad_detail)


def _fam(prefix):
    return [o for o in bpy.data.objects if o.type == "MESH"
            and o.name.startswith(prefix) and "_Mesh" not in o.name]


st_trees = _fam("City_StreetTree_")
poles = _fam("City_Pole_")
cars = _fam("City_ParkedCar_")
buses = _fam("City_BusStop_")
sets = (_fam("City_Bench_") + _fam("City_Bin_") + _fam("City_UtilityBox_") + _fam("City_RoadSign_"))
wires = bpy.data.objects.get("City_Wires")
life = dict(street_trees=len(st_trees), poles=len(poles), parked_cars=len(cars),
            bus_stops=len(buses), clutter=len(sets),
            wires=wires is not None and wires.type == "MESH")
life_ok = (len(st_trees) >= 300 and len(poles) >= 250 and len(cars) >= 300
           and len(buses) >= 12 and len(sets) >= 400 and wires is not None)
if wires is not None and wires.type == "MESH":
    WV = world_verts(wires)
    life["wire_z"] = [round(float(WV[:, 2].min()), 2), round(float(WV[:, 2].max()), 2)]
    life["wire_tris"] = tri_count(wires.data)
    life_ok = life_ok and float(WV[:, 2].min()) > 7.6 and float(WV[:, 2].max()) < 9.4
if st_trees and poles and buses and sets:
    allp = np.array([list(o.matrix_world.translation) for o in st_trees + poles + buses + sets])
    life["min_dist_street_route_m"] = round(float(street_level_dist(allp[:, 0], allp[:, 1]).min()), 2)
    life_ok = life_ok and float(street_level_dist(allp[:, 0], allp[:, 1]).min()) > 8.0
if cars:
    cz = np.array([float(o.matrix_world.translation.z) for o in cars])
    life["car_z_range"] = [round(float(cz.min()), 2), round(float(cz.max()), 2)]
    life_ok = life_ok and float(cz.min()) > -0.30 and float(cz.max()) < 0.02
check("city_street_life", life_ok, life)

# --------------------------------------------------------------------------
# nothing from the atoll / alpine / cliff sets leaks in
# --------------------------------------------------------------------------
atoll_only = [o.name for o in bpy.data.objects if o.name.startswith(("Palm_", "Coral_", "Fish_", "Shell_", "Villa_"))]
water_objs = [o.name for o in bpy.data.objects if o.name.startswith("Water_")]
water_mats = [m.name for m in bpy.data.materials if m.name.startswith("Water_")]
check("no_sea_beach_or_alpine_props", not atoll_only and not water_objs and not water_mats,
      dict(atoll_objects=atoll_only[:6], water_objects=water_objs, water_materials=water_mats))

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

if os.path.isfile(route_json):
    with open(route_json) as f:
        rt = json.load(f)
    GP = np.array(rt["centerline"], dtype=np.float64)
    want = np.stack([C[:, 0], C[:, 2], -C[:, 1]], axis=1)
    dev = float(np.abs(GP - want).max()) if len(GP) == len(want) else 1e9
    st = rt["start"]
    j0 = int(np.argmin(np.abs(cum - float(st["s"]))))
    s_dev = float(np.linalg.norm(np.array([st["x"], st["y"], st["z"]]) - want[j0]))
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
          dev < 0.02 and s_dev < 0.05 and abs(float(cum[j0]) - 70.0) < 0.2 and cp_dev < 0.05
          and "s" in st and "finish" not in rt and
          len(rt["checkpoints"]) == CHECKPOINT_COUNT == len(cp_idx) and rt["closed"] and
          abs(rt["length_m"] - hlen) < 2.0 and abs(rt["road_width_m"] - 12.0) < 0.01 and spawn_ok and
          (not spw or abs(spawn_back - 8.0) < 0.25),
          dict(points=len(GP), axis_error_m=round(dev, 4), start_error_m=round(s_dev, 4),
               checkpoint_error_m=round(cp_dev, 4), checkpoints=len(rt["checkpoints"]),
               centerline_checkpoints=len(cp_idx), length_m=rt["length_m"],
               has_spawn=bool(spw), spawn_error_m=round(spawn_dev, 4),
               spawn_back_m=round(spawn_back, 2), spawn_yaw_ok=spawn_yaw_ok,
               has_finish=bool("finish" in rt)))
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
