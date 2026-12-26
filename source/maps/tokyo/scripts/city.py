"""Tokyo city fabric: street pads, markings, blocks of buildings, landmarks, skyline.

Everything sits on the 140 m street lattice of layout.py:

  - `City_Blocks`          : raised sidewalk / block pads (top z = PAD_Z, `City_Pave`);
                             the four blocks on the inside of the R 22 street corners
                             are cut back round the corner arc so the road ribbon and
                             the kerbs stay clear of the pad
  - `City_Park_Pads`       : parks (top z = PAD_Z - 0.02, `City_Park_Ground`)
  - `City_Markings`        : dashed centre lines and intersection crosswalks on every
                             grid street that is not part of the race route
                             (`Track_Paint`, collection `Track`)
  - `City_Bldg_*`          : instanced building archetypes (towers / mid-rises / low
                             blocks) with lit window bands, neon blade signs, roof plant,
                             billboards, antennas and aviation beacons; every footprint
                             is kept clear of both the street-level route and the
                             elevated expressway corridor (checked with layout distances)
  - `TokyoTower`           : orange / white banded lattice landmark (~129 m)
  - `Skytree`              : tall cyan-lit band observation tower (~172 m)
  - `City_Station`         : the main station hall beside the start straight, with a lit
                             facade, entrance canopy, big screen and neon sign stack
  - `City_Skyline_*`       : distant instanced skyline blocks outside the street grid

All building archetypes are built once as shared mesh datablocks and instanced (object
names `City_Bldg_###`), so the unique mesh count stays small while the city reads dense.
The archetype geometry itself (window quads + UV / vertex-colour encoding, `Geo`, 16
`City_Bldg_*` prototypes) comes from `source/maps/lib/city_kit.py`; this module only keeps
the tokyo layout: street pads, markings, placement / clearance, landmarks and skyline.
"""
import math
import os
import sys

import numpy as np

_LIB = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "lib"))
if _LIB not in sys.path:
    sys.path.insert(0, _LIB)

import blender_kit as C  # noqa: E402
import palette as P  # noqa: E402
from city_kit import (Geo, archetypes, pad_with_cuts, grid_street_markings,  # noqa: E402
                      skyline_meshes)

import layout as L  # noqa: E402
from math_kit import min_dist, smoothstep  # noqa: E402

ELEV_CLEAR = 14.0           # m, deck half 6.95 + margin: buildings keep this far from the elevated route
ROUTE_CLEAR = 9.5           # m, road 6.0 + kerb 1.2 + 2.3 margin from the street-level route
PAD_BOTTOM = -0.80          # m, pad skirt bottom
CORNER_DC = L.PAD_CUT_DC    # m, arc centre inside the pad from a filleted pad corner
CORNER_R = L.PAD_CUT_R      # m, kept quarter-disc radius (fillet 22 - 7.2 kerb - 1.2 margin)
OUTER_CLEAR_MARGIN = 2.0    # m, outer-ring plots keep this far inside the ring pad
SKYLINE_STEP = 160.0
SKYLINE_LIMIT = 1900.0


# --------------------------------------------------------------------------
# Block pads (with the corner cut on the four R 22 street corners)
# --------------------------------------------------------------------------
def _corner_cuts(tr):
    """Blocks whose pad is cut back around a street-level fillet arc (shared with
    layout.pad_on, so street props never stand in a cut-out corner)."""
    return L.corner_cuts()


# --------------------------------------------------------------------------
# Street markings: centre dashes + intersection crosswalks
# --------------------------------------------------------------------------
# --------------------------------------------------------------------------
# Ground: pads, parks, markings
# --------------------------------------------------------------------------
def build_ground(tr):
    info = {}
    cuts = _corner_cuts(tr)
    mb = C.MB()
    mp = C.MB()
    n_pads = 0
    n_parks = 0
    n_cut_corners = 0
    for b in L.block_rects():
        cx = 0.5 * (b["x0"] + b["x1"])
        cy = 0.5 * (b["y0"] + b["y1"])
        sx = b["x1"] - b["x0"]
        sy = b["y1"] - b["y0"]
        bcuts = cuts.get((b["ix"], b["iy"]), [])
        if b["kind"] == "park":
            # park lawn sits 2 cm below the sidewalk pad
            pad_with_cuts(mp, b, bcuts, L.PAD_Z - 0.02, PAD_BOTTOM)
            n_parks += 1
        else:
            pad_with_cuts(mb, b, bcuts, L.PAD_Z, PAD_BOTTOM)
            n_pads += 1
            if bcuts:
                n_cut_corners += len(bcuts)
    mb.build("City_Blocks", "Props", [P.material("City_Pave")], sharp_angle=35)
    mp.build("City_Park_Pads", "Props", [P.material("City_Park_Ground")], sharp_angle=35)
    info["pads"] = n_pads
    info["park_pads"] = n_parks
    info["cut_blocks"] = len(cuts)
    info["cut_corners"] = n_cut_corners
    mk, mkinfo = grid_street_markings(tr, L.XS, L.YS)
    info["markings"] = mkinfo
    return info



