"""Per-car driver pose solver.

Reads the driver station of one vehicle .blend and solves a seated pose for the
reference driver (source/vehicles/tools/ergonomics.py, Dr_170) that this asset
is built on:

    hips      H point of the solved seat, torso leaning back by the backrest tilt
    head      upright (cancels the recline) with a small forward pitch
    hands     rim grips at 9:30 / 2:30, fingers wrapped round the rim tube
    feet      heels on the footwell floor, toes up as if on a pedal

The result is a dict bone -> 4x4 armature-space matrix; apply_pose() turns it
into pose-bone matrices.  Everything is expressed in vehicle coordinates, so a
posed driver can be dropped into a car with an identity transform.

Run standalone to print the pose table:
  Blender -b --python source/characters/driver/source/scripts/poses.py -- 996_turbo
"""
import math
import os
import sys

from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import lib
from lib import ANTHRO

VEHICLES = os.path.abspath(os.path.join(HERE, "..", "..", "..", "..", "vehicles"))
if os.path.join(VEHICLES, "tools") not in sys.path:
    sys.path.insert(0, os.path.join(VEHICLES, "tools"))
import ergonomics as ERG  # noqa: E402

# F40 is DEFERRED (2026-12-26): its interior was rebuilt to the six-view
# reference as a plain static cockpit without the Dr_170 fit, so this asset no
# longer has an F40 pose / driver_f40.glb.  Add ("f40", "Ferrari_F40") back
# here when the driver compatibility pass is redone.
DEFERRED = {"f40": "driver compatibility deferred (2026-12-26)"}
CARS = [
    ("911_gt1", "Porsche_911_GT1"),
    ("996_turbo", "Porsche_996_Turbo"),
    ("tesla_model_y", "Tesla_Model_Y"),
    ("santana_2003", "Volkswagen_Santana_2003"),
]

# pose tuning
HEAD_PITCH = math.radians(4.0)      # head pitched forward from vertical
NECK_SHARE = 0.5                    # share of the recline cancelled by the neck
FOOT_PITCH = math.radians(30.0)     # toes up, as if resting on a pedal
FOOT_PITCH_CANDIDATES = (30, 20, 40, 10, 50, 0, 60)   # degrees, most natural first
THIGH_RISE = math.radians(6.8)      # ERG knee_point: 0.05 m above the hip at 0.42 m
ELBOW_POLE = Vector((0.16, 0.14, -0.98))   # elbow down, slightly outboard and back
HEEL_BACK = 0.062                   # ankle -> heel contact, rest pose
SOLE_HALF_WIDTH = 0.046             # shoe half width, for the floor probe
FLOOR_STEP_MAX = 0.06               # a higher step than this is a wall, not a floor
TOE_CLEARANCE = 0.008              # keep the toe tip this far in front of the footwell panel


def floor_under(floor_probe, x, y):
    """Highest floor under the shoe footprint at (x, y), or None.

    The footwell floor is not always flat under the whole sole (the GT1 wheel
    arch cutter leaves a 15 mm step beside the tunnel), so the heel rests on
    the highest point of the footprint rather than on the centre line.
    """
    if floor_probe is None:
        return None
    z0 = floor_probe(x, y)
    if z0 is None:
        return None
    z = z0
    for k in (-1.0, -0.5, 0.5, 1.0):
        zi = floor_probe(x + k * SOLE_HALF_WIDTH, y)
        if zi is not None and z0 < zi <= z0 + FLOOR_STEP_MAX:
            z = max(z, zi)
    return z


def make_probes(sc, seat_x, hip):
    """Ray-cast helpers for one scene: footwell floor and the panel ahead of the feet."""
    import bpy
    dg = bpy.context.evaluated_depsgraph_get()

    ok, loc, _n, _i, _o, _m = sc.ray_cast(dg, Vector((seat_x, hip.y - 0.50, hip.z)),
                                           Vector((0, 0, -1)), distance=1.5)
    ref_floor = loc.z if ok else hip.z - 0.25

    def floor(x, y):
        """Height of the footwell floor under (x, y), or None."""
        ok, loc, _n, _i, obj, _m = sc.ray_cast(dg, Vector((x, y, ref_floor + 0.12)),
                                               Vector((0, 0, -1)), distance=1.0)
        return loc.z if ok else None

    def forward(x, z, y_from):
        """y of the first non-seat surface ahead of (x, y_from, z), or None."""
        p = Vector((x, y_from, z))
        for _ in range(8):
            ok, loc, _n, _i, obj, _m = sc.ray_cast(dg, p, Vector((0, -1, 0)), distance=2.0)
            if not ok:
                return None
            if not (obj.name.startswith("Interior_Seat")
                    or obj.name.startswith("Interior_Steering")):
                return loc.y
            p = loc + Vector((0, -0.002, 0))
        return None

    return {"floor": floor, "forward": forward}


