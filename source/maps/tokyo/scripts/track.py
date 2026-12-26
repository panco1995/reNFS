"""Tokyo road furniture: the closed-circuit subset of `lib/track_kit.py`.

Kept:
  - Track_Road (12 m asphalt + white edge paint, closed loop, no deck section)
  - Track_Kerbs (red / white kerbs on the tight R 22 street corners only)
  - start/finish band (Track_StartLine) — no pit lane / grid slots on this map
  - Sign_Gantry_* (start + 12 checkpoints) with banners / straps / countdown lamps,
    Sign_Board_Frames + Sign_Dist_* + Sign_Arrow_Boards (corner distance + chevron boards)
  - COL_Road / COL_Shoulder / COL_Barrier collision, Track_Centerline (closed spline)

Dropped on purpose:
  - **no guardrails**: this is an open city map (no W-beam mesh, no `Barrier_Guardrail`);
    the invisible `COL_Barrier` strip from `build_collision` stays as the play boundary
    (tucked just outside the carriageway on the elevated expressway);
  - pit lane / pit wall / pit building, tyre walls, timber deck.
"""
import os
import sys

import numpy as np

_LIB = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "lib"))
if _LIB not in sys.path:
    sys.path.insert(0, _LIB)

import track_kit as K  # noqa: E402

import layout as L  # noqa: E402

CHECKPOINT_COUNT = K.CHECKPOINT_COUNT


def build_track():
    tr = L.track()
    M = K.build_materials()
    out = {}
    out["road"] = K.build_road(tr, M)
    out["kerbs"] = K.build_kerbs(tr, M)
    lines = K.build_markings(tr, M, grid=False)
    out["start_line"] = lines[0]
    out["signage"] = K.build_signage(tr, M)
    out["collision"] = K.build_collision(tr)
    out["centerline"] = K.build_centerline(tr)
    out["materials"] = M
    dsf = tr.ds * L.SCALE
    g = tr.grade()
    out["stats"] = dict(
        length=tr.L_design * L.SCALE, width=2 * L.ROAD_HALF, samples=tr.n,
        min_radius=float(1.0 / np.abs(tr.kappa).max()) * L.SCALE,
        bank_max_deg=float(np.degrees(np.abs(tr.bank).max())),
        kerb_len=float(tr.kerb.sum() * dsf),
        z_min=float(tr.z.min()), z_max=float(tr.z.max()),
        grade_min=float(g.min()), grade_max=float(g.max()),
        elevated_samples=int(tr.elev.sum()),
    )
    return out
