# cliff 地图物体清单

数据来源：`make map-inventory MAP=cliff`（`source/maps/cliff/scripts/inventory.py` 读 `cliff.blend` 生成同目录 `objects.json`）。下面是人读版，按「赛道与碰撞 / 标牌门架 / 护栏与石墙 / 布景道具 / 植被 / 地形与水面 / 预览」分组，并标出生成代码与复用情况。

第三张地图：**开放式（非闭环）盘山悬崖赛道**，悬崖外侧是海。路线是全新构造的（`scripts/layout.py`，纯 numpy，世界米坐标），两列蛇形绕岬角（西列东行爬升 → 顶连接 → 东列东行下降 → 终点直道折返西行）。海侧是石砌护墙 + 轮廓桩，山侧是 W 型钢护栏 + 低挡土墙；布景为灯塔 / 沿海石屋 / 观景台 / 凸面后视镜 / 海蚀柱与礁石。**没有**维修区 / 发车格 / 轮胎墙 / 隧道 / 珊瑚礁 / 栈桥 / 鱼群 / 泻湖（这些家族列在下面的「没有」里）。

关键差异（相对 atoll / alpine）：

| 项 | cliff | 说明 |
| --- | --- | --- |
| 路线拓扑 | **开放**（`closed=false`） | 中心线是**非 cyclic** 曲线；`route.json` 多一个 `finish` 字段（末采样点的门） |
| 起点线位置 | s = 30 m（`i_start = 15`） | 开放路线没有「绕回起点」，起点线前面留 30 m 引道；车出生在 s = 22 m（起点线后方 8 m） |
| 桥段 / 发车格 | 无 | `tr.deck` 全 False → 无 `Track_Deck_Planks` 用到的桥面；`build_markings(grid=False)` 只出起跑 / 终点横带 |
| 海面 | 只有 `Water_Ocean` | `water_kit.build_water(materials=["Water_Ocean"])` 单材质，无 `Water_Lagoon` |
| 地形第三层 | `Terrain_DryGrass` | 走 `terrain_alpine.gdshader` 的第三槽（shader uniform 名仍是 `snow_*`，Godot 材质族 `Terrain_Cliff`） |

## 总览

| 项 | 数值 |
| --- | --- |
| 对象总数 | **8484** = 网格 8476（可见 8472 + 碰撞 `COL_*` 4）+ 曲线 1（`Track_Centerline`）+ 灯 1（`Sun`）+ 相机 6（`Cam_*`） |
| 共享 mesh 数 / 唯一三角 | **132** 个非碰撞 mesh / **618,174** tri |
| 实例化三角（含重复摆放） | **1,768,392** tri（验收预算上限 5,000,000） |
| 碰撞三角（`COL_*`） | **165,806** tri |
| 材质（物体上真正用到的） | **45** 个，全部来自 `source/maps/lib/palette.py` |
| 家族（`objects.json` 的 `families`） | 40 |
| 顶层集合 | `Track` 5 · `Kerbs` 2 · `Barriers` 5 · `Signage` 95 · `Props` 475 · `Vegetation` 7894 · `Water` 1 · `Sky` 7 |

路线与地形（`scripts/layout.py` / `build_manifest.json` / `verify_report.json`）：

| 项 | 数值 |
| --- | --- |
| 路线长度 | **4834.31 m**，2418 采样，ds 2.0 m |
| 路宽 / 内倾 | 12.0 m，内倾 ≤ 4.0° |
| 中点高程范围 | z **43.5 – 146.6 m**（relief 103.1 m） |
| 纵向坡度 | **−9.35 % – +8.23 %**；\|g\| > 5 % 占 50 %，\|g\| > 10 % 占 0 % |
| 上坡 / 下坡 | 2 段上坡（+51.6 / +52.0 m）+ 4 段下坡（−0.7 / −48.2 / −47.8 / −0.9 m） |
| 最小弯半径 | **15.0 m**（`min_radius` 15.037），15 个检出的弯（R < 100 m）里 12 个 R < 25 m，7 个 15 m 级发卡弯 |
| 路缘总长 | 772 m（`ak = R(125)`） |
| 中心线包围盒 | x ∈ [−551.8, 547.5]、y ∈ [−597.1, −205.3]（设计坐标） |
| 非局部最近中心线间距 | 42.1 m（蛇形两列之间，无自交） |
| 地形网格 | 544 × 347 顶点 / 187,878 quads，z ∈ [−29.7, 543.0] m；3 m 细格 ±640 m × (−800..−120) 外圈几何增长（1.07）到 ±2.8 km |
| 海面 | z = 0 平面，129 × 72 / 15,094 quads（+ 1 个加密矩形），范围 ±3.2 km |

