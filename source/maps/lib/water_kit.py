"""Static sea surface for the game export: one flat mesh at z = 0, two flat materials.

The lagoon material is semi-transparent so the seabed, corals and fish stay visible; the
open-ocean material is opaque.  Godot replaces both with `water.gdshader` by material name
(`MapMaterials.WATER`), so the names `Water_Lagoon` / `Water_Ocean` and the object name
`Water_Surface` are the map <-> Godot contract.

Only the layout is map-specific:
  - `fine_x` / `fine_y`: the (lo, hi) band that gets fine cells, i.e. the reef crest area
    where the lagoon / ocean material split must not stair-step;
  - `extent`: half-size of the whole plane;
  - `split(X, Y)`: signed distance in metres, face mean < 0 -> lagoon, > 0 -> open ocean
    (atoll passes `layout.ring_dist`).
"""
import numpy as np

import blender_kit as C
import math_kit
import palette as P


def build_water(fine_x, fine_y, extent, split, fine=14.0, growth=1.15):
    """Build `Water_Surface` (flat grid + per-face material split) and return (object, stats)."""
    xs = math_kit.grid_axis([tuple(fine_x)], lo=-extent, hi=extent, fine=fine, growth=growth)
    ys = math_kit.grid_axis([tuple(fine_y)], lo=-extent, hi=extent, fine=fine, growth=growth)
    X, Y = np.meshgrid(xs, ys)
    Z = np.zeros_like(X)
    r = split(X, Y)
    f = 0.25 * (r[:-1, :-1] + r[1:, :-1] + r[:-1, 1:] + r[1:, 1:])
    mi = np.where(f < 0.0, 0, 1).astype(np.int32)
    mats = [P.material("Water_Lagoon"), P.material("Water_Ocean")]
    ob = C.grid_mesh("Water_Surface", X, Y, Z, "Water", mats=mats)
    ob.data.polygons.foreach_set("material_index", mi.ravel())
    ob.data.update()
    return ob, dict(nx=len(xs), ny=len(ys), quads=(len(xs) - 1) * (len(ys) - 1),
                    lagoon_faces=int((mi == 0).sum()), ocean_faces=int((mi == 1).sum()))
