"""Beach life prop mesh generators (pure geometry, no bpy scene objects).

Rowboats / kayaks / surfboards / beach umbrellas / buoys / life rings / crates — the
"someone actually lives on this atoll" layer that the reef / villa backdrop was missing.
Extracted alongside source/maps/lib/reef_kit.py; the map supplies placement and the
`Prop_*` palette materials (new prefix, see palette.NAME_PREFIXES).

Conventions: every generator returns (V, F, M) with `M` the per-face material slot, and
the origin sits on the ground / waterline the way placement expects:
  - boat: bow +X, origin on the gunwale line (hull extends down to -height)
  - kayak / surfboard: long axis +X, origin on the sand
  - umbrella: pole base at the origin, canopy above
  - buoy: origin at the waterline (float body straddles z = 0)
  - life ring: lying flat on the deck (axis +Z)
  - crate: origin on its bottom face
"""
import math

import numpy as np

import blender_kit as C


# --------------------------------------------------------------------------
# Helpers
# --------------------------------------------------------------------------
def _loft(rings, closed=False, flip=False):
    """Skin consecutive rings (each a list of K points) into quads."""
    V, F = [], []
    K = len(rings[0])
    for r in rings:
        V.extend(tuple(float(c) for c in p) for p in r)
    kr = K if closed else K - 1
    for i in range(len(rings) - 1):
        for k in range(kr):
            a = i * K + k
            b = i * K + (k + 1) % K
            c = (i + 1) * K + (k + 1) % K
            d = (i + 1) * K + k
            F.append((a, d, c, b) if flip else (a, b, c, d))
    return V, F


# --------------------------------------------------------------------------
# Generators
# --------------------------------------------------------------------------
def boat_mesh(rng, length=3.4, beam=1.35, height=0.52):
    """Open rowing boat: lofted U hull with real thickness (inner shell + gunwale rim),
    transom / bow caps and two thwart benches.

    Hull stations are resampled between the original 7 control lines (same outline),
    and the U section is a superellipse sampled at 11 points across instead of 7, so the
    bilge / sides read round under the 40 deg sharp-edge split.

    Slots: 0 hull exterior, 1 gunwale stripe, 2 interior wood (inner shell / thwarts / caps).
    """
    mb = C.MB()
    half = beam * 0.5
    ct = [0.0, 0.16, 0.34, 0.52, 0.70, 0.86, 1.0]
    cw = [0.80, 0.93, 1.0, 0.97, 0.82, 0.56, 0.10]
    cz = [-0.84, -0.93, -1.0, -0.98, -0.90, -0.76, -0.52]
    ts = [0.0, 0.08, 0.16, 0.25, 0.34, 0.43, 0.52, 0.61, 0.70, 0.78, 0.86, 0.93, 1.0]
    K = 11
    sp = 2.2                                        # superellipse exponent ≈ the old profile

    def ring(t, inset, lift):
        w = half * inset * float(np.interp(t, ct, cw))
        hb = height * float(-np.interp(t, ct, cz))
        x = (t - 0.5) * length
        out = []
        for k in range(K):
            a = math.pi * (k / (K - 1)) - math.pi * 0.5     # port gunwale -> keel -> starboard
            s = math.sin(a)
            y = w * 0.955 * math.copysign(abs(s) ** (2.0 / sp), s)
            z = -hb * abs(math.cos(a)) ** (2.0 / sp)
            if lift:
                z = z + lift * (-z / max(hb, 1e-6))
                if z > -1e-6:
                    z = -0.05
            out.append((x, y, z))
        return out

    outer = [ring(t, 1.0, 0.0) for t in ts]
    inner = [ring(t, 0.90, 0.075) for t in ts]
    Vo, Fo = _loft(outer)
    mb.add(Vo, Fo, mat=0)
    Vi, Fi = _loft(inner, flip=True)
    mb.add(Vi, Fi, mat=2)

    # gunwale rim: outer top edge -> inner top edge (both sides)
    for k in (0, K - 1):
        vv, ff = [], []
        for i in range(len(ts)):
            o = outer[i][k]
            n = inner[i][k]
            vv.extend([o, n])
        for i in range(len(ts) - 1):
            a = i * 2
            b = a + 2
            if k == 0:      # port: outer -> inner is +y, want normal +z
                ff.append((a, b, b + 1, a + 1))
            else:           # starboard: outer -> inner is -y, reverse
                ff.append((a, a + 1, b + 1, b))
        mb.add(vv, ff, mat=1)

    # end caps: outer shell closed (hull colour), inner shell closed (wood)
    mb.add(outer[0], [tuple(range(K - 1, -1, -1))], mat=0)   # stern, faces -X
    mb.add(outer[-1], [tuple(range(K))], mat=0)              # bow, faces +X
    mb.add(inner[0], [tuple(range(K))], mat=2)               # inner stern faces +X
    mb.add(inner[-1], [tuple(range(K - 1, -1, -1))], mat=2)  # inner bow faces -X

    # two thwart benches inside (half width kept just inside the inner shell at that
    # height — the old 0.90 outer-beam width poked a few cm through the hull sides)
    for t in (0.30, 0.62):
        w = half * 0.82 * float(np.interp(t, ct, cw))
        mb.box(((t - 0.5) * length, 0.0, -0.085), (0.24, 2.0 * w, 0.045), mat=2)
    return mb.v, mb.f, mb.m


