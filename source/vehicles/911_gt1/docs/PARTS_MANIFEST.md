# Porsche 911 GT1 (Speed Yellow, NFS5 race version) — Parts Manifest

Built from scratch in Blender from procedural meshes and procedural PBR materials. `reference/gt1` was used only as a measurement reference (LOD1, non-damaged, no driver parts); no OBJ/MTL/texture from the reference directory or `reference/996` is present in the scene.

## Overall check

- Overall bounding box (model only, including mirrors and antenna): **2.071 m (W) × 4.899 m (L) × 1.271 m (H)** (target 2.07 × 4.86 × 1.07 m)
- X range: -1.0355 … 1.0355 m; Y range: -2.4570 … 2.4415 m (front = −Y); Z range: 0.0000 … 1.2714 m (tyres on Z = 0)
- Wheelbase: 2.625 m (front axle Y = −1.280 m, rear axle Y = +1.345 m); front tyre R = 0.331 m / 275 mm wide, rear tyre R = 0.340 m / 315 mm wide; outer sidewall track: front 1.965 m, rear 2.011 m.
- Object totals in `GT1_Porsche_911`: **291 parts** (16 CURVE, 4 EMPTY, 275 MESH), **154,326 triangles** after modifiers.

## Collections

| Collection | Objects (incl. empties) | Mesh | Curve | Font | Empty | Triangles |
|---|---:|---:|---:|---:|---:|---:|
| 01_Body_Shell | 2 | 2 | 0 | 0 | 0 | 37,686 |
| 02_Glazing | 4 | 4 | 0 | 0 | 0 | 3,240 |
| 03_Trim_And_Seals | 16 | 10 | 6 | 0 | 0 | 1,248 |
| 04_Aero_And_Vents | 44 | 44 | 0 | 0 | 0 | 7,084 |
| 05_Lighting | 32 | 28 | 4 | 0 | 0 | 13,144 |
| 06_Mirrors | 8 | 8 | 0 | 0 | 0 | 4,956 |
| 07_Wheels | 60 | 56 | 0 | 0 | 4 | 65,360 |
| 08_Interior | 58 | 52 | 6 | 0 | 0 | 9,976 |
| 09_Chassis_And_Undertray | 11 | 11 | 0 | 0 | 0 | 1,924 |
| 10_Exhaust | 10 | 10 | 0 | 0 | 0 | 2,816 |
| 11_Rear_Wing | 15 | 15 | 0 | 0 | 0 | 2,196 |
| 12_Front_Splitter_And_Intakes | 22 | 22 | 0 | 0 | 0 | 3,488 |
| 13_Rear_Diffuser | 13 | 13 | 0 | 0 | 0 | 1,208 |
| **Total** | **295** | **275** | **16** | **0** | **4** | **154,326** |

### Wheel assemblies (independent, parented to `Wheel_xx_Root` empties)

Each of the four wheel collections contains 14 mesh parts: `Tire`, two `SidewallBead` rings, `RimBarrel`, `RimLip`, `RimBarrel_Back`, `Spokes` (5-spoke centre-lock), `Hub`, `CenterLockNut`, `CenterLockCap`, `BrakeDisc`, `BrakeHat`, `BrakeDisc_Drilled`, `BrakeCaliper`.

## Objects by collection

