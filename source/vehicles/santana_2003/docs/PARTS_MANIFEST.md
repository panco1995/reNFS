# Volkswagen Santana 2003 (普桑, logo-free) — Parts Manifest

Built from scratch in Blender from procedural meshes and procedural PBR materials. Public published Santana 2003 dimensions (4.546 × 1.710 × 1.427 m, wheelbase 2.548 m, tracks 1.414 / 1.422 m, 195/60 R14 tyres on 6J×14 steel wheels) were used for proportion calibration only; no OBJ/MTL/texture from any reference directory is present in the scene. **No brand logo, crest, badge or lettering is modelled anywhere** (blank bonnet, plain grille slats, blank wheel covers, plain boot lid, no plate text).

## Overall check

- Overall bounding box (model only, including door mirrors, black bumper bands, bumper intake/valance and roof aerial): **2.014 m (W) × 4.581 m (L) × 1.792 m (H)** (published Santana 2003 1.710 × 4.546 × 1.427 m; painted body shell is 1.710 × 4.400 m and the roof peaks at 1.427 m before the aerial)
- X range: -1.0070 … 1.0070 m; Y range: -2.2940 … 2.2865 m (front = −Y); Z range: 0.0000 … 1.7919 m (tyres on Z = 0)
- Wheelbase: 2.548 m (front axle Y = −1.393 m, rear axle Y = +1.155 m); tyre R = 0.295 m front and rear; 195 mm wide all round (195/60 R14); wheel centres X = ±0.7070 m (front, track 1.414 m) and ±0.7110 m (rear, track 1.422 m); steel wheel rim R = 0.178 m (14 in), 5-spoke silver wheel covers.
- Object totals in `Santana_2003`: **263 parts** (22 CURVE, 4 EMPTY, 241 MESH), **163,974 triangles** after modifiers.

## Collections

| Collection | Objects (incl. empties) | Mesh | Curve | Font | Empty | Triangles |
|---|---:|---:|---:|---:|---:|---:|
| 01_Body_Shell | 2 | 2 | 0 | 0 | 0 | 45,118 |
| 02_Glazing | 6 | 6 | 0 | 0 | 0 | 5,984 |
| 03_Trim_And_Seals | 34 | 12 | 22 | 0 | 0 | 1,184 |
| 04_Exterior_Trim | 10 | 10 | 0 | 0 | 0 | 1,216 |
| 05_Lighting | 26 | 26 | 0 | 0 | 0 | 6,944 |
| 06_Mirrors | 10 | 10 | 0 | 0 | 0 | 1,032 |
| 07_Wheels | 60 | 56 | 0 | 0 | 4 | 65,648 |
| 08_Interior | 92 | 92 | 0 | 0 | 0 | 31,648 |
| 09_Chassis_And_Undertray | 11 | 11 | 0 | 0 | 0 | 1,924 |
| 10_Rear_Bumper_And_Diffuser | 6 | 6 | 0 | 0 | 0 | 1,008 |
| 11_Front_Bumper_And_Lip | 10 | 10 | 0 | 0 | 0 | 2,268 |
| **Total** | **267** | **241** | **22** | **0** | **4** | **163,974** |

### Wheel assemblies (independent, parented to `Wheel_xx_Root` empties)

Each of the four wheel collections contains 14 mesh parts: `Tire`, two `SidewallBead` rings (I/O), `RimBarrel` (steel), `RimBarrel_Back`, `RimLip` (steel), `Spokes` (plain 5-spoke silver wheel cover), `Hub`, `CenterCap` (blank, no crest), `LugBolts` (5), `BrakeDisc`, `BrakeDisc_Drilled`, `BrakeHat`, `BrakeCaliper` (grey).

## Objects by collection

