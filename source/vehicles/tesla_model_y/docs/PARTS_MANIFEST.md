# Tesla Model Y (2020, logo-free) — Parts Manifest

Built from scratch in Blender from procedural meshes and procedural PBR materials. Public published Model Y dimensions (4.750 × 1.921 × 1.624 m, wheelbase 2.890 m, tracks 1.636 / 1.634 m, 255/45 R19 tires) were used for proportion calibration only; no OBJ/MTL/texture from any reference directory is present in the scene. **No brand logo, crest, badge or lettering is modelled anywhere** (blank hood, blank wheels, plain centre caps, plain tailgate, no plate text).

## Overall check

- Overall bounding box (model only, including mirrors and wing): **2.078 m (W) × 4.790 m (L) × 1.628 m (H)** (published Model Y 1.921 × 4.750 × 1.624 m)
- X range: -1.0390 … 1.0390 m; Y range: -2.3990 … 2.3910 m (front = −Y); Z range: 0.0000 … 1.6280 m (tyres on Z = 0)
- Wheelbase: 2.890 m (front axle Y = −1.445 m, rear axle Y = +1.445 m); tyre R = 0.356 m front and rear; 255 mm wide all round (255/45 R19); wheel centres X = ±0.8180 m (front, track 1.636 m) and ±0.8170 m (rear, track 1.634 m).
- Object totals in `Tesla_Model_Y`: **224 parts** (22 CURVE, 4 EMPTY, 202 MESH), **142,674 triangles** after modifiers.

## Collections

| Collection | Objects (incl. empties) | Mesh | Curve | Font | Empty | Triangles |
|---|---:|---:|---:|---:|---:|---:|
| 01_Body_Shell | 2 | 2 | 0 | 0 | 0 | 30,938 |
| 02_Glazing | 5 | 5 | 0 | 0 | 0 | 7,336 |
| 03_Trim_And_Seals | 31 | 9 | 22 | 0 | 0 | 1,152 |
| 04_Aero_And_Vents | 7 | 7 | 0 | 0 | 0 | 1,448 |
| 05_Lighting | 18 | 18 | 0 | 0 | 0 | 4,304 |
| 06_Mirrors | 10 | 10 | 0 | 0 | 0 | 1,032 |
| 07_Wheels | 60 | 56 | 0 | 0 | 4 | 76,688 |
| 08_Interior | 70 | 70 | 0 | 0 | 0 | 14,800 |
| 09_Chassis_And_Undertray | 11 | 11 | 0 | 0 | 0 | 1,924 |
| 10_Rear_Bumper_And_Diffuser | 4 | 4 | 0 | 0 | 0 | 848 |
| 11_Front_Bumper_And_Lip | 10 | 10 | 0 | 0 | 0 | 2,204 |
| **Total** | **228** | **202** | **22** | **0** | **4** | **142,674** |

### Wheel assemblies (independent, parented to `Wheel_xx_Root` empties)

Each of the four wheel collections contains 14 mesh parts: `Tire`, two `SidewallBead` rings (I/O), `RimBarrel`, `RimBarrel_Back`, `RimLip`, `Spokes` (5 broad twisted aero spokes), `Hub`, `CenterCap` (blank, no crest), `LugBolts` (5), `BrakeDisc`, `BrakeDisc_Drilled`, `BrakeHat`, `BrakeCaliper`.

## Objects by collection

