"""Trace the centreline of the circuit in the reference image.

    python3 source/maps/alpine/scripts/trace_route.py [image]

Writes source/maps/alpine/route_trace.json (centreline in image pixels, clockwise,
start = start/finish line) and renders/route_trace_overlay.png so the trace can be
checked by eye.

Adapted from source/maps/atoll/scripts/trace_route.py: the road band is the same clean
light grey on white, the start line is a short purple tick across the main straight and
there is a pale watermark, which breaks a global colour mask.  A walker follows the band:
it steps along the road and re-centres itself on the cross-section, stopping at the dark
outline / white background.
"""
import json
import os
import sys

import numpy as np
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
SRC = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "route_reference.png")
# Start/finish tick across the main straight (image pixels) and a seed just before it on
# the straight, heading up-right towards turn 1 (Tarzansbocht).
START = (755.0, 598.0)
SEED = (725.0, 640.0)
SEED_DIR = (0.569, -0.822)
STEP = 4.0             # px per step
REACH = 20.0           # how far the cross-section scan goes either side


def main():
    im = Image.open(SRC).convert("RGB")
    a = np.asarray(im).astype(np.float64)
    mx, mn, mean = a.max(2), a.min(2), a.mean(2)
    # road fill is a clean light blue-grey; the purple watermark / start line are never road
    fill = (mx - mn < 14) & (mean > 212) & (mean < 242)
    inside = fill

    def px(p):
        return int(round(p[0])), int(round(p[1]))

    def is_in(p):
        x, y = px(p)
        if x < 0 or y < 0 or x >= inside.shape[1] or y >= inside.shape[0]:
            return False
        return bool(inside[y, x])

    widths = []

    def centre(p, d):
        """Midpoint of the run of road pixels through p along the normal of d."""
        n = np.array([-d[1], d[0]])
        s_hi = s_lo = 0.0
        while s_hi < REACH and is_in(p + n * (s_hi + 0.5)):
            s_hi += 0.5
        while s_lo > -REACH and is_in(p + n * (s_lo - 0.5)):
            s_lo -= 0.5
        if len(widths) > 20:
            # a run wider than the road means the scan leaked into a neighbouring shape:
            # fall back to the known road width around the current centre
            w_exp = float(np.median(widths[-40:]))
            if (s_hi - s_lo) > 1.45 * w_exp:
                s_hi, s_lo = min(s_hi, w_exp / 2), max(s_lo, -w_exp / 2)
        return p + n * (0.5 * (s_hi + s_lo)), (s_hi - s_lo)

    p = np.array(SEED, dtype=np.float64)
    d = np.array(SEED_DIR, dtype=np.float64)
    d /= np.linalg.norm(d)
    pts = [p.copy()]
    for step in range(6000):
        p, w = centre(p, d)
        pts.append(p.copy())
        widths.append(w)
        if len(pts) > 400 and np.linalg.norm(p - pts[0]) < STEP * 1.6:
            break
        if len(pts) >= 6:
            # tangent = chord over the last 5 steps (never the re-centring offset itself)
            nd = pts[-1] - pts[-6]
            ln = np.linalg.norm(nd)
            if ln > 1e-6:
                d = nd / ln
        p = p + d * STEP
    P = np.array(pts[:-1])
    closed = len(pts) < 6000
    seg = np.linalg.norm(np.roll(P, -1, axis=0) - P, axis=1)
    L = float(seg.sum())

    # light smoothing, then uniform resampling
    for _ in range(4):
        P = 0.25 * np.roll(P, 1, axis=0) + 0.5 * P + 0.25 * np.roll(P, -1, axis=0)

    def resample(Q, step):
        Q = np.vstack([Q, Q[:1]])
        s = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(Q, axis=0), axis=1))])
        t = np.linspace(0.0, s[-1], int(round(s[-1] / step)), endpoint=False)
        return np.stack([np.interp(t, s, Q[:, 0]), np.interp(t, s, Q[:, 1])], axis=1)

    P = resample(P, STEP)
    x, y = P[:, 0], P[:, 1]
    area = 0.5 * np.sum(x * np.roll(y, -1) - np.roll(x, -1) * y)
    if area < 0:                                   # y is down, so positive area == clockwise on screen
        P = P[::-1]
    k = int(np.argmin(np.hypot(P[:, 0] - START[0], P[:, 1] - START[1])))
    P = np.roll(P, -k, axis=0)
    seg = np.linalg.norm(np.roll(P, -1, axis=0) - P, axis=1)
    L = float(seg.sum())

    d1 = np.roll(P, -1, axis=0) - P
    d0 = P - np.roll(P, 1, axis=0)
    ang = np.arctan2(d1[:, 0] * d0[:, 1] - d1[:, 1] * d0[:, 0], (d1 * d0).sum(1))
    curv = np.abs(ang) / np.maximum(seg, 1e-6)
    w = 6
    kc = np.convolve(np.concatenate([curv[-w:], curv, curv[:w]]), np.ones(2 * w + 1) / (2 * w + 1), mode="valid")
    corners = []
    i = 0
    while i < len(kc):
        if kc[i] > 1.0 / 140.0:
            j = i
            while j < len(kc) and kc[j] > 1.0 / 140.0:
                j += 1
            m = i + int(np.argmax(kc[i:j]))
            corners.append(dict(index=int(m), x=round(float(P[m, 0]), 1), y=round(float(P[m, 1]), 1),
                                radius_px=round(1.0 / float(kc[m]), 1),
                                direction="L" if ang[m] < 0 else "R"))
            i = j
        else:
            i += 1
    out = dict(source=os.path.basename(SRC), image_size=list(im.size), length_px=round(L, 1), step_px=STEP,
               band_width_px=round(float(np.median(widths)), 2), closed=bool(closed), clockwise=True,
               corners=corners, bbox=[float(P[:, 0].min()), float(P[:, 1].min()), float(P[:, 0].max()), float(P[:, 1].max())],
               points=[[round(float(q[0]), 2), round(float(q[1]), 2)] for q in P])
    with open(os.path.join(ROOT, "route_trace.json"), "w") as f:
        json.dump(out, f)
    ov = im.copy()
    dr = ImageDraw.Draw(ov)
    q = [tuple(r) for r in P]
    dr.line(q + [q[0]], fill=(255, 0, 0), width=2)
    for c in corners:
        dr.ellipse([c["x"] - 6, c["y"] - 6, c["x"] + 6, c["y"] + 6], outline=(0, 110, 255), width=3)
    dr.ellipse([q[0][0] - 8, q[0][1] - 8, q[0][0] + 8, q[0][1] + 8], outline=(0, 190, 0), width=4)
    os.makedirs(os.path.join(ROOT, "renders"), exist_ok=True)
    ov.save(os.path.join(ROOT, "renders", "route_trace_overlay.png"))
    print("length_px=%.1f samples=%d band=%.1fpx closed=%s corners=%d" % (L, len(P), out["band_width_px"], closed, len(corners)))
    print("bbox", [round(v, 1) for v in out["bbox"]])
    for c in corners:
        print("  corner @%5d (%7.1f,%7.1f) r=%6.1fpx %s" % (c["index"], c["x"], c["y"], c["radius_px"], c["direction"]))


main()
