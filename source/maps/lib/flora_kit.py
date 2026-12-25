"""Vegetation mesh generators: coconut palms, broadleaf trees, banana clumps,
pandanus, coastal shrubs, dune-grass tufts and alpine conifers.

No modifiers and no drivers: the wind weight of every vertex is baked into a `Wind`
colour attribute (R = sway amount, G = height fraction) that a Godot shader can read.
Extracted from source/maps/atoll/scripts/flora.py; the map supplies placement (spacing,
corridor checks) and the palette materials Palm_* / Shrub_* / Tree_* / Banana_* /
Pandanus_* / Grass_*.

Leaves are small folded cards (4 triangles each) instead of single flat triangles so the
plants read with volume from every side under the double-sided foliage shader.

Leaf cards also carry a UV channel (`u` = across the leaf, `v` = base 0 → tip 1) so the
Godot foliage shader can `discard` a procedural leaf silhouette (tapered / serrated edge)
without any alpha texture. Non-leaf parts (trunks, stems, coconuts) get UV (0.5, 0.5)
and are never cut.
"""
import math

import numpy as np

import blender_kit as C


# --------------------------------------------------------------------------
# Small helpers
# --------------------------------------------------------------------------
def _add(V, F, M, W, U, verts, faces, mat, weights, uvs=None):
    """Append a chunk; `uvs` is per-vertex (u, v) in the same order as `verts`
    (defaults to the neutral (0.5, 0.5) = never cut by the foliage shader)."""
    base = len(V)
    V.extend(verts)
    U.extend(uvs if uvs is not None else [(0.5, 0.5)] * len(verts))
    for f in faces:
        F.append(tuple(base + i for i in f))
        M.append(mat)
    W.extend(weights)


def _norm(v):
    n = np.linalg.norm(v)
    return v / n if n > 1e-9 else v


def _frame(axn):
    """Two unit vectors perpendicular to `axn`."""
    ref = np.array([0.0, 0.0, 1.0]) if abs(axn[2]) < 0.9 else np.array([1.0, 0.0, 0.0])
    u = _norm(np.cross(axn, ref))
    return u, np.cross(axn, u)


def _limb(V, F, M, W, U, p0, p1, r0, r1, sides=6, segs=3, mat=0, w0=0.0, w1=0.2, bend=None):
    """Tapered (optionally bent) cylinder from p0 to p1."""
    p0 = np.asarray(p0, dtype=np.float64)
    p1 = np.asarray(p1, dtype=np.float64)
    ax = p1 - p0
    length = float(np.linalg.norm(ax))
    if length < 1e-6:
        return
    axn = ax / length
    u, w = _frame(axn)
    ang = np.arange(sides) * (2.0 * math.pi / sides)
    base = len(V)
    for i in range(segs + 1):
        t = i / segs
        c = p0 + ax * t
        if bend is not None:
            c = c + np.asarray(bend, dtype=np.float64) * math.sin(math.pi * t)
        r = r0 + (r1 - r0) * t
        V.extend([tuple(c + r * (math.cos(a) * u + math.sin(a) * w)) for a in ang])
        W.extend([w0 + (w1 - w0) * t] * sides)
        U.extend([(0.5, 0.5)] * sides)
    for i in range(segs):
        for k in range(sides):
            a = base + i * sides + k
            b = base + i * sides + (k + 1) % sides
            F.append((a, b, b + sides, a + sides))
            M.append(mat)


