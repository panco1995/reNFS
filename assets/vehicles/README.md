# vehicles — 车模资产（来自 reNFS-assets）

本目录存放从上一级仓库 `../reNFS-assets` 导入的游戏车模。五辆车都是程序化建模的
可编辑 PBR 模型（无品牌标识），以 GLB 形式进项目，由 `scripts/core/car_model.gd`
在运行时加载。**车模唯一来源是 `../reNFS-assets`**：以后新增或替换车模也按同一
流程从那里导出 GLB，不在本仓库直接建模：

| 车型 | 游戏 id | 文件 | 来源 |
| --- | --- | --- | --- |
| 911 GT1（Speed Yellow） | `gt1` | `911_gt1/exports/GT1_game.glb` | `reNFS-assets/assets/vehicles/911_gt1` |
| 996 Turbo（Lapis Blue） | `996` | `996_turbo/exports/996_game.glb` | `reNFS-assets/assets/vehicles/996_turbo` |
| F40（Rosso Corsa） | `f40` | `f40/exports/F40_game.glb` | `reNFS-assets/assets/vehicles/f40` |
| Model Y（Midnight Silver） | `model_y` | `tesla_model_y/exports/ModelY_game.glb` | `reNFS-assets/assets/vehicles/tesla_model_y` |
| 桑塔纳 2003（Magic Black） | `santana` | `santana_2003/exports/Santana_game.glb` | `reNFS-assets/assets/vehicles/santana_2003` |

GLB 保留了完整零件树（224~301 个带名字的节点）：车身（`Body_Shell` +
`Canopy_RoofAndPillars`）、玻璃、饰条、空气动力件、灯组、后视镜、轮组×4（每个
`Wheel_xx_Root` 下 14 个零件）、内饰、底盘、排气、尾翼、前唇、扩散器。后续做
刹车灯 / 转向灯 / 卡钳 / 车门等细节时直接按节点名取用。

同目录还有一份 `interior_camera.json` —— 资产作者在 Blender 里逐车量好的
**驾驶位机位**（眼点 / 俯角 / 偏航 / FOV），也是从 `../reNFS-assets` 复制来的，
详见下面「车内机位表」。

| 车 | GLB 节点 | 网格 | 材质 | 三角面 | 车漆材质 |
| --- | --- | --- | --- | --- | --- |
| 911 GT1 | 290 | 286 | 35 | 146,396 | `Paint_SpeedYellow` |
| 996 Turbo | 298 | 294 | 33 | 161,554 | `Paint_LapisBlue_Metallic` |
| F40 | 301 | 297 | 32 | 164,934 | `Paint_RossoCorsa` |
| Model Y | 224 | 220 | 28 | 140,180 | `Paint_MidnightSilver_Metallic` |
| 桑塔纳 2003 | 263 | 259 | 34 | 141,330 | `Paint_MagicBlack_Metallic` |

## 重新导出

源工程在隔壁仓库的 `source/*.blend`。改完模型后重新导出到本目录：

```bash
make vehicles          # 调用 Blender 跑 tools/export_vehicles.py（约 10 s）
# 源仓库不在 ../reNFS-assets 时可指定：
RENFS_ASSETS_DIR=/path/to/reNFS-assets make vehicles
```

导出脚本会删影棚、曲线转网格、应用旋转缩放、展 UV、压平程序化材质连线，然后
导出 GLB；不会改源 `.blend`。导出后跑一次 `godot --headless --path . --import`
让 Godot 重新导入 GLB，再跑 `node tools/measure_arch_gaps.mjs` 重新量轮拱余量。

同一趟导出还会把 `../reNFS-assets/assets/vehicles/interior_camera.json`
**原样复制**到本目录 `interior_camera.json` —— 机位表也是资产的一部分，
跟着 `make vehicles` 一起更新，不手抄。

## 车内机位表（interior_camera.json）

资产作者在 Blender 里逐车量好的驾驶位机位，每辆车给眼点、俯角、偏航、FOV，
外加对应的参考渲染 `renders/05_interior_driver_view.png`。游戏侧由
`scripts/game/interior_camera.gd` 读取（不是抄成常量 —— 资产改机位这边跟着变）。