## 1. 赛道与碰撞

| 家族 | 对象 | 三角 | 集合 | 材质 | 生成 | 复用 |
| --- | ---: | ---: | --- | --- | --- | --- |
| `Track_Road` | 1 | 33,838 | Track | `Track_Asphalt` / `Track_Paint`（+ 未用槽 `Track_Deck_Planks` / `Timber_Dark`，见下） | `lib/track_kit.py::build_road` | 复用（`tr.deck` 全 False → 桥段几何为空，材质槽由 kit 统一挂） |
| `Track_Kerbs` | 1 | 4,440 | Kerbs | `Kerb_Red` / `Kerb_White` | `track_kit.build_kerbs` | 复用（`ak = R(125)`） |
| `Track_StartLine` | 1 | 2 | Track | `Track_Paint` | `track_kit.build_markings(grid=False)` | 复用；纯白 0.45 m 全路宽横带，居中于 `tr.i_start`（s = 30 m） |
| `Track_FinishLine` | 1 | 2 | Track | `Track_Paint` | `track_kit.build_markings(grid=False)`（**新增 open 分支**） | 开放路线专用：终点横带占 `[n−1−band/ds, n−1]`，末端正好落在最后一个采样点（`FINISH` 门架上） |
| `Track_Centerline` | 1 | 曲线 | Track | — | `track_kit.build_centerline` | 复用；**非 cyclic** 曲线，带 `length_m` / `road_width_m` |
| `Barrier_Guardrail` | 1 | 33,740 | Barriers | `Barrier_Steel` | `track_kit.build_guardrails(side_masks=...)` | 复用 + 新参数：**只铺山侧**（`side_masks={+1: sea<0, -1: sea>0}`，逐采样判断哪边是山）；全段 8 run |
| `Barrier_Guardrail_Posts` | 1 | 14,544 | Barriers | `Barrier_Steel` | `track_kit.build_guardrails` | 同上（**1212** 根立柱，`runs(..., closed=False)`） |
| `COL_Road` | 1 | 4,834 | Track | — | `track_kit.build_collision` | 复用（open 不闭合）；碰撞组 `Road` |
| `COL_Shoulder` | 1 | 9,668 | Kerbs | — | `track_kit.build_collision` | 复用（装饰路肩到护栏 / 护墙之间） |
| `COL_Barrier` | 1 | 9,668 | Barriers | — | `track_kit.build_collision` | 复用（护栏 / 石墙竖直面）；开放路线不封口（`closed=not is_open(tr)`） |
| `COL_Terrain` | 1 | 141,636 | Props | — | `cliff/terrain.py`（6 m 步长，70,818 quads） | 全网格碰撞（悬崖坡太陡，不能用 atoll 的 14 m 沙地片）；无隧道走廊裁剪 |

> `COL_*` 都是 `hide_render=True` + 自定义属性 `collision=true`。
> 开放路线的中心线在 `f == n−1` 不再回绕（`track_kit.frame()` 的 open 分支用 `clip(floor, 0, n−2)` + `t = f − i0`），所以终点横带 / `FINISH` 门架 / `COL_*` 的末端正好落在最后采样点上，不会绕回起点。

## 2. 标牌与门架

