"""Preview-only scene dressing shared by model maps (world colour, sun, Cycles settings).

None of this is exported to the game (the glTF export drops lights / cameras / world);
it only makes the .blend readable and the preview renders consistent between maps.
Extracted from source/maps/atoll/scripts/scene_setup.py.  Map-specific cameras stay in the
map's own scene_setup.py.
"""
import math

import bpy

import blender_kit as C


def build_world(name="RaceMap_World", color=(0.46, 0.66, 0.90), strength=0.32):
    w = bpy.data.worlds.new(name)
    w.use_nodes = True
    bg = w.node_tree.nodes["Background"]
    bg.inputs[0].default_value = tuple(color) + (1.0,)
    bg.inputs[1].default_value = strength
    bpy.context.scene.world = w
    return w


def build_sun(energy=1.5, angle_deg=2.0, rotation_deg=(48.0, 0.0, 35.0), location=(0.0, 0.0, 400.0)):
    sun = bpy.data.lights.new("Sun", "SUN")
    sun.energy = energy
    sun.angle = math.radians(angle_deg)
    ob = bpy.data.objects.new("Sun", sun)
    ob.location = location
    ob.rotation_euler = tuple(math.radians(a) for a in rotation_deg)
    C.link(ob, "Sky")
    return ob


def setup_render(samples=48, res=(1280, 720), exposure=-0.3, view_transform="AgX"):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    try:
        prefs = bpy.context.preferences.addons["cycles"].preferences
        prefs.compute_device_type = "METAL"
        prefs.get_devices()
        for dv in prefs.devices:
            dv.use = True
        sc.cycles.device = "GPU"
    except Exception as exc:                                   # no Metal device: fall back to CPU
        print("[render] GPU setup failed (%s), using CPU" % exc)
        sc.cycles.device = "CPU"
    sc.cycles.samples = samples
    sc.cycles.use_adaptive_sampling = True
    sc.cycles.adaptive_threshold = 0.03
    sc.cycles.use_denoising = True
    sc.cycles.denoiser = "OPENIMAGEDENOISE"
    sc.cycles.max_bounces = 6
    sc.cycles.diffuse_bounces = 3
    sc.cycles.glossy_bounces = 3
    sc.cycles.transmission_bounces = 4
    sc.cycles.volume_bounces = 0
    sc.cycles.transparent_max_bounces = 8
    sc.cycles.caustics_reflective = False
    sc.cycles.caustics_refractive = False
    sc.cycles.sample_clamp_indirect = 8.0
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.resolution_percentage = 100
    sc.render.image_settings.file_format = "PNG"
    sc.view_settings.view_transform = view_transform
    sc.view_settings.exposure = exposure
