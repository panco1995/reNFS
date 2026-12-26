"""Shared flat-Principled material palette for model-map builds.

Every material name is also the Blender <-> Godot interface (`MapMaterials` in
scripts/game/map_materials.gd looks them up by `resource_name`), so the names and
default colours live here once instead of being copied into each map's scripts.

`material(name)` creates (or returns) the material datablock; the first call creates it
in the scene, repeated calls return the same datablock.  Materials are deliberately flat:
Principled BSDF only, no textures / node groups (verify.py checks this).
"""
import bpy

import blender_kit as C

# name -> (color RGB, roughness, metallic, spec, alpha, blend)
# Grouped in the same order the atoll build creates them (track -> terrain -> water ->
# reef/beach props -> flora -> villas) so rebuilds stay deterministic.
TRACK_ROLES = {
    "asphalt": "Track_Asphalt",
    "paint": "Track_Paint",
    "deck": "Track_Deck_Planks",
    "kerb_red": "Kerb_Red",
    "kerb_white": "Kerb_White",
    "timber": "Timber",
    "timber_dark": "Timber_Dark",
    "steel": "Barrier_Steel",
    "tire": "Barrier_TireWall",
    "tire_band": "Barrier_TireWall_Band",
    "concrete": "Barrier_Concrete",
    "banner_cp": "Sign_Banner_Blue",
    "banner_white": "Sign_Banner_White",
    "banner_back": "Sign_Banner_Back",
    "text_light": "Sign_Text_White",
    "text_dark": "Sign_Text_Black",
    "board_black": "Sign_Board_Black",
    "arrow_yellow": "Sign_Arrow_Yellow",
    "start_light": "Sign_StartLight",
    "wall": "Pit_Wall",
    "glass": "Pit_Glass",
    "roof": "Pit_Roof",
    "door": "Pit_GarageDoor",
    "trim": "Pit_Trim",
}