| 家族 | 对象 | 三角 | 集合 | 材质 | 生成 | 复用 |
| --- | ---: | ---: | --- | --- | --- | --- |
| `Sign_Gantry` | 14（`START_FINISH` + `CHECKPOINT_01..12` + **`FINISH`**） | 32,876 | Signage | `Barrier_Steel` | `lib/track_kit.py::build_gantry` | 复用 + open 分支（`build_signage` 在 `n−1−8/ds` 处额外加 `Sign_Gantry_FINISH`） |
| `Sign_Gantry_Banner` | 14 | 35,840 | Signage | `Sign_Banner_Blue` / `Sign_Banner_White` / `Sign_Banner_Back` | `build_gantry` | 复用；满幅蓝白棋格（无文字），Godot `banner.gdshader` 布面风吹 |
| `Sign_Gantry_Hang` | 14 | 1,512 | Signage | `Barrier_Steel` | `build_gantry` | 复用（9 条吊带） |
| `Sign_Board_Frames` | 1 | 2,388 | Signage | `Barrier_Steel` / `Sign_Banner_White` | `build_signage` | 复用（距离牌框架） |
| `Sign_Dist` | 45 | 2,820 | Signage | `Sign_Text_Black` | `build_signage` + `_text`（文字已转 mesh） | 复用；open 时跳过 `f < 0.5` 的距离牌（起点前没有可测距离） |
| `Sign_Arrow_Boards` | 1 | 320 | Signage | `Sign_Board_Black` / `Sign_Arrow_Yellow` | `build_signage` | 复用（**32** 块弯道箭头牌） |
| `Sign_StartLight_01..05` | 5 | 380 | Signage | `Sign_StartLight` | `build_gantry(start=True)` | 复用；Godot `start_lights.gd` 按节点名点亮 |
| `Sign_StartLight_Housing` | 1 | 12 | Signage | `Sign_Board_Black` | 同上 | 复用 |

## 3. 护栏与石墙（`Barriers` 集合）

| 家族 | 对象 | 三角 | 材质 | 生成 | 说明 |
| --- | ---: | ---: | --- | --- | --- |
| `Barrier_Guardrail` / `_Posts` | 2 | 48,284 | `Barrier_Steel` | `track_kit.build_guardrails(side_masks=...)` | **仅山侧** W 型护栏 + 每 2 采样一根立柱 |
| `Parapet_Sea` | 1 | 24,100 | `Prop_Stone_Parapet` | `cliff/scenery.py`（`track_kit.Rib`） | **海侧**连续石砌护墙：0.92 m 墙身 + 压顶，全路线 8 run（按 `sea_sign(tr)` 判边） |
| `RetainingWall` | 1 | 14,460 | `Prop_Stone_Wall` | `cliff/scenery.py`（`track_kit.Rib`） | **山侧**低石挡土墙，紧贴护栏外侧，全路线 8 run |

> 海侧为什么不是钢护栏：悬崖图海侧用石护墙（护栏会被海风锈蚀，也挡不住视线）；`verify.py` 的 `cliff_barriers_set` 白名单 = 这 5 个对象，`guardrails_mountain_side_only` / `stone_parapet_seaward_full_length` / `retaining_wall_mountain_side` 三项分别验左右侧。

## 4. 布景道具

