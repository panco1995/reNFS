"""Alpine roadside scenery: snow poles, alpine chalets, pasture fences, hay bales,
log stacks and hiking signposts.

Everything is placed clear of the graded road corridor (and of each other through
`layout.CLEAR_ZONES`, which flora / boulders respect as well):

  - `Pole_Snow_*`  : red/white snow marker poles just outside the guardrail, both sides,
                     every ~24 m (skipped across the tunnels and under the gantries)
  - `Chalet_*`     : six alpine farmhouses on flat meadow shelves beside the road, stone
                     foundation, timber log walls, gabled roof with wide eaves, shutters-free
                     windows, door, chimney and (on the bigger ones) a balcony
  - `Fence_*`      : short post-and-rail pasture fences grazing the meadow outside the
                     guardrail in a few places around the lap
  - `Hay_*`        : round hay bales in small clusters in the yards around the chalets
  - `Logs_*`       : a stacked log pile by the chalets' gable (firewood)
  - `TrailSign_*`  : wooden hiking signposts with two arrow boards near the roadside

All meshes are built once and instanced (linked duplicates); materials are the shared
`Prop_*` palette entries.
"""
import math
import os
import sys

import numpy as np

_LIB = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "lib"))
if _LIB not in sys.path:
    sys.path.insert(0, _LIB)

from mathutils import Matrix  # noqa: E402

import blender_kit as C  # noqa: E402
import palette as P  # noqa: E402
import track_kit as K  # noqa: E402

import layout as L  # noqa: E402

POLE_STEP = 24.0          # m between snow poles along the route
CHALET_S = (360.0, 900.0, 1480.0, 2080.0, 2700.0, 3330.0, 3880.0)
CHALET_MIN_GAP = 110.0    # m along the route between two chalets
FENCE_RUNS = (430.0, 1620.0, 2360.0, 2960.0, 3560.0)   # target start s of each fence run
FENCE_PANELS = 12         # panels per run (2.6 m each)
FENCE_PANEL_LEN = 2.6
SIGN_S = (520.0, 1750.0, 2500.0, 3620.0)


# --------------------------------------------------------------------------
# shared mesh builders
# --------------------------------------------------------------------------
def _gable(mb, mat, x, d, y_half, z_bot, z_peak, sign):
    """One triangular gable face at local x (sign = +1 front, -1 back)."""
    a = (x, -y_half, z_bot)
    b = (x, y_half, z_bot)
    c = (x, 0.0, z_peak)
    order = [a, b, c] if sign > 0 else [b, a, c]
    mb.add(order, [(0, 1, 2)], mat=mat)


def _roof_side(mb, mat, y_eave, z_ridge, z_eave, length_x, thick=0.22):
    """A sloped roof slab (box) from the ridge to one eave side (y_eave sign picks side)."""
    dy = abs(y_eave)
    dz = z_eave - z_ridge
    ls = math.hypot(dy, dz)
    th = math.atan2(dz, dy)                     # +y side tilts down toward +y
    if y_eave > 0.0:
        m = Matrix.Translation((0.0, dy * 0.5, (z_ridge + z_eave) * 0.5 + 0.06)) \
            @ Matrix.Rotation(th, 4, "X")
    else:
        m = Matrix.Translation((0.0, -dy * 0.5, (z_ridge + z_eave) * 0.5 + 0.06)) \
            @ Matrix.Rotation(math.pi - th, 4, "X")
    mb.box((0.0, 0.0, 0.0), (length_x, ls + 0.05, thick), mat=mat, matrix=m)


