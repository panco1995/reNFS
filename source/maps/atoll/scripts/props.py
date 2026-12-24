"""Props: reef rocks, corals (brain / staghorn / fan), fish schools, shells (scallop / conch / cowrie).

Flat materials only and no animation: every prop is a linked duplicate of a shared mesh.
"""
import math

import numpy as np
from mathutils import Matrix, Vector

import common as C
import layout as L
# --------------------------------------------------------------------------
# Generators
# --------------------------------------------------------------------------
def rock_mesh(rng, radius, nu=10, nv=7, squash=0.6):
    ph = rng.uniform(0, 6.28, 6)
    V, F = [], []
    for i in range(nv + 1):
        th = math.pi * i / nv
        for j in range(nu):
            a = 2 * math.pi * j / nu
            d = np.array([math.sin(th) * math.cos(a), math.sin(th) * math.sin(a), math.cos(th)])
            r = radius * (1.0 + 0.22 * math.sin(3.1 * d[0] + ph[0]) * math.sin(2.7 * d[1] + ph[1])
                          + 0.16 * math.sin(5.3 * d[2] + ph[2]) * math.sin(4.1 * d[0] + ph[3])
                          + 0.10 * math.sin(9.0 * d[1] + ph[4]) * math.sin(7.0 * d[2] + ph[5]))
            p = d * r
            p[2] *= squash
            p[2] = max(p[2], -0.28 * radius)
            V.append(tuple(p))
    for i in range(nv):
        for j in range(nu):
            a = i * nu + j
            b = i * nu + (j + 1) % nu
            F.append((a, a + nu, b + nu, b))
    return V, F


def brain_mesh(rng, radius, nu=14, nv=7):
    ph = rng.uniform(0, 6.28, 3)
    V, F = [], []
    for i in range(nv + 1):
        th = (math.pi / 2) * i / nv
        for j in range(nu):
            a = 2 * math.pi * j / nu
            r = radius * (1.0 + 0.07 * math.sin(4 * a + ph[0]) * math.sin(3 * th + ph[1]) + 0.05 * math.sin(7 * a + ph[2]))
            V.append((r * math.sin(th) * math.cos(a), r * math.sin(th) * math.sin(a), 0.72 * r * math.cos(th)))
    for i in range(nv):
        for j in range(nu):
            a = i * nu + j
            b = i * nu + (j + 1) % nu
            F.append((a, a + nu, b + nu, b))
    return V, F


def staghorn_mesh(rng, scale=1.0, depth=2):
    mb = C.MB()

    def branch(p0, d, length, r, lvl):
        p1 = p0 + d * length
        mb.cyl(p0, p1, r, r * 0.68, sides=5, mat=0, caps=(lvl == 0))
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
    return mb.v, mb.f, mb.m


def fan_mesh(rng, radius=1.0, nr=9, nt=14):
    V, F = [], []
    for i in range(nr + 1):
        r = 0.10 + 0.90 * i / nr
        for j in range(nt + 1):
            th = math.radians(-78.0 + 156.0 * j / nt)
            rr = r * radius * (1.0 + 0.07 * math.sin(7 * th + rng.uniform(0, 0.2)) * (i / nr) + 0.04 * math.sin(13 * th) * (i / nr))
            x = rr * math.sin(th)
            z = rr * math.cos(th) + 0.12 * radius
            y = 0.16 * radius * (x / radius) ** 2 + 0.03 * radius * math.sin(9 * th) * (i / nr)
            V.append((x, y, z))
    for i in range(nr):
        for j in range(nt):
            a = i * (nt + 1) + j
            F.append((a, a + 1, a + nt + 2, a + nt + 1))
    # stalk
    b = len(V)
    V.extend([(-0.03, -0.02, -0.1), (0.03, -0.02, -0.1), (0.03, 0.02, 0.16 * radius), (-0.03, 0.02, 0.16 * radius)])
    F.append((b, b + 1, b + 2, b + 3))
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
    V, F = [], []
    heading = Vector((1.0, 0.0, 0.0))
    for _ in range(count):
        ln = rng.uniform(0.13, 0.22)
        v, f = fish_mesh_data(ln)
        pos = Vector((rng.normal(0, 0.42) * spread[0], rng.normal(0, 0.42) * spread[1], rng.normal(0, 0.42) * spread[2]))
        d = (heading + Vector((rng.normal(0, 0.22), rng.normal(0, 0.28), rng.normal(0, 0.08)))).normalized()
        M = Matrix.Translation(pos) @ d.to_track_quat("X", "Z").to_matrix().to_4x4()
        base = len(V)
        for p in v:
            V.append(tuple(M @ Vector(p)))
        for face in f:
            F.append(tuple(base + i for i in face))
    return V, F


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




