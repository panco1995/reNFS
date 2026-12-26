"""Street-furniture mesh kit: the small repeated roadside objects as shared mesh builders.

Extracted from source/maps/tokyo/scripts/props.py (the ten mesh builders only — placement,
sidewalk lattices, spacing and route clearance stay in the map's own props script).
Every builder returns a Blender mesh datablock (`blender_kit.MB.to_mesh`) whose origin is
the base centre and whose local -Y is the "front" (sign face / lamp arm / car nose), so
`instance(..., rot_z=yaw)` with the map's yaw helper faces it at the street.

Materials are the palette's `City_*` entries; the emissive ones (lamp head, signal lens,
vending panel, bus-stop ad lightbox) are the night lights of a city map.
"""
import blender_kit as C
import palette as P

LAMP_HEIGHT = 8.2


def lamp_mesh(name, head_mat, steel="City_Steel", height=LAMP_HEIGHT):
    """Street lamp: tapered post, arm over the carriageway (-Y), emissive head."""
    mb = C.MB()
    mb.cyl((0.0, 0.0, 0.0), (0.0, 0.0, 0.55), 0.28, 0.32, sides=8, mat=0)
    mb.cyl((0.0, 0.0, 0.0), (0.0, 0.0, height), 0.15, 0.10, sides=6, mat=0)
    mb.box((0.0, -1.15, height - 0.02), (0.14, 2.3, 0.14), mat=0)
    mb.box((0.0, -2.15, height - 0.14), (0.46, 0.95, 0.22), mat=1)
    mb.box((0.0, -2.15, height - 0.27), (0.36, 0.80, 0.06), mat=1)
    return mb.to_mesh(name, [P.material(steel), P.material(head_mat)], 35.0)


def signal_mesh(name, lit_mat, steel="City_Steel"):
    """Three-lens traffic signal on a 5.2 m post; `lit_mat` is the lit lens
    (`City_Signal_Red` lights the top lens, `City_Signal_Green` the bottom one, the
    other two stay `City_Sign_Dark`)."""
    mb = C.MB()
    mb.cyl((0.0, 0.0, 0.0), (0.0, 0.0, 5.2), 0.14, 0.11, sides=6, mat=0)
    mb.box((0.0, 0.0, 5.25), (0.52, 0.52, 0.22), mat=0)
    mb.box((0.0, -0.28, 4.30), (0.48, 0.42, 1.45), mat=1)          # housing
    lens = ((4.75, 2 if lit_mat == "City_Signal_Red" else 3),
            (4.30, 3),
            (3.85, 2 if lit_mat == "City_Signal_Green" else 3))
    for z, m in lens:
        mb.box((0.0, -0.52, z), (0.26, 0.08, 0.26), mat=m)          # lens
        mb.box((0.0, -0.55, z + 0.20), (0.46, 0.24, 0.08), mat=1)   # visor
    return mb.to_mesh(name, [P.material(steel), P.material("City_Sign_Dark"),
                             P.material(lit_mat), P.material("City_Sign_Dark")], 35.0)


def vending_mesh(name, front_mat, body="City_Concrete_Light"):
    """Vending machine: body box + glowing product panel facing -Y."""
    mb = C.MB()
    mb.box((0.0, 0.0, 0.925), (1.05, 0.78, 1.85), mat=0)
    mb.box((0.0, -0.40, 1.12), (0.82, 0.06, 1.06), mat=1)          # lit product panel
    mb.box((0.0, -0.40, 0.29), (0.82, 0.05, 0.22), mat=0)          # coin slot strip
    mb.box((0.0, 0.0, 1.88), (1.10, 0.84, 0.08), mat=0)
    return mb.to_mesh(name, [P.material(body), P.material(front_mat)], 35.0)


def pole_mesh(name, body="City_Concrete", dark="City_Sign_Dark", steel="City_Steel"):
    """Concrete utility pole: crossarms, insulators, transformer, number plate, step bolts."""
    mb = C.MB()
    mb.cyl((0.0, 0.0, 0.0), (0.0, 0.0, 9.2), 0.17, 0.11, sides=6, mat=0)
    mb.box((0.0, 0.0, 8.55), (0.10, 2.1, 0.11), mat=1)             # upper crossarm
    mb.box((0.0, 0.0, 7.95), (0.10, 1.6, 0.10), mat=1)             # lower crossarm
    for dy in (-0.85, 0.0, 0.85):
        mb.box((0.0, dy, 8.72), (0.09, 0.09, 0.22), mat=2)         # insulators
    mb.cyl((0.36, 0.0, 6.25), (0.36, 0.0, 7.05), 0.30, 0.30, sides=8, mat=2)   # transformer
    mb.box((-0.28, 0.0, 6.65), (0.08, 0.55, 0.08), mat=1)          # transformer bracket
    mb.box((0.0, -0.20, 3.4), (0.42, 0.05, 0.55), mat=1)           # pole number plate
    mb.box((-0.42, 0.0, 5.4), (0.08, 0.08, 0.7), mat=1)            # step bolts
    mb.box((0.42, 0.0, 4.6), (0.08, 0.08, 0.7), mat=1)
    return mb.to_mesh(name, [P.material(body), P.material(dark), P.material(steel)], 40.0)


