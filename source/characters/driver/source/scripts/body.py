"""Driver mesh: lofted quad tubes with per-ring weights.

Two objects are produced and both are skinned to the same armature:
    Driver_Body    torso + neck + arms + hands + legs + shoes
    Driver_Helmet  helmet (the head is never visible: opaque visor)
"""
import math

from mathutils import Vector

from lib import ANTHRO, MeshBuilder, rest_joints, superellipse

# material slots (order matters: it is the slot index used by the builder)
MATS = ["suit", "suit_light", "accent", "glove", "shoe", "sole", "helmet", "visor", "zip"]
M = {name: i for i, name in enumerate(MATS)}

N_TORSO = 28
N_LIMB = 20
N_SMALL = 16


def W(**kw):
    tot = sum(kw.values())
    return {k: v / tot for k, v in kw.items()}


def _interp(table, z, col):
    """Linear interpolation of a column of a (z, ...) table."""
    for i in range(len(table) - 1):
        z0, z1 = table[i][0], table[i + 1][0]
        if z0 <= z <= z1:
            t = (z - z0) / (z1 - z0) if z1 > z0 else 0.0
            return table[i][col] + (table[i + 1][col] - table[i][col]) * t
    return table[0][col] if z < table[0][0] else table[-1][col]


# ---------------------------------------------------------------------------
# torso + neck
# ---------------------------------------------------------------------------

# z, rx, ry_front, ry_back, material of the band below the next ring, weights
TORSO = [
    (0.812, 0.060, 0.055, 0.050, "suit", W(hips=1.0)),
    (0.830, 0.115, 0.085, 0.070, "suit", W(hips=1.0)),
    (0.860, 0.150, 0.100, 0.080, "suit", W(hips=1.0)),
    (0.895, 0.168, 0.110, 0.085, "suit", W(hips=1.0)),
    (0.930, 0.170, 0.112, 0.082, "suit", W(hips=1.0)),
    (0.970, 0.166, 0.110, 0.078, "suit", W(hips=0.7, spine=0.3)),
    (1.000, 0.160, 0.108, 0.074, "suit", W(hips=0.4, spine=0.6)),
    (1.003, 0.167, 0.114, 0.080, "accent", W(hips=0.2, spine=0.8)),
    (1.048, 0.166, 0.113, 0.079, "accent", W(spine=1.0)),
    (1.051, 0.158, 0.106, 0.073, "suit", W(spine=1.0)),
    (1.100, 0.154, 0.104, 0.070, "suit", W(spine=1.0)),
    (1.150, 0.158, 0.106, 0.070, "suit", W(spine=0.5, chest=0.5)),
    (1.200, 0.166, 0.110, 0.072, "suit", W(chest=1.0)),
    (1.260, 0.176, 0.116, 0.075, "suit", W(chest=1.0)),
    (1.320, 0.186, 0.120, 0.078, "suit", W(chest=1.0)),
    (1.375, 0.196, 0.118, 0.080, "suit_light", W(chest=1.0)),
    (1.420, 0.200, 0.112, 0.082, "suit_light", W(chest=1.0)),
    (1.445, 0.182, 0.100, 0.078, "suit_light", W(chest=1.0)),
    (1.462, 0.132, 0.086, 0.070, "suit", W(chest=1.0)),
    (1.475, 0.088, 0.074, 0.064, "suit", W(chest=0.6, neck=0.4)),
    (1.490, 0.066, 0.064, 0.058, "suit", W(neck=1.0)),
    (1.520, 0.060, 0.058, 0.054, "suit", W(neck=0.5, head=0.5)),
]


def build_torso(mb):
    rings = []
    for z, rx, ryf, ryb, mat, w in TORSO:
        pts = [Vector((x, y, z)) for x, y in superellipse(N_TORSO, rx, ryb, ryf, e=2.4)]
        rings.append((pts, w, M[mat]))
    mb.tube(rings, cap_start=(Vector((0, 0, 0.806)), W(hips=1.0)),
            cap_end=(Vector((0, 0, 1.528)), W(head=1.0)))

    # collar: a short band around the neck base, hides the neck when the head tilts
    col = []
    for z, rx, ryf, ryb in ((1.438, 0.082, 0.072, 0.066), (1.462, 0.080, 0.070, 0.064),
                            (1.480, 0.074, 0.066, 0.060)):
        pts = [Vector((x, y, z)) for x, y in superellipse(N_TORSO, rx, ryb, ryf, e=2.2)]
        col.append((pts, W(chest=0.7, neck=0.3), M["suit"]))
    mb.tube(col)

    # zip: a thin raised strip down the chest
    zs = (1.055, 1.120, 1.200, 1.290, 1.380, 1.440)
    zip_rings = []
    for z in zs:
        y = -(_interp(TORSO, z, 2) + 0.004)
        w = W(spine=1.0) if z < 1.16 else W(chest=1.0)
        pts = [Vector((-0.007, y, z)), Vector((0.007, y, z)),
               Vector((0.007, y + 0.012, z)), Vector((-0.007, y + 0.012, z))]
        zip_rings.append((pts, w, M["zip"]))
    mb.tube(zip_rings, cap_start=(Vector((0, -0.10, 1.050)), W(spine=1.0)),
            cap_end=(Vector((0, -0.10, 1.445)), W(chest=1.0)))