SPECS = {
    # ---- track / barriers / signage / pit building --------------------------
    "Track_Asphalt": dict(color=(0.045, 0.045, 0.048), rough=0.85),
    "Track_Paint": dict(color=(0.80, 0.80, 0.78), rough=0.55),
    "Track_Deck_Planks": dict(color=(0.34, 0.23, 0.14), rough=0.75),
    "Kerb_Red": dict(color=(0.62, 0.025, 0.02), rough=0.5),
    "Kerb_White": dict(color=(0.82, 0.82, 0.80), rough=0.5),
    "Timber": dict(color=(0.22, 0.145, 0.085), rough=0.75),
    "Timber_Dark": dict(color=(0.12, 0.08, 0.047), rough=0.8),
    "Barrier_Steel": dict(color=(0.55, 0.57, 0.58), rough=0.42, metallic=0.9),
    "Barrier_TireWall": dict(color=(0.03, 0.03, 0.032), rough=0.9),
    "Barrier_TireWall_Band": dict(color=(0.78, 0.78, 0.76), rough=0.7),
    "Barrier_Concrete": dict(color=(0.42, 0.42, 0.40), rough=0.8),
    "Sign_Banner_Blue": dict(color=(0.035, 0.07, 0.16), rough=0.5),
    "Sign_Banner_White": dict(color=(0.85, 0.85, 0.83), rough=0.5),
    "Sign_Banner_Back": dict(color=(0.25, 0.25, 0.27), rough=0.6),
    "Sign_Text_White": dict(color=(0.9, 0.9, 0.88), rough=0.5),
    "Sign_Text_Black": dict(color=(0.02, 0.02, 0.02), rough=0.5),
    "Sign_Board_Black": dict(color=(0.02, 0.02, 0.02), rough=0.5),
    "Sign_Arrow_Yellow": dict(color=(0.95, 0.72, 0.02), rough=0.45),
    # Start-gantry countdown lamps: dark red placeholder lens (Godot overrides the
    # surface with its own emissive red / green material, see start_lights.gd).
    "Sign_StartLight": dict(color=(0.14, 0.02, 0.02), rough=0.32),
    "Pit_Wall": dict(color=(0.72, 0.70, 0.64), rough=0.7),
    "Pit_Glass": dict(color=(0.02, 0.05, 0.07), rough=0.08),
    "Pit_Roof": dict(color=(0.16, 0.17, 0.19), rough=0.5),
    "Pit_GarageDoor": dict(color=(0.05, 0.055, 0.06), rough=0.45),
    "Pit_Trim": dict(color=(0.075, 0.082, 0.095), rough=0.42, metallic=0.55),
    # ---- terrain -----------------------------------------------------------
    "Terrain_Sand": dict(color=(0.74, 0.68, 0.54), rough=0.92),
    "Terrain_Soil": dict(color=(0.20, 0.17, 0.10), rough=0.95),
    "Terrain_ReefRock": dict(color=(0.16, 0.14, 0.11), rough=0.9),
    # ---- alpine terrain (mountain map: grass / rock / snow) ---------------------
    "Terrain_Grass": dict(color=(0.22, 0.30, 0.13), rough=0.95),
    "Terrain_Rock": dict(color=(0.33, 0.32, 0.30), rough=0.92),
    "Terrain_Snow": dict(color=(0.86, 0.89, 0.93), rough=0.78),
    # ---- cliff terrain (coastal map: grass / rock / dry golden grass) -----------
    "Terrain_DryGrass": dict(color=(0.48, 0.42, 0.20), rough=0.95),
    # ---- water -------------------------------------------------------------
    "Water_Lagoon": dict(color=(0.10, 0.60, 0.66), rough=0.08, alpha=0.55, blend=True),
    "Water_Ocean": dict(color=(0.02, 0.13, 0.30), rough=0.16),
    # ---- reef / beach props ------------------------------------------------
    "Reef_Rock": dict(color=(0.075, 0.065, 0.055), rough=0.85),
    # ---- alpine rocks (granite boulders / cliffs, granite grey) ----------------
    "Rock_Granite": dict(color=(0.30, 0.30, 0.29), rough=0.86),
    # ---- cliff coast rock (sea cliffs, sea stacks, shore boulders) --------------
    "Rock_Coast": dict(color=(0.24, 0.22, 0.20), rough=0.86),
    # ---- alpine tunnels (liner / portal concrete, emissive ceiling lamps) -------
    "Tunnel_Concrete": dict(color=(0.44, 0.45, 0.46), rough=0.86),
    "Tunnel_Concrete_Dark": dict(color=(0.25, 0.26, 0.27), rough=0.82),
    "Tunnel_Portal": dict(color=(0.36, 0.37, 0.39), rough=0.90),
    "Tunnel_Lamp": dict(color=(1.0, 0.93, 0.72), rough=0.35, emission=(1.0, 0.86, 0.56, 7.0)),
    # ---- alpine roadside scenery (Prop_*: snow poles / chalets / fences / hay / logs / signs)
    "Prop_SnowPole_Red": dict(color=(0.78, 0.10, 0.08), rough=0.45, srgb=True),
    "Prop_SnowPole_White": dict(color=(0.90, 0.90, 0.88), rough=0.45, srgb=True),
    "Prop_Chalet_Wall": dict(color=(0.40, 0.27, 0.17), rough=0.82, srgb=True),
    "Prop_Chalet_Trim": dict(color=(0.84, 0.79, 0.70), rough=0.70, srgb=True),
    "Prop_Chalet_Stone": dict(color=(0.52, 0.51, 0.48), rough=0.88, srgb=True),
    "Prop_Chalet_Roof": dict(color=(0.27, 0.25, 0.24), rough=0.85, srgb=True),
    "Prop_Chalet_Glass": dict(color=(0.07, 0.10, 0.13), rough=0.12, srgb=True),
    "Prop_Chalet_Door": dict(color=(0.24, 0.15, 0.09), rough=0.60, srgb=True),
    "Prop_Fence_Wood": dict(color=(0.50, 0.41, 0.30), rough=0.82, srgb=True),
    "Prop_Hay": dict(color=(0.78, 0.66, 0.36), rough=0.90, srgb=True),
    "Prop_Log": dict(color=(0.42, 0.29, 0.18), rough=0.85, srgb=True),
    "Prop_SignPost": dict(color=(0.38, 0.29, 0.19), rough=0.80, srgb=True),
    "Prop_Sign_Yellow": dict(color=(0.93, 0.76, 0.12), rough=0.45, srgb=True),
    "Prop_Sign_White": dict(color=(0.90, 0.89, 0.85), rough=0.45, srgb=True),
    # ---- cliff coastal scenery (Prop_*: parapet / retaining wall / mirrors / lighthouse /
    # delineators / coast houses / lookout) ---------------------------------------------
    "Prop_Stone_Parapet": dict(color=(0.62, 0.59, 0.53), rough=0.88, srgb=True),
    "Prop_Stone_Wall": dict(color=(0.50, 0.47, 0.42), rough=0.90, srgb=True),
    "Prop_Mirror_Post": dict(color=(0.55, 0.57, 0.58), rough=0.45, metallic=0.5, srgb=True),
    "Prop_Mirror_Frame": dict(color=(0.84, 0.35, 0.06), rough=0.50, srgb=True),
    "Prop_Mirror_Glass": dict(color=(0.72, 0.78, 0.82), rough=0.08, metallic=0.9, srgb=True),
    "Prop_Lighthouse_White": dict(color=(0.92, 0.92, 0.90), rough=0.70, srgb=True),
    "Prop_Lighthouse_Red": dict(color=(0.70, 0.11, 0.09), rough=0.65, srgb=True),
    "Prop_Lighthouse_Stone": dict(color=(0.45, 0.43, 0.40), rough=0.90, srgb=True),
    "Prop_Lighthouse_Lantern": dict(color=(1.0, 0.93, 0.72), rough=0.35,
                                    emission=(1.0, 0.86, 0.56, 8.0)),
    "Prop_Delineator_White": dict(color=(0.90, 0.90, 0.88), rough=0.50, srgb=True),
    "Prop_Delineator_Red": dict(color=(0.78, 0.12, 0.10), rough=0.50, srgb=True),
    "Prop_CoastHouse_Wall": dict(color=(0.86, 0.84, 0.78), rough=0.85, srgb=True),
    "Prop_CoastHouse_Roof": dict(color=(0.62, 0.30, 0.18), rough=0.85, srgb=True),
    "Prop_CoastHouse_Door": dict(color=(0.22, 0.28, 0.42), rough=0.65, srgb=True),
    "Prop_CoastHouse_Glass": dict(color=(0.07, 0.10, 0.13), rough=0.12, srgb=True),
    "Prop_Lookout_Deck": dict(color=(0.45, 0.34, 0.22), rough=0.85, srgb=True),
    "Prop_Lookout_Rail": dict(color=(0.55, 0.57, 0.58), rough=0.42, metallic=0.6, srgb=True),
    "Prop_Lookout_Scope": dict(color=(0.30, 0.36, 0.40), rough=0.35, metallic=0.5, srgb=True),
    # ---- tokyo night city: city terrain layers (street asphalt / pavement / park) -------
    "Terrain_City_Road": dict(color=(0.16, 0.165, 0.175), rough=0.86),
    "Terrain_City_Pave": dict(color=(0.40, 0.41, 0.43), rough=0.90),
    "Terrain_City_Park": dict(color=(0.11, 0.17, 0.10), rough=0.95),
    # ---- tokyo night city: buildings / blocks / expressway structure (City_*) -----------
    "City_Concrete": dict(color=(0.58, 0.59, 0.61), rough=0.85, srgb=True),
    "City_Concrete_Dark": dict(color=(0.24, 0.25, 0.28), rough=0.85, srgb=True),
    "City_Concrete_Light": dict(color=(0.72, 0.72, 0.70), rough=0.85, srgb=True),
    "City_Pave": dict(color=(0.46, 0.47, 0.49), rough=0.88, srgb=True),
    "City_Park_Ground": dict(color=(0.10, 0.16, 0.09), rough=0.95, srgb=True),
    "City_Glass": dict(color=(0.05, 0.07, 0.10), rough=0.12, metallic=0.35, srgb=True),
    "City_Glass_Blue": dict(color=(0.07, 0.12, 0.20), rough=0.10, metallic=0.40, srgb=True),
    "City_Roof": dict(color=(0.15, 0.16, 0.18), rough=0.60, metallic=0.35, srgb=True),
    "City_Steel": dict(color=(0.42, 0.44, 0.47), rough=0.45, metallic=0.70, srgb=True),
    "City_Bridge": dict(color=(0.47, 0.48, 0.50), rough=0.86, srgb=True),
    "City_Bridge_Dark": dict(color=(0.22, 0.23, 0.26), rough=0.82, srgb=True),
    "City_Parapet": dict(color=(0.56, 0.57, 0.58), rough=0.85, srgb=True),
    "City_Pier": dict(color=(0.42, 0.43, 0.45), rough=0.88, srgb=True),
    "City_Tower_Red": dict(color=(0.78, 0.24, 0.09), rough=0.55, metallic=0.30, srgb=True),
    "City_Tower_White": dict(color=(0.86, 0.85, 0.82), rough=0.55, metallic=0.30, srgb=True),
    "City_Tower_Steel": dict(color=(0.72, 0.73, 0.75), rough=0.50, metallic=0.55, srgb=True),
    "City_Sign_Dark": dict(color=(0.04, 0.045, 0.05), rough=0.50, srgb=True),
    "City_Screen_Dark": dict(color=(0.03, 0.035, 0.04), rough=0.35, srgb=True),
    # street circuit barrier: painted red / white panels on the concrete plinth
    "City_Barrier_White": dict(color=(0.84, 0.84, 0.82), rough=0.46, srgb=True),
    "City_Barrier_Red": dict(color=(0.72, 0.07, 0.05), rough=0.46, srgb=True),
    "City_Barrier_Yellow": dict(color=(0.82, 0.64, 0.06), rough=0.48, srgb=True),
    # parked cars on the city streets (paint / glass / tail reflectors)
    "City_Car_White": dict(color=(0.78, 0.79, 0.80), rough=0.30, metallic=0.35, srgb=True),
    "City_Car_Black": dict(color=(0.035, 0.037, 0.045), rough=0.28, metallic=0.40, srgb=True),
    "City_Car_Silver": dict(color=(0.50, 0.52, 0.56), rough=0.28, metallic=0.70, srgb=True),
    "City_Car_Red": dict(color=(0.50, 0.06, 0.05), rough=0.30, metallic=0.35, srgb=True),
    "City_Car_Blue": dict(color=(0.08, 0.15, 0.32), rough=0.30, metallic=0.35, srgb=True),
    "City_Car_Green": dict(color=(0.10, 0.26, 0.16), rough=0.30, metallic=0.35, srgb=True),
    "City_Car_Taxi": dict(color=(0.62, 0.52, 0.16), rough=0.32, metallic=0.30, srgb=True),
    # street signs (blue guidance / green expressway / yellow warning) + street furniture
    "City_RoadSign_Blue": dict(color=(0.05, 0.16, 0.48), rough=0.42, srgb=True),
    "City_RoadSign_Green": dict(color=(0.04, 0.30, 0.16), rough=0.42, srgb=True),
    "City_RoadSign_Yellow": dict(color=(0.80, 0.64, 0.05), rough=0.45, srgb=True),
    "City_Furniture_Light": dict(color=(0.66, 0.67, 0.68), rough=0.62, srgb=True),
    # ---- tokyo night city: emissive windows / neon / lamps / signals / beacons ----------
    "City_Window_Warm": dict(color=(1.0, 0.86, 0.62), rough=0.30,
                             emission=(1.0, 0.74, 0.38, 1.5)),
    "City_Window_Cool": dict(color=(0.82, 0.90, 1.0), rough=0.30,
                             emission=(0.72, 0.84, 1.0, 1.4)),
    "City_Window_White": dict(color=(1.0, 0.96, 0.90), rough=0.30,
                              emission=(1.0, 0.92, 0.78, 1.3)),
    # dimmer window tiers (curtains / blinds / farther rooms) + the bluish TV / monitor glow
    "City_Window_Warm_Dim": dict(color=(0.55, 0.44, 0.30), rough=0.30,
                                 emission=(0.62, 0.42, 0.20, 1.0)),
    "City_Window_Cool_Dim": dict(color=(0.40, 0.46, 0.56), rough=0.30,
                                 emission=(0.40, 0.50, 0.68, 1.0)),
    "City_Window_White_Dim": dict(color=(0.50, 0.48, 0.44), rough=0.30,
                                  emission=(0.55, 0.48, 0.36, 1.0)),
    "City_Window_TV": dict(color=(0.26, 0.32, 0.48), rough=0.30,
                           emission=(0.30, 0.44, 0.85, 1.0)),
    # unlit window pane: dark reflective glass for rooms with the lights off and for the
    # daytime curtain wall (no emission; Godot side runs the same window shader with
    # window_glow / energy 0 so the glass still shows blinds / curtains / frame)
    "City_Window_Dark": dict(color=(0.035, 0.045, 0.062), rough=0.12, metallic=0.25, srgb=True),
    "City_Neon_Pink": dict(color=(1.0, 0.30, 0.68), rough=0.35,
                           emission=(1.0, 0.20, 0.62, 3.2)),
    "City_Neon_Cyan": dict(color=(0.25, 0.92, 1.0), rough=0.35,
                           emission=(0.10, 0.88, 1.0, 3.2)),
    "City_Neon_Yellow": dict(color=(1.0, 0.86, 0.25), rough=0.35,
                             emission=(1.0, 0.82, 0.15, 3.0)),
    "City_Neon_Red": dict(color=(1.0, 0.25, 0.20), rough=0.35,
                          emission=(1.0, 0.14, 0.10, 3.2)),
    "City_Neon_Green": dict(color=(0.35, 1.0, 0.52), rough=0.35,
                            emission=(0.22, 1.0, 0.42, 2.8)),
    "City_Neon_Purple": dict(color=(0.78, 0.45, 1.0), rough=0.35,
                             emission=(0.72, 0.32, 1.0, 3.0)),
    "City_Neon_Blue": dict(color=(0.32, 0.52, 1.0), rough=0.35,
                           emission=(0.20, 0.42, 1.0, 3.2)),
    "City_Neon_White": dict(color=(1.0, 0.95, 0.88), rough=0.35,
                            emission=(1.0, 0.95, 0.88, 2.6)),
    "City_Lamp_Warm": dict(color=(1.0, 0.86, 0.60), rough=0.30,
                           emission=(1.0, 0.80, 0.50, 4.5)),
    "City_Lamp_Cool": dict(color=(0.90, 0.95, 1.0), rough=0.30,
                           emission=(0.86, 0.92, 1.0, 4.0)),
    "City_Signal_Red": dict(color=(1.0, 0.20, 0.14), rough=0.30,
                            emission=(1.0, 0.12, 0.08, 3.5)),
    "City_Signal_Green": dict(color=(0.25, 1.0, 0.55), rough=0.30,
                              emission=(0.12, 1.0, 0.45, 3.0)),
    "City_Signal_Amber": dict(color=(1.0, 0.72, 0.20), rough=0.30,
                              emission=(1.0, 0.65, 0.10, 3.0)),
    "City_Beacon_Red": dict(color=(1.0, 0.16, 0.10), rough=0.30,
                            emission=(1.0, 0.08, 0.05, 5.0)),
    "City_Tower_Orange": dict(color=(1.0, 0.55, 0.22), rough=0.35,
                              emission=(1.0, 0.45, 0.12, 3.0)),
    "City_Tower_Cyan": dict(color=(0.50, 0.86, 1.0), rough=0.35,
                            emission=(0.35, 0.80, 1.0, 2.6)),
    "City_Screen_Cyan": dict(color=(0.45, 0.88, 1.0), rough=0.35,
                             emission=(0.35, 0.85, 1.0, 2.4)),
    "City_Screen_Pink": dict(color=(1.0, 0.45, 0.72), rough=0.35,
                             emission=(1.0, 0.34, 0.62, 2.4)),
    "City_Screen_Amber": dict(color=(1.0, 0.78, 0.35), rough=0.35,
                              emission=(1.0, 0.66, 0.28, 2.4)),
    "Coral_Brain": dict(color=(0.30, 0.25, 0.11), rough=0.7),
    "Coral_Staghorn_Orange": dict(color=(0.85, 0.50, 0.24), rough=0.6),
    "Coral_Staghorn_Purple": dict(color=(0.48, 0.30, 0.70), rough=0.6),
    "Coral_Staghorn_Blue": dict(color=(0.25, 0.52, 0.66), rough=0.6),
    "Coral_Fan_Red": dict(color=(0.55, 0.06, 0.10), rough=0.65),
    "Coral_Fan_Purple": dict(color=(0.38, 0.12, 0.48), rough=0.65),
    "Fish_Orange": dict(color=(0.95, 0.42, 0.10), rough=0.3, metallic=0.2),
    "Fish_Blue": dict(color=(0.12, 0.42, 0.85), rough=0.3, metallic=0.2),
    "Fish_Yellow": dict(color=(0.95, 0.80, 0.12), rough=0.3, metallic=0.2),
    "Shell_Nacre": dict(color=(0.93, 0.90, 0.88), rough=0.12, metallic=0.35),
    "Shell_Nacre_Pink": dict(color=(0.98, 0.78, 0.70), rough=0.12, metallic=0.35),
    "Shell_Scallop": dict(color=(0.86, 0.72, 0.60), rough=0.5),
    "Shell_Conch": dict(color=(0.76, 0.58, 0.40), rough=0.4),
    "Shell_Cowrie": dict(color=(0.62, 0.48, 0.30), rough=0.12),
    "Shell_Cowrie_Lip": dict(color=(0.95, 0.92, 0.88), rough=0.12),
    # ---- beach life props (boats / kayaks / umbrellas / buoys / life rings) ---
    # Prop_* 的颜色是按「屏幕看到的 sRGB」挑的（别的块是老管线按线性调的，别动）：
    # Blender / glTF 的 baseColorFactor 是线性空间，直接写 sRGB 数值会被当成线性色
    # → 显示时再提亮一次：红伞变粉、奶油毛巾变纯白。material() 按 srgb=True 转线性。
    "Prop_Boat_Hull": dict(color=(0.80, 0.82, 0.82), rough=0.35, srgb=True),
    "Prop_Boat_Trim": dict(color=(0.055, 0.17, 0.36), rough=0.42, srgb=True),
    "Prop_Kayak_Orange": dict(color=(0.90, 0.42, 0.08), rough=0.35, srgb=True),
    "Prop_Canvas_Red": dict(color=(0.72, 0.16, 0.10), rough=0.8, srgb=True),
    "Prop_Canvas_Cream": dict(color=(0.86, 0.80, 0.62), rough=0.85, srgb=True),
    "Prop_Buoy_Red": dict(color=(0.80, 0.08, 0.05), rough=0.32, srgb=True),
    "Prop_Buoy_White": dict(color=(0.86, 0.87, 0.84), rough=0.32, srgb=True),
    # ---- flora -------------------------------------------------------------
    "Palm_Trunk": dict(color=(0.27, 0.21, 0.15), rough=0.85),
    "Palm_Frond": dict(color=(0.075, 0.19, 0.035), rough=0.45),
    "Palm_Coconut": dict(color=(0.16, 0.19, 0.05), rough=0.5),
    "Shrub_Leaf": dict(color=(0.06, 0.16, 0.04), rough=0.4),
    "Shrub_Stem": dict(color=(0.14, 0.10, 0.06), rough=0.8),
    "Tree_Leaf": dict(color=(0.045, 0.125, 0.03), rough=0.5),
    "Banana_Leaf": dict(color=(0.09, 0.22, 0.04), rough=0.45),
    "Banana_Stem": dict(color=(0.20, 0.26, 0.10), rough=0.65),
    "Pandanus_Leaf": dict(color=(0.06, 0.16, 0.055), rough=0.45),
    "Grass_Blade": dict(color=(0.23, 0.26, 0.10), rough=0.7),
    "Pine_Trunk": dict(color=(0.24, 0.17, 0.11), rough=0.88),
    "Pine_Needle": dict(color=(0.05, 0.13, 0.06), rough=0.55),
    # ---- villas ------------------------------------------------------------
    "Villa_Wall_Cladding": dict(color=(0.30, 0.19, 0.10), rough=0.7),
    "Villa_Thatch": dict(color=(0.36, 0.28, 0.14), rough=0.92),
    "Villa_Glass": dict(color=(0.015, 0.03, 0.04), rough=0.06),
    "Villa_Door": dict(color=(0.05, 0.03, 0.02), rough=0.5),
    "Villa_Trim": dict(color=(0.21, 0.14, 0.08), rough=0.72),
    "Villa_Thatch_Dark": dict(color=(0.17, 0.13, 0.064), rough=0.95),
}

