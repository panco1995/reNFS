# tokyo 地图物体清单

数据来源：`make map-inventory MAP=tokyo`（`source/maps/tokyo/scripts/inventory.py` 读 `tokyo.blend` 生成同目录 `objects.json`）。下面是人读版，按「赛道与碰撞 / 标牌门架 / 高架首都高速 / 城市街区与地标 / 街景与街具 / 植被 / 地形与天空 / 预览」分组，并标出生成代码与复用情况。

第四张地图：**东京城市 · 闭环赛道**（街头路网 + 高架首都高速）。4.7 km 的环线沿 140 m 街网走一段街面，再由 R140 上匝道爬上 z = 11 m 的高架，沿高架南下绕大弯回到街面下匝道。**街面路线两侧有可见护栏**（`City_RaceBarrier`：混凝土基座 + 红白交替板条 + 钢顶盖，正好压在隐形碰撞条 `COL_Barrier` 的线上；高架段用 `City_Expressway_Parapet` 混凝土护墙，`bar_off` 在高架收窄到 6.2 m 藏在护墙内侧），没有维修区 / 发车格 / 轮胎墙 / 水面 / 珊瑚 / 鱼群 / 隧道。楼房和街道很多，灯光多（25 个自发光材质做窗带亮 / 暗档 + 电视蓝光 / 霓虹 / 路灯 / 信号灯 / 障碍灯 / 地标灯带 / 屋顶屏）。**楼房窗格不再是实体发光盒**：每扇窗是贴在墙面上的一片 quad（UV 记窗格标记与窗高、顶点色记 `seed / 室内样式 / 上下渐变`），窗内的灯光图案由 Godot `building_window.gdshader` 程序化算出来；关灯的窗格放暗玻璃 `City_Window_Dark`，白天靠 `day` 天气档（`weather_over`）与玻璃反光看，不再是一面面亮斑或空洞。

关键差异（相对 atoll / alpine / cliff）：

| 项 | tokyo | 说明 |
| --- | --- | --- |
| 路线拓扑 | **闭环**（`closed=true`） | 中心线 cyclic；`route.json` 没有 `finish` |
| 起点线位置 | s = 70 m（`i_start = 35`） | 接缝在 s = 0 的路段中点；车出生在 s = 62 m（起点线后方 8 m） |
| 高程 | z **0 – 11 m** | 街面 z = 0，高架面 z = 11 m（`ELEV_Z`）；上匝道 1 段上升 10.8 m、下匝道 1 段下降 10.85 m（坡度 ±5 %） |
| 护栏 | **街面可见红白护栏** | `barriers.py::build_race_barriers` → `City_RaceBarrier`（`Barriers` 集合），与 `COL_Barrier` 同线（`bar_off` 7.4 m + 街角 0.6 m）；高架段不铺，用 `City_Expressway_Parapet` |
| 发车格 | 无 | `build_markings(grid=False)` 只出 `Track_StartLine`；城市标线另在 `City_Markings` |
| 地形第三层 | `Terrain_City_Road` / `_Pave` / `_Park` | 复用 `terrain_alpine.gdshader`，Godot 材质族 `Terrain_City`（`MapMaterials.TERRAIN_CITY_LAYERS`） |
| 天空 | 不挂 HDRI，默认 `night` | 程序化天空：夜 = 深蓝夜空 + 浅色地平线渐变；`day` = 地图级 `weather_over` 写的晴天渐变（见下） |
| 街面以外 | **外圈环带** | 街网外 60 m 宽人行道垫板环带 `City_Outer_Pads` + 74 栋外圈建筑 `City_OuterBldg_*`（复用 19 套原型 mesh），网格外地形改为公园深绿带 |

## 总览

| 项 | 数值 |
| --- | --- |
| 对象总数 | **6746** = 可见网格 6734 + 碰撞 `COL_*` 4 + 曲线 1（`Track_Centerline`）+ 灯 1（`Sun`）+ 相机 6（`Cam_*`） |
| 共享 mesh 数 / 唯一三角 | **138** 个非碰撞 mesh / **730,172** tri |
| 实例化三角（含重复摆放） | **4,346,800** tri（验收预算上限 5,000,000，占 86.9 %） |
| 碰撞三角（`COL_*`） | **143,626** tri |
| 材质（物体上真正用到的） | **80** 个，全部来自 `source/maps/lib/palette.py` |
| 家族（`objects.json` 的 `families`） | 56 |
| 顶层集合 | `Track` 10 · `Kerbs` 2 · `Barriers` 2 · `Signage` 59 · `Props` 5155 · `Vegetation` 1511 · `Water` 0 · `Sky` 7 |

路线与地形（`scripts/layout.py` / `build_manifest.json` / `verify_report.json`）：

| 项 | 数值 |
| --- | --- |
| 路线长度 | **4726.16 m**，2363 采样，ds 2.0 m |
| 路宽 / 内倾 | 12.0 m，内倾 ≤ 2.64°（弯道 2–4° 档，56 行 ≥ 2°） |
| 高程范围 | z **0 – 11.0 m**，高架段 1076 采样 / **2152.07 m**（37 %） |
| 纵向坡度 | **−5.50 % – +5.00 %**；1 段上坡（+10.8 m）+ 1 段下坡（−10.85 m） |
| 最小弯半径 | **22.0 m**（4 个 R22 街角圆角；另 4 个大圆角 R140 / R280 / R140 / R100） |
| 街网 | 140 m 正交格：x 线 9 条 `XS`（−560..560）、y 线 11 条 `YS`（−700..700）；街块 128 × 128 m 垫板（顶面 z = 0.22），街道宽 12 m |
| 顶点色 `masks` 均值 | R（街道沥青）0.108 / G（人行道）0.527 / B（公园）0.365，三层都归一化到 ~1 |
| 街道标线 | 中心虚线 1918 段 + 斑马线 3036 quad（`City_Markings` 共 4954 quads / 9908 tri） |
| 地形网格 | 397 × 465 顶点 / 183,744 quads（road 13,820 / pave 104,308 / park 65,616），z ∈ [−0.25, 0] m；4 m 细格 ±640 × ±780 m，外圈几何增长到 ±2.2 km |
| 碰撞地形 | `COL_Terrain` 8 m 步长 / 59,998 quads（119,996 tri） |

## 1. 赛道与碰撞

