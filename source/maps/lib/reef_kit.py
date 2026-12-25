"""Reef / beach prop mesh generators (pure geometry, no bpy scene objects).

rocks, corals (brain / staghorn / fan), fish schools, shells (scallop / conch / cowrie).
Extracted from source/maps/atoll/scripts/props.py; the map supplies placement + materials
(palette names Reef_Rock / Coral_* / Fish_* / Shell_*).
"""
import math

import numpy as np
from mathutils import Matrix, Vector

import blender_kit as C
# --------------------------------------------------------------------------
# Generators
# --------------------------------------------------------------------------
def rock_mesh(rng, radius, nu=22, nv=13, squash=0.6):
    """Reef / shoreline boulder.

    Topology: UV sphere with collapsed poles (no degenerate pole quads).  Displacement:
    the original three low-frequency lobes (same 6-phase field, and the rng is still
    drawn exactly once with 6 values so the placement sequence of every instance stays
    put) plus two mid-frequency smooth lobes for boulder character.  No ridged |sin|
    creases: at 22 x 13 those carved planar slots and knife-edge facets that read as
    broken geometry once normals split at the sharp-angle threshold.  Bottom is clamped
    flat at -0.28 * radius: rocks sit on / half-bury into the sand.
    """
    ph = rng.uniform(0, 6.28, 6)

    def disp(d):
        r = radius * (1.0 + 0.22 * math.sin(3.1 * d[0] + ph[0]) * math.sin(2.7 * d[1] + ph[1])
                      + 0.16 * math.sin(5.3 * d[2] + ph[2]) * math.sin(4.1 * d[0] + ph[3])
                      + 0.10 * math.sin(9.0 * d[1] + ph[4]) * math.sin(7.0 * d[2] + ph[5]))
        r += radius * (0.070 * math.sin(5.3 * d[0] + 3.7 * d[2] + ph[1]) * math.sin(4.3 * d[1] + ph[2] * 0.6)
                       + 0.048 * math.sin(7.9 * d[0] - 4.6 * d[1] + ph[4]) * math.sin(6.2 * d[2] + ph[5]))
        p = [d[0] * r, d[1] * r, d[2] * r * squash]
        p[2] = max(p[2], -0.28 * radius)
        return tuple(p)

    V = [disp((0.0, 0.0, 1.0))]                       # top pole
    for i in range(1, nv):
        th = math.pi * i / nv
        st, ct = math.sin(th), math.cos(th)
        for j in range(nu):
            a = 2 * math.pi * j / nu
            V.append(disp((st * math.cos(a), st * math.sin(a), ct)))
    bot = len(V)
    V.append(disp((0.0, 0.0, -1.0)))                  # bottom pole (clamped onto the flat base)
    F = []
    for j in range(nu):                               # top fan
        F.append((0, 1 + j, 1 + (j + 1) % nu))
    for i in range(nv - 2):
        r0, r1 = 1 + i * nu, 1 + (i + 1) * nu
        for j in range(nu):
            j2 = (j + 1) % nu
            F.append((r0 + j, r1 + j, r1 + j2, r0 + j2))
    last = 1 + (nv - 2) * nu
    for j in range(nu):                               # bottom fan
        F.append((last + j, bot, last + (j + 1) % nu))
    return V, F


def brain_mesh(rng, radius, nu=24, nv=12):
    """Brain coral dome (hemisphere, open bottom).

    Topology: pole + 24 x 12 rings (was a 14 x 7 grid whose top ring was `nu` coincident
    vertices).  Displacement keeps the original three-phase field (the rng is drawn once
    with 3 values, same as before) and adds one mid-frequency lobe so the dome outline
    reads lumpy.  The height is normalised back to the OLD mesh's max z because
    props.py::place_coral caps every instance scale against that height (`room`) — keep
    it identical or the whole coral placement shifts.
    """
    ph = rng.uniform(0, 6.28, 3)

    def surf(a, th, lobes=True):
        r = radius * (1.0 + 0.07 * math.sin(4 * a + ph[0]) * math.sin(3 * th + ph[1])
                      + 0.05 * math.sin(7 * a + ph[2]))
        if lobes:
            r += radius * (0.085 * math.sin(9 * a + ph[1] * 2.0) * math.sin(5 * th + ph[2] * 1.5)
                          + 0.060 * math.sin(5 * a + ph[0] * 1.3) * math.sin(2 * th + ph[1] * 0.7))
        return (r * math.sin(th) * math.cos(a), r * math.sin(th) * math.sin(a), 0.72 * r * math.cos(th))

    old_h = max(surf(2 * math.pi * j / 14, (math.pi / 2) * i / 7, lobes=False)[2]
                for i in range(8) for j in range(14))
    V = [surf(0.0, 0.0)]
    for i in range(1, nv + 1):
        th = (math.pi / 2) * i / nv
        for j in range(nu):
            V.append(surf(2 * math.pi * j / nu, th))
    F = []
    for j in range(nu):                               # apex fan
        F.append((0, 1 + j, 1 + (j + 1) % nu))
    for i in range(nv - 1):
        r0, r1 = 1 + i * nu, 1 + (i + 1) * nu
        for j in range(nu):
            j2 = (j + 1) % nu
            F.append((r0 + j, r1 + j, r1 + j2, r0 + j2))
    zmax = max(p[2] for p in V)
    k = old_h / zmax
    V = [(p[0], p[1], p[2] * k) for p in V]
    return V, F


