"""Street furniture and street life for the tokyo night city.

Everything here stands on a real raised sidewalk pad (z = PAD_Z): block pads inside
the 140 m street lattice (minus the R 22 corner cuts) or the outer perimeter ring.
Nothing is placed off the pads (the old outer-grid lamp rows floated over the bare
terrain) and nothing is placed inside the route corridor (`ROUTE_CLEAR_M`, which also
covers the elevated deck footprint):

  - `City_Lamp_###`        : 8.2 m street lamp, arm over the carriageway, emissive head
                             (warm sodium / cool LED archetypes)
  - `City_Signal_###`      : three-lens traffic signal on a 5.2 m post at intersection
                             corners the race route does not cross
  - `City_Vending_###`     : glowing vending machine on the sidewalk, facing the street
  - `City_StreetTree_###`  : small sidewalk trees (two shared meshes, foliage shader)
  - `City_Pole_###`        : concrete utility pole with crossarms + transformer
  - `City_Wires`           : overhead wires strung pole to pole along each street
  - `City_ParkedCar_###`   : parked cars along the curb of streets the route does not use
  - `City_BusStop_###`     : lit bus shelter with bench + ad lightbox
  - `City_Bench_###` / `City_Bin_###` / `City_UtilityBox_###` / `City_RoadSign_###` :
                             sidewalk clutter kits

The emissive materials are the night lights of the city; the glb carries no real lamps
(Godot adds the scene glow, see CarSpecs.TRACKS["tokyo"]["glow"]).
"""
import math
import os
import sys

import numpy as np

_LIB = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "lib"))
if _LIB not in sys.path:
    sys.path.insert(0, _LIB)

import blender_kit as C  # noqa: E402
import palette as P  # noqa: E402
from flora_kit import plant_data, tree_mesh  # noqa: E402
from math_kit import Spacing  # noqa: E402

import layout as L  # noqa: E402

SIDEWALK_LAT = 8.2            # m from the street centreline (lamps / vending)
LAMP_HEIGHT = 8.2
LAMP_OFFS = (26.0, 70.0, 114.0)   # m along each 140 m block side
SIGNAL_CORNER = (8.2, 7.6)    # m off the two street centrelines at a junction
VENDING_PROB = 0.30

TREE_LAT = 9.25               # m from the street centreline
POLE_LAT = 9.60
POLE_OFFS = (20.0, 66.0, 112.0)
CLUTTER_LAT = 9.35
BUS_LAT = 9.00

ROUTE_CLEAR_M = 9.0           # m, plan distance to the street-level route (lamps 8.2)
ELEV_CLEAR_M = 8.2            # m, plan distance to the elevated route / deck edge
CAR_CLEAR_M = 12.0            # m, parked cars keep this far from any route sample

CAR_PAINTS = ("City_Car_White", "City_Car_Black", "City_Car_Silver", "City_Car_Red",
              "City_Car_Blue", "City_Car_Green", "City_Car_Taxi")
SIGN_PLATES = ("City_RoadSign_Blue", "City_RoadSign_Green", "City_RoadSign_Yellow")


# --------------------------------------------------------------------------
# Mesh builders
# --------------------------------------------------------------------------
def _lamp_mesh(name, head_mat):
    mb = C.MB()
    mb.cyl((0.0, 0.0, 0.0), (0.0, 0.0, 0.55), 0.28, 0.32, sides=8, mat=0)
    mb.cyl((0.0, 0.0, 0.0), (0.0, 0.0, LAMP_HEIGHT), 0.15, 0.10, sides=6, mat=0)
    mb.box((0.0, -1.15, LAMP_HEIGHT - 0.02), (0.14, 2.3, 0.14), mat=0)
    mb.box((0.0, -2.15, LAMP_HEIGHT - 0.14), (0.46, 0.95, 0.22), mat=1)
    mb.box((0.0, -2.15, LAMP_HEIGHT - 0.27), (0.36, 0.80, 0.06), mat=1)
    return mb.to_mesh(name, [P.material("City_Steel"), P.material(head_mat)], 35.0)


