"""Visible street-circuit barriers along the street-level part of the tokyo route.

The swept profile lives in `source/maps/lib/track_kit.py` (`build_race_barriers`); this
module binds it to the tokyo palette and layout:

  - swept along every street-level sample (`~tr.elev`; the elevated / ramp samples carry
    the concrete expressway parapet instead; `bar_off` tucks in to 6.2 m there so the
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

import layout as L  # noqa: E402

# cross-section relative to the barrier line (left side; mirrored for the right side)
PROF_LAT = K.BARRIER_PROF_LAT
PROF_DZ = K.BARRIER_PROF_DZ
N_COLS = len(PROF_LAT) - 1
COL_MAT = K.BARRIER_COL_MAT
STRIPE_COLS = K.BARRIER_STRIPE_COLS


def build_race_barriers(tr):
    mats = [P.material("City_Parapet"), P.material("City_Barrier_White"),
            P.material("City_Barrier_Red"), P.material("City_Steel")]
    return K.build_race_barriers(tr, mats, mask=~tr.elev, name="City_RaceBarrier",
                                 coll="Barriers", scale=L.SCALE)
