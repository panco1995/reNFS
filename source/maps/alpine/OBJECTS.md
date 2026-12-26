# alpine 地图物体清单

数据来源：`make map-inventory MAP=alpine`（`source/maps/alpine/scripts/inventory.py` 读 `alpine.blend` 生成同目录 `objects.json`）。下面是人读版，按「赛道与碰撞 / 标牌门架 / 隧道 / 道具与布景 / 植被 / 地形 / 预览」分组，并标出生成代码与复用情况。

第二张地图：Zandvoort（2009 Chicane）路线描线（`route_reference.png` → `route_trace.py` → `route_trace.json`，`layout.py` 的 `SCALE` 放大到 4.4 km）。山路版设施：护栏 + 门架 + 标牌 + **两段岩石隧道** + 雪杆 / 木屋 / 牧场栅栏 / 草垛 / 原木堆 / 徒步路牌布景，**没有**维修区 / 发车格 / 轮胎墙 / 跨海栈桥 / 水面 / 珊瑚鱼群（这些家族在下面列出的「没有」里）。

## 总览

| 项 | 数值 |
| --- | --- |
| 对象总数 | **10386** = 网格 10378（可见 10374 + 碰撞 `COL_*` 4）+ 曲线 1（`Track_Centerline`）+ 灯 1（`Sun`）+ 相机 6（`Cam_*`） |
| 共享 mesh 数 / 唯一三角 | **135** 个非碰撞 mesh / **677,558** tri |
| 实例化三角（含重复摆放） | **2,031,722** tri（验收预算上限 5,000,000） |
| 碰撞三角（`COL_*`） | 183,498 tri |
| 材质（物体上真正用到的） | **43** 个，全部来自 `source/maps/lib/palette.py`（含 `Tunnel_*` 隧道混凝土 / 顶灯与 `Prop_*` 布景材质） |
| 家族（`objects.json` 的 `families`） | 42 |
| 顶层集合 | `Track` 4 · `Kerbs` 2 · `Barriers` 3 · `Signage` 95 · `Props` 594 · `Vegetation` 9681 · `Water` 0 · `Sky` 7 |

## 1. 赛道与碰撞

| 家族 | 对象 | 三角 | 集合 | 材质 | 生成 | 复用 |
| --- | ---: | ---: | --- | --- | --- | --- |
| `Track_Road` | 1 | 30,548 | Track | `Track_Asphalt` / `Track_Paint` | `lib/track_kit.py::build_road` | 直接复用（无桥段：`tr.deck` 全 False，路宽 12 m、2182 样本、ds 2.5 m；全环一整条 run，接缝由 `closed=_loop_closed()` 闭合） |
| `Track_Kerbs` | 1 | 9,588 | Kerbs | `Kerb_Red` / `Kerb_White` | `track_kit.build_kerbs` | 直接复用（`ak = R(125)`，弯道内外的红白路缘，总长 1641 m） |
| `Track_StartLine` | 1 | 2 | Track | `Track_Paint` | `track_kit.build_markings(grid=False)` | 复用；纯白 0.45 m 横带、全路宽 12 m、居中于 `tr.i_start`；**无发车格框 / 格号**（山路无维修区） |
| `Track_Centerline` | 1 | 曲线 | Track | — | `track_kit.build_centerline` | 复用；cyclic 曲线带 `length_m` / `road_width_m`，验收按它算路线 |
| `Barrier_Guardrail` | 1 | 61,096 | Barriers | `Barrier_Steel` | `track_kit.build_guardrails` | 直接复用（双侧连续 W 型护栏 ribbon，`bar_off = 7.4 + 1.0*corner`；护栏直接穿过隧道；接缝同样 `closed=_loop_closed()` 闭合） |
| `Barrier_Guardrail_Posts` | 1 | 26,184 | Barriers | `Barrier_Steel` | `track_kit.build_guardrails` | 直接复用（**2182** 根立柱，每 2 个采样一根） |
| `COL_Road` | 1 | 4,364 | Track | — | `track_kit.build_collision` | 复用；碰撞组 `Road`（轮胎抓地查它） |
| `COL_Shoulder` | 1 | 8,728 | Kerbs | — | `track_kit.build_collision` | 复用（路肩到护栏之间） |
| `COL_Barrier` | 1 | 8,728 | Barriers | — | `track_kit.build_collision` | 复用（护栏竖直面） |
| `COL_Terrain` | 1 | 161,678 | Props | — | `alpine/terrain.py`（6 m 步长粗网格，80,839 quads） | 照模板改高度场；山体坡度大，步长比 atoll 的 14 m 细；两段隧道走廊的碰撞面（跨内 + 洞口外各 10 m、`|lat| ≤ 17 m`）整片删掉，洞口不会出现隐形墙 |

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

