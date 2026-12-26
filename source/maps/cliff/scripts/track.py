"""Cliff coastal road furniture: the open-route subset of `lib/track_kit.py`.

Kept (coastal stage version):
  - Track_Road (open land section, asphalt + white edge paint), Track_Kerbs (tight corners)
  - Barrier_Guardrail + posts: W-beam guardrail on the mountain side only, full length
    (the sea side carries the stone parapet from scenery.py instead)
  - start/finish band (Track_StartLine) + the finish band (Track_FinishLine) of the
    point-to-point route
  - Sign_Gantry_* (start + 12 checkpoints + FINISH) with banners / straps / countdown lamps,
    Sign_Board_Frames + Sign_Dist_* + Sign_Arrow_Boards (corner distance + chevron boards)
  - COL_Road / COL_Shoulder / COL_Barrier collision, Track_Centerline (open spline)

Dropped (circuit-paddock only): pit lane / pit wall / pit building, grid slots, tyre
walls, timber causeway deck.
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
    sea = L.sea_sign(tr)
    # mountain side only: side +1 is the driver's left, so it carries a rail where the
    # sea is on the right (sea == -1) and vice versa
    side_masks = {1: sea < 0.0, -1: sea > 0.0}
    rail, posts, nposts = K.build_guardrails(tr, M, side_masks=side_masks)
    out["guardrail"] = rail
    out["guardrail_posts"] = posts
    out["guardrail_post_count"] = nposts
    lines = K.build_markings(tr, M, grid=False)
    out["start_line"] = lines[0]
    out["finish_line"] = lines[-1]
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
        guardrail_posts=nposts,
    )
    return out
