# 贴图与天空资源（`assets/textures/`）

## PBR 贴图集（`pbr/`）

模型地图的材质贴图来源：**Poly Haven**（<https://polyhaven.com>）的 CC0 贴图，**1k JPG**，
每套三张（原始文件名照搬，方便对照来源）：

| 后缀 | 用途 | 说明 |
| --- | --- | --- |
| `_diff_1k.jpg` | albedo | 漫反射 / 基础色 |
| `_nor_gl_1k.jpg` | 法线 | OpenGL 约定（+Y 向上），和 Godot 一致，不用翻 Y |
| `_arm_1k.jpg` | ORM | R=AO、G=粗糙度、B=金属度（Poly Haven 的 arm 排布 = Godot 的 ORM） |

游戏侧按 **glb 材质名**把这些贴图配上去，映射表在 `scripts/game/map_materials.gd`
（`MATERIALS`：贴图集 / 平铺米数 / 投影方式 / 色调 / 粗糙度倍率 / 法线强度）。
另有 `NOISE` 表：没有合适贴图的材质（护栏镀锌钢、轮胎墙、路漆）不换 albedo，只叠一层
运行时 `NoiseTexture2D` 生成的粗糙度 + 法线噪声（三平面，按米）。
**加贴图集或改平铺尺寸只改那张表**，不用动模型；换贴图集 = 换表里的 `tex` 并往这里加目录。

### 导入设置

`.import` 随文件入库，都是：`compress/mode=2`（VRAM 压缩）、`mipmaps/generate=true`、
`detect_3d/compress_to=0`（不让编辑器自动改回去）；`_diff_` 与 `_nor_gl_` 另加
`compress/high_quality=true`（BC7 三通道）。法线图**不能**开 `compress/normal_map=1`
（RGTC 只有 R/G 两通道，自定义 shader 直接采样会丢蓝通道，见 [docs/solved.md](../../docs/solved.md)），
所以 `compress/normal_map=0`。
新加贴图照抄同类 `.import`，或删掉 `.godot/imported/<文件名>-*` 再跑 `godot --headless --import`。

## 贴图集清单（全部 CC0）

| 贴图集 | 用在哪些材质 | 文件 |
| --- | --- | --- |
| `asphalt_04` | `Track_Asphalt`、`Terrain_City_Road`（tokyo 街道沥青层，tile 7 m） | [diff](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/asphalt_04/asphalt_04_diff_1k.jpg) / [nor_gl](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/asphalt_04/asphalt_04_nor_gl_1k.jpg) / [arm](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/asphalt_04/asphalt_04_arm_1k.jpg) |
| `dense_sand` | `Terrain_Sand` | [diff](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/dense_sand/dense_sand_diff_1k.jpg) / [nor_gl](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/dense_sand/dense_sand_nor_gl_1k.jpg) / [arm](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/dense_sand/dense_sand_arm_1k.jpg) |
| `park_dirt` | `Terrain_Soil` | [diff](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/park_dirt/park_dirt_diff_1k.jpg) / [nor_gl](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/park_dirt/park_dirt_nor_gl_1k.jpg) / [arm](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/park_dirt/park_dirt_arm_1k.jpg) |
| `coral_ground_02` | `Terrain_ReefRock`、`Reef_Rock` | [diff](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/coral_ground_02/coral_ground_02_diff_1k.jpg) / [nor_gl](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/coral_ground_02/coral_ground_02_nor_gl_1k.jpg) / [arm](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/coral_ground_02/coral_ground_02_arm_1k.jpg) |
| `weathered_brown_planks` | `Track_Deck_Planks`、`Timber`、`Timber_Dark`；alpine 布景 `Prop_Chalet_Wall/Trim/Roof/Door`、`Prop_Fence_Wood`、`Prop_Log`、`Prop_SignPost`；cliff 观景台 `Prop_Lookout_Deck` | [diff](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/weathered_brown_planks/weathered_brown_planks_diff_1k.jpg) / [nor_gl](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/weathered_brown_planks/weathered_brown_planks_nor_gl_1k.jpg) / [arm](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/weathered_brown_planks/weathered_brown_planks_arm_1k.jpg) |
| `palm_bark` | `Palm_Trunk`、`Pine_Trunk`（alpine 针叶树干，三平面染色） | [diff](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/palm_bark/palm_bark_diff_1k.jpg) / [nor_gl](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/palm_bark/palm_bark_nor_gl_1k.jpg) / [arm](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/palm_bark/palm_bark_arm_1k.jpg) |
| `reed_roof_04` | `Villa_Thatch`；alpine 布景 `Prop_Hay` | [diff](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/reed_roof_04/reed_roof_04_diff_1k.jpg) / [nor_gl](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/reed_roof_04/reed_roof_04_nor_gl_1k.jpg) / [arm](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/reed_roof_04/reed_roof_04_arm_1k.jpg) |
| `concrete_wall_009` | `Barrier_Concrete`（维修区墙）、`Kerb_Red` / `Kerb_White`（乘色件）；alpine `Tunnel_Portal`、布景 `Prop_Chalet_Stone`；cliff 石护墙 `Prop_Stone_Parapet`、挡土墙 `Prop_Stone_Wall`、石屋 `Prop_CoastHouse_Wall` / `Prop_CoastHouse_Roof`、灯塔 `Prop_Lighthouse_White` / `Prop_Lighthouse_Red`；tokyo `Terrain_City_Pave`、`City_Concrete` / `_Dark` / `_Light`、`City_Pave`、`City_Parapet`、`City_Pier`、`City_Bridge`（2.6–6 m 三平面，乘色区分明暗） | [diff](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/concrete_wall_009/concrete_wall_009_diff_1k.jpg) / [nor_gl](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/concrete_wall_009/concrete_wall_009_nor_gl_1k.jpg) / [arm](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/concrete_wall_009/concrete_wall_009_arm_1k.jpg) |
| `aerial_grass_rock` | `Terrain_Grass`；cliff 第三层干草 `Terrain_DryGrass`（同一贴图乘暖黄，tile 13 m）；tokyo 公园层 `Terrain_City_Park`（乘冷绿，tile 9 m） | [diff](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/aerial_grass_rock/aerial_grass_rock_diff_1k.jpg) / [nor_gl](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/aerial_grass_rock/aerial_grass_rock_nor_gl_1k.jpg) / [arm](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/aerial_grass_rock/aerial_grass_rock_arm_1k.jpg) |
| `rock_08` | `Rock_Granite`；cliff `Rock_Coast`（海蚀柱 / 礁石 / 路侧巨石）、`Prop_Lighthouse_Stone` | [diff](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/rock_08/rock_08_diff_1k.jpg) / [nor_gl](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/rock_08/rock_08_nor_gl_1k.jpg) / [arm](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/rock_08/rock_08_arm_1k.jpg) |
| `rock_face_03` | `Terrain_Rock` | [diff](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/rock_face_03/rock_face_03_diff_1k.jpg) / [nor_gl](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/rock_face_03/rock_face_03_nor_gl_1k.jpg) / [arm](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/rock_face_03/rock_face_03_arm_1k.jpg) |
| `snow_02` | `Terrain_Snow` | [diff](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/snow_02/snow_02_diff_1k.jpg) / [nor_gl](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/snow_02/snow_02_nor_gl_1k.jpg) / [arm](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/snow_02/snow_02_arm_1k.jpg) |