| 家族 | 对象 | 三角 | 材质 | 生成 | 说明 |
| --- | ---: | ---: | --- | --- | --- |
| `Lighthouse` | 1 | 680 | `Prop_Lighthouse_White` / `_Red` / `_Stone` / `_Lantern`（自发光 8.0） | `scenery.py::lighthouse_data` | 岬角水线处 (0, −623.8) 基座 z = 22.3；高 30.2 m，5 段红白条纹塔身 + 石基座 + 观景环 + 灯室 + 8 根窗棂 + 红锥顶 + 门 / 2 窗；Godot `MapMaterials.LAMPS` 给灯室发光（energy 6.0） |
| `CoastHouse`（`CoastHouse_0..2`） | 3 | 822 | `Prop_CoastHouse_Wall` / `_Roof` / `_Door` / `_Glass` + `Prop_Chalet_Stone`（石基复用） | `scenery.py::coast_house_data`（2 套源网格：A 7.2×5.2 m / B 5.8×4.6 m） | 白墙 + 陶瓦双坡屋顶的海边石屋，摆在路侧净空外的台地上（`HOUSE_S` 首选 s = 520 / 1520 / 2620 / 3520 各搜 ±110 m、`lat_off` 15..48 m，要求坡度 < 0.40、台地 8 点高差 ≤ 1.7 m、相互间距 ≥ 180 m），正立面临路；实际落位 **3 栋**（第 4 个首选点找不到合格台地）：(−188.5, −486.7, 88.0) / (71.1, −314.4, 148.4) / (286.4, −372.2, 100.4)；最近距中心线 26.5 m |
| `Lookout` | 1 | 344 | `Prop_Lookout_Deck` / `_Rail` / `_Scope` | `scenery.py::lookout_data` | 最高垭口 (−375.6, −279.6, z = 146.6，s ≈ 2262 m，距路 21.4 m) 的观海平台：4.6 × 8.2 m 木甲板 + 石基座 + 三面栏杆 + 投币望远镜 + 信息牌，+X 朝海 |
| `Mirror`（`Mirror_00..13`） | 14 | 2,632 | `Prop_Mirror_Post` / `_Frame` / `_Glass` | `scenery.py::mirror_data` | 凸面后视镜：镀锌立柱 + 橙色镜壳 + 凸面镜片 + 雨檐，装在 **14 段最急弯**（`MIRROR_THR = 1/30`，覆盖 14 个 15 m 级发卡弯，最大偏角 10.1 m），镜面朝驶来车手 |
| `Delineator`（`Delineator_000..193`） | 194 | 6,984 | `Prop_Delineator_White` / `_Red` | `scenery.py::delineator_data` | 轮廓桩：白色桩身 + 红带 + 红色反光片，沿石护墙顶每 24 m 一根 |
| `CoastRock`（`CoastRock_000..259`） | 260 | 137,280 | `Rock_Coast` | `cliff/props.py`（`reef_kit.rock_mesh`，5 套源网格） | 四类：海蚀柱 `stack` 22（海面下 8..60 m，xy 压扁 z 拉长）、湿礁 `skerry` 26（半沉水线）、路侧巨石 `verge` 110（山侧护栏外）、坡面巨石 `slope` 102（台地 / 上坡）；其中 48 块泡在水里 |

## 5. 植被（`Vegetation` 集合）

| 家族 | 对象 | 三角 | 材质 | 说明 |
| --- | ---: | ---: | --- | --- |
| `Pine`（`Pine_000..1499`） | 1500 | 414,000 | `Pine_Trunk` / `Pine_Needle` | 针叶树（4 套源网格，`flora_kit.conifer_mesh`）：`grove()` 噪声分林带，树线 `TREE_LINE = 285` m、海拔下限 `LAND_MIN_Z = 12` m（崖壁不长树）；Godot 走 foliage shader |
| `Tree`（`Tree_000..059`） | 60 | 60,960 | `Palm_Trunk` / `Tree_Leaf` | 阔叶树（4 套，`flora_kit.tree_mesh`），林缘小树丛 |
| `Shrub`（`Shrub_0..799`） | 800 | 227,568 | `Shrub_Stem` / `Shrub_Leaf` | 灌木（4 套，`flora_kit.shrub_mesh`），林缘 + 路侧带 |
| `Grass`（`Grass_0..5533`） | 5534 | 309,904 | `Grass_Blade` | 草丛（4 套，`flora_kit.grass_mesh`）：路侧带 `verge` 2600 + 草甸 `meadow` 2934（`drift()` 漂移斑块） |

全部 16 个植被源 mesh 都带顶点色 `Wind`（R 摆动 / G 高度）与叶卡 UV；`verify` 的 `wind_weights_are_vertex_colours` 验 16/16。

## 6. 地形与水面