## 3. 隧道（`layout.TUNNELS` / `alpine/tunnel.py`）

两段岩石隧道，`s` 为真实米数（路线 0..4404 m）：

| 隧道 | 跨度 s（m） | 长度 | 山体高度 `peak` | 顶灯 |
| --- | --- | ---: | ---: | ---: |
| `T1` | 1055.0 .. 1200.0 | 145 m | 30 m | 20 |
| `T2` | 4100.0 .. 4260.0 | 160 m | 34 m | 22 |

结构（高度场 + 独立罩面分三层完成，`terrain.py` 负责开槽，`tunnel.py` 负责罩面）：

- 高度场 `layout._tunnel_massif` 在跨度内叠加山脊（`peak × s 向 smoothstep(s0-3, s0+0.5)` × `lat 向 1-smoothstep(24, 88)` × 0.86..1.10 的 crest 起伏）；`_grade` 在跨度内不做路面拉平；`terrain_masks` 把整个山体脚印强制为裸岩（`tunnel_rock_weight`，s/lat 各外扩 5 m，避免跨坡脚单元插值出草色楔形）。
- `terrain.py` 按 `layout.tunnel_cut_cells`（任一角在跨内 0.1 m + 且任一角 `|lat| ≤ 14 m`）删掉走廊单元 → `cut_faces = 1090`；`COL_Terrain` 按 `layout.tunnel_col_cut`（跨内 ± 10 m、`|lat| ≤ 17 m`）删碰撞面。
- `tunnel.py` 用 `Terrain_Rock`（带 `masks` 顶点色，走 Godot 地形 shader）+ `Tunnel_*` 材质建 5 个对象：

| 家族 | 对象 | 三角 | 集合 | 材质 | 说明 |
| --- | ---: | ---: | --- | --- | --- |
| `Tunnel_Liner` | 1 | 3,696 | Props | `Tunnel_Concrete` | 内壁拱壳 ribbon（墙半宽 `TUNNEL_WALL=9.6`、拱顶净空 `TUNNEL_ROOF=7.9`、底线 -0.9 m），法线朝洞内 |
| `Tunnel_Portals` | 1 | 384 | Props | `Tunnel_Concrete` / `Tunnel_Concrete_Dark` / `Tunnel_Portal` | 两端洞门框（内圈深色洞口修饰带 + 外圈冷灰混凝土拱），双面 |
| `Tunnel_Lamps` | 1 | 504 | Props | `Tunnel_Lamp`（自发光，`emission 7.0`） | 每 14 m 一对顶灯（拱上 ±3.6 m），共 42 盏；Godot `MapMaterials.LAMPS` 另给发光色 / 强度 |
| `Tunnel_Cap` | 1 | 6,200 | Props | `Terrain_Rock` + `masks`（rock=1） | 槽上岩石顶盖（`|lat| ≤ TUNNEL_CAP_HALF=20 m`，s 步 2.5 m、lat 步 1.6 m，取 `terrain_base` + 0.25 m，用不压平的高度场避免洞口塌成墙） |
| `Tunnel_Headwalls` | 1 | 4,676 | Props | `Terrain_Rock` + `masks`（rock=1） | 两端洞口岩壁（跨 ±20 m、13 行竖直岩面，按拱形删掉洞口内单元；正反两面各用一套顶点，避免 glTF 导出 duplicate face 修复） |

