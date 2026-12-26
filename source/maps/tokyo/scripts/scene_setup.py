"""Preview-only scene dressing for the tokyo night city map: night world, moon sun,
preview cameras.

None of this is exported to the game (the glTF export drops lights and cameras); it only
makes the .blend readable and the preview renders hint at the night look (the real night
lighting is the emissive City_* palette + Godot glow).
"""
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Vector

_LIB = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "lib"))
if _LIB not in sys.path:
    sys.path.insert(0, _LIB)

import blender_kit as C  # noqa: E402
import scene_kit  # noqa: E402
import track_kit as K  # noqa: E402

import layout as L  # noqa: E402

RENDER_PRESETS = {
    "aerial": "Cam_Aerial",
    "top": "Cam_Top",
    "start": "Cam_Start",
    "express": "Cam_Express",
    "tower": "Cam_Tower",
    "street": "Cam_Street",
}


def build_world():
    """Night sky: deep blue with a faint city glow."""
    return scene_kit.build_world("Tokyo_World", color=(0.030, 0.040, 0.080), strength=0.38)


def build_sun():
    """Cool moon light (preview only): low fill so the emissive city reads."""
    return scene_kit.build_sun(energy=0.32, angle_deg=1.6, rotation_deg=(58.0, 0.0, -145.0),
                               location=(0.0, 0.0, 600.0))


def build_cameras(tr):
    """Preview cameras, parked in the Sky collection so the map keeps exactly 8 top-level collections."""
    cams = {}
    sc = bpy.context.scene

    def add(name, loc, look, lens=26.0, ortho=None, clip=60000.0):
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

    def at(s_m, lat=0.0, dz=1.2, ahead=60.0):
        dsf = tr.ds * L.SCALE
        f0 = (s_m / dsf) % tr.n
        f1 = ((s_m + ahead) / dsf) % tr.n
        p = K.pts(tr, np.array([f0]), lat, dz)[0]
        q = K.pts(tr, np.array([f1]), lat * 0.3, dz - 0.3)[0]
        return tuple(p), tuple(q)

    S = L.SCALE
    s0 = tr.s[tr.i_start] * S
    p, q = at(s0 - 34.0, -1.4, 1.15, ahead=95.0)
    add("Cam_Start", p, q, lens=22.0)
    # on the elevated expressway deck: the south-bound straight on x = 560
    ie = int(np.argmin(np.abs(tr.s * S - 2560.0)))
    p, q = at(tr.s[ie] * S - 45.0, 0.0, 1.5, ahead=110.0)
    add("Cam_Express", p, q, lens=22.0)
    # Tokyo Tower seen from the street east of the block (looking west-north-west)
    add("Cam_Tower", (-120.0, -150.0, 2.2), (-210.0, -70.0, 62.0), lens=24.0)
    # a non-route intersection with lamps, signals and shopfronts
    add("Cam_Street", (-280.0, 40.0, 1.9), (-140.0, 150.0, 6.0), lens=22.0)
    add("Cam_Aerial", (-1150.0, -1450.0, 520.0), (0.0, -80.0, 20.0), lens=24.0, clip=400000.0)
    add("Cam_Top", (0.0, 0.0, 2600.0), (0.0, 0.0, 0.0), ortho=1900.0, clip=400000.0)
    sc.camera = cams["Cam_Start"]
    return cams


def setup_render(samples=48, res=(1280, 720)):
    scene_kit.setup_render(samples=samples, res=res, exposure=0.7)
