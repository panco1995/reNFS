"""Build the from-scratch Porsche 996 Turbo (NFS5 widebody, Lapis Blue) in Blender.

Run from the asset directory:
  /Applications/Blender.app/Contents/MacOS/Blender -b --python source/scripts/build_996.py

Environment variables:
  NFS996_STAGE=preview  fast 4-view previews in ./preview
  NFS996_STAGE=full     build, save .blend, write manifests (default)
  NFS996_RENDER=1       with full: render the four delivery views in ./renders
  NFS996_SAMPLES=96     Cycles samples for delivery renders

Reference policy: reference/996 is used only for LOD1 non-damaged bounding-box
measurements (wheel centres, axle positions, overall proportions, key part
positions). No OBJ, MTL or texture from the reference directory is imported.
No brand logo, crest, badge or lettering is modelled anywhere on the car.
"""
import bpy
import os
import sys
import csv
import math
import time
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
SOURCE_DIR = os.path.dirname(HERE)          # .../996_turbo/source
ASSET_DIR = os.path.dirname(SOURCE_DIR)     # .../996_turbo
PREVIEW_DIR = os.path.join(ASSET_DIR, "preview")
RENDER_DIR = os.path.join(ASSET_DIR, "renders")
DOCS_DIR = os.path.join(ASSET_DIR, "docs")
EXPORT_DIR = os.path.join(ASSET_DIR, "exports")
BLEND_PATH = os.path.join(SOURCE_DIR, "Porsche_996_Turbo.blend")
MANIFEST_MD = os.path.join(DOCS_DIR, "PARTS_MANIFEST.md")
MANIFEST_CSV = os.path.join(DOCS_DIR, "parts_manifest.csv")

import lib
from lib import COL
import materials
import body as body_mod
import details
import interior
import wheels as wheels_mod
import studio as studio_mod

STAGE = os.environ.get("NFS996_STAGE", "full")
SAMPLES = int(os.environ.get("NFS996_SAMPLES", "96"))


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for c in list(bpy.data.collections):
        bpy.data.collections.remove(c)
    for m in list(bpy.data.meshes):
        bpy.data.meshes.remove(m)
    for m in list(bpy.data.materials):
        bpy.data.materials.remove(m)


def setup_collections():
    scene = bpy.context.scene
    root = bpy.data.collections.new("Porsche_996_Turbo")
    scene.collection.children.link(root)
    COL["root"] = root

    def child(key, name, parent="root"):
        c = bpy.data.collections.new(name)
        (parent if not isinstance(parent, str) else COL[parent]).children.link(c)
        COL[key] = c
        return c

    child("body", "01_Body_Shell")
    child("glass", "02_Glazing")
    child("trim", "03_Trim_And_Seals")
    child("aero", "04_Aero_And_Vents")
    child("lights", "05_Lighting")
    child("mirrors", "06_Mirrors")
    child("wheels", "07_Wheels")
    for tag in ("FL", "FR", "RL", "RR"):
        child(tag.lower(), f"Wheel_{tag}", "wheels")
    child("interior", "08_Interior")
    child("chassis", "09_Chassis_And_Undertray")
    child("exhaust", "10_Exhaust")
    child("wing", "11_Rear_Wing")
    child("front", "12_Front_Bumper_And_Lip")
    child("diffuser", "13_Rear_Diffuser")

    studio = bpy.data.collections.new("STUDIO")
    scene.collection.children.link(studio)
    COL["studio"] = studio
    return root


def iter_collection_tree(col, path=None):
    """Yield (collection, path_of_collection_names, objects_directly_in_col)."""
    path = (path or []) + [col.name]
    yield col, path, list(col.objects)
    for ch in col.children:
        yield from iter_collection_tree(ch, path)


def model_stats(root):
    objs = []
    for col, path, direct in iter_collection_tree(root):
        for o in direct:
            objs.append((col, path, o))
    pts = []
    tris = 0
    for col, path, o in objs:
        if o.type == "MESH":
            for c in o.bound_box:
                pts.append(o.matrix_world @ Vector(c))
            o.data.calc_loop_triangles()
            tris += len(o.data.loop_triangles)
    mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return objs, mn, mx, tris