### 01_Body_Shell

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Body_Shell` | Mesh | — | Paint_MagicBlack_Metallic | 10492 | 1.710×4.400×0.775 |
| `Canopy_RoofAndPillars` | Mesh | — | Paint_MagicBlack_Metallic | 11528 | 1.626×2.400×0.527 |

### 02_Glazing

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `RearWindow_Glass` | Mesh | — | Glass_Tinted_Auto | 720 | 1.244×0.397×0.336 |
| `SideWindow_Front_L_Glass` | Mesh | — | Glass_Tinted_Auto | 364 | 0.184×0.666×0.431 |
| `SideWindow_Front_R_Glass` | Mesh | — | Glass_Tinted_Auto | 364 | 0.184×0.666×0.431 |
| `SideWindow_Rear_L_Glass` | Mesh | — | Glass_Tinted_Auto | 364 | 0.190×1.397×0.423 |
| `SideWindow_Rear_R_Glass` | Mesh | — | Glass_Tinted_Auto | 364 | 0.190×1.397×0.423 |
| `Windshield_Glass` | Mesh | — | Glass_Windscreen | 816 | 1.374×0.466×0.369 |

### 03_Trim_And_Seals

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `DoorHandle_L_Front` | Mesh | — | Trim_Black_Plastic | 56 | 0.001×0.170×0.044 |
| `DoorHandle_L_Rear` | Mesh | — | Trim_Black_Plastic | 56 | 0.001×0.170×0.044 |
| `DoorHandle_R_Front` | Mesh | — | Trim_Black_Plastic | 56 | 0.001×0.170×0.044 |
| `DoorHandle_R_Rear` | Mesh | — | Trim_Black_Plastic | 56 | 0.001×0.170×0.044 |
| `DoorSeam_L_Bottom` | Curve | — | Door_Seam | — | — |
| `DoorSeam_L_Front` | Curve | — | Door_Seam | — | — |
| `DoorSeam_L_Mid` | Curve | — | Door_Seam | — | — |
| `DoorSeam_L_Rear` | Curve | — | Door_Seam | — | — |
| `DoorSeam_R_Bottom` | Curve | — | Door_Seam | — | — |
| `DoorSeam_R_Front` | Curve | — | Door_Seam | — | — |
| `DoorSeam_R_Mid` | Curve | — | Door_Seam | — | — |
| `DoorSeam_R_Rear` | Curve | — | Door_Seam | — | — |
| `Hood_Seam` | Curve | — | Door_Seam | — | — |
| `Plate_Front` | Mesh | — | Plate_Base | 54 | 0.440×0.010×0.140 |
| `Plate_Rear` | Mesh | — | Plate_Base | 54 | 0.440×0.010×0.140 |
| `RearWindow_Trim` | Curve | — | Rubber_Trim | — | — |
| `RoofDripRail_L` | Curve | — | Trim_Black_Plastic | — | — |
| `RoofDripRail_R` | Curve | — | Trim_Black_Plastic | — | — |
| `SideGlass_BPillar_L_Trim` | Mesh | — | Trim_Black_Plastic | 56 | 0.174×0.127×0.376 |
| `SideGlass_BPillar_R_Trim` | Mesh | — | Trim_Black_Plastic | 56 | 0.174×0.127×0.376 |
| `SideIndicator_L` | Mesh | — | Indicator_Clear | 48 | 0.000×0.100×0.034 |
| `SideIndicator_R` | Mesh | — | Indicator_Clear | 48 | 0.000×0.100×0.034 |
| `SideWindow_Front_L_Trim` | Curve | — | Rubber_Trim | — | — |
| `SideWindow_Front_R_Trim` | Curve | — | Rubber_Trim | — | — |
| `SideWindow_Rear_L_Trim` | Curve | — | Rubber_Trim | — | — |
| `SideWindow_Rear_R_Trim` | Curve | — | Rubber_Trim | — | — |
| `Trunk_Seam` | Curve | — | Door_Seam | — | — |
| `Windshield_Trim` | Curve | — | Rubber_Trim | — | — |
| `Wiper_L_Arm` | Curve | — | Trim_Black_Plastic | — | — |
| `Wiper_L_Blade` | Curve | — | Trim_Black_Plastic | — | — |
| `Wiper_L_Pivot` | Mesh | — | Trim_Black_Plastic | 16 | 0.020×0.019×0.020 |
| `Wiper_R_Arm` | Curve | — | Trim_Black_Plastic | — | — |
| `Wiper_R_Blade` | Curve | — | Trim_Black_Plastic | — | — |
| `Wiper_R_Pivot` | Mesh | — | Trim_Black_Plastic | 16 | 0.020×0.019×0.020 |

### 04_Exterior_Trim

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Antenna_Base` | Mesh | — | Trim_Black_Plastic | 18 | 0.028×0.028×0.034 |
| `Antenna_Mast` | Mesh | — | Trim_Black_Plastic | 12 | 0.007×0.007×0.368 |
| `Cowl_Vent_Grille` | Mesh | — | Trim_Black_Plastic | 96 | 1.040×0.026×0.033 |
| `Cowl_Vent_Grille_Inner` | Mesh | — | Intake_Dark | 96 | 1.000×0.012×0.031 |
| `SideRubStrip_L_Door` | Mesh | — | Trim_Black_Plastic | 104 | 0.001×1.720×0.052 |
| `SideRubStrip_L_Front` | Mesh | — | Trim_Black_Plastic | 40 | 0.005×0.200×0.052 |
| `SideRubStrip_L_Rear` | Mesh | — | Trim_Black_Plastic | 40 | 0.011×0.320×0.052 |
| `SideRubStrip_R_Door` | Mesh | — | Trim_Black_Plastic | 104 | 0.001×1.720×0.052 |
| `SideRubStrip_R_Front` | Mesh | — | Trim_Black_Plastic | 40 | 0.005×0.200×0.052 |
| `SideRubStrip_R_Rear` | Mesh | — | Trim_Black_Plastic | 40 | 0.011×0.320×0.052 |

