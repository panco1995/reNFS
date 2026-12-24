"""Aggregate all exterior detail builders."""
import aero
import lights
from lib import COL, make_box


def build_all(M, body, bvh):
    aero.build_splitter(M, bvh)
    aero.build_hood_and_side_details(M, bvh)
    aero.build_mirrors(M)
    aero.build_rear_wing(M)
    aero.build_rear_lower(M, bvh)
    lights.build_headlights(M, bvh)
    lights.build_taillights(M, bvh)

    # flat carbon undertray (chassis floor) tying the front splitter to the diffuser
    floor = make_box("Chassis_Undertray", (1.70, 4.05, 0.014), (0.0, -0.01, 0.087),
                     COL["chassis"], M["Carbon_Matte"], bevel=0.008, segs=2)
    floor["assembly"] = "chassis"
    for sx, side in ((1, "L"), (-1, "R")):
        rail = make_box(f"Chassis_SideRail_{side}", (0.055, 2.65, 0.075), (sx * 0.72, 0.02, 0.120),
                        COL["chassis"], M["Carbon_Matte"], bevel=0.012, segs=2)
        rail["assembly"] = "chassis"
