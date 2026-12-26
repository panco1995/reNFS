# 地图公共库（Blender 侧）

`source/maps/lib/` 是从 `source/maps/atoll/scripts/` 抽出来的**可复用地图素材与工具**。
做新地图时：

- **直接复用的代码/素材**在这里（下面有模块表）；
- **地图私有**的部分照 `source/maps/atoll/` 的模板新建一份：`layout.py`（路线 / 地形 / 海陆形状）、`build.py`（编排 + 路径）、`verify.py`（验收项）、`preview_map.py`、`trace_route.py`，以及各个 placement 函数（把道具摆在哪）。

> 当前已有地图的完整物体清单见 [`../atoll/OBJECTS.md`](../atoll/OBJECTS.md)、[`../alpine/OBJECTS.md`](../alpine/OBJECTS.md)、[`../cliff/OBJECTS.md`](../cliff/OBJECTS.md)、[`../tokyo/OBJECTS.md`](../tokyo/OBJECTS.md)（机器可读版同目录 `objects.json`，由 `make map-inventory` 重新生成）。

## 模块

| 模块 | 内容 | 依赖地图 |
| --- | --- | --- |
| `blender_kit.py` | Blender 基础：`reset_scene(name)`、8 个顶层集合、`mesh_data`（`attrs=` 自定义顶点属性）/ `MB` / `grid_mesh` / `instance`、`NB` 节点 DSL、`simple_material`、驱动检查、`tri_count`；`MB.add(..., colors=None)` 写逐顶点 RGBA（缺省全 1，长度不符 raise）、`MB.to_mesh(..., force_uv=False, force_color=False)` 强制写 `UVMap` 与 `Col`（FLOAT_COLOR / POINT，active / render）颜色层（glb 导出成 COLOR_0 + TEXCOORD_0） | 无（`reset_scene` 传入场景名） |
| `math_kit.py` | 纯 numpy 数学：`smoothstep` / `smooth_interp` / `smax` / `smooth_periodic` / `smooth_open`（开放折线首尾不卷的平滑，给 `closed=False` 的路线用）/ `runs` / `perlin2` / `fbm2` / `se_dist` / `grid_axis` / `Spacing`（最小间距撒点） | 无 |
| `palette.py` | 全部地图材质的**唯一来源**（名字 / 默认色 / 粗糙度 / 金属度 / alpha）；`material(name)` 建或取材质（SPECS 里带 `srgb=True` 的颜色先经 `_srgb_to_linear` 转线性再写进 Base Color，目前只有 `Prop_*` 加了这个标志），`track_materials()` 按角色返回字典，`NAME_PREFIXES` 是材质前缀白名单。cliff 新增：`Terrain_DryGrass`、`Rock_Coast`、`Prop_Stone_Parapet`、`Prop_Stone_Wall`、`Prop_Mirror_Post/Frame/Glass`、`Prop_Lighthouse_White/Red/Stone/Lantern`（emission 8.0）、`Prop_Delineator_White/Red`、`Prop_CoastHouse_Wall/Roof/Door/Glass`、`Prop_Lookout_Deck/Rail/Scope`。tokyo 新增：`Terrain_City_Road/Pave/Park`、`City_Concrete/_Dark/_Light`、`City_Pave`、`City_Park_Ground`、`City_Glass/_Blue`、`City_Roof`、`City_Steel`、`City_Bridge`、`City_Parapet`、`City_Pier`、`City_Tower_Red/White/Steel/Orange/Cyan`、`City_Sign_Dark`、`City_Screen_Dark/Cyan/Pink/Amber`、`City_Window_Warm/Cool/White` + 暗档 `_Dim` 3 个 + `City_Window_TV`（4 个）+ `City_Window_Dark`（非发光暗玻璃，`srgb=True`，Godot 侧走窗户 shader 的 `energy = 0`）、`City_Neon_*`（8 色）、`City_Lamp_Warm/Cool`、`City_Signal_Red/Green/Amber`、`City_Beacon_Red`（25 个自发光件带 `emission=(r,g,b,strength)`）、街景扩件 `City_Barrier_White/Red/Yellow`、`City_Car_White/Black/Silver/Red/Blue/Green/Taxi`、`City_RoadSign_Blue/Green/Yellow`、`City_Furniture_Light`（纯色，Godot 侧走 `NOISE`）；`NAME_PREFIXES` 加 `City` | 无 |
| `track_kit.py` | 赛道家具：`frame` / `pts` / `ribbon` / `Rib` / `UVQ` / `matrix_at` / `mirror` / `stripe_mats` / `is_open` / `idx`；`build_road` / `build_kerbs` / `build_guardrails`（可选 `side_masks`：`{+1: mask, -1: mask}` 逐采样掩码，只铺一侧）/ `build_tire_walls` / `build_pit_wall` / `build_deck_structure` / `build_pit_lane` / `build_markings`（`Track_StartLine` 纯白 0.45 m 起跑横带 + `Track_Markings` 12 个发车格框 + `Track_SlotNum_01..12` 双位编号文字，首排对齐 `layout.SPAWN_BACK_M`；开放路线只出 `Track_StartLine` + `Track_FinishLine`）/ `build_gantry`（横幅 = 满幅蓝白棋格双面细分网格 + 9 条吊带，`start=True` 时另带起点倒计时灯 `Sign_StartLight_01..05` + 外壳 `Sign_StartLight_Housing`）/ `corner_list` / `checkpoint_positions` / `build_signage`（开放路线额外加 `Sign_Gantry_FINISH` 并跳过起点前的距离牌）/ `build_collision` / `build_centerline` / `build_pit_building` + `build_pit_details`（`Pit_TireStacks` / `Pit_GarageClutter` / `Pit_RoofUnits` / `Pit_TimingTower` / `Pit_TimingScreen_01..02` / `Pit_Flags`，与大楼同一局部系）/ `build_track`。`tr.closed == False` 时所有 `runs(...)` 不闭合、`frame()` 在 `f == n−1` 不回绕（`clip` + `t = f − i0`）。 | 地图 `layout` 模块（见下；`build_markings` 读 `SPAWN_BACK_M`） |
| `reef_kit.py` | 礁石 / 珊瑚（脑纹 / 鹿角 / 扇）/ 鱼群 / 贝壳（扇贝 / 海螺 / 宝螺）网格生成器（纯几何，返回 V/F/面材质）；`school_mesh` 返回 `(V, F, uv, attrs)`（逐角 UV：u = 尾重 0 鼻→1 尾尖、v = 每条鱼相位；`attrs["Swim"]` RGB = 侧向轴 `axis*0.5+0.5`、A = 1，给 Godot 摆尾 shader） | 无（placement 与材质由地图负责） |
| `beach_kit.py` | 海边生活道具网格生成器：`boat_mesh` / `kayak_mesh` / `surfboard_mesh` / `umbrella_mesh` / `towel_mesh` / `buoy_mesh` / `life_ring_mesh` / `crate_mesh`（纯几何，返回 V/F/面材质；材质用 `palette` 的 `Prop_*` + `Timber*`；`towel_mesh(rng, width, length, thick, nx, ny)` 返回 `(V, F, M)` 双材质槽：上下两层布 + 卷边 + 圆角 + 3 道织纹色带） | 无 |
| `flora_kit.py` | 六类植被网格生成器：椰树 `palm_mesh`、阔叶树 `tree_mesh`、芭蕉 `banana_mesh`、露兜 `pandanus_mesh`、灌木 `shrub_mesh`、草丛 `grass_mesh`（均带 `Wind` 顶点色权重 + 叶卡 UV：u 横向 / v 叶基 0 → 叶尖 1，树干 / 茎 / 椰子恒 (0.5,0.5)，给 Godot 侧 alpha 剪影用）+ `plant_data`（打包共享 mesh + Wind 属性 + 逐角 UV）；`tree_mesh(rng, height=6.6, crown_r=2.7, trunk_r=0.26, leaves=15)` 是两层 13 簇密冠（1 顶 + 5 内环主枝 + 6 外环次枝，冠幅仍收在 `crown_r` 内）；`palm_mesh` 树干 14 段 × 10 边，每片叶 16 片小叶是 5 顶点 4 tri 折叶（中肋起棱，折深 0.18×叶宽） | 无 |
| `villa_kit.py` | 水上茅草屋 `villa_mesh`（含 `hip_roof` / `rail_run` 子件）与木栈桥 `jetty(mb, a, b, z, width, ..., terrain=)` | 无（`terrain` 高度回调传给 `jetty`） |
| `scene_kit.py` | 预览用世界 / 太阳 / Cycles 渲染设置（导出到游戏时会被丢掉） | 无 |
| `water_kit.py` | 静态海面 `build_water(fine_x, fine_y, extent, split, detail=None, weight=None, materials=None)` → `Water_Surface`（z = 0 平面网格；默认按 `split(X, Y) < 0` 分 `Water_Lagoon` / `Water_Ocean` 两种材质，`materials=["Water_Ocean"]` 时整片单一材质、`split` 被忽略）；`detail` 可给矩形列表加密成细格（粗格去掉替成细格），`weight(X, Y)` 回调写顶点色 `Wave` 的 R（波幅权重，kit 再乘边缘渐隐）；网格加密带 / 范围 / 分界函数由地图传入 | 无（分界 / 权重回调由地图给） |
| `route_export.py` | 交付文件写出：`write_centerline_json(tr, path)`（open 路线写 `closed: false` / `direction: "open"`）、`write_route_json(tr, map_id, path, spawn_back=None)`（Godot 轴换算；spawn_back > 0 时多写 `spawn` 发车位，缺省取 layout.SPAWN_BACK_M；写 `closed`，open 路线额外写 `finish` 并在端点用单边差分切线）、`export_glb(path)`（导出期间临时把 `CURVE` / `SURFACE` / `FONT` 这类 Blender 专用辅助对象从集合里摘掉、导出完再挂回 —— 否则导出器会把 `Track_Centerline` 曲线求值成空网格 `Mesh`，每次导出都刷 `WARNING: Mesh 'Mesh' has no primitives and will be omitted.`，还会在 glb 里留一个空节点；`.blend` 里的曲线不受影响） | 地图 `layout` 模块 + `track_kit` |
| `verify_kit.py` | 验收框架：`CheckRunner`（PASS/FAIL 打印 + `{passed,failed,checks}` 报告 JSON）、`world_verts` / `tri_count` / `nearest`、`check_start_lights`（起点倒计时灯契约，通用检查） | 无 |