# ---------------------------------------------------------------------------
# limbs
# ---------------------------------------------------------------------------

def _tube_along(mb, stations, u_axis, n, cap_start=None, cap_end=None, e=2.0):
    """stations: (point, tangent, rx, ry_pos, ry_neg, weights, material)."""
    rings = []
    for p, t, rx, ryp, ryn, w, mat in stations:
        t = Vector(t).normalized()
        v = t.cross(u_axis).normalized()
        u = v.cross(t).normalized()
        pts = [Vector(p) + u * cx + v * cy
               for cx, cy in superellipse(n, rx, ryp, ryn, e=e)]
        rings.append((pts, w, mat))
    mb.tube(rings, cap_start=cap_start, cap_end=cap_end)


def build_arm(mb, side, J):
    sx = 1.0 if side == "L" else -1.0
    sh, el, wr = J["shoulder_" + side], J["elbow_" + side], J["wrist_" + side]
    d1 = (el - sh).normalized()
    d2 = (wr - el).normalized()
    n = d1.cross(d2).normalized()          # bend-plane normal, constant along the arm
    ua, fa = "upperarm." + side, "forearm." + side
    cl = "shoulder." + side

    def station(s, rx, ry, mat, w):
        if s <= 0.300:
            p = sh + d1 * s
        else:
            p = el + d2 * (s - 0.300)
        # blend the ring plane through the elbow
        k = min(1.0, max(0.0, (s - 0.270) / 0.060))
        t = (d1 * (1.0 - k) + d2 * k).normalized()
        return (p, t, rx, ry, ry, w, mat)

    st = [
        station(-0.050, 0.028, 0.028, M["suit_light"], W(**{cl: 0.5, ua: 0.5})),
        station(-0.030, 0.046, 0.046, M["suit_light"], W(**{cl: 0.4, ua: 0.6})),
        station(0.000, 0.053, 0.054, M["suit_light"], W(**{cl: 0.2, ua: 0.8})),
        station(0.045, 0.053, 0.054, M["suit_light"], W(**{ua: 1.0})),
        station(0.110, 0.050, 0.051, M["suit_light"], W(**{ua: 1.0})),
        station(0.160, 0.047, 0.048, M["suit"], W(**{ua: 1.0})),
        station(0.220, 0.045, 0.046, M["suit"], W(**{ua: 1.0})),
        station(0.270, 0.044, 0.045, M["suit"], W(**{ua: 0.75, fa: 0.25})),
        station(0.300, 0.043, 0.044, M["suit"], W(**{ua: 0.5, fa: 0.5})),
        station(0.330, 0.043, 0.044, M["suit"], W(**{ua: 0.25, fa: 0.75})),
        station(0.380, 0.042, 0.043, M["suit"], W(**{fa: 1.0})),
        station(0.450, 0.038, 0.039, M["suit"], W(**{fa: 1.0})),
        station(0.510, 0.034, 0.035, M["suit"], W(**{fa: 1.0})),
        station(0.535, 0.033, 0.034, M["accent"], W(**{fa: 1.0})),
        station(0.560, 0.034, 0.035, M["accent"], W(**{fa: 1.0})),
    ]
    _tube_along(mb, st, n, N_LIMB,
                cap_start=(sh - d1 * 0.056, W(**{cl: 0.5, ua: 0.5})),
                cap_end=(wr + d2 * 0.006, W(**{fa: 1.0})))


