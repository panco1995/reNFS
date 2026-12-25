"""Map-local shim for the shared Blender helpers (`source/maps/lib/blender_kit.py`).

Kept so the atoll build scripts can keep `import common as C`; new maps should import
`blender_kit` directly (see source/maps/lib/README.md).
"""
import os
import sys

_HERE = os.path.dirname(os.path.abspath(__file__))
_LIB = os.path.abspath(os.path.join(_HERE, "..", "..", "lib"))
if _LIB not in sys.path:
    sys.path.insert(0, _LIB)

import blender_kit as _kit  # noqa: E402
from blender_kit import *  # noqa: E402,F401,F403


def reset_scene():
    """Atoll scene name (the shared helper takes the name as an argument)."""
    return _kit.reset_scene("AtollRaceMap")
