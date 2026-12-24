"""Independent wheel assemblies: slick tire, 5-spoke centre-lock rim, brake disc and caliper."""
import bpy
import math
from mathutils import Vector, Matrix
from lib import (COL, deg, clamp, lerp, new_mesh, add_bevel, shade, lathe, make_cylinder,
                 make_uv_sphere)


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
    root.empty_display_size = 0.25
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

    # ---- slick tire --------------------------------------------------------
    tire_prof = [
        (h * 0.82, rimR + 0.006), (h * 0.96, rimR + 0.028), (h * 1.00, R - 0.060),
        (h * 0.94, R - 0.016), (h * 0.80, R - 0.002), (h * 0.45, R),
        (0.0, R), (-h * 0.45, R), (-h * 0.80, R - 0.002),
        (-h * 0.94, R - 0.016), (-h * 1.00, R - 0.060), (-h * 0.96, rimR + 0.028),
        (-h * 0.82, rimR + 0.006), (-h * 0.64, rimR - 0.004), (h * 0.64, rimR - 0.004),
    ]
    tire = reg(lathe(f"{name}_Tire", tire_prof, 96, center, A, E1, E2, col_wheel,
                     M["Tire_Rubber"], closed_profile=True, smooth=True, recalc=True))
    shade(tire, 60.0)
    # subtle raised sidewall bead rings
    for sgn in (-1, 1):
        prof = []
        u0 = sgn * h * 0.955
        r0 = rimR + 0.050
        rc = 0.004
        for i in range(10):
            a = 2 * math.pi * i / 10
            prof.append((u0 + rc * math.cos(a) * 0.55, r0 + rc * math.sin(a)))
        bead = reg(lathe(f"{name}_SidewallBead_{'O' if sgn > 0 else 'I'}", prof, 96, center, A, E1, E2,
                         col_wheel, M["Tire_Rubber"], closed_profile=True, smooth=True, recalc=True))

    # ---- rim barrel + polished lip ----------------------------------------
    rem = rimR + 0.001
    barrel_prof = [
        (-h * 0.84, rem - 0.012), (-h * 0.88, rem), (-h * 0.84, rem + 0.012),
        (h * 0.82, rem + 0.012), (h * 0.89, rem + 0.006), (h * 0.91, rem - 0.002),
        (h * 0.82, rem - 0.022), (-h * 0.80, rem - 0.022),
    ]
    barrel = reg(lathe(f"{name}_RimBarrel", barrel_prof, 96, center, A, E1, E2, col_wheel,
                       M["Rim_Silver"], closed_profile=True, smooth=True, recalc=True))
    shade(barrel, 35.0)
    lip_u = h * 0.905
    lip_r = rem + 0.002
    lip_prof = []
    for i in range(12):
        a = 2 * math.pi * i / 12
        lip_prof.append((lip_u + 0.008 * math.cos(a) * 0.7, lip_r + 0.007 * math.sin(a)))
    lip = reg(lathe(f"{name}_RimLip", lip_prof, 96, center, A, E1, E2, col_wheel,
                    M["Rim_Silver_Bright"], closed_profile=True, smooth=True, recalc=True))
    # dark inner barrel wall so you cannot see straight through the car
    inner_prof = [(-h * 0.70, 0.06), (-h * 0.70, rimR - 0.024), (h * 0.42, rimR - 0.024),
                  (h * 0.42, 0.06)]
    inner = reg(lathe(f"{name}_RimBarrel_Back", inner_prof, 64, center, A, E1, E2, col_wheel,
                      M["Rim_Barrel_Dark"], closed_profile=True, smooth=True, recalc=True))

    # ---- five spokes -------------------------------------------------------
    u_front = h * 0.86
    u_back = h * 0.50
    spoke_poly = None
    verts, faces = [], []
    for k in range(5):
        phi = deg(90.0 + k * 72.0)
        er = Vector((0.0, math.cos(phi), math.sin(phi)))
        et = Vector((0.0, -math.sin(phi), math.cos(phi)))
        pts = [
            (-0.036, 0.060), (-0.031, 0.108), (-0.025, 0.165), (-0.039, rimR - 0.018),
            (-0.052, rimR - 0.003), (0.052, rimR - 0.003), (0.039, rimR - 0.018),
            (0.025, 0.165), (0.031, 0.108), (0.036, 0.060),
        ]
        base = len(verts)
        n = len(pts)
        for u, lift in ((u_front, 0.0), (u_back, 0.0)):
            for (t, r) in pts:
                verts.append(center + A * u + er * r + et * t)
        faces.append(tuple(base + i for i in range(n)))
        faces.append(tuple(base + n + i for i in reversed(range(n))))
        for i in range(n):
            j = (i + 1) % n
            faces.append((base + i, base + j, base + n + j, base + n + i))
    spokes = reg(new_mesh(f"{name}_Spokes", verts, faces, col_wheel, M["Rim_Silver"],
                          smooth=True, recalc=True))
    add_bevel(spokes, width=0.007, segments=2, angle=30.0)
    shade(spokes, 36.0)

    # ---- hub + centre lock -------------------------------------------------
    hub_prof = [(h * 0.44, 0.050), (h * 0.44, 0.081), (h * 0.58, 0.084),
                (h * 0.91, 0.080), (h * 0.98, 0.070), (h * 0.98, 0.050), (h * 0.80, 0.034)]
    hub = reg(lathe(f"{name}_Hub", hub_prof, 64, center, A, E1, E2, col_wheel,
                    M["Rim_Silver"], closed_profile=True, smooth=True, recalc=True))
    shade(hub, 40.0)
    # red hexagonal centre-lock nut
    nut = reg(lathe(f"{name}_CenterLockNut",
                    [(h * 0.98, 0.0), (h * 0.98, 0.036), (h * 1.10, 0.036), (h * 1.16, 0.032), (h * 1.16, 0.0)],
                    6, center, A, E1, E2, col_wheel, M["Anodized_Red"], closed_profile=True,
                    smooth=False, recalc=True))
    add_bevel(nut, width=0.004, segments=2, angle=25.0)
    shade(nut, 25.0)
    cap = reg(lathe(f"{name}_CenterLockCap",
                    [(h * 1.155, 0.0), (h * 1.155, 0.022), (h * 1.185, 0.020), (h * 1.185, 0.0)],
                    32, center, A, E1, E2, col_wheel, M["Anodized_Gold"], closed_profile=True,
                    smooth=True, recalc=True))
    shade(cap, 45.0)

    # ---- brake disc + hat + drilled dots -----------------------------------
    disc_r_out = 0.206 if axle_tag == "F" else 0.214
    disc_r_in = 0.096
    disc_u0, disc_u1 = h * 0.18, h * 0.38
    disc = reg(lathe(f"{name}_BrakeDisc", _lathe_ring_profile(disc_u0, disc_u1, disc_r_in, disc_r_out),
                     80, center, A, E1, E2, col_wheel, M["Brake_Disc"], closed_profile=True,
                     smooth=True, recalc=True))
    shade(disc, 35.0)
    hat = reg(lathe(f"{name}_BrakeHat",
                    [(h * 0.30, 0.032), (h * 0.30, 0.092), (h * 0.48, 0.086),
                     (h * 0.72, 0.060), (h * 0.78, 0.044), (h * 0.78, 0.032)],
                    48, center, A, E1, E2, col_wheel, M["Brake_Hat"], closed_profile=True,
                    smooth=True, recalc=True))
    shade(hat, 45.0)
    # drilled holes as dark dots on the outboard face
    hv, hf = [], []
    rings = [(0.125, 10), (0.150, 14), (0.172, 16), (0.192, 18)]
    for rr, cnt in rings:
        for k in range(cnt):
            phi = 2 * math.pi * (k + 0.35 * (rr * 100 % 2)) / cnt
            c = center + A * (disc_u1 + 0.0008) + E1 * (rr * math.cos(phi)) + E2 * (rr * math.sin(phi))
            base = len(hv)
            nseg = 8
            hr = 0.0052
            for ss in (-1, 1):
                for i in range(nseg):
                    a = 2 * math.pi * i / nseg
                    hv.append(c + A * (ss * 0.0008) + E1 * (hr * math.cos(a)) + E2 * (hr * math.sin(a)))
            hf.append(tuple(base + i for i in range(nseg)))
            hf.append(tuple(base + nseg + i for i in reversed(range(nseg))))
            for i in range(nseg):
                j = (i + 1) % nseg
                hf.append((base + i, base + j, base + nseg + j, base + nseg + i))
    holes = reg(new_mesh(f"{name}_BrakeDisc_Drilled", hv, hf, col_wheel, M["Intake_Dark"],
                         smooth=False, recalc=True))

    # ---- brake caliper (red, high-temp) -----------------------------------
    a0, a1 = deg(116.0), deg(154.0)
    r0, r1 = 0.166, 0.222
    cu0, cu1 = h * 0.03, h * 0.44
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
                           M["Brake_Caliper_Red"], smooth=True, recalc=True))
    add_bevel(caliper, width=0.008, segments=2, angle=28.0)
    shade(caliper, 38.0)
    # parent all parts to the root empty so each wheel can be spun/moved as a unit
    for o in made:
        o.parent = root
        o.matrix_parent_inverse = Matrix.Translation(-center)
    return root, made


def build_all_wheels(M):
    specs = [
        ("FL", "L", "F", 0.8450, -1.280, 0.331, 0.331, 0.236, 0.275, "fl"),
        ("FR", "R", "F", 0.8450, -1.280, 0.331, 0.331, 0.236, 0.275, "fr"),
        ("RL", "L", "R", 0.8480, 1.345, 0.340, 0.340, 0.245, 0.315, "rl"),
        ("RR", "R", "R", 0.8480, 1.345, 0.340, 0.340, 0.245, 0.315, "rr"),
    ]
    roots = []
    col_root = COL["wheels"]
    for tag, side, axle, cx, cy, cz, R, rimR, W, colname in specs:
        col_wheel = COL[colname]
        root, made = build_wheel(M, side, axle, cx, cy, cz, R, rimR, W, col_root, col_wheel)
        root.name = f"Wheel_{tag}_Root"
        roots.append(root)
    return roots
