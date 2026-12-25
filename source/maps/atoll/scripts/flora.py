"""Atoll vegetation placement: three coconut-palm poses and low coastal shrubs.

Mesh generators (palm / shrub / wind weights) live in source/maps/lib/flora_kit.py,
spacing in math_kit.Spacing, materials in the shared palette.  This module only decides
where plants go for the atoll layout.
"""
import math

import numpy as np

import common as C
import layout as L
import palette as P
import track as T
from flora_kit import palm_mesh, shrub_mesh, plant_data
from math_kit import Spacing


# Mesh generators live in source/maps/lib/flora_kit.py.


# --------------------------------------------------------------------------
# Placement
# --------------------------------------------------------------------------
def grove_sections(tr, max_gap_m=100.0):
    """Sample ranges where consecutive corners turn opposite ways with a short gap: the S-bends
    that get a dense coconut grove on both sides."""
    dsf = tr.ds * L.SCALE
    corners = T.corner_list(tr, thr=1.0 / (120.0 / L.SCALE))
    out = []
    group = [corners[0]] if corners else []
    for prev, cur in zip(corners[:-1], corners[1:]):
        gap = (int(cur[0]) - int(prev[1])) * dsf
        if prev[2] != cur[2] and gap <= max_gap_m:
            group.append(cur)
        else:
            if len(group) >= 2:
                out.append((int(group[0][0]), int(group[-1][1])))
            group = [cur]
    if len(group) >= 2:
        out.append((int(group[0][0]), int(group[-1][1])))
    return out


