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

Vertex-wave detail patch (optional, for the Godot vertex displacement in water.gdshader):
  - `detail`: list of `(x0, x1, y0, y1, cell)` real-metre rectangles that get a finer grid
    (the coarse faces inside a rectangle are dropped and replaced by a `cell`-metre grid;
    the rectangle bounds snap to coarse grid lines);
  - `weight(X, Y)`: callback -> per-vertex wave amplitude weight in 0..1 (the map attenuates
    it in shallow water); stored in the R channel of a point colour attribute `attr`
    (default `Wave`).  The coarse plane keeps weight 0, and every dense patch fades its
    weight to 0 along its border so the two grids meet without cracks once displaced.

`materials`: override the two-material look ([lagoon, ocean] by default).  A single-entry
list means the whole plane is one material (the cliff map uses only `Water_Ocean`), and the
`split` callback is then ignored.
"""
import numpy as np

import blender_kit as C
import math_kit
import palette as P

## Dense patch border fade width, in cells: the wave displacement has to vanish where the
## fine grid meets the coarse plane (the two meshes share the border polyline only at rest).
FADE_CELLS = 5.0


def _axis_dense(a, b, cell):
    n = max(int(np.ceil((b - a) / cell - 1e-9)), 1)
    return np.linspace(a, b, n + 1)


def build_water(fine_x, fine_y, extent, split, fine=14.0, growth=1.15,
                detail=None, weight=None, attr="Wave", materials=None):
    """Build `Water_Surface` and return (object, stats)."""
    mats = list(materials) if materials is not None else [P.material("Water_Lagoon"), P.material("Water_Ocean")]
    single = len(mats) == 1
    xs = math_kit.grid_axis([tuple(fine_x)], lo=-extent, hi=extent, fine=fine, growth=growth)
    ys = math_kit.grid_axis([tuple(fine_y)], lo=-extent, hi=extent, fine=fine, growth=growth)
    X, Y = np.meshgrid(xs, ys)
    Z = np.zeros_like(X)
    r = split(X, Y)
    f = 0.25 * (r[:-1, :-1] + r[1:, :-1] + r[:-1, 1:] + r[1:, 1:])
    mi = (np.zeros_like(f, dtype=np.int32) if single
          else np.where(f < 0.0, 0, 1).astype(np.int32))
    ny, nx = Z.shape

    j, i = np.meshgrid(np.arange(ny - 1), np.arange(nx - 1), indexing="ij")
    ci, cj = i.ravel(), j.ravel()
    alive = np.ones(ci.size, dtype=bool)
    base_F = np.stack([cj * nx + ci, cj * nx + ci + 1, (cj + 1) * nx + ci + 1,
                       (cj + 1) * nx + ci], axis=1)

    V = [np.stack([X.ravel(), Y.ravel(), Z.ravel()], axis=1)]
    F = []
    FM = []
    W = [np.zeros(X.size)]
    detail_tris = 0

    for rect in (detail or []):
        x0, x1, y0, y1, cell = rect
        xa, xb = sorted((float(x0), float(x1)))
        ya, yb = sorted((float(y0), float(y1)))
        ix0 = int(np.clip(np.searchsorted(xs, xa), 0, nx - 1))
        ix1 = int(np.clip(np.searchsorted(xs, xb), 0, nx - 1))
        iy0 = int(np.clip(np.searchsorted(ys, ya), 0, ny - 1))
        iy1 = int(np.clip(np.searchsorted(ys, yb), 0, ny - 1))
        if ix1 <= ix0 or iy1 <= iy0:
            continue
        xa, xb, ya, yb = xs[ix0], xs[ix1], ys[iy0], ys[iy1]
        alive &= ~((ci >= ix0) & (ci < ix1) & (cj >= iy0) & (cj < iy1))

        xd = _axis_dense(xa, xb, cell)
        yd = _axis_dense(ya, yb, cell)
        Xd, Yd = np.meshgrid(xd, yd)
        Zd = np.zeros_like(Xd)
        rd = split(Xd, Yd)
        fd = 0.25 * (rd[:-1, :-1] + rd[1:, :-1] + rd[:-1, 1:] + rd[1:, 1:])
        mid = (np.zeros(fd.size, dtype=np.int32) if single
               else np.where(fd < 0.0, 0, 1).astype(np.int32).ravel())
        ndy, ndx = Zd.shape
        jd, id_ = np.meshgrid(np.arange(ndy - 1), np.arange(ndx - 1), indexing="ij")
        ad = (jd * ndx + id_).ravel()
        Xf, Yf = Xd.ravel(), Yd.ravel()
        if weight is not None:
            wd = np.asarray(weight(Xf, Yf), dtype=np.float64).reshape(-1)
        else:
            wd = np.ones(Xf.size)
        edge = np.minimum.reduce([Xf - xa, xb - Xf, Yf - ya, yb - Yf])
        wd = wd * math_kit.smoothstep(0.0, FADE_CELLS * cell, edge)
        off = sum(v.shape[0] for v in V)
        V.append(np.stack([Xf, Yf, Zd.ravel()], axis=1))
        F.append(np.stack([ad, ad + 1, ad + ndx + 1, ad + ndx], axis=1) + off)
        FM.append(mid)
        W.append(wd)
        detail_tris += 2 * mid.size

    F.insert(0, base_F[alive])
    FM.insert(0, mi.ravel()[alive])
    V = np.concatenate(V)
    F = np.concatenate(F)
    FM = np.concatenate(FM)
    W = np.concatenate(W)
    col = np.zeros((V.shape[0], 4), dtype=np.float64)
    col[:, 0] = W
    col[:, 3] = 1.0
    ob = C.make_mesh("Water_Surface", V, F, "Water", mats=mats, face_mat=FM.astype(np.int32),
                     attrs={attr: col})
    return ob, dict(nx=len(xs), ny=len(ys), quads=int(F.shape[0]),
                    lagoon_faces=0 if single else int((FM == 0).sum()),
                    ocean_faces=int(F.shape[0]) if single else int((FM != 0).sum()),
                    materials=[m.name for m in mats],
                    detail_rects=len(detail or []), detail_tris=detail_tris)
