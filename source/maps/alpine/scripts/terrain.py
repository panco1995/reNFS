"""Alpine mountain terrain mesh with flat, exportable materials (grass / rock / snow).

The visual mesh is a tensor grid: 3 m spacing round the track, growing geometrically out
to +-2.6 km so the mountain ranges continue to the horizon.  It carries the vertex colour
`masks` (R = bare rock, G = alpine meadow, B = snow, A = 1) that Godot's
`terrain_alpine.gdshader` blends the three layers with.

Also emits COL_Terrain: a coarser collision sheet of the same graded height field so the
car has ground outside the road corridor.  Mountainsides are steep, so the collision step
is finer than atoll's 14 m sand sheet (6 m here).
"""
import os
import sys

import numpy as np

_LIB = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "lib"))
if _LIB not in sys.path:
    sys.path.insert(0, _LIB)

import blender_kit as C  # noqa: E402
import palette as P  # noqa: E402

import layout as L  # noqa: E402

## Grid: fine band round the circuit (track spans x +-517 m, y +-405 m), coarse to +-2.6 km.
FINE_X = 600.0
FINE_Y = 490.0
EXTENT_X = 2600.0
EXTENT_Y = 2500.0
FINE_STEP = 3.0
GROWTH = 1.07
COL_STEP = 6.0


def _pick(axis, step):
    """Indices of `axis` spaced roughly `step` apart (first and last always kept)."""
    out = [0]
    for i in range(1, len(axis) - 1):
        if abs(axis[i] - axis[out[-1]]) >= step:
            out.append(i)
    out.append(len(axis) - 1)
    return np.array(out, dtype=np.int32)


def build_terrain():
    tr = L.track()
    xs = L.grid_axis([(-FINE_X, FINE_X)], lo=-EXTENT_X, hi=EXTENT_X, fine=FINE_STEP, growth=GROWTH)
    ys = L.grid_axis([(-FINE_Y, FINE_Y)], lo=-EXTENT_Y, hi=EXTENT_Y, fine=FINE_STEP, growth=GROWTH)
    X, Y = np.meshgrid(xs, ys)
    info = L.terrain_info(X, Y)
    Z = info["h"]
    veg, rock, snow = L.terrain_masks(X, Y, Z)

    masks = np.zeros(X.shape + (4,), dtype=np.float32)
    masks[..., 0] = rock
    masks[..., 1] = veg
    masks[..., 2] = snow
    masks[..., 3] = 1.0

    def face_mean(a):
        return 0.25 * (a[:-1, :-1] + a[1:, :-1] + a[:-1, 1:] + a[1:, 1:])

    f_snow = face_mean(snow)
    f_rock = face_mean(rock)
    mi = np.where(f_snow > 0.5, 2, np.where(f_rock > 0.5, 1, 0)).astype(np.int32)
    mats = [P.material("Terrain_Grass"), P.material("Terrain_Rock"), P.material("Terrain_Snow")]
    ob = C.grid_mesh("Terrain_Alpine_Range", X, Y, Z, "Props", mats=mats, attrs={"masks": masks})
    ob.data.polygons.foreach_set("material_index", mi.ravel())
    ob.data.update()

    # --- the collision sheet
    ix = _pick(xs, COL_STEP)
    iy = _pick(ys, COL_STEP)
    CX, CY, CZ = X[np.ix_(iy, ix)], Y[np.ix_(iy, ix)], Z[np.ix_(iy, ix)]
    cny, cnx = CZ.shape
    jj, ii = np.meshgrid(np.arange(cny - 1), np.arange(cnx - 1), indexing="ij")
    a0 = (jj * cnx + ii).ravel()
    faces = np.stack([a0, a0 + 1, a0 + cnx + 1, a0 + cnx], axis=1)
    verts = np.stack([CX.ravel(), CY.ravel(), CZ.ravel()], axis=1)
    col = C.make_mesh("COL_Terrain", verts, faces, "Props", smooth=False)
    col.hide_render = True
    col.display_type = "WIRE"
    col["collision"] = True

    return ob, dict(nx=len(xs), ny=len(ys), quads=(len(xs) - 1) * (len(ys) - 1),
                    grass=int((mi == 0).sum()), rock=int((mi == 1).sum()), snow=int((mi == 2).sum()),
                    z_min=round(float(Z.min()), 2), z_max=round(float(Z.max()), 2),
                    collision_quads=(len(ix) - 1) * (len(iy) - 1))
