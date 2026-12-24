"""Vegetation: three coconut-palm poses and low coastal shrubs.

No modifiers and no drivers: the wind weight of every vertex is baked into a `Wind`
colour attribute (R = sway amount, G = height fraction) that a Godot shader can read.
Palms and shrubs are linked duplicates of a handful of shared meshes.
"""
import math

import numpy as np

import common as C
import layout as L
import track as T


# --------------------------------------------------------------------------
# Generators
# --------------------------------------------------------------------------
def _add(V, F, M, W, verts, faces, mat, weights):
    base = len(V)
    V.extend(verts)
    for f in faces:
        F.append(tuple(base + i for i in f))
        M.append(mat)
    W.extend(weights)


def _norm(v):
    n = np.linalg.norm(v)
    return v / n if n > 1e-9 else v


def palm_mesh(rng, height, lean, fronds, frond_len, upright=0.0, trunk_r=0.21):
    """Coconut palm: curved trunk, drooping feather fronds, coconuts.
    Returns (verts, faces, face_mats, wind_weights)."""
    V, F, M, W = [], [], [], []

    def center(t):
        return np.array([lean * height * (t ** 1.7), 0.10 * lean * height * math.sin(math.pi * t),
                         height * (t - 0.06 * lean * t * t)])

    nseg, nsid = 10, 6
    ang = np.arange(nsid) * (2 * math.pi / nsid)
    for i in range(nseg + 1):
        t = i / nseg
        c = center(t)
        ax = _norm(center(min(t + 0.02, 1.0)) - center(max(t - 0.02, 0.0)))
        u = _norm(np.cross(ax, [0.0, 1.0, 0.0]))
        w = np.cross(ax, u)
        r = trunk_r * (1.0 - 0.42 * t) + 0.17 * math.exp(-t * 14.0)
        V.extend([tuple(c + r * (math.cos(a) * u + math.sin(a) * w)) for a in ang])
        W.extend([0.06 * t] * nsid)
    for i in range(nseg):
        for k in range(nsid):
            a = i * nsid + k
            b = i * nsid + (k + 1) % nsid
            F.append((a, b, b + nsid, a + nsid))
            M.append(0)
    top = center(1.0)
    ax_top = _norm(center(1.0) - center(0.97))
    nfr = 8
    for j in range(fronds):
        phi = 2 * math.pi * j / fronds + rng.normal(0, 0.14)
        th0 = math.radians(6.0 + 96.0 * ((j * 0.61803) % 1.0)) * (1.0 - 0.4 * upright)
        droop = math.radians(rng.uniform(52.0, 88.0))
        lf = frond_len * rng.uniform(0.84, 1.08) * (0.72 + 0.28 * math.cos(th0))
        p = top + ax_top * 0.12
        side_f = np.array([-math.sin(phi), math.cos(phi), 0.0])
        spine = []
        for k in range(nfr + 1):
            s = k / nfr
            th = th0 + droop * (s ** 1.6)
            d = np.array([math.sin(th) * math.cos(phi), math.sin(th) * math.sin(phi), math.cos(th)])
            spine.append((p.copy(), d))
            p = p + d * (lf / nfr)
        for k in range(nfr):
            (p0, d0), (p1, d1) = spine[k], spine[k + 1]
            s0 = np.cross(d0, [0.0, 0.0, 1.0])
            s0 = _norm(s0) if np.linalg.norm(s0) > 0.15 else side_f
            w0 = 0.075 * (1 - k / nfr) + 0.012
            w1 = 0.075 * (1 - (k + 1) / nfr) + 0.012
            _add(V, F, M, W, [tuple(p0 - s0 * w0), tuple(p0 + s0 * w0), tuple(p1 + s0 * w1), tuple(p1 - s0 * w1)],
                 [(0, 1, 2, 3)], 1, [0.15 + 0.85 * k / nfr] * 4)
        for k in range(1, nfr + 1):
            pk, dk = spine[k]
            s = k / nfr
            side = np.cross(dk, [0.0, 0.0, 1.0])
            side = _norm(side) if np.linalg.norm(side) > 0.15 else side_f
            up_l = np.cross(side, dk)
            ll = lf * 0.36 * math.sin(math.pi * (0.10 + 0.82 * s)) ** 0.8
            lw = 0.17 * (1.0 - 0.45 * s)
            for sgn in (1.0, -1.0):
                ld = _norm(side * sgn * 0.80 + dk * 0.48 - up_l * 0.32)
                tip = pk + ld * ll
                _add(V, F, M, W, [tuple(pk - dk * lw * 0.5), tuple(pk + dk * lw * 0.5), tuple(tip)],
                     [(0, 1, 2)], 1, [0.15 + 0.85 * s] * 3)
    for c in range(4):
        a = c * (2 * math.pi / 4) + rng.uniform(0, 0.5)
        cc = top - ax_top * 0.38 + np.array([math.cos(a) * 0.30, math.sin(a) * 0.30, rng.uniform(-0.08, 0.08)])
        r = rng.uniform(0.11, 0.15)
        vs, fs = [], []
        for i in range(4):
            th = math.pi * i / 3
            for k in range(6):
                ph = 2 * math.pi * k / 6
                vs.append((cc[0] + r * math.sin(th) * math.cos(ph), cc[1] + r * math.sin(th) * math.sin(ph), cc[2] + r * math.cos(th)))
        for i in range(3):
            for k in range(6):
                a0 = i * 6 + k
                a1 = i * 6 + (k + 1) % 6
                fs.append((a0, a1, a1 + 6, a0 + 6))
        _add(V, F, M, W, vs, fs, 2, [0.1] * len(vs))
    return V, F, M, W


