# atoll 地图物体清单

数据来源：`make map-inventory`（`source/maps/atoll/scripts/inventory.py` 读 `atoll.blend` 生成 `objects.json`，同目录）。下面是人读版，按「赛道家具 / 标牌 / 建筑 / 道具 / 植被 / 地形水面 / 预览」分组，并标出生成代码在哪、第二张地图能不能直接复用。

## 总览

| 项 | 数值 |
| --- | --- |
| 对象总数 | **5065** = 网格 5052（可见 5048 + 碰撞 `COL_*` 4）+ 曲线 1（`Track_Centerline`）+ 灯 1（`Sun`）+ 相机 11（`Cam_*`）；GLB 里是 5052 个网格节点 / 171 个 mesh |
| 共享 mesh 数 / 唯一三角 | **167** 个非碰撞 mesh / **734,623** tri |
| 实例化三角（含重复摆放） | **2,567,411** tri（验收预算上限 3,000,000） |
| 碰撞三角（`COL_*`） | 62,256 tri |
| 材质 | **61** 个，全部来自 `source/maps/lib/palette.py` |
| 家族（`objects.json` 的 `families`） | 56 |
| 顶层集合 | `Track` 6 · `Kerbs` 2 · `Barriers` 6 · `Signage` 92 · `Props` 706 · `Vegetation` 4240 · `Water` 1 · `Sky` 12 |

## 1. 赛道与碰撞

| 家族 | 对象 | 三角 | 集合 | 材质 | 生成 | 复用 |
| --- | ---: | ---: | --- | --- | --- | --- |
| `Track_Road` | 1 | 36,944 | Track | `Track_Asphalt` / `Track_Deck_Planks` / `Track_Paint` | `lib/track_kit.py::build_road` | 直接复用（按 layout 协议） |
| `Track_Kerbs` | 1 | 9,552 | Kerbs | `Kerb_Red` / `Kerb_White` | `track_kit.build_kerbs` | 直接复用 |
| `Track_PitLane` | 1 | 2,220 | Track | `Track_Asphalt` / `Track_Paint` | `track_kit.build_pit_lane` | 直接复用（`PIT_SIDE` 决定左右） |
| `Track_Markings` | 1 | 72 | Track | `Track_Paint` | `track_kit.build_markings` | 直接复用（只画 12 个发车格；起跑线刻意不画在路面） |
| `Track_Centerline` | 1 | 曲线 | Track | — | `track_kit.build_centerline` | 复用；cyclic 曲线带 `length_m` / `road_width_m`，验收按它算路线 |
| `Track_Deck_Rails` | 1 | 15,168 | Barriers | `Timber` | `track_kit.build_deck_structure` | 复用（跨海 / 木桥段，`tr.deck` 为真处才生成） |
| `Track_Deck_Piles` | 1 | 6,936 | Track | `Timber_Dark` | `track_kit.build_deck_structure` | 同上 |
| `Barrier_Guardrail` | 1 | 61,096 | Barriers | `Barrier_Steel` | `track_kit.build_guardrails` | 直接复用（W 型护栏 ribbon + 立柱） |
| `Barrier_Guardrail_Posts` | 1 | 26,208 | Barriers | `Barrier_Steel` | `track_kit.build_guardrails` | 直接复用（**2184** 根立柱，每 2 个采样一根） |
| `Barrier_TireWall` | 1 | 26,260 | Barriers | `Barrier_TireWall` / `_Band` | `track_kit.build_tire_walls` | 直接复用（弯半径 < 70 m 的弯外侧，长 **891 m**） |
| `Barrier_PitWall` | 1 | 2,272 | Barriers | `Barrier_Concrete` | `track_kit.build_pit_wall` | 直接复用（起跑点 ±400 m 的维修区） |
| `COL_Road` | 1 | 5,214 | Track | — | `track_kit.build_collision` | 复用；碰撞组 `Road`（轮胎抓地查它） |
| `COL_Shoulder` | 1 | 10,428 | Kerbs | — | `track_kit.build_collision` | 复用（路肩到护栏之间的沙地） |
| `COL_Barrier` | 1 | 10,428 | Barriers | — | `track_kit.build_collision` | 复用（护栏 / 轮胎墙竖直面） |
| `COL_Terrain` | 1 | 36,186 | Props | — | `atoll/terrain.py`（14 m 步长粗网格） | 照模板改高度场 |

