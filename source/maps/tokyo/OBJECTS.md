# tokyo 地图物体清单

数据来源：`make map-inventory MAP=tokyo`（`source/maps/tokyo/scripts/inventory.py` 读 `tokyo.blend` 生成同目录 `objects.json`）。下面是人读版，按「赛道与碰撞 / 标牌门架 / 高架首都高速 / 城市街区与地标 / 街具与标线 / 植被 / 地形与天空 / 预览」分组，并标出生成代码与复用情况。

第四张地图：**东京城市夜景 · 闭环赛道**（街头路网 + 高架首都高速）。4.7 km 的环线沿 140 m 街网走一段街面，再由 R140 上匝道爬上 z = 11 m 的高架，沿高架南下绕大弯回到街面下匝道。**城市开放地图**：**没有护栏**（`Barriers` 集合只有隐藏的 `COL_Barrier` 碰撞条），没有维修区 / 发车格 / 轮胎墙 / 水面 / 珊瑚 / 鱼群 / 隧道。楼房和街道很多，夜景灯光多（21 个自发光材质做窗带 / 霓虹 / 路灯 / 信号灯 / 障碍灯 / 地标灯带 / 屋顶屏）。

关键差异（相对 atoll / alpine / cliff）：

| 项 | tokyo | 说明 |
| --- | --- | --- |
| 路线拓扑 | **闭环**（`closed=true`） | 中心线 cyclic；`route.json` 没有 `finish` |
| 起点线位置 | s = 70 m（`i_start = 35`） | 接缝在 s = 0 的路段中点；车出生在 s = 62 m（起点线后方 8 m） |
| 高程 | z **0 – 11 m** | 街面 z = 0，高架面 z = 11 m（`ELEV_Z`）；上匝道 1 段上升 10.8 m、下匝道 1 段下降 10.85 m（坡度 ±5 %） |
| 护栏 | **无** | `build_guardrails` 不调用；`COL_Barrier` 仍在（隐形碰撞墙，`BAR_OFF = 7.4` m + 路角 0.6 m） |
| 发车格 | 无 | `build_markings(grid=False)` 只出 `Track_StartLine`；城市标线另在 `City_Markings` |
| 地形第三层 | `Terrain_City_Road` / `_Pave` / `_Park` | 复用 `terrain_alpine.gdshader`，Godot 材质族 `Terrain_City`（`MapMaterials.TERRAIN_CITY_LAYERS`） |
| 天空 | 不挂 HDRI，默认 `night` | 程序化夜空（浅色地平线渐变） |

## 总览

| 项 | 数值 |
| --- | --- |
| 对象总数 | **2926** = 网格 2914（可见 2910 + 碰撞 `COL_*` 4）+ 曲线 1（`Track_Centerline`）+ 灯 1（`Sun`）+ 相机 6（`Cam_*`） |
| 共享 mesh 数 / 唯一三角 | **110** 个非碰撞 mesh / **547,002** tri |
| 实例化三角（含重复摆放） | **1,300,866** tri（验收预算上限 5,000,000） |
| 碰撞三角（`COL_*`） | **143,626** tri |
| 材质（物体上真正用到的） | **61** 个，全部来自 `source/maps/lib/palette.py` |
| 家族（`objects.json` 的 `families`） | 44 |
| 顶层集合 | `Track` 10 · `Kerbs` 2 · `Barriers` 1 · `Signage` 59 · `Props` 1336 · `Vegetation` 1511 · `Water` 0 · `Sky` 7 |

路线与地形（`scripts/layout.py` / `build_manifest.json` / `verify_report.json`）：