def staghorn_mesh(rng, scale=1.0, depth=2):
    """Branching staghorn coral.

    Branches are 7-sided (was 5) and each branch is two slightly bowed cylinder segments
    (was one straight prism), with a single tip cap on the terminal branches.  The rng
    draws are untouched — the branch skeleton (and every later placement) stays put —
    and the height is normalised back to the old 5-sided mesh's max z for place_coral's
    scale cap.
    """
    mb = C.MB()
    old_zmax = [-1e9]
    THICK = 1.18       # branch radius factor (was 1.0) — sturdier arms

    def old_ring_z(c, r, axn):
        ref = Vector((0.0, 0.0, 1.0)) if abs(axn.z) < 0.9 else Vector((1.0, 0.0, 0.0))
        u = axn.cross(ref).normalized()
        w = axn.cross(u)
        return max((c + (u * math.cos(2 * math.pi * k / 5) + w * math.sin(2 * math.pi * k / 5)) * r).z
                   for k in range(5))

    def tube(p0, p1, r0, r1, caps):
        ax = p1 - p0
        ln = ax.length
        if ln < 1e-9:
            return
        axn = ax / ln
        ref = Vector((0.0, 0.0, 1.0)) if abs(axn.z) < 0.9 else Vector((1.0, 0.0, 0.0))
        u = axn.cross(ref).normalized()
        mid = p0 + ax * 0.5 + u * (ln * 0.115)
        rm = r0 + (r1 - r0) * 0.5
        mb.cyl(p0, mid, r0, rm, sides=7, mat=0, caps=False)
        mb.cyl(mid, p1, rm, r1, sides=7, mat=0, caps=False)
        if caps:
            w = axn.cross(u)
            ring = [p1 + (u * math.cos(2 * math.pi * k / 7) + w * math.sin(2 * math.pi * k / 7)) * r1
                    for k in range(7)]
            base = len(mb.v)
            mb.add(ring, [tuple(range(7))], mat=0)

    def branch(p0, d, length, r, lvl):
        p1 = p0 + d * length
        old_zmax[0] = max(old_zmax[0], old_ring_z(p0, r, d), old_ring_z(p1, r * 0.68, d))
        tube(p0, p1, r * THICK, r * 0.68 * THICK, caps=(lvl == 0))
        if lvl == 0:
            return
        n = 2 if rng.random() < 0.6 else 3
        for k in range(n):
            ax = Vector(rng.normal(0, 1, 3)).normalized()
            d2 = (d + ax * rng.uniform(0.45, 0.85)).normalized()
            d2 = (d2 + Vector((0, 0, 0.25))).normalized()
            branch(p1, d2, length * rng.uniform(0.62, 0.82), r * 0.66, lvl - 1)

    for k in range(3):
        a = k * 2.094 + rng.uniform(0, 0.6)
        p0 = Vector((math.cos(a) * 0.08, math.sin(a) * 0.08, 0.0)) * scale
        d = Vector((math.cos(a) * 0.45, math.sin(a) * 0.45, 1.0)).normalized()
        branch(p0, d, 0.34 * scale, 0.045 * scale, depth)
    zmax = max(p[2] for p in mb.v)
    k = old_zmax[0] / zmax
    mb.v = [(p[0], p[1], p[2] * k) for p in mb.v]
    return mb.v, mb.f, mb.m