| 家族 | 对象 | 三角 | 集合 | 材质 | 生成 | 复用 |
| --- | ---: | ---: | --- | --- | --- | --- |
| `Track_Road` | 1 | 33,082 | Track | `Track_Asphalt` / `Track_Paint`（+ 未用槽 `Track_Deck_Planks` / `Timber_Dark`，见下） | `lib/track_kit.py::build_road` | 复用（`tr.deck` 全 False → 无桥面几何，材质槽由 kit 统一挂） |
| `Track_Kerbs` | 1 | 1,128 | Kerbs | `Kerb_Red` / `Kerb_White` | `track_kit.build_kerbs` | 复用（`ak = R(125)` → 98 个路缘采样，总长 196.0 m，铺在 R < 125 m 的弯道两侧） |
| `Track_StartLine` | 1 | 2 | Track | `Track_Paint` | `track_kit.build_markings(grid=False)` | 复用；纯白 0.45 m 全路宽横带，居中于 `tr.i_start`（s = 70 m），z +0.012 |
| `Track_Centerline` | 1 | 曲线 | Track | — | `track_kit.build_centerline` | 复用；cyclic 曲线，带 `length_m` / `road_width_m` |
| `COL_Road` | 1 | 4,726 | Track | — | `track_kit.build_collision` | 复用；碰撞组 `Road` |
| `COL_Shoulder` | 1 | 9,452 | Kerbs | — | `track_kit.build_collision` | 复用（路肩到碰撞墙之间） |
| `COL_Barrier` | 1 | 9,452 | Barriers | — | `track_kit.build_collision` | 复用（隐形碰撞墙，lat = `tr.bar_off`：街面 7.4 m + 街角 0.6 m；高架收窄到 6.2 m 藏进护墙内侧面 6.35 m） |
| `City_RaceBarrier` | 1 | 46,296 | Barriers | `City_Parapet`（基座）/ `City_Barrier_White` / `City_Barrier_Red`（板条）/ `City_Steel`（顶盖） | `tokyo/barriers.py::build_race_barriers` | **新**；沿街面采样（`~tr.elev`，双侧 2 run、总长 5148.2 m）扫出：1.4 m 宽混凝土基座（下沉 1.07 m 不悬空）+ 0.6 m 红白交替板条（每 2 采样 = 4 m 换色）+ 钢顶盖，路面以上总高 **1.04 m** |
| `COL_Terrain` | 1 | 119,996 | Props | — | `tokyo/terrain.py`（8 m 步长，59,998 quads） | 全城地面碰撞粗片（地面基本是平的，不需要 atoll 的 14 m 沙地片） |

> `COL_*` 都是 `hide_render=True` + 自定义属性 `collision=true`。
> `verify.py` 的 `city_visible_race_barriers` 断言 `Barriers` 集合只有 `COL_Barrier` + `City_RaceBarrier`、没有别的护栏家族（`Barrier_Guardrail` / `Parapet_Sea` / `RetainingWall` 之类）、四个材质齐全、街面双侧覆盖率 1.0、高架覆盖 0.0、护栏线与 `bar_off` 偏差 ≤ 0.5 m（实测 0.302 m）。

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
| `City_Expressway_Parapet` | 1 | 12,900 | `City_Parapet` | 两侧混凝土护墙：lat 6.35–6.85 m、高 0.85 m（高架段的可见边界；街面护栏在此不铺，`bar_off` 收窄到 6.2 m 藏进护墙内侧面） |
| `City_Expressway_Piers` | 1 | 2,088 | `City_Pier` | **58 根桥墩**：每 36 m 一根（`z > 2.2 m` 的高架采样），矩形墩身 + 盖梁 + 承台，落在街面 / 街块上 |
| `City_Expressway_Markings` | 1 | 5,016 | `Track_Paint` | 高架中心虚线（4 m 线 / 12 m 周期，按 run 索引跨 seam 连续）+ 匝道导流线 |
| `City_Gantry_Piers` | 1 | 288 | `City_Pier` | **6 座高架门架基柱**：高架段门架的支腿落在桥面两侧，用混凝土基柱而非钢立柱 |
| `City_Gantry_Piers`+`Sign_Gantry` | — | — | — | 高架段门架 = `CHECKPOINT_06..11`（6 座） |

> `verify.py` 的 `expressway_deck_parapets_piers` / `expressway_structures` 验桥面覆盖率 100 %、护墙 lat 6.34–6.85、护墙高 0.99（含 bank 波动）、桥墩 58 根落地、6 座门架基柱在桥面内侧。

## 4. 城市街区、楼房与地标（`city.py` 摆放 + `lib/city_kit.py` 原型）

| 家族 | 对象 | 三角 | 材质 | 说明 |
| --- | ---: | ---: | --- | --- |
| `City_Blocks` | 1 | 1,392 | `City_Pave` | **76** 个街块垫板（8 × 10 = 80 个街区 − 4 个公园；128 × 128 m，顶面 z = 0.22）：中心 + 4 边条 + 4 角格九宫分解；**4 个 R22 街角块**（(0,0) (0,8) (2,9) (3,9) 各切 1 角）被切掉四分之一圆角（保留半径 **13.6 m**、12 段扇面 + 弧墙，圆心在垫板角内 16 m）让弯道人行道不侵入街道 |
| `City_Park_Pads` | 1 | 48 | `City_Park_Ground` | 4 个公园街块（`PARK_BLOCKS`：(1,5) (5,1) (2,7) (6,8)）的草地垫板（比街块垫板低 0.02 m） |
| `City_Markings` | 1 | 9,908 | `Track_Paint` | 街道中心虚线（跳过离路线 ≤ 10 m 的街段）+ 路口斑马线（跳过离路线 ≤ 26 m 的路口），z = 0.012；`Track` 集合 |
| `City_Bldg` | **258** | 2,034,282 | `City_Concrete` / `_Dark` / `_Light`、`City_Glass` / `_Blue`、`City_Roof`、`City_Steel`、`City_Sign_Dark`、`City_Screen_Dark`、`City_Window_Dark` + 自发光 25 种（见材质表） | **19 套原型**（5 塔楼 `Tower_1..5` / 5 中层 `Mid_1..5` / 9 低层 `Low_1..9`）从 292 个地块里摆出 258 栋：**73 tower / 115 mid / 70 low**；跳过 14 个离路线太近、20 个空地块 |
| `City_Outer_Pads` | 1 | 48 | `City_Pave` | **外圈环带**：4 条 60 m 宽人行道垫板（x ∈ [−626,−566] / [566,626] 与 y ∈ [−766,−706] / [706,766]，顶面 z = 0.22），把街网最外圈街道的外侧包成实心城市边缘（外圈路灯 / 树 / 停放车 / 公交站都站在这上面） |
| `City_OuterBldg` | **74** | 481,956 | 同 `City_Bldg` | 外圈 94 个 52 × 52 m 地块里摆出 74 栋（13 tower / 30 mid / 31 low；5 个跳过路线、15 个空），**复用 `City_Bldg_*` 同 19 套原型 mesh**，全部在细地形矩形内、街网网格之外 |
| `TokyoTower` | 1 | 1,968 | `City_Tower_Red` / `_White` / `_Steel`、`City_Tower_Orange`（灯带）、`City_Beacon_Red`、`City_Concrete_Dark`、`City_Window_Warm` | 地标 1：红白格构塔（街区 (2,4)，z_max **134.08 m**） |
| `Skytree` | 1 | 716 | `City_Tower_Steel`、`City_Tower_Cyan`（灯带）、`City_Beacon_Red`、`City_Concrete_Dark`、`City_Window_Cool` | 地标 2：高塔（街区 (6,6)，z_max **173.28 m**） |
| `City_Station` | 1 | 724 | `City_Concrete` / `_Light` / `_Dark`、`City_Glass_Blue`、`City_Roof`、`City_Neon_Cyan/Green/Pink/White/Yellow`、`City_Screen_Cyan`、`City_Screen_Dark`、`City_Window_Cool/Warm` | 地标 3：主车站（街区 (0,3)，z_max **18.58 m**，站房 + 5 色霓虹招牌 + 屋顶屏） |
| `City_Skyline` | **156** | 47,264 | `City_Concrete_Dark`、`City_Glass` / `_Blue`、`City_Roof`、`City_Steel`、`City_Window_*`、`City_Beacon_Red` | 远景天际线剪影：3 套共享网格，160 m 间距撒在 1900 m 半径内（±25 m 抖动，实测 max_radius 1908 m）、且**只在细网格之外**（`verify`: inside_grid 0），给夜景一条城市轮廓线；**屋顶轮廓层次**（P2）：女儿墙一圈 0.9 × 1.7 m + 角部偏心设备间（边长 0.20 楼宽、4.5–6.5 m 高 + 压顶）+ 8 边水塔（半径 `min(2.4, max(1.4, 0.06·min(sx, sy)))`、高 4.2 m），冠顶按套号循环三式：`Mesh_1` 四坡收分台体（13 m）、`Mesh_2` X 向屋脊人字斜顶（11 m）、`Mesh_3` 两级收分（5 + 9 m），顶上端子块 + 桅杆 + 航空障碍灯；3 套网格 266 / 298 / 348 tri（原来各 ~160 tri 平顶盒） |