| 项 | 数值 |
| --- | --- |
| 路线长度 | **4726.16 m**，2363 采样，ds 2.0 m |
| 路宽 / 内倾 | 12.0 m，内倾 ≤ 2.64°（弯道 2–4° 档，56 行 ≥ 2°） |
| 高程范围 | z **0 – 11.0 m**，高架段 1076 采样 / **2152.07 m**（37 %） |
| 纵向坡度 | **−5.50 % – +5.00 %**；1 段上坡（+10.8 m）+ 1 段下坡（−10.85 m） |
| 最小弯半径 | **22.0 m**（4 个 R22 街角圆角；另 4 个大圆角 R140 / R280 / R140 / R100） |
| 街网 | 140 m 正交格：x 线 9 条 `XS`（−560..560）、y 线 11 条 `YS`（−700..700）；街块 128 × 128 m 垫板（顶面 z = 0.22），街道宽 12 m |
| 顶点色 `masks` 均值 | R（街道沥青）0.518 / G（人行道）/ B（公园），三层都归一化到 ~1 |
| 街道标线 | 中心虚线 1918 段 + 斑马线 3036 quad（`City_Markings` 共 4954 quads / 9908 tri） |
| 地形网格 | 397 × 465 顶点 / 183,744 quads（road 88,592 / pave 91,308 / park 3,844），z ∈ [−0.25, 0] m；5 m 细格 ±640 × ±780 m，外圈几何增长到 ±2.2 km |
| 碰撞地形 | `COL_Terrain` 8 m 步长 / 59,998 quads（119,996 tri） |

## 1. 赛道与碰撞

| 家族 | 对象 | 三角 | 集合 | 材质 | 生成 | 复用 |
| --- | ---: | ---: | --- | --- | --- | --- |
| `Track_Road` | 1 | 33,082 | Track | `Track_Asphalt` / `Track_Paint`（+ 未用槽 `Track_Deck_Planks` / `Timber_Dark`，见下） | `lib/track_kit.py::build_road` | 复用（`tr.deck` 全 False → 无桥面几何，材质槽由 kit 统一挂） |
| `Track_Kerbs` | 1 | 1,128 | Kerbs | `Kerb_Red` / `Kerb_White` | `track_kit.build_kerbs` | 复用（`ak = R(125)` → 98 个路缘采样，总长 196.0 m，铺在 R < 125 m 的弯道两侧） |
| `Track_StartLine` | 1 | 2 | Track | `Track_Paint` | `track_kit.build_markings(grid=False)` | 复用；纯白 0.45 m 全路宽横带，居中于 `tr.i_start`（s = 70 m），z +0.012 |
| `Track_Centerline` | 1 | 曲线 | Track | — | `track_kit.build_centerline` | 复用；cyclic 曲线，带 `length_m` / `road_width_m` |
| `COL_Road` | 1 | 4,726 | Track | — | `track_kit.build_collision` | 复用；碰撞组 `Road` |
| `COL_Shoulder` | 1 | 9,452 | Kerbs | — | `track_kit.build_collision` | 复用（路肩到隐形碰撞墙之间） |
| `COL_Barrier` | 1 | 9,452 | Barriers | — | `track_kit.build_collision` | 复用（**只有隐形碰撞墙**；`Barriers` 集合里没有可见护栏几何） |
| `COL_Terrain` | 1 | 119,996 | Props | — | `tokyo/terrain.py`（8 m 步长，59,998 quads） | 全城地面碰撞粗片（地面基本是平的，不需要 atoll 的 14 m 沙地片） |

> `COL_*` 都是 `hide_render=True` + 自定义属性 `collision=true`。
> `verify.py` 的 `open_city_no_guardrails` 额外断言 `Barriers` 集合里只有 `COL_Barrier`、没有任何护栏网格（`Barrier_Guardrail` / `Parapet_Sea` 之类的家族一个都不许出现）。

## 2. 标牌与门架

