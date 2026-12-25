# alpine 地图物体清单

数据来源：`make map-inventory MAP=alpine`（`source/maps/alpine/scripts/inventory.py` 读 `alpine.blend` 生成同目录 `objects.json`）。下面是人读版，按「赛道与碰撞 / 标牌门架 / 道具 / 植被 / 地形 / 预览」分组，并标出生成代码与复用情况。

第二张地图：Zandvoort（2009 Chicane）路线描线（`route_reference.png` → `route_trace.py` → `route_trace.json`，`layout.py` 的 `SCALE` 放大到 4.4 km）。山路版设施：护栏 + 门架 + 标牌，**没有**维修区 / 发车格 / 轮胎墙 / 跨海栈桥 / 水面 / 珊瑚鱼群（这些家族在下面列出的「没有」里）。

## 总览

| 项 | 数值 |
| --- | --- |
| 对象总数 | **4813** = 网格 4801（可见 4797 + 碰撞 `COL_*` 4）+ 曲线 1（`Track_Centerline`）+ 灯 1（`Sun`）+ 相机 6（`Cam_*`）；GLB 里 4486 个节点 / 126 个 mesh |
| 共享 mesh 数 / 唯一三角 | **122** 个非碰撞 mesh / **662,850** tri |
| 实例化三角（含重复摆放） | **1,570,926** tri（验收预算上限 5,000,000） |
| 碰撞三角（`COL_*`） | 184,156 tri |
| 材质（物体上真正用到的） | **25** 个，全部来自 `source/maps/lib/palette.py`（新增 `Terrain_Grass/Rock/Snow`、`Rock_Granite`、`Pine_Trunk/Pine_Needle`） |
| 家族（`objects.json` 的 `families`） | 31 |
| 顶层集合 | `Track` 4 · `Kerbs` 2 · `Barriers` 3 · `Signage` 95 · `Props` 192 · `Vegetation` 4510 · `Water` 0 · `Sky` 7 |

## 1. 赛道与碰撞

| 家族 | 对象 | 三角 | 集合 | 材质 | 生成 | 复用 |
| --- | ---: | ---: | --- | --- | --- | --- |
| `Track_Road` | 1 | 30,534 | Track | `Track_Asphalt` / `Track_Paint` | `lib/track_kit.py::build_road` | 直接复用（无桥段：`tr.deck` 全 False，路宽 12 m、2182 样本、ds 2.5 m） |
| `Track_Kerbs` | 1 | 9,588 | Kerbs | `Kerb_Red` / `Kerb_White` | `track_kit.build_kerbs` | 直接复用（`ak = R(125)`，弯道内外的红白路缘，总长 1641 m） |
| `Track_StartLine` | 1 | 2 | Track | `Track_Paint` | `track_kit.build_markings(grid=False)` | 复用；纯白 0.45 m 横带、全路宽 12 m、居中于 `tr.i_start`；**无发车格框 / 格号**（山路无维修区） |
| `Track_Centerline` | 1 | 曲线 | Track | — | `track_kit.build_centerline` | 复用；cyclic 曲线带 `length_m` / `road_width_m`，验收按它算路线 |
| `Barrier_Guardrail` | 1 | 61,068 | Barriers | `Barrier_Steel` | `track_kit.build_guardrails` | 直接复用（双侧连续 W 型护栏 ribbon，`bar_off = 7.4 + 1.0*corner`） |
| `Barrier_Guardrail_Posts` | 1 | 26,184 | Barriers | `Barrier_Steel` | `track_kit.build_guardrails` | 直接复用（**2182** 根立柱，每 2 个采样一根） |
| `COL_Road` | 1 | 4,364 | Track | — | `track_kit.build_collision` | 复用；碰撞组 `Road`（轮胎抓地查它） |
| `COL_Shoulder` | 1 | 8,728 | Kerbs | — | `track_kit.build_collision` | 复用（路肩到护栏之间） |
| `COL_Barrier` | 1 | 8,728 | Barriers | — | `track_kit.build_collision` | 复用（护栏竖直面） |
| `COL_Terrain` | 1 | 162,336 | Props | — | `alpine/terrain.py`（6 m 步长粗网格，81,168 quads） | 照模板改高度场；山体坡度大，步长比 atoll 的 14 m 细 |

> `COL_*` 都是 `hide_render=True` + 自定义属性 `collision=true`。
> 高程剖面：`ELEV_BASE=80` + 5 项周期谐波（`layout.py::Z_HARMONICS`）→ 路面 z 37.6..109.8 m（relief 72.2 m）、纵向坡度 **-9.1%..+9.9%**、>5% 坡度占 26.4%、2 段上坡（37.2 / 35.7 m）+ 3 段下坡（18.5 / 35.2 / 16.4 m）；起点直道 |grade| < 1%，近距路段 |Δz| ≤ ~1.5 m。