> `COL_*` 都是 `hide_render=True` + 自定义属性 `collision=true`；`COL_Road` 在 `Track` 集合，其余按上面写的位置。

## 2. 标牌与门架

| 家族 | 对象 | 三角 | 集合 | 材质 | 生成 | 复用 |
| --- | ---: | ---: | --- | --- | --- | --- |
| `Sign_Gantry` | 13（`START_FINISH` + `CHECKPOINT_01..12`） | 31,192 | Signage | `Barrier_Steel` | `lib/track_kit.py::build_gantry` | 直接复用（桁架 + 立柱；`CHECKPOINT_COUNT` 可改） |
| `Sign_Gantry_Banner` | 13 | 8,288 | Signage | `Sign_Banner_Blue/White/Back` | `track_kit.build_gantry` | 直接复用（**横幅无文字**；满幅 0.55 m 方格 20×2、11.0 × 1.10 m、无边框；起点与检查点统一蓝白（靠倒计时灯区分起点）；正面 2×2 细分 + 背面同网格；Godot `banner.gdshader` 布面风吹） |
| `Sign_Gantry_Hang` | 13 | 1,404 | Signage | `Barrier_Steel` | `track_kit.build_gantry` | 直接复用（9 条吊带挂横梁；纯装饰，不进 `Sign_Gantry` 计数） |
| `Sign_Board_Frames` | 1 | 3,252 | Signage | `Barrier_Steel` / `Sign_Banner_White` | `track_kit.build_signage` | 直接复用（45 块距离牌框架） |
| `Sign_Dist` | 45 | 1,500 | Signage | `Sign_Text_Black` | `track_kit._text` + `_flush_texts`（`build_signage` 调用） | 复用；文字已转 mesh（glTF 不带字体） |
| `Sign_Arrow_Boards` | 1 | 680 | Signage | `Sign_Board_Black` / `Sign_Arrow_Yellow` | `track_kit.build_signage` | 复用（**68** 块弯道箭头牌） |
| `Sign_StartLight`（`Sign_StartLight_01..05`） | 5 | 380 | Signage | `Sign_StartLight` | `lib/track_kit.py::build_gantry`（`start=True`，贴桁架横梁正面、横幅上方） | 直接复用；Godot `start_lights.gd` 按节点名逐盏点亮（红 / 绿 / 灭），倒计时结束前锁输入 |
| `Sign_StartLight_Housing` | 1 | 12 | Signage | `Sign_Board_Black` | 同上（灯盘外壳，贴横梁正面 3.40 × 0.30 × 0.68 m） | 直接复用（跟着起点门架一起生成） |

## 3. 建筑与水岸

| 家族 | 对象 | 三角 | 集合 | 材质 | 生成 | 复用 |
| --- | ---: | ---: | --- | --- | --- | --- |
| `Pit_Building` | 1 | 3,456 | Props | `Pit_Wall/Roof/GarageDoor/Glass/Trim` + `Sign_Banner_Blue` | `lib/track_kit.py::build_pit_building` | 复用（80 m × 10 个卷帘门车位；几何细节全在里面） |
| `Pit_Name_Text` | 1 | 118 | Props | `Sign_Text_White` | `build_pit_building` 内 `_text`（"PIT BUILDING"） | 复用，文案按地图改 |
| `Pit_Door_Num` | 10 | 319 | Props | `Sign_Text_White` | 同上（"01".."10" 门号牌） | 复用 |
| `Villa`（`Villa_1..6`，共享 mesh `Villa_Overwater`） | 6 | 13,776 | Props | `Villa_Wall_Cladding/Thatch/Thatch_Dark/Glass/Door/Trim` + `Timber` / `Track_Deck_Planks` | `lib/villa_kit.py::villa_mesh` + `atoll/buildings.py::build_buildings` | 生成器复用；摆放与水深检查是 atoll 私有 |
| `Boardwalk` | 1 | 21,994 | Props | 上述 8 个材质槽 | `villa_kit.jetty`（栈桥 + 别墅支栈桥）+ `buildings.py` | 生成器复用；路线 / 别墅位置是 atoll 私有 |

