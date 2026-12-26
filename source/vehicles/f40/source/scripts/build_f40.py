"""Build the from-scratch Ferrari F40 (1987, logo-free) in Blender.

Run from the asset directory:
  /Applications/Blender.app/Contents/MacOS/Blender -b --python source/scripts/build_f40.py

Environment variables:
  F40_STAGE=preview  fast 4-view previews in ./preview
  F40_STAGE=full     build, save .blend, write manifests (default)
  F40_RENDER=1       with full: render the four delivery views in ./renders
  F40_SAMPLES=96     Cycles samples for delivery renders

Reference policy: the six-view reference sheet (4.374 x 1.985 x 1.120 m,
wheelbase 2.450 m; published F40 4.358 x 1.972 x 1.124 m; tracks 1.591 /
1.606 m) is used only for proportion and feature calibration. No OBJ, MTL or texture from any reference directory is
imported. No brand logo, crest, badge or lettering is modelled anywhere on
the car.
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
SOURCE_DIR = os.path.dirname(HERE)          # .../f40/source
ASSET_DIR = os.path.dirname(SOURCE_DIR)     # .../f40
PREVIEW_DIR = os.path.join(ASSET_DIR, "preview")
RENDER_DIR = os.path.join(ASSET_DIR, "renders")
DOCS_DIR = os.path.join(ASSET_DIR, "docs")
EXPORT_DIR = os.path.join(ASSET_DIR, "exports")
BLEND_PATH = os.path.join(SOURCE_DIR, "Ferrari_F40.blend")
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

STAGE = os.environ.get("F40_STAGE", "full")
SAMPLES = int(os.environ.get("F40_SAMPLES", "96"))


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
    root = bpy.data.collections.new("Ferrari_F40")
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
    lines.append("# Ferrari F40 (1987, logo-free) — Parts Manifest\n")
    lines.append("Built from scratch in Blender from procedural meshes and procedural PBR materials. "
                 "The reference six-view sheet (4.374 × 1.985 × 1.120 m, wheelbase 2.450 m, "
                 "tracks 1.591 / 1.606 m) was used for shape and proportion calibration; no OBJ/MTL/texture "
                 "from any reference directory is present in the scene. "
                 "**No brand logo, crest, badge or lettering is modelled anywhere** (blank hood, blank "
                 "wheels, plain centre caps, plain tail panel, no plate text).\n")
    lines.append("## Overall check\n")
    lines.append(f"- Overall bounding box (model only, including mirrors and wing): "
                 f"**{size.x:.3f} m (W) × {size.y:.3f} m (L) × {size.z:.3f} m (H)** "
                 f"(reference sheet 1.985 × 4.374 × 1.120 m; published F40 1.972 × 4.358 × 1.124 m)")
    lines.append(f"- X range: {mn.x:.4f} … {mx.x:.4f} m; Y range: {mn.y:.4f} … {mx.y:.4f} m "
                 f"(front = −Y); Z range: {mn.z:.4f} … {mx.z:.4f} m (tyres on Z = 0)")
    lines.append("- Wheelbase: 2.450 m (front axle Y = −1.143 m, rear axle Y = +1.307 m, per the sheet); "
                 "tyre R = 0.322 m front / 0.333 m rear; front 235 mm / rear 335 mm wide; "
                 "wheel centres X = ±0.7955 m (front, track 1.591 m) and ±0.8030 m (rear, track 1.606 m).")
    lines.append(f"- Object totals in `Ferrari_F40`: **{part_count} parts** "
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
                 "(I/O), `RimBarrel`, `RimBarrel_Back`, `RimLip`, `Spokes` (5 broad tapered star spokes), "
                 "`Hub`, `CenterCap` (blank, no crest), `LugBolts` (5), `BrakeDisc`, "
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
    txt = bpy.data.texts.new("README_F40.txt")
    txt.write("""FERRARI F40 (1987, logo-free) - from-scratch procedural rebuild
===========================================================================
Units: metres. Axes: +X = car left (L), -X = car right (R), -Y = front, +Z = up. Ground plane Z = 0.
Wheelbase 2.450 m; tyres on Z = 0; overall 1.985 x 4.374 x 1.120 m per the
six-view sheet (published F40: 1.972 x 4.358 x 1.124 m; tracks 1.591 / 1.606 m).
Front axle Y = -1.143 m, rear axle Y = +1.307 m.