def _signal_mesh(name, lit_mat):
    mb = C.MB()
    mb.cyl((0.0, 0.0, 0.0), (0.0, 0.0, 5.2), 0.14, 0.11, sides=6, mat=0)
    mb.box((0.0, 0.0, 5.25), (0.52, 0.52, 0.22), mat=0)
    mb.box((0.0, -0.28, 4.30), (0.48, 0.42, 1.45), mat=1)          # housing
    lens = ((4.75, 2 if lit_mat == "City_Signal_Red" else 3),
            (4.30, 3),
            (3.85, 2 if lit_mat == "City_Signal_Green" else 3))
    for z, m in lens:
        mb.box((0.0, -0.52, z), (0.26, 0.08, 0.26), mat=m)          # lens
        mb.box((0.0, -0.55, z + 0.20), (0.46, 0.24, 0.08), mat=1)   # visor
    return mb.to_mesh(name, [P.material("City_Steel"), P.material("City_Sign_Dark"),
                             P.material(lit_mat), P.material("City_Sign_Dark")], 35.0)


def _vending_mesh(name, front_mat):
    mb = C.MB()
    mb.box((0.0, 0.0, 0.925), (1.05, 0.78, 1.85), mat=0)
    mb.box((0.0, -0.40, 1.12), (0.82, 0.06, 1.06), mat=1)          # lit product panel
    mb.box((0.0, -0.40, 0.29), (0.82, 0.05, 0.22), mat=0)          # coin slot strip
    mb.box((0.0, 0.0, 1.88), (1.10, 0.84, 0.08), mat=0)
    return mb.to_mesh(name, [P.material("City_Concrete_Light"), P.material(front_mat)], 35.0)


def _pole_mesh(name):
    mb = C.MB()
    mb.cyl((0.0, 0.0, 0.0), (0.0, 0.0, 9.2), 0.17, 0.11, sides=6, mat=0)
    mb.box((0.0, 0.0, 8.55), (0.10, 2.1, 0.11), mat=1)             # upper crossarm
    mb.box((0.0, 0.0, 7.95), (0.10, 1.6, 0.10), mat=1)             # lower crossarm
    for dy in (-0.85, 0.0, 0.85):
        mb.box((0.0, dy, 8.72), (0.09, 0.09, 0.22), mat=2)         # insulators
    mb.cyl((0.36, 0.0, 6.25), (0.36, 0.0, 7.05), 0.30, 0.30, sides=8, mat=2)   # transformer
    mb.box((-0.28, 0.0, 6.65), (0.08, 0.55, 0.08), mat=1)          # transformer bracket
    mb.box((0.0, -0.20, 3.4), (0.42, 0.05, 0.55), mat=1)           # pole number plate
    mb.box((-0.42, 0.0, 5.4), (0.08, 0.08, 0.7), mat=1)            # step bolts
    mb.box((0.42, 0.0, 4.6), (0.08, 0.08, 0.7), mat=1)
    return mb.to_mesh(name, [P.material("City_Concrete"), P.material("City_Sign_Dark"),
                             P.material("City_Steel")], 40.0)


def _car_mesh(name, paint_mat):
    mb = C.MB()
    W, LN = 1.74, 4.35
    mb.box((0.0, 0.0, 0.62), (W, LN, 0.52), mat=0)                 # body
    mb.box((0.0, -0.15, 1.12), (W - 0.16, LN * 0.48, 0.42), mat=1)  # glasshouse
    mb.box((0.0, -0.15, 1.35), (W - 0.22, LN * 0.44, 0.08), mat=0)  # roof
    mb.box((0.0, -LN * 0.5 - 0.02, 0.46), (W * 0.96, 0.14, 0.24), mat=2)   # bumpers
    mb.box((0.0, LN * 0.5 + 0.02, 0.46), (W * 0.96, 0.14, 0.24), mat=2)
    for sx in (-1.0, 1.0):
        for sy in (-1.28, 1.28):
            mb.box((sx * (W * 0.5 - 0.03), sy, 0.30), (0.20, 0.64, 0.60), mat=2)   # tyres
    mb.box((0.0, LN * 0.5 + 0.03, 0.82), (W - 0.36, 0.06, 0.10), mat=3)   # tail reflectors
    mb.box((0.0, -LN * 0.5 - 0.03, 0.80), (W - 0.40, 0.06, 0.12), mat=1)  # front grille
    return mb.to_mesh(name, [P.material(paint_mat), P.material("City_Glass"),
                             P.material("City_Sign_Dark"), P.material("City_Barrier_Red")], 40.0)


