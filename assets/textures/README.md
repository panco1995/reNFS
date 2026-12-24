# PBR 贴图集（`assets/textures/pbr/`）

模型地图的材质贴图来源：**Poly Haven**（<https://polyhaven.com>）的 CC0 贴图，**1k JPG**，
每套三张（原始文件名照搬，方便对照来源）：

| 后缀 | 用途 | 说明 |
| --- | --- | --- |
| `_diff_1k.jpg` | albedo | 漫反射 / 基础色 |
| `_nor_gl_1k.jpg` | 法线 | OpenGL 约定（+Y 向上），和 Godot 一致，不用翻 Y |
| `_arm_1k.jpg` | ORM | R=AO、G=粗糙度、B=金属度（Poly Haven 的 arm 排布 = Godot 的 ORM） |

游戏侧按 **glb 材质名**把这些贴图配上去，映射表在 `scripts/game/map_materials.gd`
（`MATERIALS`：贴图集 / 平铺米数 / 投影方式 / 色调 / 粗糙度倍率 / 法线强度）。
**加贴图集或改平铺尺寸只改那张表**，不用动模型；换贴图集 = 换表里的 `tex` 并往这里加目录。

## 导入设置

`.import` 随文件入库，21 张都是：`compress/mode=2`（VRAM 压缩）、`mipmaps/generate=true`、
`detect_3d/compress_to=0`（不让编辑器自动改回去）；`_diff_` 另加 `compress/high_quality=true`，
`_nor_gl_` 另加 `compress/normal_map=1`（RGTC 法线压缩）。
新加贴图照抄同类 `.import`，或删掉 `.godot/imported/<文件名>-*` 再跑 `godot --headless --import`。

## 贴图集清单（全部 CC0）

| 贴图集 | 用在哪些材质 | 文件 |
| --- | --- | --- |
| `asphalt_04` | `Track_Asphalt` | [diff](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/asphalt_04/asphalt_04_diff_1k.jpg) / [nor_gl](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/asphalt_04/asphalt_04_nor_gl_1k.jpg) / [arm](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/asphalt_04/asphalt_04_arm_1k.jpg) |
| `sand_01` | `Terrain_Sand` | [diff](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/sand_01/sand_01_diff_1k.jpg) / [nor_gl](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/sand_01/sand_01_nor_gl_1k.jpg) / [arm](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/sand_01/sand_01_arm_1k.jpg) |
| `park_dirt` | `Terrain_Soil` | [diff](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/park_dirt/park_dirt_diff_1k.jpg) / [nor_gl](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/park_dirt/park_dirt_nor_gl_1k.jpg) / [arm](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/park_dirt/park_dirt_arm_1k.jpg) |
| `coral_ground_02` | `Terrain_ReefRock`、`Reef_Rock` | [diff](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/coral_ground_02/coral_ground_02_diff_1k.jpg) / [nor_gl](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/coral_ground_02/coral_ground_02_nor_gl_1k.jpg) / [arm](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/coral_ground_02/coral_ground_02_arm_1k.jpg) |
| `weathered_brown_planks` | `Track_Deck_Planks`、`Timber`、`Timber_Dark` | [diff](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/weathered_brown_planks/weathered_brown_planks_diff_1k.jpg) / [nor_gl](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/weathered_brown_planks/weathered_brown_planks_nor_gl_1k.jpg) / [arm](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/weathered_brown_planks/weathered_brown_planks_arm_1k.jpg) |
| `palm_bark` | `Palm_Trunk` | [diff](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/palm_bark/palm_bark_diff_1k.jpg) / [nor_gl](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/palm_bark/palm_bark_nor_gl_1k.jpg) / [arm](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/palm_bark/palm_bark_arm_1k.jpg) |
| `reed_roof_04` | `Villa_Thatch` | [diff](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/reed_roof_04/reed_roof_04_diff_1k.jpg) / [nor_gl](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/reed_roof_04/reed_roof_04_nor_gl_1k.jpg) / [arm](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/reed_roof_04/reed_roof_04_arm_1k.jpg) |

许可：Poly Haven 全部资产 CC0 1.0（公有领域，可商用、无需署名）；
<https://polyhaven.com/license>。