## 4. 道具（礁石 / 珊瑚 / 鱼 / 贝壳）

| 家族 | 对象 | 三角 | 集合 | 材质 | 生成 | 复用 |
| --- | ---: | ---: | --- | --- | --- | --- |
| `Rock`（岸线 130 + 礁盘 90） | 220 | 30,800 | Props | `Reef_Rock` | `lib/reef_kit.py::rock_mesh`（5 个源 mesh）+ `props.py` 摆放 | 生成器复用 |
| `Coral_Brain` | 135 | 26,460 | Props | `Coral_Brain` | `reef_kit.brain_mesh`（3） | 生成器复用 |
| `Coral_Staghorn` | 176 | 66,328 | Props | `Coral_Staghorn_Orange/Purple/Blue` | `reef_kit.staghorn_mesh`（3） | 生成器复用 |
| `Coral_Fan` | 120 | 30,480 | Props | `Coral_Fan_Red/Purple` | `reef_kit.fan_mesh`（2） | 生成器复用 |
| `Fish_School` | 9 | 22,750 | Props | `Fish_Orange/Blue/Yellow` | `reef_kit.school_mesh`（9 个 mesh，共 **455** 条鱼） | 生成器复用（静态，动画在 Godot 做） |
| `Shell_Scallop` | 10 | 13,600 | Props | `Shell_Scallop` / `Shell_Nacre` | `reef_kit.scallop_data` | 生成器复用（5 簇贝壳之一） |
| `Shell_Conch` | 7 | 11,690 | Props | `Shell_Conch` / `Shell_Nacre_Pink` | `reef_kit.conch_data` | 同上 |
| `Shell_Cowrie` | 8 | 6,336 | Props | `Shell_Cowrie` / `Shell_Cowrie_Lip` | `reef_kit.cowrie_data` | 同上（共 25 枚） |

## 5. 植被

| 家族 | 对象 | 三角 | 集合 | 材质 | 生成 | 复用 |
| --- | ---: | ---: | --- | --- | --- | --- |
| `Palm` | 1000 | 987,312 | Vegetation | `Palm_Trunk/Frond/Coconut` | `lib/flora_kit.py::palm_mesh` + `plant_data`（6 个源 mesh = 3 姿态 × 2 变体）；`flora.py` 摆放（行道树 430 / S 弯椰林 268 / 岛内网格行 222 / 海滩带 80） | 生成器复用；顶点色 `Wind`（R 摆动 / G 高度）给 Godot `foliage.gdshader`；弯度 ≤ 0.20，不再有歪树 |
| `Shrub` | 1300 | 369,820 | Vegetation | `Shrub_Leaf` / `Shrub_Stem` | `flora_kit.shrub_mesh`（4 个源 mesh，圆顶折叶簇，叶卡 UV 裁锯齿叶缘）；`flora.py` 摆放（路边双排绿篱 520 / 岛内网格 780） | 同上 |
| `Tree` | 220 | 104,720 | Vegetation | `Palm_Trunk` / `Tree_Leaf` | `flora_kit.tree_mesh`（4 个源 mesh：阔叶海岸树，树干 + 每簇一根枝 + 70 片折叶）；17×19 m 错位网格 | 同上 |
| `Banana` | 180 | 71,280 | Vegetation | `Banana_Leaf` / `Banana_Stem` | `flora_kit.banana_mesh`（3 个源 mesh：3 杆假茎 + V 折宽叶，UV 裁撕裂桨形叶）；路边 30 m 带网格 | 同上 |
| `Pandanus` | 140 | 42,000 | Vegetation | `Palm_Trunk` / `Pandanus_Leaf` | `flora_kit.pandanus_mesh`（3 个源 mesh：分叉树干 + 螺旋条叶莲座，UV 裁锯齿条叶）；海岸 16–46 m 带网格 | 同上 |
| `Grass` | 1400 | 78,400 | Vegetation | `Grass_Blade` | `flora_kit.grass_mesh`（4 个源 mesh：14 片弯叶草丛，UV 裁尖叶）；`flora.py` 摆放（路肩 900 / 岛内与沙滩网格 500） | 同上 |