| 家族 | 对象 | 三角 | 集合 | 材质 | 生成 | 说明 |
| --- | ---: | ---: | --- | --- | --- | --- |
| `Terrain_Coast_Range` | 1 | 375,756 | Props | `Terrain_Grass` / `Terrain_Rock` / `Terrain_DryGrass`（顶点色 `masks`：R 裸岩 / G 草甸 / B 干草 / A 1） | `cliff/terrain.py` | 3 m 细格 ±640 m × (−800..−120) 外圈几何增长到 ±2.8 km；面材质按 mask 占优分配：草 31,878 / 岩 90,499 / 干草 65,501 quads |
| `Water_Surface` | 1 | 30,188 | Water | `Water_Ocean`（**唯一**） | `cliff/water.py` → `water_kit.build_water(materials=["Water_Ocean"])` | z = 0 平面；`detail` 加密带 7 m 格（±620 m × −700..−400 m），顶点色 `Wave` = `smoothstep(0, 18, −terrain_base)`（浅水 / 干侧恒 0，浪不会拍进崖脚） |

地形剖面（`layout.profile_e` / `terrain_base`）：海岸线 `v = 0` 以南是台地式海崖，路廊按 `layout` 的高程剖面整平（`terrain at centreline h − z = −0.20 ± 0.20`），海侧一路降到海底（z < 0，被 z = 0 水面盖住）；无隧道，所以网格是完整矩形、`COL_Terrain` 不裁走廊。

## 7. 预览相机（`Sky` 集合，导出时丢掉）

| 对象 | 用途 |
| --- | --- |
| `Cam_Start` | 起点线 / 起跑直道 |
| `Cam_Climb` | 西列爬升段 |
| `Cam_Hairpin` | 发卡弯组 |
| `Cam_Lookout` | 最高垭口观景台 |
| `Cam_Aerial` | 俯瞰蛇形双列 |
| `Cam_Top` | 顶连接段 |

## 没有的东西（`no_beach_or_atoll_props` 验过）

`Fish_School_*`、`Coral_*`、`Reef_*`、`Shell_*`、`Pit_*`、`Villa_*`、`Boardwalk`、`Water_Lagoon`、`Track_Deck_Planks`（几何）、`Track_Markings` / `Track_SlotNum_*`（发车格）、`Tunnel_*`、`Prop_Chalet_*`（除石基复用 `Prop_Chalet_Stone`）、`Prop_Hay` / `Prop_Fence_*` / `Prop_Log` / `Prop_SignPost` / `Prop_SnowPole`。

## 材质清单（glb 内真正用到的 45 个）

| 组 | 材质 |
| --- | --- |
| 赛道 | `Track_Asphalt`、`Track_Paint`、`Kerb_Red`、`Kerb_White`、`Track_Deck_Planks`、`Timber_Dark` |
| 地形 | `Terrain_Grass`、`Terrain_Rock`、`Terrain_DryGrass`（**新**） |
| 水面 | `Water_Ocean` |
| 护栏 | `Barrier_Steel` |
| 标牌 | `Sign_Banner_Blue`、`Sign_Banner_White`、`Sign_Banner_Back`、`Sign_Board_Black`、`Sign_Arrow_Yellow`、`Sign_Text_Black`、`Sign_StartLight` |
| 石墙 / 石屋 / 灯塔 / 观景台 | `Prop_Stone_Parapet`、`Prop_Stone_Wall`、`Prop_Chalet_Stone`、`Prop_CoastHouse_Wall`、`Prop_CoastHouse_Roof`、`Prop_CoastHouse_Door`、`Prop_CoastHouse_Glass`、`Prop_Lighthouse_White`、`Prop_Lighthouse_Red`、`Prop_Lighthouse_Stone`、`Prop_Lighthouse_Lantern`、`Prop_Lookout_Deck`、`Prop_Lookout_Rail`、`Prop_Lookout_Scope` |
| 道路家具 | `Prop_Mirror_Post`、`Prop_Mirror_Frame`、`Prop_Mirror_Glass`、`Prop_Delineator_White`、`Prop_Delineator_Red` |
| 岩石 | `Rock_Coast`（**新**） |
| 植被 | `Pine_Trunk`、`Pine_Needle`、`Palm_Trunk`、`Tree_Leaf`、`Shrub_Stem`、`Shrub_Leaf`、`Grass_Blade` |

