# Ferrari F40 (1987, logo-free) — Parts Manifest

Built from scratch in Blender from procedural meshes and procedural PBR materials. Public published F40 dimensions (4.358 × 1.972 × 1.124 m, wheelbase 2.450 m, tracks 1.591 / 1.606 m) were used for proportion calibration only; no OBJ/MTL/texture from any reference directory is present in the scene. **No brand logo, crest, badge or lettering is modelled anywhere** (blank hood, blank wheels, plain centre caps, plain tail panel, no plate text).

## Overall check

- Overall bounding box (model only, including mirrors and wing): **1.978 m (W) × 4.440 m (L) × 1.227 m (H)** (published F40 1.972 × 4.358 × 1.124 m)
- X range: -0.9892 … 0.9892 m; Y range: -2.2200 … 2.2200 m (front = −Y); Z range: 0.0000 … 1.2270 m (tyres on Z = 0)
- Wheelbase: 2.450 m (front axle Y = −1.230 m, rear axle Y = +1.220 m); tyre R = 0.322 m front / 0.333 m rear; front 235 mm / rear 335 mm wide; wheel centres X = ±0.7955 m (front, track 1.591 m) and ±0.8030 m (rear, track 1.606 m).
- Object totals in `Ferrari_F40`: **299 parts** (29 CURVE, 4 EMPTY, 270 MESH), **145,882 triangles** after modifiers.

## Collections

| Collection | Objects (incl. empties) | Mesh | Curve | Font | Empty | Triangles |
|---|---:|---:|---:|---:|---:|---:|
| 01_Body_Shell | 2 | 2 | 0 | 0 | 0 | 20,990 |
| 02_Glazing | 4 | 4 | 0 | 0 | 0 | 4,056 |
| 03_Trim_And_Seals | 23 | 7 | 16 | 0 | 0 | 920 |
| 04_Aero_And_Vents | 23 | 23 | 0 | 0 | 0 | 4,828 |
| 05_Lighting | 42 | 34 | 8 | 0 | 0 | 12,720 |
| 06_Mirrors | 10 | 10 | 0 | 0 | 0 | 1,032 |
| 07_Wheels | 60 | 56 | 0 | 0 | 4 | 76,688 |
| 08_Interior | 93 | 88 | 5 | 0 | 0 | 16,996 |
| 09_Chassis_And_Undertray | 11 | 11 | 0 | 0 | 0 | 1,924 |
| 10_Exhaust | 8 | 8 | 0 | 0 | 0 | 1,376 |
| 11_Rear_Wing | 7 | 7 | 0 | 0 | 0 | 900 |
| 12_Front_Bumper_And_Lip | 13 | 13 | 0 | 0 | 0 | 2,708 |
| 13_Rear_Diffuser | 7 | 7 | 0 | 0 | 0 | 744 |
| **Total** | **303** | **270** | **29** | **0** | **4** | **145,882** |

### Wheel assemblies (independent, parented to `Wheel_xx_Root` empties)

Each of the four wheel collections contains 14 mesh parts: `Tire`, two `SidewallBead` rings (I/O), `RimBarrel`, `RimBarrel_Back`, `RimLip`, `Spokes` (5 broad tapered star spokes), `Hub`, `CenterCap` (blank, no crest), `LugBolts` (5), `BrakeDisc`, `BrakeDisc_Drilled`, `BrakeHat`, `BrakeCaliper`.

## Objects by collection

