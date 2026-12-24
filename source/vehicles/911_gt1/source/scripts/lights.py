"""Headlights, tail lights and small exterior lighting details."""
import bpy
import math
from mathutils import Vector, Matrix
from lib import (COL, deg, clamp, lerp, new_mesh, add_bevel, shade, make_cylinder,
                 make_uv_sphere, extrude_polygon, polyline_curve, frame_matrix,
                 new_mesh as nm)
from aero import top_hit, rear_patch, front_patch


# ----------------------------------------------------------------------------
# Round headlights in dark oval housings
# ----------------------------------------------------------------------------
def build_headlights(M, bvh):
    col = COL["lights"]
    for sx, side in ((1, "L"), (-1, "R")):
        loc, _ = top_hit(bvh, sx * 0.725, -2.100)
        zc = (loc.z if loc is not None else 0.585) + 0.014
        P = Vector((sx * 0.728, -2.102, zc))
        n = Vector((sx * 0.22, -0.84, 0.50)).normalized()
        F = frame_matrix(P, n, x_hint=(1, 0, 0))

        # dark oval housing base sitting proud of the fender
        ell = [(0.178 * math.cos(2 * math.pi * i / 44), 0.122 * math.sin(2 * math.pi * i / 44))
               for i in range(44)]
        housing = extrude_polygon(f"Headlight_{side}_Housing", ell, -0.065, 0.034, F, col,
                                  M["Trim_Black"], bevel=0.010, segs=2)
        housing["assembly"] = "headlights"
        # chrome bezel ring around the round lamp
        ring = []
        for i in range(48):
            a = 2 * math.pi * i / 48
            ring.append(F @ Vector((0.120 * math.cos(a), 0.082 * math.sin(a), 0.042)))
        bz = polyline_curve(f"Headlight_{side}_Bezel", ring, 0.0095, col, M["Chrome"], cyclic=True)
        bz["assembly"] = "headlights"
        # black inner gasket ring
        ring2 = [F @ Vector((0.113 * math.cos(2 * math.pi * i / 48),
                             0.076 * math.sin(2 * math.pi * i / 48), 0.036)) for i in range(48)]
        polyline_curve(f"Headlight_{side}_Gasket", ring2, 0.0075, col, M["Rubber_Trim"], cyclic=True)

        # chrome reflector bowl
        refl = make_uv_sphere(f"Headlight_{side}_Reflector", (0.113, 0.076, 0.020),
                              F @ Matrix.Translation((0, 0, 0.030)), col, M["Chrome"],
                              segments=36, rings=16)
        refl["assembly"] = "headlights"
        # clear glass lens dome
        lens = make_uv_sphere(f"Headlight_{side}_Lens", (0.117, 0.080, 0.056),
                              F @ Matrix.Translation((0, 0, 0.041)), col, M["Headlight_Lens"],
                              segments=44, rings=22)
        lens["assembly"] = "headlights"
        # twin projectors behind the lens
        for k, (xo, r) in enumerate(((sx * 0.050, 0.031), (-sx * 0.040, 0.025))):
            barrel = make_cylinder(f"Headlight_{side}_ProjectorBarrel_{k + 1}", r, 0.036,
                                   (0, 0, 0), col, M["Chrome"], axis="Z", segments=28,
                                   bevel=0.002)
            barrel.matrix_world = F @ Matrix.Translation((xo, -0.006, 0.056))
            barrel["assembly"] = "headlights"
            emit = make_uv_sphere(f"Headlight_{side}_ProjectorCore_{k + 1}", (r * 0.68, r * 0.68, 0.011),
                                  F @ Matrix.Translation((xo, -0.006, 0.075)), col,
                                  M["Headlight_Emitter"], segments=24, rings=12)
            emit["assembly"] = "headlights"
        # amber indicator capsule at the outer corner of the housing
        ind = make_uv_sphere(f"Headlight_{side}_Indicator", (0.032, 0.017, 0.013),
                             F @ Matrix.Translation((sx * 0.140, -0.044, 0.042)), col,
                             M["Indicator_Amber"], segments=24, rings=12)
        ind["assembly"] = "headlights"


# ----------------------------------------------------------------------------
# Tail lights
# ----------------------------------------------------------------------------
def build_taillights(M, bvh):
    col = COL["lights"]
    for sx, side in ((1, "L"), (-1, "R")):
        rear_patch(bvh, f"Taillight_{side}_Housing", sx * 0.682, 0.538, 0.160, 0.065, 0.006,
                   M["Trim_Black"], col, nu=18, nv=8)
        rear_patch(bvh, f"Taillight_{side}_RedLens", sx * 0.608, 0.538, 0.092, 0.050, 0.0115,
                   M["Tail_Red"], col, nu=14, nv=8)
        rear_patch(bvh, f"Taillight_{side}_AmberLens", sx * 0.772, 0.538, 0.054, 0.050, 0.0115,
                   M["Tail_Amber"], col, nu=10, nv=8)
        for k, dz in enumerate((-0.020, 0.020)):
            rear_patch(bvh, f"Taillight_{side}_LED_{k + 1}", sx * 0.602, 0.538 + dz, 0.062, 0.0062,
                       0.0165, M["Tail_Led"], col, nu=12, nv=3)
        # black divider between red and amber sections
        rear_patch(bvh, f"Taillight_{side}_Divider", sx * 0.709, 0.538, 0.008, 0.054, 0.0155,
                   M["Trim_Black"], col, nu=4, nv=7)
    # small central high-intensity rain light on the valance
    rear_patch(bvh, "Rear_RainLight_Housing", 0.0, 0.352, 0.060, 0.022, 0.010,
               M["Trim_Black"], COL["diffuser"], nu=10, nv=4)
    rear_patch(bvh, "Rear_RainLight_Lens", 0.0, 0.352, 0.045, 0.012, 0.014,
               M["Tail_Red"], COL["diffuser"], nu=10, nv=4)
