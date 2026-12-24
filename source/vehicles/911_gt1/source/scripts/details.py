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

    build_plates(M)


# ----------------------------------------------------------------------------
# License plates (front + rear, real 440 x 140 mm tablet)
#
# The mesh only carries the plate shape: Godot swaps Plate_Base for the number
# texture (CarPlate) and tools/export_vehicles.py gives Plate_* a planar 0..1 UV.
# y = outermost surface inside the plate rectangle (rear Body_Shell +2.425 /
# front centre intake vanes -2.441) + 11 mm (10 mm plate + 6 mm air gap).
# Front plate stands 2-3 cm proud of the intake: the GT1 nose has no 14 cm flat
# face, the plate rides on the bumper bracket in front of the centre intake.
# ----------------------------------------------------------------------------
def build_plates(M):
    col = COL["trim"]
    mat = M["Plate_Base"]
    rear = make_box("Plate_Rear", (0.44, 0.010, 0.14), (0.0, 2.436, 0.47), col, mat, bevel=0.004, segs=2)
    rear["assembly"] = "plate"
    front = make_box("Plate_Front", (0.44, 0.010, 0.14), (0.0, -2.452, 0.26), col, mat, bevel=0.004, segs=2)
    front["assembly"] = "plate"
