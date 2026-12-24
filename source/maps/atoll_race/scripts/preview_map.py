"""Top-down layout preview (PNG) + track statistics.  Pure numpy, run with
Blender's Python:  blender -b --factory-startup --python preview_map.py
"""
import os
import struct
import sys
import time
import zlib

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import layout as L  # noqa: E402


def write_png(path, rgb):
    h, w, _ = rgb.shape
    raw = b"".join(b"\x00" + rgb[y].tobytes() for y in range(h))

    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
                + chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b""))


def draw_map(path, x0, x1, y0, y1, px):
    W = int((x1 - x0) / px)
    H = int((y1 - y0) / px)
    xs = x0 + (np.arange(W) + 0.5) * px
    ys = y1 - (np.arange(H) + 0.5) * px
    X, Y = np.meshgrid(xs, ys)
    info = L.terrain_info(X, Y)
    h = info["h"]
    gy, gx = np.gradient(h, px)
    shade = np.clip(0.75 - 4.0 * (gx * 0.7 + gy * 0.7), 0.35, 1.15)
    rgb = np.zeros((H, W, 3))
    # water: shallow turquoise -> deep blue
    depth = np.clip(-h, 0, 60)
    t = 1 - np.exp(-depth / 6.0)
    water = np.stack([0.55 - 0.5 * t, 0.85 - 0.55 * t, 0.9 - 0.3 * t], axis=-1)
    sand = np.array([0.93, 0.88, 0.74])
    reefc = np.array([0.35, 0.33, 0.25])
    veg = np.array([0.45, 0.62, 0.32])
    land = sand[None, None, :] * (1 - info["veg"][..., None] * 0.7) + veg[None, None, :] * info["veg"][..., None] * 0.7
    land = land * (1 - info["reef"][..., None]) + reefc[None, None, :] * info["reef"][..., None]
    rgb = np.where((h > 0)[..., None], land * shade[..., None], water * (0.85 + 0.15 * shade[..., None]))
    # shoreline
    shore = np.abs(h) < 0.04
    rgb[shore] = (0.99, 0.99, 0.99)
    tr = L.track()
    # track ribbon
    lat = np.linspace(-8.9, 8.9, 46)
    for i in range(tr.n):
        if i % 1:
            continue
    dist, idx, la = tr.query(X, Y)
    on = np.abs(la) <= L.ROAD_HALF
    deck = tr.deck[idx]
    kerb = tr.kerb[idx] & (np.abs(la) > L.ROAD_HALF) & (np.abs(la) <= L.ROAD_HALF + L.KERB_W)
    pit = (tr.pit[idx] > 0.3) & (la * L.PIT_SIDE > 6) & (la * L.PIT_SIDE <= 6 + 10 * tr.pit[idx])
    bar = (np.abs(la) > tr.bar_off[idx] - 0.35) & (np.abs(la) <= tr.bar_off[idx] + 0.35) & ~deck
    rgb[bar] = (0.15, 0.15, 0.15)
    rgb[pit] = (0.32, 0.32, 0.34)
    rgb[on & ~deck] = (0.22, 0.22, 0.24)
    rgb[on & deck] = (0.55, 0.36, 0.2)
    rgb[kerb] = (0.85, 0.15, 0.12)
    # deck edge rails
    rail = deck & (np.abs(la) > 6.0) & (np.abs(la) <= 6.7)
    rgb[rail] = (0.3, 0.2, 0.1)
    # start line
    s0 = tr.s[tr.i_start]
    sx, sy, _ = tr.at(s0)
    rgb[(np.abs(X - sx) < 1.5) & (np.abs(Y - sy) < L.ROAD_HALF)] = (1.0, 1.0, 0.2)
    write_png(path, (np.clip(rgb, 0, 1) * 255).astype(np.uint8))
    return dict(W=W, H=H)


if __name__ == "__main__":
    t0 = time.time()
    tr = L.track()
    S = L.SCALE
    print("lap design length %.1f  SCALE %.4f  real length %.1f m" % (tr.L_design, S, tr.L_design * S))
    print("samples %d  ds %.2f m" % (tr.n, tr.ds * S))
    kmax = np.abs(tr.kappa).max()
    print("min radius %.1f m (at s=%.0f)" % (S / kmax, tr.s[int(np.argmax(np.abs(tr.kappa)))] * S))
    print("bank max %.2f deg ; corners(|k|>1/250): %.0f m" % (np.degrees(np.abs(tr.bank).max()), tr.kerb.sum() * tr.ds * S))
    print("deck length %.0f m, from s=%.0f to s=%.0f" % (tr.deck.sum() * tr.ds * S,
          tr.s[np.argmax(tr.deck)] * S, tr.s[len(tr.deck) - 1 - np.argmax(tr.deck[::-1])] * S))
    print("z range %.2f .. %.2f" % (tr.z.min(), tr.z.max()))
    # min distance from the land track to the shoreline
    hb = L.terrain_base(tr.x * S, tr.y * S)
    land = ~tr.deck
    print("land samples: min base height under track %.2f ; count below 1.0 m: %d" % (hb[land].min(), int((hb[land] < 1.0).sum())))
    out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "renders")
    os.makedirs(out, exist_ok=True)
    draw_map(os.path.join(out, "map_full.png"), -1050, 1050, -720, 720, 2.0)
    draw_map(os.path.join(out, "map_island.png"), -760, 760, -390, 390, 1.0)
    print("maps written in %.1fs" % (time.time() - t0))