## 2. 标牌与门架

| 家族 | 对象 | 三角 | 集合 | 材质 | 生成 | 复用 |
| --- | ---: | ---: | --- | --- | --- | --- |
| `Sign_Gantry` | 13（`START_FINISH` + `CHECKPOINT_01..12`） | 31,132 | Signage | `Barrier_Steel` | `lib/track_kit.py::build_gantry` | 直接复用（桁架 + 立柱；`CHECKPOINT_COUNT=12`） |
| `Sign_Gantry_Banner` | 13 | 33,280 | Signage | `Sign_Banner_Blue/White/Back` | `track_kit.build_gantry` | 直接复用（横幅无文字，满幅蓝白方格 11.0 × 1.10 m；Godot `banner.gdshader` 布面风吹） |
| `Sign_Gantry_Hang` | 13 | 1,404 | Signage | `Barrier_Steel` | `track_kit.build_gantry` | 直接复用（9 条吊带挂横梁） |
| `Sign_Board_Frames` | 1 | 3,144 | Signage | `Barrier_Steel` / `Sign_Banner_White` | `track_kit.build_signage` | 直接复用（距离牌框架） |
| `Sign_Dist` | 48 | 3,008 | Signage | `Sign_Text_Black` | `track_kit._text` + `_flush_texts`（`build_signage` 调用） | 复用；文字已转 mesh（glTF 不带字体） |
| `Sign_Arrow_Boards` | 1 | 590 | Signage | `Sign_Board_Black` / `Sign_Arrow_Yellow` | `track_kit.build_signage` | 复用（**59** 块弯道箭头牌；16 个弯 / 半径 < 100 m 才出） |
| `Sign_StartLight`（`Sign_StartLight_01..05`） | 5 | 380 | Signage | `Sign_StartLight` | `lib/track_kit.py::build_gantry`（`start=True`） | 直接复用；Godot `start_lights.gd` 按节点名点亮 |
| `Sign_StartLight_Housing` | 1 | 12 | Signage | `Sign_Board_Black` | 同上（灯盘外壳） | 直接复用 |

## 3. 道具（花岗岩巨石）

| 家族 | 对象 | 三角 | 集合 | 材质 | 生成 | 复用 |
| --- | ---: | ---: | --- | --- | --- | --- |
| `Rock`（路边 100 + 坡面 90） | 190 | 100,320 | Props | `Rock_Granite` | `alpine/props.py::rock_mesh`（5 个源 mesh `Rock_1..5`，528 tri/块：平滑起伏，`sharp_angle=58`）+ `props.py` 摆放（路肩外 9.0..11.2 m 带内按格撒 / 坡面按 `slope_info` 随机撒，离路面 ≥ 8.09 m） | 生成器新写（通用水准的巨石，不与礁石共用 `Reef_Rock` 材质） |

> 没有：维修区大楼 / 维修墙 / 轮胎墙 / 轮胎堆 / 水上屋 / 木栈桥 / 沙滩道具 / 棕榈 / 香蕉 / 露兜 / 珊瑚 / 贝壳 / 鱼群（`verify.py::no_sea_or_beach_props` 会挡下）。

## 4. 植被

| 家族 | 对象 | 三角 | 集合 | 材质 | 生成 | 复用 |
| --- | ---: | ---: | --- | --- | --- | --- |
| `Pine` | 1350 | 372,600 | Vegetation | `Pine_Trunk` / `Pine_Needle` | `lib/flora_kit.py::conifer_mesh`（4 个源 mesh `Pine_1..4`，高 5.6 / 7.4 / 9.2 / 8.2 m、冠半径 1.30 / 1.75 / 2.15 / 1.90 m，276 tri/棵：6 边 5 段树干 + 8 层折叶枝 + 2 片顶芽；顶点色 `Wind` 同其他植物）；`alpine/flora.py` 摆放（8.0×8.8 m 错位网格，`h < TREE_LINE=238`、陡坡 / 岩石权重压概率，3.4 m 间距去重） | 共享库新增生成器；摆放是 alpine 私有 |
| `Tree` | 60 | 60,960 | Vegetation | `Palm_Trunk` / `Tree_Leaf` | `lib/flora_kit.py::tree_mesh`（4 个源 mesh `Tree_1..4`） | 生成器复用；低处缓坡（h < 150 m、steep < 0.36）稀疏点缀 |
| `Shrub` | 900 | 260,172 | Vegetation | `Shrub_Leaf` / `Shrub_Stem` | `flora_kit.shrub_mesh`（4 个源 mesh `Shrub_1..4`） | 同上（7.6×8.2 m 网格，林线以下、`rock < 0.55`） |
| `Grass` | 2200 | 123,200 | Vegetation | `Grass_Blade` | `flora_kit.grass_mesh`（4 个源 mesh `Grass_1..4`） | 同上（路肩草带 521 + 草地格 1679） |

