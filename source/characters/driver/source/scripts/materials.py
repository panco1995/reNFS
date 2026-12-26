"""Procedural materials for the driver (Principled BSDF only, no textures).

Same convention as the vehicle assets: flat colours, no external images, no
brand marks.  The exporter flattens these before writing the GLB.
"""
import bpy

from body import MATS

# name: (hex, roughness, metallic)
SPECS = {
    "suit": ("#1E2B45", 0.65, 0.0),        # deep navy race suit
    "suit_light": ("#E4E7EC", 0.60, 0.0),   # shoulder yoke / upper sleeve
    "accent": ("#FF6B1A", 0.55, 0.0),      # belt, cuffs, ankle rings, helmet stripe
    "glove": ("#26292E", 0.70, 0.0),
    "shoe": ("#26292E", 0.55, 0.0),
    "sole": ("#141619", 0.85, 0.0),
    "helmet": ("#E4E7EC", 0.25, 0.0),
    "visor": ("#0D1014", 0.08, 0.0),
    "zip": ("#141619", 0.40, 0.6),
}


def _linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def hex_rgba(h):
    h = h.lstrip("#")
    return tuple(_linear(int(h[i:i + 2], 16) / 255.0) for i in (0, 2, 4)) + (1.0,)


def make_materials(prefix="Driver_"):
    out = []
    for name in MATS:
        hexcol, rough, metal = SPECS[name]
        mat = bpy.data.materials.new(prefix + name)
        mat.use_nodes = True
        bsdf = mat.node_tree.nodes.get("Principled BSDF")
        bsdf.inputs["Base Color"].default_value = hex_rgba(hexcol)
        bsdf.inputs["Roughness"].default_value = rough
        bsdf.inputs["Metallic"].default_value = metal
        mat.diffuse_color = hex_rgba(hexcol)
        out.append(mat)
    return out
