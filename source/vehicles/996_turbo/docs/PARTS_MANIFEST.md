# Porsche 996 Turbo (NFS5 widebody, Lapis Blue) — Parts Manifest

Built from scratch in Blender from procedural meshes and procedural PBR materials. `reference/996` was used only as a measurement reference (LOD1, non-damaged Turbo widebody shell); no OBJ/MTL/texture from the reference directory is present in the scene. **No brand logo, crest, badge or lettering is modelled anywhere** (blank hood, blank wheels, plain centre caps, no plate text).

## Overall check

- Overall bounding box (model only, including mirrors and wing): **1.952 m (W) × 4.483 m (L) × 1.275 m (H)** (reference Turbo bbox 1.951 × 4.436 × 1.276 m)
- X range: -0.9760 … 0.9760 m; Y range: -2.2560 … 2.2270 m (front = −Y); Z range: 0.0000 … 1.2750 m (tyres on Z = 0)
- Wheelbase: 2.360 m (front axle Y = −1.187 m, rear axle Y = +1.173 m); tyre R = 0.315 m; front 235 mm / rear 305 mm wide; wheel centres X = ±0.7420 m (front, track 1.484 m) and ±0.7500 m (rear, track 1.500 m).
- Object totals in `Porsche_996_Turbo`: **296 parts** (21 CURVE, 4 EMPTY, 275 MESH), **150,662 triangles** after modifiers.

## Collections

| Collection | Objects (incl. empties) | Mesh | Curve | Font | Empty | Triangles |
|---|---:|---:|---:|---:|---:|---:|
| 01_Body_Shell | 2 | 2 | 0 | 0 | 0 | 21,730 |
| 02_Glazing | 4 | 4 | 0 | 0 | 0 | 4,056 |
| 03_Trim_And_Seals | 23 | 7 | 16 | 0 | 0 | 816 |
| 04_Aero_And_Vents | 19 | 19 | 0 | 0 | 0 | 3,528 |
| 05_Lighting | 36 | 36 | 0 | 0 | 0 | 8,904 |
| 06_Mirrors | 10 | 10 | 0 | 0 | 0 | 5,264 |
| 07_Wheels | 60 | 56 | 0 | 0 | 4 | 80,768 |
| 08_Interior | 98 | 93 | 5 | 0 | 0 | 17,956 |
| 09_Chassis_And_Undertray | 11 | 11 | 0 | 0 | 0 | 1,924 |
| 10_Exhaust | 8 | 8 | 0 | 0 | 0 | 1,376 |
| 11_Rear_Wing | 7 | 7 | 0 | 0 | 0 | 788 |
| 12_Front_Bumper_And_Lip | 13 | 13 | 0 | 0 | 0 | 2,648 |
| 13_Rear_Diffuser | 9 | 9 | 0 | 0 | 0 | 904 |
| **Total** | **300** | **275** | **21** | **0** | **4** | **150,662** |

### Wheel assemblies (independent, parented to `Wheel_xx_Root` empties)

Each of the four wheel collections contains 14 mesh parts: `Tire`, two `SidewallBead` rings (I/O), `RimBarrel`, `RimBarrel_Back`, `RimLip`, `Spokes` (10 blades in 5 twin pairs, 'Turbo Twist' style), `Hub`, `CenterCap` (blank, no crest), `LugBolts` (5), `BrakeDisc`, `BrakeDisc_Drilled`, `BrakeHat`, `BrakeCaliper`.

## Objects by collection

