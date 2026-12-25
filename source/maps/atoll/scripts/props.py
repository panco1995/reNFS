"""Atoll prop placement: rocks, corals, fish schools, shells.

Mesh generators live in source/maps/lib/reef_kit.py; materials come from the shared
palette.  This module only decides where props go for the atoll layout.
"""
import math

import numpy as np
from mathutils import Matrix, Vector

import common as C
import layout as L
import palette as P
from reef_kit import (
    rock_mesh, brain_mesh, staghorn_mesh, fan_mesh, school_mesh,
    scallop_data, conch_data, cowrie_data,
)
# Mesh generators (rock / coral / fish / shell) live in source/maps/lib/reef_kit.py.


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
    m_rock = P.material("Reef_Rock")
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
    m_brain = P.material("Coral_Brain")
    m_stag = [P.material("Coral_Staghorn_Orange"),
              P.material("Coral_Staghorn_Purple"),
              P.material("Coral_Staghorn_Blue")]
    m_fan = [P.material("Coral_Fan_Red"),
             P.material("Coral_Fan_Purple")]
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
    m_fish = [P.material("Fish_Orange"),
              P.material("Fish_Blue"),
              P.material("Fish_Yellow")]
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
    m_nacre = P.material("Shell_Nacre")
    m_nacre_pink = P.material("Shell_Nacre_Pink")
    m_scal = P.material("Shell_Scallop")
    m_conch = P.material("Shell_Conch")
    m_cow = P.material("Shell_Cowrie")
    m_cow_lip = P.material("Shell_Cowrie_Lip")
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