# ---------------------------------------------------------------------------
# reading the car
# ---------------------------------------------------------------------------

def read_cockpit(key):
    """Open a vehicle .blend and return the driver-station geometry (bpy)."""
    import bpy

    fn = dict(CARS)[key]
    bpy.ops.wm.open_mainfile(filepath=os.path.join(VEHICLES, key, "source", fn + ".blend"))
    sc = bpy.context.scene
    dg = bpy.context.evaluated_depsgraph_get()

    def bbox_of(o):
        cs = [o.matrix_world @ Vector(c) for c in o.bound_box]
        return (Vector([min(c[i] for c in cs) for i in range(3)]),
                Vector([max(c[i] for c in cs) for i in range(3)]))

    def find(prefix, suffix):
        for o in bpy.data.objects:
            if o.name.startswith(prefix) and o.name.endswith(suffix):
                return o
        return None

    cushion = find("Interior_Seat_L_Cushion", "")
    backrest = find("Interior_Seat_L_Backrest", "")
    rim = bpy.data.objects.get("Interior_SteeringWheel_Rim")
    hub = bpy.data.objects.get("Interior_SteeringWheel_Hub")
    lo, hi = bbox_of(cushion)
    seat_x = (lo.x + hi.x) * 0.5
    recline = -math.degrees(backrest.rotation_euler.x)
    recline = math.radians(recline if abs(recline) < 60 else 13.0)
    rlo, rhi = bbox_of(rim)
    wheel_c = (rlo + rhi) * 0.5
    axis = (hub.matrix_world.to_3x3() @ Vector((0, 0, 1))).normalized()
    radius = max((rhi.x - rlo.x), (rhi.y - rlo.y)) * 0.5 - 0.020

    cp = ERG.Cockpit(seat_x, hi.y - 0.25, 0.50, hi.z, recline,
                     tuple(wheel_c), tuple(axis), radius, hip_y=hi.y - 0.04)

    hip = Vector(cp.hip_point())
    probes = make_probes(sc, seat_x, hip)

    return {
        "key": key,
        "seat_x": seat_x,
        "cushion_top": hi.z,
        "hip_y": hip.y,
        "recline": recline,
        "wheel_centre": Vector(wheel_c),
        "wheel_axis": axis,
        "wheel_radius": radius,
        "grip_left": Vector(cp.grip(+1)),
        "grip_right": Vector(cp.grip(-1)),
        "floor_probe": probes["floor"],
        "forward_limit": probes["forward"],
        "cockpit": cp,
    }


# ---------------------------------------------------------------------------
# solving
# ---------------------------------------------------------------------------

def _place(rest_m, rest_head, target_head, rot=None):
    """Rest matrix moved so that rest_head lands on target_head, then rotated."""
    m = Matrix.Translation(Vector(target_head)) @ (rot or Matrix.Identity(4)) \
        @ Matrix.Translation(-Vector(rest_head)) @ rest_m
    return m


def _deform(m_pose, m_rest, point):
    """Where a rest-space point ends up under a bone's deformation."""
    return (m_pose @ m_rest.inverted()) @ Vector(point)