def write_manifest(root, cams):
    objs, mn, mx, tris = model_stats(root)
    size = mx - mn
    type_count = {}
    for col, path, o in objs:
        type_count[o.type] = type_count.get(o.type, 0) + 1
    part_count = sum(1 for col, path, o in objs if o.type != "EMPTY")

    # --- CSV: every object ---------------------------------------------------
    with open(MANIFEST_CSV, "w", newline="", encoding="utf-8-sig") as f:
        w = csv.writer(f)
        w.writerow(["group", "collection", "object", "type", "parent", "materials",
                    "polygons", "triangles", "length_m", "width_m", "height_m"])
        for col, path, o in sorted(objs, key=lambda r: ("/".join(r[1]), r[2].name)):
            group = path[1] if len(path) > 1 else path[0]
            mats = ""
            polys = tris_o = 0
            dims = ("", "", "")
            if o.type == "MESH":
                mats = "; ".join(m.name for m in o.data.materials if m)
                polys = len(o.data.polygons)
                o.data.calc_loop_triangles()
                tris_o = len(o.data.loop_triangles)
                d = o.dimensions
                dims = (f"{d.x:.4f}", f"{d.y:.4f}", f"{d.z:.4f}")
            elif o.type in ("FONT", "CURVE"):
                mats = "; ".join(m.name for m in o.data.materials if m)
            w.writerow([group, col.name, o.name, o.type, o.parent.name if o.parent else "",
                        mats, polys, tris_o, *dims])

    # --- Markdown: summary + grouped listing --------------------------------
    lines = []
    lines.append("# Porsche 996 Turbo (NFS5 widebody, Lapis Blue) — Parts Manifest\n")
    lines.append("Built from scratch in Blender from procedural meshes and procedural PBR materials. "
                 "`reference/996` was used only as a measurement reference (LOD1, non-damaged Turbo "
                 "widebody shell); no OBJ/MTL/texture from the reference directory is present in the scene. "
                 "**No brand logo, crest, badge or lettering is modelled anywhere** (blank hood, blank "
                 "wheels, plain centre caps, no plate text).\n")
    lines.append("## Overall check\n")
    lines.append(f"- Overall bounding box (model only, including mirrors and wing): "
                 f"**{size.x:.3f} m (W) × {size.y:.3f} m (L) × {size.z:.3f} m (H)** "
                 f"(reference Turbo bbox 1.951 × 4.436 × 1.276 m)")
    lines.append(f"- X range: {mn.x:.4f} … {mx.x:.4f} m; Y range: {mn.y:.4f} … {mx.y:.4f} m "
                 f"(front = −Y); Z range: {mn.z:.4f} … {mx.z:.4f} m (tyres on Z = 0)")
    lines.append("- Wheelbase: 2.360 m (front axle Y = −1.187 m, rear axle Y = +1.173 m); "
                 "tyre R = 0.315 m; front 235 mm / rear 305 mm wide; wheel centres X = ±0.7420 m "
                 "(front, track 1.484 m) and ±0.7500 m (rear, track 1.500 m).")
    lines.append(f"- Object totals in `Porsche_996_Turbo`: **{part_count} parts** "
                 f"({', '.join(f'{v} {k}' for k, v in sorted(type_count.items()))}), "
                 f"**{tris:,} triangles** after modifiers.\n")
    lines.append("## Collections\n")
    lines.append("| Collection | Objects (incl. empties) | Mesh | Curve | Font | Empty | Triangles |")
    lines.append("|---|---:|---:|---:|---:|---:|---:|")
    totals = {"n": 0, "MESH": 0, "CURVE": 0, "FONT": 0, "EMPTY": 0, "tris": 0}
    for top in root.children:
        counts = {}
        tr = 0
        n = 0
        for c2, p2, direct2 in iter_collection_tree(top):
            for o in direct2:
                n += 1
                counts[o.type] = counts.get(o.type, 0) + 1
                if o.type == "MESH":
                    o.data.calc_loop_triangles()
                    tr += len(o.data.loop_triangles)
        totals["n"] += n
        totals["tris"] += tr
        for k in ("MESH", "CURVE", "FONT", "EMPTY"):
            totals[k] += counts.get(k, 0)
        lines.append(f"| {top.name} | {n} | {counts.get('MESH', 0)} | {counts.get('CURVE', 0)} | "
                     f"{counts.get('FONT', 0)} | {counts.get('EMPTY', 0)} | {tr:,} |")
    lines.append(f"| **Total** | **{totals['n']}** | **{totals['MESH']}** | **{totals['CURVE']}** | "
                 f"**{totals['FONT']}** | **{totals['EMPTY']}** | **{totals['tris']:,}** |")
    lines.append("\n### Wheel assemblies (independent, parented to `Wheel_xx_Root` empties)\n")
    lines.append("Each of the four wheel collections contains 14 mesh parts: `Tire`, two `SidewallBead` rings "
                 "(I/O), `RimBarrel`, `RimBarrel_Back`, `RimLip`, `Spokes` (10 blades in 5 twin pairs, "
                 "'Turbo Twist' style), `Hub`, `CenterCap` (blank, no crest), `LugBolts` (5), `BrakeDisc`, "
                 "`BrakeDisc_Drilled`, `BrakeHat`, `BrakeCaliper`.\n")
    lines.append("## Objects by collection\n")
    for top in root.children:
        lines.append(f"### {top.name}\n")
        lines.append("| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |")
        lines.append("|---|---|---|---|---:|---|")
        for c2, p2, direct2 in iter_collection_tree(top):
            for o in sorted(direct2, key=lambda x: x.name):
                label = f"{c2.name} / {o.name}" if c2 is not top else o.name
                if o.type == "MESH":
                    mats = ", ".join(m.name for m in o.data.materials if m)
                    d = o.dimensions
                    lines.append(f"| `{label}` | Mesh | {o.parent.name if o.parent else '—'} | {mats} | "
                                 f"{len(o.data.polygons)} | {d.x:.3f}×{d.y:.3f}×{d.z:.3f} |")
                elif o.type in ("FONT", "CURVE"):
                    mats = ", ".join(m.name for m in o.data.materials if m)
                    kind = "Text" if o.type == "FONT" else "Curve"
                    lines.append(f"| `{label}` | {kind} | {o.parent.name if o.parent else '—'} | {mats} | — | — |")
                else:
                    lines.append(f"| `{label}` | {o.type} | — | — | — | — |")
        lines.append("")
    lines.append("## Studio (not part of the car, collection `STUDIO`)\n")
    s_objs = sorted(bpy.data.collections["STUDIO"].all_objects, key=lambda o: o.name)
    lines.append(", ".join(f"`{o.name}`" for o in s_objs) + ".\n")
    lines.append("Cameras: `CAM_01_Front34` (85 mm, 3/4 front-left), `CAM_02_Rear34` (85 mm, 3/4 rear-right), "
                 "`CAM_03_SideOrtho`, `CAM_04_TopOrtho`. Renderer: Cycles, AgX Medium High Contrast, "
                 f"{SAMPLES} samples + OIDN denoise.\n")
    with open(MANIFEST_MD, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))
    return mn, mx, size, part_count, type_count, tris


