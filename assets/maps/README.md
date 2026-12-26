# 模型地图资产目录（`assets/maps/`）

**一张地图一个目录**，目录名 = 地图 id（必须和 `scripts/game/car_specs.gd` 的 `TRACKS` / `TRACK_ORDER` 里的 key 一致）。
地图就是 Blender 建好的一个 `.glb` —— 路面、地形、布景、碰撞全在模型里，游戏不再程序化生成。
两端（Blender 脚本 ↔ Godot）在材质名、顶点色通道、UV 单位、节点名、`route.json` 上的完整契约见 [`docs/blender-godot.md`](../../docs/blender-godot.md)。

```
assets/maps/<id>/
├─ <id>.glb            整张地图（Godot 导入，.import 一起入库）：
│                      几何 + 纯色材质 + 顶点色 + COL_* 碰撞网格；不含相机 / 灯光 / 动画
├─ <id>.route.json     路线数据（Godot 轴向）：起终点与朝向（通用标记门）、可选发车位 spawn、检查点、中心线
├─ <id>_shot_1.png     选图页四宫格里的实机景色照 1（960×540，`make map-shot`，终点线前直道）
├─ <id>_shot_2.png     实机景色照 2（路面最低的一段；atoll = 跨海木栈桥，alpine = 低段山谷草甸，cliff = 最高垭口，tokyo = 高架首都高速）
├─ <id>_shot_3.png     实机景色照 3（曲率最大的弯前）
└─ <id>_shot_day_1..3.png  （仅 tokyo）白天档同机位景色照（`capture_map_art.gd -- tokyo day _day`），不入选图四宫格
```

选图页的四宫格 = 这 3 张实机景色照（自由风景机位，不拍车）+ 1 张路线图（路线轮廓 / 起点箭头由选图页用同一份 `route.json` 中心线现画，不存图片）。

## 游戏怎么读它

| 位置 | 作用 |
| --- | --- |
| `scripts/core/map_asset.gd`（`MapAsset`） | 游戏侧唯一读取口：`has_model()` / `model_path()` / `route()` / `start_spec()` / `start()` / `checkpoint_specs()` / `gate_specs()` / `chains()` / `length()`；起终点与检查点统一成通用标记门 `{ kind, index, s, position, forward, yaw }`；过线原语 `gate_crossing(gate, from, to, half_width)`（沿 forward 过线 +1 / 反向 -1 / 横向超宽 0）与 `start_line_crossed(map_id, from, to)`（以起跑线真实位置 + 路宽为平面） |
| `RaceSession._build_map_from_model()` | 用 `CACHE_MODE_IGNORE` 载入 `.glb`（每局独立 Mesh / 材质）→ 实例化 → `MapMaterials.apply(model, water_cfg, rain, window_glow)` 换写实材质（雨天叠 `WET` 湿化，`window_glow` 是天气的窗户发光系数）→ 把 `COL_*` 变成碰撞体 → 按 `route.json` 建通用标记门（`Gates` 节点：起终点 `StartFinish` + 检查点 `CheckpointNN`）；`_build_environment()` 在天气 `rain > 0` 时挂 `RainOverlay` 雨丝遮罩（`scripts/game/rain_overlay.gd` + `rain_screen.gdshader`） |
| `scripts/game/map_materials.gd`（`MapMaterials`） | 材质写实化：按 glb 材质名换贴图 PBR 材质（`MATERIALS` 表），关掉「顶点色当 albedo」；地形三层交给 `terrain_blend.gdshader`（atoll）或 `terrain_alpine.gdshader`（alpine / cliff / tokyo）；水面交给 `water.gdshader`（`WATER` 表）；植被交给 `foliage.gdshader`（`FOLIAGE` 表）；鱼群交给 `reef_swim.gdshader`（`SWIM` 表，按顶点色 / UV 摆尾 + 群游）；珊瑚 + 珠光贝壳交给 `coral.gdshader`（`CORAL` 表，脑纹 Voronoi / 扇面放射肋 / 鹿角环纹 / 珠光虹彩）；建筑窗户交给 `building_window.gdshader`（`WINDOW` 表，程序化室内灯 / 百叶 / 窗帘 / 窗框 / 污渍 + 窗洞进深 / 室内视差 / 片区亮暗 / 夜玻璃反光 / 店面纵深，随天气 `window_glow` 收放）；混凝土外墙（`City_Concrete*`，`WALL` 表）交给 `city_wall.gdshader`（三平面贴图 + 夜间压暗 `NIGHT_DIM` / 街道暖光渗出 / 竖向水渍 / 层间暗带 / 雨天湿化）；玻璃幕墙与屋顶仍按 `NIGHT_DIM` 夜间压暗；天气 `rain > 0` 时按 `WET` 表湿化路面 / 路缘 / 混凝土（roughness 降 + albedo 压暗 + 清漆水膜），水面另由 `water.gdshader` 的 `rain_ripple` 叠雨点圆环涟漪 |
| `CarSpecs.TRACKS["<id>"]` | 显示名 `display` / 3 张实机景色照 `shots` / 天空·太阳·雾·曝光（环境参数只在这里给）；可选 `weather_over` 做地图级「按天气覆盖」（叠在通用 `WEATHERS` 之后，用于默认 env 不是白天的图，如 tokyo 的 `day` 晴天）；选图页只显示地图名，走 `locales` 的 `map.<id>.name` |
| `CarSpecs.TRACK_ORDER` | 选图页列出来的地图（目前有 `atoll` / `alpine` / `cliff` / `tokyo`；顺序即选图页左列顺序） |

## `atoll`

