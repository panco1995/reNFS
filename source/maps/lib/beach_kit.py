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

    Slots: 0 hull exterior, 1 gunwale stripe, 2 interior wood (inner shell / thwarts / caps).
    """
    mb = C.MB()
    half = beam * 0.5
    ts = [0.0, 0.16, 0.34, 0.52, 0.70, 0.86, 1.0]
    wid = [0.80, 0.93, 1.0, 0.97, 0.82, 0.56, 0.10]
    zbot = [-0.84, -0.93, -1.0, -0.98, -0.90, -0.76, -0.52]

    def ring(t, wf, zf, inset, lift):
        w = half * wf
        hb = height * (-zf)
        pts = [(-w * 0.955, 0.0), (-w * 0.80, -0.60 * hb), (-w * 0.44, -0.93 * hb), (0.0, -hb),
               (w * 0.44, -0.93 * hb), (w * 0.80, -0.60 * hb), (w * 0.955, 0.0)]
        x = (t - 0.5) * length
        out = []
        for (y, z) in pts:
            zz = z + lift * (-z / max(hb, 1e-6)) if lift else z
            if lift and z > -1e-6:
                zz = -0.05
            out.append((x, y * inset, zz))
        return out

    outer = [ring(t, w, z, 1.0, 0.0) for t, w, z in zip(ts, wid, zbot)]
    inner = [ring(t, w, z, 0.90, 0.075) for t, w, z in zip(ts, wid, zbot)]
    K = 7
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

    # two thwart benches inside
    for t in (0.30, 0.62):
        w = half * 0.90 * float(np.interp(t, ts, wid))
        mb.box(((t - 0.5) * length, 0.0, -0.085), (0.24, 2.0 * w, 0.045), mat=2)
    return mb.v, mb.f, mb.m


def kayak_mesh(rng, length=3.1, beam=0.60, depth=0.22):
    """Touring kayak: pointed both ends, closed deck on top, dark seat well.

    Slots: 0 hull, 1 seat / deck trim.
    """
    mb = C.MB()
    half = beam * 0.5
    ts = [0.0, 0.12, 0.30, 0.50, 0.70, 0.88, 1.0]
    wid = [0.14, 0.62, 0.92, 1.0, 0.94, 0.60, 0.10]
    dep = [0.62, 0.86, 0.97, 1.0, 0.96, 0.80, 0.52]
    rings = []
    for t, wf, df in zip(ts, wid, dep):
        w = half * wf
        h = depth * df
        x = (t - 0.5) * length
        rings.append([(x, -w, 0.0), (x, -w * 0.72, -0.66 * h), (x, 0.0, -h),
                      (x, w * 0.72, -0.66 * h), (x, w, 0.0)])
    V, F = _loft(rings, flip=False)
    mb.add(V, F, mat=0)
    # deck strip across the gunwales (faces up)
    dv, df = [], []
    for i, r in enumerate(rings):
        dv.append(r[0])
        dv.append(r[-1])
    for i in range(len(rings) - 1):
        a = i * 2
        b = a + 2
        df.append((a, b, b + 1, a + 1))
    mb.add(dv, df, mat=0)
    # end caps
    for idx, flip in ((0, True), (-1, False)):
        rr = rings[idx]
        mb.add(rr, [tuple(range(len(rr) - 1, -1, -1)) if flip else tuple(range(len(rr)))], mat=0)
    # cockpit rim + seat back
    mb.box((0.0, 0.0, 0.015), (0.86, 0.42, 0.035), mat=1)
    mb.box((-0.34, 0.0, 0.05), (0.05, 0.40, 0.15), mat=1)
    return mb.v, mb.f, mb.m


def surfboard_mesh(rng, length=2.05, width=0.52, thick=0.075):
    """Shortboard lying flat: closed lofted ring with a rocker curve.  Single material slot."""
    ts = [0.0, 0.10, 0.26, 0.46, 0.66, 0.82, 0.94, 1.0]
    wf = [0.30, 0.66, 0.90, 1.0, 0.95, 0.74, 0.42, 0.07]
    rings = []
    for t, w in zip(ts, wf):
        hw = width * 0.5 * w
        x = (t - 0.5) * length
        zt = 0.030 + 0.02 * math.sin(math.pi * t)
        zb = 0.0 + 0.004 * math.sin(math.pi * t)
        rings.append([(x, 0.0, zt), (x, -0.6 * hw, zt - 0.012), (x, -hw, zt - thick * 0.55),
                      (x, -0.6 * hw, zb), (x, 0.0, zb - 0.006), (x, 0.6 * hw, zb),
                      (x, hw, zt - thick * 0.55), (x, 0.6 * hw, zt - 0.012)])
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
    """Beach umbrella: pole + conical canvas canopy (double-sided) + rib tips.

    Slots: 0 canvas, 1 pole (wood).
    """
    mb = C.MB()
    mb.cyl((0.0, 0.0, 0.0), (0.0, 0.0, height + 0.18), 0.035, 0.028, sides=6, mat=1, caps=False)
    apex_z = height + 0.20
    rim_z = height - 0.32
    n = 12
    cv, cf = [], []
    top = (0.0, 0.0, apex_z)
    for i in range(n):
        a = 2 * math.pi * i / n
        rr = R * (0.94 + 0.06 * math.sin(3 * a + 0.7))
        sag = 0.05 * abs(math.sin(a * 4.0))
        cv.append((rr * math.cos(a), rr * math.sin(a), rim_z - sag))
    cv.append(top)   # apex index n
    for i in range(n):
        j = (i + 1) % n
        cf.append((i, j, n))            # outer (faces up/out)
        cf.append((j, i, n))            # inner (faces down)
    mb.add(cv, cf, mat=0)
    # rib tips poking past the rim
    for i in range(n):
        p = cv[i]
        tip = (p[0] * 1.03, p[1] * 1.03, p[2] - 0.025)
        mb.cyl(p, tip, 0.012, 0.008, sides=4, mat=1, caps=False)
    return mb.v, mb.f, mb.m


def buoy_mesh(rng, R=0.30):
    """Channel buoy: lathed float with a red / white band, mast and top light cap.

    Origin at the waterline; slots: 0 red, 1 white, 2 dark trim (mast).
    """
    prof = [(-0.20, 0.055), (-0.13, 0.20), (-0.03, R), (0.10, R * 0.88), (0.22, 0.16),
            (0.31, 0.075), (0.36, 0.060)]
    n = 9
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
            M.append(1 if -0.08 < zc < 0.13 else 0)
    # bottom cap (faces down: reversed ring)
    F.append(tuple(range(n - 1, -1, -1)))
    M.append(0)
    # mast: 6-sided tube from the neck to the light, capped, then a small top box
    base = len(V)
    ms = 6
    for (z, r) in ((0.34, 0.030), (0.86, 0.020)):
        for i in range(ms):
            a = 2 * math.pi * i / ms
            V.append((r * math.cos(a), r * math.sin(a), z))
    for i in range(ms):
        a = base + i
        b = base + (i + 1) % ms
        c = base + ms + (i + 1) % ms
        d = base + ms + i
        F.append((a, b, c, d))
        M.append(2)
    F.append(tuple(base + ms + i for i in range(ms)))
    M.append(2)
    # top light housing
    b = len(V)
    s = 0.05
    V.extend([(-s, -s, 0.86), (s, -s, 0.86), (s, s, 0.86), (-s, s, 0.86),
              (-s, -s, 0.95), (s, -s, 0.95), (s, s, 0.95), (-s, s, 0.95)])
    for f in [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]:
        F.append(tuple(b + i for i in f))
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