## 地图私有 `layout` 模块协议

`track_kit.py` 和 `route_export.py` 会 `import layout as L`（地图自己的 `scripts/layout.py` 放在 `sys.path` 前面即可）。地图的 `layout.py` 至少要提供：

```python
SCALE        # 设计单位 -> 真实米
ROAD_HALF    # 半路宽（米）
KERB_W       # 路肩宽（米）
PIT_SIDE     # +1 维修区在主直道左侧
DECK_Z       # 跨海段（桥面）高度
LAND_Z       # 陆地路面高度

def track() -> Track      # 单例；构造时设置 track_kit 需要的全部字段
def terrain(x, y)         # 高度场（已按路面整平），真实米
# 可选（atoll 的 props / flora / buildings / verify 用）：
# terrain_info / terrain_base / shore_dist / ring_dist / grid_axis / boardwalk_line / shell_sites
# 可选（有发车位时）：SPAWN_BACK_M = 8.0 —— 车生成在起终点线后方多少米，route_export 会
# 把它写成 route.json 的 `spawn` 字段（Godot MapAsset.start() / spawn_spec() 读它；缺省 0 = 不写）
```

`Track` 对象（`atoll/scripts/layout.py::Track` 可直接照抄，或抽成自己的实现）需要：

| 字段 / 方法 | 用途 |
| --- | --- |
| `n`, `ds`, `L_design`, `s`, `x`, `y`, `z`, `tx`, `ty`, `nx`, `ny`, `kappa`, `bank` | 中心线采样（设计坐标；`n` 个采样，`ds` 设计单位步长，`L_design` 总长） |
| `deck`, `deck_f`, `kerb`, `pit`, `clear_l`, `clear_r`, `bar_off`, `i_start`, `s_rel` | 跨海段 / 路肩 / 维修区 / 净空走廊 / 护栏偏移 / 起跑采样 / 相对起点的米数 |
| `closed` | 缺省 `True`；`False` 表示开放路线（起点终点分开，见上面「开放路线」一节；`track_kit.is_open(tr)` 读它） |
| `query(x, y)` → `(dist, idx, lateral)` | 真实米点找最近中心线采样 + 带符号横向偏移（左为正） |
| `at(s, lateral=0, z_off=0)` / `heading(s)` | 按弧长取点 / 朝向 |
| `tr.causeway` | 只有 atoll 的 props / flora 用到（泻湖与珊瑚丘沿跨海段布置）——新地图自己的 placement 自行决定 |

