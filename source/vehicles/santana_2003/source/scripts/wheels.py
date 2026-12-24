"""Santana 2003 wheel assemblies: 195/60 R14 road tires on 6Jx14 steel wheels
with plain 5-spoke silver wheel covers (blank centre caps: no brand logo).

Each wheel is a Wheel_xx_Root empty at the hub centre with 14 mesh parts
parented to it.
"""
import bpy
import math
from mathutils import Vector, Matrix
from lib import (COL, deg, clamp, lerp, new_mesh, add_bevel, shade, lathe, make_cylinder)


def _lathe_ring_profile(u_in, u_out, r_in, r_out):
    return [(u_in, r_in), (u_in, r_out), (u_out, r_out), (u_out, r_in)]


def build_wheel(M, side, axle_tag, cx, cy, cz, R, rimR, W, col_root, col_wheel):
    sx = 1 if side == "L" else -1
    name = f"Wheel_{axle_tag}{side}"
    h = W * 0.5
    center = Vector((sx * cx, cy, cz))
    A = Vector((sx, 0.0, 0.0))
    E1 = Vector((0.0, 1.0, 0.0))
    E2 = Vector((0.0, 0.0, 1.0))

    root = bpy.data.objects.new(f"{name}_Root", None)
    root.empty_display_type = "ARROWS"
    root.empty_display_size = 0.22
    col_root.objects.link(root)
    root.location = center
    root["assembly"] = f"wheel_{axle_tag}{side}"
    root["tire_radius_m"] = R
    root["tire_width_m"] = W

    made = []

    def reg(obj):
        made.append(obj)
        obj["assembly"] = f"wheel_{axle_tag}{side}"
        return obj

    # ---- 195/60 R14 tire with four circumferential grooves ----------------
    prof = [(-h * 0.84, rimR + 0.006), (-h * 0.97, rimR + 0.024), (-h * 1.00, R - 0.072),
            (-h * 0.95, R - 0.020), (-h * 0.88, R - 0.002)]
    for g in (-0.60, -0.22, 0.22, 0.60):
        prof += [(g * h - 0.007, R), (g * h - 0.0035, R - 0.008),
                 (g * h + 0.0035, R - 0.008), (g * h + 0.007, R)]
    prof += [(h * 0.88, R - 0.002), (h * 0.95, R - 0.020), (h * 1.00, R - 0.072),
             (h * 0.97, rimR + 0.024), (h * 0.84, rimR + 0.006),
             (h * 0.66, rimR - 0.004), (-h * 0.66, rimR - 0.004)]
    tire = reg(lathe(f"{name}_Tire", prof, 80, center, A, E1, E2, col_wheel,
                     M["Tire_Rubber"], closed_profile=True, smooth=True, recalc=True))
    shade(tire, 58.0)

    # subtle raised sidewall bead rings
    for sgn in (-1, 1):
        u0 = sgn * h * 0.955
        r0 = rimR + 0.042
        rc = 0.004
        bead_prof = []
        for i in range(10):
            a = 2 * math.pi * i / 10
            bead_prof.append((u0 + rc * math.cos(a) * 0.55, r0 + rc * math.sin(a)))
        reg(lathe(f"{name}_SidewallBead_{'O' if sgn > 0 else 'I'}", bead_prof, 80, center, A,
                  E1, E2, col_wheel, M["Tire_Rubber"], closed_profile=True, smooth=True,
                  recalc=True))

    # ---- steel rim barrel + outer lip --------------------------------------
    rem = rimR + 0.001
    barrel_prof = [
        (-h * 0.84, rem - 0.012), (-h * 0.88, rem), (-h * 0.84, rem + 0.012),
        (h * 0.80, rem + 0.012), (h * 0.87, rem + 0.006), (h * 0.89, rem - 0.002),
        (h * 0.80, rem - 0.020), (-h * 0.80, rem - 0.020),
    ]
    barrel = reg(lathe(f"{name}_RimBarrel", barrel_prof, 80, center, A, E1, E2, col_wheel,
                       M["Rim_Steel"], closed_profile=True, smooth=True, recalc=True))
    shade(barrel, 35.0)
    lip_prof = []
    lip_u = h * 0.882
    lip_r = rem + 0.002
    for i in range(12):
        a = 2 * math.pi * i / 12
        lip_prof.append((lip_u + 0.007 * math.cos(a) * 0.7, lip_r + 0.005 * math.sin(a)))
    reg(lathe(f"{name}_RimLip", lip_prof, 80, center, A, E1, E2, col_wheel,
              M["Rim_Steel"], closed_profile=True, smooth=True, recalc=True))
    inner_prof = [(-h * 0.66, 0.048), (-h * 0.66, rimR - 0.022), (h * 0.40, rimR - 0.022),
                  (h * 0.40, 0.048)]
    reg(lathe(f"{name}_RimBarrel_Back", inner_prof, 56, center, A, E1, E2, col_wheel,
              M["Rim_Barrel_Dark"], closed_profile=True, smooth=True, recalc=True))

    # ---- plain 5-spoke silver wheel cover -----------------------------------
    hub_r = 0.050
    rim_r = rimR - 0.008
    stations = [0.0, 0.20, 0.44, 0.70, 0.88, 1.0]
    sv, sf = [], []
    for k in range(5):
        phi0 = deg(90.0 + k * 72.0)
        base = len(sv)
        ns = len(stations)
        for t in stations:
            phi = phi0 + deg(8.0) * t
            er = Vector((0.0, math.cos(phi), math.sin(phi)))
            et = Vector((0.0, -math.sin(phi), math.cos(phi)))
            r = lerp(hub_r, rim_r, t)
            wt = lerp(0.022, 0.044, t)
            uf = h * lerp(0.60, 0.84, t)
            th = lerp(0.030, 0.018, t)
            for e, u in ((-1, uf), (1, uf), (1, uf - th), (-1, uf - th)):
                sv.append(center + A * u + er * r + et * (e * wt))
        for i in range(ns - 1):
            a = base + i * 4
            b = base + (i + 1) * 4
            for j in range(4):
                j2 = (j + 1) % 4
                sf.append((a + j, a + j2, b + j2, b + j))
        sf.append((base, base + 1, base + 2, base + 3))
        e = base + (ns - 1) * 4
        sf.append((e + 3, e + 2, e + 1, e))
    spokes = reg(new_mesh(f"{name}_Spokes", sv, sf, col_wheel, M["Rim_Silver"],
                          smooth=True, recalc=True))
    add_bevel(spokes, width=0.0040, segments=2, angle=30.0)
    shade(spokes, 36.0)

    # ---- hub, blank centre cap, five lug bolts -----------------------------
    hub_prof = [(h * 0.30, 0.030), (h * 0.30, 0.062), (h * 0.48, 0.068),
                (h * 0.70, 0.064), (h * 0.74, 0.056), (h * 0.74, 0.036),
                (h * 0.58, 0.026)]
    hub = reg(lathe(f"{name}_Hub", hub_prof, 56, center, A, E1, E2, col_wheel,
                    M["Rim_Silver"], closed_profile=True, smooth=True, recalc=True))
    shade(hub, 40.0)
    cap_prof = [(h * 0.735, 0.0), (h * 0.735, 0.034), (h * 0.765, 0.031),
                (h * 0.785, 0.016), (h * 0.790, 0.0)]
    cap = reg(lathe(f"{name}_CenterCap", cap_prof, 44, center, A, E1, E2, col_wheel,
                    M["Rim_Silver_Bright"], closed_profile=True, smooth=True, recalc=True))
    shade(cap, 42.0)

    bv, bf = [], []
    for k in range(5):
        ang = deg(90.0 + k * 72.0 + 36.0)
        er = Vector((0.0, math.cos(ang), math.sin(ang)))
        et = Vector((0.0, -math.sin(ang), math.cos(ang)))
        c = center + A * (h * 0.735) + er * 0.0470
        base = len(bv)
        nseg = 12
        rb = 0.0078
        for u, rr in ((0.0, rb), (0.012, rb * 0.86)):
            for i in range(nseg):
                a = 2 * math.pi * i / nseg
                bv.append(c + A * u + er * (rr * math.cos(a)) + et * (rr * math.sin(a)))
        for i in range(nseg):
            j = (i + 1) % nseg
            bf.append((base + i, base + j, base + nseg + j, base + nseg + i))
        bf.append(tuple(base + nseg + i for i in range(nseg)))
        bf.append(tuple(base + i for i in reversed(range(nseg))))
    bolts = reg(new_mesh(f"{name}_LugBolts", bv, bf, col_wheel, M["Chrome"],
                         smooth=True, recalc=True))
    shade(bolts, 50)

    # ---- brake disc + hat + drilled dots -----------------------------------
    disc_r_out = 0.140 if axle_tag == "F" else 0.128
    disc_r_in = 0.068
    disc_u0, disc_u1 = h * 0.04, h * 0.20
    disc = reg(lathe(f"{name}_BrakeDisc", _lathe_ring_profile(disc_u0, disc_u1, disc_r_in, disc_r_out),
                     64, center, A, E1, E2, col_wheel, M["Brake_Disc"], closed_profile=True,
                     smooth=True, recalc=True))
    shade(disc, 35.0)
    hat = reg(lathe(f"{name}_BrakeHat",
                    [(h * 0.18, 0.024), (h * 0.18, 0.060), (h * 0.34, 0.056),
                     (h * 0.50, 0.040), (h * 0.54, 0.030), (h * 0.54, 0.024)],
                    44, center, A, E1, E2, col_wheel, M["Brake_Hat"], closed_profile=True,
                    smooth=True, recalc=True))
    shade(hat, 45.0)
    hv, hf = [], []
    scale = disc_r_out / 0.140
    rings = [(int(0.082 * 1000 * scale), 10), (int(0.100 * 1000 * scale), 12),
             (int(0.116 * 1000 * scale), 14), (int(0.128 * 1000 * scale), 16)]
    for rr_mm, cnt in rings:
        rr = rr_mm / 1000.0
        for k in range(cnt):
            phi = 2 * math.pi * (k + 0.35 * (rr * 100 % 2)) / cnt
            c = center + A * (disc_u1 + 0.0008) + E1 * (rr * math.cos(phi)) + E2 * (rr * math.sin(phi))
            base = len(hv)
            nseg = 8
            hr = 0.0042
            for ss in (-1, 1):
                for i in range(nseg):
                    a = 2 * math.pi * i / nseg
                    hv.append(c + A * (ss * 0.0008) + E1 * (hr * math.cos(a)) + E2 * (hr * math.sin(a)))
            hf.append(tuple(base + i for i in range(nseg)))
            hf.append(tuple(base + nseg + i for i in reversed(range(nseg))))
            for i in range(nseg):
                j = (i + 1) % nseg
                hf.append((base + i, base + j, base + nseg + j, base + nseg + i))
    reg(new_mesh(f"{name}_BrakeDisc_Drilled", hv, hf, col_wheel, M["Intake_Dark"],
                 smooth=False, recalc=True))

    # ---- brake caliper (grey, monobloc) ------------------------------------
    a0, a1 = deg(112.0), deg(150.0)
    r0, r1 = 0.106, 0.152
    cu0, cu1 = h * 0.0, h * 0.22
    nA = 9
    cv, cf = [], []
    for i in range(nA + 1):
        a = lerp(a0, a1, i / nA)
        er = Vector((0.0, math.cos(a), math.sin(a)))
        for u, r in ((cu0, r0), (cu1, r0), (cu1, r1), (cu0, r1)):
            cv.append(center + A * u + er * r)
    for i in range(nA):
        b, c = i * 4, (i + 1) * 4
        for k in range(4):
            k2 = (k + 1) % 4
            cf.append((b + k, b + k2, c + k2, c + k))
    cf.append((0, 1, 2, 3))
    e = nA * 4
    cf.append((e + 3, e + 2, e + 1, e + 0))
    caliper = reg(new_mesh(f"{name}_BrakeCaliper", cv, cf, col_wheel,
                           M["Brake_Caliper"], smooth=True, recalc=True))
    add_bevel(caliper, width=0.007, segments=2, angle=28.0)
    shade(caliper, 38.0)

    for o in made:
        o.parent = root
        o.matrix_parent_inverse = Matrix.Translation(-center)
    return root, made


def build_all_wheels(M):
    specs = [
        ("FL", "L", "F", 0.7070, -1.393, 0.295, 0.295, 0.178, 0.195, "fl"),
        ("FR", "R", "F", 0.7070, -1.393, 0.295, 0.295, 0.178, 0.195, "fr"),
        ("RL", "L", "R", 0.7110, 1.155, 0.295, 0.295, 0.178, 0.195, "rl"),
        ("RR", "R", "R", 0.7110, 1.155, 0.295, 0.295, 0.178, 0.195, "rr"),
    ]
    roots = []
    col_root = COL["wheels"]
    for tag, side, axle, cx, cy, cz, R, rimR, W, colname in specs:
        col_wheel = COL[colname]
        root, made = build_wheel(M, side, axle, cx, cy, cz, R, rimR, W, col_root, col_wheel)
        root.name = f"Wheel_{tag}_Root"
        roots.append(root)
    return roots