| 车 | 眼点（Blender 车体系） | 俯角 | 偏航 |
| --- | --- | --- | --- |
| 911 GT1 | `0.31, −0.058, 0.95` | 16.1° | 0° |
| 996 Turbo | `0.365, 0.149, 0.95` | 19.7° | 0° |
| F40 | `0.33, 0.139, 0.93` | 18.5° | 0° |
| Model Y | `0.37, 0.144, 1.135` | 5.1° | −13.3°（看中控屏） |
| 桑塔纳 2003 | `0.37, 0.15, 1.115` | 20.8° | 0° |

两点要注意：

- **坐标系要换**：JSON 是 Blender 车体系（+X = 车左、−Y = 车头、+Z = 上），
  游戏是车辆局部坐标（x = 右、y = 上、z = 后，车头 −Z），
  换算是 `vehicle = (−x_b, z_b, y_b)`。偏航的符号不用取反：
  JSON 的「正 = 往车左看」换过来正好是 `Basis(Vector3.UP, yaw)`。
- **游戏只用眼点**：JSON 里的俯角 / 偏航 / FOV 是**给参考渲染用的取景**
  （垂直 FOV 43.78°、俯角 16~21°，地平线压在画面最上沿、整屏几乎全是仪表台），
  照搬进游戏驾驶视野会窄到看不见路。所以俯角 / 偏航 / FOV 仍走游戏自己的
  （视角表里 `look_down 5°` / `fov 74°`）。要改成照搬，把
  `InteriorCamera.USE_JSON_ANGLES` 翻成 `true`。

## 加载约定（`scripts/core/car_model.gd`）

- glTF 是 +Z 车头、+Y 向上；进游戏时套一层 Y 轴 180° 的 wrapper，让车头朝 Godot
  车辆前进方向 −Z，零件名与层级不变。
- `Wheel_FL_Root` 等 4 个轮组子树拆出来挂在物理轮下（轮心归零、随 GEVP 滚动 /
  转向）；`Wheel_xx_BrakeCaliper` 留在车身下（卡钳不随轮转）。
- 轮组 L/R 按 Godot 车辆坐标重排（车头 −Z 时司机左侧为 −X），与 GEVP 的
  `front_left_wheel` / `front_right_wheel` 对齐；左右按轮心实际 x 判，
  不吃资产里的 `FL / FR` 标签（标签只给建模人看）。
- 驾驶位按**方向盘**那一侧反推（`scripts/game/car_interior.gd`）：车模里座椅叫
  `Interior_Seat_L_*` / `Seat_R_*`，L / R 只是标签，资产把五车从右舵改成左舵时
  方向盘连同座椅搬了家、名字没变。
- 车漆是名字以 `Paint_` 开头的材质；换色改它们的 `albedo_color`，其它材质不动。
- 轮拱余量由 `tools/measure_arch_gaps.mjs` 直接读 GLB 量出，写进
  `generated/arch_gaps.json`（重建/改模型后要重跑）。

## 统一零件树能做什么

五辆车共用同一套语义命名约定（车身 `Body_*` / 车顶 `Canopy_*` / 底盘 `Chassis_*` /
排气 `Exhaust_*` / 内饰 `Interior_*` / 灯组 `Headlight_*`、`TailLight_*`、`Indicator_*` /
轮组 `Wheel_xx_*` / 后视镜 `Mirror_*` / 雨刷 `Wiper_*` / 空气动力 `Front_*`、`RearWing_*` …）。
加载层只按固定节点名和前缀取件，以后新增车型只要遵守同一约定就能直接接入。