### 01_Body_Shell

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Body_Shell` | Mesh | — | Paint_RossoCorsa | 8461 | 1.972×4.358×0.777 |
| `Canopy_RoofAndPillars` | Mesh | — | Paint_RossoCorsa | 1508 | 1.428×1.750×0.449 |

### 02_Glazing

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `RearWindow_Glass` | Mesh | — | Glass_Tinted_Auto | 572 | 1.163×0.406×0.245 |
| `SideWindow_L_Glass` | Mesh | — | Glass_Tinted_Auto | 312 | 0.226×1.083×0.348 |
| `SideWindow_R_Glass` | Mesh | — | Glass_Tinted_Auto | 312 | 0.226×1.083×0.348 |
| `Windshield_Glass` | Mesh | — | Glass_Windscreen | 832 | 1.148×0.652×0.352 |

### 03_Trim_And_Seals

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `DoorHandle_L` | Mesh | — | Trim_Black_Plastic | 54 | 0.020×0.135×0.030 |
| `DoorHandle_R` | Mesh | — | Trim_Black_Plastic | 54 | 0.020×0.135×0.030 |
| `DoorSeam_L_Bottom` | Curve | — | Door_Seam | — | — |
| `DoorSeam_L_Front` | Curve | — | Door_Seam | — | — |
| `DoorSeam_L_Rear` | Curve | — | Door_Seam | — | — |
| `DoorSeam_R_Bottom` | Curve | — | Door_Seam | — | — |
| `DoorSeam_R_Front` | Curve | — | Door_Seam | — | — |
| `DoorSeam_R_Rear` | Curve | — | Door_Seam | — | — |
| `FuelDoor_Cap` | Mesh | — | Paint_RossoCorsa | 192 | 0.010×0.124×0.124 |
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
| `EngineLid_Grille_Frame` | Mesh | — | Trim_Black_Plastic | 336 | 1.020×0.700×0.021 |
| `EngineLid_Grille_Mesh` | Mesh | — | Intake_Dark | 336 | 0.936×0.624×0.017 |
| `EngineLid_Grille_Slat_1` | Mesh | — | Trim_Black_Plastic | 66 | 0.891×0.026×0.009 |
| `EngineLid_Grille_Slat_10` | Mesh | — | Trim_Black_Plastic | 66 | 0.891×0.026×0.008 |
| `EngineLid_Grille_Slat_11` | Mesh | — | Trim_Black_Plastic | 66 | 0.891×0.026×0.009 |
| `EngineLid_Grille_Slat_2` | Mesh | — | Trim_Black_Plastic | 66 | 0.891×0.026×0.009 |
| `EngineLid_Grille_Slat_3` | Mesh | — | Trim_Black_Plastic | 66 | 0.891×0.026×0.009 |
| `EngineLid_Grille_Slat_4` | Mesh | — | Trim_Black_Plastic | 66 | 0.891×0.026×0.008 |
| `EngineLid_Grille_Slat_5` | Mesh | — | Trim_Black_Plastic | 66 | 0.891×0.026×0.008 |
| `EngineLid_Grille_Slat_6` | Mesh | — | Trim_Black_Plastic | 66 | 0.891×0.026×0.008 |
| `EngineLid_Grille_Slat_7` | Mesh | — | Trim_Black_Plastic | 66 | 0.891×0.026×0.008 |
| `EngineLid_Grille_Slat_8` | Mesh | — | Trim_Black_Plastic | 66 | 0.891×0.026×0.008 |
| `EngineLid_Grille_Slat_9` | Mesh | — | Trim_Black_Plastic | 66 | 0.891×0.026×0.008 |
| `SideIntake_L_Frame` | Mesh | — | Trim_Black_Plastic | 128 | 0.013×0.304×0.192 |
| `SideIntake_L_Mesh` | Mesh | — | Intake_Dark | 128 | 0.011×0.260×0.152 |
| `SideIntake_L_Vane_1` | Mesh | — | Interior_Trim_Silver | 42 | 0.006×0.248×0.022 |
| `SideIntake_L_Vane_2` | Mesh | — | Interior_Trim_Silver | 42 | 0.006×0.248×0.022 |
| `SideIntake_R_Frame` | Mesh | — | Trim_Black_Plastic | 128 | 0.013×0.304×0.192 |
| `SideIntake_R_Mesh` | Mesh | — | Intake_Dark | 128 | 0.011×0.260×0.152 |
| `SideIntake_R_Vane_1` | Mesh | — | Interior_Trim_Silver | 42 | 0.006×0.248×0.022 |
| `SideIntake_R_Vane_2` | Mesh | — | Interior_Trim_Silver | 42 | 0.006×0.248×0.022 |
| `SideSkirt_L` | Mesh | — | Trim_Black_Plastic | 168 | 0.184×1.660×0.092 |
| `SideSkirt_R` | Mesh | — | Trim_Black_Plastic | 168 | 0.184×1.660×0.092 |

### 05_Lighting

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Headlight_L_Bezel` | Curve | — | Interior_Trim_Silver | — | — |
| `Headlight_L_Gasket` | Curve | — | Rubber_Trim | — | — |
| `Headlight_L_High_Emitter` | Mesh | — | Headlight_Projector | 120 | 0.053×0.127×0.054 |
| `Headlight_L_High_Reflector` | Mesh | — | Headlight_Reflector_Chrome | 224 | 0.120×0.264×0.110 |
| `Headlight_L_High_Ring` | Curve | — | Chrome_Polished | — | — |
| `Headlight_L_Housing` | Mesh | — | Headlight_Housing_Dark | 396 | 0.348×0.368×0.169 |
| `Headlight_L_Lens` | Mesh | — | Headlight_ClearLens | 572 | 0.344×0.364×0.167 |
| `Headlight_L_Low_Emitter` | Mesh | — | Headlight_Projector | 120 | 0.058×0.134×0.059 |
| `Headlight_L_Low_Reflector` | Mesh | — | Headlight_Reflector_Chrome | 224 | 0.132×0.280×0.118 |
| `Headlight_L_Low_Ring` | Curve | — | Chrome_Polished | — | — |
| `Headlight_R_Bezel` | Curve | — | Interior_Trim_Silver | — | — |
| `Headlight_R_Gasket` | Curve | — | Rubber_Trim | — | — |
| `Headlight_R_High_Emitter` | Mesh | — | Headlight_Projector | 120 | 0.053×0.127×0.054 |
| `Headlight_R_High_Reflector` | Mesh | — | Headlight_Reflector_Chrome | 224 | 0.120×0.264×0.110 |
| `Headlight_R_High_Ring` | Curve | — | Chrome_Polished | — | — |
| `Headlight_R_Housing` | Mesh | — | Headlight_Housing_Dark | 396 | 0.348×0.368×0.169 |
| `Headlight_R_Lens` | Mesh | — | Headlight_ClearLens | 572 | 0.344×0.364×0.168 |
| `Headlight_R_Low_Emitter` | Mesh | — | Headlight_Projector | 120 | 0.058×0.134×0.059 |
| `Headlight_R_Low_Reflector` | Mesh | — | Headlight_Reflector_Chrome | 224 | 0.132×0.280×0.118 |
| `Headlight_R_Low_Ring` | Curve | — | Chrome_Polished | — | — |
| `Rear_TailPanel_Mesh` | Mesh | — | Intake_Dark | 144 | 0.600×0.000×0.120 |
| `Rear_TailPanel_Upper` | Mesh | — | Trim_Black_Plastic | 280 | 1.540×0.000×0.184 |
| `SideMarker_L_Frame` | Mesh | — | Trim_Black_Plastic | 48 | 0.060×0.156×0.052 |
| `SideMarker_L_Lens` | Mesh | — | Indicator_Amber | 48 | 0.050×0.132×0.036 |
| `SideMarker_R_Frame` | Mesh | — | Trim_Black_Plastic | 48 | 0.060×0.156×0.052 |
| `SideMarker_R_Lens` | Mesh | — | Indicator_Amber | 48 | 0.050×0.132×0.036 |
| `TailLight_L_Inner_Bezel` | Mesh | — | Chrome_Polished | 202 | 0.138×0.022×0.138 |
| `TailLight_L_Inner_Frame` | Mesh | — | Trim_Black_Plastic | 42 | 0.152×0.020×0.152 |
| `TailLight_L_Inner_Lens` | Mesh | — | TailLight_Red | 202 | 0.124×0.018×0.124 |
| `TailLight_L_Outer_Bezel` | Mesh | — | Chrome_Polished | 202 | 0.154×0.022×0.154 |
| `TailLight_L_Outer_Frame` | Mesh | — | Trim_Black_Plastic | 42 | 0.168×0.020×0.168 |
| `TailLight_L_Outer_Lens` | Mesh | — | TailLight_Red | 202 | 0.140×0.018×0.140 |
| `TailLight_L_Reverse_Bezel` | Mesh | — | Chrome_Polished | 30 | 0.056×0.018×0.056 |
| `TailLight_L_Reverse_Lens` | Mesh | — | TailLight_Clear | 30 | 0.044×0.016×0.044 |
| `TailLight_R_Inner_Bezel` | Mesh | — | Chrome_Polished | 202 | 0.138×0.022×0.138 |
| `TailLight_R_Inner_Frame` | Mesh | — | Trim_Black_Plastic | 42 | 0.152×0.020×0.152 |
| `TailLight_R_Inner_Lens` | Mesh | — | TailLight_Red | 202 | 0.124×0.018×0.124 |
| `TailLight_R_Outer_Bezel` | Mesh | — | Chrome_Polished | 202 | 0.154×0.022×0.154 |
| `TailLight_R_Outer_Frame` | Mesh | — | Trim_Black_Plastic | 42 | 0.168×0.020×0.168 |
| `TailLight_R_Outer_Lens` | Mesh | — | TailLight_Red | 202 | 0.140×0.018×0.140 |
| `TailLight_R_Reverse_Bezel` | Mesh | — | Chrome_Polished | 30 | 0.056×0.018×0.056 |
| `TailLight_R_Reverse_Lens` | Mesh | — | TailLight_Clear | 30 | 0.044×0.016×0.044 |