### 01_Body_Shell

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Body_Shell` | Mesh | — | Paint_LapisBlue_Metallic | 8735 | 1.868×4.436×0.766 |
| `Canopy_RoofAndPillars` | Mesh | — | Paint_LapisBlue_Metallic | 1566 | 1.580×1.950×0.485 |

### 02_Glazing

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `RearWindow_Glass` | Mesh | — | Glass_Tinted_Auto | 572 | 1.330×0.389×0.318 |
| `SideWindow_L_Glass` | Mesh | — | Glass_Tinted_Auto | 312 | 0.192×1.031×0.314 |
| `SideWindow_R_Glass` | Mesh | — | Glass_Tinted_Auto | 312 | 0.192×1.031×0.314 |
| `Windshield_Glass` | Mesh | — | Glass_Windscreen | 832 | 1.351×0.821×0.418 |

### 03_Trim_And_Seals

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `DoorHandle_L` | Mesh | — | Trim_Black_Plastic | 54 | 0.022×0.155×0.034 |
| `DoorHandle_R` | Mesh | — | Trim_Black_Plastic | 54 | 0.022×0.155×0.034 |
| `DoorSeam_L_Bottom` | Curve | — | Door_Seam | — | — |
| `DoorSeam_L_Front` | Curve | — | Door_Seam | — | — |
| `DoorSeam_L_Rear` | Curve | — | Door_Seam | — | — |
| `DoorSeam_R_Bottom` | Curve | — | Door_Seam | — | — |
| `DoorSeam_R_Front` | Curve | — | Door_Seam | — | — |
| `DoorSeam_R_Rear` | Curve | — | Door_Seam | — | — |
| `FuelDoor_Cap` | Mesh | — | Paint_LapisBlue_Metallic | 140 | 0.021×0.140×0.140 |
| `FuelDoor_Seam` | Curve | — | Door_Seam | — | — |
| `Hood_Seam` | Curve | — | Door_Seam | — | — |
| `Plate_Front` | Mesh | — | Plate_Base | 54 | 0.440×0.010×0.140 |
| `Plate_Rear` | Mesh | — | Plate_Base | 54 | 0.440×0.010×0.140 |
| `RearWindow_Trim` | Curve | — | Rubber_Trim | — | — |
| `SideWindow_L_Trim` | Curve | — | Rubber_Trim | — | — |
| `SideWindow_R_Trim` | Curve | — | Rubber_Trim | — | — |
| `Windshield_Trim` | Curve | — | Rubber_Trim | — | — |
| `Wiper_L_Arm` | Curve | — | Trim_Black_Plastic | — | — |
| `Wiper_L_Blade` | Curve | — | Trim_Black_Plastic | — | — |
| `Wiper_L_Pivot` | Mesh | — | Trim_Black_Plastic | 16 | 0.022×0.021×0.020 |
| `Wiper_R_Arm` | Curve | — | Trim_Black_Plastic | — | — |
| `Wiper_R_Blade` | Curve | — | Trim_Black_Plastic | — | — |
| `Wiper_R_Pivot` | Mesh | — | Trim_Black_Plastic | 16 | 0.022×0.021×0.020 |

### 04_Aero_And_Vents

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `EngineLid_Grille_Frame` | Mesh | — | Trim_Black_Plastic | 220 | 0.860×0.510×0.013 |
| `EngineLid_Grille_Mesh` | Mesh | — | Intake_Dark | 220 | 0.784×0.444×0.011 |
| `EngineLid_Grille_Slat_1` | Mesh | — | Trim_Black_Plastic | 60 | 0.729×0.026×0.004 |
| `EngineLid_Grille_Slat_2` | Mesh | — | Trim_Black_Plastic | 60 | 0.729×0.026×0.004 |
| `EngineLid_Grille_Slat_3` | Mesh | — | Trim_Black_Plastic | 60 | 0.729×0.026×0.004 |
| `EngineLid_Grille_Slat_4` | Mesh | — | Trim_Black_Plastic | 60 | 0.729×0.026×0.004 |
| `EngineLid_Grille_Slat_5` | Mesh | — | Trim_Black_Plastic | 60 | 0.729×0.026×0.004 |
| `EngineLid_Grille_Slat_6` | Mesh | — | Trim_Black_Plastic | 60 | 0.729×0.026×0.004 |
| `EngineLid_Grille_Slat_7` | Mesh | — | Trim_Black_Plastic | 60 | 0.729×0.026×0.004 |
| `SideIntake_L_Frame` | Mesh | — | Trim_Black_Plastic | 112 | 0.018×0.230×0.190 |
| `SideIntake_L_Mesh` | Mesh | — | Intake_Dark | 112 | 0.014×0.190×0.150 |
| `SideIntake_L_Vane_1` | Mesh | — | Paint_LapisBlue_Metallic | 36 | 0.007×0.180×0.020 |
| `SideIntake_L_Vane_2` | Mesh | — | Paint_LapisBlue_Metallic | 36 | 0.006×0.180×0.020 |
| `SideIntake_R_Frame` | Mesh | — | Trim_Black_Plastic | 112 | 0.018×0.230×0.190 |
| `SideIntake_R_Mesh` | Mesh | — | Intake_Dark | 112 | 0.014×0.190×0.150 |
| `SideIntake_R_Vane_1` | Mesh | — | Paint_LapisBlue_Metallic | 36 | 0.007×0.180×0.020 |
| `SideIntake_R_Vane_2` | Mesh | — | Paint_LapisBlue_Metallic | 36 | 0.006×0.180×0.020 |
| `SideSkirt_L` | Mesh | — | Trim_Black_Plastic | 156 | 0.215×1.680×0.090 |
| `SideSkirt_R` | Mesh | — | Trim_Black_Plastic | 156 | 0.215×1.680×0.090 |

### 05_Lighting

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Headlight_L_Gasket` | Mesh | — | Rubber_Trim | 14 | 0.372×0.400×0.182 |
| `Headlight_L_High_Bezel` | Mesh | — | Headlight_Reflector_Chrome | 144 | 0.100×0.100×0.033 |
| `Headlight_L_High_Emitter` | Mesh | — | Headlight_Projector | 288 | 0.030×0.030×0.022 |
| `Headlight_L_High_Reflector` | Mesh | — | Headlight_Reflector_Chrome | 392 | 0.062×0.062×0.032 |
| `Headlight_L_Housing` | Mesh | — | Headlight_Housing_Dark | 14 | 0.320×0.344×0.157 |
| `Headlight_L_Indicator` | Mesh | — | Indicator_Amber | 56 | 0.144×0.052×0.049 |
| `Headlight_L_Lens` | Mesh | — | Headlight_ClearLens | 42 | 0.340×0.366×0.170 |
| `Headlight_L_Low_Bezel` | Mesh | — | Headlight_Reflector_Chrome | 144 | 0.131×0.122×0.071 |
| `Headlight_L_Low_Emitter` | Mesh | — | Headlight_Projector | 288 | 0.040×0.040×0.029 |
| `Headlight_L_Low_Reflector` | Mesh | — | Headlight_Reflector_Chrome | 392 | 0.082×0.082×0.042 |
| `Headlight_R_Gasket` | Mesh | — | Rubber_Trim | 14 | 0.372×0.400×0.182 |
| `Headlight_R_High_Bezel` | Mesh | — | Headlight_Reflector_Chrome | 144 | 0.100×0.100×0.033 |
| `Headlight_R_High_Emitter` | Mesh | — | Headlight_Projector | 288 | 0.030×0.030×0.022 |
| `Headlight_R_High_Reflector` | Mesh | — | Headlight_Reflector_Chrome | 392 | 0.062×0.062×0.032 |
| `Headlight_R_Housing` | Mesh | — | Headlight_Housing_Dark | 14 | 0.320×0.344×0.157 |
| `Headlight_R_Indicator` | Mesh | — | Indicator_Amber | 56 | 0.144×0.052×0.049 |
| `Headlight_R_Lens` | Mesh | — | Headlight_ClearLens | 42 | 0.340×0.366×0.170 |
| `Headlight_R_Low_Bezel` | Mesh | — | Headlight_Reflector_Chrome | 144 | 0.131×0.121×0.073 |
| `Headlight_R_Low_Emitter` | Mesh | — | Headlight_Projector | 288 | 0.040×0.040×0.029 |
| `Headlight_R_Low_Reflector` | Mesh | — | Headlight_Reflector_Chrome | 392 | 0.082×0.082×0.042 |
| `SideMarker_L_Frame` | Mesh | — | Trim_Black_Plastic | 48 | 0.008×0.160×0.052 |
| `SideMarker_L_Lens` | Mesh | — | Indicator_Amber | 48 | 0.007×0.140×0.038 |
| `SideMarker_R_Frame` | Mesh | — | Trim_Black_Plastic | 48 | 0.008×0.160×0.052 |
| `SideMarker_R_Lens` | Mesh | — | Indicator_Amber | 48 | 0.007×0.140×0.038 |
| `TailLight_L_Amber` | Mesh | — | TailLight_Amber | 60 | 0.076×0.019×0.112 |
| `TailLight_L_Frame` | Mesh | — | Trim_Black_Plastic | 126 | 0.450×0.188×0.164 |
| `TailLight_L_Red` | Mesh | — | TailLight_Red | 84 | 0.230×0.103×0.120 |
| `TailLight_L_Reverse` | Mesh | — | TailLight_Clear | 60 | 0.060×0.004×0.108 |
| `TailLight_L_SideFrame` | Mesh | — | Trim_Black_Plastic | 72 | 0.064×0.270×0.148 |
| `TailLight_L_SideLens` | Mesh | — | TailLight_Red | 72 | 0.054×0.236×0.112 |
| `TailLight_R_Amber` | Mesh | — | TailLight_Amber | 60 | 0.076×0.019×0.112 |
| `TailLight_R_Frame` | Mesh | — | Trim_Black_Plastic | 126 | 0.450×0.188×0.164 |
| `TailLight_R_Red` | Mesh | — | TailLight_Red | 84 | 0.230×0.103×0.120 |
| `TailLight_R_Reverse` | Mesh | — | TailLight_Clear | 60 | 0.060×0.004×0.108 |
| `TailLight_R_SideFrame` | Mesh | — | Trim_Black_Plastic | 72 | 0.064×0.270×0.148 |
| `TailLight_R_SideLens` | Mesh | — | TailLight_Red | 72 | 0.054×0.236×0.112 |