cliff 图的三层地形走 `terrain_alpine.gdshader`（材质族 `Terrain_Cliff`，`MapMaterials.TERRAIN_CLIFF_LAYERS`）：第 1 层 `Terrain_Grass`（`aerial_grass_rock`）、第 2 层 `Terrain_Rock`（`rock_face_03`）、第 3 层 `Terrain_DryGrass`（`aerial_grass_rock` 乘暖黄，接 shader 的 `snow_*` uniform 槽）——不是雪，是海岸干草。

tokyo 图的三层地形同样走 `terrain_alpine.gdshader`（材质族 `Terrain_City`，`MapMaterials.TERRAIN_CITY_LAYERS`），按顶点色 `masks` 的 R / G / B 对应 shader 的 `rock_*` / `grass_*` / `snow_*` 槽：`Terrain_City_Road`（`asphalt_04` 乘冷灰）、`Terrain_City_Pave`（`concrete_wall_009`）、`Terrain_City_Park`（`aerial_grass_rock` 乘冷绿）。

许可：Poly Haven 全部资产 CC0 1.0（公有领域，可商用、无需署名）；
<https://polyhaven.com/license>。

## 天空 HDRI（`sky/`）

地图的天空 / 反射源：**Poly Haven** 的 CC0 全景 HDRI，4k equirect HDR：

| 文件 | 用在 | 来源 |
| --- | --- | --- |
| `kloofendal_48d_partly_cloudy_puresky/kloofendal_48d_partly_cloudy_puresky_4k.hdr` | `CarSpecs.TRACKS["atoll"/"alpine"/"cliff"].sky_hdri` → `session.gd::_build_environment()` 做成 `PanoramaSkyMaterial` | <https://polyhaven.com/a/kloofendal_48d_partly_cloudy_puresky> |

- 这是「Pure Sky」类贴图（只有天空，没有地面）：蓝天 + 积云 + 太阳，地平线以下是一层灰蓝雾气，海面 / 陆地会盖住它。
- 导入设置：`compress/mode=0`（无损 —— 天空是大片平滑渐变，有损压缩会出色带）、`mipmaps/generate=true`、`detect_3d/compress_to=0`。
- 贴图里太阳的位置（算过）：u=0.5947、v=0.2334 → 高度 48°、方位 214°。游戏侧 `sun_rot` 俯仰设 -48°、`sky_rotation.y = 2.1°` 把贴图太阳转到与 `DirectionalLight` 同一方向；换 HDRI 要重新量并按 [docs/solved.md](../../docs/solved.md) 的公式改这两个字段。
- 每张图的天空 / 太阳 / 曝光参数在 `scripts/game/car_specs.gd` 的 `TRACKS`（`sky_hdri` / `sky_rotation` / `sky_energy` / `sun_rot` / `ambient` / `exposure`）；没配 `sky_hdri` 的地图回退程序化渐变天空（**tokyo 就是这样**：`sky_hdri: ""`，默认档是 `city_night`）。选图页可选的天气档位在 `CarSpecs.WEATHERS`：`day` 沿用地图自己的 HDRI，其余档（`dawn` / `sunset` / `overcast` / `night` / `city_night`）`sky_hdri` 置空走程序化渐变天空，没有额外 HDR 资源。