| 家族 | 对象 | 三角 | 集合 | 材质 | 生成 | 复用 |
| --- | ---: | ---: | --- | --- | --- | --- |
| `Sign_Gantry` | 13（`START_FINISH` + `CHECKPOINT_01..12`） | 29,752 | Signage | `Barrier_Steel` | `lib/track_kit.py::build_gantry` | 复用（6 个落点在高架段，用 `City_Gantry_Piers` 的混凝土基柱立在高架路肩上） |
| `Sign_Gantry_Banner` | 13 | 33,280 | Signage | `Sign_Banner_Blue` / `Sign_Banner_White` / `Sign_Banner_Back` | `build_gantry` | 复用；满幅蓝白棋格（无文字），Godot `banner.gdshader` 布面风吹 |
| `Sign_Gantry_Hang` | 13 | 1,404 | Signage | `Barrier_Steel` | `build_gantry` | 复用（9 条吊带） |
| `Sign_Board_Frames` | 1 | 720 | Signage | `Barrier_Steel` / `Sign_Banner_White` | `build_signage` | 复用（距离牌框架） |
| `Sign_Dist` | 12 | 752 | Signage | `Sign_Text_Black` | `build_signage` + `_text`（文字已转 mesh） | 复用（12 块距离牌，跳过离起点过近的位置） |
| `Sign_Arrow_Boards` | 1 | 120 | Signage | `Sign_Board_Black` / `Sign_Arrow_Yellow` | `build_signage` | 复用（**12** 块弯道箭头牌） |
| `Sign_StartLight_01..05` | 5 | 380 | Signage | `Sign_StartLight` | `build_gantry(start=True)` | 复用；Godot `start_lights.gd` 按节点名点亮 |
| `Sign_StartLight_Housing` | 1 | 12 | Signage | `Sign_Board_Black` | 同上 | 复用 |

## 3. 高架首都高速（`City_Expressway_*`，`Track` 集合）

`expressway.py`（高架段 1076 个采样 / 2152 m，`z = 11 m`）：

| 家族 | 对象 | 三角 | 材质 | 说明 |
| --- | ---: | ---: | --- | --- |
| `City_Expressway_Deck` | 1 | 15,050 | `City_Bridge` | 桥面：半宽 6.95 m、厚 1.8 m 的箱梁断面，沿高架段逐采样挤出；上匝道 / 下匝道一起扫出（坡段无缝） |
| `City_Expressway_Parapet` | 1 | 12,900 | `City_Parapet` | 两侧混凝土护墙：lat 6.35–6.85 m、高 0.85 m（**不是护栏**，是高架本身的护墙） |
| `City_Expressway_Piers` | 1 | 2,088 | `City_Pier` | **58 根桥墩**：每 36 m 一根（`z > 2.2 m` 的高架采样），矩形墩身 + 盖梁 + 承台，落在街面 / 街块上 |
| `City_Expressway_Markings` | 1 | 5,016 | `Track_Paint` | 高架中心虚线（4 m 线 / 12 m 周期，按 run 索引跨 seam 连续）+ 匝道导流线 |
| `City_Gantry_Piers` | 1 | 288 | `City_Pier` | **6 座高架门架基柱**：高架段门架的支腿落在桥面两侧，用混凝土基柱而非钢立柱 |
| `City_Gantry_Piers`+`Sign_Gantry` | — | — | — | 高架段门架 = `CHECKPOINT_06..11`（6 座） |

> `verify.py` 的 `expressway_deck_parapets_piers` / `expressway_structures` 验桥面覆盖率 100 %、护墙 lat 6.34–6.85、护墙高 0.99（含 bank 波动）、桥墩 58 根落地、6 座门架基柱在桥面内侧。

## 4. 城市街区、楼房与地标（`city.py`）