### 01_Body_Shell

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Body_Shell` | Mesh | — | Paint_SpeedYellow | 10275 | 2.064×4.850×0.756 |
| `Canopy_RoofAndPillars` | Mesh | — | Paint_SpeedYellow | 7990 | 1.268×2.640×0.614 |

### 02_Glazing

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `SideWindow_L_Glass` | Mesh | — | Glass_Tinted_Auto | 312 | 0.145×1.014×0.369 |
| `SideWindow_R_Glass` | Mesh | — | Glass_Tinted_Auto | 312 | 0.145×1.014×0.369 |
| `Windshield_Glass` | Mesh | — | Glass_Windscreen | 900 | 1.044×0.888×0.559 |
| `Windshield_Sunstrip` | Mesh | — | Banner_Black_Vinyl | 96 | 0.879×0.206×0.187 |

### 03_Trim_And_Seals

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `DoorSeam_L` | Curve | — | Door_Seam | — | — |
| `DoorSeam_R` | Curve | — | Door_Seam | — | — |
| `Door_Handle_L` | Mesh | — | Carbon_Matte | 32 | 0.006×0.120×0.032 |
| `Door_Handle_R` | Mesh | — | Carbon_Matte | 32 | 0.006×0.120×0.032 |
| `EngineCover_Trim` | Curve | — | Rubber_Trim | — | — |
| `FuelFiller_Cap_L` | Mesh | — | Aluminum_Satin | 96 | 0.021×0.120×0.100 |
| `FuelFiller_Cap_R` | Mesh | — | Aluminum_Satin | 96 | 0.021×0.120×0.100 |
| `FuelFiller_Ring_L` | Mesh | — | Rubber_Trim | 96 | 0.032×0.140×0.118 |
| `FuelFiller_Ring_R` | Mesh | — | Rubber_Trim | 96 | 0.032×0.140×0.118 |
| `Plate_Front` | Mesh | — | Plate_Base | 54 | 0.440×0.010×0.140 |
| `Plate_Rear` | Mesh | — | Plate_Base | 54 | 0.440×0.010×0.140 |
| `Roof_Antenna` | Mesh | — | Trim_Black_Plastic | 14 | 0.009×0.009×0.142 |
| `Roof_Antenna_Base` | Mesh | — | Carbon_Matte | 26 | 0.034×0.034×0.020 |
| `SideWindow_L_Trim` | Curve | — | Rubber_Trim | — | — |
| `SideWindow_R_Trim` | Curve | — | Rubber_Trim | — | — |
| `Windshield_Trim` | Curve | — | Rubber_Trim | — | — |

### 04_Aero_And_Vents

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `EngineCover_LouverPanel` | Mesh | — | Carbon_Weave | 528 | 0.900×0.570×0.363 |
| `EngineCover_Louver_01` | Mesh | — | Carbon_Matte | 32 | 0.777×0.048×0.093 |
| `EngineCover_Louver_02` | Mesh | — | Carbon_Matte | 32 | 0.757×0.048×0.086 |
| `EngineCover_Louver_03` | Mesh | — | Carbon_Matte | 32 | 0.734×0.048×0.079 |
| `EngineCover_Louver_04` | Mesh | — | Carbon_Matte | 32 | 0.707×0.048×0.066 |
| `EngineCover_Louver_05` | Mesh | — | Carbon_Matte | 32 | 0.676×0.048×0.055 |
| `EngineCover_Louver_06` | Mesh | — | Carbon_Matte | 32 | 0.641×0.048×0.046 |
| `EngineCover_Louver_07` | Mesh | — | Carbon_Matte | 32 | 0.604×0.047×0.038 |
| `Fender_Louver_L_1` | Mesh | — | Intake_Slat | 30 | 0.166×0.027×0.030 |
| `Fender_Louver_L_2` | Mesh | — | Intake_Slat | 30 | 0.166×0.027×0.027 |
| `Fender_Louver_L_3` | Mesh | — | Intake_Slat | 30 | 0.166×0.027×0.023 |
| `Fender_Louver_L_4` | Mesh | — | Intake_Slat | 30 | 0.166×0.027×0.020 |
| `Fender_Louver_R_1` | Mesh | — | Intake_Slat | 30 | 0.166×0.027×0.030 |
| `Fender_Louver_R_2` | Mesh | — | Intake_Slat | 30 | 0.166×0.027×0.027 |
| `Fender_Louver_R_3` | Mesh | — | Intake_Slat | 30 | 0.166×0.027×0.023 |
| `Fender_Louver_R_4` | Mesh | — | Intake_Slat | 30 | 0.166×0.027×0.021 |
| `Hood_Vent_Panel` | Mesh | — | Carbon_Weave | 216 | 0.460×0.284×0.077 |
| `Hood_Vent_Slat_1` | Mesh | — | Intake_Slat | 48 | 0.376×0.021×0.021 |
| `Hood_Vent_Slat_2` | Mesh | — | Intake_Slat | 48 | 0.376×0.021×0.022 |
| `Hood_Vent_Slat_3` | Mesh | — | Intake_Slat | 48 | 0.376×0.021×0.022 |
| `Hood_Vent_Slat_4` | Mesh | — | Intake_Slat | 48 | 0.376×0.021×0.022 |
| `Hood_Vent_Slat_5` | Mesh | — | Intake_Slat | 48 | 0.376×0.021×0.022 |
| `RoofScoop_Carbon` | Mesh | — | Carbon_Weave | 256 | 0.323×0.830×0.106 |
| `RoofScoop_IntakeMouth` | Mesh | — | Intake_Dark | 42 | 0.210×0.030×0.006 |
| `RoofScoop_Vane_1` | Mesh | — | Carbon_Matte | 6 | 0.016×0.027×0.008 |
| `RoofScoop_Vane_2` | Mesh | — | Carbon_Matte | 6 | 0.016×0.027×0.008 |
| `SideIntake_Front_L_Duct` | Mesh | — | Intake_Dark | 140 | 0.041×0.280×0.224 |
| `SideIntake_Front_L_Frame` | Mesh | — | Carbon_Weave | 168 | 0.047×0.316×0.260 |
| `SideIntake_Front_L_Vane_1` | Mesh | — | Intake_Slat | 40 | 0.022×0.026×0.204 |
| `SideIntake_Front_L_Vane_2` | Mesh | — | Intake_Slat | 40 | 0.022×0.026×0.204 |
| `SideIntake_Front_R_Duct` | Mesh | — | Intake_Dark | 140 | 0.041×0.280×0.224 |
| `SideIntake_Front_R_Frame` | Mesh | — | Carbon_Weave | 168 | 0.047×0.316×0.260 |
| `SideIntake_Front_R_Vane_1` | Mesh | — | Intake_Slat | 40 | 0.022×0.026×0.204 |
| `SideIntake_Front_R_Vane_2` | Mesh | — | Intake_Slat | 40 | 0.022×0.026×0.204 |
| `SideIntake_Rear_L_Duct` | Mesh | — | Intake_Dark | 140 | 0.031×0.280×0.200 |
| `SideIntake_Rear_L_Frame` | Mesh | — | Carbon_Weave | 168 | 0.036×0.316×0.236 |
| `SideIntake_Rear_L_Vane_1` | Mesh | — | Intake_Slat | 40 | 0.016×0.024×0.180 |
| `SideIntake_Rear_L_Vane_2` | Mesh | — | Intake_Slat | 40 | 0.016×0.024×0.180 |
| `SideIntake_Rear_R_Duct` | Mesh | — | Intake_Dark | 140 | 0.031×0.280×0.200 |
| `SideIntake_Rear_R_Frame` | Mesh | — | Carbon_Weave | 168 | 0.036×0.316×0.236 |
| `SideIntake_Rear_R_Vane_1` | Mesh | — | Intake_Slat | 40 | 0.016×0.024×0.180 |
| `SideIntake_Rear_R_Vane_2` | Mesh | — | Intake_Slat | 40 | 0.016×0.024×0.180 |
| `SideSkirt_L_Blade` | Mesh | — | Carbon_Weave | 90 | 0.500×1.838×0.056 |
| `SideSkirt_R_Blade` | Mesh | — | Carbon_Weave | 90 | 0.500×1.838×0.056 |

### 05_Lighting

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Headlight_L_Bezel` | Curve | — | Chrome_Polished | — | — |
| `Headlight_L_Gasket` | Curve | — | Rubber_Trim | — | — |
| `Headlight_L_Housing` | Mesh | — | Trim_Black_Plastic | 222 | 0.356×0.244×0.099 |
| `Headlight_L_Indicator` | Mesh | — | Indicator_Amber | 288 | 0.064×0.034×0.026 |
| `Headlight_L_Lens` | Mesh | — | Headlight_ClearLens | 968 | 0.234×0.160×0.112 |
| `Headlight_L_ProjectorBarrel_1` | Mesh | — | Chrome_Polished | 142 | 0.062×0.062×0.036 |
| `Headlight_L_ProjectorBarrel_2` | Mesh | — | Chrome_Polished | 142 | 0.050×0.050×0.036 |
| `Headlight_L_ProjectorCore_1` | Mesh | — | Headlight_Projector | 288 | 0.042×0.042×0.022 |
| `Headlight_L_ProjectorCore_2` | Mesh | — | Headlight_Projector | 288 | 0.034×0.034×0.022 |
| `Headlight_L_Reflector` | Mesh | — | Chrome_Polished | 576 | 0.226×0.152×0.040 |
| `Headlight_R_Bezel` | Curve | — | Chrome_Polished | — | — |
| `Headlight_R_Gasket` | Curve | — | Rubber_Trim | — | — |
| `Headlight_R_Housing` | Mesh | — | Trim_Black_Plastic | 222 | 0.356×0.244×0.099 |
| `Headlight_R_Indicator` | Mesh | — | Indicator_Amber | 288 | 0.064×0.034×0.026 |
| `Headlight_R_Lens` | Mesh | — | Headlight_ClearLens | 968 | 0.234×0.160×0.112 |
| `Headlight_R_ProjectorBarrel_1` | Mesh | — | Chrome_Polished | 142 | 0.062×0.062×0.036 |
| `Headlight_R_ProjectorBarrel_2` | Mesh | — | Chrome_Polished | 142 | 0.050×0.050×0.036 |
| `Headlight_R_ProjectorCore_1` | Mesh | — | Headlight_Projector | 288 | 0.042×0.042×0.022 |
| `Headlight_R_ProjectorCore_2` | Mesh | — | Headlight_Projector | 288 | 0.034×0.034×0.022 |
| `Headlight_R_Reflector` | Mesh | — | Chrome_Polished | 576 | 0.226×0.152×0.040 |
| `Taillight_L_AmberLens` | Mesh | — | TailLight_Amber | 80 | 0.108×0.000×0.100 |
| `Taillight_L_Divider` | Mesh | — | Trim_Black_Plastic | 28 | 0.016×0.000×0.108 |
| `Taillight_L_Housing` | Mesh | — | Trim_Black_Plastic | 144 | 0.320×0.003×0.130 |
| `Taillight_L_LED_1` | Mesh | — | TailLight_LED_Bar | 36 | 0.124×0.000×0.012 |
| `Taillight_L_LED_2` | Mesh | — | TailLight_LED_Bar | 36 | 0.124×0.000×0.012 |
| `Taillight_L_RedLens` | Mesh | — | TailLight_Red | 112 | 0.184×0.000×0.100 |
| `Taillight_R_AmberLens` | Mesh | — | TailLight_Amber | 80 | 0.108×0.000×0.100 |
| `Taillight_R_Divider` | Mesh | — | Trim_Black_Plastic | 28 | 0.016×0.000×0.108 |
| `Taillight_R_Housing` | Mesh | — | Trim_Black_Plastic | 144 | 0.320×0.003×0.130 |
| `Taillight_R_LED_1` | Mesh | — | TailLight_LED_Bar | 36 | 0.124×0.000×0.012 |
| `Taillight_R_LED_2` | Mesh | — | TailLight_LED_Bar | 36 | 0.124×0.000×0.012 |
| `Taillight_R_RedLens` | Mesh | — | TailLight_Red | 112 | 0.184×0.000×0.100 |