> Godot 侧 `MapMaterials.MATERIALS` 给其中 10 个材质配了 PBR 贴图（`Terrain_DryGrass`、`Rock_Coast`、`Prop_Stone_Parapet`、`Prop_Stone_Wall`、`Prop_CoastHouse_Wall/Roof`、`Prop_Lookout_Deck`、`Prop_Lighthouse_White/Red/Stone`），`Prop_Lighthouse_Lantern` 走 `LAMPS`；其余 `Prop_*` 仍是 glb 平色（设计 sRGB 色在 `palette.py` 按 `srgb=True` 转线性写入）。地形三层走 `MAP_MATERIALS` 的 `TERRAIN_CLIFF_LAYERS` / `TERRAIN_CLIFF_UNIFORMS`（第三层 `Terrain_DryGrass` 接 shader 的 `snow_*` 槽）。

## 生成代码速查

| 脚本 | 产出 |
| --- | --- |
| `source/maps/cliff/scripts/layout.py` | 路线（开放盘山）/ 高度场 / 海岸线 `shore_v` / `sea_sign` / 净空 `CLEAR_ZONES` / `SPAWN_BACK_M` |
| `.../track.py` | `Track_Road` / `_Kerbs` / `_StartLine` / `_FinishLine` / `_Centerline`、山侧护栏、门架 14 座、标牌、碰撞 4 个 |
| `.../terrain.py` | `Terrain_Coast_Range` + `COL_Terrain` |
| `.../water.py` | `Water_Surface`（`Water_Ocean` 单材质 + `Wave` 权重） |
| `.../scenery.py` | `Parapet_Sea` / `RetainingWall` / `Delineator` / `Mirror` / `Lighthouse` / `CoastHouse` / `Lookout` |
| `.../props.py` | `CoastRock`（四桶 260 块） |
| `.../flora.py` | `Pine` / `Tree` / `Shrub` / `Grass` |
| `.../scene_setup.py` | 6 台 `Cam_*`、`Cliff_World`、太阳 `(1.7, 1.4°, rot (50, 0, 18))` |
| `.../build.py` | 编排 + `--save`（`.blend` / `track_centerline.json` / `.route.json` / `.glb`） |
| `.../verify.py` | 47 项验收（`make map-check MAP=cliff`） |
| `.../inventory.py` | `objects.json`（`make map-inventory MAP=cliff`） |

## 共享库改动（本轮新增，向后兼容）

- `math_kit.smooth_open(a, radius, passes=2)`：开放折线平滑（首尾不卷）。
- `track_kit`：`is_open(tr)` / `idx(tr, f)`；`frame()` open 分支（`clip` + `t = f − i0`，不再回绕）；所有 `runs(...)` 传 `closed=not is_open(tr)`；`build_guardrails(tr, mats, side_masks=None)` 支持**逐侧逐采样掩码**；`checkpoint_positions` / `build_gantry` / `build_signage` open 适配（额外 `FINISH` 门架、跳过起点前距离牌）；`build_collision` / `build_centerline` 去闭合；`build_markings` open 返回 `[Track_StartLine, Track_FinishLine]`。
- `route_export`：`write_centerline_json` 写 `closed` / `direction="open"`；`write_route_json` 写 `closed` + `finish`，端点用单边差分切线、spawn / checkpoints 不取模。
- `palette`：新增 `Terrain_DryGrass`、`Rock_Coast`、`Prop_Stone_Parapet`、`Prop_Stone_Wall`、`Prop_Mirror_*`、`Prop_Lighthouse_*`、`Prop_Delineator_*`、`Prop_CoastHouse_*`、`Prop_Lookout_*`。
- `water_kit.build_water(..., materials=None)`：单材质海面（cliff 只给 `Water_Ocean`）。
