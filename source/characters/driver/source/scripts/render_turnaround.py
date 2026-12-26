"""Render the rest A-pose turnaround (FRONT / SIDE / BACK) of Driver.blend.

Run:
  /Applications/Blender.app/Contents/MacOS/Blender -b --python \
      source/characters/driver/source/scripts/render_turnaround.py
"""
import bpy
import math
import os

HERE = os.path.dirname(os.path.abspath(__file__))
SOURCE_DIR = os.path.dirname(HERE)
ASSET_DIR = os.path.dirname(SOURCE_DIR)
BLEND_PATH = os.path.join(SOURCE_DIR, "Driver.blend")
OUT_DIR = os.path.join(ASSET_DIR, "renders")

VIEWS = (
    ("FRONT", (0.0, -5.0, 0.88), (90.0, 0.0, 0.0)),
    ("SIDE", (5.0, 0.0, 0.88), (90.0, 0.0, 90.0)),
    ("BACK", (0.0, 5.0, 0.88), (90.0, 0.0, 180.0)),
)

bpy.ops.wm.open_mainfile(filepath=BLEND_PATH)
sc = bpy.context.scene
sc.render.engine = "CYCLES"
sc.cycles.device = "CPU"
sc.cycles.samples = 48
sc.cycles.use_denoising = True
sc.render.resolution_x = 800
sc.render.resolution_y = 1200
sc.render.image_settings.file_format = "PNG"
sc.view_settings.view_transform = "Standard"

world = bpy.data.worlds.new("Turnaround")
world.use_nodes = True
bg = world.node_tree.nodes["Background"]
bg.inputs[0].default_value = (0.85, 0.85, 0.85, 1.0)
bg.inputs[1].default_value = 1.0
sc.world = world

sun = bpy.data.lights.new("Key", "SUN")
sun.energy = 2.2
sun.angle = math.radians(20.0)
sun_obj = bpy.data.objects.new("Key", sun)
sc.collection.objects.link(sun_obj)
sun_obj.rotation_euler = (math.radians(55.0), 0.0, math.radians(35.0))

cam = bpy.data.cameras.new("Ortho")
cam.type = "ORTHO"
cam.ortho_scale = 1.95
cam_obj = bpy.data.objects.new("Ortho", cam)
sc.collection.objects.link(cam_obj)
sc.camera = cam_obj

for label, loc, rot in VIEWS:
    cam_obj.location = loc
    cam_obj.rotation_euler = tuple(math.radians(a) for a in rot)
    # keep the key light in front of the camera for every view
    sun_obj.rotation_euler = (math.radians(55.0), 0.0, math.radians(rot[2] + 35.0))
    sc.render.filepath = os.path.join(OUT_DIR, f"turnaround_{label.lower()}.png")
    bpy.ops.render.render(write_still=True)
    print("RENDERED", sc.render.filepath)