def kayak_mesh(rng, length=3.1, beam=0.60, depth=0.22):
    """Touring kayak: pointed both ends, closed deck on top, dark seat well.

    Hull stations are resampled between the original control lines and the U section is
    a half ellipse sampled at 9 points (was 5, straight-sided); the deck is cambered
    across instead of a single flat strip.

    Slots: 0 hull, 1 seat / deck trim.
    """
    mb = C.MB()
    half = beam * 0.5
    ct = [0.0, 0.12, 0.30, 0.50, 0.70, 0.88, 1.0]
    cw = [0.14, 0.62, 0.92, 1.0, 0.94, 0.60, 0.10]
    cd = [0.62, 0.86, 0.97, 1.0, 0.96, 0.80, 0.52]
    ts = [0.0, 0.06, 0.12, 0.21, 0.30, 0.40, 0.50, 0.60, 0.70, 0.79, 0.88, 0.94, 1.0]
    K = 9
    rings, crowns, xs = [], [], []
    for t in ts:
        w = half * float(np.interp(t, ct, cw))
        h = depth * float(np.interp(t, ct, cd))
        x = (t - 0.5) * length
        xs.append(x)
        crowns.append(0.030 * float(np.interp(t, ct, cw)))
        rings.append([(x, -w * math.cos(math.pi * k / (K - 1)), -h * math.sin(math.pi * k / (K - 1)))
                      for k in range(K)])
    V, F = _loft(rings, flip=False)
    mb.add(V, F, mat=0)
    # cambered deck strip across the gunwales (faces up)
    dv, df = [], []
    for i, r in enumerate(rings):
        dv.extend([r[0], (xs[i], 0.0, crowns[i]), r[-1]])
    for i in range(len(rings) - 1):
        a = i * 3
        b = a + 3
        df.append((a, b, b + 1, a + 1))
        df.append((a + 1, b + 1, b + 2, a + 2))
    mb.add(dv, df, mat=0)
    # end caps: hull section + deck crown point
    for idx, rev in ((0, True), (-1, False)):
        rr = rings[idx]
        order = list(range(K - 1, -1, -1)) if rev else list(range(K))
        cap = [rr[i] for i in order] + [(xs[idx], 0.0, crowns[idx])]
        mb.add(cap, [tuple(range(K + 1))], mat=0)
    # cockpit rim + seat back
    mb.box((0.0, 0.0, 0.015), (0.86, 0.42, 0.035), mat=1)
    mb.box((-0.34, 0.0, 0.05), (0.05, 0.40, 0.15), mat=1)
    return mb.v, mb.f, mb.m