### 05_Lighting

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Headlight_L_Bulb_High` | Mesh | — | Headlight_Bulb_White | 96 | 0.036×0.000×0.036 |
| `Headlight_L_Bulb_Low` | Mesh | — | Headlight_Bulb_White | 96 | 0.040×0.000×0.040 |
| `Headlight_L_Housing` | Mesh | — | Headlight_Housing_Dark | 160 | 0.364×0.000×0.132 |
| `Headlight_L_Lens` | Mesh | — | Headlight_ClearLens | 264 | 0.352×0.005×0.122 |
| `Headlight_L_Reflector_High` | Mesh | — | Headlight_Reflector_Chrome | 160 | 0.076×0.000×0.076 |
| `Headlight_L_Reflector_Low` | Mesh | — | Headlight_Reflector_Chrome | 160 | 0.084×0.000×0.084 |
| `Headlight_R_Bulb_High` | Mesh | — | Headlight_Bulb_White | 96 | 0.036×0.000×0.036 |
| `Headlight_R_Bulb_Low` | Mesh | — | Headlight_Bulb_White | 96 | 0.040×0.000×0.040 |
| `Headlight_R_Housing` | Mesh | — | Headlight_Housing_Dark | 160 | 0.364×0.000×0.132 |
| `Headlight_R_Lens` | Mesh | — | Headlight_ClearLens | 264 | 0.352×0.005×0.122 |
| `Headlight_R_Reflector_High` | Mesh | — | Headlight_Reflector_Chrome | 160 | 0.076×0.000×0.076 |
| `Headlight_R_Reflector_Low` | Mesh | — | Headlight_Reflector_Chrome | 160 | 0.084×0.000×0.084 |
| `Indicator_Front_L` | Mesh | — | Indicator_Clear | 80 | 0.052×0.000×0.108 |
| `Indicator_Front_R` | Mesh | — | Indicator_Clear | 80 | 0.052×0.000×0.108 |
| `TailLight_L_Frame` | Mesh | — | Trim_Black_Plastic | 160 | 0.380×0.000×0.172 |
| `TailLight_L_Indicator` | Mesh | — | TailLight_Amber | 80 | 0.076×0.000×0.128 |
| `TailLight_L_Lens` | Mesh | — | TailLight_Red | 160 | 0.356×0.000×0.148 |
| `TailLight_L_Reverse` | Mesh | — | TailLight_Clear | 96 | 0.100×0.000×0.128 |
| `TailLight_L_WrapFrame` | Mesh | — | Trim_Black_Plastic | 112 | 0.048×0.112×0.156 |
| `TailLight_L_WrapLens` | Mesh | — | TailLight_Red | 112 | 0.038×0.092×0.136 |
| `TailLight_R_Frame` | Mesh | — | Trim_Black_Plastic | 160 | 0.380×0.000×0.172 |
| `TailLight_R_Indicator` | Mesh | — | TailLight_Amber | 80 | 0.076×0.000×0.128 |
| `TailLight_R_Lens` | Mesh | — | TailLight_Red | 160 | 0.356×0.000×0.148 |
| `TailLight_R_Reverse` | Mesh | — | TailLight_Clear | 96 | 0.100×0.000×0.128 |
| `TailLight_R_WrapFrame` | Mesh | — | Trim_Black_Plastic | 112 | 0.048×0.112×0.156 |
| `TailLight_R_WrapLens` | Mesh | — | TailLight_Red | 112 | 0.038×0.092×0.136 |

### 06_Mirrors

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Mirror_L_Base` | Mesh | — | Trim_Black_Plastic | 54 | 0.050×0.095×0.042 |
| `Mirror_L_Bezel` | Mesh | — | Trim_Black_Plastic | 54 | 0.066×0.012×0.092 |
| `Mirror_L_Glass` | Mesh | — | Mirror_Glass | 26 | 0.054×0.005×0.076 |
| `Mirror_L_Housing` | Mesh | — | Trim_Black_Plastic | 98 | 0.078×0.128×0.108 |
| `Mirror_L_Stalk` | Mesh | — | Trim_Black_Plastic | 20 | 0.032×0.032×0.090 |
| `Mirror_R_Base` | Mesh | — | Trim_Black_Plastic | 54 | 0.050×0.095×0.042 |
| `Mirror_R_Bezel` | Mesh | — | Trim_Black_Plastic | 54 | 0.066×0.012×0.092 |
| `Mirror_R_Glass` | Mesh | — | Mirror_Glass | 26 | 0.054×0.005×0.076 |
| `Mirror_R_Housing` | Mesh | — | Trim_Black_Plastic | 98 | 0.078×0.128×0.108 |
| `Mirror_R_Stalk` | Mesh | — | Trim_Black_Plastic | 20 | 0.032×0.032×0.090 |