> 全部植被 / 岩石顶点都在行车走廊外（`verify.py::vegetation_and_rocks_clear_of_driving_line`：最靠路最近 8.09 m，限 7.5 m）。
> 16 个源 mesh 全部带 `Wind` 顶点色（R 摆动权重 / G 高度比例）。

## 5. 地形

| 家族 | 对象 | 三角 | 集合 | 材质 | 生成 | 复用 |
| --- | ---: | ---: | --- | --- | --- | --- |
| `Terrain_Alpine_Range` | 1 | 453,348 | Props | `Terrain_Grass` / `Terrain_Rock` / `Terrain_Snow` + 顶点色 `masks`（R 裸岩 / G 草甸 / B 积雪） | `alpine/terrain.py`（515×442 网格、3 m 细格 ±600/±490 m、外圈几何增长到 ±2.6 km，226,674 quads；面分配 grass 152,581 / rock 40,636 / snow 33,457）；高度场 `alpine/layout.py::_terrain_base` + `_grade`（沿路走廊贴合路面，谷底草甸基座 `55t + 85t²` + ridged 峰场 `430·t·ridge^2.6`(×`0.60+0.60·big`) + 300/130/62 m 三级岩架 `crag`/`ledge`/`grit`） | 高度场 / 范围是 alpine 私有；`grid_mesh`、调色板可复用；Godot 走新写 `terrain_alpine.gdshader`（三平面 + 顶点色三权重归一化混合，无海面湿沙 / 焦散） |

> 地形 z 36.7..650.5 m；雪线 `SNOW_LINE = (310, 430)`（陡坡衰减 `SNOW_STEEP_FADE = 0.30`，雪掩码均值 0.158）；高处裸岩 `ALPINE_HIGH_ROCK = (250, 360)`；岩壁阈值 `ALPINE_ROCK_SLOPE = (0.80, 1.30)`（tan 坡度，`ROCK_SLOPE_JITTER = 0.30` 用 38 m 噪声打散草 / 岩边界）。
> 高度场用的噪声是 `alpine/layout.py` 本地 `_p2` / `_fbm` / `_ridged`（和 `math_kit.perlin2` 同一套格点哈希，但修正了顶部角点偏移 `fy - 1`，否则每格线都有台阶 —— atoll 的资产吃的是旧版，保持不动）；山脊与岩架用 `_ridged`（`1 - |n|`，零交叉处成尖脊）。
> 没有 `Water_Surface` / `Water_*` 材质（`Water` 集合为空）。

## 6. 预览对象（不导出到游戏）

| 家族 | 对象 | 集合 | 生成 | 说明 |
| --- | ---: | --- | --- | --- |
| `Cam` | 6（`Cam_Start` / `Cam_Climb` / `Cam_Hairpin` / `Cam_Valley` / `Cam_Aerial` / `Cam_Top`） | Sky | `alpine/scene_setup.py`（`RENDER_PRESETS`） | 预览渲染机位；`build.py -- --render` 出图到 `renders/` |
| `Sun` | 1 | Sky | `lib/scene_kit.py` | 预览灯光；游戏里的太阳 / 天空由 `CarSpecs.TRACKS["alpine"]` 环境参数生成 |

## 7. 验收（`make map-check MAP=alpine`）

只读交付文件（`alpine.blend` / `alpine.glb` / `alpine.route.json` / `track_centerline.json` / `route_trace.json`），结果写 `verify_report.json`。检查项覆盖：路线与参考描线一致（max deviation < 4 m）、顺时针、4.4 km 闭环、高程剖面多坡度（见 §1）、平面横断面 / 坡度跟随 / 2..4° 倾角、路缘红白、双护栏全程覆盖、13 门架 + 横幅无字满幅 + 5 盏起步灯、起跑线位置、无发车格、标牌文字为 mesh、地形三层 + masks、植被 / 岩石种类与离路距离、花岗岩巨石材质、无海 / 沙滩道具、Godot 轴向 route.json 一致（含 spawn 8.0 m）、实例化 / 三角预算。