### 06_Mirrors

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Mirror_L_Base` | Mesh | — | Trim_Black_Plastic | 54 | 0.055×0.090×0.024 |
| `Mirror_L_Bezel` | Mesh | — | Trim_Black_Plastic | 54 | 0.066×0.014×0.072 |
| `Mirror_L_Glass` | Mesh | — | Mirror_Glass | 26 | 0.054×0.006×0.060 |
| `Mirror_L_Housing` | Mesh | — | Paint_RossoCorsa | 98 | 0.078×0.120×0.086 |
| `Mirror_L_Stalk` | Mesh | — | Trim_Black_Plastic | 20 | 0.028×0.028×0.054 |
| `Mirror_R_Base` | Mesh | — | Trim_Black_Plastic | 54 | 0.055×0.090×0.024 |
| `Mirror_R_Bezel` | Mesh | — | Trim_Black_Plastic | 54 | 0.066×0.014×0.072 |
| `Mirror_R_Glass` | Mesh | — | Mirror_Glass | 26 | 0.054×0.006×0.060 |
| `Mirror_R_Housing` | Mesh | — | Paint_RossoCorsa | 98 | 0.078×0.120×0.086 |
| `Mirror_R_Stalk` | Mesh | — | Trim_Black_Plastic | 20 | 0.028×0.028×0.054 |

### 07_Wheels

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Wheel_FL_Root` | EMPTY | — | — | — | — |
| `Wheel_FR_Root` | EMPTY | — | — | — | — |
| `Wheel_RL_Root` | EMPTY | — | — | — | — |
| `Wheel_RR_Root` | EMPTY | — | — | — | — |
| `Wheel_FL / Wheel_FL_BrakeCaliper` | Mesh | Wheel_FL_Root | Brake_Caliper_Red | 150 | 0.042×0.101×0.094 |
| `Wheel_FL / Wheel_FL_BrakeDisc` | Mesh | Wheel_FL_Root | Brake_Disc_Steel | 320 | 0.021×0.340×0.340 |
| `Wheel_FL / Wheel_FL_BrakeDisc_Drilled` | Mesh | Wheel_FL_Root | Intake_Dark | 580 | 0.002×0.330×0.325 |
| `Wheel_FL / Wheel_FL_BrakeHat` | Mesh | Wheel_FL_Root | Brake_Hat | 288 | 0.045×0.156×0.156 |
| `Wheel_FL / Wheel_FL_CenterCap` | Mesh | Wheel_FL_Root | Rim_Silver | 192 | 0.007×0.080×0.080 |
| `Wheel_FL / Wheel_FL_Hub` | Mesh | Wheel_FL_Root | Rim_Silver | 448 | 0.052×0.160×0.160 |
| `Wheel_FL / Wheel_FL_LugBolts` | Mesh | Wheel_FL_Root | Chrome_Polished | 80 | 0.016×0.126×0.121 |
| `Wheel_FL / Wheel_FL_RimBarrel` | Mesh | Wheel_FL_Root | Rim_Silver | 768 | 0.208×0.458×0.458 |
| `Wheel_FL / Wheel_FL_RimBarrel_Back` | Mesh | Wheel_FL_Root | Rim_Barrel_Dark | 256 | 0.125×0.388×0.388 |
| `Wheel_FL / Wheel_FL_RimLip` | Mesh | Wheel_FL_Root | Rim_Silver_Bright | 1152 | 0.011×0.450×0.450 |
| `Wheel_FL / Wheel_FL_SidewallBead_I` | Mesh | Wheel_FL_Root | Tire_Rubber | 960 | 0.004×0.536×0.536 |
| `Wheel_FL / Wheel_FL_SidewallBead_O` | Mesh | Wheel_FL_Root | Tire_Rubber | 960 | 0.004×0.536×0.536 |
| `Wheel_FL / Wheel_FL_Spokes` | Mesh | Wheel_FL_Root | Rim_Silver | 510 | 0.064×0.436×0.416 |
| `Wheel_FL / Wheel_FL_Tire` | Mesh | Wheel_FL_Root | Tire_Rubber | 2688 | 0.235×0.644×0.644 |
| `Wheel_FR / Wheel_FR_BrakeCaliper` | Mesh | Wheel_FR_Root | Brake_Caliper_Red | 150 | 0.042×0.101×0.094 |
| `Wheel_FR / Wheel_FR_BrakeDisc` | Mesh | Wheel_FR_Root | Brake_Disc_Steel | 320 | 0.021×0.340×0.340 |
| `Wheel_FR / Wheel_FR_BrakeDisc_Drilled` | Mesh | Wheel_FR_Root | Intake_Dark | 580 | 0.002×0.330×0.325 |
| `Wheel_FR / Wheel_FR_BrakeHat` | Mesh | Wheel_FR_Root | Brake_Hat | 288 | 0.045×0.156×0.156 |
| `Wheel_FR / Wheel_FR_CenterCap` | Mesh | Wheel_FR_Root | Rim_Silver | 192 | 0.007×0.080×0.080 |
| `Wheel_FR / Wheel_FR_Hub` | Mesh | Wheel_FR_Root | Rim_Silver | 448 | 0.052×0.160×0.160 |
| `Wheel_FR / Wheel_FR_LugBolts` | Mesh | Wheel_FR_Root | Chrome_Polished | 80 | 0.016×0.126×0.121 |
| `Wheel_FR / Wheel_FR_RimBarrel` | Mesh | Wheel_FR_Root | Rim_Silver | 768 | 0.208×0.458×0.458 |
| `Wheel_FR / Wheel_FR_RimBarrel_Back` | Mesh | Wheel_FR_Root | Rim_Barrel_Dark | 256 | 0.125×0.388×0.388 |
| `Wheel_FR / Wheel_FR_RimLip` | Mesh | Wheel_FR_Root | Rim_Silver_Bright | 1152 | 0.011×0.450×0.450 |
| `Wheel_FR / Wheel_FR_SidewallBead_I` | Mesh | Wheel_FR_Root | Tire_Rubber | 960 | 0.004×0.536×0.536 |
| `Wheel_FR / Wheel_FR_SidewallBead_O` | Mesh | Wheel_FR_Root | Tire_Rubber | 960 | 0.004×0.536×0.536 |
| `Wheel_FR / Wheel_FR_Spokes` | Mesh | Wheel_FR_Root | Rim_Silver | 510 | 0.064×0.436×0.416 |
| `Wheel_FR / Wheel_FR_Tire` | Mesh | Wheel_FR_Root | Tire_Rubber | 2688 | 0.235×0.644×0.644 |
| `Wheel_RL / Wheel_RL_BrakeCaliper` | Mesh | Wheel_RL_Root | Brake_Caliper_Red | 150 | 0.060×0.101×0.094 |
| `Wheel_RL / Wheel_RL_BrakeDisc` | Mesh | Wheel_RL_Root | Brake_Disc_Steel | 320 | 0.030×0.352×0.352 |
| `Wheel_RL / Wheel_RL_BrakeDisc_Drilled` | Mesh | Wheel_RL_Root | Intake_Dark | 580 | 0.002×0.330×0.325 |
| `Wheel_RL / Wheel_RL_BrakeHat` | Mesh | Wheel_RL_Root | Brake_Hat | 288 | 0.064×0.156×0.156 |
| `Wheel_RL / Wheel_RL_CenterCap` | Mesh | Wheel_RL_Root | Rim_Silver | 192 | 0.010×0.080×0.080 |
| `Wheel_RL / Wheel_RL_Hub` | Mesh | Wheel_RL_Root | Rim_Silver | 448 | 0.074×0.160×0.160 |
| `Wheel_RL / Wheel_RL_LugBolts` | Mesh | Wheel_RL_Root | Chrome_Polished | 80 | 0.016×0.126×0.121 |
| `Wheel_RL / Wheel_RL_RimBarrel` | Mesh | Wheel_RL_Root | Rim_Silver | 768 | 0.296×0.466×0.466 |
| `Wheel_RL / Wheel_RL_RimBarrel_Back` | Mesh | Wheel_RL_Root | Rim_Barrel_Dark | 256 | 0.178×0.396×0.396 |
| `Wheel_RL / Wheel_RL_RimLip` | Mesh | Wheel_RL_Root | Rim_Silver_Bright | 1152 | 0.011×0.458×0.458 |
| `Wheel_RL / Wheel_RL_SidewallBead_I` | Mesh | Wheel_RL_Root | Tire_Rubber | 960 | 0.004×0.544×0.544 |
| `Wheel_RL / Wheel_RL_SidewallBead_O` | Mesh | Wheel_RL_Root | Tire_Rubber | 960 | 0.004×0.544×0.544 |
| `Wheel_RL / Wheel_RL_Spokes` | Mesh | Wheel_RL_Root | Rim_Silver | 510 | 0.075×0.444×0.423 |
| `Wheel_RL / Wheel_RL_Tire` | Mesh | Wheel_RL_Root | Tire_Rubber | 2688 | 0.335×0.666×0.666 |
| `Wheel_RR / Wheel_RR_BrakeCaliper` | Mesh | Wheel_RR_Root | Brake_Caliper_Red | 150 | 0.060×0.101×0.094 |
| `Wheel_RR / Wheel_RR_BrakeDisc` | Mesh | Wheel_RR_Root | Brake_Disc_Steel | 320 | 0.030×0.352×0.352 |
| `Wheel_RR / Wheel_RR_BrakeDisc_Drilled` | Mesh | Wheel_RR_Root | Intake_Dark | 580 | 0.002×0.330×0.325 |
| `Wheel_RR / Wheel_RR_BrakeHat` | Mesh | Wheel_RR_Root | Brake_Hat | 288 | 0.064×0.156×0.156 |
| `Wheel_RR / Wheel_RR_CenterCap` | Mesh | Wheel_RR_Root | Rim_Silver | 192 | 0.010×0.080×0.080 |
| `Wheel_RR / Wheel_RR_Hub` | Mesh | Wheel_RR_Root | Rim_Silver | 448 | 0.074×0.160×0.160 |
| `Wheel_RR / Wheel_RR_LugBolts` | Mesh | Wheel_RR_Root | Chrome_Polished | 80 | 0.016×0.126×0.121 |
| `Wheel_RR / Wheel_RR_RimBarrel` | Mesh | Wheel_RR_Root | Rim_Silver | 768 | 0.296×0.466×0.466 |
| `Wheel_RR / Wheel_RR_RimBarrel_Back` | Mesh | Wheel_RR_Root | Rim_Barrel_Dark | 256 | 0.178×0.396×0.396 |
| `Wheel_RR / Wheel_RR_RimLip` | Mesh | Wheel_RR_Root | Rim_Silver_Bright | 1152 | 0.011×0.458×0.458 |
| `Wheel_RR / Wheel_RR_SidewallBead_I` | Mesh | Wheel_RR_Root | Tire_Rubber | 960 | 0.004×0.544×0.544 |
| `Wheel_RR / Wheel_RR_SidewallBead_O` | Mesh | Wheel_RR_Root | Tire_Rubber | 960 | 0.004×0.544×0.544 |
| `Wheel_RR / Wheel_RR_Spokes` | Mesh | Wheel_RR_Root | Rim_Silver | 510 | 0.075×0.444×0.423 |
| `Wheel_RR / Wheel_RR_Tire` | Mesh | Wheel_RR_Root | Tire_Rubber | 2688 | 0.335×0.666×0.666 |