def shrub_mesh(rng, radius, height, leaves):
    V, F, M, W = [], [], [], []
    for _ in range(leaves):
        d = np.array([rng.normal(0, 1), rng.normal(0, 1), abs(rng.normal(0, 1)) + 0.05])
        d = _norm(d)
        rr = rng.uniform(0.45, 1.0)
        c = np.array([d[0] * radius * rr, d[1] * radius * rr, d[2] * height * rr])
        n = _norm(d + rng.normal(0, 0.35, 3))
        t = _norm(np.cross(n, rng.normal(0, 1, 3)))
        b = np.cross(n, t)
        l = rng.uniform(0.28, 0.5)
        w = l * rng.uniform(0.38, 0.6)
        _add(V, F, M, W, [tuple(c - t * l * 0.5), tuple(c - b * w * 0.5), tuple(c + t * l * 0.5), tuple(c + b * w * 0.5)],
             [(0, 1, 2, 3)], 0, [0.6 + 0.4 * rr] * 4)
    for _ in range(5):
        a = rng.uniform(0, 2 * math.pi)
        p1 = np.array([math.cos(a) * radius * 0.4, math.sin(a) * radius * 0.4, height * 0.55])
        d = _norm(p1)
        s = _norm(np.cross(d, [0.0, 0.0, 1.0])) * 0.03
        _add(V, F, M, W, [(-s[0], -s[1], 0.0), (s[0], s[1], 0.0), tuple(p1 + s), tuple(p1 - s)], [(0, 1, 2, 3)], 1, [0.0, 0.0, 0.6, 0.6])
    return V, F, M, W


def _plant_data(name, data, mats):
    """Shared mesh with a `Wind` colour attribute (R = sway, G = height fraction, A = 1)."""
    V, F, M, W = data
    W = np.clip(np.asarray(W, dtype=np.float64), 0.0, 1.0)
    z = np.asarray(V, dtype=np.float64)[:, 2]
    zf = (z - z.min()) / max(float(z.max() - z.min()), 1e-6)
    col = np.stack([W, zf, np.zeros_like(W), np.ones_like(W)], axis=1)
    return C.mesh_data(name, V, F, mats=mats, face_mat=M, smooth=False, attrs={"Wind": col})


# --------------------------------------------------------------------------
# Placement
# --------------------------------------------------------------------------
class Spacing:
    def __init__(self, cell=5.0):
        self.cell = cell
        self.grid = {}

    def ok(self, x, y, d):
        cx, cy = int(math.floor(x / self.cell)), int(math.floor(y / self.cell))
        r = int(math.ceil(d / self.cell))
        for i in range(cx - r, cx + r + 1):
            for j in range(cy - r, cy + r + 1):
                for (px, py) in self.grid.get((i, j), ()):
                    if (px - x) ** 2 + (py - y) ** 2 < d * d:
                        return False
        return True

    def add(self, x, y):
        self.grid.setdefault((int(math.floor(x / self.cell)), int(math.floor(y / self.cell))), []).append((x, y))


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
    m_trunk = C.simple_material("Palm_Trunk", (0.27, 0.21, 0.15), 0.85)
    m_leaf = C.simple_material("Palm_Frond", (0.075, 0.19, 0.035), 0.45)
    m_coco = C.simple_material("Palm_Coconut", (0.16, 0.19, 0.05), 0.5)
    m_shrub = C.simple_material("Shrub_Leaf", (0.06, 0.16, 0.04), 0.4)
    m_stem = C.simple_material("Shrub_Stem", (0.14, 0.10, 0.06), 0.8)

    # three poses x two seed variants; pose 0 upright, 1 leaning, 2 young
    poses = [dict(height=11.5, lean=0.07, fronds=20, frond_len=4.4, upright=0.0),
             dict(height=9.8, lean=0.52, fronds=18, frond_len=4.1, upright=0.0),
             dict(height=6.4, lean=0.16, fronds=16, frond_len=3.7, upright=0.9)]
    palm_src = []
    for pi, pose in enumerate(poses):
        for v in range(2):
            rng = np.random.default_rng(100 + pi * 10 + v)
            palm_src.append(_plant_data("Palm_Pose%d_%d" % (pi + 1, v + 1), palm_mesh(rng, **pose),
                                        [m_trunk, m_leaf, m_coco]))
    shrub_src = []
    for v in range(4):
        rng = np.random.default_rng(200 + v)
        shrub_src.append(_plant_data("Shrub_%d" % (v + 1), shrub_mesh(rng, radius=1.1 + 0.35 * v, height=0.9 + 0.25 * v,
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