## 6. 地形与水面

| 家族 | 对象 | 三角 | 集合 | 材质 | 生成 | 复用 |
| --- | ---: | ---: | --- | --- | --- | --- |
| `Terrain_Island_Seabed` | 1 | 349,440 | Props | `Terrain_Sand/Soil/ReefRock` + 顶点色 `masks`（R 礁石 / G 植被） | `atoll/terrain.py`（561×313 网格，近赛道 2.8 m，外圈几何增长） | 高度场 / 范围是 atoll 私有；`grid_mesh`、调色板、Godot `terrain_blend.gdshader` 可复用 |
| `Water_Surface` | 1 | 82,896 | Water | `Water_Lagoon`（半透明）/ `Water_Ocean` | `lib/water_kit.py::build_water` + `atoll/water.py` 传参（加密带 ±960 / ±640 m、范围 ±4000 m、`ring_dist` 分面；水道顶点波浪加密块 2.5 m 格 + 顶点色 `Wave` 波幅权重） | 生成器直接复用（只换范围 / 分界函数 / detail 矩形与浅水衰减）；Godot `water.gdshader` 可复用 |

## 7. 预览对象（不导出到游戏）

| 家族 | 对象 | 集合 | 生成 | 说明 |
| --- | ---: | --- | --- | --- |
| `Sun` | 1 | Sky | `lib/scene_kit.py::build_sun` | 预览灯光 |
| `Cam_*`（`Cam_Aerial` / `Cam_AerialLagoon` / `Cam_Causeway` / `Cam_Corals` / `Cam_Loop` / `Cam_Pit` / `Cam_SBends` / `Cam_Shells` / `Cam_StartStraight` / `Cam_Top` / `Cam_Villas`） | 11 | Sky | `atoll/scene_setup.py::build_cameras` | 预览相机，机位是 atoll 私有 |
| World `Atoll_World` | —（不是对象） | — | `scene_kit.build_world` | 预览天空底色 |

## 材质（61 个，唯一来源 `source/maps/lib/palette.py`）

