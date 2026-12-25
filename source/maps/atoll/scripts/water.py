"""Static sea surface for the atoll map export (thin adapter over `lib/water_kit.py`).

atoll-specific inputs only: the fine band around the reef crest, the plane half-size,
`layout.ring_dist` (negative inside the lagoon / positive seaward of the crest), and the
vertex-wave detail patch around the lagoon channel the causeway crosses (see `_detail`).
"""
import os
import sys

import numpy as np

_LIB = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "lib"))
if _LIB not in sys.path:
    sys.path.insert(0, _LIB)

from water_kit import build_water as _build_water  # noqa: E402
from math_kit import smoothstep  # noqa: E402

import layout as L  # noqa: E402

FINE_X = (-960.0, 960.0)   # fine cells across the reef crest (lagoon / ocean split)
FINE_Y = (-640.0, 640.0)
EXTENT = 4000.0            # plane spans -4000..4000 m in both axes

## 顶点波浪加密块：格边长（m）。最短的几何波 λ≈6 m → 每个波 2~3 个顶点。
WAVE_CELL = 2.5
## 加密块边缘留白（m）：水道包围盒外扩这么多，再交给 water_kit 的边界渐隐。
WAVE_MARGIN = 30.0
## 浅水衰减：水深 < LO 完全不位移、> HI 满幅（m）。水道底约 1.9 m，岸边自然过渡到 0。
WAVE_DEPTH_LO = 0.45
WAVE_DEPTH_HI = 1.6


def _detail():
    """Lagoon channel around the causeway straight: the only water the player drives along
    (bridge + boardwalk + overwater villas), so it is the only part that gets the dense grid."""
    cw = L.track().causeway
    ax, ay = cw["A"]
    bx, by = cw["B"]
    xs = np.arange(min(ax, bx) + 10.0, max(ax, bx) - 10.0, 5.0)
    ys = np.arange(min(ay, by) - 120.0, max(ay, by) + 120.0, 5.0)
    X, Y = np.meshgrid(xs, ys)
    h = L.terrain_info(X.ravel(), Y.ravel(), graded=False)["h"].reshape(X.shape)
    wet = h < -0.3
    if not wet.any():
        return None
    i0, i1 = np.where(wet.any(0))[0][[0, -1]]
    j0, j1 = np.where(wet.any(1))[0][[0, -1]]
    return [(float(xs[i0] - WAVE_MARGIN), float(xs[i1] + WAVE_MARGIN),
             float(ys[j0] - WAVE_MARGIN), float(ys[j1] + WAVE_MARGIN), WAVE_CELL)]


def _wave_weight(x, y):
    """Wave amplitude weight: 0 in shallow water (waves would poke through the beach),
    1 where the lagoon is deep enough (channel floor ≈ -1.9 m)."""
    h = L.terrain_info(x, y, graded=False)["h"]
    depth = np.maximum(-np.asarray(h, dtype=np.float64), 0.0)
    return smoothstep(WAVE_DEPTH_LO, WAVE_DEPTH_HI, depth)


def build_water():
    return _build_water(FINE_X, FINE_Y, EXTENT, L.ring_dist,
                        detail=_detail(), weight=_wave_weight)