def fan_mesh(rng, radius=1.0, nr=12, nt=28):
    """Gorgonian sea fan: a wavy lattice in the vertical XZ plane + a short stalk.

    Denser lattice (12 x 28 up from 9 x 14) so the lobed rim reads smooth.  The old
    version drew one rng.uniform(0, 0.2) phase per vertex (10 x 15 = 150 draws); the
    shared rng stream must still consume exactly those 150 values, so the old jitter
    table is drawn as-is and bilinearly resampled onto the new lattice.  Height is
    normalised back to the old mesh's max z for place_coral's scale cap.
    """
    old_nr, old_nt = 9, 14
    jit = rng.uniform(0.0, 0.2, (old_nr + 1) * (old_nt + 1)).reshape(old_nr + 1, old_nt + 1)

    def jitter(u, v):
        x, y = u * old_nr, v * old_nt
        i0 = min(int(x), old_nr - 1)
        j0 = min(int(y), old_nt - 1)
        fx, fy = x - i0, y - j0
        a = jit[i0, j0] * (1.0 - fx) + jit[i0 + 1, j0] * fx
        b = jit[i0, j0 + 1] * (1.0 - fx) + jit[i0 + 1, j0 + 1] * fx
        return a * (1.0 - fy) + b * fy

    old_h = -1e9
    for i in range(old_nr + 1):
        u = i / old_nr
        r = 0.10 + 0.90 * u
        for j in range(old_nt + 1):
            th = math.radians(-78.0 + 156.0 * j / old_nt)
            rr = r * radius * (1.0 + 0.07 * math.sin(7 * th + jit[i, j]) * u + 0.04 * math.sin(13 * th) * u)
            old_h = max(old_h, rr * math.cos(th) + 0.12 * radius)

    V, F = [], []
    for i in range(nr + 1):
        u = i / nr
        r = 0.10 + 0.90 * u
        for j in range(nt + 1):
            v = j / nt
            th = math.radians(-78.0 + 156.0 * v)
            rr = r * radius * (1.0 + 0.11 * math.sin(7 * th + jitter(u, v)) * u
                               + 0.075 * math.sin(13 * th) * u)
            x = rr * math.sin(th)
            z = rr * math.cos(th) + 0.12 * radius
            y = 0.16 * radius * (x / radius) ** 2 + 0.03 * radius * math.sin(9 * th) * u
            V.append((x, y, z))
    for i in range(nr):
        for j in range(nt):
            a = i * (nt + 1) + j
            F.append((a, a + 1, a + nt + 2, a + nt + 1))
    # stalk
    b = len(V)
    V.extend([(-0.03, -0.02, -0.1), (0.03, -0.02, -0.1), (0.03, 0.02, 0.16 * radius), (-0.03, 0.02, 0.16 * radius)])
    F.append((b, b + 1, b + 2, b + 3))
    zmax = max(p[2] for p in V)
    k = old_h / zmax
    V = [(p[0], p[1], p[2] * k) for p in V]
    return V, F


def fish_mesh_data(length):
    xs = np.array([-0.5, -0.28, 0.0, 0.26, 0.46]) * length
    hh = np.array([0.03, 0.10, 0.135, 0.10, 0.035]) * length
    V, F = [], []
    for i in range(5):
        for k in range(6):
            a = 2 * math.pi * k / 6
            V.append((xs[i], 0.36 * hh[i] * math.sin(a), hh[i] * math.cos(a)))
    for i in range(4):
        for k in range(6):
            a = i * 6 + k
            b = i * 6 + (k + 1) % 6
            F.append((a, b, b + 6, a + 6))
    b = len(V)
    V.extend([(-0.5 * length, 0.0, 0.0), (-0.74 * length, 0.0, 0.15 * length), (-0.74 * length, 0.0, -0.15 * length)])
    F.append((b, b + 1, b + 2))
    b = len(V)
    V.extend([(-0.1 * length, 0.0, 0.13 * length), (0.18 * length, 0.0, 0.10 * length), (0.0, 0.0, 0.22 * length)])
    F.append((b, b + 1, b + 2))
    return V, F