## 最低契约（改名 / 删掉会静默坏掉）

新地图也必须满足，Godot 侧才能直接用 `MapMaterials.apply()`：

- **顶层集合只能是 8 个**：`Track / Kerbs / Barriers / Signage / Props / Vegetation / Water / Sky`（`verify.py` 的 `eight_top_level_collections`）。
- **节点名**（游戏逻辑按名字找）：
  - 碰撞：`COL_Road`（组 `Road`）、`COL_Shoulder`、`COL_Barrier`、`COL_Terrain`（隐藏 + `collision=true` 自定义属性）
  - 路面/护栏：`Track_Road`、`Track_Kerbs`（红白两材质）、`Track_Markings`（只有 `Track_Paint`）、`Track_StartLine`（纯白起跑横带，`Track_Paint`，居中于 `tr.i_start`）、`Track_SlotNum_01..12`（格号文字 mesh，`Track_Paint`）、`Track_PitLane`、`Track_Centerline`（cyclic 曲线，带 `length_m` / `road_width_m` 属性）
  - 鱼群：`Fish_School_*` 共享 mesh 带 `Swim` 顶点色 + UV（`reef_kit.school_mesh`），Godot `reef_swim.gdshader` 按它摆尾 / 群游
  - 建筑：`Pit_Building` + 维修区道具 `Pit_TireStacks` / `Pit_GarageClutter` / `Pit_RoofUnits` / `Pit_TimingTower` / `Pit_TimingScreen_01..02` / `Pit_Flags`、`Boardwalk`、`Villa_*`
  - 水面：`Water_Surface`（无 modifier；材质 `Water_Lagoon` / `Water_Ocean`）；地形：`Terrain_Island_Seabed`（顶点色 `masks`：R 礁石 / G 植被）
  - 植被（`Vegetation` 集合）：`Palm_*` / `Shrub_*` / `Tree_*` / `Banana_*` / `Pandanus_*` / `Grass_*`，共享 mesh 名字 `Palm_Pose<n>_<v>` / `Shrub_<n>` / `Tree_<n>` / `Banana_<n>` / `Pandanus_<n>` / `Grass_<n>`，顶点色 `Wind`（R 摆动 / G 高度）、叶卡 UV（u 横向 / v 叶长，`foliage.gdshader` 的 alpha 剪影靠它）
  - 门架：`Sign_Gantry_<LABEL>` + `_Banner` + `_Hang`（横幅不能有文字；满幅 0.55 m 方格 20×2、无边框，起点 / 检查点统一蓝白；`_Hang` 是 9 条吊带），`Sign_Board_Frames`、`Sign_Arrow_Boards`。距离牌 = 白板（1.5 × 0.95 m，挂在立柱之间 1.35 m 高、与立柱 z 齐平）+ 2 根钢柱 + `Sign_Dist_<角>_<距离>` 数字（z = +0.03 贴板面，三个距离 150 / 100 / 50）；`build_signage` 里走 `_facing_matrix` 的局部系是 **Y 朝上**（不是 Blender 的 Z 朝上），`mb.box` 的 center 别按 Z-up 写
  - 起点倒计时灯（只有 `START_FINISH` 门架有，`lib/track_kit.py::build_gantry(start=True)` 自动生成）：`Sign_StartLight_Housing`（贴在桁架横梁正面、横幅上方 6.70 m，材质 `Sign_Board_Black`）+ 5 个独立灯片 `Sign_StartLight_01..05`（间距 0.62 m、半径 0.20 m，`Signage`，材质 `Sign_StartLight` 暗红占位），都在起点 20 m 内；Godot `StartLights`（`scripts/game/start_lights.gd`）按这 5 个节点名逐盏点亮，`session.gd` 倒计时 4.5 s 锁输入、全灭闪绿 GO。`verify_kit.check_start_lights` 验 Blender 侧，`test_model_map.gd` 验 5 盏 + 倒计时解锁