def chalet_data(name, mats, w, d, wall_top, ridge_z, n_win, balcony):
    """Alpine chalet mesh: local +x is the front gable (faces the road), z = 0 at ground."""
    mb = C.MB()
    wall, trim, stone, roof, glass, door = range(6)
    # stone foundation (sunk 2.4 m so sloping ground never opens a gap under the house)
    mb.box((0.0, 0.0, -0.825), (w + 0.4, d + 0.4, 3.15), mat=stone)
    # timber wall box
    wh = wall_top - 0.75
    mb.box((0.0, 0.0, 0.75 + wh * 0.5), (w, d, wh), mat=wall)
    # gable triangles
    _gable(mb, wall, w * 0.5, d, d * 0.5, wall_top, ridge_z, +1.0)
    _gable(mb, wall, -w * 0.5, d, d * 0.5, wall_top, ridge_z, -1.0)
    # roof: two overhanging slabs + ridge beam
    rise = ridge_z - wall_top
    over_y = d * 0.5 + 0.85
    eave_z = wall_top - 0.20
    rx = w + 1.30
    _roof_side(mb, roof, +over_y, ridge_z + 0.10, eave_z, rx)
    _roof_side(mb, roof, -over_y, ridge_z + 0.10, eave_z, rx)
    mb.box((0.0, 0.0, ridge_z + 0.22), (rx, 0.34, 0.14), mat=roof)
    # chimney
    cx, cy = w * 0.24, d * 0.16
    mb.box((cx, cy, ridge_z + 0.05), (0.72, 0.72, 1.55), mat=stone)
    mb.box((cx, cy, ridge_z + 0.88), (0.92, 0.92, 0.14), mat=stone)
    # windows on both long walls (frame + glass)
    zc = 0.75 + wh * 0.56
    xs = np.linspace(-w * 0.30, w * 0.30, n_win) if n_win > 1 else np.array([0.0])
    for side in (1.0, -1.0):
        for wx in xs:
            yf = side * (d * 0.5 + 0.02)
            yg = side * (d * 0.5 + 0.055)
            mb.box((float(wx), yf, zc), (1.28, 0.06, 1.34), mat=trim, rot_z=0.0)
            mb.box((float(wx), yg, zc), (0.98, 0.05, 1.04), mat=glass, rot_z=0.0)
    # front gable: door + small attic window
    mb.box((w * 0.5 + 0.03, -d * 0.22, 0.75 + 1.0), (0.10, 1.05, 2.0), mat=door)
    mb.box((w * 0.5 + 0.02, 0.0, wall_top + rise * 0.36), (0.06, 1.05, 0.95), mat=trim)
    mb.box((w * 0.5 + 0.05, 0.0, wall_top + rise * 0.36), (0.05, 0.78, 0.68), mat=glass)
    # back gable attic window
    mb.box((-w * 0.5 - 0.02, 0.0, wall_top + rise * 0.36), (0.06, 1.05, 0.95), mat=trim)
    mb.box((-w * 0.5 - 0.05, 0.0, wall_top + rise * 0.36), (0.05, 0.78, 0.68), mat=glass)
    # balcony on the +y long side
    if balcony:
        mb.box((0.0, d * 0.5 + 0.42, wall_top - 0.06), (w * 0.80, 0.92, 0.12), mat=trim)
        mb.box((0.0, d * 0.5 + 0.84, wall_top + 0.26), (w * 0.80, 0.08, 0.55), mat=trim)
        mb.box((0.0, d * 0.5 + 0.84, wall_top + 0.52), (w * 0.80, 0.14, 0.08), mat=trim)
    return mb.to_mesh(name, mats, sharp_angle=35.0)


def snow_pole_data(name, mats):
    """Red/white banded snow marker pole, 2.1 m above ground (0.25 m buried)."""
    mb = C.MB()
    z = -0.25
    for k in range(7):
        z1 = z + 0.30
        mb.cyl((0.0, 0.0, z), (0.0, 0.0, z1), 0.055, sides=6, mat=0 if k % 2 == 0 else 1,
               caps=(k == 6))
        z = z1
    # small top cap plate reads as a reflector from the car
    mb.box((0.0, 0.0, z + 0.05), (0.14, 0.05, 0.12), mat=0)
    return mb.to_mesh(name, mats, sharp_angle=40.0)


def fence_panel_data(name, mats):
    """One 2.6 m post-and-rail fence panel along local +x, centred at x = 0."""
    mb = C.MB()
    for px in (-FENCE_PANEL_LEN * 0.5 + 0.10, FENCE_PANEL_LEN * 0.5 - 0.10):
        mb.box((px, 0.0, 0.22), (0.15, 0.15, 1.55), mat=0)     # z -0.55 .. 1.0
    for rz in (0.50, 0.90):
        mb.box((0.0, 0.0, rz), (FENCE_PANEL_LEN + 0.06, 0.07, 0.14), mat=0)
    return mb.to_mesh(name, mats, sharp_angle=40.0)


