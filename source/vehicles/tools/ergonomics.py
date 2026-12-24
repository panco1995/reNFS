"""Driver ergonomics reference model and cockpit-fit solver for reNFS.

Shared by the character asset (`assets/characters/driver_casual/`) and the vehicle
interiors (`source/vehicles/*/source/scripts/interior.py`) so that one set of
anthropometric numbers governs both sides of the seat.

Coordinate convention (same as the vehicle assets):
    +X = car left, -X = car right, -Y = car front, +Z = up, 1 unit = 1 metre.

Reference driver
----------------
Dr_170 is a 170 cm slim occupant used for every cockpit fit check:

    sitting height (cushion top -> top of head)   0.87 m
    helmet adds above the head                      0.08 m
    => cushion top -> helmet top                    0.95 m
    hip joint above the cushion surface             0.08 m
    hip -> shoulder along the backrest axis         0.54 m
    shoulder joint lateral offset                   0.19 m
    head centre above the shoulder                  0.24 m
    eye point ahead of the head centre              0.10 m
    upper arm / forearm / hand                      0.30 / 0.26 / 0.19 m
    => shoulder -> wrist hard limit                 0.60 m
    design target (2 cm of margin)                  0.56 m

Every number above is measured from the H point, i.e. the hip joint, unless the
comment says otherwise.
"""
import math

# ---------------------------------------------------------------------------
# Reference driver
# ---------------------------------------------------------------------------

DRIVER = {
    "stature": 1.70,
    "cushion_to_helmet_top": 0.90,   # seat cushion surface -> top of the low-profile helmet
    "hip_above_cushion": 0.08,       # hip joint above the cushion surface
    "hip_to_shoulder": 0.54,         # along the backrest axis
    "shoulder_half_width": 0.19,
    "shoulder_to_head_centre": 0.24,
    "head_to_eye": 0.10,
    "upper_arm": 0.30,
    "forearm": 0.26,
    "hand": 0.19,
    "arm_max": 0.60,                # shoulder -> wrist hard limit
    "reach_target": 0.56,           # design target, 4 cm of margin
    "headroom_min": 0.03,           # min gap helmet top -> roof
    "grip_above_horizon": math.radians(30.0),   # wheel rim grip at 9:30 / 2:30
}


# ---------------------------------------------------------------------------
# Small vector helpers (no bpy dependency so the module stays importable
# from plain unit tests as well as from inside Blender)
# ---------------------------------------------------------------------------

def _v(x, y, z):
    return (float(x), float(y), float(z))


def v_add(a, b):
    return _v(a[0] + b[0], a[1] + b[1], a[2] + b[2])


def v_sub(a, b):
    return _v(a[0] - b[0], a[1] - b[1], a[2] - b[2])


def v_scale(a, s):
    return _v(a[0] * s, a[1] * s, a[2] * s)


def v_len(a):
    return math.sqrt(a[0] * a[0] + a[1] * a[1] + a[2] * a[2])


def v_norm(a):
    n = v_len(a)
    return _v(a[0] / n, a[1] / n, a[2] / n) if n > 1e-9 else _v(0.0, 0.0, 0.0)


def v_cross(a, b):
    return _v(a[1] * b[2] - a[2] * b[1],
              a[2] * b[0] - a[0] * b[2],
              a[0] * b[1] - a[1] * b[0])


def v_dist(a, b):
    return v_len(v_sub(a, b))


# ---------------------------------------------------------------------------
# Geometry of one cockpit
# ---------------------------------------------------------------------------