# --------------------------------------------------------------------------
# Placement
# --------------------------------------------------------------------------
def _seg_dist(px, py, a, b):
    ab = b - a
    t = float(np.clip(((px - a[0]) * ab[0] + (py - a[1]) * ab[1]) / float(ab @ ab), 0.0, 1.0))
    return math.hypot(px - (a[0] + t * ab[0]), py - (a[1] + t * ab[1]))


def _water_spot(x0, y0, zmin=-3.2, zmax=-1.0, reach=140.0):
    """Nearest spot around (x0, y0) where the seabed is deep enough for a school of fish."""
    for r in np.arange(0.0, reach, 4.0):
        n = max(1, int(2 * math.pi * r / 4.0))
        for k in range(n):
            a = 2 * math.pi * k / n
            x, y = x0 + r * math.cos(a), y0 + r * math.sin(a)
            h = float(L.terrain(x, y))
            if zmin <= h <= zmax:
                return x, y, h
    return None


def build_props(tr, tmats):
    S = L.SCALE
    rng = np.random.default_rng(11)
    info = {}
    ja, jb = L.boardwalk_line()
    ja, jb = np.asarray(ja, dtype=float), np.asarray(jb, dtype=float)
    ax, ay = L.ISLAND["a"] * S, L.ISLAND["b"] * S

    def clear_of_track(x, y, margin):
        dist, idx, la = tr.query(np.array([x]), np.array([y]))
        clear = np.where(la > 0, tr.clear_l[idx], tr.clear_r[idx])
        return float(dist[0]) > float(clear[0]) + margin

    # ---- rocks: island shoreline + reef crest
    m_rock = C.simple_material("Reef_Rock", (0.075, 0.065, 0.055), 0.85)
    rock_src = [C.mesh_data("Rock_%d" % (v + 1), *rock_mesh(rng, 1.0), mats=[m_rock]) for v in range(5)]
    n_rock = 0

    def place_rock(x, y, sc):
        nonlocal n_rock
        z = float(L.terrain(x, y))
        C.instance("Rock_%03d" % n_rock, rock_src[int(rng.integers(0, 5))], (x, y, z - 0.12 * sc), rng.uniform(0, 6.283),
                   (sc * rng.uniform(0.8, 1.3), sc * rng.uniform(0.8, 1.3), sc * rng.uniform(0.7, 1.1)), "Props")
        n_rock += 1

    for _ in range(20000):
        if n_rock >= 130:
            break
        x = rng.uniform(-ax - 30.0, ax + 30.0)
        y = rng.uniform(-ay - 30.0, ay + 30.0)
        if abs(float(L.shore_dist(x, y))) > 4.5 or L.fbm2(x / 45.0, y / 45.0, seed=91, octaves=2) < 0.05:
            continue
        if not clear_of_track(x, y, 4.0) or _seg_dist(x, y, ja, jb) < 14.0:
            continue
        place_rock(x, y, rng.uniform(0.5, 1.7))
    n_shore = n_rock
    for _ in range(12000):
        if n_rock >= n_shore + 90:
            break
        t = rng.uniform(0, 2 * math.pi)
        cx = L.RING["a"] * S * (abs(math.cos(t)) ** (2.0 / L.RING["n"])) * (1 if math.cos(t) >= 0 else -1)
        cy = (L.RING["cy"] + L.RING["b"] * (abs(math.sin(t)) ** (2.0 / L.RING["n"])) * (1 if math.sin(t) >= 0 else -1)) * S
        x = cx + rng.normal(0, 14.0)
        y = cy + rng.normal(0, 14.0)
        if abs(float(L.ring_dist(x, y))) > 26.0 or L.fbm2(x / 30.0, y / 30.0, seed=92, octaves=2) < 0.0:
            continue
        place_rock(x, y, rng.uniform(0.8, 2.2))
    info["rocks"] = dict(total=n_rock, shore=n_shore, reef=n_rock - n_shore)

    # ---- corals: gardens along the boardwalk, the lagoon bommies, the reef flat
    m_brain = C.simple_material("Coral_Brain", (0.30, 0.25, 0.11), 0.7)
    m_stag = [C.simple_material("Coral_Staghorn_Orange", (0.85, 0.50, 0.24), 0.6),
              C.simple_material("Coral_Staghorn_Purple", (0.48, 0.30, 0.70), 0.6),
              C.simple_material("Coral_Staghorn_Blue", (0.25, 0.52, 0.66), 0.6)]
    m_fan = [C.simple_material("Coral_Fan_Red", (0.55, 0.06, 0.10), 0.65),
             C.simple_material("Coral_Fan_Purple", (0.38, 0.12, 0.48), 0.65)]
    coral_src = {"brain": [], "staghorn": [], "fan": []}
    for v in range(3):
        coral_src["brain"].append(C.mesh_data("Coral_Brain_%d" % (v + 1), *brain_mesh(rng, 1.0), mats=[m_brain]))
    for v in range(3):
        V, F, M = staghorn_mesh(rng, scale=1.0 + 0.2 * v)
        coral_src["staghorn"].append(C.mesh_data("Coral_Staghorn_%d" % (v + 1), V, F, mats=[m_stag[v]], face_mat=M))
    for v in range(2):
        coral_src["fan"].append(C.mesh_data("Coral_Fan_%d" % (v + 1), *fan_mesh(rng, radius=1.0 + 0.2 * v), mats=[m_fan[v]]))
    counts = {"brain": 0, "staghorn": 0, "fan": 0}

    def place_coral(kind, x, y):
        z = float(L.terrain(x, y))
        if z > -0.7 or z < -7.0:
            return False
        lst = coral_src[kind]
        sc = {"brain": rng.uniform(0.5, 1.5), "staghorn": rng.uniform(0.9, 2.0), "fan": rng.uniform(0.7, 1.6)}[kind]
        C.instance("Coral_%s_%03d" % (kind.capitalize(), counts[kind]), lst[int(rng.integers(0, len(lst)))],
                   (x, y, z - 0.04), rng.uniform(0, 6.283), (sc, sc, sc * rng.uniform(0.85, 1.15)), "Props")
        counts[kind] += 1
        return True

    def scatter_corals(cx, cy, radius, n, weights=(0.3, 0.4, 0.3)):
        placed = 0
        for _ in range(n * 8):
            if placed >= n:
                break
            a = rng.uniform(0, 6.283)
            r = radius * math.sqrt(rng.uniform(0, 1))
            kind = str(rng.choice(["brain", "staghorn", "fan"], p=weights))
            if place_coral(kind, cx + math.cos(a) * r, cy + math.sin(a) * r):
                placed += 1

    bommies = L._bommie_list()
    gardens = bommies[:9]            # along the boardwalk, on the lagoon side of the causeway
    for (bx, by, ba, bs) in gardens:
        scatter_corals(bx * S, by * S, 11.0, 14)
    for (bx, by, ba, bs) in bommies[9:]:
        scatter_corals(bx * S, by * S, bs * S * 1.1, 5)
    # reef flat between the island and the reef crest
    for _ in range(6000):
        if sum(counts.values()) >= 9 * 14 + (len(bommies) - 9) * 5 + 120:
            break
        x = rng.uniform(-ax - 60.0, ax + 60.0)
        y = rng.uniform(-ay - 60.0, ay + 60.0)
        rd = float(L.ring_dist(x, y))
        if rd > -45.0 or L.fbm2(x / 35.0, y / 35.0, seed=93, octaves=2) < 0.1:
            continue
        if not clear_of_track(x, y, 6.0):
            continue
        place_coral(str(rng.choice(["brain", "staghorn", "fan"], p=[0.3, 0.4, 0.3])), x, y)
    info["corals"] = dict(counts)

    # ---- fish schools (static meshes; animate them in Godot)
    m_fish = [C.simple_material("Fish_Orange", (0.95, 0.42, 0.10), 0.3, metallic=0.2),
              C.simple_material("Fish_Blue", (0.12, 0.42, 0.85), 0.3, metallic=0.2),
              C.simple_material("Fish_Yellow", (0.95, 0.80, 0.12), 0.3, metallic=0.2)]
    spots = []
    for (bx, by, ba, bs) in gardens[:6]:
        spots.append((bx * S, by * S, int(rng.integers(45, 61))))
    for (sx, sy) in ((-1080.0, 0.0), (1080.0, 0.0), (0.0, -560.0)):
        spots.append((sx * S, sy * S, int(rng.integers(40, 56))))
    schools = 0
    fish = 0
    for si, (sx, sy, cnt) in enumerate(spots):
        spot = _water_spot(sx, sy)
        if spot is None:
            print("[props] no water deep enough for a school near (%.0f, %.0f)" % (sx, sy))
            continue
        x, y, h = spot
        V, F = school_mesh(rng, cnt)
        ob = C.make_mesh("Fish_School_%d" % (si + 1), V, F, "Props", mats=[m_fish[si % 3]])
        ob.location = (x, y, min(max(h + 0.6, -2.4), -0.55))
        ob.rotation_euler = (0.0, 0.0, rng.uniform(0, 6.283))
        schools += 1
        fish += cnt
    info["fish_schools"] = schools
    info["fish"] = fish

    # ---- shells
    m_nacre = C.simple_material("Shell_Nacre", (0.93, 0.90, 0.88), 0.12, metallic=0.35)
    m_nacre_pink = C.simple_material("Shell_Nacre_Pink", (0.98, 0.78, 0.70), 0.12, metallic=0.35)
    m_scal = C.simple_material("Shell_Scallop", (0.86, 0.72, 0.60), 0.5)
    m_conch = C.simple_material("Shell_Conch", (0.76, 0.58, 0.40), 0.4)
    m_cow = C.simple_material("Shell_Cowrie", (0.62, 0.48, 0.30), 0.12)
    m_cow_lip = C.simple_material("Shell_Cowrie_Lip", (0.95, 0.92, 0.88), 0.12)
    V, F, M = scallop_data()
    shell_src = {"scallop": C.mesh_data("Shell_Scallop", V, F, mats=[m_scal, m_nacre], face_mat=M, sharp_angle=50)}
    V, F, M = conch_data(scale=1.45)
    shell_src["conch"] = C.mesh_data("Shell_Conch", V, F, mats=[m_conch, m_nacre_pink], face_mat=M, sharp_angle=50)
    V, F, M = cowrie_data()
    shell_src["cowrie"] = C.mesh_data("Shell_Cowrie", V, F, mats=[m_cow, m_cow_lip], face_mat=M, sharp_angle=50)
    sites = L.shell_sites()
    clusters = [(sites[0], ["scallop", "scallop", "conch", "cowrie", "cowrie"]),
                (sites[1], ["scallop", "conch", "conch", "cowrie", "scallop"]),
                (sites[2], ["scallop", "conch", "cowrie", "cowrie", "scallop"]),
                (sites[3], ["scallop", "scallop", "conch", "cowrie", "conch"]),
                (sites[4], ["conch", "scallop", "cowrie", "scallop", "cowrie"])]
    kinds = {"scallop": 0, "conch": 0, "cowrie": 0}
    shells = []
    for ci, (cc, lst) in enumerate(clusters):
        for k, kind in enumerate(lst):
            a = k * 2 * math.pi / len(lst) + rng.uniform(0, 0.5)
            r = rng.uniform(0.22, 0.55) if k else 0.0
            # keep every shell on dry sand: shrink towards the cluster centre if the spot dips
            for _ in range(8):
                x = cc[0] + math.cos(a) * r
                y = cc[1] + math.sin(a) * r
                z = float(L.terrain(x, y))
                if z >= 0.30:
                    break
                r *= 0.6
            if z < 0.30:
                x, y, z = cc[0], cc[1], float(L.terrain(cc[0], cc[1]))
            if kind == "scallop":
                rot = (rng.uniform(-0.12, 0.12), rng.uniform(-0.12, 0.12), rng.uniform(0, 6.283))
                off = 0.012
            elif kind == "conch":
                rot = (rng.uniform(1.2, 1.9), rng.uniform(-0.2, 0.2), rng.uniform(0, 6.283))
                off = 0.11
            else:
                flip = rng.random() < 0.35
                rot = (math.pi if flip else 0.0, 0.0, rng.uniform(0, 6.283))
                off = 0.040 if flip else 0.018
            sc = rng.uniform(0.95, 1.25)
            ob = C.instance("Shell_%s_%02d" % (kind.capitalize(), kinds[kind] + 1), shell_src[kind], (x, y, z + off),
                            scale=sc, coll_name="Props", rot=rot)
            ob["shell_kind"] = kind
            shells.append(ob.name)
            kinds[kind] += 1
    info["shells"] = dict(counts=kinds, total=sum(kinds.values()), names=shells,
                          sites=[[round(c, 2) for c in s] for s in sites])
    return info