# --------------------------------------------------------------------------
# Landmarks
# --------------------------------------------------------------------------
def _tokyo_tower_mesh():
    """Orange / white banded lattice tower, ~129 m (origin at the base centre)."""
    g = Geo()
    levels = [(0.0, 21.0), (16.0, 16.5), (40.0, 11.5), (62.0, 8.5), (76.0, 7.2),
              (90.0, 5.6), (104.0, 4.6), (112.0, 3.2), (120.0, 1.7), (128.0, 0.6)]
    corners = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
    # footings
    for ax, ay in corners:
        g.box((ax * 19.0, ay * 19.0, 1.4), (7.0, 7.0, 2.8), "City_Concrete_Dark")
    # legs, ring beams and X braces
    for i in range(len(levels) - 1):
        z0, h0 = levels[i]
        z1, h1 = levels[i + 1]
        band = "City_Tower_Red" if i % 2 == 0 else "City_Tower_White"
        brace = "City_Tower_Orange" if i % 2 == 1 else "City_Tower_White"
        for ax, ay in corners:
            g.beam((ax * h0, ay * h0, z0), (ax * h1, ay * h1, z1), 1.35, band)
        for k in range(4):
            ax0, ay0 = corners[k]
            ax1, ay1 = corners[(k + 1) % 4]
            g.beam((ax0 * h1, ay0 * h1, z1), (ax1 * h1, ay1 * h1, z1), 0.75,
                   "City_Tower_Orange" if z1 >= 76.0 else band)
            g.beam((ax0 * h0, ay0 * h0, z0), (ax1 * h1, ay1 * h1, z1), 0.42, brace)
            g.beam((ax1 * h0, ay1 * h0, z0), (ax0 * h1, ay0 * h1, z1), 0.42, brace)
    # main observation deck (z 77..86)
    g.cyl((0.0, 0.0, 77.0), (0.0, 0.0, 82.0), 14.6, 14.6, mat="City_Tower_White", sides=8)
    g.cyl((0.0, 0.0, 82.0), (0.0, 0.0, 86.0), 14.0, 13.0, mat="City_Tower_Red", sides=8)
    g.cyl((0.0, 0.0, 78.2), (0.0, 0.0, 80.6), 15.0, 15.0, mat="City_Window_Warm", sides=8, caps=False)
    g.cyl((0.0, 0.0, 76.4), (0.0, 0.0, 77.0), 15.2, 15.2, mat="City_Tower_Orange", sides=8, caps=False)
    # top observation deck (z 104.5..110)
    g.cyl((0.0, 0.0, 104.5), (0.0, 0.0, 110.0), 9.4, 8.6, mat="City_Tower_Steel", sides=8)
    g.cyl((0.0, 0.0, 105.6), (0.0, 0.0, 107.6), 9.8, 9.8, mat="City_Window_Warm", sides=8, caps=False)
    g.cyl((0.0, 0.0, 109.6), (0.0, 0.0, 110.4), 9.2, 9.2, mat="City_Tower_Orange", sides=8, caps=False)
    # mast + beacons
    g.cyl((0.0, 0.0, 128.0), (0.0, 0.0, 133.0), 0.5, 0.22, mat="City_Tower_Steel", sides=6)
    g.box((0.0, 0.0, 128.6), (1.6, 1.6, 1.4), "City_Beacon_Red")
    g.box((0.0, 0.0, 133.4), (1.0, 1.0, 1.0), "City_Beacon_Red")
    return g.mesh("TokyoTower_Geo", sharp=40.0)


