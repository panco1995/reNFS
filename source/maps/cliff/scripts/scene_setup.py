"""Preview-only scene dressing for the cliff map: world colour, one sun, preview cameras.

None of this is exported to the game (the glTF export drops lights and cameras); it only
makes the .blend readable and the preview renders consistent with the other maps.
"""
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
    "climb": "Cam_Climb",
    "hairpin": "Cam_Hairpin",
    "lookout": "Cam_Lookout",
}


def build_world():
    return scene_kit.build_world("Cliff_World", color=(0.36, 0.58, 0.86), strength=0.40)


def build_sun():
    """Coastal afternoon sun from the south (over the sea), ~50 deg up (preview lighting)."""
    return scene_kit.build_sun(energy=1.7, angle_deg=1.4, rotation_deg=(50.0, 0.0, 18.0),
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

    def clamp_f(f):
        return float(np.clip(f, 0.5, tr.n - 1.5))

    def at(s_m, lat=0.0, dz=1.2, ahead=60.0):
        dsf = tr.ds * L.SCALE
        f0 = clamp_f(s_m / dsf)
        f1 = clamp_f((s_m + ahead) / dsf)
        p = K.pts(tr, np.array([f0]), lat, dz)[0]
        q = K.pts(tr, np.array([f1]), lat * 0.3, dz - 0.3)[0]
        return tuple(p), tuple(q)

    S = L.SCALE
    s0 = tr.s[tr.i_start] * S
    p, q = at(s0 - 30.0, -1.2, 1.15, ahead=90.0)
    add("Cam_Start", p, q, lens=22.0)
    g = tr.grade()
    ic = int(np.argmax(g))
    p, q = at(tr.s[ic] * S - 60.0, 0.9, 1.5, ahead=120.0)
    add("Cam_Climb", p, q, lens=22.0)
    ik = int(np.argmax(np.abs(tr.kappa)))
    p, q = at(tr.s[ik] * S - 34.0, 0.0, 1.9, ahead=50.0)
    add("Cam_Hairpin", p, q, lens=22.0)
    it = int(np.argmax(tr.z))
    p, q = at(tr.s[it] * S - 55.0, 0.0, 2.0, ahead=110.0)
    add("Cam_Lookout", p, q, lens=22.0)
    add("Cam_Aerial", (-980.0, -1650.0, 470.0), (-60.0, -430.0, 70.0), lens=24.0, clip=400000.0)
    add("Cam_Top", (0.0, -400.0, 2500.0), (0.0, -400.0, 60.0), ortho=1550.0, clip=400000.0)
    sc.camera = cams["Cam_Start"]
    return cams


def setup_render(samples=48, res=(1280, 720)):
    scene_kit.setup_render(samples=samples, res=res, exposure=-0.3)