### 08_Interior

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Canopy_Headliner` | Mesh | — | Interior_Alcantara_Charcoal | 1508 | 1.404×1.750×0.449 |
| `Interior_AuxGauge_Boost_Bezel` | Curve | — | Chrome_Polished | — | — |
| `Interior_AuxGauge_Boost_Face` | Mesh | — | Interior_GaugeFace | 202 | 0.060×0.060×0.008 |
| `Interior_AuxGauge_Boost_Hub` | Mesh | — | Chrome_Polished | 18 | 0.013×0.013×0.010 |
| `Interior_AuxGauge_Boost_Needle` | Mesh | — | Interior_GaugeNeedle | 6 | 0.004×0.025×0.002 |
| `Interior_AuxGauge_Boost_Ticks` | Mesh | — | Interior_Trim_Silver | 10 | 0.056×0.048×0.000 |
| `Interior_AuxGauge_OilPressure_Bezel` | Curve | — | Chrome_Polished | — | — |
| `Interior_AuxGauge_OilPressure_Face` | Mesh | — | Interior_GaugeFace | 202 | 0.060×0.060×0.008 |
| `Interior_AuxGauge_OilPressure_Hub` | Mesh | — | Chrome_Polished | 18 | 0.013×0.013×0.010 |
| `Interior_AuxGauge_OilPressure_Needle` | Mesh | — | Interior_GaugeNeedle | 6 | 0.004×0.025×0.002 |
| `Interior_AuxGauge_OilPressure_Ticks` | Mesh | — | Interior_Trim_Silver | 10 | 0.056×0.048×0.000 |
| `Interior_AuxGauge_Temp_Bezel` | Curve | — | Chrome_Polished | — | — |
| `Interior_AuxGauge_Temp_Face` | Mesh | — | Interior_GaugeFace | 202 | 0.060×0.060×0.008 |
| `Interior_AuxGauge_Temp_Hub` | Mesh | — | Chrome_Polished | 18 | 0.013×0.013×0.010 |
| `Interior_AuxGauge_Temp_Needle` | Mesh | — | Interior_GaugeNeedle | 6 | 0.004×0.025×0.002 |
| `Interior_AuxGauge_Temp_Ticks` | Mesh | — | Interior_Trim_Silver | 10 | 0.056×0.048×0.000 |
| `Interior_Bulkhead_Trim` | Mesh | — | Interior_Alcantara_Charcoal | 26 | 1.180×0.030×0.640 |
| `Interior_CenterConsole` | Mesh | — | Interior_Plastic_Dark | 54 | 0.180×0.560×0.190 |
| `Interior_CenterStack` | Mesh | — | Interior_Plastic_Dark | 54 | 0.240×0.075×0.300 |
| `Interior_Climate_Knob_1` | Mesh | — | Interior_Trim_Silver | 122 | 0.032×0.020×0.032 |
| `Interior_Climate_Knob_2` | Mesh | — | Interior_Trim_Silver | 122 | 0.032×0.020×0.032 |
| `Interior_Climate_Knob_3` | Mesh | — | Interior_Trim_Silver | 122 | 0.032×0.020×0.032 |
| `Interior_Dash_Cowl` | Mesh | — | Interior_Alcantara_Charcoal | 640 | 1.200×0.200×0.100 |
| `Interior_Dashboard` | Mesh | — | Interior_Alcantara_Charcoal | 98 | 1.280×0.240×0.145 |
| `Interior_Dashboard_Fascia` | Mesh | — | Interior_Plastic_Dark | 54 | 1.240×0.060×0.120 |
| `Interior_DoorArmrest_L` | Mesh | — | Interior_Leather_Black | 54 | 0.060×0.360×0.050 |
| `Interior_DoorArmrest_R` | Mesh | — | Interior_Leather_Black | 54 | 0.060×0.360×0.050 |
| `Interior_DoorCap_L` | Mesh | — | Interior_Alcantara_Charcoal | 26 | 0.030×0.900×0.045 |
| `Interior_DoorCap_R` | Mesh | — | Interior_Alcantara_Charcoal | 26 | 0.030×0.900×0.045 |
| `Interior_DoorCard_L` | Mesh | — | Interior_Plastic_Dark | 54 | 0.028×0.900×0.531 |
| `Interior_DoorCard_R` | Mesh | — | Interior_Plastic_Dark | 54 | 0.028×0.900×0.531 |
| `Interior_DoorPull_L` | Mesh | — | Interior_Trim_Silver | 26 | 0.020×0.110×0.022 |
| `Interior_DoorPull_R` | Mesh | — | Interior_Trim_Silver | 26 | 0.020×0.110×0.022 |
| `Interior_Floor_Carpet` | Mesh | — | Interior_Carpet | 26 | 1.240×1.400×0.025 |
| `Interior_Footwell_Panel` | Mesh | — | Interior_Plastic_Dark | 26 | 1.260×0.030×0.460 |
| `Interior_Gauge_Speedo_Bezel` | Curve | — | Chrome_Polished | — | — |
| `Interior_Gauge_Speedo_Face` | Mesh | — | Interior_GaugeFace | 202 | 0.100×0.100×0.008 |
| `Interior_Gauge_Speedo_Hub` | Mesh | — | Chrome_Polished | 18 | 0.013×0.013×0.010 |
| `Interior_Gauge_Speedo_Needle` | Mesh | — | Interior_GaugeNeedle | 6 | 0.004×0.042×0.002 |
| `Interior_Gauge_Speedo_Ticks` | Mesh | — | Interior_Trim_Silver | 10 | 0.093×0.080×0.000 |
| `Interior_Gauge_Tach_Bezel` | Curve | — | Chrome_Polished | — | — |
| `Interior_Gauge_Tach_Face` | Mesh | — | Interior_GaugeFace | 202 | 0.100×0.100×0.008 |
| `Interior_Gauge_Tach_Hub` | Mesh | — | Chrome_Polished | 18 | 0.013×0.013×0.010 |
| `Interior_Gauge_Tach_Needle` | Mesh | — | Interior_GaugeNeedle | 6 | 0.003×0.042×0.002 |
| `Interior_Gauge_Tach_Ticks` | Mesh | — | Interior_Trim_Silver | 10 | 0.093×0.080×0.000 |
| `Interior_GearBoot` | Mesh | — | Interior_Leather_Black | 30 | 0.100×0.100×0.070 |
| `Interior_GearGate_Plate` | Mesh | — | Aluminum_Satin | 26 | 0.110×0.130×0.006 |
| `Interior_GearKnob` | Mesh | — | Interior_Leather_Black | 392 | 0.062×0.062×0.066 |
| `Interior_GearLever` | Mesh | — | Aluminum_Satin | 22 | 0.020×0.020×0.140 |
| `Interior_Handbrake` | Mesh | — | Interior_Leather_Black | 54 | 0.034×0.185×0.036 |
| `Interior_Handbrake_Button` | Mesh | — | Chrome_Polished | 16 | 0.016×0.020×0.016 |
| `Interior_HeadUnit` | Mesh | — | Underbody_Plastic_Dark | 26 | 0.170×0.018×0.070 |
| `Interior_Instrument_Binnacle` | Mesh | — | Interior_Alcantara_Charcoal | 640 | 0.500×0.144×0.140 |
| `Interior_Rear_Bulkhead` | Mesh | — | Interior_Carpet | 26 | 1.260×0.050×0.735 |
| `Interior_Seat_L_Backrest` | Mesh | — | Interior_Leather_Black | 98 | 0.420×0.105×0.741 |
| `Interior_Seat_L_Bolster_Back_L` | Mesh | — | Interior_Leather_Black | 54 | 0.065×0.130×0.642 |
| `Interior_Seat_L_Bolster_Back_R` | Mesh | — | Interior_Leather_Black | 54 | 0.065×0.130×0.642 |
| `Interior_Seat_L_Bolster_Cushion_L` | Mesh | — | Interior_Leather_Black | 54 | 0.065×0.430×0.125 |
| `Interior_Seat_L_Bolster_Cushion_R` | Mesh | — | Interior_Leather_Black | 54 | 0.065×0.430×0.125 |
| `Interior_Seat_L_Cushion` | Mesh | — | Interior_Leather_Black | 98 | 0.420×0.480×0.100 |
| `Interior_Seat_L_Headrest` | Mesh | — | Interior_Leather_Black | 98 | 0.250×0.110×0.130 |
| `Interior_Seat_L_Insert_Back` | Mesh | — | Interior_Alcantara_Charcoal | 54 | 0.190×0.110×0.544 |
| `Interior_Seat_L_Insert_Cushion` | Mesh | — | Interior_Alcantara_Charcoal | 54 | 0.190×0.400×0.104 |
| `Interior_Seat_L_Rail` | Mesh | — | Underbody_Plastic_Dark | 54 | 0.380×0.480×0.040 |
| `Interior_Seat_R_Backrest` | Mesh | — | Interior_Leather_Black | 98 | 0.420×0.105×0.741 |
| `Interior_Seat_R_Bolster_Back_L` | Mesh | — | Interior_Leather_Black | 54 | 0.065×0.130×0.642 |
| `Interior_Seat_R_Bolster_Back_R` | Mesh | — | Interior_Leather_Black | 54 | 0.065×0.130×0.642 |
| `Interior_Seat_R_Bolster_Cushion_L` | Mesh | — | Interior_Leather_Black | 54 | 0.065×0.430×0.125 |
| `Interior_Seat_R_Bolster_Cushion_R` | Mesh | — | Interior_Leather_Black | 54 | 0.065×0.430×0.125 |
| `Interior_Seat_R_Cushion` | Mesh | — | Interior_Leather_Black | 98 | 0.420×0.480×0.100 |
| `Interior_Seat_R_Headrest` | Mesh | — | Interior_Leather_Black | 98 | 0.250×0.110×0.130 |
| `Interior_Seat_R_Insert_Back` | Mesh | — | Interior_Alcantara_Charcoal | 54 | 0.190×0.110×0.544 |
| `Interior_Seat_R_Insert_Cushion` | Mesh | — | Interior_Alcantara_Charcoal | 54 | 0.190×0.400×0.104 |
| `Interior_Seat_R_Rail` | Mesh | — | Underbody_Plastic_Dark | 54 | 0.380×0.480×0.040 |
| `Interior_SideVent_L` | Mesh | — | Trim_Black_Plastic | 26 | 0.075×0.028×0.050 |
| `Interior_SideVent_R` | Mesh | — | Trim_Black_Plastic | 26 | 0.075×0.028×0.050 |
| `Interior_SteeringWheel_Hub` | Mesh | — | Interior_Leather_Black | 98 | 0.135×0.115×0.050 |
| `Interior_SteeringWheel_HubTrim` | Mesh | — | Interior_Trim_Silver | 26 | 0.143×0.123×0.010 |
| `Interior_SteeringWheel_Rim` | Mesh | — | Interior_Leather_Black | 784 | 0.374×0.374×0.037 |
| `Interior_SteeringWheel_SpokeInsert_Bottom` | Mesh | — | Interior_Trim_Silver | 26 | 0.013×0.098×0.006 |
| `Interior_SteeringWheel_SpokeInsert_L` | Mesh | — | Interior_Trim_Silver | 26 | 0.105×0.013×0.006 |
| `Interior_SteeringWheel_SpokeInsert_R` | Mesh | — | Interior_Trim_Silver | 26 | 0.105×0.013×0.006 |
| `Interior_SteeringWheel_Spoke_Bottom` | Mesh | — | Interior_Plastic_Dark | 54 | 0.030×0.115×0.018 |
| `Interior_SteeringWheel_Spoke_L` | Mesh | — | Interior_Plastic_Dark | 54 | 0.125×0.030×0.018 |
| `Interior_SteeringWheel_Spoke_R` | Mesh | — | Interior_Plastic_Dark | 54 | 0.125×0.030×0.018 |
| `Interior_Steering_Column` | Mesh | — | Interior_Plastic_Dark | 22 | 0.052×0.052×0.240 |
| `Interior_Transmission_Tunnel` | Mesh | — | Interior_Carpet | 54 | 0.220×1.300×0.150 |
| `Interior_Vent_L_Frame` | Mesh | — | Trim_Black_Plastic | 26 | 0.100×0.016×0.030 |
| `Interior_Vent_L_Slat_1` | Mesh | — | Interior_Trim_Silver | 26 | 0.084×0.010×0.006 |
| `Interior_Vent_L_Slat_2` | Mesh | — | Interior_Trim_Silver | 26 | 0.084×0.010×0.006 |
| `Interior_Vent_R_Frame` | Mesh | — | Trim_Black_Plastic | 26 | 0.100×0.016×0.030 |
| `Interior_Vent_R_Slat_1` | Mesh | — | Interior_Trim_Silver | 26 | 0.084×0.010×0.006 |
| `Interior_Vent_R_Slat_2` | Mesh | — | Interior_Trim_Silver | 26 | 0.084×0.010×0.006 |

### 09_Chassis_And_Undertray

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Chassis_SideRail_L` | Mesh | — | Underbody_Plastic_Dark | 54 | 0.055×2.660×0.070 |
| `Chassis_SideRail_R` | Mesh | — | Underbody_Plastic_Dark | 54 | 0.055×2.660×0.070 |
| `Chassis_Undertray` | Mesh | — | Underbody_Plastic_Dark | 54 | 1.740×3.920×0.016 |
| `WheelWell_Back_FL` | Mesh | — | Intake_Dark | 44 | 0.000×0.676×0.475 |
| `WheelWell_Back_FR` | Mesh | — | Intake_Dark | 44 | 0.000×0.676×0.475 |
| `WheelWell_Back_RL` | Mesh | — | Intake_Dark | 44 | 0.000×0.704×0.495 |
| `WheelWell_Back_RR` | Mesh | — | Intake_Dark | 44 | 0.000×0.704×0.495 |
| `WheelWell_Liner_FL` | Mesh | — | Intake_Dark | 178 | 0.360×0.696×0.490 |
| `WheelWell_Liner_FR` | Mesh | — | Intake_Dark | 178 | 0.360×0.696×0.490 |
| `WheelWell_Liner_RL` | Mesh | — | Intake_Dark | 178 | 0.461×0.724×0.509 |
| `WheelWell_Liner_RR` | Mesh | — | Intake_Dark | 178 | 0.461×0.724×0.509 |