建筑原型细节（公共库 `source/maps/lib/city_kit.py`，tokyo 的 `city.py` 只做摆放）：每套原型由 `city_kit.podium`（2 层裙楼 + **每面 4–6 个独立橱窗开间**（暗卷帘 / 暗档 / 亮档随机，开间之间留 1.1 m 暗墙垛）+ 30 % 概率的霓虹店招 + 雨棚 + 霓虹檐口；**街面层立体化**：橱窗玻璃下沿从 1.0 m 降到 0.32 m 贴着人行道，每开间加两根钢门框竖梃（0.16 × 0.26 m）+ 中间分格竖梃（0.09 m）+ 玻璃上方卷帘盒（0.24 m 高、`bw + 0.26` 宽）+ 门口一道 0.12 m 高石台阶（外挑 0.42 m）；四道雨棚各加 2 根斜撑钢梁；入口雨棚加 2 根落地立柱；**檐口压顶线**：中灰下檐托板（外挑 0.29 m）+ 浅色挑板（外挑 0.5 m）+ 顶面一道深色压顶条（外挑 0.58 m），三层递进把裙楼顶部勾出轮廓）、`city_kit.banded_body`（四角角柱 1.5 m + **每层每面 12 / 18 个独立窗格**（`segs` 2→12、3→18），每格按本排 Markov 链取「暗 / 暗档 / 亮档 / 电视蓝光」；每层一道深色窗台阴影线 + 竖肋 `fins` + 每 4 层腰线 + 顶层光带）、`city_kit.punched_windows`（**凸窗带**：楼体箱体 + 四角角柱（早先只画窗不画楼体，白天会透出空洞，已补）+ 深色窗洞底板 + 窗格 + 每排窗台板 + **几何分层**：每窗上方挑出 0.24 m 窗楣（hood，`win_w + 0.46` × 0.16 m）、每排窗下方一道环绕四面挑出 0.30 m 的楼板腰线（`belt`，trim 色 = 楼体色浅一档 / 深楼体配浅色）与 `fins` 道通高壁柱（`fin_gaps` 取窗间墙垛、左右对称、自外向内成对，低层 6 套 1–3 道）；低层 `Low_4` 由 12 m 加到 14 m 出 **2 排窗**（原 1 排）；窗 1.6 × 1.45 m，pitch 3.5 m）、`city_kit.low_extras`（低层专属：每栋 2–3 台壁挂空调外机（0.95 × 0.40 × 0.64 m + 8 边风扇圆盘）藏在角柱旁的窗间墙带里、2 根角部落水管、55 % 概率屋顶招牌支架（3 根钢立柱 + 深色牌面 + 上下各一条霓虹包边））、`city_kit.balconies`、`city_kit.sign_stack`（竖向霓虹招牌堆叠）、`city_kit.roof`（女儿墙 + 带百叶的设备间 + 楼梯间 + 空调机组 + 水塔）拼成；**19 套 `City_Bldg_*` 原型**（5 塔 / 5 中 / **9 低**：`Low_7` 窄开间排屋 18 × 30 × 16 m、3 排小窗；`Low_8` 带阳台低层公寓 30 × 24 × 16 m；`Low_9` 退台三层 26 × 22 × 18 m，`setback` 上段收到 0.72 倍并留平台女儿墙）由 `city_kit.archetypes()` 一次出好（固定 seed 2026，重建同几何），tokyo 只负责选地块、旋转、缩放与避让。trim 几何只用 `g.box`、不消耗 rng，所以加不加 `belt` / `fins` 窗格亮暗与室内样式完全不变。