> 隧道位置避开了全部 13 座门架（最近门架离洞口 38.3 m）与检查点（CHECKPOINT_03 在 s=1016.3、CHECKPOINT_12 在 s=4065.3）。
> Godot 侧 `MapMaterials.MATERIALS`：`Tunnel_Concrete` / `Tunnel_Concrete_Dark` / `Tunnel_Portal` 走 `concrete_wall_009` 三平面（tile 5.0 / 3.0 / 2.6）。

## 4. 道具与布景

### 4a. 花岗岩巨石

| 家族 | 对象 | 三角 | 集合 | 材质 | 生成 | 复用 |
| --- | ---: | ---: | --- | --- | --- | --- |
| `Rock`（路边 100 + 坡面 90） | 190 | 100,320 | Props | `Rock_Granite` | `alpine/props.py::rock_mesh`（5 个源 mesh `Rock_1..5`，528 tri/块：平滑起伏，`sharp_angle=58`）+ `props.py` 摆放（路肩外 9.0..11.2 m 带内按格撒 / 坡面按 `slope_info` 随机撒，离路面 ≥ 8.09 m） | 生成器新写（通用水准的巨石，不与礁石共用 `Reef_Rock` 材质） |

### 4b. 路边布景（`alpine/scenery.py`）

摆放规则统一：`layout.CLEAR_ZONES` 登记每个布景的占地圆（`clear_zones ≈ 91` 个），`flora.py` 的松树 / 阔叶树 / 灌木与 `props.py` 的巨石都避开这些圆；所有位置用 `tr.query` 复核到整条赛道（不只本段）的净距，环路折回处不会压到另一段路；隧道跨度与门架附近跳过。

| 家族 | 对象 | 三角 | 集合 | 材质 | 生成 / 摆放 |
| --- | ---: | ---: | --- | --- | --- |
| `Pole_Snow` | 285（双侧） | 29,640 | Props | `Prop_SnowPole_Red` / `Prop_SnowPole_White` | `scenery.snow_pole_data`（7 段红白条带 6 边柱，高 2.1 m，1 个源 mesh）每 24 m 双侧各一根，位于护栏外 `bar_off + 1.05..1.35 m`（离路 ≥ 8.25 m）；隧道 ±15 m、门架 ±8 m 内跳过 |
| `Chalet` | 7 | 2,114 | Props | `Prop_Chalet_Wall/Trim/Stone/Roof/Glass/Door` | `scenery.chalet_data`（3 个源 mesh `Chalet_A/B/C`：石基 + 木墙 + 山墙 + 悬挑坡屋顶 + 烟囱 + 窗 + 门 + 阳台）：在 `CHALET_S` 7 个目标里程 ±90 m 内扫描两侧 `clear+14..47 m` 的平地（8 点高差 < 1.9 m、坡度 < 0.42），正立面 (+x) 朝最近路面；离路 ≥ 20.4 m |
| `Fence` | 60（5 段 × 12 块） | 2,880 | Props | `Prop_Fence_Wood` | `scenery.fence_panel_data`（2.6 m 双柱双横杆护栏板，1 个源 mesh）：5 段牧场围栏沿路缘外 `clear + 3.1 ± 0.8 m` 布置，左右侧交替，避开隧道 ±22 m / 门架 ±14 m，逐块随地形下沉 |
| `Hay` | 34 | 3,672 | Props | `Prop_Hay` | `scenery.hay_bale_data`（14 边圆柱草卷，横躺，1 个源 mesh）：每个木屋院子 2 堆、每堆 2..3 卷 |
| `Logs` | 7 | 1,344 | Props | `Prop_Log` | `scenery.log_stack_data`（3+2+1 原木堆 + 两根挡木，1 个源 mesh）：每座木屋山墙旁 1 堆 |
| `TrailSign` | 4 | 160 | Props | `Prop_SignPost` / `Prop_Sign_Yellow` / `Prop_Sign_White` | `scenery.signpost_data`（木柱 + 两块反向箭头板，1 个源 mesh）：`SIGN_S` 4 个里程附近、护栏外 `bar_off + 1.55 m`，左右交替 |

