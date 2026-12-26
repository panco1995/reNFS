"""Render the driver's-eye cockpit view for a vehicle asset.

Run:
  /Applications/Blender.app/Contents/MacOS/Blender -b --python source/vehicles/tools/render_cockpit.py -- --car 911_gt1

The camera is placed at the reference driver's eye point, derived from the
seat geometry that is actually in the .blend (cushion rear edge, cushion top,
backrest recline), so the view follows the seat when the cockpit is reworked.

Writes renders/05_interior_driver_view.png inside the vehicle asset.
"""
import bpy
import os
import sys
import math
import argparse
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)  # source/vehicles
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import ergonomics as ERG

CAR_BLEND = {
    "911_gt1": "Porsche_911_GT1",
    "996_turbo": "Porsche_996_Turbo",
    "f40": "Ferrari_F40",
    "tesla_model_y": "Tesla_Model_Y",
    "santana_2003": "Volkswagen_Santana_2003",
}


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("--car", required=True, choices=sorted(CAR_BLEND))
    ap.add_argument("--samples", type=int, default=96)
    ap.add_argument("--out", default=None)
    ap.add_argument("--fov", type=float, default=90.0, help="horizontal FOV in degrees")
    ap.add_argument("--pitch", type=float, default=12.0,
                    help="downward pitch of the camera in degrees")
    ap.add_argument("--roof-clearance", type=float, default=0.065,
                    help="keep the camera at least this far below the roof skin")
    return ap.parse_args(argv)


def seat_geometry():
    """Read the driver seat placement straight out of the loaded .blend."""
    cushion = None
    backrest = None
    for o in bpy.data.objects:
        if o.name.startswith("Interior_Seat_L_"):
            if o.name.endswith("_Cushion"):
                cushion = o
            elif o.name.endswith("_Backrest"):
                backrest = o
    if cushion is None or backrest is None:
        raise RuntimeError("driver seat not found in the scene")

    cs = [cushion.matrix_world @ Vector(c) for c in cushion.bound_box]
    rear = max(c.y for c in cs)
    top = max(c.z for c in cs)
    seat_x = sum(c.x for c in cs) / len(cs)
    recline = -math.degrees(backrest.rotation_euler.x) if abs(backrest.rotation_euler.x) > 1e-6 else 13.0
    return seat_x, rear, top, math.radians(recline)


def main():
    args = parse_args()
    key = args.car
    asset = os.path.join(ROOT, key)
    blend = os.path.join(asset, "source", CAR_BLEND[key] + ".blend")
    out = args.out or os.path.join(asset, "renders", "05_interior_driver_view.png")

    bpy.ops.wm.open_mainfile(filepath=blend)
    scripts = os.path.join(asset, "source", "scripts")
    if scripts not in sys.path:
        sys.path.insert(0, scripts)
    import studio as studio_mod

    seat_x, rear, top, recline = seat_geometry()
    hip_y = rear - 0.03
    cp = ERG.Cockpit(seat_x, rear, 0.50, top, recline, (0, 0, 0), (0, 1, 0), 0.17,
                     hip_y=hip_y)
    eye = cp.eye_point()
    # Sanity clamp: the reference-driver eye point normally sits well below
    # the roof (every fitted car keeps 3 cm of helmet clearance).  A cockpit
    # that is temporarily NOT fitted to the reference driver (F40, driver
    # compatibility deferred 2026-12-26) can put the anthropometric eye right
    # under the headliner, where the frame would be all roof — keep a fixed
    # clearance from the roof skin instead.
    dg = bpy.context.evaluated_depsgraph_get()
    ok, loc, _n, _i, _obj, _m = bpy.context.scene.ray_cast(
        dg, Vector((eye[0], eye[1], 3.0)), Vector((0, 0, -1)))
    if ok and eye[2] > loc.z - args.roof_clearance:
        print(f"[cockpit] {key}: eye z {eye[2]:.3f} clamped to roof {loc.z:.3f} - {args.roof_clearance:.3f}")
        eye = (eye[0], eye[1], loc.z - args.roof_clearance)
    print(f"[cockpit] {key}: eye = ({eye[0]:.3f}, {eye[1]:.3f}, {eye[2]:.3f})")

    cam_data = bpy.data.cameras.new("CAM_05_Cockpit")
    cam_data.sensor_width = 36.0
    cam_data.lens = 36.0 / (2.0 * math.tan(math.radians(args.fov) * 0.5))
    cam_data.clip_start = 0.02
    cam_data.clip_end = 60.0
    cam = bpy.data.objects.new("CAM_05_Cockpit", cam_data)
    bpy.context.scene.collection.objects.link(cam)
    cam.location = Vector(eye)
    # look along -Y, tilted down like a driver's gaze
    cam.rotation_euler = (math.radians(90.0 - args.pitch), 0.0, math.radians(180.0))
    cam["res_x"], cam["res_y"] = 1600, 1000

    studio_mod.setup_cycles(samples=args.samples, res_scale=1.0)
    studio_mod.render_view(cam, out, res_scale=1.0, samples=args.samples)
    print(f"[cockpit] wrote {out}")


main()