def surfboard_mesh(rng, length=2.05, width=0.52, thick=0.075):
    """Shortboard lying flat: closed lofted ring with a rocker curve.  Single material slot.

    Outline resampled to 12 stations (was 8) and the section is a superellipse sampled
    at 12 points around (was an 8-point loop), so the rail is round and the deck flat.
    """
    ts = [0.0, 0.07, 0.16, 0.26, 0.36, 0.46, 0.56, 0.66, 0.76, 0.86, 0.94, 1.0]
    ct = [0.0, 0.10, 0.26, 0.46, 0.66, 0.82, 0.94, 1.0]
    cw = [0.30, 0.66, 0.90, 1.0, 0.95, 0.74, 0.42, 0.07]
    K = 12
    sp = 2.5
    rings = []
    for t in ts:
        hw = width * 0.5 * float(np.interp(t, ct, cw))
        x = (t - 0.5) * length
        zt = 0.030 + 0.02 * math.sin(math.pi * t)
        zb = 0.0 + 0.004 * math.sin(math.pi * t)
        zc, b = 0.5 * (zt + zb), 0.5 * (zt - zb)
        ring = []
        for k in range(K):
            a = 0.5 * math.pi + 2 * math.pi * k / K        # start at the deck crown
            cs, sn = math.cos(a), math.sin(a)
            ring.append((x, hw * math.copysign(abs(cs) ** (2.0 / sp), cs),
                         zc + b * math.copysign(abs(sn) ** (2.0 / sp), sn)))
        rings.append(ring)
    mb = C.MB()
    V, F = _loft(rings, closed=True, flip=False)
    mb.add(V, F, mat=0)
    for idx, flip in ((0, True), (-1, False)):
        rr = rings[idx]
        mb.add(rr, [tuple(range(len(rr) - 1, -1, -1)) if flip else tuple(range(len(rr)))], mat=0)
    # fin
    mb.add([(0.62, 0.0, 0.0), (0.86, 0.0, 0.0), (0.74, 0.0, -0.16)],
           [(0, 1, 2), (2, 1, 0)], mat=0)
    return mb.v, mb.f, mb.m


def umbrella_mesh(rng, R=1.18, height=2.45):
    """Beach umbrella: pole + domed canvas canopy (double-sided, scalloped rim) + rib tips.

    Canopy is a 24-gon (was 12) with a mid ring on a slightly domed shoulder so the
    canvas curves instead of being a single cone; 12 ribs with a scalloped hem between
    them, rib tips poking past the rim, and a ferrule capping the pole at the apex.

    Slots: 0 canvas, 1 pole (wood).
    """
    mb = C.MB()
    mb.cyl((0.0, 0.0, 0.0), (0.0, 0.0, height + 0.18), 0.035, 0.028, sides=8, mat=1, caps=False)
    apex_z = height + 0.20
    rim_z = height - 0.32
    n = 24
    cv, cf = [], []
    cv.append((0.0, 0.0, apex_z))                           # 0 = apex
    for i in range(n):
        a = 2 * math.pi * i / n
        rr = R * (0.94 + 0.06 * math.sin(3 * a + 0.7))
        sag = 0.05 * abs(math.sin(6 * a))                   # 12 scallops, ribs on even i
        zr = rim_z - sag
        zm = apex_z - (apex_z - zr) * (0.55 ** 1.32)        # domed shoulder
        cv.append((rr * 0.55 * math.cos(a), rr * 0.55 * math.sin(a), zm))   # mid ring
        cv.append((rr * math.cos(a), rr * math.sin(a), zr))                 # rim ring
    for i in range(n):
        j = (i + 1) % n
        mi, mj = 1 + 2 * i, 1 + 2 * j
        ri, rj = mi + 1, mj + 1
        cf.append((0, mi, mj))                 # outer apex fan
        cf.append((0, mj, mi))                 # inner apex fan
        cf.append((mi, ri, rj, mj))            # outer shoulder band
        cf.append((mi, mj, rj, ri))            # inner shoulder band
    mb.add(cv, cf, mat=0)
    # rib tips poking past the rim (one per rib, even i)
    for i in range(0, n, 2):
        p = cv[2 + 2 * i]
        tip = (p[0] * 1.03, p[1] * 1.03, p[2] - 0.025)
        mb.cyl(p, tip, 0.012, 0.008, sides=4, mat=1, caps=False)
    # ferrule capping the pole at the apex
    mb.cyl((0.0, 0.0, apex_z - 0.02), (0.0, 0.0, apex_z + 0.05), 0.030, 0.018, sides=6, mat=1)
    return mb.v, mb.f, mb.m


