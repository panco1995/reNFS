"""Static sea surface for the game export: one flat mesh, two flat materials.

The lagoon material is semi-transparent so the seabed, corals and fish stay visible; the
open-ocean material is opaque.  Replace both with a water shader in Godot if you like -
the mesh is a plain grid at z = 0 with no modifiers.
"""
import numpy as np

import common as C
import layout as L


def _blend(mat):
    for attr, val in (("blend_method", "BLEND"), ("surface_render_method", "BLENDED")):
        try:
            setattr(mat, attr, val)
        except Exception:
            pass
    return mat


def build_water():
    # fine cells out past the reef crest so the lagoon / ocean material split is not stair-stepped
    xs = L.grid_axis([(-960.0, 960.0)], lo=-4000.0, hi=4000.0, fine=14.0, growth=1.15)
    ys = L.grid_axis([(-640.0, 640.0)], lo=-4000.0, hi=4000.0, fine=14.0, growth=1.15)
    X, Y = np.meshgrid(xs, ys)
    Z = np.zeros_like(X)
    r = L.ring_dist(X, Y)                       # + seaward of the reef crest
    f = 0.25 * (r[:-1, :-1] + r[1:, :-1] + r[:-1, 1:] + r[1:, 1:])
    mi = np.where(f < 0.0, 0, 1).astype(np.int32)
    mats = [_blend(C.simple_material("Water_Lagoon", (0.10, 0.60, 0.66), 0.08, alpha=0.55)),
            C.simple_material("Water_Ocean", (0.02, 0.13, 0.30), 0.16)]
    ob = C.grid_mesh("Water_Surface", X, Y, Z, "Water", mats=mats)
    ob.data.polygons.foreach_set("material_index", mi.ravel())
    ob.data.update()
    return ob, dict(nx=len(xs), ny=len(ys), quads=(len(xs) - 1) * (len(ys) - 1),
                    lagoon_faces=int((mi == 0).sum()), ocean_faces=int((mi == 1).sum()))
