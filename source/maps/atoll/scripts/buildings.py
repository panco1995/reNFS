"""Boardwalk along the causeway and thatched overwater villas standing in the lagoon.

The boardwalk runs parallel to the sea-crossing section of the track, 27 m to its left, from
one shore of the lagoon channel to the other.  Six villas hang off it on alternating sides.
"""
import math

import numpy as np
from mathutils import Matrix, Vector

import common as C
import layout as L

DECK_Z = L.DECK_Z
JETTY_W = 2.6
VILLA_OFFSET = 8.8          # m, villa centre from the boardwalk axis
SPUR_W = 2.2
VILLA_FRACS = (0.22, 0.34, 0.46, 0.58, 0.70, 0.82)


# --------------------------------------------------------------------------
# Geometry
# --------------------------------------------------------------------------
def _hip_roof(mb, cx, cy, hx, hy, ze, zr, rl, mat, wall=(3.2, 2.8)):
    E = [(cx - hx, cy - hy, ze), (cx + hx, cy - hy, ze), (cx + hx, cy + hy, ze), (cx - hx, cy + hy, ze)]
    R = [(cx - rl, cy, zr), (cx + rl, cy, zr)]
    ri = [0, 1, 1, 0]
    V = list(E) + R
    mb.add(V, [(0, 1, 5, 4), (1, 2, 5), (2, 3, 4, 5), (3, 0, 4)], mat=mat)
    # eave fascia + soffit (real thatch thickness)
    Ep = [(p[0], p[1], p[2] - 0.24) for p in E]
    Ip = [(cx + (wall[0] if p[0] > cx else -wall[0]), cy + (wall[1] if p[1] > cy else -wall[1]), p[2]) for p in Ep]
    mb.add(Ep + Ip, [(i, 4 + i, 4 + (i + 1) % 4, (i + 1) % 4) for i in range(4)]
           + [(4 + i, 8 + i, 8 + (i + 1) % 4, 4 + (i + 1) % 4) for i in range(4)], mat=mat)
    # lower thatch tier standing proud of the main roof
    def lerp3(a, b_, t):
        return tuple(a[k] + (b_[k] - a[k]) * t for k in range(3))

    out = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
    O = [(E[i][0] + 0.15 * out[i][0], E[i][1] + 0.15 * out[i][1], E[i][2] - 0.10) for i in range(4)]
    U = [lerp3(E[i], R[ri[i]], 0.30) for i in range(4)]
    U = [(U[i][0] + 0.09 * out[i][0], U[i][1] + 0.09 * out[i][1], U[i][2]) for i in range(4)]
    Up = [lerp3(E[i], R[ri[i]], 0.35) for i in range(4)]
    mb.add(O + U + Up, [(i, (i + 1) % 4, 4 + (i + 1) % 4, 4 + i) for i in range(4)]
           + [(4 + i, 4 + (i + 1) % 4, 8 + (i + 1) % 4, 8 + i) for i in range(4)], mat=mat)
    mb.box((cx, cy, zr + 0.04), (2 * rl + 0.35, 0.36, 0.2), mat=mat)


def _rail_run(mb, pts, z, mat, post=0.09, h=1.0):
    """Posts at every point, top + mid rail between consecutive points."""
    for p in pts:
        mb.box((p[0], p[1], z + h / 2 - 0.05), (post, post, h + 0.1), mat=mat)
    for a, b in zip(pts[:-1], pts[1:]):
        d = Vector((b[0] - a[0], b[1] - a[1], 0.0))
        ln = d.length
        ang = math.atan2(d.y, d.x)
        for zz in (z + h - 0.04, z + h * 0.52):
            mb.box(((a[0] + b[0]) / 2, (a[1] + b[1]) / 2, zz), (ln, 0.06, 0.07), rot_z=ang, mat=mat)


