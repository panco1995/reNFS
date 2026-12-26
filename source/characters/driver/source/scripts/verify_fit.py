"""Verify the posed driver against every vehicle cockpit.

For each car: open the vehicle .blend, append the driver rig, solve and apply
the pose, then check

  * helmet crown -> roof headroom                (hard)
  * shoulder -> wrist reach, grip error          (hard)
  * penetration depth of the driver into the car (hard above PENETRATION_TOL;
                                                  the seat is soft foam and the
                                                  steering rim is meant to be
                                                  gripped)
  * feet above the footwell floor                (hard)
  * torso back vs. backrest front face           (informational)

Run:
  /Applications/Blender.app/Contents/MacOS/Blender -b --python \
      source/characters/driver/source/scripts/verify_fit.py [-- car ...]
"""
import bpy
import math
import os
import sys

from mathutils import Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import lib
import poses

SOURCE_DIR = os.path.dirname(HERE)
DRIVER_BLEND = os.path.join(SOURCE_DIR, "Driver.blend")

# F40 had a relaxed 0.015 headroom limit; its driver compatibility is deferred
# since 2026-12-26 (see poses.py DEFERRED), so it is no longer checked here.
HEADROOM_MIN = {}
DEFAULT_HEADROOM_MIN = 0.030
SOFT_PREFIXES = ("Interior_Seat",)          # seat foam may swallow the driver
MAX_REACH = lib.ANTHRO["upper_arm"] + lib.ANTHRO["forearm"]
# Touching is not interfering: a shoe sole resting on the floor or a glove on
# the rim overlaps the car mesh without being inside it.  Only a penetration
# deeper than this counts as a hard interference.
PENETRATION_TOL = 0.003


def append_driver():
    with bpy.data.libraries.load(DRIVER_BLEND, link=False) as (src, dst):
        dst.objects = [n for n in src.objects if n in
                       ("Driver_Rig", "Driver_Body", "Driver_Helmet")]
    out = {}
    for o in dst.objects:
        bpy.context.scene.collection.objects.link(o)
        out[o.name] = o
    return out


def world_mesh(obj, dg):
    ev = obj.evaluated_get(dg)
    me = ev.to_mesh()
    mw = obj.matrix_world
    verts = [mw @ v.co for v in me.vertices]
    polys = [tuple(p.vertices) for p in me.polygons]
    ev.to_mesh_clear()
    return verts, polys


def bbox(verts):
    return (Vector([min(v[i] for v in verts) for i in range(3)]),
            Vector([max(v[i] for v in verts) for i in range(3)]))


def penetration(tree, pts):
    """Deepest point of `pts` inside the mesh behind `tree` (0 when all outside).

    Uses the nearest surface point and its face normal: a point on the outer
    side of the nearest face is outside, one behind it is inside.
    """
    depth = 0.0
    for p in pts:
        loc, nrm, _idx, dist = tree.find_nearest(p)
        if loc is None:
            continue
        if (p - loc).dot(nrm) < 0.0:
            depth = max(depth, dist)
    return depth