### 07_Wheels

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Wheel_FL_Root` | EMPTY | — | — | — | — |
| `Wheel_FR_Root` | EMPTY | — | — | — | — |
| `Wheel_RL_Root` | EMPTY | — | — | — | — |
| `Wheel_RR_Root` | EMPTY | — | — | — | — |
| `Wheel_FL / Wheel_FL_BrakeCaliper` | Mesh | Wheel_FL_Root | Brake_Caliper_Grey | 150 | 0.021×0.086×0.082 |
| `Wheel_FL / Wheel_FL_BrakeDisc` | Mesh | Wheel_FL_Root | Brake_Disc_Steel | 256 | 0.016×0.280×0.280 |
| `Wheel_FL / Wheel_FL_BrakeDisc_Drilled` | Mesh | Wheel_FL_Root | Intake_Dark | 520 | 0.002×0.263×0.263 |
| `Wheel_FL / Wheel_FL_BrakeHat` | Mesh | Wheel_FL_Root | Brake_Hat | 264 | 0.035×0.120×0.120 |
| `Wheel_FL / Wheel_FL_CenterCap` | Mesh | Wheel_FL_Root | Rim_Silver_Bright | 176 | 0.005×0.068×0.068 |
| `Wheel_FL / Wheel_FL_Hub` | Mesh | Wheel_FL_Root | Rim_Silver | 392 | 0.043×0.136×0.136 |
| `Wheel_FL / Wheel_FL_LugBolts` | Mesh | Wheel_FL_Root | Chrome_Polished | 70 | 0.012×0.105×0.101 |
| `Wheel_FL / Wheel_FL_RimBarrel` | Mesh | Wheel_FL_Root | Rim_Steel_Painted | 640 | 0.173×0.382×0.382 |
| `Wheel_FL / Wheel_FL_RimBarrel_Back` | Mesh | Wheel_FL_Root | Rim_Barrel_Dark | 224 | 0.103×0.312×0.312 |
| `Wheel_FL / Wheel_FL_RimLip` | Mesh | Wheel_FL_Root | Rim_Steel_Painted | 960 | 0.010×0.372×0.372 |
| `Wheel_FL / Wheel_FL_SidewallBead_I` | Mesh | Wheel_FL_Root | Tire_Rubber | 800 | 0.004×0.448×0.448 |
| `Wheel_FL / Wheel_FL_SidewallBead_O` | Mesh | Wheel_FL_Root | Tire_Rubber | 800 | 0.004×0.448×0.448 |
| `Wheel_FL / Wheel_FL_Spokes` | Mesh | Wheel_FL_Root | Rim_Silver | 510 | 0.052×0.345×0.343 |
| `Wheel_FL / Wheel_FL_Tire` | Mesh | Wheel_FL_Root | Tire_Rubber | 2240 | 0.195×0.590×0.590 |
| `Wheel_FR / Wheel_FR_BrakeCaliper` | Mesh | Wheel_FR_Root | Brake_Caliper_Grey | 150 | 0.021×0.086×0.082 |
| `Wheel_FR / Wheel_FR_BrakeDisc` | Mesh | Wheel_FR_Root | Brake_Disc_Steel | 256 | 0.016×0.280×0.280 |
| `Wheel_FR / Wheel_FR_BrakeDisc_Drilled` | Mesh | Wheel_FR_Root | Intake_Dark | 520 | 0.002×0.263×0.263 |
| `Wheel_FR / Wheel_FR_BrakeHat` | Mesh | Wheel_FR_Root | Brake_Hat | 264 | 0.035×0.120×0.120 |
| `Wheel_FR / Wheel_FR_CenterCap` | Mesh | Wheel_FR_Root | Rim_Silver_Bright | 176 | 0.005×0.068×0.068 |
| `Wheel_FR / Wheel_FR_Hub` | Mesh | Wheel_FR_Root | Rim_Silver | 392 | 0.043×0.136×0.136 |
| `Wheel_FR / Wheel_FR_LugBolts` | Mesh | Wheel_FR_Root | Chrome_Polished | 70 | 0.012×0.105×0.101 |
| `Wheel_FR / Wheel_FR_RimBarrel` | Mesh | Wheel_FR_Root | Rim_Steel_Painted | 640 | 0.173×0.382×0.382 |
| `Wheel_FR / Wheel_FR_RimBarrel_Back` | Mesh | Wheel_FR_Root | Rim_Barrel_Dark | 224 | 0.103×0.312×0.312 |
| `Wheel_FR / Wheel_FR_RimLip` | Mesh | Wheel_FR_Root | Rim_Steel_Painted | 960 | 0.010×0.372×0.372 |
| `Wheel_FR / Wheel_FR_SidewallBead_I` | Mesh | Wheel_FR_Root | Tire_Rubber | 800 | 0.004×0.448×0.448 |
| `Wheel_FR / Wheel_FR_SidewallBead_O` | Mesh | Wheel_FR_Root | Tire_Rubber | 800 | 0.004×0.448×0.448 |
| `Wheel_FR / Wheel_FR_Spokes` | Mesh | Wheel_FR_Root | Rim_Silver | 510 | 0.052×0.345×0.343 |
| `Wheel_FR / Wheel_FR_Tire` | Mesh | Wheel_FR_Root | Tire_Rubber | 2240 | 0.195×0.590×0.590 |
| `Wheel_RL / Wheel_RL_BrakeCaliper` | Mesh | Wheel_RL_Root | Brake_Caliper_Grey | 150 | 0.021×0.086×0.082 |
| `Wheel_RL / Wheel_RL_BrakeDisc` | Mesh | Wheel_RL_Root | Brake_Disc_Steel | 256 | 0.016×0.256×0.256 |
| `Wheel_RL / Wheel_RL_BrakeDisc_Drilled` | Mesh | Wheel_RL_Root | Intake_Dark | 520 | 0.002×0.239×0.239 |
| `Wheel_RL / Wheel_RL_BrakeHat` | Mesh | Wheel_RL_Root | Brake_Hat | 264 | 0.035×0.120×0.120 |
| `Wheel_RL / Wheel_RL_CenterCap` | Mesh | Wheel_RL_Root | Rim_Silver_Bright | 176 | 0.005×0.068×0.068 |
| `Wheel_RL / Wheel_RL_Hub` | Mesh | Wheel_RL_Root | Rim_Silver | 392 | 0.043×0.136×0.136 |
| `Wheel_RL / Wheel_RL_LugBolts` | Mesh | Wheel_RL_Root | Chrome_Polished | 70 | 0.012×0.105×0.101 |
| `Wheel_RL / Wheel_RL_RimBarrel` | Mesh | Wheel_RL_Root | Rim_Steel_Painted | 640 | 0.173×0.382×0.382 |
| `Wheel_RL / Wheel_RL_RimBarrel_Back` | Mesh | Wheel_RL_Root | Rim_Barrel_Dark | 224 | 0.103×0.312×0.312 |
| `Wheel_RL / Wheel_RL_RimLip` | Mesh | Wheel_RL_Root | Rim_Steel_Painted | 960 | 0.010×0.372×0.372 |
| `Wheel_RL / Wheel_RL_SidewallBead_I` | Mesh | Wheel_RL_Root | Tire_Rubber | 800 | 0.004×0.448×0.448 |
| `Wheel_RL / Wheel_RL_SidewallBead_O` | Mesh | Wheel_RL_Root | Tire_Rubber | 800 | 0.004×0.448×0.448 |
| `Wheel_RL / Wheel_RL_Spokes` | Mesh | Wheel_RL_Root | Rim_Silver | 510 | 0.052×0.345×0.343 |
| `Wheel_RL / Wheel_RL_Tire` | Mesh | Wheel_RL_Root | Tire_Rubber | 2240 | 0.195×0.590×0.590 |
| `Wheel_RR / Wheel_RR_BrakeCaliper` | Mesh | Wheel_RR_Root | Brake_Caliper_Grey | 150 | 0.021×0.086×0.082 |
| `Wheel_RR / Wheel_RR_BrakeDisc` | Mesh | Wheel_RR_Root | Brake_Disc_Steel | 256 | 0.016×0.256×0.256 |
| `Wheel_RR / Wheel_RR_BrakeDisc_Drilled` | Mesh | Wheel_RR_Root | Intake_Dark | 520 | 0.002×0.239×0.239 |
| `Wheel_RR / Wheel_RR_BrakeHat` | Mesh | Wheel_RR_Root | Brake_Hat | 264 | 0.035×0.120×0.120 |
| `Wheel_RR / Wheel_RR_CenterCap` | Mesh | Wheel_RR_Root | Rim_Silver_Bright | 176 | 0.005×0.068×0.068 |
| `Wheel_RR / Wheel_RR_Hub` | Mesh | Wheel_RR_Root | Rim_Silver | 392 | 0.043×0.136×0.136 |
| `Wheel_RR / Wheel_RR_LugBolts` | Mesh | Wheel_RR_Root | Chrome_Polished | 70 | 0.012×0.105×0.101 |
| `Wheel_RR / Wheel_RR_RimBarrel` | Mesh | Wheel_RR_Root | Rim_Steel_Painted | 640 | 0.173×0.382×0.382 |
| `Wheel_RR / Wheel_RR_RimBarrel_Back` | Mesh | Wheel_RR_Root | Rim_Barrel_Dark | 224 | 0.103×0.312×0.312 |
| `Wheel_RR / Wheel_RR_RimLip` | Mesh | Wheel_RR_Root | Rim_Steel_Painted | 960 | 0.010×0.372×0.372 |
| `Wheel_RR / Wheel_RR_SidewallBead_I` | Mesh | Wheel_RR_Root | Tire_Rubber | 800 | 0.004×0.448×0.448 |
| `Wheel_RR / Wheel_RR_SidewallBead_O` | Mesh | Wheel_RR_Root | Tire_Rubber | 800 | 0.004×0.448×0.448 |
| `Wheel_RR / Wheel_RR_Spokes` | Mesh | Wheel_RR_Root | Rim_Silver | 510 | 0.052×0.345×0.343 |
| `Wheel_RR / Wheel_RR_Tire` | Mesh | Wheel_RR_Root | Tire_Rubber | 2240 | 0.195×0.590×0.590 |

### 08_Interior

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Canopy_Headliner` | Mesh | — | Interior_Fabric_Grey | 9670 | 1.598×2.400×0.527 |
| `Interior_CenterConsole` | Mesh | — | Interior_Plastic_Dark | 54 | 0.200×1.120×0.220 |
| `Interior_CenterVent_L` | Mesh | — | Trim_Black_Plastic | 26 | 0.105×0.018×0.050 |
| `Interior_CenterVent_R` | Mesh | — | Trim_Black_Plastic | 26 | 0.105×0.018×0.050 |
| `Interior_Cluster_Bezel` | Mesh | — | Interior_Trim_Silver | 54 | 0.380×0.020×0.140 |
| `Interior_Cluster_Hood` | Mesh | — | Interior_Vinyl_Dark | 54 | 0.420×0.170×0.035 |
| `Interior_Cluster_Surround` | Mesh | — | Interior_GaugeFace | 54 | 0.340×0.012×0.108 |
| `Interior_Column_Stalk_L` | Mesh | — | Trim_Black_Plastic | 26 | 0.016×0.130×0.016 |
| `Interior_Column_Stalk_R` | Mesh | — | Trim_Black_Plastic | 26 | 0.016×0.130×0.016 |
| `Interior_Dash_CenterStack` | Mesh | — | Interior_Plastic_Dark | 54 | 0.340×0.020×0.230 |
| `Interior_Dash_Lower` | Mesh | — | Interior_Plastic_Dark | 54 | 1.380×0.070×0.230 |
| `Interior_Dashboard` | Mesh | — | Interior_Vinyl_Dark | 98 | 1.420×0.160×0.160 |
| `Interior_DoorArmrest_L` | Mesh | — | Interior_Vinyl_Dark | 54 | 0.062×0.560×0.050 |
| `Interior_DoorArmrest_R` | Mesh | — | Interior_Vinyl_Dark | 54 | 0.062×0.560×0.050 |
| `Interior_DoorCard_L` | Mesh | — | Interior_Plastic_Dark | 54 | 0.026×1.560×0.440 |
| `Interior_DoorCard_R` | Mesh | — | Interior_Plastic_Dark | 54 | 0.026×1.560×0.440 |
| `Interior_DoorCard_Upper_L` | Mesh | — | Interior_Fabric_Grey | 54 | 0.028×1.560×0.150 |
| `Interior_DoorCard_Upper_R` | Mesh | — | Interior_Fabric_Grey | 54 | 0.028×1.560×0.150 |
| `Interior_Firewall_Panel` | Mesh | — | Interior_Plastic_Dark | 26 | 1.400×0.024×0.340 |
| `Interior_Floor_Carpet` | Mesh | — | Interior_Carpet | 26 | 1.360×2.060×0.030 |
| `Interior_Gauge_Small_1` | Mesh | — | Interior_GaugeNeedle | 26 | 0.012×0.008×0.012 |
| `Interior_Gauge_Small_2` | Mesh | — | Interior_GaugeNeedle | 26 | 0.012×0.008×0.012 |
| `Interior_Gauge_Small_3` | Mesh | — | Interior_GaugeNeedle | 26 | 0.012×0.008×0.012 |
| `Interior_Gauge_Speedo_Face` | Mesh | — | Interior_GaugeFace | 38 | 0.092×0.008×0.092 |
| `Interior_Gauge_Speedo_Hub` | Mesh | — | Interior_Trim_Silver | 18 | 0.020×0.010×0.020 |
| `Interior_Gauge_Speedo_Needle` | Mesh | — | Interior_GaugeNeedle | 6 | 0.006×0.006×0.040 |
| `Interior_Gauge_Speedo_Ring` | Mesh | — | Interior_Trim_Silver | 400 | 0.106×0.106×0.011 |
| `Interior_Gauge_Tacho_Face` | Mesh | — | Interior_GaugeFace | 38 | 0.080×0.008×0.080 |
| `Interior_Gauge_Tacho_Hub` | Mesh | — | Interior_Trim_Silver | 18 | 0.020×0.010×0.020 |
| `Interior_Gauge_Tacho_Needle` | Mesh | — | Interior_GaugeNeedle | 6 | 0.006×0.006×0.034 |
| `Interior_Gauge_Tacho_Ring` | Mesh | — | Interior_Trim_Silver | 400 | 0.094×0.094×0.011 |
| `Interior_GearLever_Boot` | Mesh | — | Interior_Vinyl_Dark | 26 | 0.080×0.080×0.070 |
| `Interior_GearLever_Knob` | Mesh | — | Interior_Vinyl_Dark | 336 | 0.050×0.050×0.064 |
| `Interior_GearLever_Shaft` | Mesh | — | Interior_Trim_Silver | 18 | 0.020×0.020×0.150 |
| `Interior_Glovebox_Lid` | Mesh | — | Interior_Plastic_Dark | 54 | 0.360×0.016×0.115 |
| `Interior_HVAC_Knob_1` | Mesh | — | Interior_Plastic_Dark | 22 | 0.038×0.016×0.038 |
| `Interior_HVAC_Knob_1_Mark` | Mesh | — | Interior_Trim_Silver | 26 | 0.004×0.004×0.014 |
| `Interior_HVAC_Knob_2` | Mesh | — | Interior_Plastic_Dark | 22 | 0.038×0.016×0.038 |
| `Interior_HVAC_Knob_2_Mark` | Mesh | — | Interior_Trim_Silver | 26 | 0.004×0.004×0.014 |
| `Interior_HVAC_Knob_3` | Mesh | — | Interior_Plastic_Dark | 22 | 0.038×0.016×0.038 |
| `Interior_HVAC_Knob_3_Mark` | Mesh | — | Interior_Trim_Silver | 26 | 0.004×0.004×0.014 |
| `Interior_Handbrake_Boot` | Mesh | — | Interior_Vinyl_Dark | 54 | 0.055×0.160×0.040 |
| `Interior_Handbrake_Grip` | Mesh | — | Interior_Vinyl_Dark | 54 | 0.032×0.095×0.032 |
| `Interior_Handbrake_Lever` | Mesh | — | Interior_Plastic_Dark | 26 | 0.022×0.175×0.022 |
| `Interior_Mirror_Stem` | Mesh | — | Interior_Plastic_Dark | 14 | 0.016×0.016×0.070 |
| `Interior_Radio_Display` | Mesh | — | Interior_GaugeFace | 26 | 0.120×0.006×0.026 |
| `Interior_Radio_Head` | Mesh | — | Trim_Black_Plastic | 54 | 0.210×0.016×0.064 |
| `Interior_Radio_Knob_L` | Mesh | — | Interior_Trim_Silver | 18 | 0.024×0.016×0.024 |
| `Interior_Radio_Knob_R` | Mesh | — | Interior_Trim_Silver | 18 | 0.024×0.016×0.024 |
| `Interior_RearSeat_Backrest` | Mesh | — | Interior_Vinyl_Dark | 98 | 1.280×0.115×0.560 |
| `Interior_RearSeat_Cushion` | Mesh | — | Interior_Vinyl_Dark | 98 | 1.280×0.500×0.140 |
| `Interior_RearSeat_Headrest_C` | Mesh | — | Interior_Vinyl_Dark | 98 | 0.240×0.105×0.140 |
| `Interior_RearSeat_Headrest_L` | Mesh | — | Interior_Vinyl_Dark | 98 | 0.240×0.105×0.140 |
| `Interior_RearSeat_Headrest_R` | Mesh | — | Interior_Vinyl_Dark | 98 | 0.240×0.105×0.140 |
| `Interior_RearSeat_Insert` | Mesh | — | Interior_Fabric_Grey | 54 | 1.040×0.420×0.146 |
| `Interior_RearSeat_Insert_Back` | Mesh | — | Interior_Fabric_Grey | 54 | 1.040×0.120×0.420 |
| `Interior_RearView_Mirror` | Mesh | — | Interior_Plastic_Dark | 54 | 0.200×0.022×0.050 |
| `Interior_RearView_Mirror_Glass` | Mesh | — | Mirror_Glass | 26 | 0.180×0.004×0.040 |
| `Interior_Rear_ParcelShelf` | Mesh | — | Interior_Plastic_Dark | 26 | 1.260×0.130×0.022 |
| `Interior_Seat_L_Backrest` | Mesh | — | Interior_Vinyl_Dark | 98 | 0.460×0.115×0.738 |
| `Interior_Seat_L_Bolster_Back_L` | Mesh | — | Interior_Vinyl_Dark | 54 | 0.075×0.140×0.639 |
| `Interior_Seat_L_Bolster_Back_R` | Mesh | — | Interior_Vinyl_Dark | 54 | 0.075×0.140×0.639 |
| `Interior_Seat_L_Bolster_Cushion_L` | Mesh | — | Interior_Vinyl_Dark | 54 | 0.075×0.460×0.170 |
| `Interior_Seat_L_Bolster_Cushion_R` | Mesh | — | Interior_Vinyl_Dark | 54 | 0.075×0.460×0.170 |
| `Interior_Seat_L_Cushion` | Mesh | — | Interior_Vinyl_Dark | 98 | 0.460×0.500×0.145 |
| `Interior_Seat_L_Headrest` | Mesh | — | Interior_Vinyl_Dark | 98 | 0.250×0.110×0.150 |
| `Interior_Seat_L_Insert_Back` | Mesh | — | Interior_Fabric_Grey | 54 | 0.220×0.120×0.541 |
| `Interior_Seat_L_Insert_Cushion` | Mesh | — | Interior_Fabric_Grey | 54 | 0.220×0.420×0.150 |
| `Interior_Seat_L_Rail` | Mesh | — | Interior_Plastic_Dark | 54 | 0.360×0.460×0.045 |
| `Interior_Seat_R_Backrest` | Mesh | — | Interior_Vinyl_Dark | 98 | 0.460×0.115×0.738 |
| `Interior_Seat_R_Bolster_Back_L` | Mesh | — | Interior_Vinyl_Dark | 54 | 0.075×0.140×0.639 |
| `Interior_Seat_R_Bolster_Back_R` | Mesh | — | Interior_Vinyl_Dark | 54 | 0.075×0.140×0.639 |
| `Interior_Seat_R_Bolster_Cushion_L` | Mesh | — | Interior_Vinyl_Dark | 54 | 0.075×0.460×0.170 |
| `Interior_Seat_R_Bolster_Cushion_R` | Mesh | — | Interior_Vinyl_Dark | 54 | 0.075×0.460×0.170 |
| `Interior_Seat_R_Cushion` | Mesh | — | Interior_Vinyl_Dark | 98 | 0.460×0.500×0.145 |
| `Interior_Seat_R_Headrest` | Mesh | — | Interior_Vinyl_Dark | 98 | 0.250×0.110×0.150 |
| `Interior_Seat_R_Insert_Back` | Mesh | — | Interior_Fabric_Grey | 54 | 0.220×0.120×0.541 |
| `Interior_Seat_R_Insert_Cushion` | Mesh | — | Interior_Fabric_Grey | 54 | 0.220×0.420×0.150 |
| `Interior_Seat_R_Rail` | Mesh | — | Interior_Plastic_Dark | 54 | 0.360×0.460×0.045 |
| `Interior_SteeringWheel_Hub` | Mesh | — | Interior_Plastic_Dark | 98 | 0.135×0.115×0.048 |
| `Interior_SteeringWheel_Rim` | Mesh | — | Interior_Vinyl_Dark | 784 | 0.420×0.420×0.039 |
| `Interior_SteeringWheel_Spoke_L` | Mesh | — | Interior_Plastic_Dark | 54 | 0.150×0.034×0.020 |
| `Interior_SteeringWheel_Spoke_LowL` | Mesh | — | Interior_Plastic_Dark | 54 | 0.034×0.135×0.020 |
| `Interior_SteeringWheel_Spoke_LowR` | Mesh | — | Interior_Plastic_Dark | 54 | 0.034×0.135×0.020 |
| `Interior_SteeringWheel_Spoke_R` | Mesh | — | Interior_Plastic_Dark | 54 | 0.150×0.034×0.020 |
| `Interior_Steering_Column` | Mesh | — | Interior_Plastic_Dark | 22 | 0.060×0.060×0.300 |
| `Interior_WindowCrank_L_Arm` | Mesh | — | Interior_Plastic_Dark | 26 | 0.012×0.016×0.085 |
| `Interior_WindowCrank_L_Hub` | Mesh | — | Interior_Plastic_Dark | 20 | 0.014×0.032×0.032 |
| `Interior_WindowCrank_L_Knob` | Mesh | — | Interior_Plastic_Dark | 16 | 0.030×0.024×0.023 |
| `Interior_WindowCrank_R_Arm` | Mesh | — | Interior_Plastic_Dark | 26 | 0.012×0.016×0.085 |
| `Interior_WindowCrank_R_Hub` | Mesh | — | Interior_Plastic_Dark | 20 | 0.014×0.032×0.032 |
| `Interior_WindowCrank_R_Knob` | Mesh | — | Interior_Plastic_Dark | 16 | 0.030×0.024×0.023 |