> 布景全部走链接实例（`C.instance`，mesh datablock 共享）；Godot `MapMaterials` 的 `MATERIALS` 表给木屋 / 栅栏 / 草垛 / 原木 / 路牌木料配贴图（`weathered_brown_planks` / `reed_roof_04` / `concrete_wall_009` 三平面），`NOISE` 表给雪杆漆面 / 路牌板 / 木屋玻璃叠噪声微变化。
> 没有：维修区大楼 / 维修墙 / 轮胎墙 / 轮胎堆 / 水上屋 / 木栈桥 / 沙滩道具 / 棕榈 / 香蕉 / 露兜 / 珊瑚 / 贝壳 / 鱼群（`verify.py::no_sea_or_beach_props` 会挡下）。

## 5. 植被

| 家族 | 对象 | 三角 | 集合 | 材质 | 生成 | 复用 |
| --- | ---: | ---: | --- | --- | --- | --- |
| `Pine` | 1850 | 510,600 | Vegetation | `Pine_Trunk` / `Pine_Needle` | `lib/flora_kit.py::conifer_mesh`（4 个源 mesh `Pine_1..4`，高 5.6 / 7.4 / 9.2 / 8.2 m、冠半径 1.30 / 1.75 / 2.15 / 1.90 m，276 tri/棵：6 边 5 段树干 + 8 层折叶枝 + 2 片顶芽；顶点色 `Wind` 同其他植物）；`alpine/flora.py` 摆放（`grove()` 噪声场 = 215 m 大尺度 + 74 m 细节的 `smoothstep` 成林带与空地；概率 `(0.07+0.93·cover)·(0.20+0.80·band)·(1−0.92·rock)·road_open`，`band` 从 160 m 起向树线 `TREE_LINE=238` 衰减、`road_open` 近路 0.30→远路 1.0；7.4×8.2 m 错位网格 + 2.7 m 抖动；尺寸 `0.80..1.12` × (1.20−0.36·树线衰减) × (0.93+0.14·cover)，间距 `2.6+1.1·sz`；隧道山体（`tunnel_span`+3 m 且 \|lat\| ≤ 24）跳过；布景清场区 pad 1.2） | 共享库新增生成器；摆放是 alpine 私有 |
| `Tree` | 72 | 73,152 | Vegetation | `Palm_Trunk` / `Tree_Leaf` | `lib/flora_kit.py::tree_mesh`（4 个源 mesh `Tree_1..4`） | 生成器复用；林缘小树丛（`edge = 4·cover·(1−cover)` 权重 + 低处带 42–172 m 衰减 + 95 m 聚簇噪声），丛内 1–3 株（偏移 4.2–8.5 m），间距 4.4 m |
| `Shrub` | 900 | 256,740 | Vegetation | `Shrub_Leaf` / `Shrub_Stem` | `flora_kit.shrub_mesh`（4 个源 mesh `Shrub_1..4`） | 同上（7.4×8.0 m 网格；概率 = 林缘 `edge` 权重 0.42 + 路侧带 `clear+0..+7 m` 起 0.26（+16 m 衰减），林线 185–224 m 衰减、`rock < 0.55`，间距 1.8 m） |
| `Grass` | 6859 | 384,104 | Vegetation | `Grass_Blade` | `flora_kit.grass_mesh`（4 个源 mesh `Grass_1..4`，56 tri/丛） | 同上（路侧带 3000 = 护栏外连续草带 1900 + 路廊外排 1100；草甸漂移 3859 = `drift()` 噪声场，距路 `clear+0.8..+18 m` 带内、每簇 2–4 株，簇心间距 1.2–2.2 m、单株 0.36 m；密度沿 s 以 55 m 噪声起伏） |

> 全部植被 / 岩石顶点都在行车走廊外（`verify.py::vegetation_and_rocks_clear_of_driving_line`：最靠路最近 7.75 m，限 7.5 m）。
> 16 个源 mesh 全部带 `Wind` 顶点色（R 摆动权重 / G 高度比例）。

## 6. 地形

