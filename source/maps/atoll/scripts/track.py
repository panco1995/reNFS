"""Map-local shim for the shared track furniture (`source/maps/lib/track_kit.py`).

The atoll layout module on sys.path supplies SCALE / ROAD_HALF / KERB_W / PIT_SIDE and the
Track object the kit consumes.  New maps can import track_kit directly.
"""
import os
import sys

_HERE = os.path.dirname(os.path.abspath(__file__))
_LIB = os.path.abspath(os.path.join(_HERE, "..", "..", "lib"))
if _LIB not in sys.path:
    sys.path.insert(0, _LIB)

from track_kit import *  # noqa: E402,F401,F403
import track_kit as _kit  # noqa: E402

CHECKPOINT_COUNT = _kit.CHECKPOINT_COUNT
S = _kit.S
ROAD_HALF = _kit.ROAD_HALF
KERB_W = _kit.KERB_W