def _skytree_mesh():
    """Tall lit-band observation tower, ~172 m (origin at the base centre)."""
    g = Geo()
    for k in range(3):
        th = math.radians(90.0 + 120.0 * k)
        p0 = (20.0 * math.cos(th), 20.0 * math.sin(th), 0.0)
        p1 = (5.6 * math.cos(th), 5.6 * math.sin(th), 30.0)
        g.beam(p0, p1, 2.8, "City_Tower_Steel")
        g.box((p0[0], p0[1], 1.1), (5.4, 5.4, 2.2), "City_Concrete_Dark")
    g.cyl((0.0, 0.0, 0.0), (0.0, 0.0, 30.0), 4.6, 4.2, mat="City_Tower_Steel", sides=10)
    g.cyl((0.0, 0.0, 30.0), (0.0, 0.0, 92.0), 5.4, 3.6, mat="City_Tower_Steel", sides=12)
    for z, r in ((38.0, 5.05), (50.0, 4.65), (62.0, 4.25), (74.0, 3.85)):
        g.cyl((0.0, 0.0, z), (0.0, 0.0, z + 1.1), r + 0.18, r + 0.18, mat="City_Tower_Cyan", sides=12, caps=False)
    # lower observation deck (z 92..102)
    g.cyl((0.0, 0.0, 92.0), (0.0, 0.0, 102.0), 12.2, 11.2, mat="City_Tower_Steel", sides=16)
    g.cyl((0.0, 0.0, 94.4), (0.0, 0.0, 97.6), 12.5, 12.5, mat="City_Window_Cool", sides=16, caps=False)
    g.cyl((0.0, 0.0, 91.6), (0.0, 0.0, 92.5), 12.7, 12.7, mat="City_Tower_Cyan", sides=16, caps=False)
    g.cyl((0.0, 0.0, 101.4), (0.0, 0.0, 102.2), 11.7, 11.7, mat="City_Tower_Cyan", sides=16, caps=False)
    # upper shaft + upper deck (z 124..133)
    g.cyl((0.0, 0.0, 102.0), (0.0, 0.0, 124.0), 3.4, 2.8, mat="City_Tower_Steel", sides=12)
    g.cyl((0.0, 0.0, 112.0), (0.0, 0.0, 113.0), 3.5, 3.5, mat="City_Tower_Cyan", sides=12, caps=False)
    g.cyl((0.0, 0.0, 124.0), (0.0, 0.0, 133.0), 10.0, 9.4, mat="City_Tower_Steel", sides=16)
    g.cyl((0.0, 0.0, 126.0), (0.0, 0.0, 129.2), 10.3, 10.3, mat="City_Window_Cool", sides=16, caps=False)
    g.cyl((0.0, 0.0, 123.6), (0.0, 0.0, 124.4), 10.5, 10.5, mat="City_Tower_Cyan", sides=16, caps=False)
    g.cyl((0.0, 0.0, 132.4), (0.0, 0.0, 133.2), 9.8, 9.8, mat="City_Tower_Cyan", sides=16, caps=False)
    # mast (z 133..172)
    g.cyl((0.0, 0.0, 133.0), (0.0, 0.0, 172.0), 2.3, 0.35, mat="City_Tower_Steel", sides=8)
    for z, r in ((142.0, 1.95), (152.0, 1.5), (162.0, 1.05)):
        g.cyl((0.0, 0.0, z), (0.0, 0.0, z + 1.0), r + 0.16, r + 0.16, mat="City_Tower_Cyan", sides=8, caps=False)
    g.box((0.0, 0.0, 172.5), (1.2, 1.2, 1.2), "City_Beacon_Red")
    return g.mesh("Skytree_Geo", sharp=40.0)