**窗格 = 贴墙 quad（不是实体发光盒）**：`city_kit.Geo.window()` 在墙面外 0.07 m（凸窗 0.11 m）放一片 2 三角 quad，UV.y > 0.5 标记「这是窗格 quad」并把 UV.x 当横向比例、UV.y 还原窗高，顶点色 `(seed, (style+0.5)/4, 上下渐变, 1)` 交给 Godot 的 `building_window.gdshader`（`Geo.mesh()` 强制 `to_mesh(force_uv=True, force_color=True)`，门禁 `test_model_map` 严检 COLOR_UV 两个通道都在）。窗格材质按 Markov 链的 `kind` 取：亮档 `City_Window_Warm/Cool/White`、暗档 `_Dim`、`City_Window_TV`，**关灯的窗格也放 `City_Window_Dark` 暗玻璃 quad**（白天幕墙是窗不是洞，夜里是深色反光玻璃）；室内样式（`city_kit.win_style()`）按「住宅 / 办公 / 店面」三套权重在 0 百叶 / 1 窗帘 / 2 天花灯 / 3 店面货架间随机（TV 固定 2），店招 / 橱窗开间（`city_kit.shop_bays`）与阳台门（`city_kit.balconies`）也是 quad。窗内的百叶条纹、窗帘褶皱、天花灯热点、店面货架、窗框 / 竖梃 / 横档、污渍、每窗亮度抖动全在 shader 里算（0 贴图）；地标（`TokyoTower` / `Skytree` / `City_Station`）与远景天际线（`City_Skyline`）是没有窗格 UV 的盒体 / 圆柱，shader 用局部坐标 fallback 出一层虚拟窗格（每 2.38 m 一格、层高 3.6 m）。每层楼「在住率」随机（空楼层整层黑），亮窗按排聚集而不是均匀棋盘格 —— 远看是一栋栋有明暗节奏的楼而不是整墙平板灯。

建筑避让（`city.py::build_buildings` / `build_outer`）：5 点足迹（中心 + 4 角，按 `sx + 2·bleed` 放宽，`bleed` = 2.6 塔楼 / 1.8 其它）批量距离校验 —— 街面路线 > **9.5 m**（`ROUTE_CLEAR`，实测最近 11.77 m）、高架路线 > **14.0 m**（`ELEV_CLEAR`，实测 14.81 m）；外圈建筑另有 11.35 m / 12.88 m；3 个地标街区先清空（`clear_r` 52 / 46 / 72 m）。

## 5. 街景与街具（`props.py`）

**全部**道具先过 `layout.pad_on(x, y)`（街块垫板减圆角切角，或外圈环带）与路线净空过滤（街面 `ROUTE_CLEAR_M = 9.0` m、高架 / 桥面 `ELEV_CLEAR_M = 8.2` m，停放车 `CAR_CLEAR_M = 12.0` m），再用 `Spacing(2.5)` 防重叠 —— 没有一件悬在裸地形或落在车道上。

| 家族 | 对象 | 三角 | 共享 mesh | 材质 | 说明 |
| --- | ---: | ---: | ---: | --- | --- |
| `City_Lamp` | **934** | 78,456 | 2 | `City_Steel` + `City_Lamp_Warm`（595）/ `City_Lamp_Cool`（339） | 暖钠灯 / 冷白 LED 两套：灯杆高 8.2 m、灯臂伸向路面 2.3 m；每条街块边 3 盏（`LAMP_OFFS` 26 / 70 / 114 m），侧向 8.2 m |
| `City_Signal` | **138** | 16,008 | 2 | `City_Steel` + `City_Sign_Dark` + `City_Signal_Red` / `City_Signal_Green` | 红 / 绿两套：5.2 m 杆 + 三灯箱（亮灯 + 遮阳罩），路口角上（侧向 8.2 / 7.6 m），跳过路线 < 16 m 的路口 |
| `City_Vending` | **90** | 4,320 | 3 | `City_Concrete_Light` + `City_Neon_Cyan/Pink/White` | 3 套原型：1.05 × 0.78 × 1.85 m 自动售货机，发光商品面板朝街，人行道上按 30 % 概率摆 |
| `City_StreetTree` | **647** | 533,128 | 2 | `Palm_Trunk` / `Tree_Leaf` | 行道树 2 套 `flora_kit.tree_mesh`（共享 mesh、不走公园 `Vegetation` 集合），侧向 9.25 m，Godot foliage shader 风吹 |
| `City_Pole` | **523** | 81,588 | 1 | `City_Concrete` / `City_Sign_Dark` / `City_Steel` | 9.2 m 混凝土电线杆 + 双横担 + 3 绝缘子 + 变压器 + 杆号牌 + 踏钉，侧向 9.6 m，每条街块边 3 根（20 / 66 / 112 m） |
| `City_Wires` | 1 | 17,820 | 1 | `City_Sign_Dark` | 495 跨高空电线（杆到杆悬链线，z 8.96–9.0 m，单网格） |
| `City_ParkedCar` | **934** | 123,288 | 7 | 7 色漆 `City_Car_White/Black/Silver/Red/Blue/Green/Taxi` + `City_Glass` + `City_Sign_Dark`（轮胎）+ `City_Barrier_Red`（尾灯） | 4.35 × 1.74 m 停放车，贴路缘停在赛道不走的路边（st z = `L.terrain` 高度），7 色随机、朝向随街道，离任何路线采样 ≥ 12 m |
| `City_BusStop` | **136** | 23,936 | 3 | `City_Concrete_Light` / `City_Steel` / `City_Sign_Dark` + `City_Neon_White` + `City_Screen_Cyan/Pink`（广告灯箱） | 3 套原型：带顶棚 + 长椅 + 发光广告灯箱的公交站，侧向 9.0 m（偏移 50 / 90 m 避开 70 m 处的路灯） |
| `City_Bench` | **156** | 7,488 | 1 | `City_Concrete_Light` / `City_Steel` | 街边长椅 |
| `City_Bin` | **397** | 14,292 | 1 | `City_Sign_Dark` / `City_Steel` | 路边垃圾桶 |
| `City_UtilityBox` | **341** | 20,460 | 1 | `City_Concrete_Dark` / `City_Furniture_Light` / `City_Sign_Dark` | 配电箱 / 邮筒一类街道箱体（带小灯牌） |
| `City_RoadSign` | **362** | 17,236 | 3 | `City_Steel` + `City_RoadSign_Blue/Green/Yellow` + `City_Barrier_White` | 3 套路牌（蓝 / 绿 / 黄底），杆 + 牌面朝路 |

验收（`verify.py`）：
- `city_street_props`：934 灯 + 138 信号灯 + 90 售货机全部 z = 0.22、街面净空 `street_clear_m = 7.6`、最近距路线 8.58 m；
- `city_props_on_sidewalk_pads`：全部 **3724** 个街面道具（灯 / 信号 / 售货机 / 树 / 电杆 / 公交站 / 四种小品）`off_pad = 0`（`layout.pad_on` 100 % 通过）、`max_z_dev = 0.03`、最近距路线 8.58 m；
- `city_street_life`：树 647 / 电杆 523 / 停放车 934 / 公交站 136 / 小品 1256、电线 17,820 tri、最近距街面路线 9.01 m、停放车 z ∈ [−0.12, 0]。

## 6. 植被（`Vegetation` 集合，`flora.py`）

