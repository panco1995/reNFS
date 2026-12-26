"""Shared helpers for the driver asset: joint table, rest frames, mesh builder.

The driver uses the same coordinate convention as the vehicle assets:
    +X = driver left, -Y = front, +Z = up, 1 unit = 1 m, origin on the floor
    between the feet (rest pose).

Anthropometry comes from source/vehicles/tools/ergonomics.py (DRIVER / Dr_170);
this module only adds the numbers the reference model leaves open.
"""
import math

from mathutils import Matrix, Vector

# ---------------------------------------------------------------------------
# Anthropometry (metres).  Values marked ERG come from tools/ergonomics.py.
# ---------------------------------------------------------------------------

ANTHRO = {
    "stature": 1.700,          # with shoes
    "sole": 0.025,
    "hip_z": 0.895,            # hip joint above the floor (rest)
    "hip_half": 0.090,         # hip joint lateral offset
    "hip_to_shoulder": 0.540,  # ERG, along the spine
    "shoulder_half": 0.190,    # ERG
    "neck_len": 0.040,         # shoulder line -> chin (short: room for the helmet)
    "head_h": 0.225,           # chin -> vertex
    "head_w": 0.155,
    "head_d": 0.190,
    "helmet_shell": 0.025,     # above the vertex
    "helmet_w": 0.215,
    "helmet_d": 0.250,
    "upper_arm": 0.300,        # ERG
    "forearm": 0.260,          # ERG
    "hand": 0.190,             # ERG
    "thigh": 0.420,            # matches ERG knee_point (0.42 ahead of the hip)
    "shin": 0.405,
    "ankle_h": 0.070,
    "foot_len": 0.260,
    "grip_r": 0.034,           # rim tube radius + half the finger thickness
    "palm_len": 0.090,         # wrist -> knuckles
}

# rest-pose arm directions (left side; the right side is mirrored in X)
ARM_D1 = Vector((0.50, -0.06, -0.866)).normalized()   # upper arm, A-pose 30 deg
ARM_D2 = Vector((0.42, -0.32, -0.850)).normalized()   # forearm, elbow slightly bent
FOOT_DIR = Vector((0.0, -0.955, -0.296)).normalized()  # ankle -> toe


def rest_joints():
    """Joint positions of the rest A-pose, keyed by name (left side; *_R mirrored)."""
    a = ANTHRO
    J = {}
    J["hips"] = Vector((0.0, 0.0, a["hip_z"]))
    J["spine"] = Vector((0.0, 0.0, a["hip_z"] + 0.125))
    J["chest"] = Vector((0.0, 0.0, a["hip_z"] + 0.305))
    J["neck"] = Vector((0.0, 0.0, a["hip_z"] + a["hip_to_shoulder"]))
    J["head"] = J["neck"] + Vector((0.0, 0.0, a["neck_len"]))
    J["head_top"] = J["head"] + Vector((0.0, 0.0, a["head_h"]))
    J["helmet_top"] = J["head_top"] + Vector((0.0, 0.0, a["helmet_shell"]))

    for side, sx in (("L", 1.0), ("R", -1.0)):
        mir = Vector((sx, 1.0, 1.0))
        sh = Vector((sx * a["shoulder_half"], 0.0, J["neck"].z))
        d1 = Vector((ARM_D1.x * sx, ARM_D1.y, ARM_D1.z))
        d2 = Vector((ARM_D2.x * sx, ARM_D2.y, ARM_D2.z))
        elbow = sh + d1 * a["upper_arm"]
        wrist = elbow + d2 * a["forearm"]
        J["shoulder_" + side] = sh
        J["elbow_" + side] = elbow
        J["wrist_" + side] = wrist
        J["hand_tip_" + side] = wrist + d2 * a["hand"]
        # hand frame: e1 along the hand, e2 palm normal (towards the grip), e3 width
        e1 = d2
        palm = Vector((-sx, 0.0, 0.0))
        e2 = (palm - palm.dot(e1) * e1).normalized()
        e3 = e1.cross(e2).normalized()
        J["hand_e1_" + side] = e1
        J["hand_e2_" + side] = e2
        J["hand_e3_" + side] = e3          # thumb -> pinky
        J["grip_c_" + side] = wrist + e1 * a["palm_len"] + e2 * a["grip_r"]

        hip = Vector((sx * a["hip_half"], 0.0, a["hip_z"]))
        knee = hip + Vector((0.0, 0.0, -a["thigh"]))
        ankle = knee + Vector((0.0, 0.0, -a["shin"]))
        J["hip_" + side] = hip
        J["knee_" + side] = knee
        J["ankle_" + side] = ankle
        J["toe_" + side] = ankle + Vector((FOOT_DIR.x * sx, FOOT_DIR.y, FOOT_DIR.z)) * 0.19
        del mir
    return J