class Cockpit:
    """Geometric description of a driver station, in vehicle world space.

    seat_x        lateral position of the driver seat centre (+X = car left)
    cushion_y     longitudinal centre of the seat cushion
    cushion_len   cushion length along Y
    cushion_top   height of the cushion upper surface above the ground
    recline       backrest tilt, positive = leans back toward the driver
    wheel_centre  steering wheel hub centre
    wheel_axis    wheel spin axis (points from the wheel toward the driver)
    wheel_radius  rim radius to the tube centreline
    """

    def __init__(self, seat_x, cushion_y, cushion_len, cushion_top, recline,
                 wheel_centre, wheel_axis, wheel_radius, hip_y=None):
        self.seat_x = seat_x
        self.cushion_y = cushion_y
        self.cushion_len = cushion_len
        self.cushion_top = cushion_top
        self.recline = recline
        self.wheel_centre = _v(*wheel_centre)
        self.wheel_axis = v_norm(_v(*wheel_axis))
        self.wheel_radius = wheel_radius
        # Longitudinal position of the hip joint.  Defaults to the rear edge of
        # the cushion; pass the backrest front face + 0.03 for real seats.
        self.hip_y = cushion_y + cushion_len * 0.5 if hip_y is None else hip_y

    # -- derived ------------------------------------------------------------
    def hip_point(self, dy=0.0, dz=0.0):
        """Hip joint: on the rear part of the cushion, 8 cm above its surface."""
        return _v(self.seat_x, self.hip_y + dy, self.cushion_top + dz + DRIVER["hip_above_cushion"])

    def head_y(self, dy=0.0):
        """Longitudinal position of the head centre (above the shoulders)."""
        return self.hip_y + dy + DRIVER["hip_to_shoulder"] * math.sin(self.recline) - 0.05

    def shoulder_axis(self, dy=0.0, dz=0.0):
        """Shoulder girdle centre (the spine line), no lateral offset."""
        hip = self.hip_point(dy, dz)
        up = _v(0.0, math.sin(self.recline), math.cos(self.recline))
        return v_add(hip, v_scale(up, DRIVER["hip_to_shoulder"]))

    def shoulder(self, dy=0.0, dz=0.0, side=+1):
        """Shoulder joint, following the backrest axis."""
        s = self.shoulder_axis(dy, dz)
        return _v(s[0] + side * DRIVER["shoulder_half_width"], s[1], s[2])

    def wheel_frame(self):
        """(right, down, axis) unit vectors of the steering wheel frame.

        'right' points to the driver's left (+X), 'down' points to 6 o'clock.
        """
        z = self.wheel_axis
        xh = _v(1.0, 0.0, 0.0)
        d = xh[0] * z[0] + xh[1] * z[1] + xh[2] * z[2]
        x = v_norm(_v(xh[0] - z[0] * d, xh[1] - z[1] * d, xh[2] - z[2] * d))
        y = v_cross(z, x)
        return x, y, z

    def grip(self, side=+1):
        """Hand grip point on the rim (9:30 for the left hand, 2:30 right)."""
        x, y, z = self.wheel_frame()
        a = DRIVER["grip_above_horizon"]
        r = self.wheel_radius
        off = _v(side * r * math.cos(a), -r * math.sin(a), 0.0)
        return _v(self.wheel_centre[0] + x[0] * off[0] + y[0] * off[1] + z[0] * off[2],
                  self.wheel_centre[1] + x[1] * off[0] + y[1] * off[1] + z[1] * off[2],
                  self.wheel_centre[2] + x[2] * off[0] + y[2] * off[1] + z[2] * off[2])

    def reach(self, dy=0.0, dz=0.0):
        """(left, right) shoulder -> wrist distance with the seat shifted."""
        out = []
        for side in (+1, -1):
            out.append(v_dist(self.shoulder(dy, dz, side), self.grip(side)))
        return out[0], out[1]

    def helmet_top(self, dz=0.0):
        """Helmet crown height above the ground for the shifted seat."""
        return self.cushion_top + dz + DRIVER["cushion_to_helmet_top"]

    def head_centre(self, dy=0.0, dz=0.0):
        s = self.shoulder_axis(dy, dz)
        return _v(s[0], s[1], s[2] + DRIVER["shoulder_to_head_centre"])

    def eye_point(self, dy=0.0, dz=0.0):
        h = self.head_centre(dy, dz)
        return _v(h[0], h[1] - DRIVER["head_to_eye"], h[2])

    def knee_point(self, dy=0.0, dz=0.0):
        """Rough knee position: 0.42 m ahead of the hip, 0.05 m above it."""
        hip = self.hip_point(dy, dz)
        return _v(hip[0], hip[1] - 0.42, hip[2] + 0.05)


# ---------------------------------------------------------------------------
# Solver
# ---------------------------------------------------------------------------

def solve_forward_shift(cockpit, target=None):
    """Seat shift along -Y (forward) that brings the arm reach to the target.

    Returns dy (negative = forward) or None when even a 0.40 m forward shift
    cannot reach the target (the wheel itself has to move).
    """
    target = DRIVER["reach_target"] if target is None else target
    lo, hi = 0.0, -0.40
    if cockpit.reach(lo)[0] <= target:
        return 0.0
    if cockpit.reach(hi)[0] > target:
        return None
    for _ in range(80):
        mid = (lo + hi) * 0.5
        if cockpit.reach(mid)[0] > target:
            lo = mid
        else:
            hi = mid
    return (lo + hi) * 0.5


def required_cushion_top(roof_height, clearance=None):
    """Highest cushion surface that still leaves room for the driver's helmet."""
    clearance = DRIVER["headroom_min"] if clearance is None else clearance
    return roof_height - clearance - DRIVER["cushion_to_helmet_top"]


def solve_seat_shift(cockpit, roof_height_at=None, target=None):
    """Full seat placement for one cockpit.

    roof_height_at(dy) -> roof height above the driver at that longitudinal
    shift; may be None when the roof height does not depend on the shift.

    Returns a dict with dy, dz and the diagnostics used by the vehicle
    interiors and by the character asset.
    """
    target = DRIVER["reach_target"] if target is None else target
    dy = solve_forward_shift(cockpit, target)
    if dy is None:
        return {"ok": False, "reason": "reach unreachable", "dy": None, "dz": None}

    # the roof height is sampled at the head position, which moves with the
    # seat, so iterate a couple of times
    roof = None
    for _ in range(4):
        roof = roof_height_at(dy) if roof_height_at else None
        if roof is None:
            break
        cap = required_cushion_top(roof)
        dz = cap - cockpit.cushion_top
        # re-solve the reach for the lowered seat (lower shoulders shorten the
        # vertical part of the arm vector, so the forward shift grows slightly)
        dy = solve_forward_shift(cockpit, target)
        if dy is None:
            return {"ok": False, "reason": "reach unreachable", "dy": None, "dz": None}

    reach_l, reach_r = cockpit.reach(dy, dz)
    out = {
        "ok": True,
        "dy": dy,
        "dz": dz,
        "reach_left": reach_l,
        "reach_right": reach_r,
        "hip": cockpit.hip_point(dy, dz),
        "shoulder_left": cockpit.shoulder(dy, dz, +1),
        "shoulder_right": cockpit.shoulder(dy, dz, -1),
        "grip_left": cockpit.grip(+1),
        "grip_right": cockpit.grip(-1),
        "head_centre": cockpit.head_centre(dy, dz),
        "eye": cockpit.eye_point(dy, dz),
        "helmet_top": cockpit.helmet_top(dz),
    }
    if roof is not None:
        out["roof_height"] = roof
        out["headroom"] = roof - out["helmet_top"]
    return out