### 09_Chassis_And_Undertray

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Chassis_SideRail_L` | Mesh | — | Underbody_Plastic_Dark | 54 | 0.055×2.360×0.072 |
| `Chassis_SideRail_R` | Mesh | — | Underbody_Plastic_Dark | 54 | 0.055×2.360×0.072 |
| `Chassis_Undertray` | Mesh | — | Underbody_Plastic_Dark | 54 | 1.580×4.040×0.018 |
| `WheelWell_Back_FL` | Mesh | — | Intake_Dark | 44 | 0.000×0.676×0.475 |
| `WheelWell_Back_FR` | Mesh | — | Intake_Dark | 44 | 0.000×0.676×0.475 |
| `WheelWell_Back_RL` | Mesh | — | Intake_Dark | 44 | 0.000×0.676×0.475 |
| `WheelWell_Back_RR` | Mesh | — | Intake_Dark | 44 | 0.000×0.676×0.475 |
| `WheelWell_Liner_FL` | Mesh | — | Intake_Dark | 178 | 0.305×0.696×0.490 |
| `WheelWell_Liner_FR` | Mesh | — | Intake_Dark | 178 | 0.305×0.696×0.490 |
| `WheelWell_Liner_RL` | Mesh | — | Intake_Dark | 178 | 0.306×0.696×0.490 |
| `WheelWell_Liner_RR` | Mesh | — | Intake_Dark | 178 | 0.306×0.696×0.490 |

### 10_Rear_Bumper_And_Diffuser

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Exhaust_Pipe` | Mesh | — | Aluminum_Satin | 22 | 0.048×0.720×0.048 |
| `Exhaust_Tip` | Mesh | — | Chrome_Polished | 122 | 0.062×0.160×0.062 |
| `Exhaust_Tip_Bore` | Mesh | — | Intake_Dark | 22 | 0.048×0.012×0.048 |
| `Rear_Bumper_Band` | Mesh | — | Trim_Black_Plastic | 216 | 1.744×0.418×0.230 |
| `Rear_Reflector_L` | Mesh | — | TailLight_Red | 26 | 0.095×0.012×0.024 |
| `Rear_Reflector_R` | Mesh | — | TailLight_Red | 26 | 0.095×0.012×0.024 |