| 家族 | 对象 | 三角 | 材质 | 说明 |
| --- | ---: | ---: | --- | --- |
| `Tree` | 128 | 130,048 | `Palm_Trunk`（阔叶树干复用）/ `Tree_Leaf` | 阔叶树 4 套源网格（`flora_kit.tree_mesh`），4 个公园里按 4 m `Spacing` 抖动网格撒 |
| `Pine` | 53 | 14,628 | `Pine_Trunk` / `Pine_Needle` | 针叶树 3 套（`flora_kit.conifer_mesh`） |
| `Shrub` | 330 | 80,040 | `Shrub_Stem` / `Shrub_Leaf` | 灌木 3 套（`flora_kit.shrub_mesh`），2.2 m 间距 |
| `Grass` | 1,000 | 56,000 | `Grass_Blade` | 草丛 3 套（`flora_kit.grass_mesh`），1.1 m 间距 |

全部在 4 个公园垫板内（`in_park_fraction = 1.0`，`min_dist_route_m = 149.85`，离赛道最远的一批），离路线 ≥ 3 m 内缩（`PARK_INSET`）。街边行道树另在 `City_StreetTree`（见第 5 节，`Props` 集合）。

## 7. 地形与天空

| 家族 | 对象 | 三角 | 集合 | 材质 | 生成 | 说明 |
| --- | ---: | ---: | --- | --- | --- | --- |
| `Terrain_City_Ground` | 1 | 367,488 | Props | `Terrain_City_Road` / `Terrain_City_Pave` / `Terrain_City_Park`（顶点色 `masks`：R 街道沥青 / G 人行道 / B 公园 / A 1） | `tokyo/terrain.py` | 街网垫板之间的 12 m 街道通道 + 外圈环带以外地面；街面路段向下挖 0.25 m 让路面缎带齐平，高架段不动地面；网格外是公园深绿带（`ing` margin 扩到 `OUTER_PAD_FROM + OUTER_PAD_W + 4`）；面材质按 mask 占优分配 13,820 / 104,308 / 65,616 quads |
| `Sun` | 1（LIGHT） | 0 | Sky | — | `scene_setup.py` | 预览用月光（energy 0.32、1.6° 柔边，导出时丢掉） |

夜景氛围：`scene_setup.py` 的 `Tokyo_World`（深蓝 `(0.030, 0.040, 0.080)`、strength 0.38）、`setup_render(exposure=0.7)`；6 台预览相机（`Sky` 集合，导出时丢掉）：`Cam_Start`（起点直道）/ `Cam_Express`（高架段）/ `Cam_Tower`（东京塔）/ `Cam_Street`（街景）/ `Cam_Aerial`（城市俯瞰）/ `Cam_Top`（正上正交 1900 m）。

## 材质清单（glb 内真正用到的 80 个）

| 组 | 材质 |
| --- | --- |
| 赛道 / 标线 | `Track_Asphalt`、`Track_Paint`、`Kerb_Red`、`Kerb_White`、`Track_Deck_Planks`、`Timber_Dark` |
| 地形 | `Terrain_City_Road`、`Terrain_City_Pave`、`Terrain_City_Park` |
| 城市构件（非发光） | `City_Concrete`、`City_Concrete_Dark`、`City_Concrete_Light`、`City_Pave`、`City_Park_Ground`、`City_Glass`、`City_Glass_Blue`、`City_Roof`、`City_Steel`、`City_Bridge`、`City_Parapet`、`City_Pier`、`City_Tower_Red`、`City_Tower_White`、`City_Tower_Steel`、`City_Sign_Dark`、`City_Screen_Dark`、`City_Furniture_Light`（街道箱体 / 灯牌）、`City_Window_Dark`（**本轮新增**：关灯窗格的暗玻璃，不发光，白天幕墙 / 夜里深色反光玻璃，Godot 侧走窗户 shader 的 `energy = 0`） |
| 街具扩件（**本轮新增**） | `City_Barrier_White` / `City_Barrier_Red`（赛道护栏板条）、`City_Car_White` / `_Black` / `_Silver` / `_Red` / `_Blue` / `_Green` / `_Taxi`（停放车 7 色）、`City_RoadSign_Blue` / `_Green` / `_Yellow`（路牌）；另 palette 里备了 `City_Barrier_Yellow`（本图未用） |
| 夜景自发光（25） | 窗带亮档 `City_Window_Warm` / `_Cool` / `_White`、暗档 `City_Window_Warm_Dim` / `_Cool_Dim` / `_White_Dim`（窗帘 / 百叶 / 远处房间）、`City_Window_TV`（电视 / 显示器蓝光）；霓虹 `City_Neon_Pink` / `_Cyan` / `_Yellow` / `_Red` / `_Green` / `_Purple` / `_Blue` / `_White`；路灯 `City_Lamp_Warm` / `_Cool`；信号灯 `City_Signal_Red` / `_Green`；障碍灯 `City_Beacon_Red`；地标灯带 `City_Tower_Orange` / `_Cyan`；屋顶屏 `City_Screen_Cyan` / `_Pink` / `_Amber`（glb 里 `emission_strength` 1.3–5.0）。其中 7 个 `City_Window_*` 灯光窗 + `City_Window_Dark` 共 8 个在 Godot 侧走 `building_window.gdshader` 程序化窗户材质（不再用标准发光材质，见下） |
| 车库 / 标牌 / 护栏件 | `Barrier_Steel`、`Sign_Banner_Blue`、`Sign_Banner_White`、`Sign_Banner_Back`、`Sign_Board_Black`、`Sign_Arrow_Yellow`、`Sign_Text_Black`、`Sign_StartLight` |
| 植被 | `Palm_Trunk`、`Tree_Leaf`、`Pine_Trunk`、`Pine_Needle`、`Shrub_Stem`、`Shrub_Leaf`、`Grass_Blade` |

