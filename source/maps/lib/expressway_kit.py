"""Elevated expressway structure kit (deck / parapets / piers / lane markings / gantry
pedestals) swept along the route samples where `tr.elev` is true.

Extracted from source/maps/tokyo/scripts/expressway.py.  A city map supplies the layout
numbers (`scale`, `terrain` and, for a route whose elevated part is not `tr.elev`, custom
`elev_mask`) — the geometry, cross-sections and material names are shared:

  - `<deck>`    : deck slab 13.9 m wide (fascias + underside + top ledges)      City_Bridge
  - `<parapet>` : low concrete parapets on both deck edges (lat +-6.35..6.85,
                  0.85 m high)                                                  City_Parapet
  - `<piers>`   : a hammerhead pier every ~36 m (centre column + cap beam)
                  standing on the street / block below                           City_Pier
  - `<markings>`: painted lane markings (solid double centre line + dashed lane
                  separators at +-3.0 m) on the elevated deck                  Track_Paint
  - `<gantry>`  : concrete pedestals under the checkpoint gantry legs that stand on
                  elevated / ramp samples (the gantry kit only drops its truss legs
                  0.6 m below the road plane)                                   City_Pier

All of it lives in the `Track` collection (the parapets are structure, not a guardrail).
"""
import numpy as np

import blender_kit as C
import palette as P
import track_kit as K
from math_kit import runs

DECK_HALF = 6.95
DECK_DEPTH = 1.80
PARAPET_LAT = (6.35, 6.85)
PARAPET_H = 0.85
PIER_STEP_M = 36.0

DEFAULT_MATS = dict(bridge="City_Bridge", parapet="City_Parapet", pier="City_Pier",
                    paint="Track_Paint")
DEFAULT_NAMES = dict(deck="City_Expressway_Deck", parapet="City_Expressway_Parapet",
                     piers="City_Expressway_Piers", markings="City_Expressway_Markings",
                     gantry_piers="City_Gantry_Piers")


def _ground(terrain, x, y):
    """Ground height below (x, y): the map's `terrain(xs, ys)` callback, or 0.0."""
    if terrain is None:
        return 0.0
    return float(terrain(np.array([x]), np.array([y]))[0])


def _deck(tr, elev, name, mat):
    rib = K.Rib()
    for run in runs(elev, closed=True):
        if len(run) < 2:
            continue
        # fascia + underside + ledges in one swept profile (slab bottom z -1.80)
        lat = np.array([-DECK_HALF, -DECK_HALF, -6.0, 6.0, DECK_HALF, DECK_HALF])
        dz = np.array([-0.02, -DECK_DEPTH, -DECK_DEPTH, -DECK_DEPTH, -DECK_DEPTH, -0.02])
        rib.add(K.ribbon(tr, run, lat, dz), 0)
        # top ledge strips between the road edge (+-6.0) and the deck edge (+-6.95)
        for l0, l1 in ((-DECK_HALF, -6.0), (6.0, DECK_HALF)):
            rib.add(K.ribbon(tr, run, np.array([l0, l1]), np.array([-0.02, -0.02])), 0)
    return rib.build(name, "Track", [P.material(mat)], sharp_angle=35)


def _parapets(tr, elev, name, mat, lat=PARAPET_LAT, h=PARAPET_H):
    rib = K.Rib()
    lat = np.array([lat[0], lat[0], lat[1], lat[1]])
    dz = np.array([-0.4, h, h, -0.4])
    for side in (1, -1):
        lat2, dz2 = K.mirror(lat, dz, side)
        for run in runs(elev, closed=True):
            if len(run) < 2:
                continue
            rib.add(K.ribbon(tr, run, lat2, dz2), 0)
    return rib.build(name, "Track", [P.material(mat)], sharp_angle=35)


