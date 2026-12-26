"""Elevated expressway structure above the city streets (tokyo layout binding).

The geometry lives in `source/maps/lib/expressway_kit.py`; this module only supplies the
tokyo layout numbers (`L.SCALE`, `L.terrain`) and keeps the module-level constants the
rest of the tokyo scripts may import.  `City_Expressway_Deck` / `_Parapet` / `_Piers` /
`_Markings` + `City_Gantry_Piers` all sit in the `Track` collection (the parapets are
structure, not a guardrail); the deck bottom sits at z ~ 9.2 m, the parapet top at
z ~ 11.85 m.
"""
import os
import sys

_LIB = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "lib"))
if _LIB not in sys.path:
    sys.path.insert(0, _LIB)

import expressway_kit as EX  # noqa: E402

import layout as L  # noqa: E402

DECK_HALF = EX.DECK_HALF
DECK_DEPTH = EX.DECK_DEPTH
PARAPET_LAT = EX.PARAPET_LAT
PARAPET_H = EX.PARAPET_H
PIER_STEP_M = EX.PIER_STEP_M


def build_expressway(tr):
    return EX.build_expressway(tr, scale=L.SCALE, terrain=L.terrain)