- 4.6 km / 16 弯 / 顺时针，路宽 12 m，最小弯半径 17.6 m；跨海段 420 m 木桥面（路面降到 1.0 m，陆上 2.6 m）。
- 检查点 12 个（`route.json` 的 `checkpoints`），门架是模型里的静态几何（`Sign_Gantry_*` + `_Banner` + `_Hang`：横幅无文字、满幅 0.55 m 方格 20×2（11.0 × 1.10 m，无边框），起点与检查点统一蓝白棋（起点靠倒计时灯区分），加 9 条吊带；Godot 侧 `banner.gdshader` 给横幅加布面风吹 / 褶皱 / 透光），过线判定是 session 按 `route.json` 摆的 Area3D（`Gates` 节点：起终点 `StartFinish` + `Checkpoint01..12`）；判定按线的**真实位置**：`MapAsset.gate_crossing()` / `start_line_crossed()`（`scripts/core/map_asset.gd`）以门中心 + forward 平面的有符号过线为准（横向超出半路宽不算），起跑线几何、`route.json` `start`、门 0 共用同一采样（`test-map` 验起跑线质心 / 宽度 + 门平面一致）。
- 起步倒计时：起点门架桁架横梁正面、横幅上方贴一块灯盘（中心 6.70 m），5 盏灯（`Sign_StartLight_01..05`，外壳 `Sign_StartLight_Housing`）。进入赛道后每 0.8 s 亮一盏红灯（0.5 s 起），5 盏全亮停 0.8 s → 全灭 + 闪绿 GO（1.2 s）；倒计时结束前驾驶输入被锁（手刹 + 离合锁车，转向保留），HUD 居中大字同步显示 5..1 / GO。见 `scripts/game/start_lights.gd` + `session.gd`。
- 起跑线 / 发车格：路面起终点线是纯白 0.45 m 横带（全路宽 12 m，`Track_StartLine`，不画棋盘格 —— 棋盘格只在 13 座门架横幅上，避免视觉重复）；后方 12 个交错发车格框（`Track_Markings`）+ 双位格号 `01`–`12`（`Track_SlotNum_01..12`，平贴内倾路面、读向朝驶来车手）；首排 8 m 对齐 `spawn`（同读 `layout.SPAWN_BACK_M`），往后每 8 m 一排、横向交替 ±2.6 m。
- 发车位：车出生在起终点线**后方 8 m**（`layout.SPAWN_BACK_M`，`route.json` 的 `spawn` 字段），镜头里能看到完整的门架 + 倒计时灯 + 横幅；起步后过线进入第 1 圈。门架与 `StartFinish` 通用标记门仍在起点线上（`start` 字段）。
- 环境参数（`CarSpecs.TRACKS`）：天空 HDRI `kloofendal_48d_partly_cloudy_puresky`（4k，`sky_energy` 0.7、`sky_rotation` 偏航 +2.1° 把贴图里的太阳转到 `sun_rot` 同方向）、`sun_rot` (-48, -32, 0)（太阳高度 48°）、`ambient` 0.45、曝光 0.75 —— 这是默认天气 `day` 的画面。天空由 `scripts/game/sky_drift.gdshader` 采样（`session.gd::_build_environment` 用 `ShaderMaterial` + `Sky.PROCESS_MODE_INCREMENTAL`，以同样 `SKY_COORDS` 映射做小振幅云漂移 / 呼吸；shader / 贴图缺失退回 `PanoramaSkyMaterial`）。选图页右列是 5 档天气图标卡（`CarSpecs.WEATHERS`：`day` 白天 / `dawn` 清晨 / `sunset` 日落 / `overcast` 阴天 / `night` 夜晚，见 `TRACKS["atoll"]["weathers"]`），默认选中地图的 `weather` 档（atoll = `day`），选择不落盘；图标在 `assets/icons/weather/`（Meteocons，MIT），非 `day` 档走程序化渐变天空并同时覆盖太阳 / 雾 / 曝光 / 水面参数（`weather_env()` / `weather_water()` 合并，键名写错会被 `test-map` 挡下）；`overcast` 阴天档另配 `rain: 0.85` 下雨（全屏雨丝遮罩 + 路面 / 路缘 / 混凝土湿化 + 水面雨点涟漪，都由天气表 `rain` 统一开关）。见 [`assets/textures/README.md`](../textures/README.md#天空-hdrisky)。海面平面 ±4386 m，相机 far 已调到 9000 m（`camera_rig.gd`）。
- 鱼群 / 海边道具：鱼群（材质 `Fish_Orange/Blue/Yellow`）用 `reef_swim.gdshader` 做整群慢转 + 上下浮动 + 摆尾（顶点色 `Swim` 编码侧向轴、UV 给尾重 / 相位）；沙滩遮阳伞 + 毛巾（`beach_kit.towel_mesh` 两层布 + 卷边 + 圆角 + 织纹色带，红 / 奶油布身交替，逐顶点贴地形） + 冲浪板 + 船 + 皮划艇 + 沙滩木箱、泻湖浮标、栈桥救生圈 + 木箱（`source/maps/lib/beach_kit.py`，材质 `Prop_*` 走 glb 平色 —— 设计 sRGB 在 `palette.py` 按 `srgb=True` 转线性写入 Base Color，Godot 导入后还原为设计色）。各类数量见 `source/maps/atoll/OBJECTS.md`。


## `alpine`

- 4.4 km / 16 弯 / 顺时针，路宽 12 m，最小弯半径 16.2 m；路线照用户提供的 Zandvoort（2009 Chicane）路线图描线（`source/maps/alpine/route_reference.png` → `trace_route.py` → `route_trace.json`，`layout.py` 放大到 4.4 km）。山路版设施：双侧连续护栏 + 13 座门架 + 距离牌 / 箭头牌，**没有**维修区 / 发车格 / 轮胎墙 / 跨海栈桥 / 水面。
- 隧道（`layout.TUNNELS` + `alpine/tunnel.py`）：两段岩石隧道 `T1` s 1055–1200（145 m，山体 30 m）/ `T2` s 4100–4260（160 m，山体 34 m），均避开门架 ≥ 38 m。高度场在跨度内叠山脊并强制裸岩，`terrain.py` 按 `tunnel_cut_cells` 在走廊开槽 + 删 `COL_Terrain` 走廊碰撞（洞内只靠路面 / 护栏）；`tunnel.py` 建 `Tunnel_Cap` / `Tunnel_Headwalls`（`Terrain_Rock` + `masks` 顶点色，走地形 shader）、`Tunnel_Liner`（墙半宽 9.6 m / 拱顶 7.9 m，`Tunnel_Concrete`）、`Tunnel_Portals`（`Tunnel_Concrete` / `Tunnel_Concrete_Dark` / `Tunnel_Portal`）、`Tunnel_Lamps`（42 盏，`Tunnel_Lamp` 自发光，Godot `MapMaterials.LAMPS`）。
- 布景（`alpine/scenery.py`，全部 `Prop_*` 材质）：雪杆 285（红白条带，护栏外每 24 m 双侧）、高山木屋 7（3 个变体：石基 + 木墙 + 悬挑坡屋顶 + 烟囱 + 窗 / 门 / 阳台，在 `clear+14..47 m` 的平地、正立面临路）、牧场栅栏 60 块（5 段 × 12 块 2.6 m 双柱双横杆）、草垛 34、原木堆 7、徒步路牌 4；占地记进 `layout.CLEAR_ZONES`，树 / 灌木 / 巨石避开；Godot `MATERIALS` 给木屋 / 栅栏 / 草垛 / 原木 / 路牌木料配 `weathered_brown_planks` / `reed_roof_04` / `concrete_wall_009` 三平面，`NOISE` 给雪杆漆面 / 路牌板 / 木屋玻璃。
- 高程剖面：5 项周期谐波（`layout.py::Z_HARMONICS`）→ 路面 z 37.6–109.8 m、纵向坡度 -9.1%–+9.9%、2 段上坡 + 3 段下坡；起点直道 |grade| < 1%，近距路段 |Δz| ≤ ~1.5 m（走廊不叠台）。
- 地形：`Terrain_Alpine_Range`（3 m 细格 ±600 m 内、外圈几何增长到 ±2.6 km，z 36.7–650.5 m）；谷底草甸抬升 + ridged 噪声的尖峰 / 岩脊（山脊 450–650 m，路谷 80–110 m）；顶点色 `masks` R=裸岩 / G=草甸 / B=积雪，材质 `Terrain_Grass` / `Terrain_Rock` / `Terrain_Snow` 由 `terrain_alpine.gdshader` 按三层归一化权重混合（三平面投影；掩码加低频抖动打碎笔直分界；三层各双尺度贴图 + 双尺度法线；草甸大尺度冷暖斑块；裸岩层加岩层拉伸 + 8 倍大尺度明暗斑 + 冷暖变化 + 陡壁竖向水渍条纹；雪面大尺度起伏）；雪线 `SNOW_LINE=(310, 430)`（陡坡衰减 `SNOW_STEEP_FADE=0.30`）、高处裸岩 `ALPINE_HIGH_ROCK=(250, 360)`、裸岩坡度阈值 `ALPINE_ROCK_SLOPE=(0.80, 1.30)`（`ROCK_SLOPE_JITTER=0.30` 打散边界）。
- 植被 / 岩石：针叶树 1850 棵（`flora_kit.conifer_mesh`，`Pine_Trunk` / `Pine_Needle`，Godot 走 foliage shader：树干三平面树皮 + 折叶枝卡 `cut=1`；`flora.py` 用 `grove()` 噪声场分林带与空地，靠树线树更矮、隧道山脊不种）、阔叶树 72（林缘小树丛）、灌木 900（林缘 + 路侧带）、草 6859（护栏外连续草带 + 路廊外排 + `drift()` 草甸漂移斑块，每簇 2–4 株）；花岗岩巨石 190（`Rock_Granite`，`MATERIALS` 表走 `rock_08` 三平面；地形裸岩层 `Terrain_Rock` 用 `rock_face_03` 三平面）。
- 环境参数（`CarSpecs.TRACKS["alpine"]`）：沿用 `kloofendal_48d_partly_cloudy_puresky` HDRI 与 `sun_rot (-48, -32, 0)`（与 atoll 同一套天空 / 太阳方向），雾略浓（`fog_density` 0.00012）给山谷纵深；天气档位同 atoll 5 档；没有 `water` / `birds`（无海面无海鸥，`test-map` 对缺水面材质的地图跳过涟漪断言）。
- 发车位：同样在起点线后方 8 m（`spawn` 字段）；起跑线是纯白横带（`Track_StartLine`），没有发车格框 / 格号（`build_markings(grid=False)`）。
- 物体与生成代码：见 [`source/maps/alpine/OBJECTS.md`](../../source/maps/alpine/OBJECTS.md)（数据版 `objects.json`）。

## `cliff`

- **开放式（非闭环）盘山悬崖赛道**，悬崖外侧是海：4.83 km / 2418 采样 / ds 2 m，路宽 12 m，内倾 ≤ 4°，最小弯半径 **15.0 m**（7 个 15 m 级发卡弯，12 个 R < 25 m 的弯）；路线全新构造（`layout.py`，纯 numpy 世界米坐标），拓扑是**两列蛇形绕岬角**：西列东行爬升 → 顶连接（最高点 z ≈ 146.6 m，垭口 s ≈ 2262 m）→ 东列东行下降 → 终点直道 360 m 折返。路线不自交（非局部最近中心线间距 42.1 m）。
- **开放路线约定**（本轮给共享库新增的通用能力，atoll / alpine 回归不变）：
  - `route.json` 写 `closed: false`，并多一个 `finish`（末采样点的门）；`start` 在 s = 30 m（`i_start = 15`，留 30 m 引道），`spawn` 在 s = 22 m（起点线后方 8 m），`checkpoints` 12 个（s 372..4464），`finish.s = 4834.31`。
  - 中心线是**非 cyclic** 曲线（`Track_Centerline`）；`Track_FinishLine` 是终点横带（原有 `Track_StartLine` 在起点线）；门架 = `START_FINISH` + `CHECKPOINT_01..12` + **`FINISH`**（14 座）；无发车格 / 无维修区。
  - Godot 侧 `MapAsset.is_closed(id)` 读 `closed`；`minimap.gd` 已按它处理（不闭合链、不补缝）；`test_model_map.gd` 按 `closed` 分支（open 检 `finish` 字段 + 首尾距离 > 100 m）。
  - 游戏本身没有圈数 / 过线判定逻辑（`gate_specs` 只用于 Area3D、小地图、选图页），所以开放路线不需要改比赛流程。
- 高程剖面：z **43.5 – 146.6 m**（relief 103.1 m），纵向坡度 **−9.35 % – +8.23 %**（|g| > 5 % 占 50 %，> 10 % 为 0）；2 段上坡（+51.6 / +52.0 m）+ 4 段下坡。
- 护栏 / 石墙：**海侧**连续石砌护墙 `Parapet_Sea`（`Prop_Stone_Parapet`，0.92 m 墙身 + 压顶，全路线，`Barriers`）+ 每 24 m 一根轮廓桩 `Delineator`（194 个）；**山侧**只有 W 型钢护栏 `Barrier_Guardrail` + 低石挡土墙 `RetainingWall`（`Prop_Stone_Wall`）。护栏单侧由 `track_kit.build_guardrails(side_masks=...)` 逐采样按 `layout.sea_sign(tr)` 判边。
- 布景（`cliff/scenery.py` / `cliff/props.py`，材质见 `palette.py`）：灯塔 1 座（(0, −623.8) 基座 z = 22.3，高 30.2 m，红白条带 + 灯室 emission 8.0）、沿海石屋 3 栋（`CoastHouse_0..2`）、观景台 1 座（最高垭口，木甲板 + 栏杆 + 投币望远镜）、凸面后视镜 14 面（每个 15 m 发卡弯一面）、海蚀柱 / 礁石 / 路侧与坡面巨石 260 块（`Rock_Coast`，其中 48 块泡在海里）。
- 地形：`Terrain_Coast_Range`（3 m 细格 ±640 m × −800..−120，外圈几何增长到 ±2.8 km，z −29.7..543 m）；顶点色 `masks` R 裸岩 / G 草甸 / B 干草，材质 `Terrain_Grass` / `Terrain_Rock` / `Terrain_DryGrass`；Godot 侧复用 `terrain_alpine.gdshader`，第三层 `Terrain_DryGrass` 接 shader 的 `snow_*` 槽（`MapMaterials.TERRAIN_CLIFF_LAYERS` / `TERRAIN_CLIFF_UNIFORMS`，材质族名 `Terrain_Cliff`）。`COL_Terrain` 是 6 m 步长的全网格碰撞（崖坡太陡，不用 atoll 的 14 m 片）。
- 水面：单一 `Water_Surface`，**只有 `Water_Ocean`**（`water_kit.build_water(materials=["Water_Ocean"])`，无泻湖 / 珊瑚 / 鱼群）；z = 0 平面 ±3.2 km，加密带 7 m 格，顶点色 `Wave` = `smoothstep(0, 18, −terrain_base)`。
- 植被：针叶树 1500（`flora_kit.conifer_mesh`，树线 285 m、海拔下限 z > 12 m 不长）、阔叶树 60、灌木 800、草 5534（路侧带 2600 + 草甸 2934）；全部带 `Wind` 顶点色与叶卡 UV，Godot 走 foliage shader。
- 环境参数（`CarSpecs.TRACKS["cliff"]`）：沿用 `kloofendal_48d_partly_cloudy_puresky` HDRI 与 `sun_rot (-48, -32, 0)`（与 atoll / alpine 同一套天空 / 太阳方向），`fog_density` 0.00009，海鸥 5 群（`birds`，横向全在海侧 −58..−82 m，高度 22..30 m）；天气 5 档同 atoll。
- 物体与生成代码：见 [`source/maps/cliff/OBJECTS.md`](../../source/maps/cliff/OBJECTS.md)（数据版 `objects.json`）。

## `tokyo`

- **东京城市夜景 · 闭环赛道**（街头路网 + 高架首都高速）：4.73 km / 2363 采样 / ds 2 m，路宽 12 m，内倾 ≤ 2.64°，最小弯半径 **22.0 m**（4 个 R22 街角圆角 + 4 个大圆角 R140 / R280 / R140 / R100）；路线沿 140 m 正交街网走一段街面，再由 R140 上匝道爬上 **z = 11 m** 的高架（2152 m / 37 %），沿高架南下绕大弯回到街面下匝道。路线全程顺时针，坡度 −5.5 % – +5.0 %。
- **街面可见护栏**：`City_RaceBarrier`（`Barriers` 集合，`barriers.py`）沿街面双侧扫出 —— 1.4 m 宽混凝土基座（下部下沉 1.07 m 不悬空）+ 0.6 m 红白交替板条（每 4 m 换色）+ 钢顶盖，路面以上总高 1.04 m，线位正好压在 `COL_Barrier`（`BAR_OFF = 7.4` m + 街角 0.6 m）上，玩家不会再撞空气墙（2 run、5148.2 m、46,296 tri）；高架段不铺，用桥上的混凝土护墙，`bar_off` 在 `z ≥ 0.30` 收窄到 6.2 m 藏进护墙内侧面 6.35 m。没有维修区 / 发车格 / 轮胎墙 / 水面 / 海鸥 / 隧道。
- 起点线在 **s = 70 m**（`START_LINE_S = 70`，`i_start = 35`；接缝在 s = 0 那段直道的中点），`spawn` 在 s = 62 m（线后 8 m）；起跑线是纯白 0.45 m 横带（`Track_StartLine`），不画发车格框；13 座门架（`START_FINISH` + `CHECKPOINT_01..12`，其中 6 座立在高架段，用 `City_Gantry_Piers` 的混凝土基柱），起跑灯 5 盏同其它图。
- 高架（`expressway.py`）：`City_Expressway_Deck`（半宽 6.95 m、厚 1.8 m 箱梁）、`_Parapet`（两道 0.85 m 混凝土护墙，lat 6.35–6.85 m —— 高架段的可见边界）、`_Piers`（58 根桥墩，36 m 一根）、`_Markings`（中心虚线 4 m / 12 m 周期 + 匝道导流线）。
- 城市（`city.py`）：街网 80 个街区（128 × 128 m 垫板 `City_Blocks` 76 个 + 4 个公园 `City_Park_Pads`，4 个 R22 街角块切四分之一圆角，保留半径 13.6 m）、`City_Markings`（中心虚线 1918 段 + 斑马线 3036 quad，都避开路线）、**258 栋楼房**（**19 套原型** 5 塔 / 5 中 / 9 低：**每扇窗是一片贴墙 quad**（UV + 顶点色把 `seed / 室内样式 / 上下渐变` 交给 Godot `building_window.gdshader` 程序化出灯光 / 百叶 / 窗帘 / 窗框 / 污渍），每层每面 12 / 18 个独立窗格按排 Markov 聚类出「暗 / 暗档 / 亮档 / 电视蓝光」，关灯窗格放暗玻璃 `City_Window_Dark`（白天是玻璃不是洞），每层窗台阴影线；裙楼拆成独立橱窗开间 + 霓虹店招；竖肋、腰线、阳台、百叶设备间、水塔、竖向霓虹招牌堆叠；73 塔楼 / 115 中层 / 70 低层，5 点足迹 + bleed 避让街面 9.5 m / 高架 14 m）、**外圈环带** `City_Outer_Pads`（4 条 60 m 宽人行道垫板，x ±566–626 / y ±706–766）+ `City_OuterBldg` **74 栋**（复用同 19 套原型，13 塔 / 30 中 / 31 低，都在街网网格外、细地形内）、三座地标（`TokyoTower` z_max 134.1 m、`Skytree` 173.3 m、`City_Station` 18.6 m）、**156 栋远景天际线**（细网格外、半径 ≤ 1.9 km；屋顶有女儿墙 / 偏心设备间 / 水塔 / 四坡 · 人字 · 两级退台三种冠顶）。
- 街景（`props.py`，全部先过 `layout.pad_on()` + 路线净空 + `Spacing(2.5)`，没有一件悬空）：路灯 **934**（3 盏/街块边，暖 595 / 冷 339）、信号灯 138、售货机 90、**行道树 647**（2 套共享 mesh）、**电线杆 523 + 电线 495 跨**、**停放车 934**（7 色，贴路缘停在赛道不走的街边）、**公交站 136**（3 套原型，带顶棚 + 长椅 + 广告灯箱）、街道小品 156 长椅 + 397 垃圾桶 + 341 配电箱 + 362 路牌（3 套路牌色）。`verify` 的 `city_props_on_sidewalk_pads` 验 3724 个街面道具 `off_pad = 0`、z 偏差 ≤ 0.03 m。
- 植被：4 个公园街块里的阔叶树 128 + 针叶树 53 + 灌木 330 + 草 1000（`flora_kit`，Godot 走 foliage shader）。
- 地形：`Terrain_City_Ground`（5 m 细格 ±640 × ±780 m，外圈几何增长到 ±2.2 km；z −0.25..0 m，只在街面路段向下挖 0.25 m 让路面齐平）；顶点色 `masks` R 街道沥青 / G 人行道 / B 公园，材质 `Terrain_City_Road` / `_Pave` / `_Park`；Godot 侧复用 `terrain_alpine.gdshader`（`MapMaterials.TERRAIN_CITY_LAYERS` / `TERRAIN_CITY_UNIFORMS`，材质族名 `Terrain_City`：`Pave` 接 `grass_*`、`Road` 接 `rock_*`、`Park` 接 `snow_*`）。`COL_Terrain` 是 8 m 步长地面碰撞片。
- 夜景灯光：**25 个自发光材质**（窗带暖 / 冷 / 白三档 × 亮 / 暗档 + `City_Window_TV` 电视蓝光、8 色霓虹、暖 / 冷路灯、红 / 绿信号灯、楼顶障碍灯、地标塔身灯带、屋顶广告屏），glb 里带 `emission_strength` 1.3–5.0，Godot 侧由 `MapMaterials.LAMPS` 显式接管并把能量压低（亮窗档 1.25–1.45 / 暗窗档 0.34–0.42 / TV 0.75、霓虹 2.0–2.4、路灯 2.8–3.0、信号 2.4–2.8、障碍灯 4.2、大面积白灯条 1.0），避免夜景曝光下 ACES 把窗带冲成纯白；亮窗芯 / 霓虹刚好过夜色档辉光阈值 1.10 起小光晕，白灯条压在阈值下不起团状雾。**8 个窗户材质**（7 个 `City_Window_*` + `City_Window_Dark`）走 `MapMaterials.WINDOW` 表 → `building_window.gdshader`（程序化窗户：4 种室内样式、窗框 / 竖梃 / 横档、污渍、每窗亮度抖动；夜间写实结构：窗洞进深暗环 + 檐影、室内视差、按墙面世界坐标的片区亮暗分组、玻璃 Fresnel 反光、店面纵深；发光强度随天气 `window_glow` 线性收放，白天 = 0 只剩玻璃 + 百叶 / 窗帘 + 反光，新加的夜间项都乘 `glow` 白天观感不变）；**3 个混凝土外墙**（`City_Concrete/_Dark/_Light`）走 `MapMaterials.WALL` 表 → `city_wall.gdshader`（三平面贴图 + 夜间压暗 `night_dim`（= `NIGHT_DIM` 0.34/0.34/0.38）+ 街道暖光自下而上渗出 12 m + 竖向水渍 + 每 3.7 m 层间暗带 + 雨天 `wet`），夜间项同样乘 `glow`；玻璃幕墙 / 屋顶（`City_Glass/_Blue`、`City_Roof`）仍由 `NIGHT_DIM` 按 `window_glow` 乘 albedo（夜 0.55 / 0.40）。7 个混凝土件走 `MATERIALS` 三平面贴图（加 3 层地形共 10 条）、**23 个**玻璃 / 屋构 / 招牌底板 / 护栏漆面 / 车漆 / 路牌 / 街道家具走 `NOISE` 噪声、**8 个**湿面件进 `WET` 表（含护栏红白漆面；窗户材质与混凝土墙的雨天湿化走各自 shader 的 `wet`）。街道沥青 `Terrain_City_Road` 的乘色是 0.90（`MATERIALS`，比其它图路面 0.56 亮）：夜景里深色沥青线性 albedo 只有 ~0.07、街道又被楼群挡住月光，不提亮会在驾驶视角黑成一片。
- 环境参数（`CarSpecs.TRACKS["tokyo"]`）：**不挂 HDRI**（`sky_hdri` 空 → 程序化天空），默认天气 **`night`**（通用夜晚档：深蓝夜空、月光 0.65、冷蓝环境光补光 `ambient_color` (0.32, 0.38, 0.54) × `ambient` 1.05 走 `AMBIENT_SOURCE_COLOR`、曝光 1.32、前照灯倍率 `headlight` 6.0；夜空渐变在线性空间几乎为零，靠 SKY 环境光照不亮楼影里的街道，路面可见性另靠上面提亮的街道沥青），可选 `sunset` / `dawn` / `overcast`（弱光档车灯 2.0–2.2）与 **`day` 白天档**（通用 `day` 不带天空参数，tokyo 用地图级 `weather_over.day` 写一套城市晴天：`sky_top` (0.20, 0.42, 0.78)、`sky_horizon` (0.74, 0.84, 0.92)、`sun_rot` (-52, -128, 0)、`sun_energy` 1.55、`ambient` 0.55、`exposure` 0.95、`glow` 1.1、`headlight` 0.7、`window_glow` 0、`rain_chance` 0）；`weather_over` 同时把 tokyo 各档体积雾压薄（`night` 0.0020 / `sunset`·`dawn` 0.0022 / `overcast` 0.0020，通用档 0.012–0.016 是给海面 / 山地的，城市 100–300 m 内全是实心楼会糊成蓝雾），并给 `night` 档补夜景写实参数：`glow_threshold` 1.10 / `glow` 1.0（打开辉光时亮窗 / 霓虹起小光晕，辉光开关仍只听设置里的辉光项，默认关）、`ssao_radius` 2.4 / `ssao_intensity` 2.4（遮蔽半径从默认 1.2 放大到楼体尺度）、`fog_density` 0.00026；`art_spot2 = "high"` + `art_views` 把 3 张景色照的机位收进路面走廊（楼房离路线只有 9.5 m，`corner.side = 7 m`）。
- 白天景色照：`tokyo_shot_day_1..3.png`（`capture_map_art.gd -- tokyo day _day`，与夜照同机位，只改天气档；不入 `shots` 选图四宫格，用来验白天观感：楼体实心、窗格玻璃 / 百叶、晴天渐变与阴影）。
- 物体与生成代码：见 [`source/maps/tokyo/OBJECTS.md`](../../source/maps/tokyo/OBJECTS.md)（数据版 `objects.json`）。

### Blender 侧（源在 `source/maps/<id>/`，`.gdignore` 不让 Godot 扫）

可复用的地图素材与工具在 `source/maps/lib/`（公共库，新地图直接复用；模块表 / `layout` 协议 / 最低契约见 [`source/maps/lib/README.md`](../../source/maps/lib/README.md)）。
四张地图的物体清单：[`source/maps/atoll/OBJECTS.md`](../../source/maps/atoll/OBJECTS.md)、[`source/maps/alpine/OBJECTS.md`](../../source/maps/alpine/OBJECTS.md)、[`source/maps/cliff/OBJECTS.md`](../../source/maps/cliff/OBJECTS.md)、[`source/maps/tokyo/OBJECTS.md`](../../source/maps/tokyo/OBJECTS.md)（人读：分类表 + 生成代码 + 复用速查）和同目录 `objects.json`（机器可读，`make map-inventory` 生成）。

```bash
# 重新构建：写 <id>.blend / track_centerline.json / <id>.glb / <id>.route.json（MAP 默认 atoll）
make maps MAP=alpine
# 地图验收（只读交付文件，写 source/maps/<id>/verify_report.json）
make map-check MAP=alpine
# 重新导出物体清单（读 <id>.blend，写 source/maps/<id>/objects.json）
make map-inventory MAP=alpine
# 选图页的 3 张实机景色照（要开窗口）
make map-shot MAP=alpine
```

目录：

```
source/maps/
├─ lib/                 公共库（blender_kit / math_kit / palette / track_kit / route_export / water_kit / reef_kit / beach_kit / flora_kit / villa_kit / city_kit / street_kit / expressway_kit / scene_kit / verify_kit / inventory_kit）+ README.md
├─ atoll/               模板 + 海岛图（track / common / water 是 lib 的薄 shim）
├─ alpine/              山地图（track.py 直接调 track_kit 子函数跳过维修区 / 桥段）
├─ cliff/               悬崖海岸图（开放式盘山：`tr.closed = False`，无维修区 / 桥段 / 发车格）
└─ tokyo/               东京城市夜景图（街网 + 高架首都高速，街面红白护栏 + 外圈环带，楼房 / 街景 / 夜景灯光多）
```

四张图同构的目录内容（以 `<id>` 表示）：

```
<id>/
├─ scripts/          build.py 入口；layout / terrain / props / flora / verify / inventory 等地图私有脚本
├─ OBJECTS.md        物体清单（人读：总览 / 分类表 / 生成代码 / 复用速查）
├─ objects.json      物体清单（机器可读：objects / families / materials / collections）
├─ <id>.blend       可编辑源文件（中心线是曲线对象 Track_Centerline：闭环图 cyclic，开放路线非 cyclic）
├─ route_reference.png / route_trace.json  参考路线图与提取的中心线（只有 atoll / alpine 有；cliff / tokyo 的路线由 layout.py 直接构造）
├─ track_centerline.json 中心线采样（Blender 坐标，+Z 上；给 Path3D / AI 线用）
├─ renders/           各机位的预览渲染
├─ build_manifest.json  构建清单（面数 / 集合 / 材质 / 地形统计）
└─ verify_report.json   验收明细
```

## 模型里的硬约定（改名或删掉会**静默**坏掉，`make test-map` 会挡）

| 网格对象 | 内容 | 碰撞体分组 | 轮胎抓地 |
| --- | --- | --- | --- |
| `COL_Road` | 路面 12 m 宽（含 3–5° 内倾） | `RoadBody` → 组 `Road` | 沥青 |
| `COL_Shoulder` | 路肩到护栏之间的沙地缓冲区 | `MapGroundBody` → 组 `Grass` | 草地 |
| `COL_Barrier` | 护栏 / 轮胎墙的竖直面（墙） | `MapGroundBody` → 组 `Grass` | 草地 |
| `COL_Terrain` | 地形粗网格（步长按图：atoll 14 m / cliff 6 m / tokyo 8 m） | `MapGroundBody` → 组 `Grass` | 草地 |

- 每个 `COL_*` 在 Blender 里是 `hide_render=True` + 自定义属性 `collision=true`（glTF 的 `extras`）；游戏里 `session.gd` 还会把它设成不可见，并用 `Mesh.create_trimesh_shape()` 建碰撞体。
- 轮胎按碰撞体的**第一个 group** 查抓地力（`addons/gevp/scripts/wheel.gd` 的 `get_groups()[0]`）——`RoadBody` 的第一组必须是 `Road`。
- 轴向：Blender `(x, y, z)`（Z 上）→ glTF / Godot `(x, z, -y)`（Y 上）。`route.json` 已经换算好并在 `verify.py` 里逐点核对过。
- 检查点 / 起跑点由 `route.json` 给，不是从门架网格反推的 —— 门架是装饰，`route.json` 才是判定源。起终点（`start`）与检查点（`checkpoints`）是同一形状的通用标记门（`kind` / `index` / `s` / `position` / `forward` / `yaw`），换地图（模型可以不一样）也复用同一套游戏逻辑。车实际出生在 `spawn`（可选：起点线后的发车位，缺省 `start`），`MapAsset.start()` 读它。
- `route.json` 的 `closed`：缺省 / `true` = 闭环赛道（atoll / alpine / tokyo；atoll / alpine 的 `start.s = 0`，**tokyo 的起点线在 s = 70 m**）；`false` = 开放路线（cliff，起点终点分开），此时另有一个 `finish` 字段（末采样点的通用标记门，形状同 `start`），`start.s` 可以非 0（cliff 是 30 m 引道）。游戏 / 小地图 / 门禁 / 景色照机位都按 `MapAsset.is_closed(id)` 与 `start.s` 分支。
- 起点门架必须带 5 盏倒计时灯：`Sign_StartLight_01..05`（`Signage` 集合，各是独立 mesh 对象，材质 `Sign_StartLight`）+ 外壳 `Sign_StartLight_Housing`（`Sign_Board_Black`）。`make map-check` 的 `start_gantry_countdown_lights` 和 `make test-map` 都会验；模型缺灯时倒计时照常按时解锁，只是灯不亮（不报错）。

## 做一张新地图

0. 先看 [`source/maps/lib/README.md`](../../source/maps/lib/README.md)（可复用模块 + 地图私有 `layout` 协议 + 最低契约）和 [`source/maps/atoll/OBJECTS.md`](../../source/maps/atoll/OBJECTS.md)（素材清单 + 复用速查）。`lib/` 的 16 个模块（模块表见 [`source/maps/lib/README.md`](../../source/maps/lib/README.md)）直接可用，`layout`（路线 / 地形 / 海陆形状）和摆放逻辑要按新图写。
1. 在 `source/maps/<id>/` 建 Blender 工作区：照 `source/maps/atoll/scripts/` 的薄适配层改 `build.py` 的 `MAP_ID` 和输出路径（顶部把 `../../lib` 加进 `sys.path`，照 atoll 的 `common.py` / `track.py` 的 shim 写法）；含 `.gdignore` 由 `source/maps/.gdignore` 覆盖。
2. `make maps MAP=<id>`（实际是 `Blender -b --factory-startup --python source/maps/<id>/scripts/build.py -- --save`）→ `<id>.glb` + `<id>.route.json` 写进 `assets/maps/<id>/`；`route.json` 必须含 `start`（起终点通用标记门）、`checkpoints` 与 `closed`。
3. 实机景色照：`make map-shot MAP=<id>`（隐藏车辆、自由风景机位，自动截 3 个路段：终点线前直道 / 路面最低的一段 / 最急弯外侧）→ `<id>_shot_1..3.png`。
4. `scripts/game/car_specs.gd`：`TRACKS` 加一条（显示名、`shots`、环境参数与天空、可选天气档 `weathers` / 默认档 `weather`；天空和 atoll 不同时用 `"water": {"Water_Ocean": {...}}` 按材质覆盖水色 / 反射天空色，见 `MapMaterials.WATER` 注释），`TRACK_ORDER` 加 id；
   `locales/{en,zh_CN,ja}.json` 加 `map.<id>.name`（选图页只显示地图名，没有介绍文案）。
5. `make import`（导入 glb / png）→ `make test-map`（模型加载 / `COL_*` 碰撞 / 出生点 / 检查点 / 小地图）。

## 已知取舍

- `atoll.glb` 是数千个平铺的网格节点（共享 Mesh 资源）——桌面端没问题；要压 draw call 的话可以在 Godot 里把 `Palm_*` / `Shrub_*` / `Tree_*` / `Banana_*` / `Pandanus_*` / `Grass_*` / `Rock_*` / `Coral_*` 转成 MultiMeshInstance3D（模型不改）。
- 模型只带纯色材质与顶点色（`masks` 植被/礁石权重、`Wind` 摆动权重、`Wave` 水波权重、`Swim` 鱼群侧向轴在顶点色里）。**顶点色是数据不是颜色**：`MapMaterials.apply()` 会把所有材质的 `vertex_color_use_as_albedo` 关掉（否则 B 通道 0 会把地形 / 植物乘黑、乘黄），并把表里的材质换成贴图版（贴图集在 `assets/textures/pbr/`，映射表在 `scripts/game/map_materials.gd`）；地形沙 / 土 / 礁石由 `scripts/game/terrain_blend.gdshader` 按 `masks` 的 R（礁石）/ G（植被）平滑混合；`Barrier_Steel` / `Barrier_TireWall` / `Barrier_TireWall_Band` / `Track_Paint` / `Sign_Banner_White` / `Sign_Board_Black` / `Sign_Arrow_Yellow` / `Sign_Text_Black` / `Sign_Text_White` / `Shell_Conch` / `Shell_Scallop` / `Shell_Cowrie` / `Pit_Roof` / `Pit_GarageDoor`（条纹卷帘门）/ `Pit_Glass` / `Pit_Trim`（大楼腰线 / 雨棚 / 门窗框等深色金属件）/ `Villa_Glass` 走 `NOISE` 表，保留 glb 原色 / 金属度，叠一层运行时生成的粗糙度 + 法线噪声（条纹档另有程序生成的板条贴图，三平面）；`Fish_*` 改走 `SWIM` 表 → `scripts/game/reef_swim.gdshader`（`cull_disabled` 双面；顶点阶段整群绕本地 Y 轴慢转 + 上下浮动 + 按 `COLOR.rgb*2-1` 解出的侧向轴摆尾，`UV.x` 尾重 / `UV.y` 相位）；珊瑚（`Coral_Brain` / `Coral_Staghorn_*` / `Coral_Fan_*`）+ 珠光贝壳（`Shell_Nacre` / `Shell_Nacre_Pink` / `Shell_Cowrie_Lip`）走 `CORAL` 表 → `scripts/game/coral.gdshader`（0 几何，花纹由网格局部坐标推出来：脑纹 3D Voronoi 沟槽、扇面方位角放射肋 + 径向细纹、鹿角生长环纹 + 枝梢提亮、珠光面视角相关 Fresnel 虹彩）；`Prop_*`（海边道具）不在表里，直接沿用 glb 平色（只关顶点色乘色；这些材质的设计 sRGB 色在 `palette.py` 里按 `srgb=True` 先转线性写进 Base Color，glb 默认直接把 sRGB 当线性会让红伞发粉、奶油变白）。
- **水面**（`Water_Lagoon` / `Water_Ocean`）是 `scripts/game/water.gdshader`：按屏幕深度算垂直水深——透传背景按 `exp(-深度 × absorb_rgb)` 做 RGB 分通道吸收（浅水偏青、深水偏蓝），水色 = 浅→深渐变色 × 低频斑驳噪声，不透明度 `1 - exp(-深度 × absorb)`；屏幕纹理做折射（背景走 `EMISSION`，水体走 `ALBEDO`，`ALPHA = 1` 手动合成）；波浪 = 4 层噪声法线（错位滚动 + 泡沫噪声域扭曲 + 近远两层按距离淡出）+ 3 道解析正弦波坡度（补远海被 mip 抹平的波面，反射才不会被地平线白吃掉）；Fresnel 天空反射用解析渐变（`sky_horizon` → `sky_zenith`，反射向量朝下的面片取深水色）写进 `EMISSION`，太阳高光交给引擎（`roughness` 由噪声调制）；岸线泡沫带宽随正弦涌动推拉（`foam_runup`）、噪声两层打散，外海另有浪尖白沫（`crest_foam`，`smoothstep(60, 300)` 按相机距离淡出，否则百米外泡沫噪声逐像素欠采样会打成雪花点）。波浪法线 / 泡沫噪声是运行时 `NoiseTexture2D` 生成的（不入库），参数在 `MapMaterials.WATER` 表（默认值按 atoll 白天 HDRI 调；换不同天空的新地图在 `CarSpecs.TRACKS[<id>]["water"]` 里按材质覆盖任意键 —— 水色 `shallow` / `deep` / `absorb_rgb`、反射天空 `sky_horizon` / `sky_zenith`、`refl_strength` 等，部分覆盖即可，`session.gd` 传给 `MapMaterials.apply(model, overrides)`，键名拼错会被 `test-map` 挡下；天气档位的 `WEATHERS[<weather>]["water"]` 用同一套键，按「地图 water ← 天气 water」叠上去）；水面网格不投影（`cast_shadow` 在 `apply()` 里关掉，否则水下地形被挡光发黑）。地形 shader 另按世界 y（水位线 y=0）叠**水位线湿沙带**（压暗 + 降粗糙度）和**水下焦散**（两层移动等值线噪声，`caustic_noise` 运行时生成，透过水面看得见；亮度和颜色压到 `0.34` / `(0.58, 0.85, 0.92)`，太亮会把水下珊瑚洗成白色）。**平面反射**：`scripts/game/water_reflection.gd`（`WaterReflection`）把主相机关于水面 y=0 镜像后渲染进半分辨率 `SubViewport`（镜面相机在水下往上看，水下地形 / 水片背面被剔除，不用斜裁剪面），`water.gdshader` 按 `1-SCREEN_UV.x` + 波浪斜率扰动采样当反射色（`reflection_enabled` / `reflection_gain`，默认 0.65）；没有绑定反射缓冲时退回解析天空反射。**顶点波浪**：`Water_Surface` 在栈桥水道一带的加密块里（2.5 m 格）带顶点色 `Wave`（R = 波幅权重：浅水 0、水道 1、加密块边缘渐隐 0，粗网格恒 0，见 `source/maps/lib/water_kit.py`），`water.gdshader` 顶点阶段按 3 道解析行进波位移 `VERTEX.y`（`wave_amp`），片元法线补同一波的梯度，起伏和明暗对得上；浅水不位移，避免波峰穿出沙滩。
- **植被**（`Palm_Trunk` / `Palm_Frond` / `Palm_Coconut` / `Shrub_Leaf` / `Shrub_Stem` / `Tree_Leaf` / `Banana_Leaf` / `Banana_Stem` / `Pandanus_Leaf` / `Grass_Blade`）是 `scripts/game/foliage.gdshader`：`cull_disabled` 双面（模型是单面薄片几何）、按 `FRONT_FACING` 翻法线、`BACKLIGHT` 逆光透光；顶点着色器用顶点色 `Wind`（R = 摆动权重、G = 高度比例）做风摆（整株按实例原点相位慢摆 + 按世界坐标快抖，位移换算回模型空间）；叶色从底色到叶尖色按 R 渐变，再叠世界空间三平面噪声做明暗斑驳；`Palm_Trunk` 用 `use_texture` 分支走三平面树皮贴图（复用 `MATERIALS` 表里的 `Palm_Trunk` 贴图配置；阔叶树 / 露兜树干共用）。植被共 6 类（椰树 / 灌木 / 阔叶树 / 芭蕉 / 露兜 / 草丛，数量见 `OBJECTS.md`），叶片是折叶卡片（芭蕉 V 折宽叶、露兜螺旋条叶），不再是单面三角薄片；阔叶树是树干 + 两层多簇密冠。参数在 `MapMaterials.FOLIAGE` 表，噪声是运行时 `NoiseTexture2D` 生成（不入库）。**alpha 轮廓**：每张叶卡带 UV（u 横向 / v 叶基→叶尖，见 `flora_kit`），shader 按 UV `discard` 裁出叶形 —— 芭蕉叶收成带撕裂边的桨形、露兜和草叶收成尖头 / 锯齿条、棕榈小叶和灌木 / 阔叶树叶卡裁成带锯齿的尖叶（`cut` / `cut_teeth` / `cut_serr` / `cut_taper`；视距 > `cut_fade` 90 m 关掉裁切防闪）。不用 alpha 贴图，也不写 `ALPHA`（仍是前向不透明 + 深度 pass 同样裁切，影子跟着叶形走）。**叶片级细节**：纯色路径另画中脉 + 侧脉叶脉（`vein` / `vein_count` / `vein_width`，高频道随 `cut_fade` 淡出防远处闪）、世界噪声打散的枯边（`dry` / `dry_tile`，叶缘 + 叶尖混向黄褐）、每叶色相 / 明度抖动（`hue` / `cell`，按世界坐标分块哈希）；树干 / 椰子 / 茎不写这些键（默认 0 关闭）。
- **标牌**：距离牌白板 / 箭头牌黑板 + 黄 chevron / 文字（黑 / 白）走 `NOISE` 表（漆面磨损 roughness + 轻法线噪声，不换贴图），门架横幅 `Sign_Gantry_*_Banner` 在 Godot 侧另挂 `banner.gdshader`（`MapMaterials._apply_banner_sway`，按实例 surface override：上缘吊死 / 下缘放开的风浪 + 静态褶皱与接触阴影 + 细布纹 + 透光；布纹 `weave` / 褶皱 `fold` 按布面像素足迹 `fwidth` 距离淡出，低频 `cloth_fold`，防止远处白格采样成细噪点），几何上是每格 4×4 细分的双面网格 + 9 条吊带；直线路段只有 `Sign_Banner_Blue` / `Sign_Banner_Back` / `Sign_StartLight` 还是纯色平涂（横幅底色靠 `banner.gdshader` 出布纹 / 褶皱，起步灯由 `StartLights` 运行时 override 发光）；维修区大楼与水上屋都已补几何细节（大楼：壁柱 / 腰线 / 雨棚 / 窗竖梃 / 门框卷帘盒 / 门号牌 / 屋顶女儿墙立边设备 / 落水管 / 端墙门窗，另加 6 个独立道具对象：门口轮胎堆 `Pit_TireStacks` / 工具箱 + 气瓶 `Pit_GarageClutter` / 屋顶空调机组 `Pit_RoofUnits` / 计时塔 `Pit_TimingTower` + 两块玻璃屏 `Pit_TimingScreen_01..02` / 4 面竖旗 `Pit_Flags`（`Pit_Flags` 与 `Pit_Building` 的门牌用同一套 `Sign_Banner_*` 纯色材质，同为硬板）；水上屋：墙角柱 / 踢脚 / 檐口梁 / 窗框窗台中梃百叶 / 门框 / 深色屋脊斜脊卷 + 脊饰 / 檐下椽头 / 甲板收边龙骨 / 躺椅小桌）。