def build_flora(tr):
    S = L.SCALE
    m_trunk = P.material("Palm_Trunk")
    m_leaf = P.material("Palm_Frond")
    m_coco = P.material("Palm_Coconut")
    m_shrub = P.material("Shrub_Leaf")
    m_stem = P.material("Shrub_Stem")

    # three poses x two seed variants; pose 0 upright, 1 leaning, 2 young
    poses = [dict(height=11.5, lean=0.07, fronds=20, frond_len=4.4, upright=0.0),
             dict(height=9.8, lean=0.52, fronds=18, frond_len=4.1, upright=0.0),
             dict(height=6.4, lean=0.16, fronds=16, frond_len=3.7, upright=0.9)]
    palm_src = []
    for pi, pose in enumerate(poses):
        for v in range(2):
            rng = np.random.default_rng(100 + pi * 10 + v)
            palm_src.append(plant_data("Palm_Pose%d_%d" % (pi + 1, v + 1), palm_mesh(rng, **pose),
                                        [m_trunk, m_leaf, m_coco]))
    shrub_src = []
    for v in range(4):
        rng = np.random.default_rng(200 + v)
        shrub_src.append(plant_data("Shrub_%d" % (v + 1), shrub_mesh(rng, radius=1.1 + 0.35 * v, height=0.9 + 0.25 * v,
                                                                    leaves=60 + 15 * v), [m_shrub, m_stem]))

    rng = np.random.default_rng(5)
    sp = Spacing(5.0)
    info = {"palms": 0, "palms_by_pose": [0, 0, 0], "shrubs": 0, "grove_sections": []}
    MAX_PALMS, MAX_SHRUBS = 620, 900          # keeps the instanced triangle budget sane
    limit = [MAX_PALMS]                       # cumulative cap, raised pass by pass

    def corridor_ok(x, y, margin):
        dist, idx, la = tr.query(np.array([x]), np.array([y]))
        clear = np.where(la > 0, tr.clear_l[idx], tr.clear_r[idx])
        return float(dist[0]) > float(clear[0]) + margin, float(la[0])

    # extra distance a palm needs from the graded corridor: measured crown reach (trunk lean +
    # longest frond, at the largest instance scale) minus the 2.5 m the corridor already gives
    reach = {0: 3.0, 1: 7.6, 2: 2.6}

    def place_palm(x, y, pose=None, rot=None, min_h=0.8):
        if info["palms"] >= limit[0]:
            return False
        h = float(L.terrain(x, y))
        if h < min_h:
            return False
        if pose is None:
            pose = int(rng.choice([0, 1, 2], p=[0.55, 0.22, 0.23]))
        if not corridor_ok(x, y, reach[pose])[0]:  # crown must stay clear of the driving line
            return False
        if not sp.ok(x, y, 4.5):
            return False
        if rot is None:
            rot = rng.uniform(0, 2 * math.pi)
        C.instance("Palm_%03d" % info["palms"], palm_src[pose * 2 + int(rng.integers(0, 2))], (x, y, h - 0.06),
                   rot_z=rot, scale=rng.uniform(0.86, 1.14), coll_name="Vegetation")
        sp.add(x, y)
        info["palms"] += 1
        info["palms_by_pose"][pose] += 1
        return True

    ax, ay = L.ISLAND["a"] * S, L.ISLAND["b"] * S

    # a) S-bend groves: dense palms on both sides, the "coconut grove" sections of the lap
    limit[0] = 150                                 # a) S-bend groves
    grove = np.zeros(tr.n, dtype=bool)
    for (a, b) in grove_sections(tr):
        grove[np.arange(a - 6, b + 7) % tr.n] = True
        info["grove_sections"].append([round(a * tr.ds * S, 1), round(b * tr.ds * S, 1)])
    for i in range(0, tr.n, 3):
        if not grove[i] or tr.deck_f[i] > 0.05:
            continue
        for side in (1, -1):
            for _ in range(3):
                lat = side * rng.uniform(11.5, 30.0)
                p = T.pts(tr, np.array([float(i)]), lat)[0]
                ok, _ = corridor_ok(p[0], p[1], 2.5)
                if ok:
                    place_palm(p[0], p[1], pose=int(rng.choice([0, 1, 2], p=[0.45, 0.35, 0.20])))

    # b) track corridor
    limit[0] = 340
    for i in range(0, tr.n, 8):
        if tr.deck_f[i] > 0.05:
            continue
        for side in (1, -1):
            for _ in range(2):
                lat = side * rng.uniform(11.5, 34.0)
                p = T.pts(tr, np.array([float(i)]), lat)[0]
                ok, _ = corridor_ok(p[0], p[1], 2.5)
                if ok and L.fbm2(p[0] / 70.0, p[1] / 70.0, seed=77, octaves=2) > -0.2:
                    place_palm(p[0], p[1])
    # c) island interior groves
    limit[0] = 520
    for _ in range(600):
        x = rng.uniform(-ax, ax)
        y = rng.uniform(-ay, ay)
        ti = L.terrain_info(x, y)
        if ti["shore"] < 42.0 or ti["h"] < 1.6:
            continue
        ok, _ = corridor_ok(x, y, 4.0)
        if ok and L.fbm2(x / 85.0, y / 85.0, seed=78, octaves=2) > 0.02:
            place_palm(x, y)
    # d) beach fringe: leaning palms reaching towards the water
    limit[0] = MAX_PALMS
    for _ in range(1000):
        x = rng.uniform(-ax - 20.0, ax + 20.0)
        y = rng.uniform(-ay - 20.0, ay + 20.0)
        ti = L.terrain_info(x, y)
        if not (14.0 < ti["shore"] < 42.0):
            continue
        ok, _ = corridor_ok(x, y, 4.0)
        if not ok or rng.random() > 0.3:
            continue
        gx = float(L.shore_dist(x + 2.0, y) - L.shore_dist(x - 2.0, y))
        gy = float(L.shore_dist(x, y + 2.0) - L.shore_dist(x, y - 2.0))
        rot = math.atan2(-gy, -gx) + rng.normal(0, 0.3)
        place_palm(x, y, pose=1 if rng.random() < 0.7 else 0, rot=rot, min_h=0.7)

    # shrubs
    ssp = Spacing(2.0)
    shrub_limit = [350]

    def place_shrub(x, y):
        if info["shrubs"] >= shrub_limit[0]:
            return
        h = float(L.terrain(x, y))
        if h < 0.9 or not ssp.ok(x, y, 1.6):
            return
        ssp.add(x, y)
        C.instance("Shrub_%03d" % info["shrubs"], shrub_src[int(rng.integers(0, len(shrub_src)))], (x, y, h - 0.05),
                   rot_z=rng.uniform(0, 6.283), scale=rng.uniform(0.7, 1.35), coll_name="Vegetation")
        info["shrubs"] += 1

    for i in range(0, tr.n, 3):
        if tr.deck_f[i] > 0.05:
            continue
        for side in (1, -1):
            if rng.random() > 0.5:
                continue
            base = float(tr.clear_l[i] if side > 0 else tr.clear_r[i])
            lat = side * (base + rng.uniform(1.6, 7.0))
            p = T.pts(tr, np.array([float(i)]), lat)[0]
            place_shrub(p[0], p[1])
    shrub_limit[0] = MAX_SHRUBS
    for _ in range(2200):
        x = rng.uniform(-ax - 10.0, ax + 10.0)
        y = rng.uniform(-ay - 10.0, ay + 10.0)
        ti = L.terrain_info(x, y)
        if ti["shore"] < 30.0 or ti["veg"] < 0.3:
            continue
        ok, _ = corridor_ok(x, y, 2.5)
        if ok and L.fbm2(x / 40.0, y / 40.0, seed=79, octaves=2) > -0.05:
            place_shrub(x, y)
    info["palm_source_meshes"] = len(palm_src)
    info["shrub_source_meshes"] = len(shrub_src)
    return info