def _station_mesh():
    """Main station hall (origin at the hall centre, +x east, +y north, west = facade)."""
    g = Geo()
    g.box((0.0, 0.0, 0.6), (56.0, 104.0, 1.2), "City_Concrete_Dark")
    g.box((0.0, 0.0, 8.1), (52.0, 100.0, 15.0), "City_Concrete")
    g.box((0.0, 0.0, 15.9), (58.0, 106.0, 1.0), "City_Roof")
    g.box((0.0, 0.0, 16.9), (22.0, 72.0, 0.9), "City_Concrete_Light")
    for dy in (-30.0, 30.0):
        g.box((10.0, dy, 17.6), (6.0, 9.0, 1.6), "City_Roof")
    # west facade: glazed bays between steel mullions
    for k in range(10):
        y = -45.0 + k * 10.0
        mat = ("City_Window_Warm", "City_Window_Cool", "City_Glass_Blue")[k % 3]
        g.box((-26.25, y, 8.6), (0.5, 7.6, 10.4), mat)
    for k in range(11):
        y = -50.0 + k * 10.0
        g.box((-26.7, y, 8.4), (1.0, 0.8, 15.2), "City_Steel")
    for z in (3.4, 8.6, 13.6):
        g.box((-26.6, 0.0, z), (0.9, 100.0, 0.7), "City_Steel")
    # east / north / south facades: horizontal window bands
    for z in (5.6, 9.2, 12.6):
        g.box((26.2, 0.0, z), (0.5, 94.0, 1.9), "City_Glass_Blue")
    for sgn in (-1.0, 1.0):
        for z in (5.6, 9.2, 12.6):
            g.box((0.0, sgn * 50.2, z), (46.0, 0.5, 1.9), "City_Glass_Blue")
    # entrance canopy + columns + neon edge
    g.box((-30.6, 0.0, 5.2), (8.6, 36.0, 0.6), "City_Steel")
    for dy in (-15.5, -5.5, 5.5, 15.5):
        g.cyl((-34.4, dy, 0.0), (-34.4, dy, 5.0), 0.36, 0.32, mat="City_Steel", sides=8)
    g.box((-34.9, 0.0, 5.75), (0.35, 35.0, 0.35), "City_Neon_Cyan")
    # big screen over the entrance
    g.box((-26.35, 0.0, 11.9), (0.5, 28.6, 5.8), "City_Screen_Dark")
    g.box((-26.62, 0.0, 11.9), (0.28, 27.0, 4.6), "City_Screen_Cyan")
    # rooftop name band
    g.box((-26.9, 0.0, 17.3), (0.55, 47.0, 2.1), "City_Sign_Dark")
    g.box((-27.25, 0.0, 17.3), (0.30, 45.6, 1.4), "City_Neon_White")
    # neon sign stack on the north-west corner
    for k, (dy, zc, hgt, mat) in enumerate(((38.5, 10.0, 7.0, "City_Neon_Pink"),
                                            (43.0, 10.5, 6.0, "City_Neon_Yellow"),
                                            (47.0, 9.8, 5.2, "City_Neon_Green"))):
        g.box((-27.2, dy, zc), (1.5, 0.34, hgt + 0.3), "City_Sign_Dark")
        g.box((-27.2, dy, zc), (1.25, 0.50, hgt - 0.2), mat)
    return g.mesh("City_Station_Geo", sharp=40.0)


