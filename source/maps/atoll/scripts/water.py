"""Static sea surface for the atoll map export (thin adapter over `lib/water_kit.py`).

atoll-specific inputs only: the fine band around the reef crest, the plane half-size and
`layout.ring_dist` (negative inside the lagoon / positive seaward of the crest).
"""
import os
import sys

_LIB = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "lib"))
if _LIB not in sys.path:
    sys.path.insert(0, _LIB)

from water_kit import build_water as _build_water  # noqa: E402

import layout as L  # noqa: E402

FINE_X = (-960.0, 960.0)   # fine cells across the reef crest (lagoon / ocean split)
FINE_Y = (-640.0, 640.0)
EXTENT = 4000.0            # plane spans -4000..4000 m in both axes


def build_water():
    return _build_water(FINE_X, FINE_Y, EXTENT, L.ring_dist)