def hay_bale_data(name, mats):
    """Round hay bale lying on its side (axis along local x), 1.3 m x 1.45 m."""
    mb = C.MB()
    mb.cyl((-0.65, 0.0, 0.70), (0.65, 0.0, 0.70), 0.72, sides=14, mat=0)
    mb.cyl((-0.68, 0.0, 0.70), (-0.65, 0.0, 0.70), 0.74, sides=14, mat=0, caps=False)
    mb.cyl((0.65, 0.0, 0.70), (0.68, 0.0, 0.70), 0.74, sides=14, mat=0, caps=False)
    return mb.to_mesh(name, mats, sharp_angle=40.0)


def log_stack_data(name, mats):
    """Stacked firewood: 3 + 2 + 1 logs along local x, 2.6 m long."""
    mb = C.MB()
    r = 0.17
    rows = ((3, 0.30), (2, 0.60), (1, 0.88))
    for n, z in rows:
        xs = np.linspace(-(n - 1) * 0.5 * 2 * r * 1.05, (n - 1) * 0.5 * 2 * r * 1.05, n) if n > 1 else [0.0]
        for x in xs:
            mb.cyl((-1.30, float(x), z), (1.30, float(x), z), r, sides=8, mat=0)
    # two side stakes
    for sx in (-1.22, 1.22):
        mb.box((0.0, sx, 0.55), (2.7, 0.07, 0.07), mat=0)
    return mb.to_mesh(name, mats, sharp_angle=40.0)


def signpost_data(name, mats):
    """Hiking signpost: wooden post with two arrow boards pointing opposite ways."""
    mb = C.MB()
    mb.box((0.0, 0.0, 0.85), (0.13, 0.13, 2.90), mat=0)        # post: z -0.6 .. 2.3
    # boards are flat strips running along local y; one leaves the post to +y, the other
    # to -y (each with a pointed tip) - their faces look along +-x at the approaching car
    mb.box((0.0, 0.58, 2.06), (0.06, 0.98, 0.24), mat=1)
    mb.box((0.0, -0.56, 1.62), (0.06, 0.90, 0.22), mat=2)
    y1 = 0.58 + 0.49
    mb.add([(0.0, y1, 2.18), (0.0, y1, 1.94), (0.0, y1 + 0.24, 2.06)], [(0, 1, 2)], mat=1)
    mb.add([(0.0, y1, 2.18), (0.0, y1 + 0.24, 2.06), (0.0, y1, 1.94)], [(0, 1, 2)], mat=1)
    y2 = -0.56 - 0.45
    mb.add([(0.0, y2, 1.73), (0.0, y2, 1.51), (0.0, y2 - 0.22, 1.62)], [(0, 1, 2)], mat=2)
    mb.add([(0.0, y2, 1.73), (0.0, y2 - 0.22, 1.62), (0.0, y2, 1.51)], [(0, 1, 2)], mat=2)
    return mb.to_mesh(name, mats, sharp_angle=40.0)