### 11_Front_Bumper_And_Lip

| Object | Type | Parent | Material(s) | Polys | Size X×Y×Z (m) |
|---|---|---|---|---:|---|
| `Front_Bumper_Band` | Mesh | — | Trim_Black_Plastic | 218 | 1.756×0.379×0.230 |
| `Front_Grille_Back` | Mesh | — | Intake_Dark | 192 | 0.656×0.014×0.088 |
| `Front_Grille_Frame` | Mesh | — | Trim_Black_Plastic | 192 | 0.690×0.025×0.108 |
| `Front_Grille_Slat_1` | Mesh | — | Intake_Slat | 96 | 0.644×0.013×0.011 |
| `Front_Grille_Slat_2` | Mesh | — | Intake_Slat | 96 | 0.644×0.013×0.011 |
| `Front_Grille_Slat_3` | Mesh | — | Intake_Slat | 96 | 0.644×0.017×0.011 |
| `Front_Intake_Mesh` | Mesh | — | Intake_Dark | 54 | 0.720×0.016×0.075 |
| `Front_Intake_Slat_1` | Mesh | — | Intake_Slat | 54 | 0.700×0.008×0.011 |
| `Front_Intake_Slat_2` | Mesh | — | Intake_Slat | 54 | 0.700×0.008×0.011 |
| `Front_Valance` | Mesh | — | Trim_Black_Plastic | 54 | 1.140×0.095×0.080 |

## Studio (not part of the car, collection `STUDIO`)

`CAM_01_Front34`, `CAM_02_Rear34`, `CAM_03_SideOrtho`, `CAM_04_TopOrtho`, `STUDIO_Cyclorama`, `STUDIO_Softbox_Fill`, `STUDIO_Softbox_Key`, `STUDIO_Softbox_Rim`, `STUDIO_Strip_Left`, `STUDIO_Strip_Right`, `STUDIO_Strip_Roof`.

Cameras: `CAM_01_Front34` (85 mm, 3/4 front-left), `CAM_02_Rear34` (85 mm, 3/4 rear-right), `CAM_03_SideOrtho`, `CAM_04_TopOrtho`. Renderer: Cycles, AgX Medium High Contrast, 96 samples + OIDN denoise.