def frame(head, y_dir, x_hint):
    """4x4 matrix with +Y along y_dir and +X as close to x_hint as possible."""
    y = Vector(y_dir).normalized()
    x = Vector(x_hint) - Vector(x_hint).dot(y) * y
    if x.length < 1e-6:
        x = Vector((1.0, 0.0, 0.0)) - y.x * y
    x.normalize()
    z = x.cross(y).normalized()
    m = Matrix.Identity(4)
    for i in range(3):
        m[i][0], m[i][1], m[i][2], m[i][3] = x[i], y[i], z[i], head[i]
    return m


# bone name -> (head, tail, parent, x_hint)
def bone_table():
    a = ANTHRO
    J = rest_joints()
    up = Vector((0.0, 0.0, 1.0))
    fwd = Vector((0.0, -1.0, 0.0))
    T = [
        ("hips", J["hips"], J["spine"], None, fwd),
        ("spine", J["spine"], J["chest"], "hips", fwd),
        ("chest", J["chest"], J["neck"], "spine", fwd),
        ("neck", J["neck"], J["head"], "chest", fwd),
        ("head", J["head"], J["head_top"], "neck", fwd),
    ]
    for side, sx in (("L", 1.0), ("R", -1.0)):
        sh, el, wr = J["shoulder_" + side], J["elbow_" + side], J["wrist_" + side]
        # bend-plane normal keeps the roll stable between rest and pose
        n = (el - sh).cross(wr - el)
        n = n.normalized() if n.length > 1e-6 else Vector((0.0, 1.0, 0.0))
        T += [
            ("shoulder." + side, Vector((sx * 0.030, 0.0, J["neck"].z - 0.015)), sh, "chest", fwd),
            ("upperarm." + side, sh, el, "shoulder." + side, n),
            ("forearm." + side, el, wr, "upperarm." + side, n),
            ("hand." + side, wr, J["hand_tip_" + side], "forearm." + side, J["hand_e3_" + side]),
        ]
    for side in ("L", "R"):
        hip, kn, an = J["hip_" + side], J["knee_" + side], J["ankle_" + side]
        T += [
            ("thigh." + side, hip, kn, "hips", fwd),
            ("shin." + side, kn, an, "thigh." + side, fwd),
            ("foot." + side, an, J["toe_" + side], "shin." + side, up),
        ]
    del a
    return T


def rest_matrices():
    """Rest matrix of every bone in armature space (same convention as the rig)."""
    out = {}
    for name, head, tail, _parent, hint in bone_table():
        out[name] = frame(head, tail - head, hint)
    return out


# ---------------------------------------------------------------------------
# Mesh builder: lofted rings with per-ring weights and per-band materials
# ---------------------------------------------------------------------------

def superellipse(n, rx, ry_pos, ry_neg=None, e=2.0, phase=0.0):
    """n points (u, v) of a superellipse; v > 0 uses ry_pos, v < 0 uses ry_neg."""
    ry_neg = ry_pos if ry_neg is None else ry_neg
    pts = []
    for i in range(n):
        t = phase + 2.0 * math.pi * i / n
        c, s = math.cos(t), math.sin(t)
        cu = math.copysign(abs(c) ** (2.0 / e), c)
        sv = math.copysign(abs(s) ** (2.0 / e), s)
        pts.append((rx * cu, (ry_pos if s >= 0.0 else ry_neg) * sv))
    return pts


class MeshBuilder:
    def __init__(self):
        self.verts = []      # Vector
        self.weights = []    # dict bone -> weight, per vertex
        self.faces = []      # (index tuple, material slot)
        self.rings = []      # (start index, vertex count)

    def ring(self, points, weights):
        """Add a closed ring of vertices, return its start index."""
        start = len(self.verts)
        for p in points:
            self.verts.append(Vector(p))
            self.weights.append(dict(weights))
        self.rings.append((start, len(points)))
        return start

    def bridge(self, a, b, mat=0, n=None):
        """Quad band between two rings of the same vertex count."""
        cnt = n or self._ring_len(a)
        for i in range(cnt):
            j = (i + 1) % cnt
            self.faces.append(((a + i, a + j, b + j, b + i), mat))

    def cap(self, start, center, weights, mat=0, n=None, flip=False):
        """Triangle fan closing a ring."""
        cnt = n or self._ring_len(start)
        ci = len(self.verts)
        self.verts.append(Vector(center))
        self.weights.append(dict(weights))
        for i in range(cnt):
            j = (i + 1) % cnt
            tri = (start + i, start + j, ci)
            self.faces.append((tri[::-1] if flip else tri, mat))

    def _ring_len(self, start):
        for s, cnt in self.rings:
            if s == start:
                return cnt
        raise ValueError("unknown ring %d" % start)

    def tube(self, rings, mat=0, cap_start=None, cap_end=None):
        """rings: list of (points, weights, mat) ; caps: (center, weights) or None."""
        starts = []
        for pts, w, m in rings:
            starts.append(self.ring(pts, w))
        for i in range(len(starts) - 1):
            self.bridge(starts[i], starts[i + 1], rings[i][2] if len(rings[i]) > 2 else mat)
        if cap_start:
            self.cap(starts[0], cap_start[0], cap_start[1], mat, flip=True)
        if cap_end:
            self.cap(starts[-1], cap_end[0], cap_end[1], mat)
        return starts
