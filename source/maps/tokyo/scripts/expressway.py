"""Elevated expressway structure above the city streets.

Follows the route samples where `tr.elev` is true (on-ramp, elevated deck, off-ramp):

  - `City_Expressway_Deck`    : deck slab 13.9 m wide (fascias + underside + top ledges)
  - `City_Expressway_Parapet` : low concrete parapets on both deck edges (lat +-6.35..6.85,
                                0.85 m high) — the city map has no W-beam guardrails
  - `City_Expressway_Piers`   : a hammerhead pier every ~36 m (centre column + cap beam)
                                standing on the street / block below
  - `City_Expressway_Markings`: painted lane markings (solid double centre line + dashed
                                lane separators at +-3.0 m) on the elevated deck
  - `City_Gantry_Piers`       : concrete pedestals under the checkpoint gantry legs that
                                stand on elevated / ramp samples (the gantry kit only
                                drops its truss legs 0.6 m below the road plane)

All of it lives in the `Track` collection (the parapets are structure, not a guardrail);
nothing is placed under the deck that would clip the road below (the deck bottom sits at
z ~ 9.2 m, the parapet top at z ~ 11.85 m).
"""
import math
import os
import sys

import numpy as np

_LIB = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "lib"))
if _LIB not in sys.path:
    sys.path.insert(0, _LIB)

from mathutils import Vector  # noqa: E402

import blender_kit as C  # noqa: E402
import palette as P  # noqa: E402
import track_kit as K  # noqa: E402
from math_kit import runs  # noqa: E402

import layout as L  # noqa: E402

DECK_HALF = 6.95
DECK_DEPTH = 1.80
PARAPET_LAT = (6.35, 6.85)
PARAPET_H = 0.85
PIER_STEP_M = 36.0


def _deck(tr):
    rib = K.Rib()
    for run in runs(tr.elev, closed=True):
        if len(run) < 2:
            continue
        # fascia + underside + ledges in one swept profile (slab bottom z -1.80)
        lat = np.array([-DECK_HALF, -DECK_HALF, -6.0, 6.0, DECK_HALF, DECK_HALF])
        dz = np.array([-0.02, -DECK_DEPTH, -DECK_DEPTH, -DECK_DEPTH, -DECK_DEPTH, -0.02])
        rib.add(K.ribbon(tr, run, lat, dz), 0)
        # top ledge strips between the road edge (+-6.0) and the deck edge (+-6.95)
        for l0, l1 in ((-DECK_HALF, -6.0), (6.0, DECK_HALF)):
            rib.add(K.ribbon(tr, run, np.array([l0, l1]), np.array([-0.02, -0.02])), 0)
    return rib.build("City_Expressway_Deck", "Track", [P.material("City_Bridge")], sharp_angle=35)


def _parapets(tr):
    rib = K.Rib()
    lat = np.array([PARAPET_LAT[0], PARAPET_LAT[0], PARAPET_LAT[1], PARAPET_LAT[1]])
    dz = np.array([-0.4, PARAPET_H, PARAPET_H, -0.4])
    for side in (1, -1):
        lat2, dz2 = K.mirror(lat, dz, side)
        for run in runs(tr.elev, closed=True):
            if len(run) < 2:
                continue
            rib.add(K.ribbon(tr, run, lat2, dz2), 0)
    return rib.build("City_Expressway_Parapet", "Track", [P.material("City_Parapet")], sharp_angle=35)