def add_readme_datablock():
    txt = bpy.data.texts.new("README_996.txt")
    txt.write("""PORSCHE 996 TURBO (NFS5 widebody, Lapis Blue) - from-scratch procedural rebuild
===========================================================================
Units: metres. Axes: +X = car left (L), -X = car right (R), -Y = front, +Z = up. Ground plane Z = 0.
Wheelbase 2.360 m; tyres on Z = 0; overall ~1.95 x 4.44 x 1.28 m.

Source policy
  reference/996 was used for LOD1 non-damaged bounding-box measurements only
  (wheel centres, arches, overall proportions, key part positions). No reference
  OBJ/MTL/texture mesh is imported here. Every mesh below is built from
  Python-generated vertices / curves plus procedural PBR shaders.

No brand marks
  No crest, badge, model name, engine lettering, plate text or wheel-cap logo
  exists anywhere in this file. Hood is blank, centre caps are blank alloy
  discs, steering wheel pad is plain leather.

Collections (under Porsche_996_Turbo)
  01_Body_Shell                 Body_Shell, Canopy_RoofAndPillars
  02_Glazing                    Windshield_Glass, SideWindow_L/R_Glass, RearWindow_Glass
  03_Trim_And_Seals             windscreen/side/rear seals, door seams, handles, fuel door, wipers
  04_Aero_And_Vents             side skirts, Turbo side intakes, engine lid grille
  05_Lighting                   teardrop headlights (lens/housing/twin lamps), tail lights, markers
  06_Mirrors                    painted teardrop housings, black bezels, mirror glass, stalks
  07_Wheels/Wheel_FL|FR|RL|RR   each wheel has a Root empty + 14 mesh parts
  08_Interior                   dash, five-dial cluster, steering wheel, seats, console, door cards
  09_Chassis_And_Undertray      undertray, side rails, wheel-well liners/backs
  10_Exhaust                    twin round tips, throats, pipes, hangers
  11_Rear_Wing                  fixed Turbo blade, endplates, uprights, feet, brake light
  12_Front_Bumper_And_Lip       three lower intakes, slats, front lip, side markers
  13_Rear_Diffuser              valance, diffuser lip, 5 fins, reflectors

Editability tips
  * Each wheel can be moved/rotated as a unit through Wheel_xx_Root (origin at hub centre).
  * Body_Shell is a watertight lofted shell with cockpit tub and four wheel arches cut
    by exact booleans, then bevelled; paint is a clear-coated procedural Lapis Blue metallic.
  * Materials live in the Materials tab: Paint_LapisBlue_Metallic, Glass_Windscreen /
    Glass_Tinted_Auto, Headlight_ClearLens, TailLight_Red/Amber/Clear, Tire_Rubber,
    Rim_Silver, Chrome_Polished, Brake_Caliper_Red, Interior_Leather_Black,
    Interior_Alcantara_Charcoal, Interior_GaugeFace, etc.
  * Studio collection is separate: cyclic cyclorama, 6 softboxes, 4 named cameras.

See docs/PARTS_MANIFEST.md for the full per-object list with materials and sizes.
""")