def _bus_stop_mesh(name, ad_mat):
    mb = C.MB()
    # roof canopy + two back posts + cantilever arms
    mb.box((0.0, 0.05, 2.72), (4.4, 1.8, 0.14), mat=0)
    mb.box((0.0, 0.85, 2.62), (4.4, 0.10, 0.16), mat=1)
    for sx in (-2.05, 2.05):
        mb.box((sx, 0.62, 1.35), (0.10, 0.10, 2.7), mat=0)
        mb.box((sx, -0.20, 2.60), (0.08, 1.7, 0.08), mat=0)
    # back wall + lit ad lightbox on it
    mb.box((0.0, 0.72, 1.55), (3.9, 0.10, 1.7), mat=1)
    mb.box((-0.75, 0.66, 1.58), (2.0, 0.05, 1.25), mat=2)
    mb.box((1.45, 0.66, 1.58), (0.55, 0.05, 1.25), mat=2)
    # bench
    mb.box((0.0, 0.30, 0.48), (2.6, 0.48, 0.09), mat=3)
    for sx in (-1.05, 1.05):
        mb.box((sx, 0.30, 0.24), (0.08, 0.42, 0.48), mat=0)
    # stop pole with small lit sign at the end of the shelter
    mb.cyl((2.45, -0.35, 0.0), (2.45, -0.35, 2.55), 0.055, 0.05, sides=6, mat=0)
    mb.box((2.45, -0.35, 2.30), (0.52, 0.08, 0.62), mat=2)
    return mb.to_mesh(name, [P.material("City_Steel"), P.material("City_Sign_Dark"),
                             P.material(ad_mat), P.material("City_Concrete_Light")], 40.0)


def _bench_mesh(name):
    mb = C.MB()
    mb.box((0.0, 0.0, 0.46), (1.8, 0.52, 0.08), mat=0)
    mb.box((0.0, 0.23, 0.78), (1.8, 0.07, 0.46), mat=0)
    for sx in (-0.72, 0.72):
        mb.box((sx, 0.0, 0.23), (0.08, 0.46, 0.46), mat=1)
    return mb.to_mesh(name, [P.material("City_Concrete_Light"), P.material("City_Steel")], 40.0)


def _bin_mesh(name):
    mb = C.MB()
    mb.box((0.0, 0.0, 0.46), (0.52, 0.52, 0.90), mat=0)
    mb.box((0.0, 0.0, 0.93), (0.58, 0.58, 0.07), mat=1)
    mb.box((0.0, -0.27, 0.68), (0.34, 0.04, 0.18), mat=1)
    return mb.to_mesh(name, [P.material("City_Steel"), P.material("City_Sign_Dark")], 40.0)


def _utility_box_mesh(name):
    mb = C.MB()
    mb.box((0.0, 0.0, 0.07), (1.10, 0.68, 0.14), mat=2)
    mb.box((0.0, 0.0, 0.70), (1.00, 0.58, 1.16), mat=0)
    mb.box((0.0, 0.0, 1.30), (1.06, 0.64, 0.07), mat=1)
    for z in (0.42, 0.68):
        mb.box((0.0, -0.30, z), (0.62, 0.03, 0.10), mat=1)
    return mb.to_mesh(name, [P.material("City_Furniture_Light"), P.material("City_Sign_Dark"),
                             P.material("City_Concrete_Dark")], 40.0)


def _road_sign_mesh(name, plate_mat):
    mb = C.MB()
    mb.cyl((0.0, 0.0, 0.0), (0.0, 0.0, 2.85), 0.060, 0.052, sides=6, mat=0)
    mb.box((0.0, -0.03, 2.45), (1.00, 0.06, 0.66), mat=1)
    mb.box((0.0, -0.005, 2.45), (1.08, 0.03, 0.74), mat=2)
    if plate_mat == "City_RoadSign_Yellow":
        mb.box((0.0, -0.03, 1.72), (0.70, 0.05, 0.48), mat=1)
    return mb.to_mesh(name, [P.material("City_Steel"), P.material(plate_mat),
                             P.material("City_Barrier_White")], 40.0)


def _yaw_to(dx, dy):
    """Rotation about Z that points the local -Y axis along (dx, dy)."""
    return math.atan2(dx, -dy)