- **材质名就是 Blender ↔ Godot 的接口**：前缀必须在 `palette.NAME_PREFIXES` 白名单里（`Track_ Kerb_ Barrier_ Sign_ Terrain_ Water_ Palm_ Shrub_ Tree_ Banana_ Pandanus_ Grass_ Coral_ Fish_ Shell_ Reef_ Timber_ Pit_ Villa_ Prop_ City_`），新前缀要同时改 `palette.py`、`verify.py` 和 `scripts/game/map_materials.gd`（`MATERIALS` / `NOISE` / `FOLIAGE` / `WATER` / `SWIM` / `WINDOW` 表按名字换 PBR / shader；`Prop_*` 目前不在表里，走 glb 平色 —— 设计 sRGB 颜色在 `palette.py` 里按 `srgb=True` 先转线性）。
- **只能扁平 Principled**：无贴图、无节点组、无 modifier、无 driver、无曲线（文字要转 mesh）——`verify.py` 逐项检查。
- **GLB 导出**不带灯光 / 相机 / 动画；只带几何 + 扁平材质 + 顶点色（`masks` / `Wind` / `Wave` / `Swim` / tokyo 窗户的 `Col`：R = seed / G = 室内样式 (style+0.5)/4 / B = 上下渐变 / A = 1，配 window quad 的 UV（u = 横向比例、v = 窗高/2 且 > 0.5 标记为窗格 quad）交给 `building_window.gdshader`）。
- **`route.json` 用 Godot 轴**（`x, y=Blender z, z=-Blender y`），`start`（起终点线 / 第 0 道门）+ 可选 `spawn`（起点线后方 `SPAWN_BACK_M` 米的发车位，Godot `MapAsset.start()` 读它；没有就退回 `start`）+ `checkpoints` + `centerline`；`source/maps/atoll/scripts/verify.py` 的 `route_json_in_godot_axes` 是防静默错的范例（含 spawn 在中心线上 / 在起点线后方 / 朝向切线）。
- **整环 mask 的 ribbon 要自己在接缝闭合**：闭环上 `runs(mask, closed=True)` 在 mask 全 True 时只返回 `arange(n)`（不重复索引 0；只有多段绕回的 run 才会把 n−1→0 显式接上），`ribbon(...)` 缺省 `closed=False` 就会在接缝（= 起点线）少一行四边形 —— `alpine` 的路面 / 护栏曾因此露出一条 2 m 宽的草地缝（`COL_Road` 传了 `closed=not is_open(tr)` 所以车不掉）。`track_kit._loop_closed(tr, mask)` 只在这种整环 run 上返回 True，`build_road` / `build_guardrails` 经它传 `closed=`；`alpine/scripts/verify.py` 的 `loop_meshes_join_at_seam` 验交付网格。