def school_mesh(rng, count, spread=(6.0, 4.0, 1.6)):
    """One school of `count` fish, static geometry plus the vertex data the Godot swim shader reads.

    Returns V, F, uv, attrs:
      - uv (per loop corner): u = tail weight (0 at the nose, 1 at the tail tip -> the tail
        wags, the head stays put), v = per-fish phase 0..1 (so fish do not wag in lockstep);
      - attrs["Swim"] (per vertex RGBA): RGB = the fish's sideways axis encoded as
        axis * 0.5 + 0.5 (the shader decodes * 2 - 1 to know which way each tail bends),
        A = 1.  The mesh has no other colour attribute, so it exports as COLOR_0.
    Both are data channels, not colour: MapMaterials turns off vertex-colour albedo for
    every glb material and the swim shader reads COLOR / UV directly.
    """
    V, F = [], []
    U = []          # per-vertex (tail weight, phase)
    A = []          # per-vertex colour (side axis encoded, a = 1)
    heading = Vector((1.0, 0.0, 0.0))
    for _ in range(count):
        ln = rng.uniform(0.13, 0.22)
        v, f = fish_mesh_data(ln)
        pos = Vector((rng.normal(0, 0.42) * spread[0], rng.normal(0, 0.42) * spread[1], rng.normal(0, 0.42) * spread[2]))
        d = (heading + Vector((rng.normal(0, 0.22), rng.normal(0, 0.28), rng.normal(0, 0.08)))).normalized()
        R = d.to_track_quat("X", "Z").to_matrix()
        M = Matrix.Translation(pos) @ R.to_4x4()
        side = (R @ Vector((0.0, 1.0, 0.0))).normalized()
        phase = float(rng.random())
        xs = [p[0] for p in v]
        x_lo, x_hi = min(xs), max(xs)
        base = len(V)
        for p in v:
            V.append(tuple(M @ Vector(p)))
            w = (x_hi - p[0]) / max(x_hi - x_lo, 1e-6)
            U.append((w, phase))
            A.append((side.x * 0.5 + 0.5, side.y * 0.5 + 0.5, side.z * 0.5 + 0.5, 1.0))
        for face in f:
            F.append(tuple(base + i for i in face))
    uv = np.array([U[i] for face in F for i in face], dtype=np.float32)   # loops x 2
    attrs = {"Swim": np.array(A, dtype=np.float32)}                        # verts x 4
    return V, F, uv, attrs


# ---- shells ---------------------------------------------------------------
def scallop_data(R=0.10, depth=0.030, ribs=13, thick=0.0038, nu=8, nv=18, gape=24.0):
    """Two thick valves hinged at the origin, opened by `gape` degrees."""
    V, F, M = [], [], []

    def surf(u, v, inner, dep):
        phi = v * math.radians(62.0)
        rad = u * R * (1.0 - 0.10 * v * v) + 0.010
        z = dep * math.sin(math.pi * (u ** 0.8)) * (1.0 - 0.22 * v * v)
        z += 0.0045 * math.cos(ribs * math.pi * v) * u * (0.3 if inner else 1.0)
        if inner:
            z -= thick
        return (rad * math.cos(phi), rad * math.sin(phi), z)

    for sign, dep, tilt in ((1.0, depth, gape / 2), (-1.0, depth * 1.25, -gape / 2)):
        Rm = Matrix.Rotation(math.radians(tilt), 4, "Y")
        base = len(V)
        for inner in (False, True):
            for i in range(nu + 1):
                for j in range(nv + 1):
                    p = surf(i / nu, -1.0 + 2.0 * j / nv, inner, dep)
                    V.append(tuple(Rm @ Vector((p[0], p[1], p[2] * sign))))
        n1 = (nu + 1) * (nv + 1)
        for i in range(nu):
            for j in range(nv):
                a = base + i * (nv + 1) + j
                b = a + (nv + 1)
                outer = (a, b, b + 1, a + 1)
                innr = (a + n1, a + n1 + 1, b + n1 + 1, b + n1)
                flip = (sign < 0) != inner
                F.append(outer[::-1] if flip else outer)
                M.append(0)
                F.append(innr[::-1] if flip else innr)
                M.append(1)
        # rim strips (real shell thickness at the margin)
        rim = []
        for j in range(nv):
            rim.append((base + nu * (nv + 1) + j, base + nu * (nv + 1) + j + 1))
        for i in range(nu):
            rim.append((base + (i + 1) * (nv + 1), base + i * (nv + 1)))
            rim.append((base + i * (nv + 1) + nv, base + (i + 1) * (nv + 1) + nv))
        for i in range(nv):
            rim.append((base + i, base + i + 1))
        for (a, b) in rim:
            q = (a, b, b + n1, a + n1)
            F.append(q[::-1] if sign < 0 else q)
            M.append(1)
    return V, F, M