def main():
    t0 = time.time()
    clear_scene()
    root = setup_collections()
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0
    scene.unit_settings.length_unit = "METERS"
    M = materials.build_materials()

    body = body_mod.build_body_shell(M)
    body_mod.build_canopy(M)
    bvh = body_mod.build_bvh(body)
    details.build_headlights(M, bvh)
    details.build_front(M, bvh)
    details.build_side_details(M, bvh)
    details.build_mirrors(M)
    details.build_engine_lid_and_wing(M, bvh)
    details.build_rear(M, bvh)
    details.build_plates(M)
    details.build_hood_seam(M, bvh)
    details.build_chassis(M)
    interior.build_all(M)
    wheels_mod.build_all_wheels(M)
    cams = studio_mod.build_studio(M)
    studio_mod.setup_cycles(samples=SAMPLES, res_scale=1.0)
    scene.render.resolution_x = cams["front34"]["res_x"]
    scene.render.resolution_y = cams["front34"]["res_y"]

    # metadata stored inside the .blend
    scene["nfs996_title"] = "Porsche 996 Turbo (NFS5 widebody, Lapis Blue) - from-scratch rebuild"
    scene["nfs996_units"] = "metres; +X left (L), -Y front, +Z up; tyres on Z=0"
    scene["nfs996_reference_policy"] = "reference/996 LOD1 non-damaged measurements only; no OBJ/textures imported"
    scene["nfs996_brand_marks"] = "none: no crest, badge, lettering, plate text or wheel cap logo"
    root["reference_used"] = "reference/996 LOD1 non-damaged Turbo widebody measurements only"
    root["axis_convention"] = "+X left (L), -X right (R), -Y front, +Z up, metres"
    root["brand_marks"] = "none (logo-free rebuild convention)"
    add_readme_datablock()

    os.makedirs(PREVIEW_DIR, exist_ok=True)
    os.makedirs(RENDER_DIR, exist_ok=True)
    os.makedirs(DOCS_DIR, exist_ok=True)
    os.makedirs(EXPORT_DIR, exist_ok=True)

    if STAGE == "preview":
        studio_mod.setup_cycles(samples=20, res_scale=0.56)
        for key, fn in (("front34", "preview_front34.png"), ("rear34", "preview_rear34.png"),
                        ("side", "preview_side.png"), ("top", "preview_top.png")):
            studio_mod.render_view(cams[key], os.path.join(PREVIEW_DIR, fn), res_scale=0.56, samples=20)
        studio_mod.setup_cycles(samples=SAMPLES, res_scale=1.0)
        scene.camera = cams["front34"]
        scene.render.filepath = "//../renders/01_front_three_quarter.png"
        bpy.ops.wm.save_as_mainfile(filepath=BLEND_PATH)
    else:
        mn, mx, size, part_count, type_count, tris = write_manifest(root, cams)
        print(f"MANIFEST: parts={part_count} tris={tris} size={tuple(round(v, 3) for v in size)}")
        scene.camera = cams["front34"]
        scene.render.filepath = "//../renders/01_front_three_quarter.png"
        bpy.ops.wm.save_as_mainfile(filepath=BLEND_PATH)
        if os.environ.get("NFS996_RENDER", "0") == "1":
            studio_mod.setup_cycles(samples=SAMPLES, res_scale=1.0)
            studio_mod.render_view(cams["front34"], os.path.join(RENDER_DIR, "01_front_three_quarter.png"),
                                   res_scale=1.0, samples=SAMPLES)
            studio_mod.render_view(cams["rear34"], os.path.join(RENDER_DIR, "02_rear_three_quarter.png"),
                                   res_scale=1.0, samples=SAMPLES)
            studio_mod.render_view(cams["side"], os.path.join(RENDER_DIR, "03_side_profile.png"),
                                   res_scale=1.0, samples=SAMPLES)
            studio_mod.render_view(cams["top"], os.path.join(RENDER_DIR, "04_top_plan.png"),
                                   res_scale=1.0, samples=SAMPLES)
            studio_mod.setup_cycles(samples=SAMPLES, res_scale=1.0)
            scene.camera = cams["front34"]
            rx, ry = cams["front34"].get("res_x"), cams["front34"].get("res_y")
            scene.render.resolution_x, scene.render.resolution_y = rx, ry
            scene.render.filepath = "//../renders/01_front_three_quarter.png"
            bpy.ops.wm.save_as_mainfile(filepath=BLEND_PATH)

    print(f"DONE in {time.time() - t0:.1f}s; objects={len(bpy.data.objects)}")


if __name__ == "__main__":
    main()