## 开放路线（`closed = False`，cliff 是样例）

共享库默认写成闭环赛道（atoll / alpine）。要做**起点终点分开的开放路线**时，`Track` 上带 `closed = False`（`track_kit.is_open(tr)` 读它），kit 与导出会走下面的分支，闭环地图行为不变：

| 地方 | 行为 |
| --- | --- |
| `track_kit.frame()` | `f` 先 `clip` 到 `[0, n−1]`，`i0 = clip(floor(f), 0, n−2)`、`i1 = i0 + 1`、`t = f − i0`（不再卷回起点） |
| `track_kit.runs(...)` | 所有 run 传 `closed=False`（护栏 / 路缘 / 标记 / 碰撞 / 中心线的分段不会闭合成环） |
| `track_kit.build_guardrails(tr, mats, side_masks=...)` | 可选逐侧逐采样掩码 `{+1: mask, -1: mask}`（数组长度 n 的布尔值），用于「海侧只铺石护墙、山侧只铺钢护栏」 |
| `track_kit.build_markings` | 只返回 `[Track_StartLine, Track_FinishLine]`（没有 `Track_Markings` / `Track_SlotNum_*` 发车格）；终点横带占 `[n−1−band/ds, n−1]`，末端落在最后采样点 |
| `track_kit.build_signage` | 跳过 `f < 0.5` 的距离牌（起点前没有可测距离），额外加 `Sign_Gantry_FINISH`（在 `n−1 − 8/ds` 处） |
| `track_kit.build_collision` / `build_centerline` | 不闭合：三条碰撞条带（`COL_Road` / `COL_Shoulder` / `COL_Barrier`）都传 `closed=not is_open(tr)`，`Track_Centerline` 曲线 `cyclic = False`。漏一处就会把末段连回起点，生成横跨地图内部的隐形墙（cliff 首次实车跑在 s≈43 m 撞上 `COL_Barrier` 封口三角形） |
| `route_export.write_centerline_json` | 多写 `closed: false`、`direction: "open"` |
| `route_export.write_route_json` | 写 `closed` 与 `finish`（末采样点的通用标记门）；首 / 末采样点用单边差分切线（不取模）；`start.s` 允许非 0（cliff 用 `i_start = 15` → s = 30 m 留发车引道），`spawn` 在 s = 22 m |
| `water_kit.build_water(..., materials=["Water_Ocean"])` | 单材质海面（只有海、没有泻湖） |
| Godot 侧 | `MapAsset.is_closed(id)` 读 `closed`；`minimap.gd` 不补链尾；`test_model_map.gd` 按 `closed` 分支（open 验 `finish` 字段 + 首尾距离 > 100 m）；`capture_map_art.gd` 的景色照 2 改为最高垭口而非最低点 |