### 01_Body_Shell

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Body_Shell` | Mesh | — | Paint_MidnightSilver_Metallic | 10543 | 1.921×4.750×0.836 |
| `Canopy_RoofAndPillars` | Mesh | — | Paint_MidnightSilver_Metallic | 4292 | 1.696×3.210×0.679 |

### 02_Glazing

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `RearWindow_Glass` | Mesh | — | Glass_Tinted_Auto | 728 | 1.121×0.642×0.402 |
| `RoofGlass_Panel` | Mesh | — | Glass_Tinted_Auto | 884 | 1.164×1.584×0.291 |
| `SideWindow_L_Glass` | Mesh | — | Glass_Tinted_Auto | 560 | 0.206×2.362×0.458 |
| `SideWindow_R_Glass` | Mesh | — | Glass_Tinted_Auto | 560 | 0.206×2.362×0.458 |
| `Windshield_Glass` | Mesh | — | Glass_Windscreen | 936 | 1.388×0.867×0.530 |

### 03_Trim_And_Seals

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `ChargePort_Flap` | Mesh | — | Paint_MidnightSilver_Metallic | 192 | 0.005×0.144×0.124 |
| `ChargePort_Seam` | Curve | — | Door_Seam | — | — |
| `DoorHandle_L_Front` | Mesh | — | Trim_Black_Plastic | 56 | 0.001×0.170×0.038 |
| `DoorHandle_L_Rear` | Mesh | — | Trim_Black_Plastic | 56 | 0.001×0.170×0.038 |
| `DoorHandle_R_Front` | Mesh | — | Trim_Black_Plastic | 56 | 0.001×0.170×0.038 |
| `DoorHandle_R_Rear` | Mesh | — | Trim_Black_Plastic | 56 | 0.001×0.170×0.038 |
| `DoorSeam_L_Bottom` | Curve | — | Door_Seam | — | — |
| `DoorSeam_L_Front` | Curve | — | Door_Seam | — | — |
| `DoorSeam_L_Rear` | Curve | — | Door_Seam | — | — |
| `DoorSeam_R_Bottom` | Curve | — | Door_Seam | — | — |
| `DoorSeam_R_Front` | Curve | — | Door_Seam | — | — |
| `DoorSeam_R_Rear` | Curve | — | Door_Seam | — | — |
| `Hood_Seam` | Curve | — | Door_Seam | — | — |
| `Plate_Front` | Mesh | — | Plate_Base | 54 | 0.440×0.010×0.140 |
| `Plate_Rear` | Mesh | — | Plate_Base | 54 | 0.440×0.010×0.140 |
| `RearWindow_Trim` | Curve | — | Rubber_Trim | — | — |
| `RoofGlass_Trim` | Curve | — | Rubber_Trim | — | — |
| `SideGlass_BPillar_L_Trim` | Curve | — | Trim_Black_Plastic | — | — |
| `SideGlass_BPillar_R_Trim` | Curve | — | Trim_Black_Plastic | — | — |
| `SideGlass_CPillar_L_Trim` | Curve | — | Trim_Black_Plastic | — | — |
| `SideGlass_CPillar_R_Trim` | Curve | — | Trim_Black_Plastic | — | — |
| `SideWindow_L_Trim` | Curve | — | Rubber_Trim | — | — |
| `SideWindow_R_Trim` | Curve | — | Rubber_Trim | — | — |
| `Tailgate_Seam` | Curve | — | Door_Seam | — | — |
| `Windshield_Trim` | Curve | — | Rubber_Trim | — | — |
| `Wiper_L_Arm` | Curve | — | Trim_Black_Plastic | — | — |
| `Wiper_L_Blade` | Curve | — | Trim_Black_Plastic | — | — |
| `Wiper_L_Pivot` | Mesh | — | Trim_Black_Plastic | 16 | 0.020×0.019×0.020 |
| `Wiper_R_Arm` | Curve | — | Trim_Black_Plastic | — | — |
| `Wiper_R_Blade` | Curve | — | Trim_Black_Plastic | — | — |
| `Wiper_R_Pivot` | Mesh | — | Trim_Black_Plastic | 16 | 0.020×0.019×0.020 |

### 04_Aero_And_Vents

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `ArchCladding_FL` | Mesh | — | Trim_Black_Plastic | 52 | 0.086×0.988×0.580 |
| `ArchCladding_FR` | Mesh | — | Trim_Black_Plastic | 52 | 0.086×0.988×0.580 |
| `ArchCladding_RL` | Mesh | — | Trim_Black_Plastic | 52 | 0.057×0.988×0.580 |
| `ArchCladding_RR` | Mesh | — | Trim_Black_Plastic | 52 | 0.057×0.988×0.580 |
| `SideSillCladding_L` | Mesh | — | Trim_Black_Plastic | 180 | 0.039×1.860×0.176 |
| `SideSillCladding_R` | Mesh | — | Trim_Black_Plastic | 180 | 0.039×1.860×0.176 |
| `Tailgate_Spoiler` | Mesh | — | Trim_Black_Plastic | 156 | 0.975×0.095×0.103 |

### 05_Lighting

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Headlight_L_DRL` | Mesh | — | DRL_Led_White | 88 | 0.292×0.018×0.018 |
| `Headlight_L_Housing` | Mesh | — | Trim_Black_Plastic | 220 | 0.340×0.100×0.105 |
| `Headlight_L_In_Projector` | Mesh | — | Headlight_Projector | 60 | 0.084×0.036×0.020 |
| `Headlight_L_Lens` | Mesh | — | Headlight_ClearLens | 288 | 0.328×0.088×0.078 |
| `Headlight_L_Out_Projector` | Mesh | — | Headlight_Projector | 60 | 0.084×0.036×0.017 |
| `Headlight_R_DRL` | Mesh | — | DRL_Led_White | 88 | 0.292×0.018×0.018 |
| `Headlight_R_Housing` | Mesh | — | Trim_Black_Plastic | 220 | 0.340×0.100×0.105 |
| `Headlight_R_In_Projector` | Mesh | — | Headlight_Projector | 60 | 0.084×0.036×0.020 |
| `Headlight_R_Lens` | Mesh | — | Headlight_ClearLens | 288 | 0.328×0.088×0.078 |
| `Headlight_R_Out_Projector` | Mesh | — | Headlight_Projector | 60 | 0.084×0.036×0.017 |
| `TailLight_Bar_Frame` | Mesh | — | Trim_Black_Plastic | 180 | 1.460×0.040×0.088 |
| `TailLight_Bar_Lens` | Mesh | — | TailLight_Red | 180 | 1.412×0.010×0.060 |
| `TailLight_L_Reverse` | Mesh | — | TailLight_Clear | 40 | 0.110×0.000×0.028 |
| `TailLight_L_WrapFrame` | Mesh | — | Trim_Black_Plastic | 70 | 0.083×0.230×0.068 |
| `TailLight_L_WrapLens` | Mesh | — | TailLight_Red | 70 | 0.071×0.200×0.044 |
| `TailLight_R_Reverse` | Mesh | — | TailLight_Clear | 40 | 0.110×0.000×0.028 |
| `TailLight_R_WrapFrame` | Mesh | — | Trim_Black_Plastic | 70 | 0.083×0.230×0.068 |
| `TailLight_R_WrapLens` | Mesh | — | TailLight_Red | 70 | 0.071×0.200×0.044 |

