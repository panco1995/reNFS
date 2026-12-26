"""Cliff sea surface: ONE flat `Water_Surface` plane at z = 0, `Water_Ocean` only.

The whole seaward half of the map is open ocean (no lagoon, no reef), so the shared
builder is called with a single-entry `materials` list (`Water_Ocean`).  A dense patch
near the headland carries the vertex-wave weight (attr `Wave`) so Godot's water shader
displaces detail waves along the coast; the weight is attenuated in the shallows and
zeroed on the dry side of the coastline, so waves never slap through the cliff base.

Map-specific parameters only:
  - fine band  : the coastline strip x +-640 m, y -700..-400 m (14 m cells)
  - detail rect: the water immediately below the road (7 m cells, +-10 m wave fade)
  - weight     : smoothstep on the water depth from layout.terrain_base
"""
import os
import sys

import numpy as np

_LIB = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "lib"))
if _LIB not in sys.path:
    sys.path.insert(0, _LIB)

import palette as P  # noqa: E402
import water_kit  # noqa: E402
from math_kit import smoothstep  # noqa: E402

import layout as L  # noqa: E402

FINE_X = (-640.0, 640.0)
FINE_Y = (-720.0, -380.0)
EXTENT = 3200.0
FINE_STEP = 16.0
GROWTH = 1.14
# (x0, x1, y0, y1, cell) dense patches: the sea right under the cliff road
DETAIL = [(-620.0, 620.0, -700.0, -400.0, 7.0)]


def _split(X, Y):
    """Single-material sea: the split callback is unused (any value works)."""
    return np.zeros_like(X)


def _weight(X, Y):
    """Wave amplitude weight in 0..1: full in deep water, 0 in the shallows / on land."""
    depth = -L.terrain_base(X, Y)
    return smoothstep(0.0, 18.0, depth)


def build_water():
    ob, st = water_kit.build_water(
        FINE_X, FINE_Y, EXTENT, _split, fine=FINE_STEP, growth=GROWTH,
        detail=DETAIL, weight=_weight, attr="Wave",
        materials=[P.material("Water_Ocean")])
    st["ocean_only"] = True
    return ob, st
