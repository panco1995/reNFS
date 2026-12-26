"""Object inventory dump shared by model maps (`objects.json` next to the .blend).

Extracted from source/maps/<id>/scripts/inventory.py, which used to be the same 108-line
copy in all four maps.  Each map's `inventory.py` is now a thin shim:

    import inventory_kit
    if __name__ == "__main__":
        inventory_kit.main(ROOT, "source/maps/<id>/scripts/inventory.py")

Read-only on the .blend.  Families are grouped by object-name prefix (trailing numbers
stripped, with a few explicit rules for the gantry / distance-board families).
`generated_by` stays the map's own script path so the committed objects.json is unchanged.
"""
import json
import os
import re

import bpy


def tri_count(me):
    return sum(len(p.vertices) - 2 for p in me.polygons)


def family(name):
    if name.startswith("Sign_Gantry_"):
        if name.endswith("_Banner"):
            return "Sign_Gantry_Banner"
        if name.endswith("_Hang"):
            return "Sign_Gantry_Hang"
        return "Sign_Gantry"
    if name.startswith("Sign_Dist_"):
        return "Sign_Dist"
    if name.startswith("Pit_Door_Num_"):
        return "Pit_Door_Num"
    return re.sub(r"_\d+$", "", name)


def build(map_dir, generated_by):
    """Build the inventory dict for the currently loaded .blend (no writes)."""
    repo = os.path.abspath(os.path.join(map_dir, "..", "..", ".."))
    fams = {}
    for ob in bpy.data.objects:
        key = family(ob.name)
        d = fams.setdefault(key, {
            "count": 0, "types": set(), "collections": set(), "materials": set(),
            "unique_meshes": set(), "tris_total": 0, "examples": [],
        })
        d["count"] += 1
        d["types"].add(ob.type)
        for c in ob.users_collection:
            d["collections"].add(c.name)
        if len(d["examples"]) < 3:
            d["examples"].append(ob.name)
        if ob.type == "MESH" and ob.data is not None:
            me = ob.data
            d["unique_meshes"].add(me.name)
            d["tris_total"] += tri_count(me)
            for m in me.materials:
                if m is not None:
                    d["materials"].add(m.name)

    families = {}
    for k in sorted(fams):
        d = fams[k]
        families[k] = {
            "count": d["count"],
            "types": sorted(d["types"]),
            "collections": sorted(d["collections"]),
            "unique_meshes": len(d["unique_meshes"]),
            "mesh_names": sorted(d["unique_meshes"])[:24],
            "tris_total": int(d["tris_total"]),
            "materials": sorted(d["materials"]),
            "examples": d["examples"],
        }

    meshes = [o for o in bpy.data.objects if o.type == "MESH" and not o.name.startswith("COL_")]
    cols = [o for o in bpy.data.objects if o.type == "MESH" and o.name.startswith("COL_")]
    uniq = {}
    for o in meshes:
        uniq[o.data.name] = tri_count(o.data)

    return dict(
        map=os.path.basename(map_dir),
        generated_by=generated_by,
        blend=os.path.relpath(bpy.data.filepath, repo) if bpy.data.filepath else "",
        totals=dict(
            objects=len(bpy.data.objects),
            mesh_objects=len(meshes),
            unique_meshes=len(uniq),
            unique_tris=int(sum(uniq.values())),
            instanced_tris=int(sum(tri_count(o.data) for o in meshes)),
            collision_tris=int(sum(tri_count(o.data) for o in cols)),
            materials=len(bpy.data.materials),
            families=len(families),
        ),
        collections={c.name: len(c.all_objects) for c in bpy.context.scene.collection.children},
        materials=sorted(m.name for m in bpy.data.materials),
        families=families,
    )


def main(map_dir, generated_by):
    """Write `<map_dir>/objects.json` and print the per-family summary."""
    out = os.path.join(map_dir, "objects.json")
    data = build(map_dir, generated_by)
    with open(out, "w") as f:
        json.dump(data, f, indent=1, ensure_ascii=False)
    families = data["families"]
    print("[inventory] %d objects / %d families / %d materials -> %s" % (
        len(bpy.data.objects), len(families), len(bpy.data.materials), out))
    for k, v in families.items():
        print("  %-28s %5d  %8d tris  %2d meshes  %s" % (
            k, v["count"], v["tris_total"], v["unique_meshes"], ",".join(v["collections"])))