> Godot 侧 `MapMaterials`（`scripts/game/map_materials.gd`）：
> - 地形三层走 `terrain_alpine.gdshader`，`TERRAIN_CITY_LAYERS` / `TERRAIN_CITY_UNIFORMS`（`Terrain_City_Pave` → `grass_*`、`Terrain_City_Road` → `rock_*`、`Terrain_City_Park` → `snow_*`，对应 `masks` 的 G / R / B 通道），材质族名 `Terrain_City`；
> - 9 个混凝土 / 沥青类走 `MATERIALS` 表三平面贴图（`Terrain_City_Road` `asphalt_04` 7 m、乘色 0.90 —— 比其它图路面 0.56 亮，夜景下才看得见沥青；其余 8 个 `concrete_wall_009` 2.6–6 m，`Terrain_City_Park` `aerial_grass_rock` 9 m）；
> - **23** 个玻璃 / 屋顶 / 钢构 / 招牌底板 + 护栏漆面 / 车漆 / 路牌 / 街道家具走 `NOISE` 表（粗糙度 + 法线噪声，部分覆盖 metallic）；
> - **8 个窗户材质**（7 个 `City_Window_*` 灯光窗 + `City_Window_Dark`）走 `WINDOW` 表 → `building_window.gdshader`（`WINDOW_SHADER`，程序化窗户：室内样式 0 百叶 / 1 窗帘 / 2 天花灯 / 3 店面货架、窗框 / 竖梃 / 横档、污渍、每窗亮度抖动 0.74–1.12、雨天 `wet`；发光色 / 能量取 `LAMPS`，`City_Window_Dark` 固定 `energy = 0`）；发光强度由 `apply()` 第 4 参 `window_glow` 线性收放（夜 1.0 / 日落 0.5 / 清晨 0.35 / 阴天 0.2 / 白天 0，来自 `CarSpecs` 环境键 `window_glow`）；白天 `window_glow = 0` 时只剩暗玻璃 + 百叶 / 窗帘 / 反光；
> - 25 个自发光件走 `LAMPS` 表，**能量在 Godot 侧压低**（窗带亮档 1.0–1.2 / 暗档 0.34–0.42 / TV 0.60、霓虹 2.1–2.4、路灯 3.4–3.8、信号 2.4–2.8、障碍灯 4.2）—— 曝光 1.35 下 ACES 不会把窗带冲成纯白，亮 / 暗档之间也拉开了层次（窗户材质的 `lit_color / energy` 也取这张表）；
> - **夜间外墙压暗** `NIGHT_DIM`：`City_Concrete` / `_Dark` / `City_Concrete_Light` / `City_Glass` / `City_Glass_Blue` / `City_Roof` 按 `window_glow` 线性乘暗（夜 0.34–0.55，白天 1.0 不压）—— 冷蓝环境光会把混凝土墙面染得比窗灯还亮，压暗后窗灯 / 霓虹才成为主体；路面 / 护栏 / 街具不受影响；
> - `WET` 表 **8** 个：`City_Concrete` / `_Dark` / `City_Pave` / `City_Parapet` / `City_Bridge` / `City_Pier` + `City_Barrier_White` / `City_Barrier_Red`（雨天变湿 + 水膜高光）；窗户材质雨天另把 `wet` uniform 打开；
> - glb 自带的 `emission` 不再生效（`LAMPS` / `WINDOW` 覆盖），改夜景亮度只改 `LAMPS` 表与天气的 `window_glow`；
>
> 天气与机位（`scripts/game/car_specs.gd` 的 `TRACKS["tokyo"]`）：
> - `weathers = night / sunset / dawn / overcast / day`，默认 `night`；新增 **`day` 白天档**：通用 `day` 不给天空参数（沿用地图自己的默认 env，而 tokyo 默认是夜色），所以 tokyo 用地图级 `weather_over.day` 写一套城市晴天（`sky_top` (0.20,0.42,0.78)、`sky_horizon` (0.74,0.84,0.92)、`sun_rot` (-52,-128,0)、`sun_color` (1.0,0.94,0.84)、`sun_energy` 1.55、`ambient` 0.55、`fog_density` 0.00020、`exposure` 0.95、`glow` 1.1、`headlight` 0.7、`rain_chance` 0、`window_glow` 0、`vfog_density` 0.004）；
> - `weather_over` 也压薄了 tokyo 各档的体积雾（通用档 0.012–0.016 是给海面 / 山地的，城市 100–300 m 内全是实心楼，会把楼群糊成蓝雾）：`night` 0.0016 / `sunset`·`dawn` 0.0022 / `overcast` 0.0020、`night` `fog_density` 0.00018；
> - `art_views.corner.side` 20 → 7 m（街面建筑净空 9.5 m，侧向机位必须收进走廊，否则白天实心楼会拍成一整面墙）。

## 没有的东西（`no_sea_beach_or_alpine_props` / `city_visible_race_barriers` 验过）

`Barrier_Guardrail` / `Parapet_Sea` / `RetainingWall` / `Delineator` / `Mirror`（其它图的护栏与路桩——tokyo 只有自己的 `City_RaceBarrier` + 高架 `City_Expressway_Parapet`）、`Pit_*`（维修区 / 发车格 / 轮胎墙）、`Villa_*`、`Boardwalk`、`Water_*`、`Fish_School_*`、`Coral_*`、`Shell_*`、`Reef_Rock`、`Track_Markings` / `Track_SlotNum_*`、`Tunnel_*`、`Prop_Chalet_*` / `Prop_Hay` / `Prop_Fence_*` / `Prop_Log` / `Prop_SignPost` / `Prop_SnowPole`、`Palm_*`（棕榈树，只借用了 `Palm_Trunk` 材质做阔叶树干）。

## 生成代码速查