### 10_Exhaust

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Exhaust_L_Hanger` | Mesh | — | Aluminum_Satin | 26 | 0.030×0.060×0.045 |
| `Exhaust_L_Pipe` | Mesh | — | Aluminum_Satin | 26 | 0.060×0.620×0.060 |
| `Exhaust_L_Throat` | Mesh | — | Intake_Dark | 34 | 0.076×0.110×0.076 |
| `Exhaust_L_Tip` | Mesh | — | Chrome_Polished | 182 | 0.096×0.115×0.096 |
| `Exhaust_R_Hanger` | Mesh | — | Aluminum_Satin | 26 | 0.030×0.060×0.045 |
| `Exhaust_R_Pipe` | Mesh | — | Aluminum_Satin | 26 | 0.060×0.620×0.060 |
| `Exhaust_R_Throat` | Mesh | — | Intake_Dark | 34 | 0.076×0.110×0.076 |
| `Exhaust_R_Tip` | Mesh | — | Chrome_Polished | 182 | 0.096×0.115×0.096 |

### 11_Rear_Wing

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `RearWing_Blade` | Mesh | — | Paint_RossoCorsa | 74 | 0.330×0.048×1.564 |
| `RearWing_Endplate_L` | Mesh | — | Paint_RossoCorsa | 74 | 0.386×0.138×0.018 |
| `RearWing_Endplate_R` | Mesh | — | Paint_RossoCorsa | 74 | 0.386×0.138×0.018 |
| `RearWing_Foot_L` | Mesh | — | Trim_Black_Plastic | 54 | 0.090×0.150×0.018 |
| `RearWing_Foot_R` | Mesh | — | Trim_Black_Plastic | 54 | 0.090×0.150×0.018 |
| `RearWing_Upright_L` | Mesh | — | Paint_RossoCorsa | 54 | 0.108×0.210×0.038 |
| `RearWing_Upright_R` | Mesh | — | Paint_RossoCorsa | 54 | 0.108×0.210×0.038 |

### 12_Front_Bumper_And_Lip

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Front_Intake_Center_Frame` | Mesh | — | Trim_Black_Plastic | 176 | 0.680×0.030×0.168 |
| `Front_Intake_Center_Mesh` | Mesh | — | Intake_Dark | 154 | 0.636×0.000×0.132 |
| `Front_Intake_Center_Slat_1` | Mesh | — | Trim_Black_Plastic | 80 | 0.584×0.000×0.018 |
| `Front_Intake_Center_Slat_2` | Mesh | — | Trim_Black_Plastic | 80 | 0.584×0.000×0.018 |
| `Front_Intake_L_Frame` | Mesh | — | Trim_Black_Plastic | 128 | 0.172×0.000×0.140 |
| `Front_Intake_L_Mesh` | Mesh | — | Intake_Dark | 112 | 0.140×0.000×0.108 |
| `Front_Intake_L_Slat_1` | Mesh | — | Trim_Black_Plastic | 56 | 0.116×0.000×0.016 |
| `Front_Intake_L_Slat_2` | Mesh | — | Trim_Black_Plastic | 56 | 0.116×0.000×0.016 |
| `Front_Intake_R_Frame` | Mesh | — | Trim_Black_Plastic | 128 | 0.172×0.000×0.140 |
| `Front_Intake_R_Mesh` | Mesh | — | Intake_Dark | 112 | 0.140×0.000×0.108 |
| `Front_Intake_R_Slat_1` | Mesh | — | Trim_Black_Plastic | 56 | 0.116×0.000×0.016 |
| `Front_Intake_R_Slat_2` | Mesh | — | Trim_Black_Plastic | 56 | 0.116×0.000×0.016 |
| `Front_Lip_Spoiler` | Mesh | — | Trim_Black_Plastic | 145 | 1.700×0.261×0.028 |

