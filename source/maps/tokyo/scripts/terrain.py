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

import layout as L  # noqa: E402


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
    f_road = _face_mean(road)
    f_pave = _face_mean(pave)
    f_park = _face_mean(park)
    mi = np.where(f_park > 0.5, 2, np.where(f_road > 0.5, 0, 1)).astype(np.int32)[keep]

    jj, ii = np.nonzero(keep)
    a = (jj * nx + ii).astype(np.int64)
    faces = np.stack([a, a + 1, a + nx + 1, a + nx], axis=1)
    used = np.unique(faces.ravel())
    remap = np.full(nx * ny, -1, dtype=np.int64)
    remap[used] = np.arange(len(used), dtype=np.int64)
    V = np.stack([X.ravel()[used], Y.ravel()[used], Z.ravel()[used]], axis=1)
    F = remap[faces]
    at = {k: v.reshape(-1, 4)[used] for k, v in {"masks": masks}.items()}
    mats = [P.material("Terrain_City_Road"), P.material("Terrain_City_Pave"),
            P.material("Terrain_City_Park")]
    ob = C.make_mesh("Terrain_City_Ground", V, F, "Props", mats=mats, face_mat=mi,
                     attrs=at, smooth=True)

    # --- the collision sheet (coarse: the ground is flat)
    ix = _pick(xs, L.COL_STEP)
    iy = _pick(ys, L.COL_STEP)
    CX, CY, CZ = X[np.ix_(iy, ix)], Y[np.ix_(iy, ix)], Z[np.ix_(iy, ix)]
    cny, cnx = CZ.shape
    jj2, ii2 = np.meshgrid(np.arange(cny - 1), np.arange(cnx - 1), indexing="ij")
    a0 = (jj2 * cnx + ii2).ravel()
    cfaces = np.stack([a0, a0 + 1, a0 + cnx + 1, a0 + cnx], axis=1)
    cv = np.stack([CX.ravel(), CY.ravel(), CZ.ravel()], axis=1)
    cused = np.unique(cfaces.ravel())
    cremap = np.full(len(cv), -1, dtype=np.int64)
    cremap[cused] = np.arange(len(cused), dtype=np.int64)
    col = C.make_mesh("COL_Terrain", cv[cused], cremap[cfaces], "Props", smooth=False)
    col.hide_render = True
    col.display_type = "WIRE"
    col["collision"] = True

    return ob, dict(
        nx=len(xs), ny=len(ys), quads=int(keep.sum()),
        road=int((mi == 0).sum()), pave=int((mi == 1).sum()), park=int((mi == 2).sum()),
        z_min=round(float(Z.ravel()[used].min()), 2),
        z_max=round(float(Z.ravel()[used].max()), 2),
        collision_quads=int(len(a0)),
    )