Source policy
  Public published dimensions were used for proportion calibration only
  (overall length/width/height, wheelbase, tracks, wheel/tyre sizes). No
  reference OBJ/MTL/texture mesh is imported here. Every mesh below is built
  from Python-generated vertices / curves plus procedural PBR shaders.

No brand marks
  No crest, badge, model name, engine lettering, plate text or wheel-cap logo
  exists anywhere in this file. Hood is blank, centre caps are blank alloy
  discs, tail panel is plain dark mesh, steering wheel pad is plain leather.

Collections (under Ferrari_F40)
  01_Body_Shell                 Body_Shell, Door_L/R (+ Door_L/R_Hinge empties),
                                Canopy_RoofAndPillars
  02_Glazing                    Windshield_Glass, SideWindow_L/R_Glass, RearWindow_Glass
  03_Trim_And_Seals             windscreen/side/rear seals, door shut seams (hung on the
                                hinges), door handles, fuel door, wipers
  04_Aero_And_Vents             sill strips, two recessed triangular hood vents with slats,
                                engine lid louvre grille under the backlight
  05_Lighting                   raked rectangular headlights (lens/housing/twin square lamps),
                                4 round tail lamps (amber outer / red inner) + reverse lamps, side markers
  06_Mirrors                    painted rectangular housings, black bezels, mirror glass, stalks
  07_Wheels/Wheel_FL|FR|RL|RR   each wheel has a Root empty + 14 mesh parts
  08_Interior                   dash, two-dial binnacle, triple aux gauges, steering wheel, bucket seats,
                                console with open gate shifter, bulkhead, door cards
  09_Chassis_And_Undertray      undertray, side rails, wheel-well liners/backs
  10_Exhaust                    three central round tips (x = -0.10 / 0 / +0.10), throats, pipes, hangers
  11_Rear_Wing                  high blade carried by tall endplates (no inboard uprights)
  12_Front_Bumper_And_Lip       centre + side intakes, slats, chin splitter, side markers
  13_Rear_Diffuser              exhaust housing, diffuser lip, 5 fins, tail panels

Editability tips
  * Each wheel can be moved/rotated as a unit through Wheel_xx_Root (origin at hub centre).
  * Each door is a separate panel (Door_L / Door_R) parented to Door_xx_Hinge on the front
    edge; rotate the hinge empty about Z to swing it open (the seam curves and handle
    follow).  The door apertures and the two hood vent pockets are cut out of Body_Shell
    by exact booleans.
  * Body_Shell is a watertight lofted shell with cockpit tub, four wheel arches and two
    hood vent pockets cut by exact booleans, then bevelled; paint is a clear-coated
    procedural Rosso Corsa red.
  * Materials live in the Materials tab: Paint_RossoCorsa, Glass_Windscreen /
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
    body_mod.build_doors(M, bvh)
    details.build_headlights(M, bvh)
    details.build_front(M, bvh)
    details.build_side_details(M, bvh)
    details.build_mirrors(M)
    details.build_engine_lid_and_wing(M, bvh)
    details.build_rear(M, bvh)
    details.build_plates(M, bvh)
    details.build_hood_seam(M, bvh)
    details.build_hood_vents(M, bvh)
    details.build_chassis(M)
    interior.build_all(M)
    wheels_mod.build_all_wheels(M)
    cams = studio_mod.build_studio(M)
    studio_mod.setup_cycles(samples=SAMPLES, res_scale=1.0)
    scene.render.resolution_x = cams["front34"]["res_x"]
    scene.render.resolution_y = cams["front34"]["res_y"]

    # metadata stored inside the .blend
    scene["f40_title"] = "Ferrari F40 (1987, logo-free) - from-scratch rebuild"
    scene["f40_units"] = "metres; +X left (L), -Y front, +Z up; tyres on Z=0"
    scene["f40_reference_policy"] = "six-view sheet (4.374x1.985x1.120 m, wheelbase 2.450 m) + published F40 dimensions only; no OBJ/textures imported"
    scene["f40_brand_marks"] = "none: no crest, badge, lettering, plate text or wheel cap logo"
    root["reference_used"] = "six-view reference sheet and published F40 dimensions / wheelbase / track figures only"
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
        if os.environ.get("F40_RENDER", "0") == "1":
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