def _sidewalk_points(lat, offs):
    """World points `lat` metres off each grid street centreline at along-block offsets."""
    pts = []
    for x in L.XS:
        for j in range(len(L.YS) - 1):
            y0 = L.YS[j]
            for o in offs:
                for side in (1.0, -1.0):
                    pts.append((x + side * lat, y0 + o, side, ("x", x), y0 + o, side, side, 0.0))
    for y in L.YS:
        for i in range(len(L.XS) - 1):
            x0 = L.XS[i]
            for o in offs:
                for side in (1.0, -1.0):
                    pts.append((x0 + o, y + side * lat, side, ("y", y), x0 + o, side, 0.0, side))
    return pts


def _clear_of_route(tr, pts, r_street=ROUTE_CLEAR_M, r_elev=ELEV_CLEAR_M):
    """Boolean mask: points clear of the street-level and elevated route corridors."""
    if not pts:
        return np.zeros(0, dtype=bool)
    xs = np.array([p[0] for p in pts])
    ys = np.array([p[1] for p in pts])
    d, idx, _ = tr.query(xs, ys)
    sl = tr.z[idx] <= L.STREET_GRADED_Z
    ok = np.where(sl, d > r_street, d > r_elev)
    return ok


def _beam(mb, p0, p1, w, mat):
    """Thin horizontal box beam from p0 to p1 (used for overhead wires)."""
    p0 = np.asarray(p0, dtype=np.float64)
    p1 = np.asarray(p1, dtype=np.float64)
    mid = 0.5 * (p0 + p1)
    d = np.abs(p1 - p0)
    mb.box((float(mid[0]), float(mid[1]), float(mid[2])),
           (max(float(d[0]), w) + w, max(float(d[1]), w) + w, w), mat=mat)


