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

import layout as L  # noqa: E402

## Grid: fine band over the headland (route spans x -552..548 m, y -597..-205 m),
## coarse out to +-2.8 km (the sea to the south, the ridge to the north).
FINE_X = 640.0
FINE_Y = (-800.0, -120.0)
EXTENT = 2800.0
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


def _face_mean(a):
    return 0.25 * (a[:-1, :-1] + a[1:, :-1] + a[:-1, 1:] + a[1:, 1:])


def _grid_faces(X, Y, Z, keep, mat_per_face, attrs, mats, name, coll_name, smooth=True):
    """Quad mesh of the tensor grid keeping only the cells where `keep` is True.

    Unused vertices are dropped so the mesh stays compact.
    """
    ny, nx = Z.shape
    jj, ii = np.nonzero(keep)
    a = (jj * nx + ii).astype(np.int64)
    faces = np.stack([a, a + 1, a + nx + 1, a + nx], axis=1)
    used = np.unique(faces.ravel())
    remap = np.full(nx * ny, -1, dtype=np.int64)
    remap[used] = np.arange(len(used), dtype=np.int64)
    V = np.stack([X.ravel()[used], Y.ravel()[used], Z.ravel()[used]], axis=1)
    F = remap[faces]
    at = None
    if attrs is not None:
        at = {k: v.reshape(-1, v.shape[-1])[used] for k, v in attrs.items()}
    return C.make_mesh(name, V, F, coll_name, mats=mats, face_mat=mat_per_face,
                       attrs=at, smooth=smooth), used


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
    f_dry = _face_mean(dry)
    f_rock = _face_mean(rock)
    mi = np.where(f_dry > 0.5, 2, np.where(f_rock > 0.5, 1, 0)).astype(np.int32)[keep]
    mats = [P.material("Terrain_Grass"), P.material("Terrain_Rock"), P.material("Terrain_DryGrass")]
    ob, used = _grid_faces(X, Y, Z, keep, mi, {"masks": masks}, mats,
                           "Terrain_Coast_Range", "Props")

    # --- the collision sheet
    ix = _pick(xs, COL_STEP)
    iy = _pick(ys, COL_STEP)
    CX, CY, CZ = X[np.ix_(iy, ix)], Y[np.ix_(iy, ix)], Z[np.ix_(iy, ix)]
    cny, cnx = CZ.shape
    jj, ii = np.meshgrid(np.arange(cny - 1), np.arange(cnx - 1), indexing="ij")
    a0 = (jj * cnx + ii).ravel()
    faces = np.stack([a0, a0 + 1, a0 + cnx + 1, a0 + cnx], axis=1)
    cv = np.stack([CX.ravel(), CY.ravel(), CZ.ravel()], axis=1)
    cused = np.unique(faces.ravel())
    cremap = np.full(len(cv), -1, dtype=np.int64)
    cremap[cused] = np.arange(len(cused), dtype=np.int64)
    col = C.make_mesh("COL_Terrain", cv[cused], cremap[faces], "Props", smooth=False)
    col.hide_render = True
    col.display_type = "WIRE"
    col["collision"] = True

    return ob, dict(nx=len(xs), ny=len(ys), quads=int(keep.sum()),
                    grass=int((mi == 0).sum()), rock=int((mi == 1).sum()), dry=int((mi == 2).sum()),
                    z_min=round(float(Z.ravel()[used].min()), 2), z_max=round(float(Z.ravel()[used].max()), 2),
                    collision_quads=int(len(a0)))
