"""Street furniture for the tokyo night city: street lamps, traffic signals, vending machines.

All of it stands on the raised sidewalk ring (z = PAD_Z) of the street lattice, 8.2 m
out from the street centreline (clear of the 6 m carriageway, the kerbs and the invisible
barrier at 7.4..8.0 m):

  - `City_Lamp_###`    : 8.2 m street lamp, arm over the carriageway, emissive head
                         (two archetypes: `City_Lamp_Warm` / `City_Lamp_Cool`)
  - `City_Signal_###`  : three-lens traffic signal on a 5.2 m post at the intersection
                         corners the race route does not drive through (two archetypes:
                         red lit / green lit; the amber lens stays dark)
  - `City_Vending_###` : glowing vending machine on the sidewalk, facing the street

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

import layout as L  # noqa: E402

SIDEWALK_LAT = 8.2            # m from the street centreline
LAMP_HEIGHT = 8.2
LAMP_STEP_A = 44.0            # m from the segment start / end
LAMP_STEP_B = 96.0
SIGNAL_CORNER = (8.2, 7.6)    # m off the two street centrelines at a junction
VENDING_PROB = 0.20


def _lamp_mesh(name, head_mat):
    mb = C.MB()
    mb.cyl((0.0, 0.0, 0.0), (0.0, 0.0, 0.5), 0.26, 0.30, sides=6, mat=0)
    mb.cyl((0.0, 0.0, 0.0), (0.0, 0.0, LAMP_HEIGHT), 0.14, 0.10, sides=6, mat=0)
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


def _yaw_to(dx, dy):
    """Rotation about Z that points the local -Y axis along (dx, dy)."""
    return math.atan2(dx, -dy)


def build_props(tr):
    rng = np.random.default_rng(777)
    warm = _lamp_mesh("City_Lamp_Mesh_Warm", "City_Lamp_Warm")
    cool = _lamp_mesh("City_Lamp_Mesh_Cool", "City_Lamp_Cool")
    sig_red = _signal_mesh("City_Signal_Mesh_Red", "City_Signal_Red")
    sig_green = _signal_mesh("City_Signal_Mesh_Green", "City_Signal_Green")
    vend = [_vending_mesh("City_Vending_Mesh_%d" % (i + 1), m)
            for i, m in enumerate(("City_Neon_White", "City_Neon_Cyan", "City_Neon_Pink"))]

    info = dict(lamps=0, lamps_warm=0, lamps_cool=0, signals=0, vending=0)
    z_pad = L.PAD_Z

    # --- street lamps along every grid street, both sides ---------------------
    stations = []
    for x in L.XS:
        for j in range(len(L.YS) - 1):
            for y in (L.YS[j] + LAMP_STEP_A, L.YS[j] + LAMP_STEP_B):
                for side in (1.0, -1.0):
                    stations.append((x + side * SIDEWALK_LAT, y, _yaw_to(-side, 0.0)))
    for y in L.YS:
        for i in range(len(L.XS) - 1):
            for x in (L.XS[i] + LAMP_STEP_A, L.XS[i] + LAMP_STEP_B):
                for side in (1.0, -1.0):
                    stations.append((x, y + side * SIDEWALK_LAT, _yaw_to(0.0, -side)))

    for x, y, yaw in stations:
        is_warm = rng.random() < 0.62
        src = warm if is_warm else cool
        C.instance("City_Lamp_%03d" % info["lamps"], src, (x, y, z_pad), rot_z=yaw, coll_name="Props")
        info["lamps"] += 1
        if is_warm:
            info["lamps_warm"] += 1
        else:
            info["lamps_cool"] += 1

    # --- traffic signals at the junctions the race route does not cross ------
    inter = [(x, y) for x in L.XS for y in L.YS]
    ix = np.array([p[0] for p in inter])
    iy = np.array([p[1] for p in inter])
    idist, _, _ = tr.query(ix, iy)
    k = 0
    for (x, y), d in zip(inter, idist):
        if float(d) < 16.0:
            continue
        red_a = (k % 2 == 0)
        C.instance("City_Signal_%03d" % info["signals"],
                   sig_red if red_a else sig_green,
                   (x + SIGNAL_CORNER[0], y - SIGNAL_CORNER[1], z_pad), rot_z=0.0, coll_name="Props")
        info["signals"] += 1
        C.instance("City_Signal_%03d" % info["signals"],
                   sig_green if red_a else sig_red,
                   (x - SIGNAL_CORNER[1], y + SIGNAL_CORNER[0], z_pad),
                   rot_z=-0.5 * math.pi, coll_name="Props")
        info["signals"] += 1
        k += 1

    # --- glowing vending machines on the sidewalks -----------------------------
    def try_vending(x, y, dx, dy):
        if L.in_clear_zone(x, y, 1.0):
            return
        C.instance("City_Vending_%03d" % info["vending"],
                   vend[int(rng.integers(0, len(vend)))], (x, y, z_pad),
                   rot_z=_yaw_to(dx, dy), coll_name="Props")
        info["vending"] += 1

    for x in L.XS:
        for j in range(len(L.YS) - 1):
            for side in (1.0, -1.0):
                if rng.random() > VENDING_PROB:
                    continue
                y = float(rng.uniform(L.YS[j] + 22.0, L.YS[j + 1] - 22.0))
                try_vending(x + side * SIDEWALK_LAT, y, -side, 0.0)
    for y in L.YS:
        for i in range(len(L.XS) - 1):
            for side in (1.0, -1.0):
                if rng.random() > VENDING_PROB:
                    continue
                x = float(rng.uniform(L.XS[i] + 22.0, L.XS[i + 1] - 22.0))
                try_vending(x, y + side * SIDEWALK_LAT, 0.0, -side)

    info["lamp_height"] = LAMP_HEIGHT
    info["sidewalk_lat"] = SIDEWALK_LAT
    return info