| 脚本 | 产出 |
| --- | --- |
| `source/maps/tokyo/scripts/layout.py` | 路线（闭环 8 圆角）/ 街网 `XS` `YS` / 街块与公园 / 地标 / 高度场 `terrain_info` / 三层 mask `terrain_masks` / 高架段 `elev_samples` `elev_dist` / `route_fillets()`（圆角表：entry / exit / R / 转向 / 圆心 / corner）/ `corner_cuts()`（街角切角表，`city.py` 与 `pad_on` 共用）/ `outer_pad_rects()` + `outer_plots()` + `in_outer_pad()`（外圈环带与地块）/ **`pad_on(x, y)`**（道具是否真站在人行道垫板上：街块垫板减切角、或外圈环带）/ 常量 `PAD_CUT_DC = 16.0`、`PAD_CUT_R = 13.6`（≠ 街道圆角半径 `CORNER_R = 22.0`）、`OUTER_PAD_FROM = 6`、`OUTER_PAD_W = 60`、`OUTER_PLOT = 52`、`ELEV_Z0 = 0.30` |
| `.../track.py` | `Track_Road` / `_Kerbs` / `_StartLine` / `_Centerline`、13 座门架 + 标牌、碰撞 4 个（**街面护栏由 barriers.py 出**） |
| `.../barriers.py` | `City_RaceBarrier`（街面双侧红白护栏，贴 `tr.bar_off`；高架不铺）——薄 shim，只传材质 / `mask=~tr.elev` / `scale=L.SCALE` 给 `track_kit.build_race_barriers` |
| `.../terrain.py` | `Terrain_City_Ground`（三层 mask，外圈环带之外是公园深绿带）+ `COL_Terrain`（用 `blender_kit.grid_faces_mesh` / `grid_collision_sheet` + `math_kit.thin_axis` / `face_mean`） |
| `.../expressway.py` | `City_Expressway_Deck` / `_Parapet` / `_Piers` / `_Markings`、`City_Gantry_Piers` ——薄 shim，只传 `scale=L.SCALE` / `terrain=L.terrain` 给 `expressway_kit.build_expressway` |
| `.../city.py` | `City_Blocks`（九宫 + 4 个街角 quarter-disc 切角，`city_kit.pad_with_cuts`）/ `City_Park_Pads` / `City_Markings`（`city_kit.grid_street_markings`）/ `City_Bldg`（摆 `city_kit.archetypes()` 的 19 套原型，5 点避让 + `bleed`）/ `City_Outer_Pads` + `City_OuterBldg`（外圈环带 74 栋）/ `TokyoTower` / `Skytree` / `City_Station`（用 `city_kit.Geo` 搭）/ `City_Skyline`（`city_kit.skyline_meshes(rng)`） |
| `.../props.py` | `City_Lamp`（934）/ `City_Signal`（138）/ `City_Vending`（90）/ `City_StreetTree`（647）/ `City_Pole`（523）+ `City_Wires`（495 跨）/ `City_ParkedCar`（934）/ `City_BusStop`（136）/ `City_Bench`（156）/ `City_Bin`（397）/ `City_UtilityBox`（341）/ `City_RoadSign`（362）；10 套街具网格来自 `street_kit`，props 只留摆放 / 间距 / 避让 |
| `.../flora.py` | `Tree` / `Pine` / `Shrub` / `Grass`（4 个公园） |
| `.../scene_setup.py` | 6 台 `Cam_*`、`Tokyo_World`、月光 `Sun`（energy 0.32）、`setup_render(exposure=0.7)` |
| `.../build.py` | 编排（terrain → track → expressway → **race barriers** → city → props → flora → scene setup）+ `--save`（`.blend` / `track_centerline.json` / `.route.json` / `.glb`） |
| `.../verify.py` | 45 项验收（`make map-check MAP=tokyo`；含 `city_windows_uv_colour_contract` 窗户数据契约门禁） |
| `.../inventory.py` | `objects.json`（`make map-inventory MAP=tokyo`）——薄 shim，调 `inventory_kit.main` |

## 共享库 / Godot 侧改动

