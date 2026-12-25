"""Alpine vegetation: conifer forests on the valley walls, broadleaf trees on the lower
meadows, shrubs and grass along the road and on the gentle ground.

Placement is a function of height / steepness / distance from the road:
  - conifers (Pine_*, 276 tris each, flora_kit.conifer_mesh): valley walls below the tree
    line (~240 m), denser low down, thinning out into bare rock above;
  - broadleaf trees (Tree_*): sparse, only on the lower gentle slopes near the valley floor;
  - shrubs (Shrub_*): meadow edges, anywhere below the tree line;
  - grass (Grass_*): a verge strip just outside the graded corridor on both sides plus
    meadow patches.
Nothing may overhang the road: every plant keeps `clear + margin` away from the centreline.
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
from flora_kit import conifer_mesh, grass_mesh, plant_data, shrub_mesh, tree_mesh  # noqa: E402
from math_kit import Spacing, smoothstep  # noqa: E402

import layout as L  # noqa: E402

TREE_LINE = 238.0
MAX_PINES, MAX_TREES, MAX_SHRUBS, MAX_GRASS = 1350, 60, 900, 2200


def build_flora(tr):
    m_pine_trunk = P.material("Pine_Trunk")
    m_pine_needle = P.material("Pine_Needle")
    m_trunk = P.material("Palm_Trunk")
    m_leaf = P.material("Tree_Leaf")
    m_shrub = P.material("Shrub_Leaf")
    m_stem = P.material("Shrub_Stem")
    m_grass = P.material("Grass_Blade")

    pine_src = []
    for v, (th, rr) in enumerate([(5.6, 1.30), (7.4, 1.75), (9.2, 2.15), (8.2, 1.90)]):
        rng = np.random.default_rng(700 + v)
        pine_src.append(plant_data("Pine_%d" % (v + 1),
                                   conifer_mesh(rng, height=th, radius=rr),
                                   [m_pine_trunk, m_pine_needle]))
    tree_src = []
    for v, (th, cr) in enumerate([(5.8, 2.4), (6.6, 2.7), (7.4, 3.0), (6.2, 2.5)]):
        rng = np.random.default_rng(300 + v)
        tree_src.append(plant_data("Tree_%d" % (v + 1), tree_mesh(rng, height=th, crown_r=cr),
                                   [m_trunk, m_leaf]))
    shrub_src = []
    for v in range(4):
        rng = np.random.default_rng(200 + v)
        shrub_src.append(plant_data("Shrub_%d" % (v + 1),
                                    shrub_mesh(rng, radius=1.0 + 0.30 * v, height=0.85 + 0.22 * v,
                                               leaves=50 + 11 * v), [m_shrub, m_stem]))
    grass_src = []
    for v, (gh, gr) in enumerate([(0.65, 0.28), (0.80, 0.32), (0.95, 0.38), (0.72, 0.30)]):
        rng = np.random.default_rng(600 + v)
        grass_src.append(plant_data("Grass_%d" % (v + 1), grass_mesh(rng, height=gh, radius=gr),
                                    [m_grass]))

    rng = np.random.default_rng(9)
    sp = Spacing(5.0)          # conifers + broadleaf trees
    ssp = Spacing(2.0)         # shrubs
    gsp = Spacing(1.4)         # grass
    info = {"pines": 0, "trees": 0, "shrubs": 0, "grass": 0,
            "grass_by_bucket": {"verge": 0, "meadow": 0}}

    def field(X, Y):
        """Graded height, steepness tan(slope), road distance / clearance for candidate points."""
        X = np.asarray(X, dtype=np.float64).ravel()
        Y = np.asarray(Y, dtype=np.float64).ravel()
        h = L.terrain(X, Y)
        e = 2.0
        gx = (L.terrain(X + e, Y) - L.terrain(X - e, Y)) / (2.0 * e)
        gy = (L.terrain(X, Y + e) - L.terrain(X, Y - e)) / (2.0 * e)
        steep = np.hypot(gx, gy)
        dist, idx, la = tr.query(X, Y)
        clear = np.where(la > 0.0, tr.clear_l[idx], tr.clear_r[idx])
        rock = smoothstep(0.62, 0.95, steep)
        return dict(h=h, steep=steep, dist=dist, clear=clear, rock=rock)

    def lattice(x0, x1, y0, y1, sx, sy, jitter, stagger=False):
        xs = np.arange(x0, x1, sx)
        ys = np.arange(y0, y1, sy)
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

    # ---- conifers ---------------------------------------------------------
    X, Y = lattice(-740.0, 740.0, -640.0, 640.0, 8.0, 8.8, 0.9, stagger=True)
    st = field(X, Y)
    mask = ((st["dist"] > st["clear"] + 3.0) & (st["steep"] < 0.72)
            & (st["h"] > 45.0) & (st["h"] < TREE_LINE))
    for x, y, h, steep in zip(X[mask], Y[mask], st["h"][mask], st["steep"][mask]):
        if info["pines"] >= MAX_PINES:
            break
        rock = float(smoothstep(0.62, 0.95, steep))
        p = 0.80 * (1.0 - float(smoothstep(168.0, TREE_LINE, h))) * (1.0 - 0.9 * rock)
        if rng.random() > p or not sp.ok(float(x), float(y), 3.4) \
                or L.in_clear_zone(float(x), float(y), 0.6):
            continue
        sp.add(float(x), float(y))
        C.instance("Pine_%03d" % info["pines"], pine_src[int(rng.integers(0, len(pine_src)))],
                   (float(x), float(y), float(h) - 0.10), rot_z=rng.uniform(0.0, 6.283),
                   scale=rng.uniform(0.82, 1.22), coll_name="Vegetation")
        info["pines"] += 1

    # ---- broadleaf trees (lower, gentler ground only) ---------------------
    X, Y = lattice(-720.0, 720.0, -620.0, 620.0, 18.0, 19.0, 1.2, stagger=True)
    st = field(X, Y)
    mask = ((st["dist"] > st["clear"] + 5.0) & (st["steep"] < 0.36)
            & (st["h"] > 40.0) & (st["h"] < 150.0))
    for x, y, h in zip(X[mask], Y[mask], st["h"][mask]):
        if info["trees"] >= MAX_TREES:
            break
        if rng.random() > 0.26 or not sp.ok(float(x), float(y), 6.5) \
                or L.in_clear_zone(float(x), float(y), 1.0):
            continue
        sp.add(float(x), float(y))
        v = int(rng.integers(0, len(tree_src)))
        C.instance("Tree_%03d" % info["trees"], tree_src[v],
                   (float(x), float(y), float(h) - 0.05), rot_z=rng.uniform(0.0, 6.283),
                   scale=rng.uniform(0.85, 1.15), coll_name="Vegetation")
        info["trees"] += 1

    # ---- shrubs -----------------------------------------------------------
    X, Y = lattice(-660.0, 660.0, -560.0, 560.0, 7.6, 8.2, 0.9)
    st = field(X, Y)
    mask = ((st["dist"] > st["clear"] + 1.6) & (st["steep"] < 0.66) & (st["h"] < 224.0)
            & (st["rock"] < 0.55))
    for x, y, h in zip(X[mask], Y[mask], st["h"][mask]):
        if info["shrubs"] >= MAX_SHRUBS:
            break
        p = 0.52 * (1.0 - float(smoothstep(185.0, 224.0, h)))
        if rng.random() > p or not ssp.ok(float(x), float(y), 1.7) \
                or L.in_clear_zone(float(x), float(y), 0.4):
            continue
        ssp.add(float(x), float(y))
        C.instance("Shrub_%03d" % info["shrubs"], shrub_src[int(rng.integers(0, len(shrub_src)))],
                   (float(x), float(y), float(h) - 0.05), rot_z=rng.uniform(0.0, 6.283),
                   scale=rng.uniform(0.72, 1.28), coll_name="Vegetation")
        info["shrubs"] += 1

    # ---- grass: verge strip along the road + meadow patches ---------------
    dsm = tr.ds * L.SCALE
    step_i = max(1, int(round(2.6 / dsm)))
    for a, i in enumerate(range(0, tr.n, step_i)):
        if info["grass"] >= 520:
            break
        for side in (1, -1):
            if rng.random() > 0.58:
                continue
            base = float(tr.clear_l[i] if side > 0 else tr.clear_r[i])
            lat = side * (base + 0.9 + 2.0 * ((a + (0 if side > 0 else 1)) % 2) + rng.uniform(-0.3, 0.3))
            fj = float(i) + rng.uniform(-0.35, 0.35)
            p = K.pts(tr, np.array([fj]), lat)[0]
            x, y = float(p[0]), float(p[1])
            if not gsp.ok(x, y, 0.9):
                continue
            gsp.add(x, y)
            C.instance("Grass_%03d" % info["grass"], grass_src[int(rng.integers(0, len(grass_src)))],
                       (x, y, float(L.terrain(x, y)) - 0.04), rot_z=rng.uniform(0.0, 6.283),
                       scale=rng.uniform(0.8, 1.3), coll_name="Vegetation")
            info["grass"] += 1
            info["grass_by_bucket"]["verge"] += 1

    X, Y = lattice(-640.0, 640.0, -540.0, 540.0, 6.8, 7.2, 1.0)
    st = field(X, Y)
    mask = ((st["dist"] > st["clear"] + 0.9) & (st["steep"] < 0.56) & (st["h"] < 212.0)
            & (st["rock"] < 0.4))
    for x, y, h in zip(X[mask], Y[mask], st["h"][mask]):
        if info["grass"] >= MAX_GRASS:
            break
        if rng.random() > 0.42 or not gsp.ok(float(x), float(y), 1.1):
            continue
        gsp.add(float(x), float(y))
        C.instance("Grass_%03d" % info["grass"], grass_src[int(rng.integers(0, len(grass_src)))],
                   (float(x), float(y), float(h) - 0.04), rot_z=rng.uniform(0.0, 6.283),
                   scale=rng.uniform(0.8, 1.35), coll_name="Vegetation")
        info["grass"] += 1
        info["grass_by_bucket"]["meadow"] += 1

    return info
