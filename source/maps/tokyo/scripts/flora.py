"""Park vegetation for the tokyo night city: trees, conifers, shrubs and grass in the
four park blocks (layout.PARK_BLOCKS).

  - `Tree_###`  : broadleaf park trees (flora_kit.tree_mesh)
  - `Pine_###`  : conifers for a bit of evergreen silhouette (flora_kit.conifer_mesh)
  - `Shrub_###` : low shrub clusters round the trees
  - `Grass_###` : grass tufts scattered over the lawn

Everything stands on the park pad (top z = PAD_Z - 0.02) and stays 3 m inside the pad
edge; parks are well away from the race route, so nothing can overhang the carriageway.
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
from flora_kit import conifer_mesh, grass_mesh, plant_data, shrub_mesh, tree_mesh  # noqa: E402
from math_kit import Spacing  # noqa: E402

import layout as L  # noqa: E402

PARK_INSET = 3.0
PARK_Z = L.PAD_Z - 0.02


def build_flora(tr):
    m_trunk = P.material("Palm_Trunk")
    m_leaf = P.material("Tree_Leaf")
    m_pine_trunk = P.material("Pine_Trunk")
    m_pine_needle = P.material("Pine_Needle")
    m_shrub = P.material("Shrub_Leaf")
    m_stem = P.material("Shrub_Stem")
    m_grass = P.material("Grass_Blade")

    tree_src = []
    for v, (th, cr) in enumerate([(5.2, 2.3), (6.0, 2.6), (6.8, 2.9), (5.6, 2.4)]):
        rng = np.random.default_rng(300 + v)
        tree_src.append(plant_data("Tree_%d" % (v + 1), tree_mesh(rng, height=th, crown_r=cr),
                                   [m_trunk, m_leaf]))
    pine_src = []
    for v, (th, rr) in enumerate([(5.6, 1.30), (7.4, 1.75), (8.2, 1.90)]):
        rng = np.random.default_rng(700 + v)
        pine_src.append(plant_data("Pine_%d" % (v + 1), conifer_mesh(rng, height=th, radius=rr),
                                   [m_pine_trunk, m_pine_needle]))
    shrub_src = []
    for v in range(3):
        rng = np.random.default_rng(200 + v)
        shrub_src.append(plant_data("Shrub_%d" % (v + 1),
                                    shrub_mesh(rng, radius=1.0 + 0.28 * v, height=0.85 + 0.20 * v,
                                               leaves=46 + 10 * v), [m_shrub, m_stem]))
    grass_src = []
    for v, (gh, gr) in enumerate([(0.62, 0.28), (0.80, 0.33), (0.94, 0.38)]):
        rng = np.random.default_rng(600 + v)
        grass_src.append(plant_data("Grass_%d" % (v + 1), grass_mesh(rng, height=gh, radius=gr),
                                    [m_grass]))

    rng = np.random.default_rng(31)
    tsp = Spacing(4.0)          # trees + conifers
    ssp = Spacing(2.2)          # shrubs
    gsp = Spacing(1.1)          # grass tufts
    info = dict(trees=0, pines=0, shrubs=0, grass=0, parks=0)

    for b in L.block_rects():
        if b["kind"] != "park":
            continue
        info["parks"] += 1
        x0, x1 = b["x0"] + PARK_INSET, b["x1"] - PARK_INSET
        y0, y1 = b["y0"] + PARK_INSET, b["y1"] - PARK_INSET

        # --- trees + conifers on a jittered lattice
        xs = np.arange(x0 + 4.0, x1 - 3.0, 11.0)
        ys = np.arange(y0 + 4.0, y1 - 3.0, 11.0)
        X, Y = np.meshgrid(xs, ys)
        X = X.ravel() + rng.uniform(-3.2, 3.2, X.size)
        Y = Y.ravel() + rng.uniform(-3.2, 3.2, Y.size)
        order = rng.permutation(X.size)
        for k in order:
            x, y = float(X[k]), float(Y[k])
            if not (x0 + 1.5 <= x <= x1 - 1.5 and y0 + 1.5 <= y <= y1 - 1.5):
                continue
            if L.in_clear_zone(x, y, 1.0) or not tsp.ok(x, y, 4.2):
                continue
            r = rng.random()
            if r < 0.30:
                tsp.add(x, y)
                C.instance("Tree_%03d" % info["trees"], tree_src[int(rng.integers(0, len(tree_src)))],
                           (x, y, PARK_Z - 0.05), rot_z=rng.uniform(0.0, 6.283),
                           scale=rng.uniform(0.85, 1.15), coll_name="Vegetation")
                info["trees"] += 1
            elif r < 0.44:
                tsp.add(x, y)
                C.instance("Pine_%03d" % info["pines"], pine_src[int(rng.integers(0, len(pine_src)))],
                           (x, y, PARK_Z - 0.08), rot_z=rng.uniform(0.0, 6.283),
                           scale=rng.uniform(0.82, 1.10), coll_name="Vegetation")
                info["pines"] += 1

        # --- shrubs on a denser lattice
        xs = np.arange(x0 + 2.0, x1 - 1.0, 6.5)
        ys = np.arange(y0 + 2.0, y1 - 1.0, 6.5)
        X, Y = np.meshgrid(xs, ys)
        X = X.ravel() + rng.uniform(-2.0, 2.0, X.size)
        Y = Y.ravel() + rng.uniform(-2.0, 2.0, Y.size)
        for k in rng.permutation(X.size):
            x, y = float(X[k]), float(Y[k])
            if not (x0 + 1.0 <= x <= x1 - 1.0 and y0 + 1.0 <= y <= y1 - 1.0):
                continue
            if rng.random() > 0.26 or L.in_clear_zone(x, y, 0.6) or not ssp.ok(x, y, 2.0):
                continue
            ssp.add(x, y)
            C.instance("Shrub_%03d" % info["shrubs"], shrub_src[int(rng.integers(0, len(shrub_src)))],
                       (x, y, PARK_Z - 0.04), rot_z=rng.uniform(0.0, 6.283),
                       scale=rng.uniform(0.72, 1.22), coll_name="Vegetation")
            info["shrubs"] += 1

        # --- grass tufts over the lawn
        xs = np.arange(x0 + 1.2, x1 - 0.8, 2.2)
        ys = np.arange(y0 + 1.2, y1 - 0.8, 2.2)
        X, Y = np.meshgrid(xs, ys)
        X = X.ravel() + rng.uniform(-0.9, 0.9, X.size)
        Y = Y.ravel() + rng.uniform(-0.9, 0.9, Y.size)
        for k in rng.permutation(X.size):
            if info["grass"] >= 1000:
                break
            x, y = float(X[k]), float(Y[k])
            if not (x0 + 0.8 <= x <= x1 - 0.8 and y0 + 0.8 <= y <= y1 - 0.8):
                continue
            if rng.random() > 0.42 or L.in_clear_zone(x, y, 0.4) or not gsp.ok(x, y, 0.7):
                continue
            gsp.add(x, y)
            C.instance("Grass_%03d" % info["grass"], grass_src[int(rng.integers(0, len(grass_src)))],
                       (x, y, PARK_Z - 0.03), rot_z=rng.uniform(0.0, 6.283),
                       scale=rng.uniform(0.82, 1.30), coll_name="Vegetation")
            info["grass"] += 1

    return info
