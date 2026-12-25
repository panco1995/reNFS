"""Atoll boardwalk + overwater villa placement.

The boardwalk runs parallel to the sea-crossing section of the track, 27 m to its left, from
one shore of the lagoon channel to the other.  Six villas hang off it on alternating sides.
Villa / jetty mesh generators live in source/maps/lib/villa_kit.py; materials in the
shared palette.
"""
import math

import numpy as np
from mathutils import Matrix, Vector

import common as C
import layout as L
import palette as P
from villa_kit import villa_mesh, jetty

DECK_Z = L.DECK_Z
JETTY_W = 2.6
VILLA_OFFSET = 8.8          # m, villa centre from the boardwalk axis
SPUR_W = 2.2
VILLA_FRACS = (0.22, 0.34, 0.46, 0.58, 0.70, 0.82)


# Villa / jetty geometry lives in source/maps/lib/villa_kit.py.

def _jetty(mb, a, b, z, width, rail_gaps=((), ()), pile_every=4.0, post_every=2.0):
    """Atoll wrapper: jetty piles use the atoll terrain height field."""
    return jetty(mb, a, b, z, width, rail_gaps=rail_gaps, pile_every=pile_every,
                 post_every=post_every, terrain=L.terrain)


def build_buildings(tr, tmats):
    mats = [tmats["deck"], tmats["timber"],
            P.material("Villa_Wall_Cladding"),
            P.material("Villa_Thatch"),
            P.material("Villa_Glass"),
            P.material("Villa_Door"),
            P.material("Villa_Trim"),
            P.material("Villa_Thatch_Dark")]
    a, b = (np.asarray(p, dtype=float) for p in L.boardwalk_line())
    d = (b - a) / np.linalg.norm(b - a)
    n = np.array([-d[1], d[0]])
    ln = float(np.linalg.norm(b - a))
    villa = villa_mesh("Villa_Overwater", mats, deck_z=DECK_Z)

    villas = []
    gaps = ([], [])
    mb = C.MB()
    for k, frac in enumerate(VILLA_FRACS):
        side = 1 if k % 2 == 0 else -1
        s = frac * ln
        p = a + d * s
        # slide along the walk until the whole villa deck stands over water
        for _ in range(40):
            c = p + n * side * VILLA_OFFSET
            corners = [c + n * side * sx * 4.5 + d * sy * 4.0 for sx in (-1, 1) for sy in (-1, 1)]
            if max(float(L.terrain(q[0], q[1])) for q in corners) < -0.35:
                break
            p = p + d * 3.0
            s += 3.0
        else:
            raise RuntimeError("no water deep enough for villa %d" % (k + 1))
        c = p + n * side * VILLA_OFFSET
        rot = math.atan2(-side * n[1], -side * n[0])       # local +X looks back at the boardwalk
        ob = C.instance("Villa_%d" % (k + 1), villa, (float(c[0]), float(c[1]), DECK_Z), rot_z=rot, coll_name="Props")
        ob["villa"] = True
        villas.append(ob.name)
        gaps[0 if side > 0 else 1].append((s - SPUR_W / 2 - 0.2, s + SPUR_W / 2 + 0.2))
        _jetty(mb, p + n * side * (JETTY_W / 2 - 0.02), p + n * side * (VILLA_OFFSET - 4.5 + 0.25), DECK_Z, SPUR_W)
    _jetty(mb, a, b, DECK_Z, JETTY_W, rail_gaps=gaps)
    bw = mb.build("Boardwalk", "Props", mats, sharp_angle=35)
    return dict(villas=len(villas), villa_names=villas, boardwalk=bw.name, boardwalk_length=ln,
                boardwalk_a=[float(a[0]), float(a[1])], boardwalk_b=[float(b[0]), float(b[1])], deck_z=DECK_Z)
