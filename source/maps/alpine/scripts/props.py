"""Alpine props: granite boulders along the roadside cut and scattered on the slopes.

`reef_kit.rock_mesh` (smooth low-poly boulder, 528 tris) with the alpine `Rock_Granite`
material; every boulder is sunk into the ground so it reads as embedded rock rather than
a ball resting on the grass.
"""
import math
import os
import sys

import numpy as np

_LIB = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "lib"))
if _LIB not in sys.path:
    sys.path.insert(0, _LIB)

import blender_kit as C  # noqa: E402
import palette as P  # noqa: E402
import track_kit as K  # noqa: E402
from math_kit import Spacing, smoothstep  # noqa: E402
from reef_kit import rock_mesh  # noqa: E402

import layout as L  # noqa: E402

MAX_ROCKS = 190


def build_props(tr):
    m_rock = P.material("Rock_Granite")
    rng = np.random.default_rng(41)
    srcs = [C.mesh_data("Rock_%d" % (v + 1), *rock_mesh(rng, 1.0), mats=[m_rock], sharp_angle=58)
            for v in range(5)]
    info = {"rocks": 0, "buckets": {"verge": 0, "slope": 0}}
    sp = Spacing(2.5)
    dsm = tr.ds * L.SCALE

    def place(x, y, scale, bucket):
        if info["rocks"] >= MAX_ROCKS or not sp.ok(x, y, 2.0) or L.in_clear_zone(x, y, 0.8):
            return False
        h = float(L.terrain(x, y))
        sp.add(x, y)
        C.instance("Rock_%03d" % info["rocks"], srcs[int(rng.integers(0, len(srcs)))],
                   (x, y, h - 0.30 * scale), rot_z=rng.uniform(0.0, 6.283), scale=scale,
                   coll_name="Props")
        info["rocks"] += 1
        info["buckets"][bucket] += 1
        return True

    # a) roadside boulders: just past the guardrail on the uphill cut, sizes 0.5..1.4
    step_i = max(1, int(round(13.0 / dsm)))
    for i in range(0, tr.n, step_i):
        if info["rocks"] >= 100:
            break
        for side in (1, -1):
            if rng.random() < 0.50:
                continue
            lat = side * (float(tr.bar_off[i]) + rng.uniform(1.8, 5.0))
            fj = float(i) + rng.uniform(-0.3, 0.3)
            p = K.pts(tr, np.array([fj]), lat)[0]
            place(float(p[0]), float(p[1]), rng.uniform(0.55, 1.35), "verge")

    # b) slope boulders: random candidates on the valley walls, bigger and sparse
    tries = 0
    while info["rocks"] < MAX_ROCKS and tries < 4000:
        tries += 1
        x = rng.uniform(-760.0, 760.0)
        y = rng.uniform(-640.0, 640.0)
        dist, idx, la = tr.query(np.array([x]), np.array([y]))
        if float(dist[0]) < float(tr.clear_l[idx[0]] if la[0] > 0 else tr.clear_r[idx[0]]) + 2.5:
            continue
        si = L.slope_info(np.array([x]), np.array([y]))
        if float(si["grade"][0]) > 0.9:
            continue
        scale = rng.uniform(0.8, 2.8) * (1.0 - 0.5 * smoothstep(0.45, 0.9, float(si["grade"][0])))
        place(x, y, scale, "slope")

    info["rock_source_meshes"] = 5
    info["rock_tri_per_mesh"] = 528
    return info
