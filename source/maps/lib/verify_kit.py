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