| 家族 | 对象 | 三角 | 材质 | 说明 |
| --- | ---: | ---: | --- | --- |
| `City_Blocks` | 1 | 1,392 | `City_Pave` | **76** 个街块垫板（8 × 10 = 80 个街区 − 4 个公园；128 × 128 m，顶面 z = 0.22）：中心 + 4 边条 + 4 角格九宫分解，**4 个 R22 街角块**（其中一个街块 (3,9) 一次切两角）被切掉四分之一圆角（半径 13.6 m、12 段扇面 + 弧墙）让弯道人行道不侵入街道 |
| `City_Park_Pads` | 1 | 48 | `City_Park_Ground` | 4 个公园街块（`PARK_BLOCKS`：(1,5) (5,1) (2,7) (6,8)）的草地垫板（比街块垫板低 0.02 m） |
| `City_Markings` | 1 | 9,908 | `Track_Paint` | 街道中心虚线（跳过离路线 ≤ 10 m 的街段）+ 路口斑马线（跳过离路线 ≤ 26 m 的路口），z = 0.012；`Track` 集合 |
| `City_Bldg` | **264** | 403,616 | `City_Concrete` / `_Dark` / `_Light`、`City_Glass` / `_Blue`、`City_Roof`、`City_Steel`、`City_Sign_Dark`、`City_Screen_Dark` + 自发光 15 种（见材质表） | **13 套原型**（5 塔楼 / 4 中层 / 4 低层）从 292 个地块里摆出 264 栋：77 tower / 117 mid / 70 low；跳过 8 个离路线太近、20 个空地块 |
| `TokyoTower` | 1 | 1,968 | `City_Tower_Red` / `_White` / `_Steel`、`City_Tower_Orange`（灯带）、`City_Beacon_Red`、`City_Concrete_Dark`、`City_Window_Warm` | 地标 1：红白格构塔（街区 (2,4)，z_max **134.08 m**） |
| `Skytree` | 1 | 716 | `City_Tower_Steel`、`City_Tower_Cyan`（灯带）、`City_Beacon_Red`、`City_Concrete_Dark`、`City_Window_Cool` | 地标 2：高塔（街区 (6,6)，z_max **173.28 m**） |
| `City_Station` | 1 | 724 | `City_Concrete` / `_Light` / `_Dark`、`City_Glass_Blue`、`City_Roof`、`City_Neon_Cyan/Green/Pink/White/Yellow`、`City_Screen_Cyan`、`City_Screen_Dark`、`City_Window_Cool/Warm` | 地标 3：主车站（街区 (0,3)，z_max **18.58 m**，站房 + 5 色霓虹招牌 + 屋顶屏） |
| `City_Skyline` | **157** | 25,412 | `City_Concrete_Dark`、`City_Glass` / `_Blue`、`City_Roof`、`City_Steel`、`City_Window_*`、`City_Beacon_Red` | 远景天际线剪影：3 套共享网格，160 m 间距撒在 1600 m 半径内、且**只在细网格之外**（`verify`: inside_grid 0、max_radius 1886 m），给夜景一条城市轮廓线 |

建筑避让（`city.py::build_buildings`）：5 点足迹（中心 + 4 角）批量距离校验 —— 街面路线 > **9.5 m**（`ROUTE_CLEAR`）、高架路线 > **14.0 m**（`ELEV_CLEAR`）；3 个地标街区先清空（`clear_r` 52 / 46 / 72 m）。

## 5. 街具（`props.py`）

| 家族 | 对象 | 三角 | 材质 | 说明 |
| --- | ---: | ---: | --- | --- |
| `City_Lamp` | **712** | 54,112 | `City_Steel` + `City_Lamp_Warm`（465）/ `City_Lamp_Cool`（247） | 2 套源网格（暖钠灯 / 冷白 LED）：灯杆高 8.2 m、灯臂伸向路面，站在人行道 `PAD_Z = 0.22`、侧向 **8.2 m** |
| `City_Signal` | **138** | 16,008 | `City_Steel` + `City_Sign_Dark` + `City_Signal_Red` / `City_Signal_Green` | 2 套原型（红 / 绿）：路口信号灯，侧向 7.6 m，跳过离路线 < 16 m 的路口 |
| `City_Vending` | **58** | 2,784 | `City_Concrete_Light` + `City_Neon_Cyan/Pink/White` | 3 套原型：路边自动售货机（发光面板点缀街景） |