### 13_Rear_Diffuser

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Rear_Diffuser_Fin_1` | Mesh | — | Underbody_Plastic_Dark | 26 | 0.016×0.185×0.085 |
| `Rear_Diffuser_Fin_2` | Mesh | — | Underbody_Plastic_Dark | 26 | 0.016×0.185×0.085 |
| `Rear_Diffuser_Fin_3` | Mesh | — | Underbody_Plastic_Dark | 26 | 0.016×0.185×0.085 |
| `Rear_Diffuser_Fin_4` | Mesh | — | Underbody_Plastic_Dark | 26 | 0.016×0.185×0.085 |
| `Rear_Diffuser_Fin_5` | Mesh | — | Underbody_Plastic_Dark | 26 | 0.016×0.185×0.085 |
| `Rear_Diffuser_Lip` | Mesh | — | Underbody_Plastic_Dark | 54 | 0.218×0.056×1.400 |
| `Rear_Valance_Panel` | Mesh | — | Trim_Black_Plastic | 208 | 1.480×0.000×0.164 |

## Studio (not part of the car, collection `STUDIO`)

`CAM_01_Front34`, `CAM_02_Rear34`, `CAM_03_SideOrtho`, `CAM_04_TopOrtho`, `STUDIO_Cyclorama`, `STUDIO_Softbox_Fill`, `STUDIO_Softbox_Key`, `STUDIO_Softbox_Rim`, `STUDIO_Strip_Left`, `STUDIO_Strip_Right`, `STUDIO_Strip_Roof`.

Cameras: `CAM_01_Front34` (85 mm, 3/4 front-left), `CAM_02_Rear34` (85 mm, 3/4 rear-right), `CAM_03_SideOrtho`, `CAM_04_TopOrtho`. Renderer: Cycles, AgX Medium High Contrast, 96 samples + OIDN denoise.