def conch_data(scale=1.0, turns=4.6, gmax=6.0, a0=0.008, c0=0.0092, thick=0.0032, n=64, m=10):
    """Conispiral shell with a flared, thick-lipped aperture."""
    V, F, M = [], [], []
    k = math.log(gmax)
    B = 1.7 * a0 / (gmax ** (1.0 / turns) - 1.0)
    rings = []
    for i in range(n + 1):
        t = i / n
        th = 2 * math.pi * turns * t
        g = math.exp(k * t)
        a = a0 * g
        c = c0 * g
        zc = -B * g + B * gmax
        lip = max(0.0, (t - 0.90) / 0.10) ** 2
        ring = []
        for j in range(m):
            ps = 2 * math.pi * j / m
            r = a * (1.0 + 0.30 * max(0.0, math.cos(ps - 1.15)) ** 6 * (0.5 + 0.5 * math.sin(th * 5.0)) ** 2)
            r *= 1.0 + 0.55 * lip * max(0.0, math.cos(ps * 0.75)) ** 2
            ring.append((c * math.cos(th) + r * math.cos(ps) * math.cos(th), c * math.sin(th) + r * math.cos(ps) * math.sin(th),
                         zc + r * math.sin(ps)))
        rings.append(ring)
    for i in range(n + 1):
        V.extend(rings[i])
    for i in range(n):
        for j in range(m):
            a = i * m + j
            b = i * m + (j + 1) % m
            F.append((a, a + m, b + m, b))
            M.append(0)
    # apex cap
    V.append((0.0, 0.0, B * gmax + a0 * 0.6))
    ap = len(V) - 1
    for j in range(m):
        F.append((ap, j, (j + 1) % m))
        M.append(0)
    # inner wall for the last ~1.3 turns, connected to the lip by a rim strip
    i0 = int(n * 0.72)
    base = len(V)
    for i in range(i0, n + 1):
        t = i / n
        th = 2 * math.pi * turns * t
        g = math.exp(k * t)
        a = a0 * g - thick * (0.6 + 0.4 * g / gmax)
        c = c0 * g
        zc = -B * g + B * gmax
        lip = max(0.0, (t - 0.90) / 0.10) ** 2
        for j in range(m):
            ps = 2 * math.pi * j / m
            r = a * (1.0 + 0.55 * lip * max(0.0, math.cos(ps * 0.75)) ** 2)
            V.append((c * math.cos(th) + r * math.cos(ps) * math.cos(th), c * math.sin(th) + r * math.cos(ps) * math.sin(th),
                      zc + r * math.sin(ps)))
    ni = n - i0 + 1
    for i in range(ni - 1):
        for j in range(m):
            a = base + i * m + j
            b = base + i * m + (j + 1) % m
            F.append((a, b, b + m, a + m))
            M.append(1)
    for j in range(m):
        a = n * m + j
        b = n * m + (j + 1) % m
        F.append((a, b, base + (ni - 1) * m + (j + 1) % m, base + (ni - 1) * m + j))
        M.append(1)
    V = [tuple(Vector(p) * scale) for p in V]
    return V, F, M


def cowrie_data(length=0.12, nu=18, nv=22):
    """Egg-shaped shell with a toothed, folded-in aperture (real lip thickness)."""
    V, F, M = [], [], []
    dv_all = []
    for i in range(nu + 1):
        u = math.pi * i / nu
        su = max(math.sin(u), 0.0)  # guard: sin(pi*i/nu) can land a hair below 0 -> complex pow
        s = max(su ** 0.72 * (1.0 + 0.10 * math.cos(u)), 0.03)
        x = -0.5 * length * math.cos(u)
        for j in range(nv):
            v = 2 * math.pi * j / nv
            dv = abs(v - math.pi)
            groove = math.exp(-(dv / 0.17) ** 2) * su ** 0.8
            lip = math.exp(-((dv - 0.33) / 0.11) ** 2) * su ** 1.2
            rad = 1.0 - 0.58 * groove + 0.045 * lip * (0.5 + 0.5 * math.cos(u * 30.0))
            y = 0.40 * length * s * math.sin(v) * rad
            z = 0.30 * length * s * math.cos(v) * rad
            if z < 0:
                z *= 0.55
            V.append((x, y, z))
            dv_all.append(dv)
    for i in range(nu):
        for j in range(nv):
            a = i * nv + j
            b = i * nv + (j + 1) % nv
            F.append((a, a + nv, b + nv, b))
            M.append(1 if 0.5 * (dv_all[a] + dv_all[b]) < 0.62 else 0)
    return V, F, M