`verify.py` 的 `city_street_props` 验全部站在 z = 0.22、街面净空 `street_clear_m = 7.6`、最近距路线 8.2 m —— 不会侵占 12 m 车行道。

## 6. 植被（`Vegetation` 集合，`flora.py`）

| 家族 | 对象 | 三角 | 材质 | 说明 |
| --- | ---: | ---: | --- | --- |
| `Tree` | 128 | 130,048 | `Palm_Trunk`（阔叶树干复用）/ `Tree_Leaf` | 阔叶树 4 套源网格（`flora_kit.tree_mesh`），4 个公园里按 4 m `Spacing` 抖动网格撒 |
| `Pine` | 53 | 14,628 | `Pine_Trunk` / `Pine_Needle` | 针叶树 3 套（`flora_kit.conifer_mesh`） |
| `Shrub` | 330 | 80,040 | `Shrub_Stem` / `Shrub_Leaf` | 灌木 3 套（`flora_kit.shrub_mesh`），2.2 m 间距 |
| `Grass` | 1,000 | 56,000 | `Grass_Blade` | 草丛 3 套（`flora_kit.grass_mesh`），1.1 m 间距 |

全部在 4 个公园垫板内（`in_park_fraction = 1.0`，`min_dist_route_m = 149.85`，离赛道最远的一批），离路线 ≥ 3 m 内缩（`PARK_INSET`）。

## 7. 地形与天空

| 家族 | 对象 | 三角 | 集合 | 材质 | 生成 | 说明 |
| --- | ---: | ---: | --- | --- | --- | --- |
| `Terrain_City_Ground` | 1 | 367,488 | Props | `Terrain_City_Road` / `Terrain_City_Pave` / `Terrain_City_Park`（顶点色 `masks`：R 街道沥青 / G 人行道 / B 公园 / A 1） | `tokyo/terrain.py` | 街网垫板之间的 12 m 街道通道 + 网格外地面；街面路段向下挖 0.25 m 让路面缎带齐平，高架段不动地面；面材质按 mask 占优分配 88,592 / 91,308 / 3,844 quads |
| `Sun` | 1（LIGHT） | 0 | Sky | — | `scene_setup.py` | 预览用月光（energy 0.32、1.6° 柔边，导出时丢掉） |

夜景氛围：`scene_setup.py` 的 `Tokyo_World`（深蓝 `(0.030, 0.040, 0.080)`、strength 0.38）、`setup_render(exposure=0.7)`；6 台预览相机（`Sky` 集合，导出时丢掉）：`Cam_Start`（起点直道）/ `Cam_Express`（高架段）/ `Cam_Tower`（东京塔）/ `Cam_Street`（街景）/ `Cam_Aerial`（城市俯瞰）/ `Cam_Top`（正上正交 1900 m）。

## 材质清单（glb 内真正用到的 61 个）

| 组 | 材质 |
| --- | --- |
| 赛道 / 标线 | `Track_Asphalt`、`Track_Paint`、`Kerb_Red`、`Kerb_White`、`Track_Deck_Planks`、`Timber_Dark` |
| 地形 | `Terrain_City_Road`、`Terrain_City_Pave`、`Terrain_City_Park`（**新**） |
| 城市构件（非发光） | `City_Concrete`、`City_Concrete_Dark`、`City_Concrete_Light`、`City_Pave`、`City_Park_Ground`、`City_Glass`、`City_Glass_Blue`、`City_Roof`、`City_Steel`、`City_Bridge`、`City_Parapet`、`City_Pier`、`City_Tower_Red`、`City_Tower_White`、`City_Tower_Steel`、`City_Sign_Dark`、`City_Screen_Dark`（**全部新**） |
| 夜景自发光（21） | 窗带 `City_Window_Warm` / `_Cool` / `_White`；霓虹 `City_Neon_Pink` / `_Cyan` / `_Yellow` / `_Red` / `_Green` / `_Purple` / `_Blue` / `_White`；路灯 `City_Lamp_Warm` / `_Cool`；信号灯 `City_Signal_Red` / `_Green` / `_Amber`；障碍灯 `City_Beacon_Red`；地标灯带 `City_Tower_Orange` / `_Cyan`；屋顶屏 `City_Screen_Cyan` / `_Pink` / `_Amber`（**全部新**，glb 里 `emission_strength` 1.3–5.0） |
| 车库 / 标牌 / 护栏件 | `Barrier_Steel`、`Sign_Banner_Blue`、`Sign_Banner_White`、`Sign_Banner_Back`、`Sign_Board_Black`、`Sign_Arrow_Yellow`、`Sign_Text_Black`、`Sign_StartLight` |
| 植被 | `Palm_Trunk`、`Tree_Leaf`、`Pine_Trunk`、`Pine_Needle`、`Shrub_Stem`、`Shrub_Leaf`、`Grass_Blade` |