### 06_Mirrors

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Mirror_L_Base` | Mesh | — | Trim_Black_Plastic | 54 | 0.060×0.105×0.026 |
| `Mirror_L_Bezel` | Mesh | — | Trim_Black_Plastic | 336 | 0.074×0.012×0.094 |
| `Mirror_L_Glass` | Mesh | — | Mirror_Glass | 336 | 0.062×0.008×0.080 |
| `Mirror_L_Housing` | Mesh | — | Paint_LapisBlue_Metallic | 648 | 0.092×0.190×0.120 |
| `Mirror_L_Stalk` | Mesh | — | Trim_Black_Plastic | 20 | 0.030×0.030×0.056 |
| `Mirror_R_Base` | Mesh | — | Trim_Black_Plastic | 54 | 0.060×0.105×0.026 |
| `Mirror_R_Bezel` | Mesh | — | Trim_Black_Plastic | 336 | 0.074×0.012×0.094 |
| `Mirror_R_Glass` | Mesh | — | Mirror_Glass | 336 | 0.062×0.008×0.080 |
| `Mirror_R_Housing` | Mesh | — | Paint_LapisBlue_Metallic | 648 | 0.092×0.190×0.120 |
| `Mirror_R_Stalk` | Mesh | — | Trim_Black_Plastic | 20 | 0.030×0.030×0.056 |

### 07_Wheels

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Wheel_FL_Root` | EMPTY | — | — | — | — |
| `Wheel_FR_Root` | EMPTY | — | — | — | — |
| `Wheel_RL_Root` | EMPTY | — | — | — | — |
| `Wheel_RR_Root` | EMPTY | — | — | — | — |
| `Wheel_FL / Wheel_FL_BrakeCaliper` | Mesh | Wheel_FL_Root | Brake_Caliper_Red | 150 | 0.042×0.098×0.092 |
| `Wheel_FL / Wheel_FL_BrakeDisc` | Mesh | Wheel_FL_Root | Brake_Disc_Steel | 320 | 0.021×0.332×0.332 |
| `Wheel_FL / Wheel_FL_BrakeDisc_Drilled` | Mesh | Wheel_FL_Root | Intake_Dark | 580 | 0.002×0.323×0.326 |
| `Wheel_FL / Wheel_FL_BrakeHat` | Mesh | Wheel_FL_Root | Brake_Hat | 288 | 0.045×0.156×0.156 |
| `Wheel_FL / Wheel_FL_CenterCap` | Mesh | Wheel_FL_Root | Rim_Silver | 192 | 0.007×0.080×0.080 |
| `Wheel_FL / Wheel_FL_Hub` | Mesh | Wheel_FL_Root | Rim_Silver | 448 | 0.052×0.160×0.160 |
| `Wheel_FL / Wheel_FL_LugBolts` | Mesh | Wheel_FL_Root | Chrome_Polished | 80 | 0.016×0.126×0.121 |
| `Wheel_FL / Wheel_FL_RimBarrel` | Mesh | Wheel_FL_Root | Rim_Silver | 768 | 0.208×0.486×0.486 |
| `Wheel_FL / Wheel_FL_RimBarrel_Back` | Mesh | Wheel_FL_Root | Rim_Barrel_Dark | 256 | 0.125×0.416×0.416 |
| `Wheel_FL / Wheel_FL_RimLip` | Mesh | Wheel_FL_Root | Rim_Silver_Bright | 1152 | 0.011×0.478×0.478 |
| `Wheel_FL / Wheel_FL_SidewallBead_I` | Mesh | Wheel_FL_Root | Tire_Rubber | 960 | 0.004×0.564×0.564 |
| `Wheel_FL / Wheel_FL_SidewallBead_O` | Mesh | Wheel_FL_Root | Tire_Rubber | 960 | 0.004×0.564×0.564 |
| `Wheel_FL / Wheel_FL_Spokes` | Mesh | Wheel_FL_Root | Rim_Silver | 1020 | 0.053×0.447×0.447 |
| `Wheel_FL / Wheel_FL_Tire` | Mesh | Wheel_FL_Root | Tire_Rubber | 2688 | 0.235×0.630×0.630 |
| `Wheel_FR / Wheel_FR_BrakeCaliper` | Mesh | Wheel_FR_Root | Brake_Caliper_Red | 150 | 0.042×0.098×0.092 |
| `Wheel_FR / Wheel_FR_BrakeDisc` | Mesh | Wheel_FR_Root | Brake_Disc_Steel | 320 | 0.021×0.332×0.332 |
| `Wheel_FR / Wheel_FR_BrakeDisc_Drilled` | Mesh | Wheel_FR_Root | Intake_Dark | 580 | 0.002×0.323×0.326 |
| `Wheel_FR / Wheel_FR_BrakeHat` | Mesh | Wheel_FR_Root | Brake_Hat | 288 | 0.045×0.156×0.156 |
| `Wheel_FR / Wheel_FR_CenterCap` | Mesh | Wheel_FR_Root | Rim_Silver | 192 | 0.007×0.080×0.080 |
| `Wheel_FR / Wheel_FR_Hub` | Mesh | Wheel_FR_Root | Rim_Silver | 448 | 0.052×0.160×0.160 |
| `Wheel_FR / Wheel_FR_LugBolts` | Mesh | Wheel_FR_Root | Chrome_Polished | 80 | 0.016×0.126×0.121 |
| `Wheel_FR / Wheel_FR_RimBarrel` | Mesh | Wheel_FR_Root | Rim_Silver | 768 | 0.208×0.486×0.486 |
| `Wheel_FR / Wheel_FR_RimBarrel_Back` | Mesh | Wheel_FR_Root | Rim_Barrel_Dark | 256 | 0.125×0.416×0.416 |
| `Wheel_FR / Wheel_FR_RimLip` | Mesh | Wheel_FR_Root | Rim_Silver_Bright | 1152 | 0.011×0.478×0.478 |
| `Wheel_FR / Wheel_FR_SidewallBead_I` | Mesh | Wheel_FR_Root | Tire_Rubber | 960 | 0.004×0.564×0.564 |
| `Wheel_FR / Wheel_FR_SidewallBead_O` | Mesh | Wheel_FR_Root | Tire_Rubber | 960 | 0.004×0.564×0.564 |
| `Wheel_FR / Wheel_FR_Spokes` | Mesh | Wheel_FR_Root | Rim_Silver | 1020 | 0.053×0.447×0.447 |
| `Wheel_FR / Wheel_FR_Tire` | Mesh | Wheel_FR_Root | Tire_Rubber | 2688 | 0.235×0.630×0.630 |
| `Wheel_RL / Wheel_RL_BrakeCaliper` | Mesh | Wheel_RL_Root | Brake_Caliper_Red | 150 | 0.055×0.098×0.092 |
| `Wheel_RL / Wheel_RL_BrakeDisc` | Mesh | Wheel_RL_Root | Brake_Disc_Steel | 320 | 0.027×0.340×0.340 |
| `Wheel_RL / Wheel_RL_BrakeDisc_Drilled` | Mesh | Wheel_RL_Root | Intake_Dark | 580 | 0.002×0.323×0.326 |
| `Wheel_RL / Wheel_RL_BrakeHat` | Mesh | Wheel_RL_Root | Brake_Hat | 288 | 0.058×0.156×0.156 |
| `Wheel_RL / Wheel_RL_CenterCap` | Mesh | Wheel_RL_Root | Rim_Silver | 192 | 0.009×0.080×0.080 |
| `Wheel_RL / Wheel_RL_Hub` | Mesh | Wheel_RL_Root | Rim_Silver | 448 | 0.067×0.160×0.160 |
| `Wheel_RL / Wheel_RL_LugBolts` | Mesh | Wheel_RL_Root | Chrome_Polished | 80 | 0.016×0.126×0.121 |
| `Wheel_RL / Wheel_RL_RimBarrel` | Mesh | Wheel_RL_Root | Rim_Silver | 768 | 0.270×0.498×0.498 |
| `Wheel_RL / Wheel_RL_RimBarrel_Back` | Mesh | Wheel_RL_Root | Rim_Barrel_Dark | 256 | 0.162×0.428×0.428 |
| `Wheel_RL / Wheel_RL_RimLip` | Mesh | Wheel_RL_Root | Rim_Silver_Bright | 1152 | 0.011×0.490×0.490 |
| `Wheel_RL / Wheel_RL_SidewallBead_I` | Mesh | Wheel_RL_Root | Tire_Rubber | 960 | 0.004×0.576×0.576 |
| `Wheel_RL / Wheel_RL_SidewallBead_O` | Mesh | Wheel_RL_Root | Tire_Rubber | 960 | 0.004×0.576×0.576 |
| `Wheel_RL / Wheel_RL_Spokes` | Mesh | Wheel_RL_Root | Rim_Silver | 1020 | 0.060×0.459×0.459 |
| `Wheel_RL / Wheel_RL_Tire` | Mesh | Wheel_RL_Root | Tire_Rubber | 2688 | 0.305×0.630×0.630 |
| `Wheel_RR / Wheel_RR_BrakeCaliper` | Mesh | Wheel_RR_Root | Brake_Caliper_Red | 150 | 0.055×0.098×0.092 |
| `Wheel_RR / Wheel_RR_BrakeDisc` | Mesh | Wheel_RR_Root | Brake_Disc_Steel | 320 | 0.027×0.340×0.340 |
| `Wheel_RR / Wheel_RR_BrakeDisc_Drilled` | Mesh | Wheel_RR_Root | Intake_Dark | 580 | 0.002×0.323×0.326 |
| `Wheel_RR / Wheel_RR_BrakeHat` | Mesh | Wheel_RR_Root | Brake_Hat | 288 | 0.058×0.156×0.156 |
| `Wheel_RR / Wheel_RR_CenterCap` | Mesh | Wheel_RR_Root | Rim_Silver | 192 | 0.009×0.080×0.080 |
| `Wheel_RR / Wheel_RR_Hub` | Mesh | Wheel_RR_Root | Rim_Silver | 448 | 0.067×0.160×0.160 |
| `Wheel_RR / Wheel_RR_LugBolts` | Mesh | Wheel_RR_Root | Chrome_Polished | 80 | 0.016×0.126×0.121 |
| `Wheel_RR / Wheel_RR_RimBarrel` | Mesh | Wheel_RR_Root | Rim_Silver | 768 | 0.270×0.498×0.498 |
| `Wheel_RR / Wheel_RR_RimBarrel_Back` | Mesh | Wheel_RR_Root | Rim_Barrel_Dark | 256 | 0.162×0.428×0.428 |
| `Wheel_RR / Wheel_RR_RimLip` | Mesh | Wheel_RR_Root | Rim_Silver_Bright | 1152 | 0.011×0.490×0.490 |
| `Wheel_RR / Wheel_RR_SidewallBead_I` | Mesh | Wheel_RR_Root | Tire_Rubber | 960 | 0.004×0.576×0.576 |
| `Wheel_RR / Wheel_RR_SidewallBead_O` | Mesh | Wheel_RR_Root | Tire_Rubber | 960 | 0.004×0.576×0.576 |
| `Wheel_RR / Wheel_RR_Spokes` | Mesh | Wheel_RR_Root | Rim_Silver | 1020 | 0.060×0.459×0.459 |
| `Wheel_RR / Wheel_RR_Tire` | Mesh | Wheel_RR_Root | Tire_Rubber | 2688 | 0.305×0.630×0.630 |

