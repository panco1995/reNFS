"""Cyclorama studio, softbox lighting and the four delivery cameras (Santana 2003 asset)."""
import bpy
import math
from mathutils import Vector, Matrix
from lib import COL, lathe, ensure_outward, add_light, camera_matrix, new_mesh


def build_studio(M):
    col = COL["studio"]
    # --- seamless round cyclorama bowl -------------------------------------
    # profile (z, radius): flat floor, curved cove, tall wall all around
    prof = [(0.0, 0.0), (0.0, 8.5), (0.02, 11.5), (0.28, 14.0), (1.25, 16.0),
            (3.4, 17.5), (6.8, 18.6), (11.5, 19.1), (18.0, 19.3)]
    cyc = lathe("STUDIO_Cyclorama", prof, 96, (0, 0, 0), (0, 0, 1), (1, 0, 0), (0, 1, 0),
                col, M["Studio_Cyclorama"], closed_profile=False, smooth=True, recalc=False)
    ensure_outward(cyc, lambda c: Vector((-c.x, -c.y, 0.8 + c.z * 0.1)))
    cyc.data.set_sharp_from_angle(angle=math.radians(80))

    # --- world ambient ------------------------------------------------------
    world = bpy.data.worlds.new("STUDIO_World")
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.58, 0.60, 0.64, 1.0)
    bg.inputs["Strength"].default_value = 0.46
    bpy.context.scene.world = world

    # --- large softboxes ----------------------------------------------------
    warm = (1.0, 0.965, 0.925)
    cool = (0.88, 0.94, 1.0)
    neutral = (1.0, 1.0, 1.0)
    add_light("STUDIO_Softbox_Key", "AREA", (-5.2, -5.6, 5.8), (0.0, -0.5, 0.42), 980,
              5.6, col, color=warm, size_y=3.4)
    add_light("STUDIO_Softbox_Fill", "AREA", (5.6, -3.2, 3.4), (0.0, 0.0, 0.48), 380,
              4.8, col, color=cool, size_y=3.2)
    add_light("STUDIO_Softbox_Rim", "AREA", (2.8, 6.6, 5.4), (0.0, 0.5, 0.55), 900,
              5.2, col, color=neutral, size_y=3.2)
    add_light("STUDIO_Strip_Left", "AREA", (-5.4, 1.2, 2.5), (0.0, 0.0, 0.52), 220,
              0.9, col, color=cool, size_y=5.0)
    add_light("STUDIO_Strip_Right", "AREA", (5.2, 0.2, 2.4), (0.0, 0.0, 0.52), 220,
              0.9, col, color=warm, size_y=4.6)
    add_light("STUDIO_Strip_Roof", "AREA", (0.0, 0.1, 7.0), (0.0, 0.0, 0.5), 340,
              4.8, col, color=neutral, size_y=2.0)

    # --- cameras ------------------------------------------------------------
    scene = bpy.context.scene

    def make_cam(name, loc, target, lens=85.0, ortho=None, res=(1600, 1000), up=(0, 0, 1)):
        cd = bpy.data.cameras.new(name)
        cd.lens = lens
        cd.sensor_width = 36.0
        if ortho:
            cd.type = "ORTHO"
            cd.ortho_scale = ortho
        cd.clip_start = 0.05
        cd.clip_end = 120.0
        ob = bpy.data.objects.new(name, cd)
        col.objects.link(ob)
        ob.matrix_world = camera_matrix(loc, target, up)
        ob["res_x"], ob["res_y"] = res
        return ob

    cams = {}
    cams["front34"] = make_cam("CAM_01_Front34", (-6.55, -9.05, 3.85), (0.0, -0.06, 0.68),
                               lens=85.0, res=(1600, 1000))
    cams["rear34"] = make_cam("CAM_02_Rear34", (6.35, 9.25, 3.90), (0.0, 0.10, 0.70),
                              lens=85.0, res=(1600, 1000))
    cams["side"] = make_cam("CAM_03_SideOrtho", (-12.0, 0.0, 0.72), (0.0, 0.0, 0.72),
                            ortho=5.10, res=(1800, 760), up=(0, 0, 1))
    # landscape top view: car length runs along image X, nose pointing right
    cams["top"] = make_cam("CAM_04_TopOrtho", (0.0, 0.0, 12.0), (0.0, 0.0, 0.0),
                           ortho=5.10, res=(1800, 1000), up=(1, 0, 0))
    scene.camera = cams["front34"]
    return cams


def _configure_gpu(scene):
    """Use Cycles Metal on Apple Silicon when available, otherwise CPU."""
    try:
        prefs = bpy.context.preferences.addons["cycles"].preferences
        prefs.compute_device_type = "METAL"
        prefs.get_devices()
        metal = [d for d in prefs.devices if d.type == "METAL"]
        if metal:
            for d in prefs.devices:
                d.use = (d.type == "METAL")
            scene.cycles.device = "GPU"
            print("Cycles device: GPU / METAL", [d.name for d in metal])
            return True
    except Exception as e:
        print("Metal GPU setup skipped:", e)
    scene.cycles.device = "CPU"
    print("Cycles device: CPU")
    return False


def setup_cycles(samples=96, res_scale=1.0):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    _configure_gpu(scene)
    scene.cycles.samples = samples
    scene.cycles.use_adaptive_sampling = True
    scene.cycles.adaptive_threshold = 0.015
    scene.cycles.use_denoising = True
    try:
        scene.cycles.denoiser = "OPENIMAGEDENOISE"
    except Exception:
        pass
    scene.cycles.max_bounces = 8
    scene.cycles.diffuse_bounces = 4
    scene.cycles.glossy_bounces = 4
    scene.cycles.transmission_bounces = 6
    scene.cycles.transparent_max_bounces = 8
    scene.cycles.caustics_reflective = False
    scene.cycles.caustics_refractive = False
    scene.render.film_transparent = False
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    scene.render.image_settings.color_depth = "8"
    scene.render.resolution_percentage = int(round(100 * res_scale))
    scene.view_settings.view_transform = "AgX"
    try:
        scene.view_settings.look = "AgX - Medium High Contrast"
    except Exception:
        try:
            scene.view_settings.look = "Medium High Contrast"
        except Exception:
            pass
    scene.view_settings.exposure = -0.05
    scene.render.fps = 24


def render_view(cam, filepath, res_scale=1.0, samples=None):
    scene = bpy.context.scene
    scene.camera = cam
    if samples is not None:
        scene.cycles.samples = samples
    rx, ry = cam.get("res_x", 1600), cam.get("res_y", 1000)
    scene.render.resolution_x = int(rx)
    scene.render.resolution_y = int(ry)
    scene.render.resolution_percentage = int(round(100 * res_scale))
    scene.render.filepath = filepath
    bpy.ops.render.render(write_still=True)