### 06_Mirrors

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Mirror_L_Bezel` | Mesh | — | Trim_Black_Plastic | 182 | 0.146×0.084×0.005 |
| `Mirror_L_Glass` | Mesh | — | Mirror_Glass | 110 | 0.130×0.072×0.003 |
| `Mirror_L_Housing` | Mesh | — | Paint_SpeedYellow | 800 | 0.158×0.116×0.094 |
| `Mirror_L_Stalk` | Mesh | — | Paint_SpeedYellow | 117 | 0.156×0.126×0.102 |
| `Mirror_R_Bezel` | Mesh | — | Trim_Black_Plastic | 182 | 0.146×0.084×0.005 |
| `Mirror_R_Glass` | Mesh | — | Mirror_Glass | 110 | 0.130×0.072×0.003 |
| `Mirror_R_Housing` | Mesh | — | Paint_SpeedYellow | 800 | 0.158×0.116×0.094 |
| `Mirror_R_Stalk` | Mesh | — | Paint_SpeedYellow | 117 | 0.156×0.126×0.102 |

### 07_Wheels

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Wheel_FL_Root` | EMPTY | — | — | — | — |
| `Wheel_FR_Root` | EMPTY | — | — | — | — |
| `Wheel_RL_Root` | EMPTY | — | — | — | — |
| `Wheel_RR_Root` | EMPTY | — | — | — | — |
| `Wheel_FL / Wheel_FL_BrakeCaliper` | Mesh | Wheel_FL_Root | Brake_Caliper_Red | 150 | 0.056×0.120×0.120 |
| `Wheel_FL / Wheel_FL_BrakeDisc` | Mesh | Wheel_FL_Root | Brake_Disc_Steel | 320 | 0.028×0.412×0.412 |
| `Wheel_FL / Wheel_FL_BrakeDisc_Drilled` | Mesh | Wheel_FL_Root | Intake_Dark | 580 | 0.002×0.390×0.394 |
| `Wheel_FL / Wheel_FL_BrakeHat` | Mesh | Wheel_FL_Root | Brake_Hat | 288 | 0.066×0.184×0.184 |
| `Wheel_FL / Wheel_FL_CenterLockCap` | Mesh | Wheel_FL_Root | Anodized_Gold | 96 | 0.004×0.044×0.044 |
| `Wheel_FL / Wheel_FL_CenterLockNut` | Mesh | Wheel_FL_Root | Anodized_Red | 108 | 0.025×0.070×0.062 |
| `Wheel_FL / Wheel_FL_Hub` | Mesh | Wheel_FL_Root | Rim_Silver | 448 | 0.074×0.168×0.168 |
| `Wheel_FL / Wheel_FL_RimBarrel` | Mesh | Wheel_FL_Root | Rim_Silver | 768 | 0.246×0.498×0.498 |
| `Wheel_FL / Wheel_FL_RimBarrel_Back` | Mesh | Wheel_FL_Root | Rim_Barrel_Dark | 256 | 0.154×0.424×0.424 |
| `Wheel_FL / Wheel_FL_RimLip` | Mesh | Wheel_FL_Root | Rim_Silver_Bright | 1152 | 0.011×0.492×0.492 |
| `Wheel_FL / Wheel_FL_SidewallBead_I` | Mesh | Wheel_FL_Root | Tire_Rubber | 960 | 0.004×0.580×0.580 |
| `Wheel_FL / Wheel_FL_SidewallBead_O` | Mesh | Wheel_FL_Root | Tire_Rubber | 960 | 0.004×0.580×0.580 |
| `Wheel_FL / Wheel_FL_Spokes` | Mesh | Wheel_FL_Root | Rim_Silver | 420 | 0.049×0.471×0.450 |
| `Wheel_FL / Wheel_FL_Tire` | Mesh | Wheel_FL_Root | Tire_Rubber | 1440 | 0.275×0.662×0.662 |
| `Wheel_FR / Wheel_FR_BrakeCaliper` | Mesh | Wheel_FR_Root | Brake_Caliper_Red | 150 | 0.056×0.120×0.120 |
| `Wheel_FR / Wheel_FR_BrakeDisc` | Mesh | Wheel_FR_Root | Brake_Disc_Steel | 320 | 0.028×0.412×0.412 |
| `Wheel_FR / Wheel_FR_BrakeDisc_Drilled` | Mesh | Wheel_FR_Root | Intake_Dark | 580 | 0.002×0.390×0.394 |
| `Wheel_FR / Wheel_FR_BrakeHat` | Mesh | Wheel_FR_Root | Brake_Hat | 288 | 0.066×0.184×0.184 |
| `Wheel_FR / Wheel_FR_CenterLockCap` | Mesh | Wheel_FR_Root | Anodized_Gold | 96 | 0.004×0.044×0.044 |
| `Wheel_FR / Wheel_FR_CenterLockNut` | Mesh | Wheel_FR_Root | Anodized_Red | 108 | 0.025×0.070×0.062 |
| `Wheel_FR / Wheel_FR_Hub` | Mesh | Wheel_FR_Root | Rim_Silver | 448 | 0.074×0.168×0.168 |
| `Wheel_FR / Wheel_FR_RimBarrel` | Mesh | Wheel_FR_Root | Rim_Silver | 768 | 0.246×0.498×0.498 |
| `Wheel_FR / Wheel_FR_RimBarrel_Back` | Mesh | Wheel_FR_Root | Rim_Barrel_Dark | 256 | 0.154×0.424×0.424 |
| `Wheel_FR / Wheel_FR_RimLip` | Mesh | Wheel_FR_Root | Rim_Silver_Bright | 1152 | 0.011×0.492×0.492 |
| `Wheel_FR / Wheel_FR_SidewallBead_I` | Mesh | Wheel_FR_Root | Tire_Rubber | 960 | 0.004×0.580×0.580 |
| `Wheel_FR / Wheel_FR_SidewallBead_O` | Mesh | Wheel_FR_Root | Tire_Rubber | 960 | 0.004×0.580×0.580 |
| `Wheel_FR / Wheel_FR_Spokes` | Mesh | Wheel_FR_Root | Rim_Silver | 420 | 0.049×0.471×0.450 |
| `Wheel_FR / Wheel_FR_Tire` | Mesh | Wheel_FR_Root | Tire_Rubber | 1440 | 0.275×0.662×0.662 |
| `Wheel_RL / Wheel_RL_BrakeCaliper` | Mesh | Wheel_RL_Root | Brake_Caliper_Red | 150 | 0.065×0.120×0.120 |
| `Wheel_RL / Wheel_RL_BrakeDisc` | Mesh | Wheel_RL_Root | Brake_Disc_Steel | 320 | 0.031×0.428×0.428 |
| `Wheel_RL / Wheel_RL_BrakeDisc_Drilled` | Mesh | Wheel_RL_Root | Intake_Dark | 580 | 0.002×0.390×0.394 |
| `Wheel_RL / Wheel_RL_BrakeHat` | Mesh | Wheel_RL_Root | Brake_Hat | 288 | 0.076×0.184×0.184 |
| `Wheel_RL / Wheel_RL_CenterLockCap` | Mesh | Wheel_RL_Root | Anodized_Gold | 96 | 0.005×0.044×0.044 |
| `Wheel_RL / Wheel_RL_CenterLockNut` | Mesh | Wheel_RL_Root | Anodized_Red | 108 | 0.028×0.070×0.062 |
| `Wheel_RL / Wheel_RL_Hub` | Mesh | Wheel_RL_Root | Rim_Silver | 448 | 0.085×0.168×0.168 |
| `Wheel_RL / Wheel_RL_RimBarrel` | Mesh | Wheel_RL_Root | Rim_Silver | 768 | 0.282×0.516×0.516 |
| `Wheel_RL / Wheel_RL_RimBarrel_Back` | Mesh | Wheel_RL_Root | Rim_Barrel_Dark | 256 | 0.176×0.442×0.442 |
| `Wheel_RL / Wheel_RL_RimLip` | Mesh | Wheel_RL_Root | Rim_Silver_Bright | 1152 | 0.011×0.510×0.510 |
| `Wheel_RL / Wheel_RL_SidewallBead_I` | Mesh | Wheel_RL_Root | Tire_Rubber | 960 | 0.004×0.598×0.598 |
| `Wheel_RL / Wheel_RL_SidewallBead_O` | Mesh | Wheel_RL_Root | Tire_Rubber | 960 | 0.004×0.598×0.598 |
| `Wheel_RL / Wheel_RL_Spokes` | Mesh | Wheel_RL_Root | Rim_Silver | 420 | 0.057×0.489×0.466 |
| `Wheel_RL / Wheel_RL_Tire` | Mesh | Wheel_RL_Root | Tire_Rubber | 1440 | 0.315×0.680×0.680 |
| `Wheel_RR / Wheel_RR_BrakeCaliper` | Mesh | Wheel_RR_Root | Brake_Caliper_Red | 150 | 0.065×0.120×0.120 |
| `Wheel_RR / Wheel_RR_BrakeDisc` | Mesh | Wheel_RR_Root | Brake_Disc_Steel | 320 | 0.031×0.428×0.428 |
| `Wheel_RR / Wheel_RR_BrakeDisc_Drilled` | Mesh | Wheel_RR_Root | Intake_Dark | 580 | 0.002×0.390×0.394 |
| `Wheel_RR / Wheel_RR_BrakeHat` | Mesh | Wheel_RR_Root | Brake_Hat | 288 | 0.076×0.184×0.184 |
| `Wheel_RR / Wheel_RR_CenterLockCap` | Mesh | Wheel_RR_Root | Anodized_Gold | 96 | 0.005×0.044×0.044 |
| `Wheel_RR / Wheel_RR_CenterLockNut` | Mesh | Wheel_RR_Root | Anodized_Red | 108 | 0.028×0.070×0.062 |
| `Wheel_RR / Wheel_RR_Hub` | Mesh | Wheel_RR_Root | Rim_Silver | 448 | 0.085×0.168×0.168 |
| `Wheel_RR / Wheel_RR_RimBarrel` | Mesh | Wheel_RR_Root | Rim_Silver | 768 | 0.282×0.516×0.516 |
| `Wheel_RR / Wheel_RR_RimBarrel_Back` | Mesh | Wheel_RR_Root | Rim_Barrel_Dark | 256 | 0.176×0.442×0.442 |
| `Wheel_RR / Wheel_RR_RimLip` | Mesh | Wheel_RR_Root | Rim_Silver_Bright | 1152 | 0.011×0.510×0.510 |
| `Wheel_RR / Wheel_RR_SidewallBead_I` | Mesh | Wheel_RR_Root | Tire_Rubber | 960 | 0.004×0.598×0.598 |
| `Wheel_RR / Wheel_RR_SidewallBead_O` | Mesh | Wheel_RR_Root | Tire_Rubber | 960 | 0.004×0.598×0.598 |
| `Wheel_RR / Wheel_RR_Spokes` | Mesh | Wheel_RR_Root | Rim_Silver | 420 | 0.057×0.489×0.466 |
| `Wheel_RR / Wheel_RR_Tire` | Mesh | Wheel_RR_Root | Tire_Rubber | 1440 | 0.315×0.680×0.680 |