### 08_Interior

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Canopy_Headliner` | Mesh | — | Interior_Alcantara_Charcoal | 1566 | 1.556×1.950×0.485 |
| `Interior_CenterConsole` | Mesh | — | Interior_Plastic_Dark | 54 | 0.190×0.740×0.200 |
| `Interior_CenterStack` | Mesh | — | Interior_Plastic_Dark | 54 | 0.320×0.080×0.340 |
| `Interior_Climate_Knob_1` | Mesh | — | Interior_Trim_Silver | 122 | 0.034×0.020×0.034 |
| `Interior_Climate_Knob_2` | Mesh | — | Interior_Trim_Silver | 122 | 0.034×0.020×0.034 |
| `Interior_Climate_Knob_3` | Mesh | — | Interior_Trim_Silver | 122 | 0.034×0.020×0.034 |
| `Interior_Console_Armrest` | Mesh | — | Interior_Leather_Black | 54 | 0.170×0.270×0.060 |
| `Interior_Dash_Cowl` | Mesh | — | Interior_Alcantara_Charcoal | 640 | 1.320×0.420×0.116 |
| `Interior_Dashboard` | Mesh | — | Interior_Alcantara_Charcoal | 98 | 1.400×0.360×0.150 |
| `Interior_Dashboard_Fascia` | Mesh | — | Interior_Plastic_Dark | 54 | 1.360×0.070×0.130 |
| `Interior_DoorArmrest_L` | Mesh | — | Interior_Leather_Black | 54 | 0.070×0.420×0.050 |
| `Interior_DoorArmrest_R` | Mesh | — | Interior_Leather_Black | 54 | 0.070×0.420×0.050 |
| `Interior_DoorCap_L` | Mesh | — | Interior_Alcantara_Charcoal | 26 | 0.030×0.860×0.045 |
| `Interior_DoorCap_R` | Mesh | — | Interior_Alcantara_Charcoal | 26 | 0.030×0.860×0.045 |
| `Interior_DoorCard_L` | Mesh | — | Interior_Plastic_Dark | 54 | 0.030×0.860×0.500 |
| `Interior_DoorCard_R` | Mesh | — | Interior_Plastic_Dark | 54 | 0.030×0.860×0.500 |
| `Interior_DoorPull_L` | Mesh | — | Interior_Trim_Silver | 26 | 0.020×0.120×0.022 |
| `Interior_DoorPull_R` | Mesh | — | Interior_Trim_Silver | 26 | 0.020×0.120×0.022 |
| `Interior_Floor_Carpet` | Mesh | — | Interior_Carpet | 26 | 1.380×1.750×0.025 |
| `Interior_Footwell_Panel` | Mesh | — | Interior_Plastic_Dark | 26 | 1.400×0.030×0.480 |
| `Interior_Gauge_Fuel_Bezel` | Curve | — | Chrome_Polished | — | — |
| `Interior_Gauge_Fuel_Face` | Mesh | — | Interior_GaugeFace | 202 | 0.066×0.066×0.008 |
| `Interior_Gauge_Fuel_Hub` | Mesh | — | Chrome_Polished | 18 | 0.013×0.013×0.010 |
| `Interior_Gauge_Fuel_Needle` | Mesh | — | Interior_GaugeNeedle | 6 | 0.004×0.028×0.002 |
| `Interior_Gauge_Fuel_Ticks` | Mesh | — | Interior_Trim_Silver | 10 | 0.061×0.053×0.000 |
| `Interior_Gauge_OilPressure_Bezel` | Curve | — | Chrome_Polished | — | — |
| `Interior_Gauge_OilPressure_Face` | Mesh | — | Interior_GaugeFace | 202 | 0.084×0.084×0.008 |
| `Interior_Gauge_OilPressure_Hub` | Mesh | — | Chrome_Polished | 18 | 0.013×0.013×0.010 |
| `Interior_Gauge_OilPressure_Needle` | Mesh | — | Interior_GaugeNeedle | 6 | 0.004×0.035×0.002 |
| `Interior_Gauge_OilPressure_Ticks` | Mesh | — | Interior_Trim_Silver | 10 | 0.078×0.068×0.000 |
| `Interior_Gauge_Speedo_Bezel` | Curve | — | Chrome_Polished | — | — |
| `Interior_Gauge_Speedo_Face` | Mesh | — | Interior_GaugeFace | 202 | 0.084×0.084×0.008 |
| `Interior_Gauge_Speedo_Hub` | Mesh | — | Chrome_Polished | 18 | 0.013×0.013×0.010 |
| `Interior_Gauge_Speedo_Needle` | Mesh | — | Interior_GaugeNeedle | 6 | 0.004×0.035×0.002 |
| `Interior_Gauge_Speedo_Ticks` | Mesh | — | Interior_Trim_Silver | 10 | 0.078×0.068×0.000 |
| `Interior_Gauge_Tach_Bezel` | Curve | — | Chrome_Polished | — | — |
| `Interior_Gauge_Tach_Face` | Mesh | — | Interior_GaugeFace | 202 | 0.094×0.094×0.008 |
| `Interior_Gauge_Tach_Hub` | Mesh | — | Chrome_Polished | 18 | 0.013×0.013×0.010 |
| `Interior_Gauge_Tach_Needle` | Mesh | — | Interior_GaugeNeedle | 6 | 0.003×0.039×0.002 |
| `Interior_Gauge_Tach_Ticks` | Mesh | — | Interior_Trim_Silver | 10 | 0.087×0.076×0.000 |
| `Interior_Gauge_Temp_Bezel` | Curve | — | Chrome_Polished | — | — |
| `Interior_Gauge_Temp_Face` | Mesh | — | Interior_GaugeFace | 202 | 0.066×0.066×0.008 |
| `Interior_Gauge_Temp_Hub` | Mesh | — | Chrome_Polished | 18 | 0.013×0.013×0.010 |
| `Interior_Gauge_Temp_Needle` | Mesh | — | Interior_GaugeNeedle | 6 | 0.004×0.028×0.002 |
| `Interior_Gauge_Temp_Ticks` | Mesh | — | Interior_Trim_Silver | 10 | 0.061×0.053×0.000 |
| `Interior_GearBoot` | Mesh | — | Interior_Leather_Black | 30 | 0.110×0.110×0.085 |
| `Interior_GearKnob` | Mesh | — | Interior_Leather_Black | 392 | 0.062×0.062×0.066 |
| `Interior_GearLever` | Mesh | — | Aluminum_Satin | 22 | 0.020×0.020×0.150 |
| `Interior_Handbrake` | Mesh | — | Interior_Leather_Black | 54 | 0.034×0.185×0.036 |
| `Interior_Handbrake_Button` | Mesh | — | Chrome_Polished | 16 | 0.016×0.020×0.016 |
| `Interior_HeadUnit` | Mesh | — | Underbody_Plastic_Dark | 26 | 0.190×0.020×0.085 |
| `Interior_Instrument_Binnacle` | Mesh | — | Interior_Alcantara_Charcoal | 640 | 0.550×0.160×0.164 |
| `Interior_Parcel_Shelf` | Mesh | — | Interior_Carpet | 26 | 1.380×0.200×0.030 |
| `Interior_RearSeat_Back_L` | Mesh | — | Interior_Leather_Black | 98 | 0.400×0.085×0.420 |
| `Interior_RearSeat_Back_R` | Mesh | — | Interior_Leather_Black | 98 | 0.400×0.085×0.420 |
| `Interior_RearSeat_Cushion` | Mesh | — | Interior_Leather_Black | 98 | 0.920×0.340×0.095 |
| `Interior_RearSeat_Insert_L` | Mesh | — | Interior_Alcantara_Charcoal | 54 | 0.190×0.090×0.320 |
| `Interior_RearSeat_Insert_R` | Mesh | — | Interior_Alcantara_Charcoal | 54 | 0.190×0.090×0.320 |
| `Interior_Rear_Bulkhead` | Mesh | — | Interior_Carpet | 26 | 1.400×0.040×0.600 |
| `Interior_Seat_L_Backrest` | Mesh | — | Interior_Leather_Black | 98 | 0.440×0.105×0.741 |
| `Interior_Seat_L_Bolster_Back_L` | Mesh | — | Interior_Leather_Black | 54 | 0.070×0.130×0.656 |
| `Interior_Seat_L_Bolster_Back_R` | Mesh | — | Interior_Leather_Black | 54 | 0.070×0.130×0.656 |
| `Interior_Seat_L_Bolster_Cushion_L` | Mesh | — | Interior_Leather_Black | 54 | 0.070×0.450×0.130 |
| `Interior_Seat_L_Bolster_Cushion_R` | Mesh | — | Interior_Leather_Black | 54 | 0.070×0.450×0.130 |
| `Interior_Seat_L_Cushion` | Mesh | — | Interior_Leather_Black | 98 | 0.440×0.500×0.105 |
| `Interior_Seat_L_Headrest` | Mesh | — | Interior_Leather_Black | 98 | 0.270×0.110×0.170 |
| `Interior_Seat_L_Insert_Back` | Mesh | — | Interior_Alcantara_Charcoal | 54 | 0.200×0.110×0.547 |
| `Interior_Seat_L_Insert_Cushion` | Mesh | — | Interior_Alcantara_Charcoal | 54 | 0.200×0.420×0.109 |
| `Interior_Seat_L_Rail` | Mesh | — | Underbody_Plastic_Dark | 54 | 0.400×0.500×0.040 |
| `Interior_Seat_R_Backrest` | Mesh | — | Interior_Leather_Black | 98 | 0.440×0.105×0.741 |
| `Interior_Seat_R_Bolster_Back_L` | Mesh | — | Interior_Leather_Black | 54 | 0.070×0.130×0.656 |
| `Interior_Seat_R_Bolster_Back_R` | Mesh | — | Interior_Leather_Black | 54 | 0.070×0.130×0.656 |
| `Interior_Seat_R_Bolster_Cushion_L` | Mesh | — | Interior_Leather_Black | 54 | 0.070×0.450×0.130 |
| `Interior_Seat_R_Bolster_Cushion_R` | Mesh | — | Interior_Leather_Black | 54 | 0.070×0.450×0.130 |
| `Interior_Seat_R_Cushion` | Mesh | — | Interior_Leather_Black | 98 | 0.440×0.500×0.105 |
| `Interior_Seat_R_Headrest` | Mesh | — | Interior_Leather_Black | 98 | 0.270×0.110×0.170 |
| `Interior_Seat_R_Insert_Back` | Mesh | — | Interior_Alcantara_Charcoal | 54 | 0.200×0.110×0.547 |
| `Interior_Seat_R_Insert_Cushion` | Mesh | — | Interior_Alcantara_Charcoal | 54 | 0.200×0.420×0.109 |
| `Interior_Seat_R_Rail` | Mesh | — | Underbody_Plastic_Dark | 54 | 0.400×0.500×0.040 |
| `Interior_SideVent_L` | Mesh | — | Trim_Black_Plastic | 26 | 0.085×0.030×0.055 |
| `Interior_SideVent_R` | Mesh | — | Trim_Black_Plastic | 26 | 0.085×0.030×0.055 |
| `Interior_SteeringWheel_Hub` | Mesh | — | Interior_Leather_Black | 98 | 0.140×0.118×0.052 |
| `Interior_SteeringWheel_HubTrim` | Mesh | — | Interior_Trim_Silver | 26 | 0.148×0.126×0.010 |
| `Interior_SteeringWheel_Rim` | Mesh | — | Interior_Leather_Black | 784 | 0.382×0.382×0.037 |
| `Interior_SteeringWheel_SpokeInsert_Bottom` | Mesh | — | Interior_Trim_Silver | 26 | 0.014×0.100×0.007 |
| `Interior_SteeringWheel_SpokeInsert_L` | Mesh | — | Interior_Trim_Silver | 26 | 0.110×0.014×0.007 |
| `Interior_SteeringWheel_SpokeInsert_R` | Mesh | — | Interior_Trim_Silver | 26 | 0.110×0.014×0.007 |
| `Interior_SteeringWheel_Spoke_Bottom` | Mesh | — | Interior_Plastic_Dark | 54 | 0.032×0.120×0.020 |
| `Interior_SteeringWheel_Spoke_L` | Mesh | — | Interior_Plastic_Dark | 54 | 0.130×0.032×0.020 |
| `Interior_SteeringWheel_Spoke_R` | Mesh | — | Interior_Plastic_Dark | 54 | 0.130×0.032×0.020 |
| `Interior_Steering_Column` | Mesh | — | Interior_Plastic_Dark | 22 | 0.052×0.052×0.230 |
| `Interior_Transmission_Tunnel` | Mesh | — | Interior_Carpet | 54 | 0.240×1.460×0.160 |
| `Interior_Vent_L_Frame` | Mesh | — | Trim_Black_Plastic | 26 | 0.105×0.016×0.048 |
| `Interior_Vent_L_Slat_1` | Mesh | — | Interior_Trim_Silver | 26 | 0.088×0.010×0.006 |
| `Interior_Vent_L_Slat_2` | Mesh | — | Interior_Trim_Silver | 26 | 0.088×0.010×0.006 |
| `Interior_Vent_R_Frame` | Mesh | — | Trim_Black_Plastic | 26 | 0.105×0.016×0.048 |
| `Interior_Vent_R_Slat_1` | Mesh | — | Interior_Trim_Silver | 26 | 0.088×0.010×0.006 |
| `Interior_Vent_R_Slat_2` | Mesh | — | Interior_Trim_Silver | 26 | 0.088×0.010×0.006 |

### 09_Chassis_And_Undertray

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Chassis_SideRail_L` | Mesh | — | Underbody_Plastic_Dark | 54 | 0.055×2.600×0.070 |
| `Chassis_SideRail_R` | Mesh | — | Underbody_Plastic_Dark | 54 | 0.055×2.600×0.070 |
| `Chassis_Undertray` | Mesh | — | Underbody_Plastic_Dark | 54 | 1.720×3.880×0.016 |
| `WheelWell_Back_FL` | Mesh | — | Intake_Dark | 44 | 0.000×0.664×0.467 |
| `WheelWell_Back_FR` | Mesh | — | Intake_Dark | 44 | 0.000×0.664×0.467 |
| `WheelWell_Back_RL` | Mesh | — | Intake_Dark | 44 | 0.000×0.668×0.470 |
| `WheelWell_Back_RR` | Mesh | — | Intake_Dark | 44 | 0.000×0.668×0.470 |
| `WheelWell_Liner_FL` | Mesh | — | Intake_Dark | 178 | 0.366×0.684×0.481 |
| `WheelWell_Liner_FR` | Mesh | — | Intake_Dark | 178 | 0.366×0.684×0.481 |
| `WheelWell_Liner_RL` | Mesh | — | Intake_Dark | 178 | 0.450×0.688×0.484 |
| `WheelWell_Liner_RR` | Mesh | — | Intake_Dark | 178 | 0.450×0.688×0.484 |