def buoy_mesh(rng, R=0.30):
    """Channel buoy: lathed float with a red / white band, mast and top light cap.

    The lathe is 14-sided with a densified 12-station profile (was 9-sided / 7 stations)
    so the float is round instead of a faceted cone; the mast is an 8-sided tapered
    tube and the top light is an octagonal lantern with a domed cap (was a square box).
    The painted band keeps its exact z range (-0.03 .. 0.10 m).

    Origin at the waterline; slots: 0 red, 1 white, 2 dark trim (mast).
    """
    prof = [(-0.20, 0.060), (-0.155, 0.150), (-0.105, 0.232), (-0.062, 0.286), (-0.03, R),
            (0.035, R * 0.945), (0.10, R * 0.88), (0.16, 0.205), (0.22, 0.16),
            (0.27, 0.105), (0.31, 0.075), (0.36, 0.060)]
    n = 14
    V, F, M = [], [], []
    for (z, r) in prof:
        for i in range(n):
            a = 2 * math.pi * i / n
            V.append((r * math.cos(a), r * math.sin(a), z))
    for k in range(len(prof) - 1):
        for i in range(n):
            a = k * n + i
            b = k * n + (i + 1) % n
            c = (k + 1) * n + (i + 1) % n
            d = (k + 1) * n + i
            F.append((a, b, c, d))
            zc = 0.5 * (prof[k][0] + prof[k + 1][0])
            M.append(1 if -0.035 < zc < 0.105 else 0)
    # bottom cap (faces down: reversed ring)
    F.append(tuple(range(n - 1, -1, -1)))
    M.append(0)
    # mast: 8-sided tapered tube from the neck to the light, capped
    base = len(V)
    ms = 8
    for (z, r) in ((0.34, 0.032), (0.60, 0.025), (0.86, 0.020)):
        for i in range(ms):
            a = 2 * math.pi * i / ms
            V.append((r * math.cos(a), r * math.sin(a), z))
    for k in range(2):
        for i in range(ms):
            a = base + k * ms + i
            b = base + k * ms + (i + 1) % ms
            c = base + (k + 1) * ms + (i + 1) % ms
            d = base + (k + 1) * ms + i
            F.append((a, b, c, d))
            M.append(2)
    F.append(tuple(base + 2 * ms + i for i in range(ms)))
    M.append(2)
    # top light: octagonal lantern + domed cap
    b = len(V)
    ls = 8
    for (z, r) in ((0.86, 0.050), (0.935, 0.056), (0.965, 0.030)):
        for i in range(ls):
            a = 2 * math.pi * i / ls
            V.append((r * math.cos(a), r * math.sin(a), z))
    for k in range(2):
        for i in range(ls):
            a = b + k * ls + i
            b2 = b + k * ls + (i + 1) % ls
            c = b + (k + 1) * ls + (i + 1) % ls
            d = b + (k + 1) * ls + i
            F.append((a, b2, c, d))
            M.append(2)
    F.append(tuple(b + 2 * ls + i for i in range(ls)))
    M.append(2)
    F.append(tuple(b + i for i in range(ls - 1, -1, -1)))    # lantern underside
    M.append(2)
    return V, F, M