### 08_Interior

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Interior_CenterConsole` | Mesh | — | Carbon_Matte | 54 | 0.160×0.820×0.220 |
| `Interior_Dash_Cowl` | Mesh | — | Interior_Alcantara_Charcoal | 640 | 1.200×0.400×0.116 |
| `Interior_Dashboard` | Mesh | — | Interior_Alcantara_Charcoal | 98 | 1.220×0.380×0.135 |
| `Interior_Floor_Tray` | Mesh | — | Carbon_Matte | 26 | 1.240×1.720×0.030 |
| `Interior_Gauge_1_Bezel` | Curve | — | Chrome_Polished | — | — |
| `Interior_Gauge_1_Face` | Mesh | — | Interior_GaugeFace | 202 | 0.092×0.092×0.008 |
| `Interior_Gauge_1_Needle` | Mesh | — | Interior_GaugeNeedle | 6 | 0.004×0.040×0.002 |
| `Interior_Gauge_2_Bezel` | Curve | — | Chrome_Polished | — | — |
| `Interior_Gauge_2_Face` | Mesh | — | Interior_GaugeFace | 202 | 0.086×0.086×0.008 |
| `Interior_Gauge_2_Needle` | Mesh | — | Interior_GaugeNeedle | 6 | 0.004×0.038×0.002 |
| `Interior_GearKnob` | Mesh | — | Interior_Leather_Black | 288 | 0.060×0.060×0.064 |
| `Interior_GearLever` | Mesh | — | Aluminum_Satin | 22 | 0.024×0.024×0.160 |
| `Interior_Handbrake` | Mesh | — | Aluminum_Satin | 54 | 0.035×0.200×0.036 |
| `Interior_Instrument_Binnacle` | Mesh | — | Interior_Alcantara_Charcoal | 576 | 0.410×0.190×0.156 |
| `Interior_RollBar_Brace_L` | Curve | — | Metal_Dark | — | — |
| `Interior_RollBar_Brace_R` | Curve | — | Metal_Dark | — | — |
| `Interior_RollBar_HarnessBar` | Curve | — | Metal_Dark | — | — |
| `Interior_RollBar_MainHoop` | Curve | — | Metal_Dark | — | — |
| `Interior_Seat_L_Accent_Back` | Mesh | — | Interior_Accent_Red | 54 | 0.145×0.104×0.574 |
| `Interior_Seat_L_Accent_Cushion` | Mesh | — | Interior_Accent_Red | 54 | 0.145×0.420×0.111 |
| `Interior_Seat_L_Backrest` | Mesh | — | Interior_Alcantara_Charcoal | 98 | 0.420×0.100×0.742 |
| `Interior_Seat_L_Bolster_Back_L` | Mesh | — | Interior_Alcantara_Charcoal | 54 | 0.060×0.125×0.652 |
| `Interior_Seat_L_Bolster_Back_R` | Mesh | — | Interior_Alcantara_Charcoal | 54 | 0.060×0.125×0.652 |
| `Interior_Seat_L_Bolster_Cushion_L` | Mesh | — | Interior_Alcantara_Charcoal | 54 | 0.060×0.430×0.125 |
| `Interior_Seat_L_Bolster_Cushion_R` | Mesh | — | Interior_Alcantara_Charcoal | 54 | 0.060×0.430×0.125 |
| `Interior_Seat_L_Cushion` | Mesh | — | Interior_Alcantara_Charcoal | 98 | 0.420×0.480×0.105 |
| `Interior_Seat_L_Harness_Lap_L` | Mesh | — | Interior_Harness_Yellow | 26 | 0.043×0.300×0.008 |
| `Interior_Seat_L_Harness_Lap_R` | Mesh | — | Interior_Harness_Yellow | 26 | 0.043×0.300×0.008 |
| `Interior_Seat_L_Harness_Shoulder_L` | Mesh | — | Interior_Harness_Yellow | 26 | 0.043×0.008×0.689 |
| `Interior_Seat_L_Harness_Shoulder_R` | Mesh | — | Interior_Harness_Yellow | 26 | 0.043×0.008×0.689 |
| `Interior_Seat_L_Headrest` | Mesh | — | Interior_Alcantara_Charcoal | 98 | 0.255×0.092×0.135 |
| `Interior_Seat_L_Rail` | Mesh | — | Carbon_Matte | 54 | 0.440×0.500×0.045 |
| `Interior_Seat_R_Accent_Back` | Mesh | — | Interior_Accent_Red | 54 | 0.145×0.104×0.574 |
| `Interior_Seat_R_Accent_Cushion` | Mesh | — | Interior_Accent_Red | 54 | 0.145×0.420×0.111 |
| `Interior_Seat_R_Backrest` | Mesh | — | Interior_Alcantara_Charcoal | 98 | 0.420×0.100×0.742 |
| `Interior_Seat_R_Bolster_Back_L` | Mesh | — | Interior_Alcantara_Charcoal | 54 | 0.060×0.125×0.652 |
| `Interior_Seat_R_Bolster_Back_R` | Mesh | — | Interior_Alcantara_Charcoal | 54 | 0.060×0.125×0.652 |
| `Interior_Seat_R_Bolster_Cushion_L` | Mesh | — | Interior_Alcantara_Charcoal | 54 | 0.060×0.430×0.125 |
| `Interior_Seat_R_Bolster_Cushion_R` | Mesh | — | Interior_Alcantara_Charcoal | 54 | 0.060×0.430×0.125 |
| `Interior_Seat_R_Cushion` | Mesh | — | Interior_Alcantara_Charcoal | 98 | 0.420×0.480×0.105 |
| `Interior_Seat_R_Harness_Lap_L` | Mesh | — | Interior_Harness_Yellow | 26 | 0.043×0.300×0.008 |
| `Interior_Seat_R_Harness_Lap_R` | Mesh | — | Interior_Harness_Yellow | 26 | 0.043×0.300×0.008 |
| `Interior_Seat_R_Harness_Shoulder_L` | Mesh | — | Interior_Harness_Yellow | 26 | 0.043×0.008×0.689 |
| `Interior_Seat_R_Harness_Shoulder_R` | Mesh | — | Interior_Harness_Yellow | 26 | 0.043×0.008×0.689 |
| `Interior_Seat_R_Headrest` | Mesh | — | Interior_Alcantara_Charcoal | 98 | 0.255×0.092×0.135 |
| `Interior_Seat_R_Rail` | Mesh | — | Carbon_Matte | 54 | 0.440×0.500×0.045 |
| `Interior_SteeringWheel_Hub` | Mesh | — | Carbon_Matte | 162 | 0.100×0.100×0.036 |
| `Interior_SteeringWheel_Rim` | Mesh | — | Interior_Leather_Black | 784 | 0.368×0.368×0.037 |
| `Interior_SteeringWheel_Spoke_Bottom` | Mesh | — | Metal_Dark | 54 | 0.125×0.030×0.014 |
| `Interior_SteeringWheel_Spoke_L` | Mesh | — | Metal_Dark | 54 | 0.125×0.030×0.014 |
| `Interior_SteeringWheel_Spoke_R` | Mesh | — | Metal_Dark | 54 | 0.125×0.030×0.014 |
| `Interior_SteeringWheel_TopMarker` | Mesh | — | Interior_Harness_Yellow | 26 | 0.030×0.014×0.008 |
| `Interior_Steering_Column` | Mesh | — | Trim_Black_Plastic | 22 | 0.050×0.050×0.240 |
| `Interior_SwitchPanel` | Mesh | — | Carbon_Weave | 26 | 0.095×0.160×0.012 |
| `Interior_ToggleSwitch_1` | Mesh | — | Anodized_Red | 26 | 0.010×0.020×0.024 |
| `Interior_ToggleSwitch_2` | Mesh | — | Aluminum_Satin | 26 | 0.010×0.020×0.024 |
| `Interior_ToggleSwitch_3` | Mesh | — | Aluminum_Satin | 26 | 0.010×0.020×0.024 |
| `Interior_Transmission_Tunnel` | Mesh | — | Carbon_Matte | 54 | 0.240×1.350×0.140 |

### 09_Chassis_And_Undertray

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Chassis_SideRail_L` | Mesh | — | Carbon_Matte | 54 | 0.055×2.650×0.075 |
| `Chassis_SideRail_R` | Mesh | — | Carbon_Matte | 54 | 0.055×2.650×0.075 |
| `Chassis_Undertray` | Mesh | — | Carbon_Matte | 54 | 1.700×4.050×0.014 |
| `WheelWell_Back_FL` | Mesh | — | Intake_Dark | 44 | 0.000×0.736×0.518 |
| `WheelWell_Back_FR` | Mesh | — | Intake_Dark | 44 | 0.000×0.736×0.518 |
| `WheelWell_Back_RL` | Mesh | — | Intake_Dark | 44 | 0.000×0.764×0.537 |
| `WheelWell_Back_RR` | Mesh | — | Intake_Dark | 44 | 0.000×0.764×0.537 |
| `WheelWell_Liner_FL` | Mesh | — | Intake_Dark | 178 | 0.443×0.756×0.532 |
| `WheelWell_Liner_FR` | Mesh | — | Intake_Dark | 178 | 0.443×0.756×0.532 |
| `WheelWell_Liner_RL` | Mesh | — | Intake_Dark | 178 | 0.467×0.784×0.551 |
| `WheelWell_Liner_RR` | Mesh | — | Intake_Dark | 178 | 0.467×0.784×0.551 |