def villa_mesh(name, mats, hut=(6.4, 5.6, 2.7), deck=(9.0, 8.0), roof_h=3.3, deck_z=1.0):
    """Overwater villa: timber deck on piles, clad hut, thatched hip roof.

    Local +X faces the boardwalk (door + spur opening), the stairs drop into the water on -Y.
    """
    D, T, W, TH, G, DR = range(6)
    mb = C.MB()
    dx, dy = deck
    cx = -0.9
    mb.box((0.0, 0.0, -0.09), (dx, dy, 0.18), mat=T)
    mb.add([(-dx / 2, -dy / 2, 0.004), (dx / 2, -dy / 2, 0.004), (dx / 2, dy / 2, 0.004), (-dx / 2, dy / 2, 0.004)],
           [(0, 1, 2, 3)], mat=D, uvs=[[(0, 0), (dx, 0), (dx, dy), (0, dy)]])
    for px in (-dx / 2 + 0.6, 0.0, dx / 2 - 0.6):
        for py in (-dy / 2 + 0.6, dy / 2 - 0.6):
            mb.cyl((px, py, -deck_z - 4.6), (px, py, -0.18), 0.14, 0.13, sides=8, mat=T)
    lx, ly, lh = hut
    z0 = 0.15
    mb.box((cx, 0.0, z0 + lh / 2), (lx, ly, lh), mat=W)
    mb.box((cx, 0.0, z0 - 0.075), (lx + 0.4, ly + 0.4, 0.15), mat=T)
    mb.box((cx + lx / 2 + 0.02, 0.0, z0 + 1.05), (0.06, 1.0, 2.1), mat=DR)
    for sy in (-1, 1):
        mb.box((cx + lx * 0.22, sy * (ly / 2 + 0.02), z0 + 1.55), (1.5, 0.06, 1.0), mat=G)
        mb.box((cx - lx * 0.25, sy * (ly / 2 + 0.02), z0 + 1.55), (1.2, 0.06, 1.0), mat=G)
    mb.box((cx - lx / 2 - 0.02, 0.0, z0 + 1.55), (0.06, min(2.6, ly * 0.45), 1.1), mat=G)
    _hip_roof(mb, cx, 0.0, lx / 2 + 0.9, ly / 2 + 0.9, z0 + lh - 0.13, z0 + lh - 0.13 + roof_h, lx * 0.21, TH,
              wall=(lx / 2, ly / 2))
    ex, ey = dx / 2 - 0.08, dy / 2 - 0.08
    # deck railing: open at the spur (+x centre) and at the stairs (-y side)
    _rail_run(mb, [(ex, 1.5), (ex, ey), (0.0, ey), (-ex, ey), (-ex, 0.0), (-ex, -ey), (0.0, -ey), (1.45, -ey)], 0.0, T)
    _rail_run(mb, [(2.95, -ey), (ex, -ey), (ex, -1.5)], 0.0, T)
    n_step = max(2, int(deck_z / 0.23))
    for k in range(n_step):
        mb.box((2.2, -dy / 2 - 0.28 * (k + 0.5), -0.23 * (k + 1) + 0.03), (1.4, 0.28, 0.06), mat=D)
    for sx in (1.5, 2.9):
        mb.cyl((sx, -dy / 2 - 0.28 * n_step - 0.05, -0.23 * n_step - 0.6), (sx, -dy / 2 - 0.28 * n_step - 0.05, -0.05),
               0.05, sides=6, mat=T)
    return mb.to_mesh(name, mats, sharp_angle=35)


def _jetty(mb, a, b, z, width, rail_gaps=((), ()), pile_every=4.0, post_every=2.0):
    """Straight timber jetty from a to b (xy).  rail_gaps: per-side lists of (t0, t1) distances with no rail."""
    a = np.array(a, dtype=float)
    b = np.array(b, dtype=float)
    d = b - a
    ln = float(np.linalg.norm(d))
    t = d / ln
    n = np.array([-t[1], t[0]])
    ang = math.atan2(t[1], t[0]) - math.pi / 2      # the deck is modelled along local Y
    mid = (a + b) / 2
    M = Matrix.Translation((mid[0], mid[1], 0.0)) @ Matrix.Rotation(ang, 4, "Z")
    hw = width / 2
    mb.add([(-hw, -ln / 2, z + 0.004), (hw, -ln / 2, z + 0.004), (hw, ln / 2, z + 0.004), (-hw, ln / 2, z + 0.004)],
           [(0, 1, 2, 3)], mat=0, matrix=M, uvs=[[(0.0, 0.0), (width, 0.0), (width, ln), (0.0, ln)]])
    mb.box((0.0, 0.0, z - 0.09), (width, ln, 0.18), mat=1, matrix=M)
    n_pile = max(2, int(ln / pile_every) + 1)
    for k in range(n_pile):
        s = -ln / 2 + 0.4 + (ln - 0.8) * k / (n_pile - 1)
        for sg in (-1, 1):
            p = a + t * (s + ln / 2) + n * sg * (hw - 0.18)
            bed = float(L.terrain(p[0], p[1]))
            mb.cyl((p[0], p[1], bed - 0.7), (p[0], p[1], z - 0.18), 0.12, 0.11, sides=8, mat=1)
    n_post = max(2, int(ln / post_every) + 1)
    for si, sg in enumerate((1, -1)):
        seg = []
        for k in range(n_post):
            s = (ln - 0.2) * k / (n_post - 1)
            p = a + t * s + n * sg * (hw - 0.07)
            if any(g0 <= s <= g1 for (g0, g1) in rail_gaps[si]):
                if len(seg) > 1:
                    _rail_run(mb, seg, z, 1, post=0.08, h=0.95)
                seg = []
            else:
                seg.append((p[0], p[1]))
        if len(seg) > 1:
            _rail_run(mb, seg, z, 1, post=0.08, h=0.95)


def build_buildings(tr, tmats):
    mats = [tmats["deck"], tmats["timber"],
            C.simple_material("Villa_Wall_Cladding", (0.30, 0.19, 0.10), 0.7),
            C.simple_material("Villa_Thatch", (0.36, 0.28, 0.14), 0.92),
            C.simple_material("Villa_Glass", (0.015, 0.03, 0.04), 0.06),
            C.simple_material("Villa_Door", (0.05, 0.03, 0.02), 0.5)]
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
