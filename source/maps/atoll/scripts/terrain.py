"""Island + seabed terrain mesh with flat, exportable materials (sand / soil / reef rock).

Also emits COL_Terrain: a coarse collision sheet of the same height field so the car has
ground to rest on outside the road corridor (the sand buffer beyond the barriers).  It is
built from the *graded* terrain, so it matches the visible sand and never shoulders up
through the asphalt.
"""
import numpy as np

import common as C
import layout as L

## Spacing (m) of the collision grid.  The visual mesh is 2.8 m near the track; the collision
## sheet only has to carry the car on smooth sand, so 14 m (≈23k quads) is plenty.
COL_STEP = 14.0


def _pick(axis, step):
    """Indices of `axis` spaced roughly `step` apart (first and last always kept)."""
    out = [0]
    for i in range(1, len(axis) - 1):
        if abs(axis[i] - axis[out[-1]]) >= step:
            out.append(i)
    out.append(len(axis) - 1)
    return np.array(out, dtype=np.int32)


def build_terrain():
    S = L.SCALE
    tr = L.track()
    xs = L.grid_axis([(-900.0 * S, 900.0 * S)], lo=-2100.0, hi=2100.0, fine=2.8, growth=1.07)
    ys = L.grid_axis([(-420.0 * S, 420.0 * S)], lo=-1500.0, hi=1500.0, fine=2.8, growth=1.07)
    X, Y = np.meshgrid(xs, ys)
    info = L.terrain_info(X, Y)
    Z = info["h"]
    # keep a sandy verge along the road instead of soil right up to the asphalt
    dist, idx, lat = tr.query(X, Y)
    clear = np.where(lat > 0, tr.clear_l[idx], tr.clear_r[idx])
    verge = 1.0 - L.smoothstep(clear + 5.0, clear + 16.0, dist)
    veg = info["veg"] * (1.0 - verge)
    masks = np.zeros(X.shape + (4,), dtype=np.float32)
    masks[..., 0] = info["reef"]
    masks[..., 1] = veg
    masks[..., 3] = 1.0

    def face_mean(a):
        return 0.25 * (a[:-1, :-1] + a[1:, :-1] + a[:-1, 1:] + a[1:, 1:])

    f_reef = face_mean(info["reef"])
    f_veg = face_mean(veg)
    mi = np.where(f_reef > 0.45, 2, np.where(f_veg > 0.5, 1, 0)).astype(np.int32)
    mats = [C.simple_material("Terrain_Sand", (0.74, 0.68, 0.54), 0.92),
            C.simple_material("Terrain_Soil", (0.20, 0.17, 0.10), 0.95),
            C.simple_material("Terrain_ReefRock", (0.16, 0.14, 0.11), 0.9)]
    ob = C.grid_mesh("Terrain_Island_Seabed", X, Y, Z, "Props", mats=mats, attrs={"masks": masks})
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
                    sand=int((mi == 0).sum()), soil=int((mi == 1).sum()), reef=int((mi == 2).sum()),
                    collision_quads=(len(ix) - 1) * (len(iy) - 1))