def build_leg(mb, side, J):
    hip, kn, an = J["hip_" + side], J["knee_" + side], J["ankle_" + side]
    d = (kn - hip).normalized()
    th, sn = "thigh." + side, "shin." + side
    u = Vector((1.0, 0.0, 0.0))

    def station(s, rx, ryf, ryb, mat, w):
        return (hip + d * s, d, rx, ryf, ryb, w, mat)

    st = [
        station(-0.050, 0.030, 0.030, 0.030, M["suit"], W(hips=0.6, **{th: 0.4})),
        station(-0.030, 0.062, 0.062, 0.062, M["suit"], W(hips=0.5, **{th: 0.5})),
        station(0.000, 0.080, 0.084, 0.082, M["suit"], W(hips=0.3, **{th: 0.7})),
        station(0.050, 0.080, 0.084, 0.082, M["suit"], W(**{th: 1.0})),
        station(0.120, 0.076, 0.080, 0.078, M["suit"], W(**{th: 1.0})),
        station(0.200, 0.070, 0.073, 0.071, M["suit"], W(**{th: 1.0})),
        station(0.280, 0.064, 0.066, 0.064, M["suit"], W(**{th: 1.0})),
        station(0.350, 0.060, 0.062, 0.060, M["suit"], W(**{th: 1.0})),
        station(0.390, 0.058, 0.060, 0.057, M["suit"], W(**{th: 0.75, sn: 0.25})),
        station(0.420, 0.057, 0.060, 0.056, M["suit"], W(**{th: 0.5, sn: 0.5})),
        station(0.450, 0.055, 0.057, 0.055, M["suit"], W(**{th: 0.25, sn: 0.75})),
        station(0.500, 0.053, 0.055, 0.056, M["suit"], W(**{sn: 1.0})),
        station(0.560, 0.052, 0.054, 0.057, M["suit"], W(**{sn: 1.0})),
        station(0.650, 0.046, 0.048, 0.050, M["suit"], W(**{sn: 1.0})),
        station(0.740, 0.040, 0.042, 0.043, M["suit"], W(**{sn: 1.0})),
        station(0.788, 0.038, 0.040, 0.041, M["accent"], W(**{sn: 1.0})),
        station(0.818, 0.038, 0.040, 0.041, M["accent"], W(**{sn: 1.0})),
    ]
    _tube_along(mb, st, u, N_LIMB,
                cap_start=(hip - d * 0.056, W(hips=0.6, **{th: 0.4})),
                cap_end=(an + d * 0.004, W(**{sn: 1.0})))


# ---------------------------------------------------------------------------
# hand (curled mitt that wraps the rim) and shoe
# ---------------------------------------------------------------------------

def build_hand(mb, side, J):
    wr = J["wrist_" + side]
    e1, e2, e3 = J["hand_e1_" + side], J["hand_e2_" + side], J["hand_e3_" + side]
    hb = "hand." + side
    w = W(**{hb: 1.0})
    rc = ANTHRO["grip_r"]
    c = wr + e1 * ANTHRO["palm_len"] + e2 * rc

    rings = []
    # palm
    for s, hw, th in ((-0.014, 0.030, 0.013), (0.020, 0.036, 0.014),
                      (0.055, 0.041, 0.015), (0.090, 0.043, 0.015)):
        p = wr + e1 * s
        rings.append(([p + e3 * cx + (-e2) * cy
                       for cx, cy in superellipse(N_SMALL, hw, th, th, e=3.2)], w, M["glove"]))
    # fingers: an arc around the grip centre
    for phi_deg, hw, th in ((35.0, 0.043, 0.015), (70.0, 0.042, 0.014),
                            (105.0, 0.040, 0.013), (140.0, 0.038, 0.012)):
        phi = math.radians(phi_deg)
        rho = (-e2 * math.cos(phi) + e1 * math.sin(phi)).normalized()
        p = c + rho * rc
        rings.append(([p + e3 * cx + rho * cy
                       for cx, cy in superellipse(N_SMALL, hw, th, th, e=3.2)], w, M["glove"]))
    last = math.radians(140.0)
    end = c + (-e2 * math.cos(last) + e1 * math.sin(last)) * rc
    mb.tube(rings, cap_start=(wr - e1 * 0.018, w), cap_end=(end, w))

    # thumb: a short capsule on the thumb side, curling towards the palm.
    # The thumb sits at -e3 on the left hand and +e3 on the right one (e3 = e1 x e2
    # flips handedness under mirroring); the pose solver then puts both thumbs on
    # the upper side of the rim.
    thumb_sign = -1.0 if side == "L" else 1.0
    base = wr + e1 * 0.025 + e3 * (thumb_sign * 0.040) + e2 * 0.004
    tdir = (e1 * 0.85 + e2 * 0.45 + e3 * (thumb_sign * 0.10)).normalized()
    tu = tdir.cross(e2).normalized()
    tv = tdir.cross(tu).normalized()
    trings = []
    for s, r in ((0.0, 0.013), (0.030, 0.012), (0.060, 0.010)):
        p = base + tdir * s
        trings.append(([p + tu * cx + tv * cy
                        for cx, cy in superellipse(10, r, r, r)], w, M["glove"]))
    mb.tube(trings, cap_start=(base - tdir * 0.008, w), cap_end=(base + tdir * 0.068, w))