- `source/maps/lib/palette.py`：新增 `Terrain_City_Road` / `_Pave` / `_Park`、`City_*` 非发光与 25 个自发光材质（含窗暗档 3 个 + `City_Window_TV`）+ `City_Window_Dark`（非发光暗玻璃，`srgb=True`，Godot 侧走窗户 shader 的 `energy = 0`），另加 `City_Barrier_White/Red/Yellow`、`City_Car_White/Black/Silver/Red/Blue/Green/Taxi`、`City_RoadSign_Blue/Green/Yellow`、`City_Furniture_Light`；`NAME_PREFIXES` 加 `City`（`Terrain_City_*` 走已有的 `Terrain` 前缀）。
- `source/maps/lib/blender_kit.py`：`MB.add(..., colors=None)` 写逐顶点 RGBA（`colors` 缺省 = 全 1，长度不符直接 raise）；`MB.to_mesh(..., force_uv=False, force_color=False)` 强制写 `UVMap` 与 `Col`（FLOAT_COLOR / POINT）颜色层并设成 active / render（glb 导出成 COLOR_0）；`mesh_data(attrs=...)` 支持自定义顶点属性。
- `source/maps/lib/city_kit.py`（**新文件**，从 tokyo 的 `city.py` 抽出，行为不变 —— 重建后 `tokyo.glb` 与抽取前逐字节一致）：`Geo`（box / cyl / beam / add / quad / **window**（UV + 顶点色编码契约）/ mesh 强制 UV + Col）、窗格函数 `cell_window` / `win_style`、楼体零件 `banded_body` / `punched_windows` / `balcony_window` / `balconies` / `roof` / `antenna` / `blade` / `billboard` / `shop_bays` / `podium` / `sign_stack` / `low_extras`、`archetypes()`（19 套 `City_Bldg_*` 共享原型，seed 2026）、材质名常量 `WIN_MATS` / `WIN_TONES` / `WIN_TV` / `WIN_DARK` / `WIN_STYLE_*` / `WIN_STYLES_OFFICE` / `WIN_STYLES_HOME` / `NEON_MATS` / `SCREEN_MATS`；不依赖地图 `layout`，新地图 `import city_kit` 即可复用，摆放 / 避让仍由地图自己写。`tokyo/scripts/city.py` 只剩街块垫板 / 标线 / 地标 / 摆放 / 外圈 / 天际线。**后追加的街块小件**（行为不变，`tokyo.glb` 逐字节一致）：`pad_with_cuts(mb, b, cuts, z_top, z_bot, dc=16.0, r=13.6, nseg=12)`、`grid_street_markings(tr, xs, ys, ...)`、`skyline_meshes(rng, count=3, ...)`（屋顶女儿墙 / 设备间 / 水塔 + 三式斜顶冠，用 `taper_block` / `gable_block`）。
- `source/maps/lib/street_kit.py`（**新文件**，从 tokyo 的 `props.py` 抽出，行为不变）：10 套街具网格 `lamp_mesh` / `signal_mesh` / `vending_mesh` / `pole_mesh` / `car_mesh` / `bus_stop_mesh` / `bench_mesh` / `bin_mesh` / `utility_box_mesh` / `road_sign_mesh`（+ `LAMP_HEIGHT = 8.2`）；原点在底面中心、局部 -Y 是正面，材质名默认 `City_*`。
- `source/maps/lib/expressway_kit.py`（**新文件**，从 tokyo 的 `expressway.py` 抽出，行为不变）：`build_expressway(tr, scale=1.0, terrain=None, elev_mask=None, mats=None, names=None, checkpoints=None)` + 常量 `DECK_HALF` / `DECK_DEPTH` / `PARAPET_LAT` / `PARAPET_H` / `PIER_STEP_M`。
- `source/maps/lib/track_kit.py`：新增 `build_race_barriers(tr, mats, mask=None, name="RaceBarrier", coll="Barriers", scale=1.0, prof_lat=..., prof_dz=..., col_mat=..., stripe_cols=(3, 5), stripe_every=2)` + 默认截面常量 `BARRIER_PROF_LAT` / `BARRIER_PROF_DZ` / `BARRIER_COL_MAT` / `BARRIER_STRIPE_COLS`；tokyo 的 `barriers.py` 变薄 shim。
- `source/maps/lib/inventory_kit.py`（**新文件**）：4 图 `scripts/inventory.py` 收敛成 `inventory_kit.main(ROOT, "source/maps/<id>/scripts/inventory.py")` 一行 shim，写 `<map_dir>/objects.json`（`generated_by` 保持原脚本路径字符串），四图 `objects.json` 逐字节不变。
- `source/maps/lib/verify_kit.py`：新增 `check_build_contract(runner)`（集合 / 无 driver·动画·modifier·贴图 / 扁平材质 / 材质前缀 6 项，固定顺序一次发，取代 4 图 `verify.py` 里重复的公共块）、`check_collision_meshes(runner)`（4 个 `COL_*`）、`check_city_windows(runner)`（**新门禁** `city_windows_uv_colour_contract`：`City_Window_*` 材质的窗格 quad 必须守 UV + `Col` 契约，fallback 面 UV 全 0；tokyo 25 网格 / 8479 窗格 / 204 fallback，4 种室内样式；tokyo `verify.py` 44 → **45 项**，其余三图 verify_report 逐字节不变）。
- `source/maps/lib/math_kit.py` / `blender_kit.py`：新增 `min_dist` / `thin_axis` / `face_mean` 与 `grid_faces_mesh` / `grid_collision_sheet`；四图 `terrain.py` 改用它（atoll 只用 `thin_axis` + `face_mean`，碰撞面不去顶点保持原样）。
- `source/maps/tokyo/scripts/layout.py`：`route_fillets()`、`corner_cuts()`、`outer_pad_rects()` / `outer_plots()` / `in_outer_pad()` / `pad_on()`；`Track.bar_off` 的高架收窄改为 `smoothstep(0.04, ELEV_Z0, z)`（z ≥ 0.30 即高架 → 6.2 m）；`terrain_masks()` 的 `ing` margin 跟外圈环带走。
- `scripts/game/building_window.gdshader`（**新文件**）：建筑窗户程序化 shader —— 窗格 quad 用 `v_uv.y > 0.5` 识别，无 UV 的盒体 / 圆柱用局部坐标 fallback 虚拟窗格（0.42 格/m、层高 3.6 m）；4 种室内样式（0 百叶 / 1 窗帘 / 2 天花灯 / 3 店面货架）、窗框 / 竖梃 / 横档、污渍噪声、每窗亮度抖动（`hash` 0.74–1.12）；`EMISSION = lit_color * energy * glow * bvar * light * dirt`；白天（`glow = 0`）走 `albedo` 暗玻璃 + 一点室内透光、`roughness` 0.12→0.42；`wet` 雨天提高玻璃反光；uniform：`glass_color` / `lit_color` / `energy` / `glow` / `style_lock` / `tv_mix` / `base_roughness` / `wet`。
- `scripts/game/car_specs.gd`：`TRACKS["tokyo"]`（`weathers` = `night` / `sunset` / `dawn` / `overcast` / `day`，默认 `night`；`glow` 2.4；`window_glow` 1.0；`weather_over` 地图级按天气覆盖：`day` 晴天全套 + 各档压薄体积雾；`art_spot2 = "high"`、`art_views` 机位微调，`corner.side` 7 m）、`TRACK_ORDER` 追加 `tokyo`；通用 `WEATHERS` 每档加 `window_glow`（day 0 / dawn 0.35 / sunset 0.5 / overcast 0.2 / night 1.0），`night` 档加冷蓝 `ambient_color` (0.32, 0.38, 0.54) × `ambient` 1.05、月光 0.65、曝光 1.32、`headlight` 6.0，`sunset` / `dawn` / `overcast` 加 `headlight` 2.0–2.2；`WEATHER_ENV_KEYS` 加 `ambient_color` / `headlight` / `window_glow`；`weather_env()` 在「地图 ← 天气」之后再叠 `TRACKS[<id>]["weather_over"][<档>]`（同受 `WEATHER_ENV_KEYS` 过滤）。
- `scripts/game/session.gd`：`_build_environment()` 支持 `ambient_color`（给了就切 `AMBIENT_SOURCE_COLOR`），建车灯时把 `headlight` 倍率传给 `CarLights.build`；`_build_map_from_model()` 把合并后的 `window_glow` 传给 `MapMaterials.apply(model, water_cfg, rain, window_glow)`。
- `scripts/game/car_lights.gd`：`beam_scale`（`SPOT_ENERGY` × 天气倍率）；前照灯光锥改 range 60 / angle 32 / attenuation 0.65 / 俯角 3.5°（夜间照到 30–50 m 外路面）。
- `scripts/game/map_materials.gd`：`TERRAIN_CITY_LAYERS` / `TERRAIN_CITY_UNIFORMS` + `apply()` 的 `Terrain_City` 分支；`MATERIALS` 加 11 条（3 地形 + 8 城市混凝土）；`NOISE` 加 23 条（9 城市玻璃 / 钢构 / 底板 + 14 平衡栏漆面 / 车漆 / 路牌 / 家具）；`LAMPS` 加 25 条；`WET` 加 8 条；`WINDOW_SHADER` + `WINDOW` 表（8 个窗户材质）+ `_build_window_material()`；`NIGHT_DIM` 夜间外墙压暗；`apply()` 第 4 参 `window_glow`（雨天另给窗户材质设 `wet`）。
- `tools/test_model_map.gd`：`terrain_families` 加 `Terrain_City`；新增 `weather_over` 校验（档名在 `weathers` 列表里、键在 `WEATHER_ENV_KEYS` 里）、`window_glow` 0..1 校验（各 `WEATHERS` 档 + 默认天气合并结果）、窗户 shader 门禁（用到 `MapMaterials.WINDOW` 的材质必须是 `ShaderMaterial` 且 `glass_color / lit_color / energy / glow` 非空、`glow` 与合并后的 `window_glow` 一致）、窗网格数据通道门禁（带窗户材质的 mesh surface 必须有 `ARRAY_FORMAT_COLOR` + `ARRAY_FORMAT_TEX_UV`）。
- `tools/capture_map_art.gd`：`TRACKS[<id>]["art_spot2"]`（`"high"` 强制第 2 张拍最高段）与 `art_views`（按机位名覆盖 `side` / `height` 等）；闭环图的起终点机位改读 `route.json` 的 `start.s`（atoll / alpine 是 0，与旧行为一致；tokyo 是 70 m）；可选参数 `-- <map> [<weather> [<tag>]]`（指定天气 / 文件名后缀，如 `tokyo day _day` → `tokyo_shot_day_1..3.png`），拍摄前若本局下雨会重开最多 4 次保证干天可重现。
- `locales/{zh_CN,en,ja}.json`：`map.tokyo.name`。
