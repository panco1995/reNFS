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
from beach_kit import (
    boat_mesh, kayak_mesh, surfboard_mesh, umbrella_mesh, buoy_mesh,
    life_ring_mesh, crate_mesh, towel_mesh,
)
# Mesh generators (rock / coral / fish / shell) live in source/maps/lib/reef_kit.py;
# beach life props (boat / kayak / surfboard / umbrella / buoy / life ring / crate) in
# source/maps/lib/beach_kit.py.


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
    rock_src = [C.mesh_data("Rock_%d" % (v + 1), *rock_mesh(rng, 1.0), mats=[m_rock],
                            sharp_angle=42) for v in range(5)]
    n_rock = 0
    rock_pts = []

    def place_rock(x, y, sc):
        nonlocal n_rock
        z = float(L.terrain(x, y))
        C.instance("Rock_%03d" % n_rock, rock_src[int(rng.integers(0, 5))], (x, y, z - 0.12 * sc), rng.uniform(0, 6.283),
                   (sc * rng.uniform(0.8, 1.3), sc * rng.uniform(0.8, 1.3), sc * rng.uniform(0.7, 1.1)), "Props")
        rock_pts.append((x, y, sc))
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
    coral_h = {"brain": [], "staghorn": [], "fan": []}   # 源 mesh 顶点 z 的最大值（×实例缩放 = 露出高度）
    for v in range(3):
        V, F = brain_mesh(rng, 1.0)
        coral_src["brain"].append(C.mesh_data("Coral_Brain_%d" % (v + 1), V, F, mats=[m_brain]))
        coral_h["brain"].append(max(float(p[2]) for p in V))
    for v in range(3):
        V, F, M = staghorn_mesh(rng, scale=1.0 + 0.2 * v)
        coral_src["staghorn"].append(C.mesh_data("Coral_Staghorn_%d" % (v + 1), V, F, mats=[m_stag[v]], face_mat=M))
        coral_h["staghorn"].append(max(float(p[2]) for p in V))
    for v in range(2):
        V, F = fan_mesh(rng, radius=1.0 + 0.2 * v)
        coral_src["fan"].append(C.mesh_data("Coral_Fan_%d" % (v + 1), V, F, mats=[m_fan[v]]))
        coral_h["fan"].append(max(float(p[2]) for p in V))
    counts = {"brain": 0, "staghorn": 0, "fan": 0}
    CORAL_CLEAR = 1.2   # 珊瑚顶至少在水面下 1.2 m：岸线泡沫带 ~1 m，再浅就被白沫盖住

    def place_coral(kind, x, y):
        z = float(L.terrain(x, y))
        if z > -0.7 or z < -7.0:
            return False
        lst = coral_src[kind]
        sc = {"brain": rng.uniform(0.5, 1.5), "staghorn": rng.uniform(0.9, 2.0), "fan": rng.uniform(0.7, 1.6)}[kind]
        vi = int(rng.integers(0, len(lst)))
        rot = rng.uniform(0, 6.283)
        jz = rng.uniform(0.85, 1.15)
        z0 = z - 0.04
        # 按源 mesh 实际高度缩到「顶 >= CORAL_CLEAR 水深」以内；深度连最小株都放不下就跳过
        room = (-CORAL_CLEAR - z0) / max(coral_h[kind][vi] * jz, 1e-4)
        if room < 0.25:
            return False
        sc = min(sc, room)
        C.instance("Coral_%s_%03d" % (kind.capitalize(), counts[kind]), lst[vi],
                   (x, y, z0), rot, (sc, sc, sc * jz), "Props")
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
        V, F, SUV, SCOL = school_mesh(rng, cnt)
        ob = C.make_mesh("Fish_School_%d" % (si + 1), V, F, "Props", mats=[m_fish[si % 3]],
                         uv=SUV, attrs=SCOL)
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

    # ---- beach life props: boats / kayaks / surfboards / umbrellas / towels /
    #      buoys / life rings / crates (generators in lib/beach_kit.py)
    #
    # Anchored around the 5 shell-cluster beach spots (deterministic, spread round the
    # island), kept in the dry-sand band shore <= 13 m so the beach-fringe palms
    # (shore > 14 m) and dune grass (shore > 13 m) never grow through an umbrella, and
    # clear of the graded track corridor and the boardwalk.  Buoys float in the lagoon
    # (depth -1.2..-4.2 m, inside the reef ring).  Life rings + 3 crates sit on the
    # boardwalk deck.
    brng = np.random.default_rng(31)
    m_hull = P.material("Prop_Boat_Hull")
    m_hull_trim = P.material("Prop_Boat_Trim")
    m_kayak = P.material("Prop_Kayak_Orange")
    m_canvas_red = P.material("Prop_Canvas_Red")
    m_canvas_cream = P.material("Prop_Canvas_Cream")
    m_buoy_red = P.material("Prop_Buoy_Red")
    m_buoy_white = P.material("Prop_Buoy_White")
    m_wood = P.material("Timber")
    m_wood_dark = P.material("Timber_Dark")

    def _beach_src(name, gen, mats, **kw):
        V, F, FM = gen(brng, **kw)
        return C.mesh_data(name, V, F, mats=mats, face_mat=FM, sharp_angle=40)

    boat_src = _beach_src("Boat_Row", boat_mesh, [m_hull, m_hull_trim, m_wood])
    kayak_src = _beach_src("Kayak_Touring", kayak_mesh, [m_kayak, m_wood_dark])
    surf_src = [
        _beach_src("Surfboard_Cream", surfboard_mesh, [m_canvas_cream]),
        _beach_src("Surfboard_Red", surfboard_mesh, [m_canvas_red]),
        _beach_src("Surfboard_Orange", surfboard_mesh, [m_kayak]),
    ]
    umb_src = [
        _beach_src("Umbrella_Red", umbrella_mesh, [m_canvas_red, m_wood]),
        _beach_src("Umbrella_Cream", umbrella_mesh, [m_canvas_cream, m_wood]),
    ]
    buoy_src = _beach_src("BeachBuoy", buoy_mesh, [m_buoy_red, m_buoy_white, m_hull_trim])
    ring_src = _beach_src("LifeRing", life_ring_mesh, [m_buoy_white, m_canvas_red])
    crate_src = _beach_src("BeachCrate", crate_mesh, [m_wood, m_wood_dark])

    occupied = [(float(sx), float(sy), 1.3) for (sx, sy) in sites]
    occupied += [(float(x), float(y), max(1.0, float(sc) * 0.7)) for (x, y, sc) in rock_pts]

    def take(x, y, r, ignore=None):
        for (px, py, pr) in occupied:
            if ignore is not None and abs(px - ignore[0]) < 1e-6 and abs(py - ignore[1]) < 1e-6:
                continue
            if math.hypot(x - px, y - py) < r + pr:
                return False
        occupied.append((float(x), float(y), float(r)))
        return True

    def shore_grad(x, y, e=2.0):
        gx = float(L.shore_dist(x + e, y) - L.shore_dist(x - e, y)) / (2.0 * e)
        gy = float(L.shore_dist(x, y + e) - L.shore_dist(x, y - e)) / (2.0 * e)
        return gx, gy

    def dry_sand(x, y, margin=6.5, bw=9.0, smin=2.5, smax=13.0, zmin=0.30):
        z = float(L.terrain(x, y))
        if z < zmin:
            return None
        sd = float(L.shore_dist(x, y))
        if sd < smin or sd > smax:
            return None
        if not clear_of_track(x, y, margin):
            return None
        if _seg_dist(x, y, ja, jb) < bw:
            return None
        return z

    def around(anchor, rmin, rmax, n=120):
        for _ in range(n):
            a = brng.uniform(0.0, 6.283)
            r = brng.uniform(rmin, rmax)
            px = float(anchor[0]) + math.cos(a) * r
            py = float(anchor[1]) + math.sin(a) * r
            if abs(px) < ax and abs(py) < ay:
                yield px, py

    def walk_to_shore(anchor, target_sd, span=50.0):
        gx, gy = shore_grad(float(anchor[0]), float(anchor[1]))
        gl = math.hypot(gx, gy)
        if gl < 1e-6:
            return None
        dx, dy = -gx / gl, -gy / gl
        for _ in range(60):
            d = brng.uniform(0.0, span)
            px = float(anchor[0]) + dx * d + brng.normal(0.0, 4.0)
            py = float(anchor[1]) + dy * d + brng.normal(0.0, 4.0)
            if abs(float(L.shore_dist(px, py)) - target_sd) < 1.8:
                return px, py
        return None

    towel_rng = np.random.default_rng(47)   # 毛巾自己的 rng：不打乱海边道具的挑选序列

    def towel_object(name, x, y, rot, mat, stripe, w=0.85, l=1.75):
        """Laid beach towel: 带厚度的布（`beach_kit.towel_mesh`，上下两层 + 卷边 + 条纹），
        每个顶点按它脚下的地形抬起来铺在沙面上，不再是一张平纸片。"""
        V, F, FM = towel_mesh(towel_rng, width=w, length=l)
        ca, sa = math.cos(rot), math.sin(rot)
        Vw = []
        for (lx, ly, lz) in V:
            px = x + ca * lx - sa * ly
            py = y + sa * lx + ca * ly
            # 0.032 m 抬升：沙地渲染网格比解析地形稀，贴太近会被沙面戳出来
            Vw.append((px, py, float(L.terrain(px, py)) + 0.032 + lz))
        return C.make_mesh(name, Vw, F, "Props", mats=[mat, stripe], face_mat=FM)

    beach = dict(boats=0, kayaks=0, surfboards=0, umbrellas=0, towels=0,
                 buoys=0, life_rings=0, crates=0)

    # umbrellas: 2 per shell-cluster beach spot, towel beside each
    umbrellas = []
    for anchor in sites:
        for _ in range(2):
            for (x, y) in around(anchor, 4.0, 30.0, n=90):
                z = dry_sand(x, y)
                if z is None:
                    continue
                hs = [float(L.terrain(x + 1.2 * math.cos(a), y + 1.2 * math.sin(a)))
                      for a in (0.0, 1.57, 3.14, 4.71)]
                if max(hs) - min(hs) > 0.28:
                    continue
                if not take(x, y, 1.8):
                    continue
                k = beach["umbrellas"]
                rot = float(brng.uniform(0.0, 6.283))
                C.instance("Beach_Umbrella_%02d" % (k + 1), umb_src[k % 2],
                           (x, y, z - 0.02), rot, float(brng.uniform(0.92, 1.08)), "Props")
                beach["umbrellas"] += 1
                umbrellas.append((x, y, z, rot))
                break
    for k, (ux, uy, _uz, urot) in enumerate(umbrellas):
        for _ in range(14):
            a = brng.uniform(0.0, 6.283)
            r = brng.uniform(1.15, 1.7)
            tx, ty = ux + math.cos(a) * r, uy + math.sin(a) * r
            if dry_sand(tx, ty, margin=4.0, bw=6.0) is None:
                continue
            if not take(tx, ty, 0.55, ignore=(ux, uy)):
                continue
            if k % 2 == 0:
                towel_object("Beach_Towel_%02d" % (beach["towels"] + 1), tx, ty,
                             float(brng.uniform(0.0, 6.283)), m_canvas_cream, m_canvas_red)
            else:
                towel_object("Beach_Towel_%02d" % (beach["towels"] + 1), tx, ty,
                             float(brng.uniform(0.0, 6.283)), m_canvas_red, m_canvas_cream)
            beach["towels"] += 1
            break

    # surfboards: lying beside the first four umbrellas
    for (ux, uy, _uz, _urot) in umbrellas[:4]:
        for _ in range(16):
            a = brng.uniform(0.0, 6.283)
            r = brng.uniform(1.9, 2.9)
            sx, sy = ux + math.cos(a) * r, uy + math.sin(a) * r
            z = dry_sand(sx, sy, margin=4.0, bw=6.0)
            if z is None:
                continue
            rot = float(brng.uniform(0.0, 6.283))
            hs = [float(L.terrain(sx + math.cos(rot) * t, sy + math.sin(rot) * t)) for t in (-1.0, 0.0, 1.0)]
            if max(hs) - min(hs) > 0.22:
                continue
            if not take(sx, sy, 1.2, ignore=(ux, uy)):
                continue
            k = beach["surfboards"]
            C.instance("Beach_Surfboard_%02d" % (k + 1), surf_src[k % len(surf_src)],
                       (sx, sy, sum(hs) / len(hs) + 0.03), rot, 1.0, "Props")
            beach["surfboards"] += 1
            break

    # beached rowboats: one per beach spot, bow towards the water, half out of the sand
    for anchor in sites:
        if beach["boats"] >= 5:
            break
        spot = walk_to_shore(anchor, float(brng.uniform(2.2, 5.2)))
        if spot is None:
            continue
        bx, by = spot
        if float(L.terrain(bx, by)) < -0.25:
            continue
        if not clear_of_track(bx, by, 9.0) or _seg_dist(bx, by, ja, jb) < 12.0:
            continue
        gx, gy = shore_grad(bx, by)
        gl = math.hypot(gx, gy) or 1.0
        rot = math.atan2(-gy / gl, -gx / gl) + float(brng.uniform(-0.35, 0.35))
        hs = []
        for (du, dv) in ((1.7, 0.0), (-1.7, 0.0), (0.0, 0.68), (0.0, -0.68), (0.0, 0.0)):
            qx = bx + math.cos(rot) * du - math.sin(rot) * dv
            qy = by + math.sin(rot) * du + math.cos(rot) * dv
            hs.append(float(L.terrain(qx, qy)))
        if max(hs) > 0.95 or min(hs) < -0.55 or max(hs) - min(hs) > 0.8:
            continue
        if not take(bx, by, 2.3):
            continue
        k = beach["boats"]
        C.instance("Boat_%02d" % (k + 1), boat_src,
                   (bx, by, float(np.percentile(hs, 30)) + 0.46), rot,
                   float(brng.uniform(0.92, 1.06)), "Props")
        beach["boats"] += 1

    # kayaks: on the dry sand near the first four beach spots
    for anchor in sites:
        if beach["kayaks"] >= 4:
            break
        for (x, y) in around(anchor, 5.0, 34.0, n=90):
            z = dry_sand(x, y)
            if z is None:
                continue
            gx, gy = shore_grad(x, y)
            rot = math.atan2(gx, gy) + float(brng.uniform(-0.5, 0.5))   # along the shoreline
            hs = [float(L.terrain(x + math.cos(rot) * t, y + math.sin(rot) * t)) for t in (-1.5, 0.0, 1.5)]
            if max(hs) - min(hs) > 0.36:
                continue
            if not take(x, y, 1.3):
                continue
            k = beach["kayaks"]
            C.instance("Kayak_%02d" % (k + 1), kayak_src,
                       (x, y, sum(hs) / len(hs) + 0.21), rot, 1.0, "Props")
            beach["kayaks"] += 1
            break

    # crates: 5 on the sand near the beach spots
    for anchor in sites:
        if beach["crates"] >= 5:
            break
        for (x, y) in around(anchor, 3.0, 26.0, n=80):
            z = dry_sand(x, y)
            if z is None or not take(x, y, 0.9):
                continue
            k = beach["crates"]
            C.instance("Beach_Crate_%02d" % (k + 1), crate_src, (x, y, z - 0.015),
                       float(brng.uniform(0.0, 6.283)), float(brng.uniform(0.9, 1.15)), "Props")
            beach["crates"] += 1
            break

    # lagoon buoys: anchored channel markers in the shallows inside the reef ring
    for _ in range(60000):
        if beach["buoys"] >= 14:
            break
        x = float(rng.uniform(-ax, ax))
        y = float(rng.uniform(-ay, ay))
        z = float(L.terrain(x, y))
        if z > -1.2 or z < -4.2:
            continue
        if float(L.ring_dist(x, y)) > -25.0:
            continue
        if float(L.shore_dist(x, y)) > -12.0:
            continue
        if not clear_of_track(x, y, 14.0) or _seg_dist(x, y, ja, jb) < 14.0:
            continue
        if not take(x, y, 4.0):
            continue
        k = beach["buoys"]
        C.instance("Beach_Buoy_%02d" % (k + 1), buoy_src, (x, y, 0.0),
                   float(rng.uniform(0.0, 6.283)), float(rng.uniform(0.9, 1.15)), "Props")
        beach["buoys"] += 1

    # boardwalk deck: life rings flat on the planks + 3 crates, clear of the villa spurs
    ba, bb = np.asarray(ja, dtype=float), np.asarray(jb, dtype=float)
    bd = (bb - ba) / np.linalg.norm(bb - ba)
    bn = np.array([-bd[1], bd[0]])
    bln = float(np.linalg.norm(bb - ba))
    deck_z = float(L.DECK_Z)
    for k, fr in enumerate((0.065, 0.145, 0.305, 0.50, 0.665, 0.93)):
        side = 1 if k % 2 == 0 else -1
        p = ba + bd * (fr * bln) + bn * side * 0.58
        C.instance("Beach_LifeRing_%02d" % (k + 1), ring_src, (float(p[0]), float(p[1]), deck_z + 0.015),
                   float(brng.uniform(0.0, 6.283)), 1.0, "Props")
        beach["life_rings"] += 1
    for k, fr in enumerate((0.10, 0.40, 0.74)):
        side = 1 if k % 2 == 0 else -1
        p = ba + bd * (fr * bln) + bn * side * 0.85
        rot = math.atan2(bd[1], bd[0]) + float(brng.uniform(-0.35, 0.35))
        C.instance("Beach_Crate_%02d" % (beach["crates"] + 1), crate_src,
                   (float(p[0]), float(p[1]), deck_z), rot, float(brng.uniform(0.85, 1.0)), "Props")
        beach["crates"] += 1

    info["beach"] = beach
    return info