### 10_Exhaust

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Exhaust_L_Hanger` | Mesh | — | Aluminum_Satin | 26 | 0.030×0.060×0.045 |
| `Exhaust_L_Pipe` | Mesh | — | Aluminum_Satin | 26 | 0.060×0.720×0.060 |
| `Exhaust_L_Throat` | Mesh | — | Intake_Dark | 34 | 0.076×0.114×0.076 |
| `Exhaust_L_Tip` | Mesh | — | Chrome_Polished | 182 | 0.096×0.120×0.096 |
| `Exhaust_R_Hanger` | Mesh | — | Aluminum_Satin | 26 | 0.030×0.060×0.045 |
| `Exhaust_R_Pipe` | Mesh | — | Aluminum_Satin | 26 | 0.060×0.720×0.060 |
| `Exhaust_R_Throat` | Mesh | — | Intake_Dark | 34 | 0.076×0.114×0.076 |
| `Exhaust_R_Tip` | Mesh | — | Chrome_Polished | 182 | 0.096×0.120×0.096 |

### 11_Rear_Wing

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `RearWing_Blade` | Mesh | — | Paint_LapisBlue_Metallic | 58 | 0.452×0.052×1.004 |
| `RearWing_Endplate_L` | Mesh | — | Paint_LapisBlue_Metallic | 64 | 0.424×0.076×0.016 |
| `RearWing_Endplate_R` | Mesh | — | Paint_LapisBlue_Metallic | 64 | 0.424×0.076×0.016 |
| `RearWing_Foot_L` | Mesh | — | Trim_Black_Plastic | 54 | 0.080×0.150×0.016 |
| `RearWing_Foot_R` | Mesh | — | Trim_Black_Plastic | 54 | 0.080×0.150×0.016 |
| `RearWing_Upright_L` | Mesh | — | Paint_LapisBlue_Metallic | 46 | 0.183×0.045×0.040 |
| `RearWing_Upright_R` | Mesh | — | Paint_LapisBlue_Metallic | 46 | 0.183×0.045×0.040 |

### 12_Front_Bumper_And_Lip

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Front_Intake_Center_Frame` | Mesh | — | Trim_Black_Plastic | 160 | 0.670×0.000×0.180 |
| `Front_Intake_Center_Mesh` | Mesh | — | Intake_Dark | 140 | 0.620×0.000×0.140 |
| `Front_Intake_Center_Slat_1` | Mesh | — | Trim_Black_Plastic | 72 | 0.570×0.000×0.018 |
| `Front_Intake_Center_Slat_2` | Mesh | — | Trim_Black_Plastic | 72 | 0.570×0.000×0.018 |
| `Front_Intake_L_Frame` | Mesh | — | Trim_Black_Plastic | 128 | 0.260×0.048×0.160 |
| `Front_Intake_L_Mesh` | Mesh | — | Intake_Dark | 112 | 0.224×0.038×0.124 |
| `Front_Intake_L_Slat_1` | Mesh | — | Trim_Black_Plastic | 56 | 0.190×0.030×0.016 |
| `Front_Intake_L_Slat_2` | Mesh | — | Trim_Black_Plastic | 56 | 0.190×0.026×0.016 |
| `Front_Intake_R_Frame` | Mesh | — | Trim_Black_Plastic | 128 | 0.260×0.048×0.160 |
| `Front_Intake_R_Mesh` | Mesh | — | Intake_Dark | 112 | 0.224×0.039×0.124 |
| `Front_Intake_R_Slat_1` | Mesh | — | Trim_Black_Plastic | 56 | 0.190×0.030×0.016 |
| `Front_Intake_R_Slat_2` | Mesh | — | Trim_Black_Plastic | 56 | 0.190×0.026×0.016 |
| `Front_Lip_Spoiler` | Mesh | — | Trim_Black_Plastic | 161 | 1.668×0.307×0.024 |