### 06_Mirrors

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Mirror_L_Base` | Mesh | — | Trim_Black_Plastic | 54 | 0.060×0.100×0.028 |
| `Mirror_L_Bezel` | Mesh | — | Trim_Black_Plastic | 54 | 0.070×0.014×0.076 |
| `Mirror_L_Glass` | Mesh | — | Mirror_Glass | 26 | 0.058×0.006×0.064 |
| `Mirror_L_Housing` | Mesh | — | Paint_MidnightSilver_Metallic | 98 | 0.082×0.130×0.090 |
| `Mirror_L_Stalk` | Mesh | — | Trim_Black_Plastic | 20 | 0.030×0.030×0.069 |
| `Mirror_R_Base` | Mesh | — | Trim_Black_Plastic | 54 | 0.060×0.100×0.028 |
| `Mirror_R_Bezel` | Mesh | — | Trim_Black_Plastic | 54 | 0.070×0.014×0.076 |
| `Mirror_R_Glass` | Mesh | — | Mirror_Glass | 26 | 0.058×0.006×0.064 |
| `Mirror_R_Housing` | Mesh | — | Paint_MidnightSilver_Metallic | 98 | 0.082×0.130×0.090 |
| `Mirror_R_Stalk` | Mesh | — | Trim_Black_Plastic | 20 | 0.030×0.030×0.069 |

### 07_Wheels

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Wheel_FL_Root` | EMPTY | — | — | — | — |
| `Wheel_FR_Root` | EMPTY | — | — | — | — |
| `Wheel_RL_Root` | EMPTY | — | — | — | — |
| `Wheel_RR_Root` | EMPTY | — | — | — | — |
| `Wheel_FL / Wheel_FL_BrakeCaliper` | Mesh | Wheel_FL_Root | Brake_Caliper_Red | 150 | 0.046×0.110×0.103 |
| `Wheel_FL / Wheel_FL_BrakeDisc` | Mesh | Wheel_FL_Root | Brake_Disc_Steel | 320 | 0.023×0.380×0.380 |
| `Wheel_FL / Wheel_FL_BrakeDisc_Drilled` | Mesh | Wheel_FL_Root | Intake_Dark | 580 | 0.002×0.358×0.362 |
| `Wheel_FL / Wheel_FL_BrakeHat` | Mesh | Wheel_FL_Root | Brake_Hat | 288 | 0.048×0.156×0.156 |
| `Wheel_FL / Wheel_FL_CenterCap` | Mesh | Wheel_FL_Root | Rim_Silver | 192 | 0.007×0.088×0.088 |
| `Wheel_FL / Wheel_FL_Hub` | Mesh | Wheel_FL_Root | Rim_Silver | 448 | 0.056×0.180×0.180 |
| `Wheel_FL / Wheel_FL_LugBolts` | Mesh | Wheel_FL_Root | Chrome_Polished | 80 | 0.016×0.139×0.133 |
| `Wheel_FL / Wheel_FL_RimBarrel` | Mesh | Wheel_FL_Root | Rim_Silver | 768 | 0.226×0.510×0.510 |
| `Wheel_FL / Wheel_FL_RimBarrel_Back` | Mesh | Wheel_FL_Root | Rim_Barrel_Dark | 256 | 0.135×0.440×0.440 |
| `Wheel_FL / Wheel_FL_RimLip` | Mesh | Wheel_FL_Root | Rim_Silver_Bright | 1152 | 0.011×0.502×0.502 |
| `Wheel_FL / Wheel_FL_SidewallBead_I` | Mesh | Wheel_FL_Root | Tire_Rubber | 960 | 0.004×0.588×0.588 |
| `Wheel_FL / Wheel_FL_SidewallBead_O` | Mesh | Wheel_FL_Root | Tire_Rubber | 960 | 0.004×0.588×0.588 |
| `Wheel_FL / Wheel_FL_Spokes` | Mesh | Wheel_FL_Root | Rim_Silver | 510 | 0.065×0.478×0.483 |
| `Wheel_FL / Wheel_FL_Tire` | Mesh | Wheel_FL_Root | Tire_Rubber | 2688 | 0.255×0.712×0.712 |
| `Wheel_FR / Wheel_FR_BrakeCaliper` | Mesh | Wheel_FR_Root | Brake_Caliper_Red | 150 | 0.046×0.110×0.103 |
| `Wheel_FR / Wheel_FR_BrakeDisc` | Mesh | Wheel_FR_Root | Brake_Disc_Steel | 320 | 0.023×0.380×0.380 |
| `Wheel_FR / Wheel_FR_BrakeDisc_Drilled` | Mesh | Wheel_FR_Root | Intake_Dark | 580 | 0.002×0.358×0.362 |
| `Wheel_FR / Wheel_FR_BrakeHat` | Mesh | Wheel_FR_Root | Brake_Hat | 288 | 0.048×0.156×0.156 |
| `Wheel_FR / Wheel_FR_CenterCap` | Mesh | Wheel_FR_Root | Rim_Silver | 192 | 0.007×0.088×0.088 |
| `Wheel_FR / Wheel_FR_Hub` | Mesh | Wheel_FR_Root | Rim_Silver | 448 | 0.056×0.180×0.180 |
| `Wheel_FR / Wheel_FR_LugBolts` | Mesh | Wheel_FR_Root | Chrome_Polished | 80 | 0.016×0.139×0.133 |
| `Wheel_FR / Wheel_FR_RimBarrel` | Mesh | Wheel_FR_Root | Rim_Silver | 768 | 0.226×0.510×0.510 |
| `Wheel_FR / Wheel_FR_RimBarrel_Back` | Mesh | Wheel_FR_Root | Rim_Barrel_Dark | 256 | 0.135×0.440×0.440 |
| `Wheel_FR / Wheel_FR_RimLip` | Mesh | Wheel_FR_Root | Rim_Silver_Bright | 1152 | 0.011×0.502×0.502 |
| `Wheel_FR / Wheel_FR_SidewallBead_I` | Mesh | Wheel_FR_Root | Tire_Rubber | 960 | 0.004×0.588×0.588 |
| `Wheel_FR / Wheel_FR_SidewallBead_O` | Mesh | Wheel_FR_Root | Tire_Rubber | 960 | 0.004×0.588×0.588 |
| `Wheel_FR / Wheel_FR_Spokes` | Mesh | Wheel_FR_Root | Rim_Silver | 510 | 0.065×0.478×0.483 |
| `Wheel_FR / Wheel_FR_Tire` | Mesh | Wheel_FR_Root | Tire_Rubber | 2688 | 0.255×0.712×0.712 |
| `Wheel_RL / Wheel_RL_BrakeCaliper` | Mesh | Wheel_RL_Root | Brake_Caliper_Red | 150 | 0.046×0.110×0.103 |
| `Wheel_RL / Wheel_RL_BrakeDisc` | Mesh | Wheel_RL_Root | Brake_Disc_Steel | 320 | 0.023×0.388×0.388 |
| `Wheel_RL / Wheel_RL_BrakeDisc_Drilled` | Mesh | Wheel_RL_Root | Intake_Dark | 580 | 0.002×0.358×0.362 |
| `Wheel_RL / Wheel_RL_BrakeHat` | Mesh | Wheel_RL_Root | Brake_Hat | 288 | 0.048×0.156×0.156 |
| `Wheel_RL / Wheel_RL_CenterCap` | Mesh | Wheel_RL_Root | Rim_Silver | 192 | 0.007×0.088×0.088 |
| `Wheel_RL / Wheel_RL_Hub` | Mesh | Wheel_RL_Root | Rim_Silver | 448 | 0.056×0.180×0.180 |
| `Wheel_RL / Wheel_RL_LugBolts` | Mesh | Wheel_RL_Root | Chrome_Polished | 80 | 0.016×0.139×0.133 |
| `Wheel_RL / Wheel_RL_RimBarrel` | Mesh | Wheel_RL_Root | Rim_Silver | 768 | 0.226×0.510×0.510 |
| `Wheel_RL / Wheel_RL_RimBarrel_Back` | Mesh | Wheel_RL_Root | Rim_Barrel_Dark | 256 | 0.135×0.440×0.440 |
| `Wheel_RL / Wheel_RL_RimLip` | Mesh | Wheel_RL_Root | Rim_Silver_Bright | 1152 | 0.011×0.502×0.502 |
| `Wheel_RL / Wheel_RL_SidewallBead_I` | Mesh | Wheel_RL_Root | Tire_Rubber | 960 | 0.004×0.588×0.588 |
| `Wheel_RL / Wheel_RL_SidewallBead_O` | Mesh | Wheel_RL_Root | Tire_Rubber | 960 | 0.004×0.588×0.588 |
| `Wheel_RL / Wheel_RL_Spokes` | Mesh | Wheel_RL_Root | Rim_Silver | 510 | 0.065×0.478×0.483 |
| `Wheel_RL / Wheel_RL_Tire` | Mesh | Wheel_RL_Root | Tire_Rubber | 2688 | 0.255×0.712×0.712 |
| `Wheel_RR / Wheel_RR_BrakeCaliper` | Mesh | Wheel_RR_Root | Brake_Caliper_Red | 150 | 0.046×0.110×0.103 |
| `Wheel_RR / Wheel_RR_BrakeDisc` | Mesh | Wheel_RR_Root | Brake_Disc_Steel | 320 | 0.023×0.388×0.388 |
| `Wheel_RR / Wheel_RR_BrakeDisc_Drilled` | Mesh | Wheel_RR_Root | Intake_Dark | 580 | 0.002×0.358×0.362 |
| `Wheel_RR / Wheel_RR_BrakeHat` | Mesh | Wheel_RR_Root | Brake_Hat | 288 | 0.048×0.156×0.156 |
| `Wheel_RR / Wheel_RR_CenterCap` | Mesh | Wheel_RR_Root | Rim_Silver | 192 | 0.007×0.088×0.088 |
| `Wheel_RR / Wheel_RR_Hub` | Mesh | Wheel_RR_Root | Rim_Silver | 448 | 0.056×0.180×0.180 |
| `Wheel_RR / Wheel_RR_LugBolts` | Mesh | Wheel_RR_Root | Chrome_Polished | 80 | 0.016×0.139×0.133 |
| `Wheel_RR / Wheel_RR_RimBarrel` | Mesh | Wheel_RR_Root | Rim_Silver | 768 | 0.226×0.510×0.510 |
| `Wheel_RR / Wheel_RR_RimBarrel_Back` | Mesh | Wheel_RR_Root | Rim_Barrel_Dark | 256 | 0.135×0.440×0.440 |
| `Wheel_RR / Wheel_RR_RimLip` | Mesh | Wheel_RR_Root | Rim_Silver_Bright | 1152 | 0.011×0.502×0.502 |
| `Wheel_RR / Wheel_RR_SidewallBead_I` | Mesh | Wheel_RR_Root | Tire_Rubber | 960 | 0.004×0.588×0.588 |
| `Wheel_RR / Wheel_RR_SidewallBead_O` | Mesh | Wheel_RR_Root | Tire_Rubber | 960 | 0.004×0.588×0.588 |
| `Wheel_RR / Wheel_RR_Spokes` | Mesh | Wheel_RR_Root | Rim_Silver | 510 | 0.065×0.478×0.483 |
| `Wheel_RR / Wheel_RR_Tire` | Mesh | Wheel_RR_Root | Tire_Rubber | 2688 | 0.255×0.712×0.712 |

