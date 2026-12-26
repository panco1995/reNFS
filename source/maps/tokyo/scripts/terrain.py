"""City ground mesh with flat, exportable materials (street asphalt / pavement / park).

The visual mesh is a tensor grid: 5 m spacing over the city (x +-640 m, y +-780 m),
growing geometrically out to +-2.2 km.  It carries the vertex colour `masks`
(R = street asphalt, G = pavement, B = park, A = 1) that Godot's terrain shader blends the
three layers with (reusing `terrain_alpine.gdshader`, slots grass = pavement / rock = street
asphalt / snow = park).

The terrain itself is flat (z = 0) except for a shallow dip under the street-level road
corridor so the road ribbon sits flush; the elevated expressway leaves the ground untouched.
Blocks, sidewalks and buildings are separate geometry (see city.py); the terrain shows
through in the 12 m street channels and outside the street grid.

Also emits COL_Terrain: a coarse collision sheet of the same height field so the car has
ground outside the road corridor.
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


def build_terrain():
    tr = L.track()
    x0, x1, y0, y1 = L.CITY_FINE
    xs = L.grid_axis([(x0, x1)], lo=-L.CITY_EXTENT, hi=L.CITY_EXTENT,
                     fine=L.CITY_FINE_STEP, growth=L.CITY_GROWTH)
    ys = L.grid_axis([(y0, y1)], lo=-L.CITY_EXTENT, hi=L.CITY_EXTENT,
                     fine=L.CITY_FINE_STEP, growth=L.CITY_GROWTH)
    X, Y = np.meshgrid(xs, ys)
    info = L.terrain_info(X, Y)
    Z = info["h"]
    pave, road, park = L.terrain_masks(X, Y, Z)

    masks = np.zeros(X.shape + (4,), dtype=np.float32)
    masks[..., 0] = road
    masks[..., 1] = pave
    masks[..., 2] = park
    masks[..., 3] = 1.0

    ny, nx = Z.shape
    keep = np.ones((ny - 1, nx - 1), dtype=bool)
    f_road = face_mean(road)
    f_pave = face_mean(pave)
    f_park = face_mean(park)
    mi = np.where(f_park > 0.5, 2, np.where(f_road > 0.5, 0, 1)).astype(np.int32)[keep]
    mats = [P.material("Terrain_City_Road"), P.material("Terrain_City_Pave"),
            P.material("Terrain_City_Park")]
    ob, used = C.grid_faces_mesh(X, Y, Z, keep, mi, {"masks": masks}, mats,
                                 "Terrain_City_Ground", "Props")

    # --- the collision sheet (coarse: the ground is flat)
    ix = thin_axis(xs, L.COL_STEP)
    iy = thin_axis(ys, L.COL_STEP)
    CX, CY, CZ = X[np.ix_(iy, ix)], Y[np.ix_(iy, ix)], Z[np.ix_(iy, ix)]
    col, col_quads = C.grid_collision_sheet("COL_Terrain", CX, CY, CZ)

    return ob, dict(
        nx=len(xs), ny=len(ys), quads=int(keep.sum()),
        road=int((mi == 0).sum()), pave=int((mi == 1).sum()), park=int((mi == 2).sum()),
        z_min=round(float(Z.ravel()[used].min()), 2),
        z_max=round(float(Z.ravel()[used].max()), 2),
        collision_quads=col_quads,
    )