### 10_Exhaust

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Exhaust_Clamp_L` | Mesh | — | Chrome_Polished | 162 | 0.086×0.030×0.086 |
| `Exhaust_Clamp_R` | Mesh | — | Chrome_Polished | 162 | 0.086×0.030×0.086 |
| `Exhaust_Hanger_L` | Mesh | — | Metal_Dark | 14 | 0.014×0.014×0.106 |
| `Exhaust_Hanger_R` | Mesh | — | Metal_Dark | 14 | 0.014×0.014×0.106 |
| `Exhaust_Inner_L` | Mesh | — | Intake_Dark | 34 | 0.068×0.010×0.068 |
| `Exhaust_Inner_R` | Mesh | — | Intake_Dark | 34 | 0.068×0.010×0.068 |
| `Exhaust_Pipe_L` | Mesh | — | Aluminum_Satin | 26 | 0.062×0.900×0.062 |
| `Exhaust_Pipe_R` | Mesh | — | Aluminum_Satin | 26 | 0.062×0.900×0.062 |
| `Exhaust_Tip_L` | Mesh | — | Chrome_Polished | 384 | 0.094×0.163×0.094 |
| `Exhaust_Tip_R` | Mesh | — | Chrome_Polished | 384 | 0.094×0.163×0.094 |

### 11_Rear_Wing

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `RearWing_EndplateRib_L` | Mesh | — | Carbon_Matte | 26 | 0.307×0.022×0.012 |
| `RearWing_EndplateRib_R` | Mesh | — | Carbon_Matte | 26 | 0.307×0.022×0.012 |
| `RearWing_Endplate_L` | Mesh | — | Carbon_Weave | 98 | 0.401×0.144×0.016 |
| `RearWing_Endplate_R` | Mesh | — | Carbon_Weave | 98 | 0.401×0.144×0.016 |
| `RearWing_FootBolt_L_1` | Mesh | — | Aluminum_Satin | 80 | 0.023×0.021×0.012 |
| `RearWing_FootBolt_L_2` | Mesh | — | Aluminum_Satin | 80 | 0.023×0.021×0.012 |
| `RearWing_FootBolt_R_1` | Mesh | — | Aluminum_Satin | 80 | 0.023×0.021×0.012 |
| `RearWing_FootBolt_R_2` | Mesh | — | Aluminum_Satin | 80 | 0.023×0.021×0.012 |
| `RearWing_MainPlane` | Mesh | — | Carbon_Weave | 212 | 2.040×0.352×0.067 |
| `RearWing_StrutFoot_L` | Mesh | — | Carbon_Matte | 54 | 0.115×0.215×0.030 |
| `RearWing_StrutFoot_R` | Mesh | — | Carbon_Matte | 54 | 0.115×0.215×0.030 |
| `RearWing_StrutGusset_L` | Mesh | — | Carbon_Matte | 26 | 0.136×0.031×0.056 |
| `RearWing_StrutGusset_R` | Mesh | — | Carbon_Matte | 26 | 0.136×0.031×0.056 |
| `RearWing_Strut_L` | Mesh | — | Carbon_Weave | 64 | 0.364×0.255×0.040 |
| `RearWing_Strut_R` | Mesh | — | Carbon_Weave | 64 | 0.364×0.255×0.040 |

### 12_Front_Splitter_And_Intakes

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Front_Intake_Center_Frame` | Mesh | — | Carbon_Weave | 160 | 0.720×0.000×0.108 |
| `Front_Intake_Center_Mesh` | Mesh | — | Intake_Dark | 140 | 0.676×0.000×0.090 |
| `Front_Intake_Center_Slat_1` | Mesh | — | Intake_Slat | 80 | 0.632×0.013×0.018 |
| `Front_Intake_Center_Slat_2` | Mesh | — | Intake_Slat | 80 | 0.632×0.013×0.018 |
| `Front_Intake_Center_Slat_3` | Mesh | — | Intake_Slat | 80 | 0.632×0.013×0.018 |
| `Front_Intake_L_Frame` | Mesh | — | Carbon_Weave | 98 | 0.300×0.123×0.132 |
| `Front_Intake_L_Mesh` | Mesh | — | Intake_Dark | 84 | 0.264×0.103×0.100 |
| `Front_Intake_L_Slat_1` | Mesh | — | Intake_Slat | 56 | 0.236×0.104×0.015 |
| `Front_Intake_L_Slat_2` | Mesh | — | Intake_Slat | 56 | 0.236×0.096×0.015 |
| `Front_Intake_R_Frame` | Mesh | — | Carbon_Weave | 98 | 0.300×0.123×0.132 |
| `Front_Intake_R_Mesh` | Mesh | — | Intake_Dark | 84 | 0.264×0.103×0.100 |
| `Front_Intake_R_Slat_1` | Mesh | — | Intake_Slat | 56 | 0.236×0.105×0.015 |
| `Front_Intake_R_Slat_2` | Mesh | — | Intake_Slat | 56 | 0.236×0.097×0.015 |
| `Front_Splitter_Canard_L` | Mesh | — | Carbon_Matte | 26 | 0.257×0.037×0.012 |
| `Front_Splitter_Canard_R` | Mesh | — | Carbon_Matte | 26 | 0.257×0.037×0.012 |
| `Front_Splitter_Endplate_L` | Mesh | — | Carbon_Weave | 64 | 0.389×0.146×0.014 |
| `Front_Splitter_Endplate_R` | Mesh | — | Carbon_Weave | 64 | 0.389×0.146×0.014 |
| `Front_Splitter_Plate` | Mesh | — | Carbon_Weave | 129 | 2.012×0.533×0.024 |
| `Front_Splitter_Stay_L` | Mesh | — | Aluminum_Satin | 82 | 0.016×0.016×0.131 |
| `Front_Splitter_Stay_R` | Mesh | — | Aluminum_Satin | 82 | 0.016×0.016×0.131 |
| `Front_Splitter_Vane_L` | Mesh | — | Carbon_Matte | 54 | 0.340×0.028×0.060 |
| `Front_Splitter_Vane_R` | Mesh | — | Carbon_Matte | 54 | 0.340×0.028×0.060 |