### 08_Interior

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Canopy_Headliner` | Mesh | — | Interior_Alcantara_Charcoal | 2446 | 1.668×3.210×0.679 |
| `Interior_Cargo_Floor` | Mesh | — | Interior_Carpet | 26 | 1.040×1.060×0.035 |
| `Interior_Cargo_Side_L` | Mesh | — | Interior_Carpet | 26 | 0.030×1.040×0.420 |
| `Interior_Cargo_Side_R` | Mesh | — | Interior_Carpet | 26 | 0.030×1.040×0.420 |
| `Interior_Cargo_Sill` | Mesh | — | Interior_Plastic_Dark | 54 | 1.040×0.100×0.060 |
| `Interior_CenterConsole` | Mesh | — | Interior_Plastic_Dark | 54 | 0.240×1.020×0.280 |
| `Interior_Column_Stalk_L` | Mesh | — | Trim_Black_Plastic | 26 | 0.016×0.130×0.016 |
| `Interior_Column_Stalk_R` | Mesh | — | Trim_Black_Plastic | 26 | 0.016×0.130×0.016 |
| `Interior_Console_Armrest` | Mesh | — | Interior_Leather_Black | 54 | 0.220×0.340×0.070 |
| `Interior_CupHolder_1` | Mesh | — | Trim_Black_Plastic | 26 | 0.080×0.080×0.016 |
| `Interior_CupHolder_1_Well` | Mesh | — | Intake_Dark | 26 | 0.066×0.066×0.018 |
| `Interior_CupHolder_2` | Mesh | — | Trim_Black_Plastic | 26 | 0.080×0.080×0.016 |
| `Interior_CupHolder_2_Well` | Mesh | — | Intake_Dark | 26 | 0.066×0.066×0.018 |
| `Interior_Dash_Cowl` | Mesh | — | Interior_Alcantara_Charcoal | 640 | 1.320×0.300×0.090 |
| `Interior_Dashboard` | Mesh | — | Interior_Alcantara_Charcoal | 98 | 1.440×0.240×0.130 |
| `Interior_Dashboard_Trim` | Mesh | — | Interior_Trim_Silver | 26 | 1.360×0.020×0.032 |
| `Interior_Dashboard_Vent` | Mesh | — | Trim_Black_Plastic | 26 | 1.300×0.016×0.022 |
| `Interior_DoorArmrest_L` | Mesh | — | Interior_Leather_Black | 54 | 0.066×0.620×0.052 |
| `Interior_DoorArmrest_R` | Mesh | — | Interior_Leather_Black | 54 | 0.066×0.620×0.052 |
| `Interior_DoorCard_L` | Mesh | — | Interior_Plastic_Dark | 54 | 0.028×1.580×0.440 |
| `Interior_DoorCard_R` | Mesh | — | Interior_Plastic_Dark | 54 | 0.028×1.580×0.440 |
| `Interior_DoorCard_Upper_L` | Mesh | — | Interior_Alcantara_Charcoal | 54 | 0.030×1.580×0.160 |
| `Interior_DoorCard_Upper_R` | Mesh | — | Interior_Alcantara_Charcoal | 54 | 0.030×1.580×0.160 |
| `Interior_DoorPull_L` | Mesh | — | Interior_Trim_Silver | 26 | 0.020×0.110×0.022 |
| `Interior_DoorPull_R` | Mesh | — | Interior_Trim_Silver | 26 | 0.020×0.110×0.022 |
| `Interior_Floor_Carpet` | Mesh | — | Interior_Carpet | 26 | 1.440×2.060×0.025 |
| `Interior_Footwell_Panel` | Mesh | — | Interior_Plastic_Dark | 26 | 1.420×0.030×0.500 |
| `Interior_RearSeat_Backrest` | Mesh | — | Interior_Leather_Black | 98 | 1.260×0.115×0.580 |
| `Interior_RearSeat_Cushion` | Mesh | — | Interior_Leather_Black | 98 | 1.260×0.520×0.140 |
| `Interior_RearSeat_Headrest_C` | Mesh | — | Interior_Leather_Black | 98 | 0.240×0.110×0.140 |
| `Interior_RearSeat_Headrest_L` | Mesh | — | Interior_Leather_Black | 98 | 0.240×0.110×0.140 |
| `Interior_RearSeat_Headrest_R` | Mesh | — | Interior_Leather_Black | 98 | 0.240×0.110×0.140 |
| `Interior_RearSeat_Insert` | Mesh | — | Interior_Alcantara_Charcoal | 54 | 1.040×0.440×0.144 |
| `Interior_RearSeat_Insert_Back` | Mesh | — | Interior_Alcantara_Charcoal | 54 | 1.040×0.120×0.430 |
| `Interior_Screen_Stand` | Mesh | — | Interior_Plastic_Dark | 54 | 0.100×0.090×0.070 |
| `Interior_Seat_L_Backrest` | Mesh | — | Interior_Leather_Black | 98 | 0.440×0.115×0.737 |
| `Interior_Seat_L_Bolster_Back_L` | Mesh | — | Interior_Leather_Black | 54 | 0.070×0.140×0.642 |
| `Interior_Seat_L_Bolster_Back_R` | Mesh | — | Interior_Leather_Black | 54 | 0.070×0.140×0.642 |
| `Interior_Seat_L_Bolster_Cushion_L` | Mesh | — | Interior_Leather_Black | 54 | 0.070×0.450×0.165 |
| `Interior_Seat_L_Bolster_Cushion_R` | Mesh | — | Interior_Leather_Black | 54 | 0.070×0.450×0.165 |
| `Interior_Seat_L_Cushion` | Mesh | — | Interior_Leather_Black | 98 | 0.440×0.500×0.140 |
| `Interior_Seat_L_Headrest` | Mesh | — | Interior_Leather_Black | 98 | 0.260×0.120×0.160 |
| `Interior_Seat_L_Insert_Back` | Mesh | — | Interior_Alcantara_Charcoal | 54 | 0.200×0.120×0.547 |
| `Interior_Seat_L_Insert_Cushion` | Mesh | — | Interior_Alcantara_Charcoal | 54 | 0.200×0.420×0.144 |
| `Interior_Seat_L_Rail` | Mesh | — | Underbody_Plastic_Dark | 54 | 0.400×0.500×0.050 |
| `Interior_Seat_R_Backrest` | Mesh | — | Interior_Leather_Black | 98 | 0.440×0.115×0.737 |
| `Interior_Seat_R_Bolster_Back_L` | Mesh | — | Interior_Leather_Black | 54 | 0.070×0.140×0.642 |
| `Interior_Seat_R_Bolster_Back_R` | Mesh | — | Interior_Leather_Black | 54 | 0.070×0.140×0.642 |
| `Interior_Seat_R_Bolster_Cushion_L` | Mesh | — | Interior_Leather_Black | 54 | 0.070×0.450×0.165 |
| `Interior_Seat_R_Bolster_Cushion_R` | Mesh | — | Interior_Leather_Black | 54 | 0.070×0.450×0.165 |
| `Interior_Seat_R_Cushion` | Mesh | — | Interior_Leather_Black | 98 | 0.440×0.500×0.140 |
| `Interior_Seat_R_Headrest` | Mesh | — | Interior_Leather_Black | 98 | 0.260×0.120×0.160 |
| `Interior_Seat_R_Insert_Back` | Mesh | — | Interior_Alcantara_Charcoal | 54 | 0.200×0.120×0.547 |
| `Interior_Seat_R_Insert_Cushion` | Mesh | — | Interior_Alcantara_Charcoal | 54 | 0.200×0.420×0.144 |
| `Interior_Seat_R_Rail` | Mesh | — | Underbody_Plastic_Dark | 54 | 0.400×0.500×0.050 |
| `Interior_SideVent_L` | Mesh | — | Trim_Black_Plastic | 26 | 0.060×0.028×0.034 |
| `Interior_SideVent_R` | Mesh | — | Trim_Black_Plastic | 26 | 0.060×0.028×0.034 |
| `Interior_SteeringWheel_Button_L` | Mesh | — | Interior_Plastic_Dark | 54 | 0.046×0.040×0.014 |
| `Interior_SteeringWheel_Button_R` | Mesh | — | Interior_Plastic_Dark | 54 | 0.046×0.040×0.014 |
| `Interior_SteeringWheel_Hub` | Mesh | — | Interior_Leather_Black | 98 | 0.148×0.124×0.052 |
| `Interior_SteeringWheel_Rim` | Mesh | — | Interior_Leather_Black | 784 | 0.412×0.412×0.041 |
| `Interior_SteeringWheel_Scroll_L` | Mesh | — | Interior_Trim_Silver | 20 | 0.024×0.030×0.024 |
| `Interior_SteeringWheel_Scroll_R` | Mesh | — | Interior_Trim_Silver | 20 | 0.024×0.030×0.024 |
| `Interior_SteeringWheel_Spoke_Bottom` | Mesh | — | Interior_Plastic_Dark | 54 | 0.032×0.130×0.020 |
| `Interior_SteeringWheel_Spoke_L` | Mesh | — | Interior_Plastic_Dark | 54 | 0.140×0.032×0.020 |
| `Interior_SteeringWheel_Spoke_R` | Mesh | — | Interior_Plastic_Dark | 54 | 0.140×0.032×0.020 |
| `Interior_Steering_Column` | Mesh | — | Interior_Plastic_Dark | 22 | 0.056×0.056×0.443 |
| `Interior_Touchscreen_Bezel` | Mesh | — | Trim_Black_Plastic | 54 | 0.412×0.016×0.268 |
| `Interior_Touchscreen_Glass` | Mesh | — | Screen_Glass | 26 | 0.396×0.006×0.250 |
| `Interior_Wireless_Pad` | Mesh | — | Interior_Alcantara_Charcoal | 26 | 0.180×0.190×0.010 |

### 09_Chassis_And_Undertray

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Chassis_SideRail_L` | Mesh | — | Underbody_Plastic_Dark | 54 | 0.055×2.600×0.070 |
| `Chassis_SideRail_R` | Mesh | — | Underbody_Plastic_Dark | 54 | 0.055×2.600×0.070 |
| `Chassis_Undertray` | Mesh | — | Underbody_Plastic_Dark | 54 | 1.700×4.180×0.016 |
| `WheelWell_Back_FL` | Mesh | — | Intake_Dark | 44 | 0.000×0.836×0.588 |
| `WheelWell_Back_FR` | Mesh | — | Intake_Dark | 44 | 0.000×0.836×0.588 |
| `WheelWell_Back_RL` | Mesh | — | Intake_Dark | 44 | 0.000×0.836×0.588 |
| `WheelWell_Back_RR` | Mesh | — | Intake_Dark | 44 | 0.000×0.836×0.588 |
| `WheelWell_Liner_FL` | Mesh | — | Intake_Dark | 178 | 0.385×0.856×0.602 |
| `WheelWell_Liner_FR` | Mesh | — | Intake_Dark | 178 | 0.385×0.856×0.602 |
| `WheelWell_Liner_RL` | Mesh | — | Intake_Dark | 178 | 0.386×0.856×0.602 |
| `WheelWell_Liner_RR` | Mesh | — | Intake_Dark | 178 | 0.386×0.856×0.602 |

