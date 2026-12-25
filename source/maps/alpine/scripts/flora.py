"""Alpine vegetation: conifer groves on the valley walls, broadleaf tree clusters on
the lower meadows, shrubs along the forest fringe / road, and grass drifts along the
verge and across the meadows.

Placement is a function of height / steepness / distance from the road *and* a grove
noise field, so the plants read as forest / clearing / grass-drift rather than an even
pepper of singles:
  - conifers (Pine_*, 276 tris each, flora_kit.conifer_mesh): dense stands inside the
    grove field (cover -> 1), lone spruces in open meadow (cover -> 0), thinning out
    and shrinking towards the tree line (~238 m); the trees on the two tunnel ridges
    are skipped (bare rock);
  - broadleaf trees (Tree_*): small clusters (1-3 stems) on the forest fringe of the
    lower gentle slopes;
  - shrubs (Shrub_*): the forest fringe (cover ~ 0.5) plus a band beside the road;
  - grass (Grass_*): clumps along the roadside verge (a continuous belt outside the
    graded corridor, varying density along s) plus drifts on the meadow following a
    second noise field; every clump is 1-5 tufts so the ground cover reads in patches.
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
MAX_PINES, MAX_TREES, MAX_SHRUBS, MAX_GRASS = 1850, 72, 900, 7200
VERGE_CAP = 3000          # grass tufts reserved for the roadside belt
INNER_CAP = 1900          # ... of which just behind the guardrail


def grove(X, Y):
    """Forest cover field in [0, 1]: groves and belts framed by noise.

    ~215 m swell decides where a forest stands at all, ~74 m detail splits a belt into
    thickets with clearings; the smoothstep edges leave scattered edge trees.
    """
    big = L._fbm(X / 215.0, Y / 215.0, seed=71, octaves=3)
    mid = L._fbm(X / 74.0, Y / 74.0, seed=72, octaves=2)
    return smoothstep(-0.24, 0.26, big + 0.42 * mid)


def drift(X, Y):
    """Meadow grass drift field in [0, 1] (patchy ground cover, independent of grove)."""
    big = L._fbm(X / 88.0, Y / 88.0, seed=81, octaves=2)
    mid = L._fbm(X / 27.0, Y / 27.0, seed=82, octaves=2)
    return smoothstep(-0.22, 0.30, big + 0.45 * mid)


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
    csp = Spacing(2.6)         # grass clump centres
    tsp = Spacing(0.8)         # individual grass tufts
    info = {"pines": 0, "trees": 0, "shrubs": 0, "grass": 0,
            "grass_by_bucket": {"verge": 0, "meadow": 0}}

    def field(X, Y):
        """Graded height, steepness tan(slope), road distance / clearance for candidates."""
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
        # bare-rock tunnel massif: no planting on the cap either
        tun = L.tunnel_span(tr.s[idx] * L.SCALE, 3.0) & (np.abs(la) <= L.TUNNEL_CAP_HALF + 4.0)
        return dict(h=h, steep=steep, dist=dist, clear=clear, rock=rock, tunnel=tun)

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

    # ---- conifers: groves on the valley walls, thinning to the tree line ----
    X, Y = lattice(-740.0, 740.0, -640.0, 640.0, 7.4, 8.2, 2.7, stagger=True)
    st = field(X, Y)
    cover = grove(X, Y)
    band = 1.0 - smoothstep(160.0, TREE_LINE, st["h"])            # 1 low .. 0 tree line
    road_open = 0.30 + 0.70 * smoothstep(0.0, 18.0, st["dist"] - st["clear"])
    prob = ((0.07 + 0.93 * cover) * (0.20 + 0.80 * band)
            * (1.0 - 0.92 * st["rock"]) * road_open * (~st["tunnel"]))
    mask = ((st["dist"] > st["clear"] + 2.6) & (st["steep"] < 0.74)
            & (st["h"] > 45.0) & (st["h"] < TREE_LINE))
    for x, y, h, pr, cv in zip(X[mask], Y[mask], st["h"][mask], prob[mask], cover[mask]):
        if info["pines"] >= MAX_PINES:
            break
        if rng.random() > float(pr):
            continue
        # site quality: valley floor trees are tall, tree-line trees short and stunted
        sz = float(rng.uniform(0.80, 1.12)
                   * (1.20 - 0.36 * float(smoothstep(130.0, TREE_LINE, h)))
                   * (0.93 + 0.14 * float(cv)))
        if not sp.ok(float(x), float(y), 2.6 + 1.1 * sz) \
                or L.in_clear_zone(float(x), float(y), 1.2):
            continue
        sp.add(float(x), float(y))
        C.instance("Pine_%03d" % info["pines"], pine_src[int(rng.integers(0, len(pine_src)))],
                   (float(x), float(y), float(h) - 0.10), rot_z=rng.uniform(0.0, 6.283),
                   scale=sz, coll_name="Vegetation")
        info["pines"] += 1

    # ---- broadleaf trees: small clusters at the forest fringe, low ground only ----
    X, Y = lattice(-720.0, 720.0, -620.0, 620.0, 16.0, 17.0, 2.6, stagger=True)
    st = field(X, Y)
    cover = grove(X, Y)
    edge = 4.0 * cover * (1.0 - cover)            # 0 deep forest / open meadow, 1 at fringe
    low = smoothstep(42.0, 64.0, st["h"]) * (1.0 - smoothstep(135.0, 172.0, st["h"]))
    clumps = 0.35 + 0.65 * smoothstep(-0.20, 0.30, L._fbm(X / 95.0, Y / 95.0, seed=77, octaves=2))
    prob = 0.36 * (0.15 + 0.85 * edge) * low * clumps * (~st["tunnel"])
    mask = ((st["dist"] > st["clear"] + 5.0) & (st["steep"] < 0.38)
            & (st["h"] > 40.0) & (st["h"] < 150.0))
    for x, y, h, pr in zip(X[mask], Y[mask], st["h"][mask], prob[mask]):
        if info["trees"] >= MAX_TREES:
            break
        if rng.random() > float(pr):
            continue
        # the stem plus 0-2 neighbours a few metres off (small grove, not a copse)
        cand = [(float(x), float(y), float(h))]
        for _ in range(int(rng.integers(0, 3))):
            a = float(rng.uniform(0.0, 6.283))
            rr = float(rng.uniform(4.2, 8.5))
            sx, sy = float(x) + math.cos(a) * rr, float(y) + math.sin(a) * rr
            sf = field([sx], [sy])
            if float(sf["steep"][0]) < 0.38 and float(sf["dist"][0]) > float(sf["clear"][0]) + 5.0 \
                    and 40.0 < float(sf["h"][0]) < 150.0 and not bool(sf["tunnel"][0]):
                cand.append((sx, sy, float(sf["h"][0])))
        for cx, cy, ch in cand:
            if info["trees"] >= MAX_TREES:
                break
            if not sp.ok(cx, cy, 4.4) or L.in_clear_zone(cx, cy, 1.2):
                continue
            sp.add(cx, cy)
            C.instance("Tree_%03d" % info["trees"], tree_src[int(rng.integers(0, len(tree_src)))],
                       (cx, cy, ch - 0.05), rot_z=rng.uniform(0.0, 6.283),
                       scale=rng.uniform(0.85, 1.15), coll_name="Vegetation")
            info["trees"] += 1

    # ---- shrubs: forest fringe (ecotone) + a band beside the road ----
    X, Y = lattice(-660.0, 660.0, -560.0, 560.0, 7.4, 8.0, 1.4)
    st = field(X, Y)
    cover = grove(X, Y)
    edge = 4.0 * cover * (1.0 - cover)
    d_road = st["dist"] - st["clear"]
    roadside = smoothstep(0.0, 2.4, d_road) * (1.0 - smoothstep(7.0, 16.0, d_road))
    prob = ((0.42 * (0.10 + 0.90 * edge) + 0.26 * roadside)
            * (1.0 - smoothstep(185.0, 224.0, st["h"])) * (~st["tunnel"]))
    mask = ((st["dist"] > st["clear"] + 1.5) & (st["steep"] < 0.66) & (st["h"] < 224.0)
            & (st["rock"] < 0.55))
    for x, y, h, pr in zip(X[mask], Y[mask], st["h"][mask], prob[mask]):
        if info["shrubs"] >= MAX_SHRUBS:
            break
        if rng.random() > float(pr) or not ssp.ok(float(x), float(y), 1.8) \
                or L.in_clear_zone(float(x), float(y), 0.6):
            continue
        ssp.add(float(x), float(y))
        C.instance("Shrub_%03d" % info["shrubs"], shrub_src[int(rng.integers(0, len(shrub_src)))],
                   (float(x), float(y), float(h) - 0.05), rot_z=rng.uniform(0.0, 6.283),
                   scale=rng.uniform(0.72, 1.28), coll_name="Vegetation")
        info["shrubs"] += 1

    def tuft(x, y, bucket, scale_lo, scale_hi):
        """One grass tuft at (x, y) - spacing + clear-zone checked, height from terrain."""
        if info["grass"] >= MAX_GRASS or not tsp.ok(x, y, 0.36) or L.in_clear_zone(x, y, 0.35):
            return False
        tsp.add(x, y)
        C.instance("Grass_%03d" % info["grass"], grass_src[int(rng.integers(0, len(grass_src)))],
                   (x, y, float(L.terrain(x, y)) - 0.04), rot_z=rng.uniform(0.0, 6.283),
                   scale=rng.uniform(scale_lo, scale_hi), coll_name="Vegetation")
        info["grass"] += 1
        info["grass_by_bucket"][bucket] += 1
        return True

    # ---- grass: roadside belt ------------------------------------------------
    # Two rows: a continuous clump row just behind the guardrail (dense, the strip the
    # player actually sees at speed) and a looser row beyond the graded corridor.
    dsm = tr.ds * L.SCALE
    s_n = tr.s * L.SCALE
    vege_n = smoothstep(-0.35, 0.35, L._fbm(s_n / 55.0, np.full_like(s_n, 3.7), seed=85, octaves=2))
    tun_near = L.tunnel_span(s_n, 8.0)

    step_i = max(1, int(round(3.4 / dsm)))
    for i in range(0, tr.n, step_i):
        if info["grass"] >= INNER_CAP:
            break
        if bool(tun_near[i]):
            continue
        for side in (1, -1):
            if info["grass"] >= INNER_CAP:
                break
            if rng.random() > 0.44 + 0.44 * float(vege_n[i]):
                continue
            lat = side * (float(tr.bar_off[i]) + 1.35 + rng.uniform(0.0, 1.5))
            fj = float(i) + rng.uniform(-0.45, 0.45)
            p = K.pts(tr, np.array([fj]), lat)[0]
            cx, cy = float(p[0]), float(p[1])
            if L.in_clear_zone(cx, cy, 0.5) or not csp.ok(cx, cy, 1.2):
                continue
            csp.add(cx, cy)
            n_t = 1 + int(rng.random() < 0.55) + int(rng.random() < 0.25)
            for k in range(n_t):
                if info["grass"] >= INNER_CAP:
                    break
                ang = rng.uniform(0.0, 6.283)
                rr = rng.uniform(0.10, 0.55)
                tuft(cx + math.cos(ang) * rr, cy + math.sin(ang) * rr, "verge", 0.86, 1.32)

    step_i = max(1, int(round(4.8 / dsm)))
    for i in range(0, tr.n, step_i):
        if info["grass"] >= VERGE_CAP:
            break
        if bool(tun_near[i]):
            continue
        for side in (1, -1):
            if info["grass"] >= VERGE_CAP:
                break
            if rng.random() > 0.30 + 0.38 * float(vege_n[i]):
                continue
            base = float(tr.clear_l[i] if side > 0 else tr.clear_r[i])
            lat = side * (base + 0.6 + rng.uniform(0.0, 2.6))
            fj = float(i) + rng.uniform(-0.45, 0.45)
            p = K.pts(tr, np.array([fj]), lat)[0]
            cx, cy = float(p[0]), float(p[1])
            if L.in_clear_zone(cx, cy, 0.5) or not csp.ok(cx, cy, 1.4):
                continue
            csp.add(cx, cy)
            n_t = 1 + int(rng.random() < 0.50) + int(rng.random() < 0.15)
            for k in range(n_t):
                if info["grass"] >= VERGE_CAP:
                    break
                ang = rng.uniform(0.0, 6.283)
                rr = rng.uniform(0.12, 0.62)
                tuft(cx + math.cos(ang) * rr, cy + math.sin(ang) * rr, "verge", 0.88, 1.42)

    # ---- grass: meadow drifts in the belt beside the road (clumps of 2-4 tufts) ----
    X, Y = lattice(-640.0, 640.0, -540.0, 540.0, 5.8, 6.2, 2.0)
    st = field(X, Y)
    drift_f = drift(X, Y)
    prob = (0.14 + 0.86 * drift_f) * (~st["tunnel"])
    mask = ((st["dist"] > st["clear"] + 0.8) & (st["dist"] < st["clear"] + 18.0)
            & (st["steep"] < 0.56) & (st["h"] < 212.0) & (st["rock"] < 0.42))
    for x, y, pr, dv in zip(X[mask], Y[mask], prob[mask], drift_f[mask]):
        if info["grass"] >= MAX_GRASS:
            break
        if rng.random() > float(pr):
            continue
        cx, cy = float(x), float(y)
        if L.in_clear_zone(cx, cy, 0.6) or not csp.ok(cx, cy, 1.9):
            continue
        csp.add(cx, cy)
        n_t = 2 + int(rng.random() < 0.55) + int(rng.random() < 0.22)
        rad = rng.uniform(0.30, 0.85)
        # lush drifts (dv -> 1) carry taller tufts, thin drifts shorter ones
        sc_hi = 1.16 + 0.26 * float(dv)
        for k in range(n_t):
            if info["grass"] >= MAX_GRASS:
                break
            ang = rng.uniform(0.0, 6.283)
            rr = rad * math.sqrt(rng.random())
            tuft(cx + math.cos(ang) * rr, cy + math.sin(ang) * rr, "meadow",
                 0.78 + 0.08 * float(dv), sc_hi)

    return info