### 13_Rear_Diffuser

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Rear_Diffuser_Fin_1` | Mesh | — | Underbody_Plastic_Dark | 26 | 0.016×0.190×0.085 |
| `Rear_Diffuser_Fin_2` | Mesh | — | Underbody_Plastic_Dark | 26 | 0.016×0.190×0.085 |
| `Rear_Diffuser_Fin_3` | Mesh | — | Underbody_Plastic_Dark | 26 | 0.016×0.190×0.085 |
| `Rear_Diffuser_Fin_4` | Mesh | — | Underbody_Plastic_Dark | 26 | 0.016×0.190×0.085 |
| `Rear_Diffuser_Fin_5` | Mesh | — | Underbody_Plastic_Dark | 26 | 0.016×0.190×0.085 |
| `Rear_Diffuser_Lip` | Mesh | — | Underbody_Plastic_Dark | 54 | 0.245×0.064×1.440 |
| `Rear_Reflector_L` | Mesh | — | TailLight_Red | 40 | 0.160×0.021×0.036 |
| `Rear_Reflector_R` | Mesh | — | TailLight_Red | 40 | 0.160×0.021×0.036 |
| `Rear_Valance_Panel` | Mesh | — | Trim_Black_Plastic | 208 | 1.420×0.098×0.140 |

## Studio (not part of the car, collection `STUDIO`)

`CAM_01_Front34`, `CAM_02_Rear34`, `CAM_03_SideOrtho`, `CAM_04_TopOrtho`, `STUDIO_Cyclorama`, `STUDIO_Softbox_Fill`, `STUDIO_Softbox_Key`, `STUDIO_Softbox_Rim`, `STUDIO_Strip_Left`, `STUDIO_Strip_Right`, `STUDIO_Strip_Roof`.

Cameras: `CAM_01_Front34` (85 mm, 3/4 front-left), `CAM_02_Rear34` (85 mm, 3/4 rear-right), `CAM_03_SideOrtho`, `CAM_04_TopOrtho`. Renderer: Cycles, AgX Medium High Contrast, 96 samples + OIDN denoise.
