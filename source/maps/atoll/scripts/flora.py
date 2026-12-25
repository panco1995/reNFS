"""Atoll vegetation placement: orderly avenues, plantation rows and coastal bands.

Mesh generators (palm / tree / banana / pandanus / shrub / grass + wind weights) live in
source/maps/lib/flora_kit.py, spacing in math_kit.Spacing, materials in the shared
palette.  This module only decides where plants go for the atoll layout.

Layout language (all regular so the island reads planted, not randomly sprinkled):
  - along the track: one palm avenue line on each side (fixed lateral offset, ~13 m
    spacing, repeating tall / young pattern) plus two staggered shrub hedge rows and
    grass verges just outside the graded corridor;
  - island interior: aligned lattice rows (staggers, small jitter) — dense coconut rows
    in the S-bend grove sections, broader 12 x 13 m rows elsewhere, broadleaf trees on
    a 17 x 19 m grid, and dune-grass patches on a fine lattice;
  - beach band: palms / pandanus on a shore-distance band, palms leaning gently towards
    the water (yaw aligned to the shoreline, lean kept small so no tree looks fallen).
"""
import math

import numpy as np

import common as C
import layout as L
import palette as P
import track as T
from flora_kit import (palm_mesh, shrub_mesh, tree_mesh, banana_mesh, pandanus_mesh,
                       grass_mesh, plant_data)
