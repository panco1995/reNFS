"""Pure numpy / Python math helpers shared by map layouts (no bpy dependency).

Source: extracted from source/maps/atoll/scripts/layout.py + flora.py so a new map can
import them without copying noise / distance / grid functions.
"""
import math

import numpy as np


def smoothstep(e0, e1, x):
    t = np.clip((np.asarray(x, dtype=np.float64) - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def smooth_interp(x, xs, ys):
    """C1 piecewise interpolation (smoothstep per segment)."""
    xs = np.asarray(xs, dtype=np.float64)
    ys = np.asarray(ys, dtype=np.float64)
    xc = np.clip(np.asarray(x, dtype=np.float64), xs[0], xs[-1])
    i = np.clip(np.searchsorted(xs, xc, side="right") - 1, 0, len(xs) - 2)
    t = (xc - xs[i]) / (xs[i + 1] - xs[i])
    t = t * t * (3.0 - 2.0 * t)
    return ys[i] + (ys[i + 1] - ys[i]) * t


def smax(a, b, k=0.35):
    return 0.5 * (a + b + np.sqrt((a - b) ** 2 + k * k))


def smooth_periodic(a, radius, passes=2):
    """Box filter (applied `passes` times) on a periodic 1-D array."""
    a = np.asarray(a, dtype=np.float64)
    n = len(a)
    r = int(max(1, min(radius, n // 2)))
    out = a.copy()
    for _ in range(passes):
        ext = np.concatenate([out[-r:], out, out[:r]])
        c = np.concatenate([[0.0], np.cumsum(ext)])
        out = (c[2 * r + 1: 2 * r + 1 + n] - c[1: n + 1]) / (2 * r)
    return out


def smooth_open(a, radius, passes=2):
    """Box filter (applied `passes` times) on a non-periodic 1-D array
    (edge-clamped, so an open route does not blend its end into its start)."""
    a = np.asarray(a, dtype=np.float64)
    n = len(a)
    r = int(max(1, min(radius, n // 2)))
    out = a.copy()
    for _ in range(passes):
        ext = np.concatenate([np.full(r, out[0]), out, np.full(r, out[-1])])
        c = np.concatenate([[0.0], np.cumsum(ext)])
        out = (c[2 * r + 1: 2 * r + 1 + n] - c[1: n + 1]) / (2 * r)
    return out


def runs(mask, closed=True):
    """Contiguous runs of True (index arrays, consecutive modulo n when closed)."""
    n = len(mask)
    if mask.all():
        return [np.arange(n)]
    idx = np.flatnonzero(mask)
    if len(idx) == 0:
        return []
    br = np.flatnonzero(np.diff(idx) > 1)
    st = np.concatenate([[idx[0]], idx[br + 1]])
    en = np.concatenate([idx[br], [idx[-1]]])
    out = [np.arange(a, b + 1) for a, b in zip(st, en)]
    if closed and mask[0] and mask[-1] and len(out) > 1:
        out = [np.concatenate([out[-1], out[0]])] + out[1:-1]
    return out


def _hash(ix, iy, seed):
    ix = ix.astype(np.int64).astype(np.uint64)
    iy = iy.astype(np.int64).astype(np.uint64)
    m = np.uint64(0xFFFFFFFF)
    with np.errstate(over="ignore"):
        h = (ix * np.uint64(374761393) + iy * np.uint64(668265263)
             + np.uint64((seed * 2246822519) & 0xFFFFFFFF)) & m
        h = ((h ^ (h >> np.uint64(13))) * np.uint64(1274126177)) & m
        return h ^ (h >> np.uint64(16))


def perlin2(x, y, seed=0):
    x = np.asarray(x, dtype=np.float64)
    y = np.asarray(y, dtype=np.float64)
    x0 = np.floor(x)
    y0 = np.floor(y)
    fx = x - x0
    fy = y - y0
    ix = x0.astype(np.int64)
    iy = y0.astype(np.int64)

    def g(jx, jy, dx, dy):
        ang = _hash(jx, jy, seed).astype(np.float64) * (2.0 * math.pi / 4294967296.0)
        return np.cos(ang) * dx + np.sin(ang) * dy

    u = fx * fx * fx * (fx * (fx * 6.0 - 15.0) + 10.0)
    v = fy * fy * fy * (fy * (fy * 6.0 - 15.0) + 10.0)
    n00 = g(ix, iy, fx, fy)
    n10 = g(ix + 1, iy, fx - 1.0, fy)
    n01 = g(ix, iy + 1, fx, fy)
    n11 = g(ix + 1, iy + 1, fx - 1.0, fy)
    return ((n00 * (1 - u) + n10 * u) * (1 - v) + (n01 * (1 - u) + n11 * u) * v) * 1.5


def fbm2(x, y, seed=0, octaves=4, lac=2.03, gain=0.5):
    amp = 1.0
    f = 1.0
    tot = 0.0
    norm = 0.0
    for o in range(octaves):
        tot = tot + amp * perlin2(np.asarray(x) * f, np.asarray(y) * f, seed + o * 17)
        norm += amp
        amp *= gain
        f *= lac
    return tot / norm


def se_dist(x, y, cx, cy, a, b, n):
    """First-order signed distance to a superellipse (positive outside)."""
    dx = np.abs(np.asarray(x, dtype=np.float64) - cx) / a
    dy = np.abs(np.asarray(y, dtype=np.float64) - cy) / b
    rho = np.maximum((dx ** n + dy ** n) ** (1.0 / n), 1e-6)
    g = rho ** (1.0 - n) * np.sqrt((dx ** (n - 1) / a) ** 2 + (dy ** (n - 1) / b) ** 2)
    d = (rho - 1.0) / np.maximum(g, 1e-9)
    return np.maximum(d, -min(a, b))


def grid_axis(bands, lo, hi, fine=2.5, growth=1.06):
    """1-D coordinates (real metres): `fine` spacing inside every (a, b) band,
    geometrically growing spacing outside, up to lo / hi.

    bands must be sorted and non-overlapping.
    """
    xs = [bands[0][0]]
    for (a, b) in bands:
        while xs[-1] + fine < a - 1e-6:
            xs.append(xs[-1] + fine)
        if xs[-1] < a - 1e-6:
            xs.append(a)
        while xs[-1] + fine < b - 1e-6:
            xs.append(xs[-1] + fine)
        xs.append(b)
    step = fine
    while xs[-1] < hi:
        step *= growth
        xs.append(xs[-1] + step)
    step = fine
    left = [xs[0]]
    while left[-1] > lo:
        step *= growth
        left.append(left[-1] - step)
    return np.array(left[::-1][:-1] + xs)


def min_dist(X, Y, px, py):
    """Planar distance from every (X, Y) point to the nearest (px, py) sample.

    Chunked brute force (1024 query points per block) so a few thousand candidate points
    against a few thousand route samples stay cheap in numpy.  Returns a flat array."""
    X = np.asarray(X, dtype=np.float64).ravel()
    Y = np.asarray(Y, dtype=np.float64).ravel()
    out = np.full(len(X), 1e9)
    px = np.asarray(px, dtype=np.float64)
    py = np.asarray(py, dtype=np.float64)
    for a in range(0, len(X), 1024):
        b = min(a + 1024, len(X))
        d2 = (X[a:b, None] - px[None, :]) ** 2 + (Y[a:b, None] - py[None, :]) ** 2
        out[a:b] = np.sqrt(d2.min(axis=1))
    return out


def thin_axis(axis, step):
    """Indices of `axis` spaced roughly `step` apart (first and last always kept).

    Used to pick the collision-sheet grid out of a non-uniform terrain axis."""
    out = [0]
    for i in range(1, len(axis) - 1):
        if abs(axis[i] - axis[out[-1]]) >= step:
            out.append(i)
    out.append(len(axis) - 1)
    return np.array(out, dtype=np.int32)


def face_mean(a):
    """Mean of the four node values around every quad of a tensor grid (one cell smaller)."""
    return 0.25 * (a[:-1, :-1] + a[1:, :-1] + a[:-1, 1:] + a[1:, 1:])


class Spacing:
    def __init__(self, cell=5.0):
        self.cell = cell
        self.grid = {}

    def ok(self, x, y, d):
        cx, cy = int(math.floor(x / self.cell)), int(math.floor(y / self.cell))
        r = int(math.ceil(d / self.cell))
        for i in range(cx - r, cx + r + 1):
            for j in range(cy - r, cy + r + 1):
                for (px, py) in self.grid.get((i, j), ()):
                    if (px - x) ** 2 + (py - y) ** 2 < d * d:
                        return False
        return True

    def add(self, x, y):
        self.grid.setdefault((int(math.floor(x / self.cell)), int(math.floor(y / self.cell))), []).append((x, y))