def car_mesh(name, paint_mat, glass="City_Glass", trim="City_Sign_Dark",
             tail="City_Barrier_Red"):
    """Parked saloon car (4.35 m long, nose toward -Y): body, glasshouse, bumpers, tyres."""
    mb = C.MB()
    W, LN = 1.74, 4.35
    mb.box((0.0, 0.0, 0.62), (W, LN, 0.52), mat=0)                 # body
    mb.box((0.0, -0.15, 1.12), (W - 0.16, LN * 0.48, 0.42), mat=1)  # glasshouse
    mb.box((0.0, -0.15, 1.35), (W - 0.22, LN * 0.44, 0.08), mat=0)  # roof
    mb.box((0.0, -LN * 0.5 - 0.02, 0.46), (W * 0.96, 0.14, 0.24), mat=2)   # bumpers
    mb.box((0.0, LN * 0.5 + 0.02, 0.46), (W * 0.96, 0.14, 0.24), mat=2)
    for sx in (-1.0, 1.0):
        for sy in (-1.28, 1.28):
            mb.box((sx * (W * 0.5 - 0.03), sy, 0.30), (0.20, 0.64, 0.60), mat=2)   # tyres
    mb.box((0.0, LN * 0.5 + 0.03, 0.82), (W - 0.36, 0.06, 0.10), mat=3)   # tail reflectors
    mb.box((0.0, -LN * 0.5 - 0.03, 0.80), (W - 0.40, 0.06, 0.12), mat=1)  # front grille
    return mb.to_mesh(name, [P.material(paint_mat), P.material(glass),
                             P.material(trim), P.material(tail)], 40.0)


def bus_stop_mesh(name, ad_mat, frame="City_Steel", panel="City_Sign_Dark",
                  bench="City_Concrete_Light"):
    """Bus shelter: canopy, two posts, back wall with lit ad lightboxes, bench, stop pole."""
    mb = C.MB()
    # roof canopy + two back posts + cantilever arms
    mb.box((0.0, 0.05, 2.72), (4.4, 1.8, 0.14), mat=0)
    mb.box((0.0, 0.85, 2.62), (4.4, 0.10, 0.16), mat=1)
    for sx in (-2.05, 2.05):
        mb.box((sx, 0.62, 1.35), (0.10, 0.10, 2.7), mat=0)
        mb.box((sx, -0.20, 2.60), (0.08, 1.7, 0.08), mat=0)
    # back wall + lit ad lightbox on it
    mb.box((0.0, 0.72, 1.55), (3.9, 0.10, 1.7), mat=1)
    mb.box((-0.75, 0.66, 1.58), (2.0, 0.05, 1.25), mat=2)
    mb.box((1.45, 0.66, 1.58), (0.55, 0.05, 1.25), mat=2)
    # bench
    mb.box((0.0, 0.30, 0.48), (2.6, 0.48, 0.09), mat=3)
    for sx in (-1.05, 1.05):
        mb.box((sx, 0.30, 0.24), (0.08, 0.42, 0.48), mat=0)
    # stop pole with small lit sign at the end of the shelter
    mb.cyl((2.45, -0.35, 0.0), (2.45, -0.35, 2.55), 0.055, 0.05, sides=6, mat=0)
    mb.box((2.45, -0.35, 2.30), (0.52, 0.08, 0.62), mat=2)
    return mb.to_mesh(name, [P.material(frame), P.material(panel),
                             P.material(ad_mat), P.material(bench)], 40.0)


def bench_mesh(name, seat="City_Concrete_Light", frame="City_Steel"):
    """Park bench: seat slab, backrest, two steel legs."""
    mb = C.MB()
    mb.box((0.0, 0.0, 0.46), (1.8, 0.52, 0.08), mat=0)
    mb.box((0.0, 0.23, 0.78), (1.8, 0.07, 0.46), mat=0)
    for sx in (-0.72, 0.72):
        mb.box((sx, 0.0, 0.23), (0.08, 0.46, 0.46), mat=1)
    return mb.to_mesh(name, [P.material(seat), P.material(frame)], 40.0)


def bin_mesh(name, body="City_Steel", trim="City_Sign_Dark"):
    """Litter bin: steel body, lid, slot."""
    mb = C.MB()
    mb.box((0.0, 0.0, 0.46), (0.52, 0.52, 0.90), mat=0)
    mb.box((0.0, 0.0, 0.93), (0.58, 0.58, 0.07), mat=1)
    mb.box((0.0, -0.27, 0.68), (0.34, 0.04, 0.18), mat=1)
    return mb.to_mesh(name, [P.material(body), P.material(trim)], 40.0)


def utility_box_mesh(name, body="City_Furniture_Light", trim="City_Sign_Dark",
                     plinth="City_Concrete_Dark"):
    """Roadside utility cabinet on a concrete plinth."""
    mb = C.MB()
    mb.box((0.0, 0.0, 0.07), (1.10, 0.68, 0.14), mat=2)
    mb.box((0.0, 0.0, 0.70), (1.00, 0.58, 1.16), mat=0)
    mb.box((0.0, 0.0, 1.30), (1.06, 0.64, 0.07), mat=1)
    for z in (0.42, 0.68):
        mb.box((0.0, -0.30, z), (0.62, 0.03, 0.10), mat=1)
    return mb.to_mesh(name, [P.material(body), P.material(trim), P.material(plinth)], 40.0)


def road_sign_mesh(name, plate_mat, pole="City_Steel", edge="City_Barrier_White"):
    """Road sign on a 2.85 m post; `City_RoadSign_Yellow` adds the small lower plate."""
    mb = C.MB()
    mb.cyl((0.0, 0.0, 0.0), (0.0, 0.0, 2.85), 0.060, 0.052, sides=6, mat=0)
    mb.box((0.0, -0.03, 2.45), (1.00, 0.06, 0.66), mat=1)
    mb.box((0.0, -0.005, 2.45), (1.08, 0.03, 0.74), mat=2)
    if plate_mat == "City_RoadSign_Yellow":
        mb.box((0.0, -0.03, 1.72), (0.70, 0.05, 0.48), mat=1)
    return mb.to_mesh(name, [P.material(pole), P.material(plate_mat), P.material(edge)], 40.0)