def _folded_leaf(V, F, M, W, U, base, d, length, width, rng, mat=0, w0=0.25, w1=0.75, ridge=0.20):
    """Diamond leaf folded along its midrib (5 verts, 4 tris) — reads as a curved leaf
    from every side instead of a flat sliver."""
    d = _norm(np.asarray(d, dtype=np.float64))
    ref = rng.normal(0.0, 1.0, 3)
    side = np.cross(d, ref)
    if np.linalg.norm(side) < 1e-4:
        side = np.array([1.0, 0.0, 0.0])
    side = _norm(side)
    up = np.cross(side, d)
    base = np.asarray(base, dtype=np.float64)
    mid = base + d * (length * 0.55)
    tip = base + d * length
    lv = mid - side * (width * 0.5) - up * (width * ridge)
    rv = mid + side * (width * 0.5) - up * (width * ridge)
    ridge_v = mid + up * (width * ridge * 0.85)
    # UV: diamond card (base 0,0.5-left, ridge mid, right, tip) — the shader cuts a
    # serrated leaf edge inside this diamond
    _add(V, F, M, W, U, [tuple(base), tuple(lv), tuple(ridge_v), tuple(rv), tuple(tip)],
         [(0, 1, 2), (1, 4, 2), (2, 4, 3), (2, 3, 0)], mat, [w0, w1 * 0.85, w1 * 0.9, w1 * 0.85, w1],
         uvs=[(0.5, 0.0), (0.04, 0.5), (0.5, 0.5), (0.96, 0.5), (0.5, 1.0)])


# --------------------------------------------------------------------------
# Generators
# --------------------------------------------------------------------------
def palm_mesh(rng, height, lean, fronds, frond_len, upright=0.0, trunk_r=0.21):
    """Coconut palm: gently curved trunk, drooping feather fronds, coconuts.
    `lean` is the fraction of the height the crown shifts sideways (0.05-0.20 for an
    upright palm; the old 0.52 read as a tree about to fall over)."""
    V, F, M, W, U = [], [], [], [], []

    def center(t):
        # a single smooth lean in +X (no sideways S-bulge — that made trunks look crooked)
        return np.array([lean * height * (t ** 1.7), 0.02 * lean * height * math.sin(math.pi * t),
                         height * (t - 0.06 * lean * t * t)])

    nseg, nsid = 14, 10        # was 10 x 6: round trunk silhouette + smooth base flare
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
        U.extend([(0.5, 0.5)] * nsid)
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
            # midrib strip: UV stays neutral (0.5, 0.5) so the leaf cutout never eats it
            _add(V, F, M, W, U,
                 [tuple(p0 - s0 * w0), tuple(p0 + s0 * w0), tuple(p1 + s0 * w1), tuple(p1 - s0 * w1)],
                 [(0, 1, 2, 3)], 1, [0.15 + 0.85 * k / nfr] * 4)
        for k in range(1, nfr + 1):
            pk, dk = spine[k]
            s = k / nfr
            side = np.cross(dk, [0.0, 0.0, 1.0])
            side = _norm(side) if np.linalg.norm(side) > 0.15 else side_f
            up_l = np.cross(side, dk)
            ll = lf * 0.38 * math.sin(math.pi * (0.10 + 0.82 * s)) ** 0.8
            lw = 0.27 * (1.0 - 0.40 * s)
            for sgn in (1.0, -1.0):
                ld = _norm(side * sgn * 0.80 + dk * 0.46 - up_l * 0.30)
                # leaflet = folded diamond (5 verts, 4 tris): the midrib ridge stands proud
                # of the two edge verts, so the leaflet reads as a creased, curved blade from
                # every side instead of a flat sliver; UV diamond lets the foliage shader cut
                # the serrated edge (base 0,0.5 / left / ridge / right / tip)
                lat = _norm(np.cross(ld, up_l))
                mid = pk + ld * (ll * 0.55)
                lv = mid + lat * (lw * 0.5) - up_l * (lw * 0.18)
                rv = mid - lat * (lw * 0.5) - up_l * (lw * 0.18)
                ridge_v = mid + up_l * (lw * 0.18 * 0.85)
                tip = pk + ld * ll
                w_lo = 0.15 + 0.85 * s
                w_hi = min(1.0, 0.25 + 0.85 * s)
                _add(V, F, M, W, U,
                     [tuple(pk), tuple(lv), tuple(ridge_v), tuple(rv), tuple(tip)],
                     [(0, 1, 2), (1, 4, 2), (2, 4, 3), (2, 3, 0)], 1,
                     [w_lo, w_lo + 0.85 * (w_hi - w_lo), w_lo + 0.9 * (w_hi - w_lo),
                      w_lo + 0.85 * (w_hi - w_lo), w_hi],
                     uvs=[(0.5, 0.0), (0.04, 0.5), (0.5, 0.5), (0.96, 0.5), (0.5, 1.0)])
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
        _add(V, F, M, W, U, vs, fs, 2, [0.1] * len(vs))
    return V, F, M, W, U