> Godot 侧 `MapMaterials`（`scripts/game/map_materials.gd`）：
> - 地形三层走 `terrain_alpine.gdshader`，`TERRAIN_CITY_LAYERS` / `TERRAIN_CITY_UNIFORMS`（`Terrain_City_Pave` → `grass_*`、`Terrain_City_Road` → `rock_*`、`Terrain_City_Park` → `snow_*`，对应 `masks` 的 G / R / B 通道），材质族名 `Terrain_City`；
> - 9 个混凝土 / 沥青类走 `MATERIALS` 表三平面贴图（`Terrain_City_Road` `asphalt_04` 7 m、乘色 0.90 —— 比其它图路面 0.56 亮，夜景下才看得见沥青；其余 8 个 `concrete_wall_009` 2.6–6 m，`Terrain_City_Park` `aerial_grass_rock` 9 m）；
> - 9 个玻璃 / 屋顶 / 钢构 / 招牌底板走 `NOISE` 表（粗糙度 + 法线噪声，部分覆盖 metallic）；
> - 21 个自发光件走 `LAMPS` 表，**能量在 Godot 侧压低**（窗带 1.0–1.2、霓虹 2.1–2.4、路灯 3.4–3.8、信号 2.4–2.8、障碍灯 4.2）—— 曝光 1.35 下 ACES 不会把窗带冲成纯白；
> - `City_Concrete` / `_Dark` / `City_Pave` / `City_Parapet` / `City_Bridge` / `City_Pier` 也进 `WET` 表，雨天变湿 + 水膜高光；
> - glb 自带的 `emission` 不再生效（`LAMPS` 覆盖），改夜景亮度只改 `LAMPS` 表。

## 没有的东西（`no_sea_beach_or_alpine_props` / `open_city_no_guardrails` 验过）

`Barrier_Guardrail` / `Parapet_Sea` / `RetainingWall` / `Delineator` / `Mirror`（护栏与路桩）、`Pit_*`（维修区 / 发车格 / 轮胎墙）、`Villa_*`、`Boardwalk`、`Water_*`、`Fish_School_*`、`Coral_*`、`Shell_*`、`Reef_Rock`、`Track_Markings` / `Track_SlotNum_*`、`Tunnel_*`、`Prop_Chalet_*` / `Prop_Hay` / `Prop_Fence_*` / `Prop_Log` / `Prop_SignPost` / `Prop_SnowPole`、`Palm_*`（棕榈树，只借用了 `Palm_Trunk` 材质做阔叶树干）。

## 生成代码速查