# --------------------------------------------------------------------------
# Buildings
# --------------------------------------------------------------------------
def build_buildings(tr, arch=None):
    info = {"buildings": 0, "plots": 0, "skipped_route": 0, "skipped_empty": 0, "by_kind": {}}
    if arch is None:
        arch = archetypes()

    L.clear_zones_reset()
    for (ix, iy), lm in L.LANDMARKS.items():
        cx = 0.5 * (L.XS[ix] + L.XS[ix + 1])
        cy = 0.5 * (L.YS[iy] + L.YS[iy + 1])
        L.add_clear_zone(cx, cy, lm["clear_r"])

    # --- candidate plots: 2 x 2 per city block --------------------------------
    rng = np.random.default_rng(4242)
    plots = []
    for b in L.block_rects():
        if b["kind"] != "city":
            continue
        x0 = b["x0"] + L.BUILD_MARGIN
        x1 = b["x1"] - L.BUILD_MARGIN
        y0 = b["y0"] + L.BUILD_MARGIN
        y1 = b["y1"] - L.BUILD_MARGIN
        pw = (x1 - x0) * 0.5
        ph = (y1 - y0) * 0.5
        for i in range(2):
            for j in range(2):
                px = x0 + (i + 0.5) * pw
                py = y0 + (j + 0.5) * ph
                plots.append(dict(px=px, py=py, pw=pw, ph=ph,
                                  dens=float(L.fbm2(px / 260.0, py / 260.0, seed=43, octaves=2))))
    info["plots"] = len(plots)

    # --- choose archetype and offset per plot ---------------------------------
    picks = []
    for pl in plots:
        if rng.random() < 0.07:
            info["skipped_empty"] += 1
            continue
        p_tower = 0.16 + 0.42 * float(smoothstep(-0.18, 0.22, pl["dens"]))
        r = rng.random()
        kind = "tower" if r < p_tower else ("mid" if r < p_tower + 0.44 else "low")
        pool = [a for a in arch if a["kind"] == kind]
        a = pool[int(rng.integers(0, len(pool)))]
        rot = int(rng.integers(0, 4))
        hx = (a["sx"] if rot % 2 == 0 else a["sy"]) + 2.0 * a["bleed"]
        hy = (a["sy"] if rot % 2 == 0 else a["sx"]) + 2.0 * a["bleed"]
        jx = float(rng.uniform(-1.0, 1.0)) * max(0.0, 0.5 * (pl["pw"] - hx) - 2.5)
        jy = float(rng.uniform(-1.0, 1.0)) * max(0.0, 0.5 * (pl["ph"] - hy) - 2.5)
        bx, by = pl["px"] + jx, pl["py"] + jy
        picks.append(dict(a=a, rot=rot, bx=bx, by=by, hx=hx, hy=hy,
                          zs=float(rng.uniform(0.88, 1.18))))

    # --- clearance: 5 footprint points against street-level + elevated route ---
    pts = []
    for p in picks:
        for sx_, sy_ in ((0.0, 0.0), (-1, -1), (1, -1), (1, 1), (-1, 1)):
            pts.append((p["bx"] + sx_ * p["hx"] * 0.5, p["by"] + sy_ * p["hy"] * 0.5))
    PX = np.array([p[0] for p in pts])
    PY = np.array([p[1] for p in pts])
    sl = tr.z <= L.STREET_GRADED_Z
    d_sl = min_dist(PX, PY, tr.x[sl], tr.y[sl])
    d_el = min_dist(PX, PY, tr.x[~sl], tr.y[~sl]) if (~sl).any() else np.full(len(PX), 1e9)
    ok = ((d_sl > ROUTE_CLEAR) & (d_el > ELEV_CLEAR)).reshape(-1, 5).all(axis=1)

    for p, good in zip(picks, ok):
        if not good:
            info["skipped_route"] += 1
            continue
        n = info["buildings"]
        C.instance("City_Bldg_%03d" % n, p["a"]["mesh"], (p["bx"], p["by"], L.PAD_Z - 0.06),
                   rot_z=p["rot"] * 0.5 * math.pi, scale=(1.0, 1.0, p["zs"]), coll_name="Props")
        info["buildings"] += 1
        info["by_kind"][p["a"]["kind"]] = info["by_kind"].get(p["a"]["kind"], 0) + 1

    # --- landmarks -------------------------------------------------------------
    def place(name, mesh, loc, rot_z=0.0):
        C.instance(name, mesh, loc, rot_z=rot_z, coll_name="Props")

    for (ix, iy), lm in L.LANDMARKS.items():
        cx = 0.5 * (L.XS[ix] + L.XS[ix + 1])
        cy = 0.5 * (L.YS[iy] + L.YS[iy + 1])
        z = L.PAD_Z - 0.04
        if lm["name"] == "TokyoTower":
            place("TokyoTower", _tokyo_tower_mesh(), (cx, cy, z))
        elif lm["name"] == "Skytree":
            place("Skytree", _skytree_mesh(), (cx, cy, z))
        elif lm["name"] == "Station":
            place("City_Station", _station_mesh(), (cx, cy, z))
    info["landmarks"] = [lm["name"] for lm in L.LANDMARKS.values()]
    info["clear_zones"] = len(L.CLEAR_ZONES)
    return info