| 家族 | 对象 | 三角 | 集合 | 材质 | 生成 | 复用 |
| --- | ---: | ---: | --- | --- | --- | --- |
| `Terrain_Alpine_Range` | 1 | 451,168 | Props | `Terrain_Grass` / `Terrain_Rock` / `Terrain_Snow` + 顶点色 `masks`（R 裸岩 / G 草甸 / B 积雪） | `alpine/terrain.py`（515×442 网格、3 m 细格 ±600/±490 m、外圈几何增长到 ±2.6 km，225,584 quads（隧道开槽删掉 1,090 个）；面分配 grass 147,395 / rock 44,732 / snow 33,457）；高度场 `alpine/layout.py::_terrain_base` + `_grade`（沿路走廊贴合路面，谷底草甸基座 `55t + 85t²` + ridged 峰场 `430·t·ridge^2.6`(×`0.60+0.60·big`) + 300/130/62 m 三级岩架 `crag`/`ledge`/`grit` + 隧道山脊 `_tunnel_massif`） | 高度场 / 范围是 alpine 私有；`grid_mesh`、调色板可复用；Godot 走 `terrain_alpine.gdshader`（三平面 + 顶点色三权重归一化混合；掩码加低频抖动打碎分界；三层各双尺度贴图 + 双尺度法线；草甸大尺度冷暖斑块、裸岩 8 倍大尺度明暗斑 + 冷暖变化 + 陡壁竖向水渍条纹、雪面大尺度起伏） |

> 地形 z 36.7..650.5 m；雪线 `SNOW_LINE = (310, 430)`（陡坡衰减 `SNOW_STEEP_FADE = 0.30`，雪掩码均值 0.158）；高处裸岩 `ALPINE_HIGH_ROCK = (250, 360)`；岩壁阈值 `ALPINE_ROCK_SLOPE = (0.80, 1.30)`（tan 坡度，`ROCK_SLOPE_JITTER = 0.30` 用 38 m 噪声打散草 / 岩边界）；隧道山脊脚印强制裸岩（`tunnel_rock_weight`）。
> 高度场用的噪声是 `alpine/layout.py` 本地 `_p2` / `_fbm` / `_ridged`（和 `math_kit.perlin2` 同一套格点哈希，但修正了顶部角点偏移 `fy - 1`，否则每格线都有台阶 —— atoll 的资产吃的是旧版，保持不动）；山脊与岩架用 `_ridged`（`1 - |n|`，零交叉处成尖脊）。
> 没有 `Water_Surface` / `Water_*` 材质（`Water` 集合为空）。

## 7. 预览对象（不导出到游戏）

| 家族 | 对象 | 集合 | 生成 | 说明 |
| --- | ---: | --- | --- | --- |
| `Cam` | 6（`Cam_Start` / `Cam_Climb` / `Cam_Hairpin` / `Cam_Valley` / `Cam_Aerial` / `Cam_Top`） | Sky | `alpine/scene_setup.py`（`RENDER_PRESETS`） | 预览渲染机位；`build.py -- --render` 出图到 `renders/` |
| `Sun` | 1 | Sky | `lib/scene_kit.py` | 预览灯光；游戏里的太阳 / 天空由 `CarSpecs.TRACKS["alpine"]` 环境参数生成 |

## 8. 验收（`make map-check MAP=alpine`）

只读交付文件（`alpine.blend` / `alpine.glb` / `alpine.route.json` / `track_centerline.json` / `route_trace.json`），结果写 `verify_report.json`（**44 项**）。检查项覆盖：路线与参考描线一致（max deviation < 4 m）、顺时针、4.4 km 闭环、高程剖面多坡度（见 §1）、平面横断面 / 坡度跟随 / 2..4° 倾角、路缘红白、双护栏全程覆盖、13 门架 + 横幅无字满幅 + 5 盏起步灯、起跑线位置、无发车格、标牌文字为 mesh、地形三层 + masks、植被 / 岩石种类与离路距离、花岗岩巨石材质、**隧道结构 / 净空与顶灯 / 不压门架 / 碰撞走廊已清空 / 顶灯自发光**、**布景（雪杆 / 木屋 / 栅栏 / 草垛 / 原木 / 路牌）数量与离路净距、不落隧道跨内**、无海 / 沙滩道具、Godot 轴向 route.json 一致（含 spawn 8.0 m）、实例化 / 三角预算。