| 脚本 | 产出 |
| --- | --- |
| `source/maps/tokyo/scripts/layout.py` | 路线（闭环 8 圆角）/ 街网 `XS` `YS` / 街块与公园 / 地标 / 高度场 `terrain_info` / 三层 mask `terrain_masks` / 高架段 `elev_samples` `elev_dist` / **`route_fillets()`**（圆角表：entry / exit / R / 转向 / 圆心 / corner） |
| `.../track.py` | `Track_Road` / `_Kerbs` / `_StartLine` / `_Centerline`、13 座门架 + 标牌、碰撞 4 个（**不建护栏**） |
| `.../terrain.py` | `Terrain_City_Ground`（三层 mask）+ `COL_Terrain` |
| `.../expressway.py` | `City_Expressway_Deck` / `_Parapet` / `_Piers` / `_Markings`、`City_Gantry_Piers` |
| `.../city.py` | `City_Blocks`（九宫 + 4 个街角 quarter-disc 切角）/ `City_Park_Pads` / `City_Markings` / `City_Bldg`（13 原型、5 点避让）/ `TokyoTower` / `Skytree` / `City_Station` / `City_Skyline` |
| `.../props.py` | `City_Lamp`（712）/ `City_Signal`（138）/ `City_Vending`（58） |
| `.../flora.py` | `Tree` / `Pine` / `Shrub` / `Grass`（4 个公园） |
| `.../scene_setup.py` | 6 台 `Cam_*`、`Tokyo_World`、月光 `Sun`（energy 0.32）、`setup_render(exposure=0.7)` |
| `.../build.py` | 编排 + `--save`（`.blend` / `track_centerline.json` / `.route.json` / `.glb`） |
| `.../verify.py` | 41 项验收（`make map-check MAP=tokyo`） |
| `.../inventory.py` | `objects.json`（`make map-inventory MAP=tokyo`） |

## 共享库 / Godot 侧改动（本轮新增，向后兼容）

- `source/maps/lib/palette.py`：新增 `Terrain_City_Road` / `_Pave` / `_Park`、`City_*` 非发光与 21 个自发光材质；`NAME_PREFIXES` 加 `City`（`Terrain_City_*` 走已有的 `Terrain` 前缀）。
- `source/maps/tokyo/scripts/layout.py`：`route_fillets()`（返回路线圆角表，`_route_polyline` 改为调它）—— 城市图用它切街块圆角；其它地图不调用。
- `scripts/game/car_specs.gd`：`TRACKS["tokyo"]`（`weathers` = `night` / `sunset` / `dawn` / `overcast`，默认 `night`；`glow` 2.4；`art_spot2 = "high"`、`art_views` 机位微调）、`TRACK_ORDER` 追加 `tokyo`；通用 `night` 档加冷蓝 `ambient_color` (0.32, 0.38, 0.54) × `ambient` 1.05、月光 0.65、曝光 1.32、`headlight` 6.0，`sunset` / `dawn` / `overcast` 加 `headlight` 2.0–2.2；`WEATHER_ENV_KEYS` 加 `ambient_color` / `headlight`。
- `scripts/game/session.gd`：`_build_environment()` 支持 `ambient_color`（给了就切 `AMBIENT_SOURCE_COLOR`），建车灯时把 `headlight` 倍率传给 `CarLights.build`。
- `scripts/game/car_lights.gd`：`beam_scale`（`SPOT_ENERGY` × 天气倍率）；前照灯光锥改 range 60 / angle 32 / attenuation 0.65 / 俯角 3.5°（夜间照到 30–50 m 外路面）。
- `scripts/game/map_materials.gd`：`TERRAIN_CITY_LAYERS` / `TERRAIN_CITY_UNIFORMS` + `apply()` 的 `Terrain_City` 分支；`MATERIALS` 加 11 条（3 地形 + 8 城市混凝土）；`NOISE` 加 9 条；`LAMPS` 加 21 条；`WET` 加 6 条。
- `tools/test_model_map.gd`：`terrain_families` 加 `Terrain_City`。
- `tools/capture_map_art.gd`：`TRACKS[<id>]["art_spot2"]`（`"high"` 强制第 2 张拍最高段）与 `art_views`（按机位名覆盖 `side` / `height` 等）；闭环图的起终点机位改读 `route.json` 的 `start.s`（atoll / alpine 是 0，与旧行为一致；tokyo 是 70 m）。
- `locales/{zh_CN,en,ja}.json`：`map.tokyo.name`。