def shrub_mesh(rng, radius, height, leaves):
    """Low coastal bush: short branching stems carrying a dome of folded leaf clusters."""
    V, F, M, W, U = [], [], [], [], []
    nst = 5
    for k in range(nst):
        a = 2 * math.pi * k / nst + rng.uniform(-0.3, 0.3)
        lean = rng.uniform(0.30, 0.55)
        p0 = np.array([math.cos(a) * radius * 0.06, math.sin(a) * radius * 0.06, 0.0])
        p1 = np.array([math.cos(a) * radius * lean, math.sin(a) * radius * lean,
                       height * rng.uniform(0.38, 0.68)])
        d = _norm(p1 - p0)
        s = _norm(np.cross(d, [0.0, 0.0, 1.0])) * 0.022
        w = np.cross(d, s)
        for ax in (s, w):
            _add(V, F, M, W, U, [tuple(p0 - ax), tuple(p0 + ax), tuple(p1 + ax), tuple(p1 - ax)],
                 [(0, 1, 2, 3)], 1, [0.0, 0.0, 0.35, 0.35])
    ncl = max(6, leaves // 7)
    clusters = []
    for c in range(ncl):
        th = rng.uniform(0.0, 2 * math.pi)
        ph = rng.uniform(0.12, 1.35)            # 0 = straight up, ~1.35 = near horizontal
        rr = rng.uniform(0.5, 0.98)
        clusters.append(np.array([math.sin(ph) * math.cos(th) * radius * rr,
                                  math.sin(ph) * math.sin(th) * radius * rr,
                                  height * 0.30 + math.cos(ph) * height * 0.62 * rr]))
    for _ in range(leaves):
        cc = clusters[int(rng.integers(0, ncl))]
        out = _norm(cc - np.array([0.0, 0.0, height * 0.15]))
        d = _norm(out * 0.6 + rng.normal(0.0, 0.55, 3))
        l = rng.uniform(0.30, 0.50)
        base = cc - d * (l * 0.35)
        _folded_leaf(V, F, M, W, U, base, d, l, l * rng.uniform(0.46, 0.66), rng,
                     mat=0, w0=0.55 + 0.2 * rng.random(), w1=0.95, ridge=0.24)
    return V, F, M, W, U


def tree_mesh(rng, height=6.6, crown_r=2.7, trunk_r=0.26, leaves=15):
    """Broadleaf coastal tree: flared trunk, forked main limbs, two-tier dome of branch
    tips carrying many small folded leaves (full crown, not a few bare sticks with giant
    leaves).  Leaves per cluster `leaves`; the crown stays inside `crown_r` so the
    roadside-clearance envelope is unchanged."""
    V, F, M, W, U = [], [], [], [], []
    fork = np.array([rng.uniform(-0.16, 0.16), rng.uniform(-0.18, 0.18), height * 0.40])
    _limb(V, F, M, W, U, (0.0, 0.0, 0.0), fork, trunk_r * 1.30, trunk_r * 0.80,
          sides=7, segs=4, mat=0, w0=0.0, w1=0.10, bend=(0.10, 0.04, 0.0))
    crown_c = np.array([fork[0], fork[1], height * 0.68])
    centers = []                    # branch-tip cluster centres
    parents = []                    # index of the cluster the branch hangs off (-1 = fork)
    # top of the dome
    centers.append(crown_c + np.array([0.0, 0.0, crown_r * 0.36]))
    parents.append(-1)
    # tier 1: inner ring of 5 — main limbs straight from the fork
    n_in = 5
    a0 = rng.uniform(0.0, 6.283)
    for k in range(n_in):
        a = a0 + 2.0 * math.pi * k / n_in + rng.uniform(-0.25, 0.25)
        rr = crown_r * rng.uniform(0.32, 0.52)
        zz = crown_c[2] + rng.uniform(-0.04, 0.16) * crown_r
        centers.append(np.array([crown_c[0] + math.cos(a) * rr,
                                 crown_c[1] + math.sin(a) * rr, zz]))
        parents.append(-1)
    # tier 2: outer ring of 6 — secondary branches off the nearest inner limb
    n_out = 6
    for k in range(n_out):
        a = a0 + 2.0 * math.pi * (k + 0.5) / n_out + rng.uniform(-0.18, 0.18)
        rr = crown_r * rng.uniform(0.62, 0.82)
        zz = crown_c[2] + rng.uniform(-0.16, 0.03) * crown_r
        centers.append(np.array([crown_c[0] + math.cos(a) * rr,
                                 crown_c[1] + math.sin(a) * rr, zz]))
        rel = (a - a0) % (2.0 * math.pi)
        k_near = int(round(rel / (2.0 * math.pi / n_in))) % n_in
        parents.append(1 + k_near)
    for i, cc in enumerate(centers):
        if parents[i] < 0:
            p0 = fork
        else:
            p0 = fork + (centers[parents[i]] - fork) * 0.58
        end = fork + (cc - fork) * 0.86
        _limb(V, F, M, W, U, p0, end, trunk_r * 0.44, trunk_r * 0.14,
              sides=5, segs=2, mat=0, w0=0.10, w1=0.26)
    for cc in centers:
        out = _norm(cc - crown_c + np.array([0.0, 0.0, 0.45]))
        for _ in range(leaves):
            d = _norm(out * 0.45 + rng.normal(0.0, 0.72, 3))
            l = rng.uniform(0.42, 0.74)
            base = cc - d * l * rng.uniform(0.30, 0.58)
            _folded_leaf(V, F, M, W, U, base, d, l, l * rng.uniform(0.58, 0.80), rng,
                         mat=1, w0=0.35, w1=0.80, ridge=0.22)
    return V, F, M, W, U

def banana_mesh(rng, height=2.4, shoots=3, leaves=4):
    """Banana clump: several pseudostems carrying big arching paddle leaves
    (V-folded strips, 4 segments each)."""
    V, F, M, W, U = [], [], [], [], []
    for s in range(shoots):
        a = 2 * math.pi * s / shoots + rng.uniform(-0.4, 0.4)
        spread = rng.uniform(0.15, 0.42) if shoots > 1 else 0.0
        bx, by = math.cos(a) * spread, math.sin(a) * spread
        h = height * rng.uniform(0.75, 1.08)
        top = np.array([bx + math.cos(a) * 0.18 * h, by + math.sin(a) * 0.18 * h, h])
        _limb(V, F, M, W, U, (bx, by, 0.0), top, 0.14, 0.09, sides=6, segs=3,
              mat=1, w0=0.0, w1=0.14)
        for l in range(leaves):
            phi = 2 * math.pi * l / leaves + a + rng.uniform(-0.3, 0.3)
            lf = rng.uniform(1.35, 1.85)
            elev0 = math.radians(rng.uniform(64.0, 82.0))
            lw0 = rng.uniform(0.24, 0.36)
            nseg = 6
            hx, hy = math.cos(phi), math.sin(phi)
            side = np.array([-hy, hx, 0.0])
            p = top + np.array([0.0, 0.0, 0.03])
            rows = []
            for k in range(nseg + 1):
                t = k / nseg
                el = elev0 - math.radians(115.0) * t
                dd = np.array([hx * math.cos(el), hy * math.cos(el), math.sin(el)])
                nrm = np.cross(dd, side)
                if nrm[2] < 0.0:
                    nrm = -nrm
                nrm = _norm(nrm)
                w = lw0 * (math.sin(math.pi * (0.10 + 0.82 * t)) ** 0.55)
                rows.append((p.copy(), side * w, nrm * (w * 0.22), 0.12 + 0.84 * t))
                p = p + dd * (lf / nseg)
            for k in range(nseg):
                p0, s0, n0, w0 = rows[k]
                p1, s1, n1, w1 = rows[k + 1]
                l0, r0, c0 = p0 - s0, p0 + s0, p0 + n0
                l1, r1, c1 = p1 - s1, p1 + s1, p1 + n1
                # strip UV: left edge 0 / midrib 0.5 / right edge 1, v = 0..1 along the leaf
                # (the shader cuts the paddle silhouette + torn edge into this strip)
                _add(V, F, M, W, U, [tuple(l0), tuple(c0), tuple(c1), tuple(l1)],
                     [(0, 1, 2, 3)], 0, [w0, w0, w1, w1],
                     uvs=[(0.0, k / nseg), (0.5, k / nseg), (0.5, (k + 1) / nseg), (0.0, (k + 1) / nseg)])
                _add(V, F, M, W, U, [tuple(c0), tuple(r0), tuple(r1), tuple(c1)],
                     [(0, 1, 2, 3)], 0, [w0, w0, w1, w1],
                     uvs=[(0.5, k / nseg), (1.0, k / nseg), (1.0, (k + 1) / nseg), (0.5, (k + 1) / nseg)])
    return V, F, M, W, U


def pandanus_mesh(rng, height=1.9, branches=3, leaves=12):
    """Pandanus / screw pine: forked trunk carrying rosettes of spiralling strap leaves."""
    V, F, M, W, U = [], [], [], [], []
    top = np.array([0.0, 0.0, height * 0.42])
    _limb(V, F, M, W, U, (0.0, 0.0, 0.0), top, 0.17, 0.13, sides=6, segs=2,
          mat=0, w0=0.0, w1=0.08)
    tips = []
    for b in range(branches):
        a = 2 * math.pi * b / branches + rng.uniform(-0.4, 0.4)
        rad = rng.uniform(0.5, 0.95)
        tip = top + np.array([math.cos(a) * rad, math.sin(a) * rad, height * rng.uniform(0.28, 0.46)])
        _limb(V, F, M, W, U, top, tip, 0.10, 0.07, sides=5, segs=2, mat=0, w0=0.08, w1=0.16)
        tips.append(tip)
    for tip in tips:
        for l in range(leaves):
            ang = 2 * math.pi * l / leaves + rng.uniform(-0.15, 0.15)
            t = l / max(leaves - 1, 1)
            elev = math.radians(72.0 - 98.0 * t)
            ll = rng.uniform(0.85, 1.35)
            nseg = 3
            hx, hy = math.cos(ang), math.sin(ang)
            side = np.array([-hy, hx, 0.0])
            p = tip.copy()
            rows = []
            for k in range(nseg + 1):
                s = k / nseg
                el = elev - math.radians(38.0) * s
                dd = np.array([hx * math.cos(el), hy * math.cos(el), math.sin(el)])
                w = 0.075 * (1.0 - 0.55 * s)
                rows.append((p.copy(), side * w, 0.12 + 0.80 * s))
                p = p + dd * (ll / nseg)
            for k in range(nseg):
                p0, s0, w0 = rows[k]
                p1, s1, w1 = rows[k + 1]
                _add(V, F, M, W, U, [tuple(p0 - s0), tuple(p0 + s0), tuple(p1 + s1), tuple(p1 - s1)],
                     [(0, 1, 2, 3)], 1, [w0, w0, w1, w1],
                     uvs=[(0.0, k / nseg), (1.0, k / nseg), (1.0, (k + 1) / nseg), (0.0, (k + 1) / nseg)])
    return V, F, M, W, U


def grass_mesh(rng, blades=14, height=0.8, radius=0.32):
    """Dune-grass tuft: bent blades fanning out in all directions (double-sided shader)."""
    V, F, M, W, U = [], [], [], [], []
    for b in range(blades):
        a = 2 * math.pi * b / blades + rng.uniform(-0.35, 0.35)
        r = rng.uniform(0.04, radius)
        lean = rng.uniform(0.25, 0.85)
        h = height * rng.uniform(0.65, 1.15)
        hdir = np.array([math.cos(a), math.sin(a), 0.0])
        side = np.array([-math.sin(a), math.cos(a), 0.0])
        p0 = hdir * r
        p1 = p0 + np.array([0.0, 0.0, 1.0]) * (h * 0.58) + hdir * (lean * h * 0.16)
        p2 = p1 + np.array([0.0, 0.0, 1.0]) * (h * 0.34) + hdir * (lean * h * 0.40)
        w0 = rng.uniform(0.045, 0.075)
        # strip UV: v = 0 base → 0.58 mid → 1 tip (shader tapers it to a blade point)
        _add(V, F, M, W, U, [tuple(p0 - side * w0), tuple(p0 + side * w0),
                             tuple(p1 + side * w0 * 0.85), tuple(p1 - side * w0 * 0.85)],
             [(0, 1, 2, 3)], 0, [0.10, 0.10, 0.55, 0.55],
             uvs=[(0.0, 0.0), (1.0, 0.0), (1.0, 0.58), (0.0, 0.58)])
        _add(V, F, M, W, U, [tuple(p1 - side * w0 * 0.85), tuple(p1 + side * w0 * 0.85),
                             tuple(p2 + side * w0 * 0.30), tuple(p2 - side * w0 * 0.30)],
             [(0, 1, 2, 3)], 0, [0.55, 0.55, 0.96, 0.96],
             uvs=[(0.0, 0.58), (1.0, 0.58), (1.0, 1.0), (0.0, 1.0)])
    return V, F, M, W, U


def plant_data(name, data, mats):
    """Shared mesh with a `Wind` colour attribute (R = sway, G = height fraction, A = 1)
    plus per-corner UVs for the foliage shader's procedural leaf cutout."""
    V, F, M, W, U = data
    W = np.clip(np.asarray(W, dtype=np.float64), 0.0, 1.0)
    z = np.asarray(V, dtype=np.float64)[:, 2]
    zf = (z - z.min()) / max(float(z.max() - z.min()), 1e-6)
    col = np.stack([W, zf, np.zeros_like(W), np.ones_like(W)], axis=1)
    # faces mix tris and quads -> flatten per-corner UVs in loop order (L, 2)
    uv = np.asarray([U[i] for f in F for i in f], dtype=np.float64)
    return C.mesh_data(name, V, F, mats=mats, face_mat=M, smooth=False, uv=uv,
                       attrs={"Wind": col})


def conifer_mesh(rng, height=8.0, radius=1.8, tiers=8, branches=6, trunk_r=0.18):
    """Alpine conifer (spruce / fir): straight tapered trunk with whorls of drooping
    branch cards, narrowing to a pointed spire.  Branch cards reuse the folded-leaf
    diamond (4 tris, UV cut by the foliage shader) so a whole tree is ~280 tris."""
    V, F, M, W, U = [], [], [], [], []
    _limb(V, F, M, W, U, (0.0, 0.0, 0.0), (0.0, 0.0, height * 0.96), trunk_r, 0.02,
          sides=6, segs=5, mat=0, w0=0.0, w1=0.16)
    z0 = height * 0.14
    for i in range(tiers):
        t = i / max(tiers - 1, 1)
        z = z0 + (height * 0.84 - z0) * t
        r = radius * (1.0 - 0.88 * t) + 0.10
        nb = branches + (1 if i % 2 == 0 else 0)
        a0 = rng.uniform(0.0, 6.283)
        for k in range(nb):
            a = a0 + 2.0 * math.pi * k / nb + rng.uniform(-0.18, 0.18)
            droop = rng.uniform(0.34, 0.60)
            d = _norm(np.array([math.cos(a), math.sin(a), -droop]))
            l = r * rng.uniform(0.88, 1.12)
            base = np.array([math.cos(a), math.sin(a), 0.0]) * (0.10 * r) + np.array([0.0, 0.0, z])
            _folded_leaf(V, F, M, W, U, base, d, l, l * rng.uniform(0.46, 0.60), rng,
                         mat=1, w0=0.10 + 0.30 * t, w1=0.45 + 0.25 * t, ridge=0.26)
    # pointed top: two crossed upright cards
    for _ in range(2):
        a = rng.uniform(0.0, 6.283)
        d = _norm(np.array([math.cos(a) * 0.20, math.sin(a) * 0.20, 1.0]))
        _folded_leaf(V, F, M, W, U, (0.0, 0.0, height * 0.86), d, height * 0.20, height * 0.11, rng,
                     mat=1, w0=0.55, w1=0.85, ridge=0.24)
    return V, F, M, W, U
