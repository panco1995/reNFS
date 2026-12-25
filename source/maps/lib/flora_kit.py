"""Vegetation mesh generators: coconut palms and low coastal shrubs.

No modifiers and no drivers: the wind weight of every vertex is baked into a `Wind`
colour attribute (R = sway amount, G = height fraction) that a Godot shader can read.
Extracted from source/maps/atoll/scripts/flora.py; the map supplies placement (spacing,
corridor checks) and the palette materials Palm_* / Shrub_*.
"""
import math

import numpy as np

import blender_kit as C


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


def plant_data(name, data, mats):
    """Shared mesh with a `Wind` colour attribute (R = sway, G = height fraction, A = 1)."""
    V, F, M, W = data
    W = np.clip(np.asarray(W, dtype=np.float64), 0.0, 1.0)
    z = np.asarray(V, dtype=np.float64)[:, 2]
    zf = (z - z.min()) / max(float(z.max() - z.min()), 1e-6)
    col = np.stack([W, zf, np.zeros_like(W), np.ones_like(W)], axis=1)
    return C.mesh_data(name, V, F, mats=mats, face_mat=M, smooth=False, attrs={"Wind": col})
