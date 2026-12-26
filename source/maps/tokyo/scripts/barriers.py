"""Visible street-circuit barriers along the street-level part of the tokyo route.

The map used to carry only the invisible `COL_Barrier` strip (lat = `tr.bar_off`,
7.4 m + 0.6 m in the tight corners), so a player hugging the outside of a corner hit
an air wall over the open sidewalk.  `City_RaceBarrier` is the visible wall at exactly
that collision line:

  - swept along every street-level sample (the elevated / ramp samples carry the
    concrete expressway parapet instead; `bar_off` tucks in to 6.2 m there so the
    collision strip stays just inside the parapet face at 6.35 m)
  - cross-section: 1.4 m wide concrete plinth (bottom sunk 1.07 m below the sidewalk
    top, so it never floats on the banks or in the corner-cut notch) + 0.6 m high
    red / white striped barrier panel with a steel top cap
  - total height 1.04 m above the banked road plane; the striped panels alternate
    every 2 samples (4 m) so the boundary reads clearly in the headlights

Materials come from `palette.py`: `City_Parapet` (plinth), `City_Barrier_White` /
`City_Barrier_Red` (striped panel), `City_Steel` (top cap).
"""
import os
import sys

import numpy as np

_LIB = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "lib"))
if _LIB not in sys.path:
    sys.path.insert(0, _LIB)

import palette as P  # noqa: E402
import track_kit as K  # noqa: E402
from math_kit import runs  # noqa: E402

import layout as L  # noqa: E402

# cross-section relative to the barrier line (left side; mirrored for the right side)
PROF_LAT = np.array([-0.30, -0.30, -0.22, -0.10, -0.10, 0.10, 0.10, 0.22, 0.30, 0.30])
PROF_DZ = np.array([-0.65, 0.32, 0.42, 0.44, 1.04, 1.04, 0.44, 0.42, 0.32, -0.65])
N_COLS = len(PROF_LAT) - 1
# column -> palette material: 0 plinth / 1 white panel / 2 red panel / 3 steel cap
COL_MAT = np.array([0, 0, 0, 1, 3, 1, 0, 0, 0], dtype=np.int64)
STRIPE_COLS = (3, 5)


def build_race_barriers(tr):
    rib = K.Rib()
    mask = ~tr.elev
    n_runs = 0
    n_len = 0.0
    dsf = tr.ds * L.SCALE
    for side in (1, -1):
        for run in runs(mask, closed=True):
            if len(run) < 2:
                continue
            run = np.asarray(run, dtype=np.int64)
            closed = False                      # multi-run loop: never close across the gap
            nr = len(run) if closed else len(run) - 1
            mat = np.tile(COL_MAT, (nr, 1))
            stripe = ((np.arange(nr) // 2) % 2)
            for c in STRIPE_COLS:
                mat[:, c] = np.where(stripe == 0, 1, 2)
            base = tr.bar_off[run]
            lat = base[:, None] + PROF_LAT[None, :]
            dz = np.broadcast_to(PROF_DZ, lat.shape)
            lat2, dz2 = K.mirror(lat, dz, side)
            rib.add(K.ribbon(tr, run, lat2, dz2), mat.reshape(-1))
            n_runs += 1
            n_len += len(run) * dsf
    mats = [P.material("City_Parapet"), P.material("City_Barrier_White"),
            P.material("City_Barrier_Red"), P.material("City_Steel")]
    ob = rib.build("City_RaceBarrier", "Barriers", mats, sharp_angle=30)
    return ob, dict(runs=n_runs, length_m=round(float(n_len), 1), height_m=1.04,
                    plinth_w=0.60, top_dz_min=float(PROF_DZ.min()),
                    top_dz_max=float(PROF_DZ.max()))
