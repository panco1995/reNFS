"""Dump an object inventory of the delivered map .blend as objects.json.

    blender -b source/maps/alpine/alpine.blend --python source/maps/alpine/scripts/inventory.py

Read-only on the .blend.  Families are grouped by object-name prefix (trailing numbers
stripped, with a few explicit rules for the gantry / distance-board families).
"""
import json
import os
import re

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
REPO = os.path.abspath(os.path.join(ROOT, "..", "..", ".."))
OUT = os.path.join(ROOT, "objects.json")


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


def main():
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

    data = dict(
        map=os.path.basename(ROOT),
        generated_by="source/maps/alpine/scripts/inventory.py",
        blend=os.path.relpath(bpy.data.filepath, REPO) if bpy.data.filepath else "",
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
    with open(OUT, "w") as f:
        json.dump(data, f, indent=1, ensure_ascii=False)
    print("[inventory] %d objects / %d families / %d materials -> %s" % (
        len(bpy.data.objects), len(families), len(bpy.data.materials), OUT))
    for k, v in families.items():
        print("  %-28s %5d  %8d tris  %2d meshes  %s" % (
            k, v["count"], v["tris_total"], v["unique_meshes"], ",".join(v["collections"])))


if __name__ == "__main__":
    main()