# --------------------------------------------------------------------------
# Placement
# --------------------------------------------------------------------------
def build_props(tr):
    rng = np.random.default_rng(777)
    warm = _lamp_mesh("City_Lamp_Mesh_Warm", "City_Lamp_Warm")
    cool = _lamp_mesh("City_Lamp_Mesh_Cool", "City_Lamp_Cool")
    sig_red = _signal_mesh("City_Signal_Mesh_Red", "City_Signal_Red")
    sig_green = _signal_mesh("City_Signal_Mesh_Green", "City_Signal_Green")
    vend = [_vending_mesh("City_Vending_Mesh_%d" % (i + 1), m)
            for i, m in enumerate(("City_Neon_White", "City_Neon_Cyan", "City_Neon_Pink"))]
    pole_src = _pole_mesh("City_Pole_Mesh")
    buses = [_bus_stop_mesh("City_BusStop_Mesh_%d" % (i + 1), m)
             for i, m in enumerate(("City_Screen_Cyan", "City_Neon_White", "City_Screen_Pink"))]
    bench_src = _bench_mesh("City_Bench_Mesh")
    bin_src = _bin_mesh("City_Bin_Mesh")
    ubox_src = _utility_box_mesh("City_UtilityBox_Mesh")
    signs = [_road_sign_mesh("City_RoadSign_Mesh_%d" % (i + 1), m)
             for i, m in enumerate(SIGN_PLATES)]
    car_srcs = [_car_mesh("City_ParkedCar_Mesh_%d" % (i + 1), m)
                for i, m in enumerate(CAR_PAINTS)]
    m_trunk = P.material("Palm_Trunk")
    m_leaf = P.material("Tree_Leaf")
    tree_srcs = []
    for v, (th, cr, trr) in enumerate([(4.8, 1.35, 0.13), (5.8, 1.60, 0.16)]):
        r2 = np.random.default_rng(4100 + v)
        tree_srcs.append(plant_data("City_StreetTree_Mesh_%d" % (v + 1),
                                    tree_mesh(r2, height=th, crown_r=cr, trunk_r=trr, leaves=11),
                                    [m_trunk, m_leaf]))

    info = dict(lamps=0, lamps_warm=0, lamps_cool=0, signals=0, vending=0,
                trees=0, poles=0, wire_spans=0, parked=0, bus_stops=0,
                benches=0, bins=0, boxes=0, road_signs=0)
    z_pad = L.PAD_Z
    sp = Spacing(2.5)             # every street prop keeps this spacing from the others

    # --- street lamps along every grid street, both sides ---------------------
    lamp_pts = _sidewalk_points(SIDEWALK_LAT, LAMP_OFFS)
    lamp_ok = _clear_of_route(tr, lamp_pts)
    for (x, y, side, key, along, sgn, dx, dy), ok in zip(lamp_pts, lamp_ok):
        if not ok or not L.pad_on(x, y):
            continue
        if not sp.ok(x, y, 1.6):
            continue
        sp.add(x, y)
        is_warm = rng.random() < 0.62
        src = warm if is_warm else cool
        C.instance("City_Lamp_%03d" % info["lamps"], src, (x, y, z_pad),
                   rot_z=_yaw_to(-dx, -dy), coll_name="Props")
        info["lamps"] += 1
        if is_warm:
            info["lamps_warm"] += 1
        else:
            info["lamps_cool"] += 1

    # --- traffic signals at the junctions the race route does not cross ------
    inter = [(x, y) for x in L.XS for y in L.YS]
    ix = np.array([p[0] for p in inter])
    iy = np.array([p[1] for p in inter])
    idist, iidx, _ = tr.query(ix, iy)
    k = 0
    for (x, y), d, ii in zip(inter, idist, iidx):
        if float(d) < 16.0:
            continue
        cand = [(x + SIGNAL_CORNER[0], y - SIGNAL_CORNER[1], 0.0),
                (x - SIGNAL_CORNER[1], y + SIGNAL_CORNER[0], -0.5 * math.pi)]
        if not all(L.pad_on(cx, cy) for cx, cy, _ in cand):
            continue
        red_a = (k % 2 == 0)
        for cx, cy, yaw in cand:
            sp.add(cx, cy)
        C.instance("City_Signal_%03d" % info["signals"],
                   sig_red if red_a else sig_green,
                   (cand[0][0], cand[0][1], z_pad), rot_z=0.0, coll_name="Props")
        info["signals"] += 1
        C.instance("City_Signal_%03d" % info["signals"],
                   sig_green if red_a else sig_red,
                   (cand[1][0], cand[1][1], z_pad), rot_z=-0.5 * math.pi, coll_name="Props")
        info["signals"] += 1
        k += 1

    # --- glowing vending machines on the sidewalks -----------------------------
    def try_vending(x, y, dx, dy):
        if L.in_clear_zone(x, y, 1.0) or not L.pad_on(x, y) or not sp.ok(x, y, 1.4):
            return
        sp.add(x, y)
        C.instance("City_Vending_%03d" % info["vending"],
                   vend[int(rng.integers(0, len(vend)))], (x, y, z_pad),
                   rot_z=_yaw_to(dx, dy), coll_name="Props")
        info["vending"] += 1

    vend_pts = []
    for x in L.XS:
        for j in range(len(L.YS) - 1):
            for side in (1.0, -1.0):
                if rng.random() > VENDING_PROB:
                    continue
                y = float(rng.uniform(L.YS[j] + 20.0, L.YS[j + 1] - 20.0))
                vend_pts.append((x + side * SIDEWALK_LAT, y, -side, 0.0))
    for y in L.YS:
        for i in range(len(L.XS) - 1):
            for side in (1.0, -1.0):
                if rng.random() > VENDING_PROB:
                    continue
                x = float(rng.uniform(L.XS[i] + 20.0, L.XS[i + 1] - 20.0))
                vend_pts.append((x, y + side * SIDEWALK_LAT, 0.0, -side))
    vok = _clear_of_route(tr, vend_pts)
    for (x, y, dx, dy), ok in zip(vend_pts, vok):
        if ok:
            try_vending(x, y, dx, dy)

    # --- utility poles + overhead wires along one side of each street ---------
    wire_spans = []
    for axis in ("x", "y"):
        if axis == "x":
            lines, blocks = L.XS, list(zip(L.YS[:-1], L.YS[1:]))
        else:
            lines, blocks = L.YS, list(zip(L.XS[:-1], L.XS[1:]))
        for li, line in enumerate(lines):
            side = 1.0 if (int(rng.integers(0, 2)) == 0) else -1.0
            seq = []
            for bi, (b0, b1) in enumerate(blocks):
                for o in POLE_OFFS:
                    along = b0 + o
                    dx, dy = (side, 0.0) if axis == "x" else (0.0, side)
                    if axis == "x":
                        x, y = line + side * POLE_LAT, along
                    else:
                        x, y = along, line + side * POLE_LAT
                    d, idx, _ = tr.query(np.array([x]), np.array([y]))
                    sl = tr.z[int(idx[0])] <= L.STREET_GRADED_Z
                    lim = ROUTE_CLEAR_M + 0.4 if sl else ELEV_CLEAR_M + 0.4
                    if float(d[0]) <= lim or not L.pad_on(x, y) or L.in_clear_zone(x, y, 1.0):
                        continue
                    if not sp.ok(x, y, 1.3):
                        continue
                    sp.add(x, y)
                    yaw = _yaw_to(-dx, -dy)
                    C.instance("City_Pole_%03d" % info["poles"], pole_src, (x, y, z_pad - 0.02),
                               rot_z=yaw, coll_name="Props")
                    info["poles"] += 1
                    seq.append((along, x, y, -dx, -dy))
            seq.sort()
            for (a0, x0, y0, ddx, ddy), (a1, x1, y1, _, _) in zip(seq[:-1], seq[1:]):
                if a1 - a0 > 70.0:
                    continue
                for off in (-0.85, 0.0, 0.85):
                    p0 = (x0 + off * ddx, y0 + off * ddy, z_pad - 0.02 + 8.78)
                    p1 = (x1 + off * ddx, y1 + off * ddy, z_pad - 0.02 + 8.78)
                    wire_spans.append((p0, p1))
                info["wire_spans"] += 1
    if wire_spans:
        mb = C.MB()
        for p0, p1 in wire_spans:
            _beam(mb, p0, p1, 0.035, 0)
        mb.build("City_Wires", "Props", [P.material("City_Sign_Dark")], sharp_angle=40.0)

    # --- sidewalk trees --------------------------------------------------------
    tree_pts = []
    for x in L.XS:
        for j in range(len(L.YS) - 1):
            for o in (40.0, 96.0):
                for side in (1.0, -1.0):
                    tree_pts.append((x + side * TREE_LAT, L.YS[j] + o, side, 0.0))
    for y in L.YS:
        for i in range(len(L.XS) - 1):
            for o in (42.0, 98.0):
                for side in (1.0, -1.0):
                    tree_pts.append((L.XS[i] + o, y + side * TREE_LAT, 0.0, side))
    tok = _clear_of_route(tr, tree_pts, ROUTE_CLEAR_M + 0.15, ELEV_CLEAR_M + 0.2)
    for (x, y, dx, dy), ok in zip(tree_pts, tok):
        if not ok:
            continue
        x += float(rng.uniform(-2.5, 2.5))
        y += float(rng.uniform(-2.5, 2.5))
        if not L.pad_on(x, y) or L.in_clear_zone(x, y, 1.0) or not sp.ok(x, y, 2.2):
            continue
        d, idx, _ = tr.query(np.array([x]), np.array([y]))
        sl = tr.z[int(idx[0])] <= L.STREET_GRADED_Z
        if float(d[0]) <= (ROUTE_CLEAR_M + 0.15 if sl else ELEV_CLEAR_M + 0.2):
            continue
        sp.add(x, y)
        C.instance("City_StreetTree_%03d" % info["trees"],
                   tree_srcs[int(rng.integers(0, len(tree_srcs)))], (x, y, z_pad - 0.03),
                   rot_z=float(rng.uniform(0.0, 6.283)), scale=float(rng.uniform(0.88, 1.12)),
                   coll_name="Props")
        info["trees"] += 1

    # --- parked cars along the curb of streets away from the route -------------
    def try_car(x, y, along_x):
        if not sp.ok(x, y, 1.1):
            return
        d, idx, _ = tr.query(np.array([x]), np.array([y]))
        if float(d[0]) <= CAR_CLEAR_M:
            return
        sp.add(x, y)
        yaw = _yaw_to(1.0 if along_x else 0.0, 1.0 if not along_x else 0.0)
        if rng.random() < 0.5:
            yaw += math.pi
        gz = float(L.terrain(np.array([x]), np.array([y]))[0])
        C.instance("City_ParkedCar_%03d" % info["parked"],
                   car_srcs[int(rng.integers(0, len(car_srcs)))], (x, y, gz),
                   rot_z=yaw, coll_name="Props")
        info["parked"] += 1

    for x in L.XS:
        for j in range(len(L.YS) - 1):
            y0, y1 = L.YS[j] + 17.0, L.YS[j + 1] - 17.0
            for side in (1.0, -1.0):
                y = y0
                while y <= y1:
                    if rng.random() < 0.20:
                        try_car(x + side * 4.85, y, False)
                    y += 7.0
    for y in L.YS:
        for i in range(len(L.XS) - 1):
            x0, x1 = L.XS[i] + 17.0, L.XS[i + 1] - 17.0
            for side in (1.0, -1.0):
                x = x0
                while x <= x1:
                    if rng.random() < 0.20:
                        try_car(x, y + side * 4.85, True)
                    x += 7.0

    # --- bus shelters (non-route streets only) ---------------------------------
    bus_pts = []
    for x in L.XS:
        for j in range(len(L.YS) - 1):
            for o in (50.0, 90.0):
                for side in (1.0, -1.0):
                    bus_pts.append((x + side * BUS_LAT, L.YS[j] + o, side, 0.0))
    for y in L.YS:
        for i in range(len(L.XS) - 1):
            for o in (50.0, 90.0):
                for side in (1.0, -1.0):
                    bus_pts.append((L.XS[i] + o, y + side * BUS_LAT, 0.0, side))
    bok = _clear_of_route(tr, bus_pts, CAR_CLEAR_M - 1.0, ELEV_CLEAR_M + 0.5)
    for (x, y, dx, dy), ok in zip(bus_pts, bok):
        if not ok or rng.random() > 0.22:
            continue
        if not L.pad_on(x, y) or L.in_clear_zone(x, y, 1.5) or not sp.ok(x, y, 2.8):
            continue
        sp.add(x, y)
        C.instance("City_BusStop_%03d" % info["bus_stops"],
                   buses[int(rng.integers(0, len(buses)))], (x, y, z_pad),
                   rot_z=_yaw_to(-dx, -dy), coll_name="Props")
        info["bus_stops"] += 1

    # --- sidewalk clutter: benches, bins, utility cabinets, street signs ------
    clutter = []
    for x in L.XS:
        for j in range(len(L.YS) - 1):
            for o in (18.0, 50.0, 88.0, 118.0):
                for side in (1.0, -1.0):
                    clutter.append((x + side * CLUTTER_LAT, L.YS[j] + o, side, 0.0))
    for y in L.YS:
        for i in range(len(L.XS) - 1):
            for o in (18.0, 50.0, 88.0, 118.0):
                for side in (1.0, -1.0):
                    clutter.append((L.XS[i] + o, y + side * CLUTTER_LAT, 0.0, side))
    cok = _clear_of_route(tr, clutter)
    for (x, y, dx, dy), ok in zip(clutter, cok):
        if not ok:
            continue
        x += float(rng.uniform(-1.5, 1.5))
        y += float(rng.uniform(-1.5, 1.5))
        if not L.pad_on(x, y) or L.in_clear_zone(x, y, 0.8) or not sp.ok(x, y, 1.2):
            continue
        d, idx, _ = tr.query(np.array([x]), np.array([y]))
        sl = tr.z[int(idx[0])] <= L.STREET_GRADED_Z
        if float(d[0]) <= (ROUTE_CLEAR_M if sl else ELEV_CLEAR_M + 0.2):
            continue
        r = rng.random()
        if r < 0.12:
            kind, src, name = "benches", bench_src, "City_Bench"
        elif r < 0.42:
            kind, src, name = "bins", bin_src, "City_Bin"
        elif r < 0.70:
            kind, src, name = "boxes", ubox_src, "City_UtilityBox"
        else:
            kind, src, name = "road_signs", signs[int(rng.integers(0, len(signs)))], "City_RoadSign"
        sp.add(x, y)
        C.instance("%s_%03d" % (name, info[kind]), src, (x, y, z_pad),
                   rot_z=_yaw_to(-dx, -dy), coll_name="Props")
        info[kind] += 1

    info["lamp_height"] = LAMP_HEIGHT
    info["sidewalk_lat"] = SIDEWALK_LAT
    return info
