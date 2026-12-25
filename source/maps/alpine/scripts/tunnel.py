"""Alpine tunnels: rock cap + headwall, concrete liner, portal frames and ceiling lamps.

The route dives under two rock ridges (layout.TUNNELS).  The heightfield carries the
full ridge over the span; terrain.py cuts a slot through it over the road corridor.
This script builds everything the driver sees:

  - Tunnel_Cap / Tunnel_Headwalls : the rock ridge surface over the cut slot (built on
                    the same layout.terrain height field, +0.25 m over the overlap so
                    it meets the terrain beside the slot) and the vertical rock faces at
                    the two ends with the tunnel arch cut out (the mud-covered edges sit
                    behind the concrete portal frame).  Material Terrain_Rock with the
                    masks vertex colour (rock = 1) so Godot's terrain shader textures it
                    like the rest of the mountains.
  - Tunnel_Liner  : the inner concrete arch shell (walls + elliptical crown), swept along
                    the route between the two portal planes.  Faces point inwards.
  - Tunnel_Portals: the concrete portal frame at each mouth, a flat ring between the
                    opening outline and an outer arch, with a darker reveal band around
                    the opening (double-sided so it reads from inside too).
  - Tunnel_Lamps  : a row of emissive ceiling lamps every ~14 m on both sides of the crown.

The guardrails (Barrier_Guardrail / COL_Barrier) run straight through the tunnel, so the
car collision inside the tunnel is unchanged; COL_Terrain has the corridor cut away.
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
import track_kit as K  # noqa: E402

import layout as L  # noqa: E402

SPRING = 3.0        # m, height of the wall springline above the road plane
ARCH_SEGS = 10      # segments over the elliptical arch
LAMP_STEP = 14.0    # m between ceiling lamps along the span
LAMP_LAT = 3.6      # m, lateral offset of the two lamp rows on the arch
CAP_LIFT = 0.25     # m, the rock cap sits this much above the terrain height field
CAP_DEPTH = 0.25    # m, the headwall sits this far behind the portal frame plane


def _profile(w, spring, rise, bottom, n=ARCH_SEGS):
    """Cross-section (lat, dz): left foot -> left spring -> arch -> right spring -> right foot."""
    lat = [-w, -w]
    dz = [bottom, spring]
    for k in range(1, n):
        th = math.pi * (1.0 - k / float(n))
        lat.append(w * math.cos(th))
        dz.append(spring + rise * math.sin(th))
    lat += [w, w]
    dz += [spring, bottom]
    return np.array(lat, dtype=np.float64), np.array(dz, dtype=np.float64)


def _frame_matrix_at(tr, s, lat, dz):
    """matrix_at for real arc length s with lateral / height offset (real m)."""
    dsf = tr.ds * L.SCALE
    return K.matrix_at(tr, s / dsf, lat, dz)


def _samples(tr, s_a, s_b, step=2.0):
    """Fractional sample indices covering real-metre arc length [s_a, s_b]."""
    dsf = tr.ds * L.SCALE
    m = max(2, int(round((s_b - s_a) / step)) + 2)
    return np.linspace(s_a / dsf, s_b / dsf, m)


def _ring_quads(mb, M, inner, outer, out_sign, mat, both_sides=True):
    """Quad ring between two equal-length local (lat, dz) profiles at local x = 0."""
    from mathutils import Vector
    n = len(inner[0])
    for i in range(n - 1):
        p0 = Vector((0.0, inner[0][i], inner[1][i]))
        p1 = Vector((0.0, inner[0][i + 1], inner[1][i + 1]))
        p2 = Vector((0.0, outer[0][i + 1], outer[1][i + 1]))
        p3 = Vector((0.0, outer[0][i], outer[1][i]))
        nrm = (p1 - p0).cross(p2 - p0)
        quad = [M @ p for p in (p0, p1, p2, p3)]
        if nrm.x * out_sign < 0.0:
            quad = quad[::-1]
        mb.add([tuple(q) for q in quad], [(0, 1, 2, 3)], mat=mat)
        if both_sides:
            mb.add([tuple(q) for q in quad[::-1]], [(0, 1, 2, 3)], mat=mat)


def _portal(tr, s, out_sign, mb, mat_dark, mat_light):
    """Portal frame at real arc length s; out_sign -1 = faces the approach side."""
    W = L.TUNNEL_WALL
    rise = L.TUNNEL_ROOF - SPRING
    inner = _profile(W, SPRING, rise, -0.9)
    mid = _profile(W * 1.16, SPRING, rise * 1.20, -0.9)
    outer = _profile(W * 1.64, SPRING + 0.1, rise * 2.12, -1.3)
    M = _frame_matrix_at(tr, s, 0.0, 0.0)
    _ring_quads(mb, M, inner, mid, out_sign, mat_dark)      # dark reveal around the opening
    _ring_quads(mb, M, mid, outer, out_sign, mat_light)     # concrete apron


def _cap_grid(tr, s0, s1, half):
    """Rock surface over the cut corridor: tensor grid on the layout terrain height field."""
    fs = _samples(tr, s0, s1, 2.5)
    lats = np.linspace(-half, half, int(round(2.0 * half / 1.6)) + 1)
    lat_g = np.tile(lats[None, :], (len(fs), 1))
    P = K.pts(tr, fs, lat_g, 0.0)
    X, Y = P[..., 0], P[..., 1]
    # terrain_base (not terrain): near a portal the nearest track sample can round to
    # just outside the span, where terrain() is graded down to the road - that would
    # pull the first cap row to road level and turn the cap edge into a 30 m wall
    # across the tunnel mouth.
    Z = np.asarray(L.terrain_base(X, Y), dtype=np.float64) + CAP_LIFT
    P[..., 2] = Z
    ns, nl = Z.shape
    j = np.arange(ns - 1)[:, None]
    i = np.arange(nl - 1)[None, :]
    a = (j * nl + i).reshape(-1)
    # ribbon orientation (forward, then left): normals up
    F = np.stack([a, a + nl, a + nl + 1, a + 1], axis=1)
    V = P.reshape(-1, 3)
    masks = np.zeros((V.shape[0], 4), dtype=np.float32)
    masks[:, 0] = 1.0
    masks[:, 3] = 1.0
    return V, F, masks


def _headwall(tr, s, out_sign, half):
    """Vertical rock face at arc length s with the tunnel arch cut out (jagged rim hidden
    by the concrete portal frame)."""
    dsf = tr.ds * L.SCALE
    fr = K.frame(tr, np.array([s / dsf]))
    x0, y0, z0 = float(fr["x"][0]), float(fr["y"][0]), float(fr["z"][0])
    nx, ny = float(fr["nx"][0]), float(fr["ny"][0])
    tx, ty = float(fr["tx"][0]), float(fr["ty"][0])
    lats = np.linspace(-half, half, int(round(2.0 * half / 1.4)) + 1)
    nl = len(lats)
    rows = 13
    xs = x0 + nx * lats
    ys = y0 + ny * lats
    top = np.asarray(L.terrain_base(xs, ys), dtype=np.float64) + CAP_LIFT
    bottom = z0 - 1.4
    V = []
    for r in range(rows):                       # r = 0 bottom .. rows-1 top
        u = r / float(rows - 1)
        zz = bottom + u * (top - bottom)
        for i in range(nl):
            V.append((xs[i], ys[i], zz[i]))
    V = np.array(V, dtype=np.float64)
    W = L.TUNNEL_WALL * 1.14
    rise = (L.TUNNEL_ROOF - SPRING) * 1.16
    faces = []
    desired = np.array([tx * out_sign, ty * out_sign, 0.0])
    for r in range(rows - 1):
        for i in range(nl - 1):
            a = r * nl + i
            q = [a, a + 1, a + nl + 1, a + nl]
            pts = V[q]
            c = pts.mean(axis=0)
            lat_c = (c[0] - x0) * nx + (c[1] - y0) * ny
            z_c = c[2] - z0
            if abs(lat_c) < W:
                arch = SPRING + rise * math.sqrt(max(0.0, 1.0 - (lat_c / W) ** 2))
                if z_c < arch:
                    continue                    # inside the tunnel opening
            nrm = np.cross(pts[1] - pts[0], pts[2] - pts[0])
            if nrm @ desired < 0.0:
                q = q[::-1]
            faces.append(q)
    # both sides as two separate shells (own vertices per side) so the mesh stays
    # manifold - sharing vertices between a face and its reversed twin makes the glTF
    # exporter drop/fix geometry ("mesh is not valid").
    n = len(V)
    F = np.vstack([np.array(faces, dtype=np.int64),
                   np.array(faces, dtype=np.int64)[:, ::-1] + n])
    V2 = np.vstack([V, V])
    masks = np.zeros((2 * n, 4), dtype=np.float32)
    masks[:, 0] = 1.0
    masks[:, 3] = 1.0
    return V2, F, masks


def build_tunnels(tr):
    mats = {
        "concrete": P.material("Tunnel_Concrete"),
        "dark": P.material("Tunnel_Concrete_Dark"),
        "portal": P.material("Tunnel_Portal"),
        "lamp": P.material("Tunnel_Lamp"),
        "rock": P.material("Terrain_Rock"),
    }
    W = L.TUNNEL_WALL
    spring = SPRING
    rise = L.TUNNEL_ROOF - spring
    rib = K.Rib()
    mb_por = C.MB()
    mb_lamp = C.MB()
    cap_V, cap_F, cap_A = [], [], []
    head_V, head_F, head_A = [], [], []
    cap_off = 0
    head_off = 0
    lamp_count = 0
    stats = []
    for t in L.TUNNELS:
        s0, s1 = float(t["s0"]), float(t["s1"])
        fa, fb = s0 - L.TUNNEL_COLLAR, s1 + L.TUNNEL_COLLAR
        f = _samples(tr, fa, fb, 2.0)
        lat_prof, dz_prof = _profile(W, spring, rise, -0.9)
        rib.add(K.ribbon(tr, f, lat_prof, dz_prof), 0)
        # entry portal faces the approach (-s), exit portal faces +s
        _portal(tr, fa, -1.0, mb_por, 1, 2)
        _portal(tr, fb, 1.0, mb_por, 1, 2)
        # rock cap over the corridor slot (includes the collar span)
        V, F, A = _cap_grid(tr, fa, fb, L.TUNNEL_CAP_HALF)
        cap_V.append(V); cap_F.append(F + cap_off); cap_A.append(A)
        cap_off += len(V)
        # rock headwalls just behind the portal planes
        for s_h, out_sign in ((fa + CAP_DEPTH, -1.0), (fb - CAP_DEPTH, 1.0)):
            V, F, A = _headwall(tr, s_h, out_sign, L.TUNNEL_CAP_HALF)
            head_V.append(V); head_F.append(F + head_off); head_A.append(A)
            head_off += len(V)
        # ceiling lamps (two rows on the arch)
        tunnel_lamps = 0
        s = s0 + 7.0
        while s <= s1 - 7.0:
            for lat in (-LAMP_LAT, LAMP_LAT):
                sin_th = math.sqrt(max(0.0, 1.0 - (abs(lat) / W) ** 2))
                dz = spring + rise * sin_th - 0.10
                mb_lamp.box((0.0, 0.0, 0.0), (1.1, 0.16, 0.06), mat=0,
                            matrix=_frame_matrix_at(tr, s, lat, dz))
                lamp_count += 1
                tunnel_lamps += 1
            s += LAMP_STEP
        stats.append(dict(name=t["name"], s0=s0, s1=s1, length=round(s1 - s0, 1),
                          peak=float(t["peak"]), lamps=tunnel_lamps))

    def _mesh(name, Vs, Fs, As, mats):
        V = np.vstack(Vs); F = np.vstack(Fs); A = np.vstack(As)
        return C.make_mesh(name, V, F, "Props", mats=mats, attrs={"masks": A},
                           smooth=True, sharp_angle=45)

    cap = _mesh("Tunnel_Cap", cap_V, cap_F, cap_A, [mats["rock"]])
    heads = _mesh("Tunnel_Headwalls", head_V, head_F, head_A, [mats["rock"]])
    liner = rib.build("Tunnel_Liner", "Props", [mats["concrete"]], sharp_angle=45)
    portals = mb_por.build("Tunnel_Portals", "Props",
                           [mats["concrete"], mats["dark"], mats["portal"]], sharp_angle=40)
    lamps = mb_lamp.build("Tunnel_Lamps", "Props", [mats["lamp"]])
    return dict(liner=liner, portals=portals, lamps=lamps, cap=cap, heads=heads,
                stats=stats, lamps_count=lamp_count, wall_half=W, roof_clear=L.TUNNEL_ROOF,
                collar=L.TUNNEL_COLLAR)