from math_kit import Spacing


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
    m_tree = P.material("Tree_Leaf")
    m_ban_leaf = P.material("Banana_Leaf")
    m_ban_stem = P.material("Banana_Stem")
    m_pan_leaf = P.material("Pandanus_Leaf")
    m_grass = P.material("Grass_Blade")

    # three palm poses x two seed variants; lean kept <= 0.20 so trunks stay upright
    poses = [dict(height=11.5, lean=0.05, fronds=16, frond_len=4.4, upright=0.0),
             dict(height=9.6, lean=0.20, fronds=15, frond_len=4.1, upright=0.0),
             dict(height=6.2, lean=0.08, fronds=13, frond_len=3.6, upright=0.9)]
    palm_src = []
    for pi, pose in enumerate(poses):
        for v in range(2):
            rng = np.random.default_rng(100 + pi * 10 + v)
            palm_src.append(plant_data("Palm_Pose%d_%d" % (pi + 1, v + 1), palm_mesh(rng, **pose),
                                        [m_trunk, m_leaf, m_coco]))
    shrub_src = []
    for v in range(4):
        rng = np.random.default_rng(200 + v)
        shrub_src.append(plant_data("Shrub_%d" % (v + 1),
                                    shrub_mesh(rng, radius=1.0 + 0.30 * v, height=0.85 + 0.22 * v,
                                               leaves=50 + 11 * v), [m_shrub, m_stem]))
    tree_src = []
    for v, (th, cr) in enumerate([(5.8, 2.4), (6.6, 2.7), (7.4, 3.0), (6.2, 2.5)]):
        rng = np.random.default_rng(300 + v)
        tree_src.append(plant_data("Tree_%d" % (v + 1), tree_mesh(rng, height=th, crown_r=cr),
                                   [m_trunk, m_tree]))
    banana_src = []
    for v, th in enumerate([2.1, 2.5, 2.9]):
        rng = np.random.default_rng(400 + v)
        banana_src.append(plant_data("Banana_%d" % (v + 1), banana_mesh(rng, height=th),
                                     [m_ban_leaf, m_ban_stem]))
    pandanus_src = []
    for v, th in enumerate([1.7, 1.95, 2.25]):
        rng = np.random.default_rng(500 + v)
        pandanus_src.append(plant_data("Pandanus_%d" % (v + 1), pandanus_mesh(rng, height=th),
                                       [m_trunk, m_pan_leaf]))
    grass_src = []
    for v, (gh, gr) in enumerate([(0.65, 0.28), (0.80, 0.32), (0.95, 0.38), (0.72, 0.30)]):
        rng = np.random.default_rng(600 + v)
        grass_src.append(plant_data("Grass_%d" % (v + 1), grass_mesh(rng, height=gh, radius=gr),
                                    [m_grass]))

    rng = np.random.default_rng(5)
    sp = Spacing(5.0)          # palms + trees
    ssp = Spacing(2.0)         # shrubs
    bsp = Spacing(3.0)         # banana clumps
    psp = Spacing(4.0)         # pandanus
    gsp = Spacing(1.5)         # grass tufts

    info = {"palms": 0, "palms_by_pose": [0, 0, 0], "shrubs": 0, "grove_sections": [],
            "trees": 0, "bananas": 0, "pandanus": 0, "grass": 0,
            "palms_by_bucket": {"avenue": 0, "grove": 0, "interior": 0, "beach": 0},
            "shrubs_by_bucket": {"hedge": 0, "interior": 0},
            "grass_by_bucket": {"verge": 0, "patch": 0}}
    MAX_PALMS, MAX_SHRUBS, MAX_TREES = 1000, 1300, 220
    MAX_BANANAS, MAX_PANDANUS, MAX_GRASS = 180, 140, 1400
    limit = [MAX_PALMS]
    ax, ay = L.ISLAND["a"] * S, L.ISLAND["b"] * S

    def corridor_ok(x, y, margin):
        dist, idx, la = tr.query(np.array([x]), np.array([y]))
        clear = np.where(la > 0, tr.clear_l[idx], tr.clear_r[idx])
        return float(dist[0]) > float(clear[0]) + margin, float(la[0])

    def site(x, y):
        """Vectorised site test data for a candidate array (ungraded h is enough here:
        every mask also excludes the graded corridor via `dist` / `clear`)."""
        x = np.asarray(x, dtype=np.float64)
        y = np.asarray(y, dtype=np.float64)
        ti = L.terrain_info(x, y, graded=False)
        dist, idx, la = tr.query(x, y)
        clear = np.where(la > 0.0, tr.clear_l[idx], tr.clear_r[idx])
        return dict(h=ti["h"], shore=ti["shore"], veg=ti["veg"], dist=dist, lat=la,
                    clear=clear, deck=tr.deck_f[idx], idx=idx)

    def lattice(sx, sy, jitter, stagger=False):
        xs = np.arange(-ax, ax, sx)
        ys = np.arange(-ay, ay, sy)
        X, Y = np.meshgrid(xs, ys)
        X = X.astype(np.float64).copy()
        Y = Y.astype(np.float64).copy()
        if stagger:
            X[1::2, :] += sx * 0.5
        n = X.size
        X = X.ravel() + rng.uniform(-jitter, jitter, n)
        Y = Y.ravel() + rng.uniform(-jitter, jitter, n)
        order = rng.permutation(n)
        return X[order], Y[order]

    # extra distance a palm needs from the graded corridor: crown reach at max scale
    reach = {0: 3.6, 1: 6.0, 2: 2.8}

    def place_palm(x, y, pose=0, rot=None, min_h=0.8, bucket=None):
        if info["palms"] >= limit[0]:
            return False
        h = float(L.terrain(x, y))
        if h < min_h:
            return False
        if not corridor_ok(x, y, reach[pose])[0]:
            return False
        if not sp.ok(x, y, 4.2):
            return False
        if rot is None:
            rot = rng.uniform(0.0, 2 * math.pi)
        C.instance("Palm_%03d" % info["palms"], palm_src[pose * 2 + int(rng.integers(0, 2))],
                   (x, y, h - 0.06), rot_z=rot, scale=rng.uniform(0.88, 1.12),
                   coll_name="Vegetation")
        sp.add(x, y)
        info["palms"] += 1
        info["palms_by_pose"][pose] += 1
        if bucket is not None:
            info["palms_by_bucket"][bucket] += 1
        return True

    dsm = tr.ds * S
    grove = np.zeros(tr.n, dtype=bool)
    for (a, b) in grove_sections(tr):
        grove[np.arange(a - 6, b + 7) % tr.n] = True
        info["grove_sections"].append([round(a * tr.ds * S, 1), round(b * tr.ds * S, 1)])

    # a) avenue rows: one orderly line on each side of the track (tall / young repeat)
    limit[0] = 430
    step_i = max(1, int(round(13.0 / dsm)))
    for a, i in enumerate(range(0, tr.n, step_i)):
        if tr.deck_f[i] > 0.05:
            continue
        for side in (1, -1):
            young = (a + (0 if side > 0 else 1)) % 4 == 3
            pose = 2 if young else 0
            base = float(tr.clear_l[i] if side > 0 else tr.clear_r[i])
            lat = side * (base + reach[pose] + rng.uniform(1.0, 2.0))
            fj = float(i) + rng.uniform(-0.25, 0.25)
            p = T.pts(tr, np.array([fj]), lat)[0]
            place_palm(p[0], p[1], pose=pose, bucket="avenue")

    # b) S-bend grove rows: dense staggered lattice on the inside / outside of the S-bends
    limit[0] = 740
    X, Y = lattice(9.0, 10.0, 0.55, stagger=True)
    st = site(X, Y)
    mask = ((st["veg"] > 0.30) & (st["shore"] > 28.0) & (st["h"] > 1.2) & (st["deck"] < 0.05)
            & grove[st["idx"]] & (st["dist"] > st["clear"] + 3.6))
    for x, y in zip(X[mask], Y[mask]):
        if info["palms"] >= limit[0]:
            break
        if rng.random() < 0.78:
            place_palm(float(x), float(y),
                       pose=int(rng.choice([0, 1, 2], p=[0.5, 0.15, 0.35])), min_h=1.2,
                       bucket="grove")

    # c) island interior plantation rows (aligned, staggered, small jitter)
    limit[0] = 920
    X, Y = lattice(12.0, 13.0, 0.7, stagger=True)
    st = site(X, Y)
    mask = ((st["veg"] > 0.35) & (st["shore"] > 32.0) & (st["h"] > 1.4) & (st["deck"] < 0.05)
            & (~grove[st["idx"]]) & (st["dist"] > st["clear"] + 4.0))
    for x, y in zip(X[mask], Y[mask]):
        if info["palms"] >= limit[0]:
            break
        if rng.random() < 0.72:
            place_palm(float(x), float(y), pose=0 if rng.random() < 0.7 else 2, min_h=1.4,
                       bucket="interior")

    # d) beach fringe rows: gently leaning palms, yaw towards the water (small lean only)
    limit[0] = MAX_PALMS
    X, Y = lattice(12.0, 13.0, 0.8, stagger=True)
    st = site(X, Y)
    mask = ((st["shore"] > 14.0) & (st["shore"] < 32.0) & (st["h"] > 0.7)
            & (st["deck"] < 0.05) & (st["dist"] > st["clear"] + 3.0))
    for x, y in zip(X[mask], Y[mask]):
        if info["palms"] >= limit[0]:
            break
        if rng.random() > 0.75:
            continue
        gx = float(L.shore_dist(x + 2.0, y) - L.shore_dist(x - 2.0, y))
        gy = float(L.shore_dist(x, y + 2.0) - L.shore_dist(x, y - 2.0))
        rot = math.atan2(-gy, -gx) + rng.normal(0.0, 0.20)
        place_palm(float(x), float(y), pose=1 if rng.random() < 0.6 else 0, rot=rot,
                   min_h=0.7, bucket="beach")

    # ---- shrubs ----------------------------------------------------------
    shrub_limit = [MAX_SHRUBS]

    def place_shrub(x, y, bucket=None):
        if info["shrubs"] >= shrub_limit[0]:
            return False
        h = float(L.terrain(x, y))
        if h < 0.85 or not ssp.ok(x, y, 1.5):
            return False
        if not corridor_ok(x, y, 1.2)[0]:
            return False
        ssp.add(x, y)
        C.instance("Shrub_%03d" % info["shrubs"], shrub_src[int(rng.integers(0, len(shrub_src)))],
                   (x, y, h - 0.05), rot_z=rng.uniform(0.0, 6.283),
                   scale=rng.uniform(0.72, 1.28), coll_name="Vegetation")
        info["shrubs"] += 1
        if bucket is not None:
            info["shrubs_by_bucket"][bucket] += 1
        return True

    # a) hedge rows: two staggered bands just past the corridor, both sides of the track
    shrub_limit[0] = 520
    step_s = max(1, int(round(3.4 / dsm)))
    for a, i in enumerate(range(0, tr.n, step_s)):
        if tr.deck_f[i] > 0.05:
            continue
        for side in (1, -1):
            base = float(tr.clear_l[i] if side > 0 else tr.clear_r[i])
            band = (a + (0 if side > 0 else 1)) % 2
            lat = side * (base + 1.7 + 1.5 * band + rng.uniform(-0.25, 0.25))
            fj = float(i) + rng.uniform(-0.25, 0.25)
            p = T.pts(tr, np.array([fj]), lat)[0]
            if rng.random() < 0.82:
                place_shrub(p[0], p[1], bucket="hedge")

    # b) island interior rows (aligned lattice, shuffled so caps spread evenly)
    shrub_limit[0] = MAX_SHRUBS
    X, Y = lattice(5.5, 6.0, 0.55)
    st = site(X, Y)
    mask = ((st["veg"] > 0.28) & (st["shore"] > 24.0) & (st["h"] > 0.95) & (st["deck"] < 0.05)
            & (st["dist"] > st["clear"] + 1.6))
    for x, y in zip(X[mask], Y[mask]):
        if info["shrubs"] >= shrub_limit[0]:
            break
        if rng.random() < 0.55:
            place_shrub(float(x), float(y), bucket="interior")

    # ---- broadleaf trees -------------------------------------------------
    def place_tree(x, y):
        if info["trees"] >= MAX_TREES:
            return False
        h = float(L.terrain(x, y))
        if h < 1.5:
            return False
        if not corridor_ok(x, y, 4.4)[0]:
            return False
        if not sp.ok(x, y, 8.0):
            return False
        sp.add(x, y)
        v = int(rng.integers(0, len(tree_src)))
        C.instance("Tree_%03d" % info["trees"], tree_src[v], (x, y, h - 0.05),
                   rot_z=rng.uniform(0.0, 6.283), scale=rng.uniform(0.85, 1.12),
                   coll_name="Vegetation")
        info["trees"] += 1
        return True

    X, Y = lattice(17.0, 19.0, 1.8, stagger=True)
    st = site(X, Y)
    mask = ((st["veg"] > 0.42) & (st["shore"] > 42.0) & (st["h"] > 1.5) & (st["deck"] < 0.05)
            & (st["dist"] > st["clear"] + 4.4))
    for x, y in zip(X[mask], Y[mask]):
        if info["trees"] >= MAX_TREES:
            break
        if rng.random() < 0.5:
            place_tree(float(x), float(y))

    # ---- banana clumps (near the course, visible from the car) -----------
    def place_banana(x, y):
        if info["bananas"] >= MAX_BANANAS:
            return False
        h = float(L.terrain(x, y))
        if h < 1.0 or not bsp.ok(x, y, 3.5):
            return False
        if not corridor_ok(x, y, 3.4)[0]:
            return False
        bsp.add(x, y)
        v = int(rng.integers(0, len(banana_src)))
        C.instance("Banana_%03d" % info["bananas"], banana_src[v], (x, y, h - 0.05),
                   rot_z=rng.uniform(0.0, 6.283), scale=rng.uniform(0.85, 1.15),
                   coll_name="Vegetation")
        info["bananas"] += 1
        return True

    X, Y = lattice(11.0, 11.0, 1.2, stagger=True)
    st = site(X, Y)
    mask = ((st["veg"] > 0.30) & (st["shore"] > 26.0) & (st["h"] > 1.0) & (st["deck"] < 0.05)
            & (st["dist"] > st["clear"] + 4.0) & (st["dist"] < st["clear"] + 30.0))
    for x, y in zip(X[mask], Y[mask]):
        if info["bananas"] >= MAX_BANANAS:
            break
        if rng.random() < 0.5:
            place_banana(float(x), float(y))

    # ---- pandanus (coastal band behind the beach fringe) ----------------
    def place_pandanus(x, y):
        if info["pandanus"] >= MAX_PANDANUS:
            return False
        h = float(L.terrain(x, y))
        if h < 0.8 or not psp.ok(x, y, 5.0):
            return False
        if not corridor_ok(x, y, 3.0)[0]:
            return False
        psp.add(x, y)
        v = int(rng.integers(0, len(pandanus_src)))
        C.instance("Pandanus_%03d" % info["pandanus"], pandanus_src[v], (x, y, h - 0.05),
                   rot_z=rng.uniform(0.0, 6.283), scale=rng.uniform(0.85, 1.15),
                   coll_name="Vegetation")
        info["pandanus"] += 1
        return True

    X, Y = lattice(13.0, 14.0, 1.4, stagger=True)
    st = site(X, Y)
    mask = ((st["shore"] > 16.0) & (st["shore"] < 46.0) & (st["h"] > 0.8)
            & (st["deck"] < 0.05) & (st["dist"] > st["clear"] + 3.0))
    for x, y in zip(X[mask], Y[mask]):
        if info["pandanus"] >= MAX_PANDANUS:
            break
        if rng.random() < 0.42:
            place_pandanus(float(x), float(y))

    # ---- dune grass ------------------------------------------------------
    grass_limit = [MAX_GRASS]

    def place_grass(x, y, bucket=None):
        if info["grass"] >= grass_limit[0]:
            return False
        h = float(L.terrain(x, y))
        if h < 0.75 or not gsp.ok(x, y, 0.9):
            return False
        if not corridor_ok(x, y, 0.6)[0]:
            return False
        gsp.add(x, y)
        v = int(rng.integers(0, len(grass_src)))
        C.instance("Grass_%03d" % info["grass"], grass_src[v], (x, y, h - 0.04),
                   rot_z=rng.uniform(0.0, 6.283), scale=rng.uniform(0.75, 1.30),
                   coll_name="Vegetation")
        info["grass"] += 1
        if bucket is not None:
            info["grass_by_bucket"][bucket] += 1
        return True

    # a) verges along the track (two staggered bands right outside the corridor)
    grass_limit[0] = 900
    step_g = max(1, int(round(4.2 / dsm)))
    for a, i in enumerate(range(0, tr.n, step_g)):
        if tr.deck_f[i] > 0.05:
            continue
        for side in (1, -1):
            base = float(tr.clear_l[i] if side > 0 else tr.clear_r[i])
            band = (a + (0 if side > 0 else 1)) % 2
            lat = side * (base + 1.35 + 1.55 * band + rng.uniform(-0.3, 0.3))
            fj = float(i) + rng.uniform(-0.35, 0.35)
            p = T.pts(tr, np.array([fj]), lat)[0]
            if rng.random() < 0.78:
                place_grass(p[0], p[1], bucket="verge")

    # b) island interior / beach patches on a fine lattice
    grass_limit[0] = MAX_GRASS
    X, Y = lattice(4.4, 4.6, 0.5)
    st = site(X, Y)
    mask = ((st["shore"] > 13.0) & (st["h"] > 0.75) & (st["veg"] > 0.18)
            & (st["deck"] < 0.05) & (st["dist"] > st["clear"] + 1.2))
    for x, y in zip(X[mask], Y[mask]):
        if info["grass"] >= grass_limit[0]:
            break
        if rng.random() < 0.20:
            place_grass(float(x), float(y), bucket="patch")

    info["palm_source_meshes"] = len(palm_src)
    info["shrub_source_meshes"] = len(shrub_src)
    info["tree_source_meshes"] = len(tree_src)
    info["banana_source_meshes"] = len(banana_src)
    info["pandanus_source_meshes"] = len(pandanus_src)
    info["grass_source_meshes"] = len(grass_src)
    return info