def _pier_elevations(tr, elev, dsf, step_m=PIER_STEP_M):
    """Sample index of every pier along the elevated run (starting once the deck is high)."""
    step = max(1, int(round(step_m / dsf)))
    m = elev
    idx = np.flatnonzero(m)
    if len(idx) == 0:
        return []
    out = []
    for i in range(int(idx[0]) + step // 2, int(idx[-1]), step):
        if tr.z[i] > 2.2:
            out.append(i)
    return out


def _piers(tr, elev, name, mat, terrain, dsf, step_m=PIER_STEP_M):
    mb = C.MB()
    n = 0
    for i in _pier_elevations(tr, elev, dsf, step_m):
        M = K.matrix_at(tr, i, 0.0, 0.0)
        p = K.pts(tr, np.array([float(i)]), 0.0, 0.0)[0]
        ground = _ground(terrain, p[0], p[1])
        road_z = float(p[2])
        col_top = -2.70                     # top of the column = underside of the cap beam
        col_bot = ground - road_z - 0.60    # sunk 0.6 m into the ground
        col_h = col_top - col_bot
        mb.box((0.0, 0.0, col_top - col_h * 0.5), (2.4, 3.0, col_h), mat=0, matrix=M)
        mb.box((0.0, 0.0, -2.25), (1.9, 10.4, 0.90), mat=0, matrix=M)   # cap beam (-2.70..-1.80)
        # flared head under the cap beam
        mb.box((0.0, 0.0, -2.85), (2.2, 4.2, 0.30), mat=0, matrix=M)
        n += 1
    return mb.build(name, "Track", [P.material(mat)]), n


def _markings(tr, elev, name, paint):
    """Lane markings on the elevated deck (solid double centre + dashed separators)."""
    uq = K.UVQ()
    for run in runs(elev, closed=True):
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
    return uq.build(name, "Track", [P.material(paint)])


def _gantry_piers(tr, name, mat, terrain, checkpoints=None):
    """Concrete pedestals under the legs of gantries that stand on the elevated route."""
    mb = C.MB()
    n = 0
    if checkpoints is None:
        checkpoints = K.checkpoint_positions(tr)
    gates = [float(tr.i_start)] + [float(f) for f in checkpoints]
    for gf in gates:
        fi = int(round(gf)) % tr.n
        if tr.z[fi] < 0.6:
            continue
        half = float(tr.bar_off[fi]) + 0.9
        M = K.matrix_at(tr, fi, 0.0, 0.0)
        p = K.pts(tr, np.array([float(fi)]), 0.0, 0.0)[0]
        ground = _ground(terrain, p[0], p[1]) - float(p[2])
        top = -0.60
        bot = ground - 0.50
        h = top - bot
        for sgn in (1.0, -1.0):
            mb.box((0.0, sgn * half, top - h * 0.5), (1.30, 1.30, h), mat=0, matrix=M)
            mb.box((0.0, sgn * half, bot + 0.10), (1.90, 1.90, 0.35), mat=0, matrix=M)
        n += 1
    ob = mb.build(name, "Track", [P.material(mat)])
    return ob, n


def build_expressway(tr, scale=1.0, terrain=None, elev_mask=None, mats=None, names=None,
                     checkpoints=None):
    """Sweep the elevated expressway along `tr.elev` (or `elev_mask`).

    `scale`: layout SCALE (metres per route sample step); `terrain(x, y)`: ground height
    callback for the pier footings (default 0.0); `mats` / `names`: override the default
    `City_*` material names and object names.  Returns
    dict(deck, parapet, piers, markings, gantry_piers, info)."""
    elev = tr.elev if elev_mask is None else np.asarray(elev_mask, dtype=bool)
    mats = dict(DEFAULT_MATS, **(mats or {}))
    names = dict(DEFAULT_NAMES, **(names or {}))
    dsf = tr.ds * scale
    deck = _deck(tr, elev, names["deck"], mats["bridge"])
    parapet = _parapets(tr, elev, names["parapet"], mats["parapet"])
    piers, n_piers = _piers(tr, elev, names["piers"], mats["pier"], terrain, dsf)
    markings = _markings(tr, elev, names["markings"], mats["paint"])
    gantry_piers, n_gantry = _gantry_piers(tr, names["gantry_piers"], mats["pier"], terrain,
                                           checkpoints=checkpoints)
    info = dict(
        elevated_m=float(elev.sum() * dsf),
        deck_half=DECK_HALF, deck_depth=DECK_DEPTH,
        parapet_height=PARAPET_H, parapet_lat=list(PARAPET_LAT),
        piers=n_piers, gantry_piers=n_gantry,
        deck_z_max=float(tr.z.max()),
    )
    return dict(deck=deck, parapet=parapet, piers=piers, markings=markings,
                gantry_piers=gantry_piers, info=info)
