"""Cliff coastal rocks: shore sea stacks, sea-level skerries, verge boulders and slope
boulders — all `reef_kit.rock_mesh` boulders sharing the `Rock_Coast` material.

Buckets
  - `stack`   : tall sea stacks standing in the water 8..60 m off the cliff base (squashed
                in xy + stretched in z so they read as eroded columns, not pebbles)
  - `skerry`  : low skerries awash right at the waterline (half submerged)
  - `verge`   : roadside boulders on the mountain side of the guardrail
  - `slope`   : boulders scattered on the terraces / upper slope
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

MAX_ROCKS = 260
MAX_STACKS = 22
MAX_SKERRIES = 26


def build_props(tr):
    m_rock = P.material("Rock_Coast")
    rng = np.random.default_rng(57)
    srcs = [C.mesh_data("CoastRock_%d" % (v + 1), *rock_mesh(rng, 1.0), mats=[m_rock], sharp_angle=58)
            for v in range(5)]
    info = {"rocks": 0, "buckets": {"stack": 0, "skerry": 0, "verge": 0, "slope": 0}}
    sp = Spacing(3.0)
    dsm = tr.ds * L.SCALE
    sea = L.sea_sign(tr)

    def place(x, y, scale, bucket, z=None, squash=(1.0, 1.0, 1.0)):
        if info["rocks"] >= MAX_ROCKS or not sp.ok(x, y, 2.0) or L.in_clear_zone(x, y, 0.8):
            return False
        h = float(L.terrain(x, y)) if z is None else float(z)
        sp.add(x, y)
        sc = tuple(scale * s for s in squash)
        C.instance("CoastRock_%03d" % info["rocks"], srcs[int(rng.integers(0, len(srcs)))],
                   (x, y, h - 0.30 * sc[2]), rot_z=rng.uniform(0.0, 6.283), scale=sc,
                   coll_name="Props")
        info["rocks"] += 1
        info["buckets"][bucket] += 1
        return True

    # ---- a) sea stacks: tall columns in the water off the cliff base ----------
    def in_sea(x, y):
        return float(L.shore_v(x, y)) < -6.0

    tries = 0
    while info["buckets"]["stack"] < MAX_STACKS and tries < 3000:
        tries += 1
        # sample along the coastline west -> east, random distance out to sea
        x = float(rng.uniform(-640.0, 640.0))
        off = float(rng.uniform(14.0, 90.0))
        y = float(L.shore_y(x)) - off
        if not in_sea(x, y):
            continue
        # keep clear of the lighthouse rock (scenery places it at v ~ +4..8) and of
        # the stacks already standing: no rock closer than 26 m to the next stack
        rad = float(rng.uniform(4.2, 8.5))
        tall = float(rng.uniform(1.05, 1.75))
        sq = (float(rng.uniform(0.55, 0.8)), float(rng.uniform(0.55, 0.8)), tall)
        if not sp.ok(x, y, 24.0):                   # stacks stand well apart
            continue
        if not place(x, y, rad, "stack", z=-0.22 * rad * tall, squash=sq):
            continue

    # ---- b) low skerries awash at the waterline ------------------------------
    tries = 0
    while info["buckets"]["skerry"] < MAX_SKERRIES and tries < 2500:
        tries += 1
        x = float(rng.uniform(-620.0, 620.0))
        y = float(L.shore_y(x)) - float(rng.uniform(4.0, 26.0))
        if not in_sea(x, y):
            continue
        sc = float(rng.uniform(1.8, 4.4))
        place(x, y, sc, "skerry", z=-0.30 * sc, squash=(1.0, 1.0, float(rng.uniform(0.5, 0.8))))

    # ---- c) roadside boulders on the mountain side of the guardrail ----------
    step_i = max(1, int(round(13.0 / dsm)))
    for i in range(0, tr.n, step_i):
        if info["buckets"]["verge"] >= 110:
            break
        for side in (1, -1):
            if side != -int(sea[i]):
                continue                            # mountain side only (sea[i] flips at hairpins)
            if rng.random() < 0.55:
                continue
            lat = side * (float(tr.bar_off[i]) + rng.uniform(2.2, 5.4))
            fj = float(i) + rng.uniform(-0.3, 0.3)
            p = K.pts(tr, np.array([fj]), lat)[0]
            place(float(p[0]), float(p[1]), rng.uniform(0.55, 1.4), "verge")

    # ---- d) terrace / upper-slope boulders ----------------------------------
    tries = 0
    while info["rocks"] < MAX_ROCKS and tries < 5000:
        tries += 1
        x = float(rng.uniform(-820.0, 820.0))
        y = float(rng.uniform(-760.0, -180.0))
        if float(L.shore_v(x, y)) < 6.0:
            continue
        dist, idx, la = tr.query(np.array([x]), np.array([y]))
        if float(dist[0]) < float(tr.clear_l[idx[0]] if la[0] > 0 else tr.clear_r[idx[0]]) + 2.5:
            continue
        si = L.slope_info(np.array([x]), np.array([y]))
        if float(si["grade"][0]) > 0.95:
            continue
        scale = float(rng.uniform(0.8, 2.9) * (1.0 - 0.5 * smoothstep(0.45, 0.95, float(si["grade"][0]))))
        place(x, y, scale, "slope")

    info["rock_source_meshes"] = 5
    info["rock_tri_per_mesh"] = 528
    return info