# Prefix whitelist enforced by verify.py (material_names_prefixed).
NAME_PREFIXES = ("Track", "Kerb", "Barrier", "Sign", "Terrain", "Water", "Palm",
                 "Shrub", "Tree", "Banana", "Pandanus", "Grass", "Pine",
                 "Coral", "Fish", "Shell", "Reef", "Rock", "Timber", "Pit", "Villa", "Prop",
                 "Tunnel", "City")


def _srgb_to_linear(c):
    """sRGB (0..1) -> scene-linear, for SPECS entries marked `srgb=True`."""
    return tuple((v / 12.92) if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in c)


def _blend(mat):
    """Mark a material as alpha-blended for the Blender viewport / Cycles preview."""
    for attr, val in (("blend_method", "BLEND"), ("surface_render_method", "BLENDED")):
        try:
            setattr(mat, attr, val)
        except Exception:
            pass
    return mat


def material(name):
    """Create (or return the existing) flat Principled material for a palette name."""
    mat = bpy.data.materials.get(name)
    if mat is not None:
        return mat
    if name not in SPECS:
        raise KeyError("palette: unknown material '%s' (prefixes allowed: %s)" % (name, ", ".join(NAME_PREFIXES)))
    s = SPECS[name]
    color = _srgb_to_linear(s["color"]) if s.get("srgb") else s["color"]
    mat = C.simple_material(name, color, s.get("rough", 0.6), s.get("metallic", 0.0),
                            s.get("spec", 0.5), emission=s.get("emission"),
                            alpha=s.get("alpha", 1.0))
    if s.get("blend"):
        _blend(mat)
    return mat


def track_materials():
    """Dict keyed by the role names track_kit expects (asphalt, kerb_red, ...)."""
    return {role: material(name) for role, name in TRACK_ROLES.items()}
