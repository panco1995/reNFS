"""Acceptance-check framework shared by model maps.

Extracted from source/maps/atoll/scripts/verify.py: PASS/FAIL printing, report JSON schema
(`{passed, failed, checks}`) and the mesh / nearest-point helpers.  Map-specific checks stay
in the map's verify.py.
"""
import json

import numpy as np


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