## 在新地图里怎么用

```python
# source/maps/<id>/scripts/build.py 顶部
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
LIB = os.path.abspath(os.path.join(HERE, "..", "..", "lib"))
if LIB not in sys.path:
    sys.path.insert(0, LIB)
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import bpy
import blender_kit as C
import layout as L
import palette as P
import track_kit as track
import route_export

sc = C.reset_scene("<MapName>")     # 建 8 个顶层集合
tr = L.track()
tk = track.build_track()            # 路面/路肩/护栏/门架/标牌/维修楼/碰撞/中心线
# ... 地形 / 水面 / 道具 / 植被 / 建筑（照 atoll 的模板改高度场、网格范围与 placement）
route_export.write_centerline_json(tr, CENTERLINE_JSON)
route_export.write_route_json(tr, MAP_ID, ROUTE_JSON)
route_export.export_glb(GLB_PATH)
```

验收照 `source/maps/atoll/scripts/verify.py`：`from verify_kit import CheckRunner, world_verts, tri_count, nearest, check_start_lights`，把地图专属的尺寸 / 计数 / 分布检查换成自己的，通用的（集合数、无 modifier / 贴图 / 动画、扁平材质、材质前缀、碰撞体、预算、route 轴、起点倒计时灯 `_ok, _detail = check_start_lights(bpy.data.objects, near_xy=C[0][:2]); check("start_gantry_countdown_lights", _ok, _detail)`）照抄。

## 从 atoll 抽库时保留的薄适配层

`source/maps/atoll/scripts/` 里这些文件现在只是薄封装，方便对照：

- `common.py` → `from blender_kit import *`（+ atoll 的 `reset_scene()` 场景名）
- `track.py` → `from track_kit import *`
- `props.py` / `flora.py` / `buildings.py` → 只留 placement，网格生成器从 `reef_kit` / `flora_kit` / `villa_kit` 导入
- `water.py` → 薄封装：只传 atoll 的加密带（`FINE_X` / `FINE_Y`）、平面范围（`EXTENT`）和 `L.ring_dist` 给 `water_kit.build_water`
- `terrain.py` → 高度场 / 网格范围是 atoll 专属模板，材质来自 `palette`
- `scene_setup.py` → 相机与预设是 atoll 专属，世界/太阳/渲染参数调 `scene_kit`
- `build.py` → 路径 + 编排；导出调 `route_export`
- `verify.py` → 调 `verify_kit` 的 `CheckRunner`，检查项仍是 atoll 专属

改共享逻辑只改 `source/maps/lib/`；重建 atoll 后跑 `make map-check`（以及 `make import` → `make test-map`）确认没坏。