# --------------------------------------------------------------------------
# placement
# --------------------------------------------------------------------------
def build_scenery(tr):
    L.clear_zones_reset()
    dsm = tr.ds * L.SCALE
    total = float(tr.L_design * L.SCALE)
    rng = np.random.default_rng(73)

    m_wall = P.material("Prop_Chalet_Wall")
    m_trim = P.material("Prop_Chalet_Trim")
    m_stone = P.material("Prop_Chalet_Stone")
    m_roof = P.material("Prop_Chalet_Roof")
    m_glass = P.material("Prop_Chalet_Glass")
    m_door = P.material("Prop_Chalet_Door")
    m_fence = P.material("Prop_Fence_Wood")
    m_hay = P.material("Prop_Hay")
    m_log = P.material("Prop_Log")
    m_post = P.material("Prop_SignPost")
    m_sy = P.material("Prop_Sign_Yellow")
    m_sw = P.material("Prop_Sign_White")
    m_pr = P.material("Prop_SnowPole_Red")
    m_pw = P.material("Prop_SnowPole_White")

    gate_idx = [float(tr.i_start)] + [float(f) for f in K.checkpoint_positions(tr)]
    gates_s = [float(K.frame(tr, np.array([g]))["s"][0]) for g in gate_idx]

    def near_gate(s, margin):
        for g in gates_s:
            if abs((s - g + total * 0.5) % total - total * 0.5) < margin:
                return True
        return False

    def in_tunnel(s, margin=16.0):
        return bool(L.tunnel_span(np.array([s]), margin)[0])

    def side_of(i, side):
        return float(tr.clear_l[i] if side > 0 else tr.clear_r[i])

    def steep_at(x, y, e=2.0):
        gx = (float(L.terrain(x + e, y)) - float(L.terrain(x - e, y))) / (2.0 * e)
        gy = (float(L.terrain(x, y + e)) - float(L.terrain(x, y - e))) / (2.0 * e)
        return math.hypot(gx, gy)

    def road_clear(x, y, margin):
        """True when (x, y) keeps `margin` metres from *every* part of the loop, not just
        the section the candidate was generated from (the lap folds back on itself)."""
        d, idx, la = tr.query(np.array([x]), np.array([y]))
        clr = float(tr.clear_l[idx[0]] if la[0] > 0 else tr.clear_r[idx[0]])
        return float(d[0]) > clr + margin

    info = dict(poles=0, chalets=0, chalet_names=[], fences=0, fence_runs=0, hay=0, logs=0,
                signposts=0, clear_zones=0)

    # ---- snow poles -------------------------------------------------------
    pole_src = snow_pole_data("Pole_Snow", [m_pr, m_pw])
    step_i = max(1, int(round(POLE_STEP / dsm)))
    for i in range(0, tr.n, step_i):
        s = float(tr.s[i] * L.SCALE)
        if in_tunnel(s, 15.0) or near_gate(s, 8.0):
            continue
        for side in (1, -1):
            if rng.random() < 0.06:
                continue
            lat = side * (float(tr.bar_off[i]) + 1.05 + rng.uniform(-0.10, 0.30))
            p = K.pts(tr, np.array([float(i)]), lat)[0]
            x, y = float(p[0]), float(p[1])
            z = float(L.terrain(x, y))
            C.instance("Pole_Snow_%03d" % info["poles"], pole_src, (x, y, z - 0.02),
                       rot_z=rng.uniform(0.0, math.tau), scale=rng.uniform(0.94, 1.06),
                       coll_name="Props")
            info["poles"] += 1

    # ---- chalets ----------------------------------------------------------
    chalet_specs = [
        ("Chalet_A", dict(w=8.4, d=6.0, wall_top=3.70, ridge_z=6.30, n_win=3, balcony=True)),
        ("Chalet_B", dict(w=6.6, d=5.4, wall_top=3.40, ridge_z=5.60, n_win=2, balcony=False)),
        ("Chalet_C", dict(w=9.6, d=6.6, wall_top=4.00, ridge_z=6.90, n_win=3, balcony=True)),
    ]
    chalet_mats = [m_wall, m_trim, m_stone, m_roof, m_glass, m_door]
    chalet_src = [chalet_data(nm, chalet_mats, **kw) for nm, kw in chalet_specs]
    hay_src = hay_bale_data("Hay_Bale", [m_hay])
    logs_src = log_stack_data("Log_Stack", [m_log])

    chalet_pts = []      # (x, y, radius) for spacing checks

    def find_chalet(s_pref, kind):
        best = None
        for ds in sorted(np.arange(-90.0, 91.0, 6.0), key=abs):
            for side in (1, -1):
                for lat_off in (14.0, 21.0, 29.0, 38.0, 47.0):
                    s = s_pref + float(ds)
                    if s < 120.0 or s > total - 120.0:
                        continue
                    if in_tunnel(s, 34.0) or near_gate(s, 22.0):
                        continue
                    i = int(round(s / dsm)) % tr.n
                    lat = side * (side_of(i, side) + lat_off)
                    p = K.pts(tr, np.array([s / dsm]), lat)[0]
                    x, y = float(p[0]), float(p[1])
                    if not road_clear(x, y, 13.0):
                        continue
                    if L.in_clear_zone(x, y, 9.0):
                        continue
                    if any(math.hypot(x - cx, y - cy) < 85.0 for cx, cy, _ in chalet_pts):
                        continue
                    wz = chalet_specs[kind][1]["w"]
                    dz = chalet_specs[kind][1]["d"]
                    rad = 0.5 * math.hypot(wz, dz) + 1.4
                    st = steep_at(x, y)
                    if st > 0.42:
                        continue
                    hc = float(L.terrain(x, y))
                    hs = [hc]
                    for a in range(8):
                        ang = a * math.tau / 8.0
                        cx2 = x + math.cos(ang) * rad * 0.82
                        cy2 = y + math.sin(ang) * rad * 0.82
                        hs.append(float(L.terrain(cx2, cy2)))
                    span = max(hs) - min(hs)
                    if span > 1.9:
                        continue
                    # score: flat ground first, then closer to the road is better
                    score = span * 1.0 + lat_off * 0.035 + st * 1.2
                    # rotation: front gable (+x) faces the nearest road point
                    j = int(round(s / dsm)) % tr.n
                    dx_c = float(tr.x[j] * L.SCALE) - x
                    dy_c = float(tr.y[j] * L.SCALE) - y
                    rot = math.atan2(dy_c, dx_c)
                    if best is None or score < best[0]:
                        best = (score, x, y, hc, rot, rad, span)
        return best

    for k, s_pref in enumerate(CHALET_S):
        kind = k % len(chalet_src)
        best = find_chalet(s_pref, kind)
        if best is None:
            continue
        score, x, y, hc, rot, rad, span = best
        C.instance("Chalet_%d" % info["chalets"], chalet_src[kind], (x, y, hc), rot_z=rot,
                   scale=1.0, coll_name="Props")
        info["chalets"] += 1
        info["chalet_names"].append("Chalet_%d" % (info["chalets"] - 1))
        chalet_pts.append((x, y, rad))
        L.add_clear_zone(x, y, rad + 1.0)
        # yard: hay bales and a log stack a few metres off the gable
        yard_a = rot + rng.uniform(-2.6, 2.6)
        for _k in range(2):
            for _try in range(10):
                ang = yard_a + rng.uniform(-0.7, 0.7)
                dist = rad + rng.uniform(2.2, 5.0)
                hx = x + math.cos(ang) * dist
                hy = y + math.sin(ang) * dist
                if steep_at(hx, hy) > 0.38 or L.in_clear_zone(hx, hy, 1.0) \
                        or not road_clear(hx, hy, 7.0):
                    continue
                hz = float(L.terrain(hx, hy))
                yaw = rng.uniform(0.0, math.tau)
                n_bales = int(rng.integers(2, 4))
                for b in range(n_bales):
                    bx = hx + math.cos(yaw + 1.57) * (b * 1.55 - (n_bales - 1) * 0.78)
                    by = hy + math.sin(yaw + 1.57) * (b * 1.55 - (n_bales - 1) * 0.78)
                    bz = float(L.terrain(bx, by))
                    C.instance("Hay_%03d" % info["hay"], hay_src, (bx, by, bz - 0.10),
                               rot_z=yaw + rng.uniform(-0.15, 0.15),
                               scale=rng.uniform(0.92, 1.08), coll_name="Props")
                    info["hay"] += 1
                L.add_clear_zone(hx, hy, 2.4)
                break
        for _try in range(10):
            ang = yard_a + rng.uniform(1.7, 2.8)
            dist = rad + rng.uniform(1.8, 3.6)
            lx = x + math.cos(ang) * dist
            ly = y + math.sin(ang) * dist
            if steep_at(lx, ly) > 0.36 or L.in_clear_zone(lx, ly, 1.6) \
                    or not road_clear(lx, ly, 7.0):
                continue
            lz = float(L.terrain(lx, ly))
            C.instance("Logs_%d" % info["logs"], logs_src, (lx, ly, lz - 0.02),
                       rot_z=rng.uniform(0.0, math.tau), scale=1.0, coll_name="Props")
            info["logs"] += 1
            L.add_clear_zone(lx, ly, 1.8)
            break

    # ---- pasture fences ----------------------------------------------------
    fence_src = fence_panel_data("Fence_Panel", [m_fence])

    def fence_ok(s, side):
        if s < 100.0 or s > total - 100.0:
            return None
        if in_tunnel(s, 22.0) or near_gate(s, 14.0):
            return None
        i = int(round(s / dsm)) % tr.n
        lat = side * (side_of(i, side) + 3.1 + 0.8 * math.sin(s * 0.013))
        p = K.pts(tr, np.array([s / dsm]), lat)[0]
        x, y = float(p[0]), float(p[1])
        if not road_clear(x, y, 1.5):
            return None
        if L.in_clear_zone(x, y, 3.0):
            return None
        if steep_at(x, y, 1.5) > 0.42:
            return None
        return float(p[0]), float(p[1]), float(L.terrain(x, y)), lat

    for run_k, s_target in enumerate(FENCE_RUNS):
        placed = False
        sides_order = (1, -1) if run_k % 2 == 0 else (-1, 1)
        for ds in sorted(np.arange(-80.0, 81.0, 8.0), key=abs):
            for side in sides_order:
                s0 = s_target + float(ds)
                pts_run = []
                for k in range(FENCE_PANELS):
                    ok = fence_ok(s0 + k * FENCE_PANEL_LEN, side)
                    if ok is None:
                        pts_run = None
                        break
                    pts_run.append(ok)
                if pts_run is None:
                    continue
                for k, (x, y, z, lat) in enumerate(pts_run):
                    sk = s0 + k * FENCE_PANEL_LEN
                    fr = K.frame(tr, np.array([sk / dsm]))
                    yaw = math.atan2(float(fr["ty"][0]), float(fr["tx"][0]))
                    C.instance("Fence_%03d" % info["fences"], fence_src, (x, y, z - 0.03),
                               rot_z=yaw, scale=1.0, coll_name="Props")
                    info["fences"] += 1
                    L.add_clear_zone(x, y, 1.6)
                info["fence_runs"] += 1
                placed = True
                break
            if placed:
                break

    # ---- hiking signposts ---------------------------------------------------
    sign_src = signpost_data("TrailSign", [m_post, m_sy, m_sw])
    for sign_k, s_target in enumerate(SIGN_S):
        sign_sides = (1, -1) if sign_k % 2 == 0 else (-1, 1)
        for ds in sorted(np.arange(-70.0, 71.0, 7.0), key=abs):
            s = s_target + float(ds)
            if s < 120.0 or s > total - 120.0:
                continue
            if in_tunnel(s, 18.0) or near_gate(s, 12.0):
                continue
            done = False
            for side in sign_sides:
                i = int(round(s / dsm)) % tr.n
                lat = side * (float(tr.bar_off[i]) + 1.55)
                p = K.pts(tr, np.array([s / dsm]), lat)[0]
                x, y = float(p[0]), float(p[1])
                dq, iq, lq = tr.query(np.array([x]), np.array([y]))
                if abs(float(tr.s[iq[0]] * L.SCALE) - s) > 12.0:
                    continue                    # the lap folds back: keep near our own section
                if L.in_clear_zone(x, y, 2.0):
                    continue
                z = float(L.terrain(x, y))
                fr = K.frame(tr, np.array([s / dsm]))
                yaw = math.atan2(float(fr["ty"][0]), float(fr["tx"][0]))
                C.instance("TrailSign_%d" % info["signposts"], sign_src, (x, y, z - 0.02),
                           rot_z=yaw + rng.uniform(-0.15, 0.15), scale=1.0, coll_name="Props")
                info["signposts"] += 1
                L.add_clear_zone(x, y, 1.4)
                done = True
                break
            if done:
                break

    info["clear_zones"] = len(L.CLEAR_ZONES)
    info["chalet_source_meshes"] = len(chalet_src)
    return info