def life_ring_mesh(rng, R=0.32, r=0.075):
    """Torus life ring banded red / white.  Lying flat (axis +Z).  Slots: 0 white, 1 red."""
    nu, nv = 16, 8
    V, F, M = [], [], []
    for i in range(nu):
        a = 2 * math.pi * i / nu
        for k in range(nv):
            b = 2 * math.pi * k / nv
            rr = R + r * math.cos(b)
            V.append((rr * math.cos(a), rr * math.sin(a), r * math.sin(b) + r))
    for i in range(nu):
        i2 = (i + 1) % nu
        for k in range(nv):
            k2 = (k + 1) % nv
            a = i * nv + k
            b = i2 * nv + k
            c = i2 * nv + k2
            d = i * nv + k2
            F.append((a, b, c, d))
            M.append(1 if (i // 4) % 2 == 0 else 0)
    return V, F, M


def crate_mesh(rng, size=0.62):
    """Wooden crate with corner battens.  Origin on its bottom face.  Slots: 0 timber, 1 dark."""
    mb = C.MB()
    s = size
    mb.box((0.0, 0.0, s * 0.5), (s, s, s), mat=0)
    for sx in (-1, 1):
        for sy in (-1, 1):
            mb.box((sx * (s * 0.5 - 0.035), sy * (s * 0.5 - 0.035), s * 0.5 + 0.01),
                   (0.07, 0.07, s + 0.02), mat=1)
    for sz in (0.0, 1.0):
        mb.box((0.0, 0.0, sz * s), (s * 1.02, s * 1.02, 0.045), mat=1)
    return mb.v, mb.f, mb.m


def towel_mesh(rng, width=0.85, length=1.75, thick=0.016, nx=6, ny=12):
    """Beach towel: a cloth with real thickness, soft wrinkles and woven stripe bands.

    Local frame: x = across the width, y = along the length, z = up; origin at the centre
    of the underside (z = 0).  Place it on the sand by sampling the terrain at each
    vertex's xy (the map does that) — the towel conforms to the slope like a laid cloth.

    Slots: 0 body, 1 accent stripes (two wide bands near the ends + one thin centre band).
    """
    hw, hl = width * 0.5, length * 0.5
    ph = rng.uniform(0.0, 6.283, 3)
    xs = np.linspace(-1.0, 1.0, nx + 1)
    ys = np.linspace(-1.0, 1.0, ny + 1)

    def top_z(u, v):
        # 长度方向的长褶 + 靠两端更翘一点的卷边 + 细碎起伏，都压在 2~3 cm 以内
        ridge = 0.012 * math.sin(u * math.pi * 3.1 + ph[0]) * (0.55 + 0.45 * math.sin(v * math.pi + 0.4))
        ripple = 0.005 * math.sin(v * math.pi * 5.3 + ph[1]) * math.sin(u * math.pi * 2.2 + ph[2])
        curl = 0.018 * (abs(v) ** 4) * (0.5 + 0.5 * math.sin(u * math.pi * 2.0 + ph[1]))
        return thick + ridge + ripple + curl

    V, F, M = [], [], []

    def vid(i, j, z):
        u, v = xs[i], ys[j]
        # 圆角：四个角往内收一点（只动最外圈的角附近，避免像硬纸板矩形）
        cu = max(0.0, abs(u) - 0.82) / 0.18
        cv = max(0.0, abs(v) - 0.90) / 0.10
        pull = 1.0 - 0.10 * cu * cv * cu * cv
        return (u * hw * pull, v * hl * (1.0 - 0.03 * cu * cv), z)

    # top grid
    for j in range(ny + 1):
        for i in range(nx + 1):
            V.append(vid(i, j, top_z(xs[i], ys[j])))
    top_n = len(V)

    def bands(v):
        return (0.68 < abs(v) < 0.90) or abs(v) < 0.075

    for j in range(ny):
        for i in range(nx):
            a = j * (nx + 1) + i
            b = a + 1
            c = a + nx + 2
            d = a + nx + 1
            F.append((a, b, c, d))
            vm = 0.5 * (ys[j] + ys[j + 1])
            M.append(1 if bands(vm) else 0)

    # underside: same outline corner-pulling, flat at z = 0.004, reversed winding
    base_bot = len(V)
    for j in range(ny + 1):
        for i in range(nx + 1):
            V.append(vid(i, j, 0.004))
    for j in range(ny):
        for i in range(nx):
            a = base_bot + j * (nx + 1) + i
            b = a + 1
            c = a + nx + 2
            d = a + nx + 1
            F.append((d, c, b, a))
            M.append(0)

    # hem: connect the border of the top grid to the underside
    def border_edge(i0, j0, i1, j1, flip):
        a = j0 * (nx + 1) + i0
        b = j1 * (nx + 1) + i1
        ab = base_bot + a
        bb = base_bot + b
        quad = (a, b, bb, ab) if flip else (ab, bb, b, a)
        F.append(quad)
        M.append(0)

    for i in range(nx):
        border_edge(i, 0, i + 1, 0, False)            # -y edge
        border_edge(i + 1, ny, i, ny, False)          # +y edge
    for j in range(ny):
        border_edge(0, j + 1, 0, j, False)            # -x edge
        border_edge(nx, j, nx, j + 1, False)          # +x edge

    return V, F, M
