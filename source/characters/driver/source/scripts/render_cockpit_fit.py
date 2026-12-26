"""Render the seated driver inside every cockpit (verification images).

For each car the vehicle .blend is opened, the driver is appended and posed by
poses.py, and the exterior (body shell, glass, wheels, chassis) plus every
interior part that sits outboard of the driver is hidden, so the seat, the
wheel, the dashboard and the footwell can be seen from the car's left side.

Writes into source/characters/driver/renders/:
    cockpit_<car>_side.png      side elevation, driver in the seat
    cockpit_<car>_quarter.png   front-left three-quarter view

Run:
  /Applications/Blender.app/Contents/MacOS/Blender -b --python \
      source/characters/driver/source/scripts/render_cockpit_fit.py [-- car ...]
"""
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import poses          # noqa: E402
import verify_fit     # noqa: E402

OUT_DIR = os.path.abspath(os.path.join(HERE, "..", "..", "renders"))
RES = (1600, 900)
SAMPLES = 48
KEEP_PREFIXES = ("Interior_",)
GEOMETRY = ("MESH", "CURVE", "SURFACE", "FONT", "META")
OUTBOARD = 0.22        # hide interior parts whose centre is this far outboard of the seat


def hide_exterior(seat_x):
    hidden = []
    for o in bpy.data.objects:
        if o.type not in GEOMETRY or o.name.startswith("Driver_"):
            continue
        if o.users_collection and any(c.name == "STUDIO" for c in o.users_collection):
            continue
        if o.name.startswith(KEEP_PREFIXES):
            cs = [o.matrix_world @ Vector(c) for c in o.bound_box]
            cx = sum(c.x for c in cs) / len(cs)
            if cx > seat_x + OUTBOARD:
                o.hide_render = True
                hidden.append(o.name)
            continue
        o.hide_render = True
        hidden.append(o.name)
    return hidden


def setup_render(sc):
    sc.render.engine = "CYCLES"
    sc.cycles.samples = SAMPLES
    sc.cycles.use_denoising = True
    sc.render.resolution_x, sc.render.resolution_y = RES
    sc.render.resolution_percentage = 100
    sc.render.image_settings.file_format = "PNG"
    sc.render.film_transparent = False
    if sc.world is None:
        sc.world = bpy.data.worlds.new("World")
    if not any(o.type == "LIGHT" for o in bpy.data.objects):
        sun = bpy.data.lights.new("Sun", "SUN")
        sun.energy = 3.0
        so = bpy.data.objects.new("Sun", sun)
        sc.collection.objects.link(so)
        so.rotation_euler = (0.9, 0.0, 1.2)


def shoot(sc, target, offset, path, lens=45.0):
    cam = bpy.data.cameras.new("FitCam")
    cam.lens = lens
    cam.sensor_width = 36.0
    cam.clip_start = 0.05
    cam.clip_end = 100.0
    obj = bpy.data.objects.new("FitCam", cam)
    sc.collection.objects.link(obj)
    obj.location = target + Vector(offset)
    obj.rotation_euler = (target - obj.location).to_track_quat("-Z", "Y").to_euler()
    sc.camera = obj
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(obj)
    print(f"[RENDER] {os.path.relpath(path, os.path.dirname(OUT_DIR))}")


def render_car(key):
    geom = poses.read_cockpit(key)
    sc = bpy.context.scene
    objs = verify_fit.append_driver()
    rig = objs["Driver_Rig"]
    mats, info = poses.solve_pose(geom)
    poses.apply_pose(rig, mats)
    bpy.context.view_layer.update()

    dg = bpy.context.evaluated_depsgraph_get()
    lo = [1e9] * 3
    hi = [-1e9] * 3
    for name in ("Driver_Body", "Driver_Helmet"):
        ev = objs[name].evaluated_get(dg)
        me = ev.to_mesh()
        for v in me.vertices:
            p = objs[name].matrix_world @ v.co
            for i in range(3):
                lo[i] = min(lo[i], p[i])
                hi[i] = max(hi[i], p[i])
        ev.to_mesh_clear()
    centre = Vector([(lo[i] + hi[i]) * 0.5 for i in range(3)])

    hidden = hide_exterior(geom["seat_x"])
    print(f"[RENDER] {key}: 隐藏 {len(hidden)} 个外部/外侧部件")
    setup_render(sc)

    os.makedirs(OUT_DIR, exist_ok=True)
    # side elevation: aim a little towards the wheel / footwell
    side_target = centre + Vector((0.0, -0.15, -0.10))
    shoot(sc, side_target, (3.30, -0.20, 0.30),
          os.path.join(OUT_DIR, f"cockpit_{key}_side.png"))
    # front-left three-quarter view: aim at the body centre so the helmet fits
    quarter_target = centre + Vector((0.0, -0.10, 0.0))
    shoot(sc, quarter_target, (1.65, -2.25, 1.00),
          os.path.join(OUT_DIR, f"cockpit_{key}_quarter.png"), lens=40.0)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    keys = argv or [k for k, _ in poses.CARS]
    for key in keys:
        render_car(key)


if __name__ == "__main__":
    main()