def build_shoe(mb, side, J):
    an = J["ankle_" + side]
    fb = "foot." + side
    w = W(**{fb: 1.0})
    #        y offset, half width, top height
    shape = ((0.062, 0.030, 0.070), (0.045, 0.040, 0.100), (0.010, 0.044, 0.110),
             (-0.030, 0.046, 0.105), (-0.070, 0.048, 0.086), (-0.110, 0.050, 0.068),
             (-0.150, 0.049, 0.055), (-0.180, 0.042, 0.045), (-0.196, 0.030, 0.035))
    rings = []
    for dy, hw, top in shape:
        zc = top * 0.5
        pts = [Vector((an.x + cx, an.y + dy, zc + cz))
               for cx, cz in superellipse(N_SMALL, hw, top * 0.5, top * 0.5, e=3.0)]
        rings.append((pts, w, M["shoe"]))
    mb.tube(rings, cap_start=(Vector((an.x, an.y + 0.068, 0.035)), w),
            cap_end=(Vector((an.x, an.y - 0.200, 0.020)), w))


# ---------------------------------------------------------------------------
# helmet
# ---------------------------------------------------------------------------

# z, rx, ry_front, ry_back
HELMET = [
    (1.452, 0.088, 0.100, 0.095),
    (1.475, 0.100, 0.118, 0.108),
    (1.505, 0.106, 0.128, 0.116),
    (1.540, 0.108, 0.132, 0.120),
    (1.575, 0.108, 0.132, 0.120),
    (1.610, 0.106, 0.130, 0.118),
    (1.645, 0.101, 0.124, 0.112),
    (1.680, 0.090, 0.110, 0.100),
    (1.705, 0.070, 0.086, 0.078),
    (1.720, 0.042, 0.052, 0.047),
]
HELMET_Y = -0.020


def build_helmet(mb):
    w = W(head=1.0)
    rings = []
    for z, rx, ryf, ryb in HELMET:
        pts = [Vector((x, HELMET_Y + y, z))
               for x, y in superellipse(N_TORSO, rx, ryb, ryf, e=2.2)]
        rings.append((pts, w, M["helmet"]))
    mb.tube(rings, cap_start=(Vector((0.0, HELMET_Y, 1.450)), w),
            cap_end=(Vector((0.0, HELMET_Y, 1.726)), w))

    # centre stripe: a thin raised band over the crown, front to back
    centre = Vector((0.0, HELMET_Y, 1.590))
    path = [Vector((0.0, HELMET_Y - ryf, z)) for z, _rx, ryf, _ryb in HELMET if z >= 1.640]
    path.append(Vector((0.0, HELMET_Y, 1.726)))
    path += [Vector((0.0, HELMET_Y + ryb, z)) for z, _rx, _ryf, ryb in reversed(HELMET)
             if z >= 1.640]
    hw = 0.016
    stripe = []
    for p in path:
        n = (p - centre).normalized()
        outer, inner = p + n * 0.003, p - n * 0.005
        stripe.append(([Vector((-hw, outer.y, outer.z)), Vector((hw, outer.y, outer.z)),
                        Vector((hw, inner.y, inner.z)), Vector((-hw, inner.y, inner.z))],
                       w, M["accent"]))
    mb.tube(stripe)


def paint(mb):
    """Material patches that follow features rather than ring bands."""
    for idx, (face, mat) in enumerate(mb.faces):
        c = sum((mb.verts[i] for i in face), Vector()) / len(face)
        if mat == M["helmet"]:
            if 1.545 < c.z < 1.635 and c.y < HELMET_Y - 0.060 and abs(c.x) < 0.098:
                mb.faces[idx] = (face, M["visor"])
        elif mat == M["shoe"] and c.z < 0.022:
            mb.faces[idx] = (face, M["sole"])


def build_all():
    J = rest_joints()
    body = MeshBuilder()
    build_torso(body)
    for side in ("L", "R"):
        build_arm(body, side, J)
        build_leg(body, side, J)
        build_hand(body, side, J)
        build_shoe(body, side, J)
    paint(body)
    helmet = MeshBuilder()
    build_helmet(helmet)
    paint(helmet)
    return body, helmet
