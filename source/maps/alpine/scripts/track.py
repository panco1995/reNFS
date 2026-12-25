"""Alpine trail furniture: the mountain-road subset of the shared `lib/track_kit.py` chain.

Kept (mountain version):
  - Track_Road (open land section, asphalt + white edge paint), Track_Kerbs (tight corners)
  - Barrier_Guardrail + posts: continuous W-beam guardrails on BOTH sides for the whole lap
  - start/finish band (Track_StartLine)
  - Sign_Gantry_* (start + 12 checkpoints) with banners / straps / countdown lamps,
    Sign_Board_Frames + Sign_Dist_* + Sign_Arrow_Boards (corner distance + chevron boards)
  - COL_Road / COL_Shoulder / COL_Barrier collision, Track_Centerline

Dropped (atoll / circuit-paddock only): pit lane, pit wall, pit building + pit details,
grid slots / slot numbers (Track_Markings), tyre walls, timber causeway deck.

Uses the shared builders from `source/maps/lib/track_kit.py` (which imports this map's
`layout` module for SCALE / ROAD_HALF and the Track object).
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
    rail, posts, nposts = K.build_guardrails(tr, M)
    out["guardrail"] = rail
    out["guardrail_posts"] = posts
    out["guardrail_post_count"] = nposts
    # start/finish band only: no grid boxes / slot numbers on a mountain trail
    out["start_line"] = K.build_markings(tr, M, grid=False)[0]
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
