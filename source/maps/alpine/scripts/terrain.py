"""Alpine mountain terrain mesh with flat, exportable materials (grass / rock / snow).

The visual mesh is a tensor grid: 3 m spacing round the track, growing geometrically out
to +-2.6 km so the mountain ranges continue to the horizon.  It carries the vertex colour
`masks` (R = bare rock, G = alpine meadow, B = snow, A = 1) that Godot's
`terrain_alpine.gdshader` blends the three layers with.

Two rock tunnels run under the ridges (see layout.TUNNELS): inside the spans the height
field is the rock roof over the road; only the cells at the mouths that are still below
the crown are removed from the mesh (a hole ~7 m long, 24 m wide covered by the tunnel
portal frame) so the road can enter.

Also emits COL_Terrain: a coarser collision sheet of the same graded height field so the
car has ground outside the road corridor.  Mountainsides are steep, so the collision step
is finer than atoll's 14 m sand sheet (6 m here).  The collision quads over the tunnel
corridors are removed so the sheet never blocks a tunnel mouth or the lane inside it.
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


def _face_mean(a):
    return 0.25 * (a[:-1, :-1] + a[1:, :-1] + a[:-1, 1:] + a[1:, 1:])


def _grid_faces(X, Y, Z, keep, mat_per_face, attrs, mats, name, coll_name, smooth=True):
    """Quad mesh of the tensor grid keeping only the cells where `keep` is True.

    Unused vertices are dropped so the hole is a real hole (the mesh stays compact).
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

    # slot cut through the ridge over each tunnel corridor (tunnel.py caps it with rock)
    cut = L.tunnel_cut_cells(info["s"], info["lat"])
    keep = ~cut

    f_snow = _face_mean(snow)[keep]
    f_rock = _face_mean(rock)[keep]
    mi = np.where(f_snow > 0.5, 2, np.where(f_rock > 0.5, 1, 0)).astype(np.int32)
    mats = [P.material("Terrain_Grass"), P.material("Terrain_Rock"), P.material("Terrain_Snow")]
    ob, used = _grid_faces(X, Y, Z, keep, mi, {"masks": masks}, mats,
                           "Terrain_Alpine_Range", "Props")

    # --- the collision sheet
    ix = _pick(xs, COL_STEP)
    iy = _pick(ys, COL_STEP)
    CX, CY, CZ = X[np.ix_(iy, ix)], Y[np.ix_(iy, ix)], Z[np.ix_(iy, ix)]
    cny, cnx = CZ.shape
    # quads whose centre is inside a tunnel corridor are removed: the road trimesh
    # carries the car through the tunnel, the terrain sheet must not form a roof wall
    qx = 0.25 * (CX[:-1, :-1] + CX[1:, :-1] + CX[:-1, 1:] + CX[1:, 1:])
    qy = 0.25 * (CY[:-1, :-1] + CY[1:, :-1] + CY[:-1, 1:] + CY[1:, 1:])
    qd, qi, ql = tr.query(qx, qy)
    col_cut = L.tunnel_col_cut(tr.s[qi] * L.SCALE, ql)
    col_keep = ~col_cut
    jj, ii = np.meshgrid(np.arange(cny - 1), np.arange(cnx - 1), indexing="ij")
    a0 = (jj * cnx + ii).ravel()[col_keep.ravel()]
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
                    cut_faces=int(cut.sum()),
                    grass=int((mi == 0).sum()), rock=int((mi == 1).sum()), snow=int((mi == 2).sum()),
                    z_min=round(float(Z.ravel()[used].min()), 2), z_max=round(float(Z.ravel()[used].max()), 2),
                    collision_quads=int(col_keep.sum()))