def _two_bone(shoulder, wrist, l1, l2, pole):
    """Elbow / knee position for a two-bone chain."""
    d = wrist - shoulder
    dist = min(d.length, (l1 + l2) * 0.999)
    u = d.normalized()
    a = (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
    h = math.sqrt(max(l1 * l1 - a * a, 0.0))
    w = pole - pole.dot(u) * u
    w = w.normalized() if w.length > 1e-6 else Vector((0, 0, -1))
    return shoulder + u * a + w * h, dist


def solve_pose(geom, foot_pitch=FOOT_PITCH):
    """Return {bone: armature-space matrix} for one cockpit."""
    J = lib.rest_joints()
    rest = lib.rest_matrices()
    a = ANTHRO
    out = {}
    info = {}

    r = geom["recline"]
    lean = Matrix.Rotation(-r, 4, "X")            # torso leans back (+Y)
    hip = Vector((geom["seat_x"], geom["hip_y"], geom["cushion_top"] + ERG.DRIVER["hip_above_cushion"]))

    # --- torso -------------------------------------------------------------
    out["hips"] = _place(rest["hips"], J["hips"], hip, lean)
    for b in ("spine", "chest"):
        out[b] = out["hips"] @ rest["hips"].inverted() @ rest[b]
    chest_def = out["chest"] @ rest["chest"].inverted()

    neck_head = chest_def @ J["neck"]
    out["neck"] = _place(rest["neck"], J["neck"], neck_head,
                         Matrix.Rotation(-r * (1.0 - NECK_SHARE), 4, "X"))
    head_head = _deform(out["neck"], rest["neck"], J["head"])
    out["head"] = _place(rest["head"], J["head"], head_head,
                         Matrix.Rotation(HEAD_PITCH, 4, "X"))

    # --- arms --------------------------------------------------------------
    axis = Vector(geom["wheel_axis"]).normalized()
    centre = Vector(geom["wheel_centre"])
    for side, sx, grip in (("L", 1.0, geom["grip_left"]), ("R", -1.0, geom["grip_right"])):
        shoulder = chest_def @ J["shoulder_" + side]
        p = Vector(grip)
        r_out = (p - centre).normalized()          # radial, in the wheel plane
        e1 = -axis                                 # wrist -> knuckles
        e2 = -r_out                                # palm normal, towards the rim tube
        e3 = axis.cross(r_out).normalized()        # thumb -> pinky
        wrist = p - e1 * a["palm_len"] - e2 * a["grip_r"]
        pole = Vector((ELBOW_POLE.x * sx, ELBOW_POLE.y, ELBOW_POLE.z))
        elbow, reach = _two_bone(shoulder, wrist, a["upper_arm"], a["forearm"], pole)
        n = (elbow - shoulder).cross(wrist - elbow).normalized()
        out["shoulder." + side] = chest_def @ rest["shoulder." + side]
        out["upperarm." + side] = lib.frame(shoulder, elbow - shoulder, n)
        out["forearm." + side] = lib.frame(elbow, wrist - elbow, n)
        out["hand." + side] = lib.frame(wrist, e1, e3)
        info["shoulder_" + side] = shoulder
        info["wrist_" + side] = wrist
        info["elbow_" + side] = elbow
        info["reach_" + side] = (wrist - shoulder).length
        info["grip_err_" + side] = (
            _deform(out["hand." + side], rest["hand." + side], J["grip_c_" + side]) - p).length

    # --- legs --------------------------------------------------------------
    hip_def = out["hips"] @ rest["hips"].inverted()
    thigh_dir = Vector((0.0, -math.cos(THIGH_RISE), math.sin(THIGH_RISE)))
    floor_probe = geom.get("floor_probe")
    probe = geom.get("forward_limit")

    for side, sx in (("L", 1.0), ("R", -1.0)):
        h = hip_def @ J["hip_" + side]
        knee = h + thigh_dir * a["thigh"]
        toe_rest = J["ankle_" + side] + Vector((0.0, -0.200, -0.050))
        heel_rest = J["ankle_" + side] + Vector((0.0, HEEL_BACK, -a["ankle_h"]))
        # sole contact points in rest space (the shoe is flat on z = 0 at rest)
        sole_rest = [J["ankle_" + side] + Vector((0.0, dy, -a["ankle_h"]))
                     for dy in (0.062, 0.010, -0.050, -0.110, -0.196)]
        best = None
        scan = []
        for pitch_deg in FOOT_PITCH_CANDIDATES:
            pitch = math.radians(pitch_deg)
            ankle_h = a["ankle_h"] * math.cos(pitch) + HEEL_BACK * math.sin(pitch)
            ankle = Vector((h.x, knee.y - 0.30, knee.z - 0.30))
            fz = None
            for _ in range(8):                  # fixed point: the heel rests on the floor
                heel_y = ankle.y + HEEL_BACK * math.cos(pitch)
                fz = floor_under(floor_probe, h.x, heel_y)
                if fz is None:
                    break
                drop = min(knee.z - (fz + ankle_h), a["shin"] * 0.98)
                horiz = math.sqrt(max(a["shin"] ** 2 - drop ** 2, 0.0))
                new_ankle = Vector((h.x, knee.y - horiz, knee.z - drop))
                if (new_ankle - ankle).length < 1e-4:
                    break
                ankle = new_ankle
            if fz is None:
                continue
            foot_m = _place(rest["foot." + side], J["ankle_" + side], ankle,
                            Matrix.Rotation(-pitch, 4, "X"))
            toe = _deform(foot_m, rest["foot." + side], toe_rest)
            heel = _deform(foot_m, rest["foot." + side], heel_rest)
            over = 0.0
            limit = None
            if probe is not None:
                # the closest wall ahead of any part of the shoe, not just its
                # centre line (the GT1 cockpit front wall only spans x < 0.20)
                for k in (-1.0, -0.5, 0.0, 0.5, 1.0):
                    lim = probe(toe.x + k * SOLE_HALF_WIDTH, toe.z, knee.y)
                    if lim is not None:
                        limit = lim if limit is None else max(limit, lim)
            if limit is not None:
                over += max(0.0, (limit + TOE_CLEARANCE) - toe.y)
            if floor_probe is not None:
                for pt in [_deform(foot_m, rest["foot." + side], p) for p in sole_rest]:
                    fzp = floor_under(floor_probe, pt.x, pt.y)
                    if fzp is not None:
                        over += max(0.0, fzp - pt.z)
            cand = (over, pitch, ankle, foot_m, toe, heel, fz)
            scan.append((pitch_deg, over))
            if best is None or cand[0] < best[0]:
                best = cand
            if over <= 0.0:
                break
        over, pitch, ankle, foot_m, toe, heel, fz = best
        out["thigh." + side] = lib.frame(h, knee - h, Vector((0, -1, 0)))
        out["shin." + side] = lib.frame(knee, ankle - knee, Vector((0, -1, 0)))
        out["foot." + side] = foot_m
        info["knee_" + side] = knee
        info["ankle_" + side] = ankle
        info["heel_" + side] = heel
        info["floor_" + side] = fz
        info["foot_pitch_" + side] = math.degrees(pitch)
        info["toe_" + side] = toe
        info["toe_over_" + side] = over
        info["pitch_scan_" + side] = scan

    info["hip"] = hip
    info["helmet_top_rest"] = J["helmet_top"]
    return out, info


def apply_pose(rig, mats):
    """Set pose-bone matrices from armature-space matrices."""
    for bone in rig.data.bones:           # parents come first
        name = bone.name
        if name not in mats:
            continue
        pose = mats[name]
        if bone.parent and bone.parent.name in mats:
            par_pose = mats[bone.parent.name]
            par_rest = bone.parent.matrix_local
        else:
            par_pose = Matrix.Identity(4)
            par_rest = Matrix.Identity(4)
        basis = (par_pose @ par_rest.inverted() @ bone.matrix_local).inverted() @ pose
        rig.pose.bones[name].matrix_basis = basis


def main():
    import bpy
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    keys = argv or [k for k, _ in CARS]
    for key in keys:
        geom = read_cockpit(key)
        mats, info = solve_pose(geom)
        print(f"=== {key}  hip {tuple(round(v, 3) for v in info['hip'])} "
              f"recline {math.degrees(geom['recline']):.1f} deg")
        print(f"  shoulder->wrist  L {info['reach_L']:.3f} / R {info['reach_R']:.3f} "
              f"(arm max {ANTHRO['upper_arm'] + ANTHRO['forearm']:.3f})")
        print(f"  grip error       L {info['grip_err_L']:.4f} / R {info['grip_err_R']:.4f}")
        print(f"  knee  L {tuple(round(v, 3) for v in info['knee_L'])}  "
              f"ankle L {tuple(round(v, 3) for v in info['ankle_L'])} "
              f"floor {info['floor_L']:.3f}  foot pitch {info['foot_pitch_L']:.0f} deg  "
              f"toe y {info['toe_L'].y:.3f} (over {info['toe_over_L']:.3f})")
        print("  pitch scan L " + "  ".join(f"{p}°:{o:.3f}" for p, o in info["pitch_scan_L"])
              + "   R " + "  ".join(f"{p}°:{o:.3f}" for p, o in info["pitch_scan_R"]))


if __name__ == "__main__":
    main()