def check(key):
    geom = poses.read_cockpit(key)
    sc = bpy.context.scene
    objs = append_driver()
    rig = objs["Driver_Rig"]
    mats, info = poses.solve_pose(geom)
    poses.apply_pose(rig, mats)
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()

    body_v, body_p = world_mesh(objs["Driver_Body"], dg)
    helm_v, helm_p = world_mesh(objs["Driver_Helmet"], dg)
    all_v = body_v + helm_v
    lo, hi = bbox(all_v)
    hlo, hhi = bbox(helm_v)

    if os.environ.get("DRIVER_DEBUG"):
        for b in rig.pose.bones:
            h = rig.matrix_world @ b.head
            print(f"    bone {b.name:12s} head ({h.x:+.3f}, {h.y:+.3f}, {h.z:+.3f})")

    # probes must not see the driver itself
    for o in objs.values():
        o.hide_viewport = True
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    geom["floor_probe"] = poses.make_probes(sc, geom["seat_x"], info["hip"])["floor"]

    # roof above the helmet crown
    crown = Vector((info["hip"].x, (hlo.y + hhi.y) * 0.5, hi.z + 0.5))
    ok, loc, _n, _i, roof_obj, _m = sc.ray_cast(dg, crown, Vector((0, 0, -1)), distance=2.0)
    roof_z = loc.z if ok else None
    headroom = None if roof_z is None else roof_z - hi.z
    need = HEADROOM_MIN.get(key, DEFAULT_HEADROOM_MIN)

    # feet above the floor (same footprint rule as the solver: the heel rests
    # on the highest floor under the sole, not on the centre line)
    foot_floor = []
    for side in ("L", "R"):
        ank = info["ankle_" + side]
        fz = poses.floor_under(geom["floor_probe"], ank.x, ank.y)
        foot_floor.append(None if fz is None else ank.z - fz)

    for o in objs.values():
        o.hide_viewport = False
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()

    # overlaps against the car, classified by how deep the driver pokes in
    dtree = BVHTree.FromPolygons(all_v, body_p + helm_p)
    polys_all = body_p + helm_p
    hits = {}
    for o in bpy.data.objects:
        if o.type != "MESH" or o.name.startswith("Driver_"):
            continue
        if not (o.name.startswith("Interior_") or o.name.startswith("Body_")
                or o.name.startswith("Canopy_") or o.name.startswith("Roof")
                or o.name.startswith("SideGlass") or o.name.startswith("Windshield")):
            continue
        cs = [o.matrix_world @ Vector(c) for c in o.bound_box]
        olo = Vector([min(c[i] for c in cs) for i in range(3)])
        ohi = Vector([max(c[i] for c in cs) for i in range(3)])
        if any(olo[i] > hi[i] or ohi[i] < lo[i] for i in range(3)):
            continue
        verts, polys = world_mesh(o, dg)
        if not polys:
            continue
        otree = BVHTree.FromPolygons(verts, polys)
        pairs = dtree.overlap(otree)
        if not pairs:
            continue
        tris = sorted({di for di, _ci in pairs})
        pts = [all_v[i] for di in tris for i in polys_all[di]]
        pts += [sum((all_v[i] for i in polys_all[di]), Vector()) / len(polys_all[di])
                for di in tris]
        olo2, ohi2 = bbox(pts)
        hits[o.name] = (len(pairs), (olo2 + ohi2) * 0.5, olo2, ohi2,
                        penetration(otree, pts))

    soft = {k: v for k, v in hits.items() if k.startswith(SOFT_PREFIXES)}
    grip = {k: v for k, v in hits.items() if k == "Interior_SteeringWheel_Rim"}
    hard = {k: v for k, v in hits.items()
            if not k.startswith(SOFT_PREFIXES) and k != "Interior_SteeringWheel_Rim"
            and v[4] > PENETRATION_TOL}
    touch = {k: v for k, v in hits.items()
             if not k.startswith(SOFT_PREFIXES) and k != "Interior_SteeringWheel_Rim"
             and k not in hard}

    ok_head = headroom is not None and headroom >= need - 1e-6
    ok_reach = max(info["reach_L"], info["reach_R"]) <= MAX_REACH + 1e-6
    ok_grip = max(info["grip_err_L"], info["grip_err_R"]) <= 0.005
    ok_feet = all(f is not None and 0.03 <= f <= 0.16 for f in foot_floor)
    ok_hard = not hard

    print(f"=== {key}")
    print(f"  头盔顶 {hi.z:.3f}  顶棚 {roof_z if roof_z is None else round(roof_z, 3)} "
          f"({roof_obj.name if ok else '-'})  净空 {headroom:.3f} (需 ≥ {need:.3f})  "
          f"{'OK' if ok_head else 'FAIL'}")
    print(f"  肩→腕 L {info['reach_L']:.3f} / R {info['reach_R']:.3f} (上限 {MAX_REACH:.3f})  "
          f"握点误差 L {info['grip_err_L']:.4f} / R {info['grip_err_R']:.4f}  "
          f"{'OK' if ok_reach and ok_grip else 'FAIL'}")
    print(f"  脚踝离地 L {foot_floor[0] if foot_floor[0] is None else round(foot_floor[0], 3)} / "
          f"R {foot_floor[1] if foot_floor[1] is None else round(foot_floor[1], 3)}  "
          f"脚掌俯仰 L {info['foot_pitch_L']:.0f}° / R {info['foot_pitch_R']:.0f}°  "
          f"脚部超限 L {info['toe_over_L']:.3f} / R {info['toe_over_R']:.3f}  "
          f"{'OK' if ok_feet else 'FAIL'}")

    def fmt(d):
        return "无" if not d else ", ".join(
            f"{k}[{v[0]}面 y{v[2].y:+.2f}~{v[3].y:+.2f} z{v[2].z:+.2f}~{v[3].z:+.2f} "
            f"穿入{v[4] * 1000:.0f}mm]"
            for k, v in sorted(d.items()))

    print(f"  硬干涉(穿入>{PENETRATION_TOL * 1000:.0f}mm): {fmt(hard)}  "
          f"{'OK' if ok_hard else 'FAIL'}")
    print(f"  握持接触(预期): {fmt(grip)}")
    print(f"  贴靠接触(预期, 穿入≤{PENETRATION_TOL * 1000:.0f}mm): {fmt(touch)}")
    print(f"  座椅软接触: {fmt(soft)}")
    return ok_head and ok_reach and ok_grip and ok_feet and ok_hard


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    keys = argv or [k for k, _ in poses.CARS]
    results = {}
    for key in keys:
        results[key] = check(key)
    print("\n" + "  ".join(f"{k}:{'PASS' if v else 'FAIL'}" for k, v in results.items()))
    print("ALL PASS" if all(results.values()) else "HAS FAILURES")


if __name__ == "__main__":
    main()