# --------------------------------------------------------------------------
# Outer perimeter ring: raised sidewalk plinth + a ring of buildings
# --------------------------------------------------------------------------
def build_outer(tr, arch):
    """Raised perimeter plinth round the outside of the grid + outer building ring.

    Fixes the empty plain beside the outer streets (the start straight's west side was
    bare flat ground) and gives the outer-side street props a real sidewalk to stand on.
    Buildings reuse the `City_Bldg_*` archetype meshes (no extra unique meshes) under
    `City_OuterBldg_###`; every footprint is kept clear of both route layers and stays
    inside the fine terrain rectangle.
    """
    info = {"pad_rects": 0, "plots": 0, "buildings": 0, "skipped_route": 0, "skipped_empty": 0, "by_kind": {}}
    mb = C.MB()
    for x0, x1, y0, y1 in L.outer_pad_rects():
        mb.box((0.5 * (x0 + x1), 0.5 * (y0 + y1), 0.5 * (L.PAD_Z + PAD_BOTTOM)),
               (x1 - x0, y1 - y0, L.PAD_Z - PAD_BOTTOM), mat=0)
        info["pad_rects"] += 1
    mb.build("City_Outer_Pads", "Props", [P.material("City_Pave")], sharp_angle=35)

    rng = np.random.default_rng(5151)
    plots = L.outer_plots()
    info["plots"] = len(plots)
    picks = []
    for pl in plots:
        if rng.random() < 0.14:
            info["skipped_empty"] += 1
            continue
        # lower, more residential ring: mostly mid / low with the odd tower
        r = rng.random()
        kind = "tower" if r < 0.20 else ("mid" if r < 0.64 else "low")
        pool = [a for a in arch if a["kind"] == kind]
        a = pool[int(rng.integers(0, len(pool)))]
        rot = int(rng.integers(0, 4))
        hx = (a["sx"] if rot % 2 == 0 else a["sy"]) + 2.0 * a["bleed"]
        hy = (a["sy"] if rot % 2 == 0 else a["sx"]) + 2.0 * a["bleed"]
        jx = float(rng.uniform(-1.0, 1.0)) * max(0.0, 0.5 * (pl["pw"] - hx) - OUTER_CLEAR_MARGIN)
        jy = float(rng.uniform(-1.0, 1.0)) * max(0.0, 0.5 * (pl["ph"] - hy) - OUTER_CLEAR_MARGIN)
        picks.append(dict(a=a, rot=rot, bx=pl["px"] + jx, by=pl["py"] + jy, hx=hx, hy=hy,
                          zs=float(rng.uniform(0.82, 1.10))))

    pts = []
    for p in picks:
        for sx_, sy_ in ((0.0, 0.0), (-1, -1), (1, -1), (1, 1), (-1, 1)):
            pts.append((p["bx"] + sx_ * p["hx"] * 0.5, p["by"] + sy_ * p["hy"] * 0.5))
    PX = np.array([p[0] for p in pts])
    PY = np.array([p[1] for p in pts])
    sl = tr.z <= L.STREET_GRADED_Z
    d_sl = min_dist(PX, PY, tr.x[sl], tr.y[sl])
    d_el = min_dist(PX, PY, tr.x[~sl], tr.y[~sl]) if (~sl).any() else np.full(len(PX), 1e9)
    ok = ((d_sl > ROUTE_CLEAR) & (d_el > ELEV_CLEAR)).reshape(-1, 5).all(axis=1)

    for p, good in zip(picks, ok):
        if not good:
            info["skipped_route"] += 1
            continue
        n = info["buildings"]
        C.instance("City_OuterBldg_%03d" % n, p["a"]["mesh"], (p["bx"], p["by"], L.PAD_Z - 0.06),
                   rot_z=p["rot"] * 0.5 * math.pi, scale=(1.0, 1.0, p["zs"]), coll_name="Props")
        info["buildings"] += 1
        info["by_kind"][p["a"]["kind"]] = info["by_kind"].get(p["a"]["kind"], 0) + 1
    return info


# --------------------------------------------------------------------------
# Distant skyline (outside the street grid)
# --------------------------------------------------------------------------
def build_skyline(tr):
    rng = np.random.default_rng(909)
    arch = skyline_meshes(rng)

    limits = (-L.CITY_FINE[0], L.CITY_FINE[1], -L.CITY_FINE[2], L.CITY_FINE[3])
    n = 0
    xs = np.arange(-SKYLINE_LIMIT, SKYLINE_LIMIT + 1.0, SKYLINE_STEP)
    for x in xs:
        for y in xs:
            if abs(x) < abs(limits[0]) + 60.0 and abs(y) < abs(limits[2]) + 60.0:
                continue                              # inside the street grid: real buildings live there
            if math.hypot(x, y) > SKYLINE_LIMIT:
                continue
            if rng.random() > 0.46:
                continue
            a = arch[int(rng.integers(0, len(arch)))]
            zs = float(rng.uniform(0.75, 1.65))
            rot = float(rng.integers(0, 4)) * 0.5 * math.pi
            C.instance("City_Skyline_%03d" % n, a["mesh"],
                       (float(x) + float(rng.uniform(-25.0, 25.0)),
                        float(y) + float(rng.uniform(-25.0, 25.0)), -0.4),
                       rot_z=rot, scale=(1.0, 1.0, zs), coll_name="Props")
            n += 1
    return dict(skyline=n, archetypes=len(arch))


def build_city(tr):
    info = {}
    info["ground"] = build_ground(tr)
    arch = archetypes()
    info["buildings"] = build_buildings(tr, arch)
    info["outer"] = build_outer(tr, arch)
    info["skyline"] = build_skyline(tr)
    return info