### 10_Rear_Bumper_And_Diffuser

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Rear_Bumper_Cladding` | Mesh | — | Trim_Black_Plastic | 224 | 1.520×0.000×0.196 |
| `Rear_Diffuser_Insert` | Mesh | — | Underbody_Plastic_Dark | 120 | 1.280×0.000×0.080 |
| `Rear_Reflector_L` | Mesh | — | TailLight_Red | 40 | 0.120×0.000×0.024 |
| `Rear_Reflector_R` | Mesh | — | TailLight_Red | 40 | 0.120×0.000×0.024 |

### 11_Front_Bumper_And_Lip

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Front_AirCurtain_L_Frame` | Mesh | — | Trim_Black_Plastic | 80 | 0.064×0.000×0.170 |
| `Front_AirCurtain_L_Mesh` | Mesh | — | Intake_Dark | 70 | 0.038×0.000×0.136 |
| `Front_AirCurtain_R_Frame` | Mesh | — | Trim_Black_Plastic | 80 | 0.064×0.000×0.170 |
| `Front_AirCurtain_R_Mesh` | Mesh | — | Intake_Dark | 70 | 0.038×0.000×0.136 |
| `Front_Chin_Lip` | Mesh | — | Trim_Black_Plastic | 151 | 1.356×0.161×0.026 |
| `Front_Intake_Frame` | Mesh | — | Trim_Black_Plastic | 192 | 0.940×0.000×0.100 |
| `Front_Intake_Mesh` | Mesh | — | Intake_Dark | 144 | 0.880×0.000×0.068 |
| `Front_Intake_Slat_1` | Mesh | — | Intake_Slat | 96 | 0.848×0.013×0.012 |
| `Front_Intake_Slat_2` | Mesh | — | Intake_Slat | 96 | 0.848×0.013×0.012 |
| `Front_Valance` | Mesh | — | Trim_Black_Plastic | 110 | 0.940×0.010×0.080 |

## Studio (not part of the car, collection `STUDIO`)

`CAM_01_Front34`, `CAM_02_Rear34`, `CAM_03_SideOrtho`, `CAM_04_TopOrtho`, `STUDIO_Cyclorama`, `STUDIO_Softbox_Fill`, `STUDIO_Softbox_Key`, `STUDIO_Softbox_Rim`, `STUDIO_Strip_Left`, `STUDIO_Strip_Right`, `STUDIO_Strip_Roof`.

Cameras: `CAM_01_Front34` (85 mm, 3/4 front-left), `CAM_02_Rear34` (85 mm, 3/4 rear-right), `CAM_03_SideOrtho`, `CAM_04_TopOrtho`. Renderer: Cycles, AgX Medium High Contrast, 96 samples + OIDN denoise.