| 零件组 | 现有节点 | 现在能做 / 后续扩展 |
| --- | --- | --- |
| 轮组 | 每轮 `Wheel_xx_Root` + 14 件（`Tire / SidewallBead_I/O / RimBarrel / RimBarrel_Back / RimLip / Spokes / Hub / CenterCap / LugBolts / BrakeDisc / BrakeDisc_Drilled / BrakeHat / BrakeCaliper`，GT1 为 `CenterLockNut / CenterLockCap`） | **已做**：随物理轮滚动 / 转向 / 外倾，卡钳留在车身不随转，胎壁压扁受轮拱余量限制。可加：刹车盘发热发光、卡钳夹紧动画 / 独立配色、轮毂样式与中心盖换装、轮速驱动轮辐模糊 |
| 灯组 | `Headlight_L/R_*`（`Lens / Housing / Reflector / ProjectorBarrel / ProjectorCore / Low_High_Emitter / DRL / Indicator`）、`TailLight_L/R_*`（`RedLens / AmberLens / Reverse / LED / Lens`）、`Indicator_*`、`SideIndicator_*` | **已做**（`scripts/game/car_lights.gd`）：前照灯（`SpotLight3D` × 2 + 灯芯 / 灯罩 emission）、日行灯（大灯关时亮，仅 Model Y 有独立 DRL 零件）、刹车 / 示宽灯（`brake_input` + 大灯开关）、倒车灯（倒挡，GT1 无此零件）、转向灯（`Q` / `E`，1.5 Hz 闪烁）与双闪（`H`）；转向灯左右按节点几何位置判（不吃资产的 `*_L` 标签），无琥珀零件的车用现有灯组覆盖琥珀 emission 补位（Model Y：DRL / WrapLens；F40：SideMarker / Outer_Lens）；受控材质复制单独的 `StandardMaterial3D` 副本、关灯时 emission 归 0；目视复核 `tools/preview_lights.gd` |
| 玻璃 / 透明件 | `Windshield_Glass`、`SideWindow_*_Glass`、`RearWindow_Glass`、`RoofGlass_Panel`（Model Y）、`Mirror_*_Glass`、灯罩材质（导出为 BLEND） | 透明 / 染色切换、雨滴污渍、车内视角（第一人称已藏车身）、车窗开合；按材质控制可见性做车内 / 车外 LOD |
| 雨刷 | `Wiper_L/R_Pivot / Arm / Blade`（GT1 无） | 以 `Pivot` 为轴旋转摆动的雨刷动画（按雨量 / 车速控制频率） |
| 后视镜 | `Mirror_L/R_Base / Stalk / Housing / Bezel / Glass` | 镜壳跟随车漆（已是 `Paint_`）、折叠动画、镜面小视口实时反射、盲区提示 |
| 车门 / 盖件 | `DoorSeam_*`、`DoorHandle_*`、`Hood_Seam`、`Trunk_Seam` / `Tailgate_Seam`、`FuelDoor_*` / 充电口盖 | 车门铰链开合 + 门把手联动（门把手是独立件）、引擎盖 / 后备箱 / 油箱盖 / 充电口开合、上下车动画 |
| 内饰 / 仪表 | `Interior_SteeringWheel_*`、`Interior_Gauge_*_Face / Ticks / Needle / Hub`（速度表、转速表、油表、水温、增压等）、`Interior_GearKnob / GearLever`、`Interior_Handbrake`、`Interior_WindowCrank_*`（桑塔纳） | 方向盘随转向角转动、表针由 `speed / motor_rpm` 实时驱动（GEVP 已有数据）、挡杆随挡位移动、手刹 / 摇柄动画、第一人称完整座舱视角（机位取 `interior_camera.json` 的眼点）。**表针要绕表盘中心转**（`car_interior.gd`：表盘中心 = 表盘面网格包围盒中心，法线 = 车身左右轴 × 指针轴线），绕节点原点转的话针尖会从表盘中心扫过去落到反面 |
| 空气动力件 | `Front_Splitter_*` / `Front_Lip_Spoiler`、`RearWing_Blade / Endplate / Upright / Foot`、`Diffuser_*`、`Chassis_Undertray` | 独立部件换装 / 涂装、主动尾翼、碰撞损坏 / 脱落、下压力可视化 |
| 车身与涂装 | `Body_Shell`、`Paint_<颜色名>` 材质、玻璃 / 轮毂 / 碳纤维等独立材质 | 已做整车换漆（`CarModel.apply_paint`）：色板第一项是原厂配色（GLB `Paint_` 材质原始色，见 `paint_originals` / `apply_paint({"factory": true})`），后面才是可换配色；可扩展轮毂 / 卡钳 / 饰条 / 尾翼独立配色、贴花与车牌、金属 / 粗糙度 / 清漆逐车预设 |
| LOD / 性能 | 每个零件独立 `MeshInstance3D`，~140k~165k 三角面 | 按语义分组做多级 LOD 或运行时合并为少量 surface 的渲染网格，结构节点保留给玩法；损坏 / 隐藏零件只需按名查找 |
