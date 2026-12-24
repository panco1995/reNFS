"""Preview-only scene dressing: flat world colour, one sun, a few cameras, render settings.

None of this is part of the game map (the glTF export drops lights and cameras); it only
exists so the .blend opens on something readable and can be rendered for checking.
"""
import math

import bpy
import numpy as np
from mathutils import Vector

import common as C
import layout as L
import track as T

RENDER_PRESETS = {
    "aerial": "Cam_Aerial",
    "top": "Cam_Top",
    "lagoon": "Cam_AerialLagoon",
    "start": "Cam_StartStraight",
    "sbends": "Cam_SBends",
    "pit": "Cam_Pit",
    "causeway": "Cam_Causeway",
    "loop": "Cam_Loop",
    "villas": "Cam_Villas",
    "corals": "Cam_Corals",
    "shells": "Cam_Shells",
}


def build_world():
    w = bpy.data.worlds.new("Atoll_World")
    w.use_nodes = True
    bg = w.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.46, 0.66, 0.90, 1.0)
    bg.inputs[1].default_value = 0.32
    bpy.context.scene.world = w
    return w


def build_sun():
    sun = bpy.data.lights.new("Sun", "SUN")
    sun.energy = 1.5
    sun.angle = math.radians(2.0)
    ob = bpy.data.objects.new("Sun", sun)
    ob.location = (0.0, 0.0, 400.0)
    ob.rotation_euler = (math.radians(48.0), 0.0, math.radians(35.0))     # from the south-east, ~42 deg up
    C.link(ob, "Sky")
    return ob


def build_cameras(tr):
    """Preview cameras, parked in the Sky collection so the map keeps exactly 8 top-level collections."""
    cams = {}
    sc = bpy.context.scene

    def add(name, loc, look, lens=28.0, ortho=None, clip=40000.0):
        cd = bpy.data.cameras.new(name)
        cd.lens = lens
        cd.clip_start = 0.1
        cd.clip_end = clip
        if ortho:
            cd.type = "ORTHO"
            cd.ortho_scale = ortho
        ob = bpy.data.objects.new(name, cd)
        C.link(ob, "Sky")
        ob.location = loc
        d = Vector(look) - Vector(loc)
        ob.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
        cams[name] = ob
        return ob

    def at(s, lat=0.0, dz=1.2, ahead=60.0):
        dsf = tr.ds * L.SCALE
        p = T.pts(tr, np.array([s / dsf]), lat, dz)[0]
        q = T.pts(tr, np.array([(s + ahead) / dsf]), lat * 0.3, dz - 0.3)[0]
        return tuple(p), tuple(q)

    S = L.SCALE
    p, q = at(tr.s[tr.i_start] * S - 90.0, -1.5, 1.15)
    add("Cam_StartStraight", p, q, lens=24.0)
    p, q = at(470.0, 0.0, 1.4, ahead=90.0)
    add("Cam_SBends", p, q, lens=24.0)
    p, q = at(tr.s[tr.i_start] * S + 120.0, 13.0, 2.6, ahead=70.0)
    add("Cam_Pit", p, q, lens=22.0)
    p, q = at(1130.0, -1.0, 1.5, ahead=120.0)
    add("Cam_Causeway", p, q, lens=24.0)
    p, q = at(1640.0, 1.0, 2.2, ahead=40.0)
    add("Cam_Loop", p, q, lens=20.0)
    add("Cam_Aerial", (-700.0, 900.0, 520.0), (0.0, 0.0, 0.0), lens=24.0, clip=400000.0)
    a, b = (np.asarray(v, dtype=float) for v in L.boardwalk_line())
    mid = 0.5 * (a + b)
    add("Cam_AerialLagoon", (mid[0] + 120.0, mid[1] - 330.0, 130.0), (mid[0], mid[1] - 10.0, 0.0), lens=20.0,
        clip=400000.0)
    add("Cam_Top", (0.0, -0.1, 2500.0), (0.0, 0.0, 0.0), ortho=1750.0, clip=400000.0)
    d = (b - a) / np.linalg.norm(b - a)
    p = a + d * 0.10 * float(np.linalg.norm(b - a))
    q = a + d * 0.40 * float(np.linalg.norm(b - a))
    add("Cam_Villas", (p[0], p[1], 3.4), (q[0], q[1] - 6.0, 1.6), lens=24.0)
    gx, gy = L._bommie_list()[0][0] * S, L._bommie_list()[0][1] * S
    add("Cam_Corals", (gx + 3.0, gy - 17.0, 5.5), (gx, gy, -1.4), lens=28.0)
    sx, sy = L.shell_sites()[0]
    sz = float(L.terrain(sx, sy))
    add("Cam_Shells", (sx + 0.62, sy - 0.95, sz + 0.30), (sx - 0.04, sy + 0.04, sz + 0.05), lens=35.0)
    sc.camera = cams["Cam_StartStraight"]
    return cams


def setup_render(samples=48, res=(1280, 720)):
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
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.exposure = -0.3
    try:
        sc.view_settings.look = "AgX - Medium High Contrast"
    except Exception:
        pass
    sc.render.film_transparent = False
