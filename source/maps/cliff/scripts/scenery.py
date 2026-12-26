"""Cliff roadside / coastal scenery.

Everything is placed clear of the graded road corridor (and of each other through
`layout.CLEAR_ZONES`, which flora / rocks respect as well):

  - `Parapet_Sea`    : continuous stone parapet on the SEA side of the road (0.92 m wall +
                       coping, `Prop_Stone_Parapet`), full route length; the W-beam guardrail
                       runs on the mountain side only
  - `RetainingWall`  : low stone retaining wall on the MOUNTAIN side, just outside the
                       guardrail (`Prop_Stone_Wall`)
  - `Delineator_*`   : white/red road delineator posts along the top of the sea parapet
                       every ~24 m
  - `Mirror_*`       : one convex traffic mirror (`Prop_Mirror_*`) at every hairpin,
                       angled back at the approaching driver
  - `Lighthouse`     : white/red banded lighthouse with a lit lantern room on the cape
                       headland right at the waterline
  - `CoastHouse_*`   : four whitewashed coastal cottages with terracotta gable roofs on
                       the terrace shelves beside the road
  - `Lookout`        : timber/stone sea-view platform with railing and a coin telescope at
                       the highest pass of the route

All meshes are built once and instanced where possible; materials are the shared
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
from math_kit import runs  # noqa: E402

import layout as L  # noqa: E402

DELINEATOR_STEP = 24.0    # m between delineator posts along the parapet
HOUSE_S = (520.0, 1520.0, 2620.0, 3520.0)   # preferred route s of the coast houses
HOUSE_MIN_GAP = 180.0     # m along the route between two houses
MIRROR_THR = 1.0 / 30.0   # curvature threshold: the 15 m hairpins only


# --------------------------------------------------------------------------
# shared mesh helpers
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


def coast_house_data(name, mats, w, d, wall_top, ridge_z, n_win):
    """Whitewashed coastal cottage: local +x is the front gable, z = 0 at ground."""
    mb = C.MB()
    wall, roof, door, glass, plinth = range(5)
    # stone plinth sunk 2.2 m so sloping ground never opens a gap under the house
    mb.box((0.0, 0.0, -0.70), (w + 0.3, d + 0.3, 3.0), mat=plinth)
    wh = wall_top - 0.55
    mb.box((0.0, 0.0, 0.55 + wh * 0.5), (w, d, wh), mat=wall)
    _gable(mb, wall, w * 0.5, d, d * 0.5, wall_top, ridge_z, +1.0)
    _gable(mb, wall, -w * 0.5, d, d * 0.5, wall_top, ridge_z, -1.0)
    rise = ridge_z - wall_top
    over_y = d * 0.5 + 0.65
    eave_z = wall_top - 0.16
    rx = w + 0.95
    _roof_side(mb, roof, +over_y, ridge_z + 0.08, eave_z, rx, thick=0.18)
    _roof_side(mb, roof, -over_y, ridge_z + 0.08, eave_z, rx, thick=0.18)
    mb.box((0.0, 0.0, ridge_z + 0.18), (rx, 0.26, 0.10), mat=roof)
    # chimney
    mb.box((w * 0.22, d * 0.16, ridge_z + 0.10), (0.56, 0.56, 1.25), mat=plinth)
    mb.box((w * 0.22, d * 0.16, ridge_z + 0.78), (0.72, 0.72, 0.12), mat=plinth)
    # windows on both long walls
    zc = 0.55 + wh * 0.56
    xs = np.linspace(-w * 0.30, w * 0.30, n_win) if n_win > 1 else np.array([0.0])
    for side in (1.0, -1.0):
        for wx in xs:
            yf = side * (d * 0.5 + 0.02)
            yg = side * (d * 0.5 + 0.05)
            mb.box((float(wx), yf, zc), (1.10, 0.06, 1.18), mat=wall)
            mb.box((float(wx), yg, zc), (0.84, 0.05, 0.92), mat=glass)
    # front gable: door + attic window
    mb.box((w * 0.5 + 0.03, -d * 0.20, 0.55 + 0.95), (0.10, 0.95, 1.90), mat=door)
    mb.box((w * 0.5 + 0.02, 0.0, wall_top + rise * 0.36), (0.06, 0.92, 0.84), mat=wall)
    mb.box((w * 0.5 + 0.05, 0.0, wall_top + rise * 0.36), (0.05, 0.68, 0.60), mat=glass)
    # back gable attic window
    mb.box((-w * 0.5 - 0.02, 0.0, wall_top + rise * 0.36), (0.06, 0.92, 0.84), mat=wall)
    mb.box((-w * 0.5 - 0.05, 0.0, wall_top + rise * 0.36), (0.05, 0.68, 0.60), mat=glass)
    return mb.to_mesh(name, mats, sharp_angle=35.0)


def delineator_data(name, mats):
    """Road delineator post: white paddle with a red band + red reflector, 0.92 m tall."""
    mb = C.MB()
    mb.box((0.0, 0.0, 0.26), (0.11, 0.11, 1.00), mat=0)       # z -0.24 .. 0.76
    mb.box((0.0, 0.0, 0.64), (0.12, 0.12, 0.20), mat=1)       # red band
    mb.box((0.035, 0.0, 0.88), (0.03, 0.15, 0.11), mat=1)     # reflector facing the road
    return mb.to_mesh(name, mats, sharp_angle=40.0)


def mirror_data(name, mats):
    """Convex traffic mirror: galvanised post, orange housing, mirror glass facing +X."""
    mb = C.MB()
    post, frame, glass = range(3)
    mb.cyl((0.0, 0.0, -0.45), (0.0, 0.0, 2.42), 0.055, sides=8, mat=post)
    mb.cyl((-0.06, 0.0, 2.12), (0.14, 0.0, 2.12), 0.46, sides=18, mat=frame)   # housing
    mb.cyl((0.145, 0.0, 2.12), (0.165, 0.0, 2.12), 0.37, sides=18, mat=glass)  # glass
    mb.box((0.06, 0.0, 2.60), (0.34, 0.78, 0.05), mat=frame)                   # rain hood
    mb.box((-0.09, 0.0, 2.12), (0.16, 0.26, 0.30), mat=post)                   # bracket
    return mb.to_mesh(name, mats, sharp_angle=35.0)


def lighthouse_data(name, mats, height=26.0):
    """Banded lighthouse on an octagonal stone plinth, lantern room lit (emission)."""
    stone, white, red, lantern = range(4)
    mb = C.MB()
    # plinth
    mb.cyl((0.0, 0.0, -3.6), (0.0, 0.0, 1.4), 4.2, 3.7, sides=16, mat=stone)
    mb.cyl((0.0, 0.0, 1.4), (0.0, 0.0, 1.75), 3.9, 3.9, sides=16, mat=stone)
    # tapered tower in alternating bands
    z = 1.75
    n_band = 5
    band_h = (height - 1.75 - 4.9) / n_band
    for k in range(n_band):
        z1 = z + band_h
        r0 = np.interp(z, [1.75, height - 4.9], [2.75, 1.95])
        r1 = np.interp(z1, [1.75, height - 4.9], [2.75, 1.95])
        mb.cyl((0.0, 0.0, z), (0.0, 0.0, z1), float(r0), float(r1), sides=16,
               mat=red if k % 2 == 0 else white, caps=False)
        z = z1
    # gallery (watch room) with the outer railing wall
    mb.cyl((0.0, 0.0, z), (0.0, 0.0, z + 0.30), 2.70, 2.70, sides=16, mat=stone)
    mb.cyl((0.0, 0.0, z + 0.30), (0.0, 0.0, z + 1.05), 2.52, 2.52, sides=16, mat=white)
    zb = z + 1.05
    # lantern room (emissive glass) + mullions + roof
    mb.cyl((0.0, 0.0, zb), (0.0, 0.0, zb + 2.90), 1.40, 1.40, sides=16, mat=lantern)
    for a in range(8):
        ang = a * math.tau / 8.0
        cx, cy = math.cos(ang) * 1.44, math.sin(ang) * 1.44
        mb.box((cx, cy, zb + 1.45), (0.12, 0.12, 2.96), mat=white)
    mb.cyl((0.0, 0.0, zb + 2.90), (0.0, 0.0, zb + 4.05), 1.72, 0.10, sides=16, mat=red)
    mb.cyl((0.0, 0.0, zb + 4.05), (0.0, 0.0, zb + 4.45), 0.12, 0.04, sides=8, mat=red)
    # door at the foot of the tower + two small tower windows on the seaward face
    mb.box((-2.95, 0.0, 2.85), (0.70, 1.05, 2.05), mat=stone)
    for zz in (7.5, 13.5):
        mb.box((-2.60, 0.0, zz), (0.30, 0.62, 0.92), mat=stone)
    return mb.to_mesh(name, mats, sharp_angle=35.0)


def lookout_data(name, mats):
    """Sea-view platform: local +X points out to sea, z = 0 at the road plane."""
    mb = C.MB()
    deck, rail, scope = range(3)
    # deck 4.4 m (x) x 8.0 m (y), top flush with the road plane
    mb.box((0.2, 0.0, -0.19), (4.6, 8.2, 0.38), mat=deck)
    # stone base sinking into the slope
    mb.box((0.2, 0.0, -2.6), (4.0, 7.6, 4.4), mat=0)
    # railing on the three seaward edges
    for (x, y) in [(-2.0, -3.95), (-2.0, 3.95), (2.5, -3.95), (2.5, 3.95),
                   (2.5, -2.0), (2.5, 0.0), (2.5, 2.0)]:
        mb.box((x, y, 0.52), (0.10, 0.10, 1.05), mat=rail)
    for z in (0.50, 0.98):
        mb.box((2.5, 0.0, z), (0.09, 8.0, 0.09), mat=rail)
        mb.box((-2.0, 0.0, z), (0.09, 8.0, 0.09), mat=rail)
        for sy in (-1.0, 1.0):
            mb.box((0.25, sy * 3.95, z), (4.6, 0.09, 0.09), mat=rail)
    # coin telescope on a pedestal
    mb.cyl((1.9, 1.3, 0.0), (1.9, 1.3, 1.05), 0.13, sides=10, mat=rail)
    mb.cyl((1.9, 1.3, 1.05), (1.9, 1.3, 1.62), 0.09, 0.07, sides=10, mat=rail)
    mb.cyl((1.55, 1.3, 1.72), (2.45, 1.3, 1.92), 0.13, 0.16, sides=12, mat=scope)
    # an information board on the landward edge
    mb.box((-2.25, -1.6, 0.92), (0.10, 1.5, 0.85), mat=deck)
    mb.box((-2.25, -1.6, 0.42), (0.12, 1.7, 0.12), mat=rail)
    return mb.to_mesh(name, mats, sharp_angle=40.0)


# --------------------------------------------------------------------------
# placement
# --------------------------------------------------------------------------
def build_scenery(tr):
    L.clear_zones_reset()
    dsm = tr.ds * L.SCALE
    total = float(tr.L_design * L.SCALE)
    rng = np.random.default_rng(84)
    sea = L.sea_sign(tr)

    m_parapet = P.material("Prop_Stone_Parapet")
    m_wall = P.material("Prop_Stone_Wall")
    m_del_w = P.material("Prop_Delineator_White")
    m_del_r = P.material("Prop_Delineator_Red")
    m_mir_post = P.material("Prop_Mirror_Post")
    m_mir_frame = P.material("Prop_Mirror_Frame")
    m_mir_glass = P.material("Prop_Mirror_Glass")
    m_lh_white = P.material("Prop_Lighthouse_White")
    m_lh_red = P.material("Prop_Lighthouse_Red")
    m_lh_stone = P.material("Prop_Lighthouse_Stone")
    m_lh_lantern = P.material("Prop_Lighthouse_Lantern")
    m_h_wall = P.material("Prop_CoastHouse_Wall")
    m_h_roof = P.material("Prop_CoastHouse_Roof")
    m_h_door = P.material("Prop_CoastHouse_Door")
    m_h_glass = P.material("Prop_CoastHouse_Glass")
    m_h_plinth = P.material("Prop_Chalet_Stone")
    m_look_deck = P.material("Prop_Lookout_Deck")
    m_look_rail = P.material("Prop_Lookout_Rail")
    m_look_scope = P.material("Prop_Lookout_Scope")

    info = dict(parapet_runs=0, wall_runs=0, delineators=0, mirrors=0, houses=0,
                lighthouse=False, lookout=False, clear_zones=0)

    # ---- parapet (sea side) + retaining wall (mountain side) -----------------
    rib = K.Rib()
    p_lat = np.array([-0.18, -0.18, -0.26, 0.30, 0.24, 0.24])
    p_dz = np.array([-1.40, 0.78, 0.92, 0.92, 0.78, -1.40])
    for side in (1, -1):
        mask = (sea > 0.0) if side > 0 else (sea < 0.0)
        for run in runs(mask, closed=False):
            if len(run) < 2:
                continue
            base = tr.bar_off[run]
            lat = base[:, None] + p_lat[None, :]
            dz = np.broadcast_to(p_dz, lat.shape)
            lat2, dz2 = K.mirror(lat, dz, side)
            rib.add(K.ribbon(tr, run, lat2, dz2), 0)
            info["parapet_runs"] += 1
    rib.build("Parapet_Sea", "Barriers", [m_parapet], sharp_angle=35)

    rib = K.Rib()
    w_lat = np.array([0.0, 0.0, 0.55, 0.55])
    w_dz = np.array([-1.60, 1.05, 1.05, -1.60])
    for side in (1, -1):
        # mountain side (opposite the sea): side +1 is left, so it carries the wall where
        # the sea lies on the right
        mask = (sea < 0.0) if side > 0 else (sea > 0.0)
        for run in runs(mask, closed=False):
            if len(run) < 2:
                continue
            base = tr.bar_off[run] + 0.95
            lat = base[:, None] + w_lat[None, :]
            dz = np.broadcast_to(w_dz, lat.shape)
            lat2, dz2 = K.mirror(lat, dz, side)
            rib.add(K.ribbon(tr, run, lat2, dz2), 0)
            info["wall_runs"] += 1
    rib.build("RetainingWall", "Barriers", [m_wall], sharp_angle=35)

    # ---- delineators along the parapet --------------------------------------
    gate_idx = [float(tr.i_start)] + [float(f) for f in K.checkpoint_positions(tr)]
    if K.is_open(tr):
        gate_idx.append(float(tr.n - 1) - 8.0 / dsm)
    gates_s = [float(K.frame(tr, np.array([g]))["s"][0]) for g in gate_idx]

    def near_gate(s, margin):
        for g in gates_s:
            if abs(s - g) < margin:
                return True
        return False

    del_src = delineator_data("Delineator", [m_del_w, m_del_r])
    step_i = max(1, int(round(DELINEATOR_STEP / dsm)))
    for i in range(step_i // 2, tr.n - 1, step_i):
        s = float(tr.s[i] * L.SCALE)
        if near_gate(s, 8.0):
            continue
        side = int(sea[i])
        lat = side * (float(tr.bar_off[i]) + 0.62)
        p = K.pts(tr, np.array([float(i)]), lat, 0.0)[0]
        x, y, z = float(p[0]), float(p[1]), float(p[2])
        C.instance("Delineator_%03d" % info["delineators"], del_src, (x, y, z - 0.02),
                   rot_z=rng.uniform(-0.06, 0.06), scale=1.0, coll_name="Props")
        info["delineators"] += 1

    # ---- convex mirrors at the hairpins -------------------------------------
    mir_src = mirror_data("Mirror", [m_mir_post, m_mir_frame, m_mir_glass])
    for (a, b, sign, rmin) in K.corner_list(tr, thr=MIRROR_THR):
        mid = (int(a) + int(b)) // 2
        side = int(sea[mid])
        lat = side * (float(tr.bar_off[mid]) + 1.65)
        p = K.pts(tr, np.array([float(mid)]), lat, 0.0)[0]
        fr = K.frame(tr, np.array([float(mid)]))
        tx, ty = float(fr["tx"][0]), float(fr["ty"][0])
        yaw = math.atan2(-ty, -tx)              # local +X faces the approaching driver
        C.instance("Mirror_%d" % info["mirrors"], mir_src, (float(p[0]), float(p[1]), float(p[2])),
                   rot_z=yaw, scale=1.0, coll_name="Props")
        info["mirrors"] += 1

    # ---- lighthouse on the cape headland ------------------------------------
    lh_x = 0.0
    lh_y = float(L.shore_y(lh_x)) + 4.0
    lh_z = float(L.terrain(lh_x, lh_y))
    lh_src = lighthouse_data("Lighthouse", [m_lh_stone, m_lh_white, m_lh_red, m_lh_lantern])
    C.instance("Lighthouse", lh_src, (lh_x, lh_y, lh_z - 0.4), rot_z=math.radians(18.0),
               scale=1.0, coll_name="Props")
    info["lighthouse"] = True
    info["lighthouse_pos"] = [round(lh_x, 1), round(lh_y, 1), round(lh_z, 1)]
    L.add_clear_zone(lh_x, lh_y, 26.0)

    def steep_at(x, y, e=2.0):
        gx = (float(L.terrain(x + e, y)) - float(L.terrain(x - e, y))) / (2.0 * e)
        gy = (float(L.terrain(x, y + e)) - float(L.terrain(x, y - e))) / (2.0 * e)
        return math.hypot(gx, gy)

    def road_clear(x, y, margin):
        d, idx, la = tr.query(np.array([x]), np.array([y]))
        clr = float(tr.clear_l[idx[0]] if la[0] > 0 else tr.clear_r[idx[0]])
        return float(d[0]) > clr + margin

    # ---- coast houses --------------------------------------------------------
    h_specs = [
        ("CoastHouse_A", dict(w=7.2, d=5.2, wall_top=3.05, ridge_z=5.35, n_win=3)),
        ("CoastHouse_B", dict(w=5.8, d=4.6, wall_top=2.80, ridge_z=4.70, n_win=2)),
    ]
    h_mats = [m_h_wall, m_h_roof, m_h_door, m_h_glass, m_h_plinth]
    h_src = [coast_house_data(nm, h_mats, **kw) for nm, kw in h_specs]
    house_pts = []

    def find_house(s_pref, kind):
        best = None
        for ds in sorted(np.arange(-110.0, 111.0, 7.0), key=abs):
            for side in (1, -1):
                for lat_off in (15.0, 22.0, 30.0, 39.0, 48.0):
                    s = s_pref + float(ds)
                    if s < 90.0 or s > total - 90.0 or near_gate(s, 22.0):
                        continue
                    i = int(round(s / dsm))
                    i = min(max(i, 0), tr.n - 1)
                    side_clr = float(tr.clear_l[i] if side > 0 else tr.clear_r[i])
                    lat = side * (side_clr + lat_off)
                    p = K.pts(tr, np.array([s / dsm]), lat)[0]
                    x, y = float(p[0]), float(p[1])
                    if float(L.shore_v(x, y)) < 12.0:       # keep back from the cliff edge
                        continue
                    if not road_clear(x, y, 14.0) or L.in_clear_zone(x, y, 10.0):
                        continue
                    if any(math.hypot(x - cx, y - cy) < HOUSE_MIN_GAP for cx, cy in house_pts):
                        continue
                    wz = h_specs[kind][1]["w"]
                    dz_ = h_specs[kind][1]["d"]
                    rad = 0.5 * math.hypot(wz, dz_) + 1.3
                    st = steep_at(x, y)
                    if st > 0.40:
                        continue
                    hc = float(L.terrain(x, y))
                    if hc < 30.0 or hc > 150.0:
                        continue
                    hs = [hc]
                    for a in range(8):
                        ang = a * math.tau / 8.0
                        hs.append(float(L.terrain(x + math.cos(ang) * rad * 0.82,
                                                  y + math.sin(ang) * rad * 0.82)))
                    span = max(hs) - min(hs)
                    if span > 1.7:
                        continue
                    score = span + lat_off * 0.03 + st * 1.2 + (0.0 if side == -int(sea[i]) else 1.5)
                    j = min(max(int(round(s / dsm)), 0), tr.n - 1)
                    dx_c = float(tr.x[j] * L.SCALE) - x
                    dy_c = float(tr.y[j] * L.SCALE) - y
                    rot = math.atan2(dy_c, dx_c)
                    if best is None or score < best[0]:
                        best = (score, x, y, hc, rot, rad)
        return best

    for k, s_pref in enumerate(HOUSE_S):
        kind = k % len(h_src)
        best = find_house(s_pref, kind)
        if best is None:
            continue
        score, x, y, hc, rot, rad = best
        C.instance("CoastHouse_%d" % info["houses"], h_src[kind], (x, y, hc), rot_z=rot,
                   scale=1.0, coll_name="Props")
        info["houses"] += 1
        house_pts.append((x, y))
        L.add_clear_zone(x, y, rad + 1.0)

    # ---- lookout platform at the pass ---------------------------------------
    i_top = int(np.argmax(tr.z))
    side = int(sea[i_top])
    lat = side * (float(tr.bar_off[i_top]) + 14.0)
    p = K.pts(tr, np.array([float(i_top)]), lat, 0.0)[0]
    fr = K.frame(tr, np.array([float(i_top)]))
    out_x, out_y = side * float(fr["nx"][0]), side * float(fr["ny"][0])
    yaw = math.atan2(out_y, out_x)              # local +X points out to sea
    look_src = lookout_data("Lookout", [m_look_deck, m_look_rail, m_look_scope])
    C.instance("Lookout", look_src, (float(p[0]), float(p[1]), float(p[2])), rot_z=yaw,
               scale=1.0, coll_name="Props")
    info["lookout"] = True
    info["lookout_pos"] = [round(float(p[0]), 1), round(float(p[1]), 1), round(float(p[2]), 1)]
    L.add_clear_zone(float(p[0]), float(p[1]), 9.0)

    info["clear_zones"] = len(L.CLEAR_ZONES)
    info["source_meshes"] = dict(houses=len(h_src), delineator=1, mirror=1, lighthouse=1, lookout=1)
    return info