| 前缀 | 数量 | 材质 | Godot `MapMaterials` 处理 |
| --- | ---: | --- | --- |
| `Track` | 3 | `Track_Asphalt`、`Track_Paint`、`Track_Deck_Planks` | Asphalt / Deck 走 PBR 贴图，Paint 走 NOISE |
| `Kerb` | 2 | `Kerb_Red`、`Kerb_White` | PBR 贴图 |
| `Barrier` | 4 | `Barrier_Concrete`、`Barrier_Steel`、`Barrier_TireWall`、`Barrier_TireWall_Band` | Concrete PBR；其余 NOISE |
| `Sign` | 8 | `Sign_Arrow_Yellow`、`Sign_Banner_Back/Blue/White`、`Sign_Board_Black`、`Sign_Text_Black/White`、`Sign_StartLight` | `Sign_Banner_White` / `Sign_Board_Black` / `Sign_Arrow_Yellow` / `Sign_Text_Black` / `Sign_Text_White` 走 `NOISE` 漆面噪声；`Sign_Banner_Blue` / `Sign_Banner_Back` 纯色（门架横幅实例额外挂 `banner.gdshader` 做布面风吹 + 褶皱 / 布纹 / 透光，门牌 / 距离牌等硬板不受影响）；`Sign_StartLight` 由 `start_lights.gd` 运行时逐盏 override 发光材质，倒计时红 / GO 绿 / 平时灭 |
| `Terrain` | 3 | `Terrain_Sand`、`Terrain_Soil`、`Terrain_ReefRock` | `terrain_blend.gdshader` 三层混合（贴图 + `masks` 顶点色） |
| `Water` | 2 | `Water_Lagoon`、`Water_Ocean` | `water.gdshader`（深度吸收水色 / Fresnel 天空反射 / 动态泡沫 + 浪尖白沫 / 波浪；地形另有湿沙带 + 水下焦散） |
| `Timber` | 2 | `Timber`、`Timber_Dark` | PBR 贴图 |
| `Pit` | 5 | `Pit_Wall`、`Pit_Glass`、`Pit_Roof`、`Pit_GarageDoor`、`Pit_Trim` | Wall PBR；其余 NOISE |
| `Villa` | 6 | `Villa_Wall_Cladding`、`Villa_Thatch`、`Villa_Thatch_Dark`、`Villa_Glass`、`Villa_Door`、`Villa_Trim` | 除 Glass（NOISE）外 PBR 贴图 |
| `Reef` | 1 | `Reef_Rock` | PBR 贴图 |
| `Coral` | 6 | `Coral_Brain`、`Coral_Staghorn_Orange/Purple/Blue`、`Coral_Fan_Red/Purple` | NOISE |
| `Fish` | 3 | `Fish_Orange/Blue/Yellow` | NOISE |
| `Shell` | 6 | `Shell_Scallop`、`Shell_Conch`、`Shell_Cowrie`、`Shell_Cowrie_Lip`、`Shell_Nacre`、`Shell_Nacre_Pink` | NOISE |
| `Palm` | 3 | `Palm_Trunk`、`Palm_Frond`、`Palm_Coconut` | `foliage.gdshader`（Trunk 用贴图分支；树 / 露兜树干也复用它）；叶卡 UV + 程序化 alpha 剪影（`Palm_Frond` / `Shrub_Leaf` / `Tree_Leaf` 菱形叶卡裁锯齿尖叶，`Banana_Leaf` / `Pandanus_Leaf` / `Grass_Blade` 条带裁撕裂 / 尖头叶） |
| `Shrub` | 2 | `Shrub_Leaf`、`Shrub_Stem` | `foliage.gdshader` |
| `Tree` | 1 | `Tree_Leaf` | `foliage.gdshader` |
| `Banana` | 2 | `Banana_Leaf`、`Banana_Stem` | `foliage.gdshader` |
| `Pandanus` | 1 | `Pandanus_Leaf` | `foliage.gdshader` |
| `Grass` | 1 | `Grass_Blade` | `foliage.gdshader` |

## 做第二张地图的复用速查

- **原样搬**：`lib/track_kit.py` 整条赛道家具链（路面 / 路肩 / 护栏 / 轮胎墙 / 维修区 / 门架 + 横幅 / 吊带 + 起点倒计时灯 / 标牌 / 碰撞 / 中心线 / 维修楼）、`lib/water_kit.py`（传自己的加密带 / 范围 / 分界函数）、`lib/palette.py` 全部材质、`lib/route_export.py`、`lib/verify_kit.py`（`check_start_lights` 验起点灯）、`lib/scene_kit.py`。Godot 侧 `start_lights.gd` + `session.gd` 的倒计时按节点名工作，不用改。
- **素材库按需搬**：`lib/reef_kit.py`（礁石 / 珊瑚 / 鱼 / 贝壳）、`lib/flora_kit.py`（椰树 / 灌木 / 阔叶树 / 芭蕉 / 露兜 / 草丛）、`lib/villa_kit.py`（水上屋 / 栈桥）——没有海或不想用某个场景就跳过，材质只在使用时由 `palette.material(name)` 创建，不会污染列表。
- **照模板改**：`layout.py`（路线 / `Track` / 高度场 / 海域）、`terrain.py`（网格范围与形状）、`water.py`（传自己的加密带 / 范围 / 分界函数）、`props.py` / `flora.py` / `buildings.py` 的 placement、`scene_setup.py` 的相机、`verify.py` 的尺寸 / 计数检查、`build.py` 的路径与编排。
- **接口约束**：见 [`source/maps/lib/README.md`](../lib/README.md)（8 个集合、材质前缀白名单、节点名、`route.json` 轴）。
