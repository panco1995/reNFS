"""Cliff coastal terrain mesh with flat, exportable materials (grass / rock / dry grass).

The visual mesh is a tensor grid: 3 m spacing round the route, growing geometrically out
to +-2.8 km so the headland, the mountains behind it and the sea floor continue to the
horizon.  It carries the vertex colour `masks` (R = bare rock, G = coastal meadow,
B = dry golden grass, A = 1) that Godot's `terrain_alpine.gdshader` blends the three
layers with (the cliff map feeds the third slot `snow_*` with `Terrain_DryGrass`).

The land is a terraced sea cliff south of the coast line `v = 0` (see layout.profile_e):
the road corridor is graded flat, the seaward side drops to the sea floor (z < 0, hidden
by the water plane at z = 0).  There are no tunnels, so the mesh is the full grid.

Also emits COL_Terrain: a coarser collision sheet of the same graded height field so the
car has ground outside the road corridor (6 m step: the cliff walls are far too steep for
atoll's 14 m sand sheet).
"""
import os
import sys

import numpy as np

_LIB = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "lib"))
if _LIB not in sys.path:
    sys.path.insert(0, _LIB)

import blender_kit as C  # noqa: E402
import palette as P  # noqa: E402
from math_kit import face_mean, thin_axis  # noqa: E402

import layout as L  # noqa: E402

## Grid: fine band over the headland (route spans x -552..548 m, y -597..-205 m),
## coarse out to +-2.8 km (the sea to the south, the ridge to the north).
FINE_X = 640.0
FINE_Y = (-800.0, -120.0)
EXTENT = 2800.0
FINE_STEP = 3.0
GROWTH = 1.07
COL_STEP = 6.0


def build_terrain():
    tr = L.track()
    xs = L.grid_axis([(-FINE_X, FINE_X)], lo=-EXTENT, hi=EXTENT, fine=FINE_STEP, growth=GROWTH)
    ys = L.grid_axis([FINE_Y], lo=-EXTENT, hi=EXTENT, fine=FINE_STEP, growth=GROWTH)
    X, Y = np.meshgrid(xs, ys)
    info = L.terrain_info(X, Y)
    Z = info["h"]
    veg, rock, dry = L.terrain_masks(X, Y, Z)

    masks = np.zeros(X.shape + (4,), dtype=np.float32)
    masks[..., 0] = rock
    masks[..., 1] = veg
    masks[..., 2] = dry
    masks[..., 3] = 1.0

    keep = np.ones((Z.shape[0] - 1, Z.shape[1] - 1), dtype=bool)
    f_dry = face_mean(dry)
    f_rock = face_mean(rock)
    mi = np.where(f_dry > 0.5, 2, np.where(f_rock > 0.5, 1, 0)).astype(np.int32)[keep]
    mats = [P.material("Terrain_Grass"), P.material("Terrain_Rock"), P.material("Terrain_DryGrass")]
    ob, used = C.grid_faces_mesh(X, Y, Z, keep, mi, {"masks": masks}, mats,
                                 "Terrain_Coast_Range", "Props")

    # --- the collision sheet
    ix = thin_axis(xs, COL_STEP)
    iy = thin_axis(ys, COL_STEP)
    CX, CY, CZ = X[np.ix_(iy, ix)], Y[np.ix_(iy, ix)], Z[np.ix_(iy, ix)]
    col, col_quads = C.grid_collision_sheet("COL_Terrain", CX, CY, CZ)

    return ob, dict(nx=len(xs), ny=len(ys), quads=int(keep.sum()),
                    grass=int((mi == 0).sum()), rock=int((mi == 1).sum()), dry=int((mi == 2).sum()),
                    z_min=round(float(Z.ravel()[used].min()), 2), z_max=round(float(Z.ravel()[used].max()), 2),
                    collision_quads=col_quads)