def _pier_elevations(tr):
    """Sample index of every pier along the elevated run (starting once the deck is high)."""
    dsf = tr.ds * L.SCALE
    step = max(1, int(round(PIER_STEP_M / dsf)))
    m = tr.elev
    idx = np.flatnonzero(m)
    if len(idx) == 0:
        return []
    out = []
    for i in range(int(idx[0]) + step // 2, int(idx[-1]), step):
        if tr.z[i] > 2.2:
            out.append(i)
    return out


def _piers(tr):
    mb = C.MB()
    n = 0
    for i in _pier_elevations(tr):
        M = K.matrix_at(tr, i, 0.0, 0.0)
        p = K.pts(tr, np.array([float(i)]), 0.0, 0.0)[0]
        ground = float(L.terrain(np.array([p[0]]), np.array([p[1]]))[0])
        road_z = float(p[2])
        col_top = -2.70                     # top of the column = underside of the cap beam
        col_bot = ground - road_z - 0.60    # sunk 0.6 m into the ground
        col_h = col_top - col_bot
        mb.box((0.0, 0.0, col_top - col_h * 0.5), (2.4, 3.0, col_h), mat=0, matrix=M)
        mb.box((0.0, 0.0, -2.25), (1.9, 10.4, 0.90), mat=0, matrix=M)   # cap beam (-2.70..-1.80)
        # flared head under the cap beam
        mb.box((0.0, 0.0, -2.85), (2.2, 4.2, 0.30), mat=0, matrix=M)
        n += 1
    return mb.build("City_Expressway_Piers", "Track", [P.material("City_Pier")]), n


def _markings(tr):
    """Lane markings on the elevated deck (solid double centre + dashed separators)."""
    uq = K.UVQ()
    paint = P.material("Track_Paint")
    for run in runs(tr.elev, closed=True):
        run = np.asarray(run, dtype=np.int64)
        if len(run) < 4:
            continue
        f = run.astype(np.float64)               # index order (handles a run wrapping the seam)
        # solid double centre line: two narrow strips at lat +-0.22
        for lat_c in (-0.22, 0.22):
            lat = np.array([lat_c - 0.09, lat_c + 0.09])
            P_, F_, _ = K.ribbon(tr, f, lat, np.array([0.012, 0.012]))
            for q in F_:
                uq.quad(P_[q[0]], P_[q[1]], P_[q[2]], P_[q[3]], mat=0)
        # dashed lane separators at +-3.0: 4 m dash (2 samples) every 12 m (6 samples)
        k = 2
        while k + 2 <= len(run) - 2:
            f2 = f[np.array([k, k + 2])]
            for lat_c in (-3.0, 3.0):
                p = K.pts(tr, f2, np.array([[lat_c - 0.08, lat_c + 0.08]]), 0.012)
                # p rows: start / end; columns: two lateral edges
                uq.quad(p[0, 0], p[1, 0], p[1, 1], p[0, 1], mat=0)
            k += 6
    return uq.build("City_Expressway_Markings", "Track", [paint])


def _gantry_piers(tr):
    """Concrete pedestals under the legs of gantries that stand on the elevated route."""
    mb = C.MB()
    n = 0
    gates = [float(tr.i_start)] + [float(f) for f in K.checkpoint_positions(tr)]
    for gf in gates:
        fi = int(round(gf)) % tr.n
        if tr.z[fi] < 0.6:
            continue
        half = float(tr.bar_off[fi]) + 0.9
        M = K.matrix_at(tr, fi, 0.0, 0.0)
        p = K.pts(tr, np.array([float(fi)]), 0.0, 0.0)[0]
        ground = float(L.terrain(np.array([p[0]]), np.array([p[1]]))[0]) - float(p[2])
        top = -0.60
        bot = ground - 0.50
        h = top - bot
        for sgn in (1.0, -1.0):
            mb.box((0.0, sgn * half, top - h * 0.5), (1.30, 1.30, h), mat=0, matrix=M)
            mb.box((0.0, sgn * half, bot + 0.10), (1.90, 1.90, 0.35), mat=0, matrix=M)
        n += 1
    ob = mb.build("City_Gantry_Piers", "Track", [P.material("City_Pier")])
    return ob, n


def build_expressway(tr):
    deck = _deck(tr)
    parapet = _parapets(tr)
    piers, n_piers = _piers(tr)
    markings = _markings(tr)
    gantry_piers, n_gantry = _gantry_piers(tr)
    dsf = tr.ds * L.SCALE
    info = dict(
        elevated_m=float(tr.elev.sum() * dsf),
        deck_half=DECK_HALF, deck_depth=DECK_DEPTH,
        parapet_height=PARAPET_H, parapet_lat=list(PARAPET_LAT),
        piers=n_piers, gantry_piers=n_gantry,
        deck_z_max=float(tr.z.max()),
    )
    return dict(deck=deck, parapet=parapet, piers=piers, markings=markings,
                gantry_piers=gantry_piers, info=info)