### 13_Rear_Diffuser

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Rear_Diffuser_Fin_1` | Mesh | — | Carbon_Matte | 32 | 0.415×0.269×0.015 |
| `Rear_Diffuser_Fin_2` | Mesh | — | Carbon_Matte | 32 | 0.415×0.269×0.015 |
| `Rear_Diffuser_Fin_3` | Mesh | — | Carbon_Matte | 32 | 0.415×0.269×0.015 |
| `Rear_Diffuser_Fin_4` | Mesh | — | Carbon_Matte | 32 | 0.415×0.269×0.015 |
| `Rear_Diffuser_Fin_5` | Mesh | — | Carbon_Matte | 32 | 0.415×0.269×0.015 |
| `Rear_Diffuser_Fin_6` | Mesh | — | Carbon_Matte | 32 | 0.415×0.269×0.015 |
| `Rear_Diffuser_Fin_7` | Mesh | — | Carbon_Matte | 32 | 0.415×0.269×0.015 |
| `Rear_Diffuser_Ramp` | Mesh | — | Carbon_Weave | 54 | 0.498×0.217×1.720 |
| `Rear_RainLight_Housing` | Mesh | — | Trim_Black_Plastic | 40 | 0.120×0.000×0.044 |
| `Rear_RainLight_Lens` | Mesh | — | TailLight_Red | 40 | 0.090×0.000×0.024 |
| `Rear_TieDown_L` | Mesh | — | Aluminum_Satin | 16 | 0.020×0.019×0.097 |
| `Rear_TieDown_R` | Mesh | — | Aluminum_Satin | 16 | 0.020×0.019×0.097 |
| `Rear_Valance` | Mesh | — | Carbon_Weave | 208 | 1.690×0.043×0.164 |

## Studio (not part of the car, collection `STUDIO`)

`CAM_01_Front34`, `CAM_02_Rear34`, `CAM_03_SideOrtho`, `CAM_04_TopOrtho`, `STUDIO_Cyclorama`, `STUDIO_Softbox_Fill`, `STUDIO_Softbox_Key`, `STUDIO_Softbox_Rim`, `STUDIO_Strip_Left`, `STUDIO_Strip_Right`, `STUDIO_Strip_Roof`.

Cameras: `CAM_01_Front34` (85 mm, 3/4 front-left), `CAM_02_Rear34` (85 mm, 3/4 rear-right), `CAM_03_SideOrtho`, `CAM_04_TopOrtho`. Renderer: Cycles, AgX Medium High Contrast, 96 samples + OIDN denoise.
