# reNFS — 开源经典竞速 Demo（原型 v0.1）

在 **Godot 4.8** 中，用 `assets/NFS5_export` 导出的 **15 张赛道**（AUTOBAHN / ALPS / CANYON / CASTLE / COASTAL / FARMLAND / FOOTHILLS / FOREST / INDUSTRIAL / MONACO I-V / SKIDPAD）和五辆车（**911 GT1** / **356 1.5** / **550 A Spyder** / **914/4** / **911 Carrera**）搭出的可运行驾驶 demo。
首版目标很明确：**能选图选车、能把车开起来**——车辆物理真正接入开源库 **Godot Easy Vehicle Physics（GEVP，MIT）**，不是自写的简化运动学。
每张赛道的**起跑线位置与行车方向都来自原版 NFS5 关卡数据**（不是靠眼睛猜的），详见「赛道起终点数据」一节。

![主菜单](docs/screenshots/menu.png)

![游戏内画面：MONACO I · 911 GT1](docs/screenshots/gameplay.png)

截图位于 `docs/screenshots/`（主菜单与一张游戏内画面，均为实机截取）。

---

## 快速开始

环境要求：Godot **4.8**（Forward+，工程已配置 Jolt Physics、D3D12、120 Hz 物理步进）。

```powershell
# 方式一：命令行直接运行（主场景 scenes/main.tscn）
godot --path .

# 方式二：用 Godot 编辑器打开本目录，按 F5 运行

# 若 .godot 缓存不存在（全新检出），先导入一次再运行
godot --headless --path . --import
```

本机 Godot 路径为 `D:\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe`，把上面命令里的 `godot` 换成它即可。

## 操作

| 按键                           | 作用                                                 |
| ------------------------------ | ---------------------------------------------------- |
| `W` / `↑`                 | 油门（倒挡时为刹车）                                 |
| `S` / `↓`                 | 刹车；停稳后继续按住自动挂倒挡并倒车（倒挡时为油门） |
| `A` / `←`、`D` / `→` | 左转 / 右转                                          |
| `空格`                       | 手刹（同时分离离合）                                 |
| `V`                          | 切换视角：近车尾 / 稍远车尾 / 第一人称（固定机位）   |
| `R`                          | 重置回出发点（行驶中、暂停时都可用）                 |
| `Esc`                        | 暂停 / 继续                                          |

菜单：鼠标点击卡片选择赛道与车辆，`Enter` 或点击右下角「开始驾驶 →」开始。暂停菜单：继续驾驶 / 重置车辆 / 返回主菜单。

## 首版已实现

- **主菜单**：15 张赛道卡片（四列可滚动网格，缩略图取自赛道俯视图 + 中文简介 + 路面类型 + 已选状态）+ 五张车辆卡片（参数条、已选状态），斜体大标题与荧光黄绿强调色。
- **加载画面**：切换赛道/车辆时的不透明加载层与进度条。
- **自由驾驶**：
  - 4 个 GEVP `Wheel` 射线悬挂 + 刷子轮胎模型 + 自动变速箱（含自动倒挡）+ 手刹，车身碰撞盒 + 地图三角网碰撞。
  - 固定距离追尾相机 + 第一人称：`V` 键循环切换「近车尾 / 稍远车尾 / 第一人称」。相机**独立于车身**，不继承车身的侧倾/俯仰/悬挂抖动；偏航按**行进方向**（而非车头朝向）阻尼跟随，漂移时能看到车侧滑角；视线随速度前瞻，弯道提前展开；机位高度相对路面恒定。三组机位的距离不随速度变化（实测 74→96 km/h 提速过程中距离变化 < 0.1 m）。第一人称刚性贴在驾驶员眼位，并随转向看向弯内。参数在 `car_specs.gd` 的 `cams`。
  - 掉出世界（低于出生点 45 m）自动复位。
- **HUD**：左上赛道/车辆，右上用时/最高速，右下档位角标 + 速度 + 分段 RPM 条 + 转速，左下按键提示，顶部 toast（如「已重置到出发点」）。
- **暂停/重置**：`Esc` 暂停，暂停菜单可继续、重置或返回主菜单并释放当前会话；`R` 与暂停菜单重置在行驶中复位后车辆稳定静止，不再弹飞。

## 工程结构

```
re-nfs/
├─ project.godot            工程配置（1280×720、Jolt、120Hz 物理、D3D12、MSAA 2x）
├─ scenes/main.tscn         唯一主场景：根 Node + scripts/main.gd
├─ scripts/
│  ├─ main.gd               状态机 MENU → LOADING → DRIVING ⇄ PAUSED，运行时注册 InputMap
│  ├─ game/
│  │  ├─ car_specs.gd       15 张赛道与五辆车的全部静态参数（出生点、环境、GEVP 参数、相机）
│  │  └─ session.gd         单局：环境/地图碰撞/车辆构建/输入/追尾相机/重置
│  ├─ core/
│  │  ├─ renfs_mesh.gd      读取 generated/*.bin → ArrayMesh + 碰撞三角（RenfsMesh）
│  │  └─ ui_theme.gd        配色、字体、面板与按钮样式（RenfsUI）
│  └─ ui/                   menu.gd / hud.gd / rpm_bar.gd / pause_menu.gd / loading.gd
├─ addons/gevp/             Godot Easy Vehicle Physics（MIT，含 1 处 reNFS 补丁）
├─ generated/               资产流水线产物：*.bin 与 ui/*.png（不要手改）
├─ assets/NFS5_export/      原始导出资源（只读，未做任何修改）
├─ tools/
│  ├─ build_assets.mjs      OBJ 导出 → generated/*.bin
│  ├─ render_art.gd         → generated/ui/*.png 菜单缩略图
│  ├─ nfs5_scn.mjs          解析原版 NFS5 场景文件（起点线 / 终点线 / 路标）
│  ├─ extract_routes.mjs    原版关卡数据 → 各赛道起点 / 终点 / 行车方向
│  ├─ road_frame.mjs / find_spawn.mjs / probe_surface.mjs / preview_built.gd  排查辅助
│  ├─ auto_test.gd          端到端自动化测试（真实主场景 + 真实键鼠事件 + 截图）
│  ├─ verify_tracks.gd      逐赛道批量验证（落车 / 起步 / 截图）
│  ├─ smoke_realtime.gd     真实时间（非固定帧率）冒烟测试
│  └─ shots/                测试截图输出目录（已加 .gdignore，不参与导入）
└─ docs/screenshots/        交付截图（主菜单 + 一张游戏内画面）
```

## 资产流水线

原始资源不直接交给 Godot 的 OBJ 导入器（surface 数量会被截断、坐标与绕序不适合），而是离线打包成自定义二进制：

```powershell
node tools/build_assets.mjs
```

产物目录（`generated/`）：

```
generated/
├─ autobahn.map.bin    AUTOBAHN 地图（170 surfaces，67,701 三角面，65,240 碰撞三角）
├─ alps.map.bin        ALPS 地图（169 surfaces，61,890 三角面，48,706 碰撞三角）
├─ canyon.map.bin      CANYON 地图（137 surfaces，61,498 三角面，50,816 碰撞三角）
├─ castle.map.bin      CASTLE 地图（269 surfaces，119,630 三角面，108,216 碰撞三角）
├─ coastal.map.bin     COASTAL 地图（186 surfaces，49,161 三角面，43,209 碰撞三角）
├─ farmland.map.bin    FARMLAND 地图（201 surfaces，66,607 三角面，58,397 碰撞三角）
├─ foothills.map.bin   FOOTHILLS 地图（175 surfaces，62,003 三角面，53,376 碰撞三角）
├─ forest.map.bin      FOREST 地图（168 surfaces，67,180 三角面，57,846 碰撞三角）
├─ industrial.map.bin  INDUSTRIAL 地图（241 surfaces，92,489 三角面，83,356 碰撞三角）
├─ monaco1..5.map.bin  MONACO I-V 地图（234~279 surfaces，3.1~4.5 MB）
├─ skidpad.map.bin     SKIDPAD 地图（97 surfaces，10,889 三角面，10,455 碰撞三角）
├─ gt1.car.bin         911 GT1 车身（6 surfaces）+ 4 个轮子
├─ 356_1.car.bin       356 1.5 车身（5 surfaces）+ 4 个轮子
├─ 550.car.bin         550 A Spyder 车身（5 surfaces）+ 4 个轮子
├─ 914.car.bin         914/4 车身（4 surfaces）+ 4 个轮子
├─ 996.car.bin         911 Carrera 车身（6 surfaces）+ 4 个轮子
├─ routes.json         extract_routes.mjs 产出的起终点与方向数据
└─ ui/                 菜单缩略图（由 tools/render_art.gd 生成）
   ├─ car_gt1.png / car_356_1.png / car_550.png / car_914.png / car_996.png
   └─ map_<trackId>.png × 15
```

- 格式：magic `"RENFSBIN"` + u32 header 长度 + u32 payload 偏移 + JSON header + 对齐后的二进制块（位置/法线/UV/索引分块，运行时直接 `PackedByteArray.to_vector3_array()`，无需逐顶点 GDScript 循环）。
- 坐标变换：地图 `(x, z, -y)`，车辆 `(-x, z, y)`，UV 的 V 翻转 `1 - v`。
- 法线/绕序：对朝下的路面三角翻转发线并交换发射顺序（`orientUp`），保证正面朝上、背面剔除正常。
- 地图碰撞：只取 `rd*` 路面表面生成单个 `ConcavePolygonShape3D`（`backface_collision = true`），静态体加入组 `"Road"`（GEVP 轮胎按节点第一个 group 查表面参数字典）。`alps/untextured` 缺失贴图的表面用灰色材质兜底。
- 地图 header 额外记录 `road_bounds`（所有路面的包围盒），供缩略图取景与出生点探测使用。
- **单个网格最多 256 个 surface**（Godot 限制），而一张赛道有上百个材质面；`RenfsMesh.build_map()` 会把 surface 拆成多个 `ArrayMesh`，`session.gd` 为每个网格建一个 `MeshInstance3D`。否则 castle / monaco1 / monaco2 / monaco4 会丢面并刷 `MAX_MESH_SURFACES` 报错。
- 菜单缩略图：`godot --path . --script res://tools/render_art.gd` 生成 `generated/ui/car_gt1.png`、`car_356_1.png`、`car_550.png`、`car_914.png`、`car_996.png`（900×520 透明底 3/4 视角）和全部 15 张 `map_<trackId>.png`（720×480 透明底俯视图）。

## 赛道起终点数据

导出包（`assets/NFS5_export/maps/<id>/`）里**没有**任何路线信息：`geometry_extra.json` 的 `curves` / `dummies` 都是空数组，OBJ 里的 `FinishLine` 对象是一个固定放在原点的 6×6 m 占位片（每张图都在 `(3, 0.4, -9)`），`.blend` 里它的变换也是单位矩阵。

但**原版 NFS5 关卡数据里有精确的起终点线**，在 `~/race/assets/nfs/NFS5/GameData/Track/` 下，是纯文本的场景文件：

```
alps_fstart.scn
TRIGGER_ELEMENT 5
-143.124573 0.340156 235.736008                                  ← 起点线位置（Y-up）
-0.403315 0.000924 -0.915061  0.000372 1.000000 0.000845  -0.902250 0.000000 0.431214   ← 朝向基向量
2 1 1.000000 19.033834 0.250000 0.000000 200.000000 ...           ← flags：2 = 起点线，1 = 终点线
-151.711212 0.340156 239.839828  -134.537933 0.340156 231.632187   ← 线的两个端点
```

`tools/extract_routes.mjs` 会解析这些文件并把结果转成游戏坐标：

- **起点线位置**：直接取触发器位置，再吸附到最近的路面三角（实测误差 0.00 m，全部 15 张图都精确落在路面上）。
- **行车方向**：触发器基向量只给出「线」的轴向，不带正负号——正赛起点和反赛起点用的是同一套矩阵，所以方向必须从**路线**推出来：脚本把路面离散成 8 m 网格，在网格上从起点 BFS 到终点，取第一步作为方向扇区，再沿路面步进精修成精确切线。
- **终点线**：同文件里 `flags == 1` 的触发器，写在 `car_specs.gd` 的 `finish` 字段（当前玩法还没用上圈速，留着以后做检查点）。

数据来源情况：

| 赛道                                                                                     | 起终点数据                                                                                                                                       |
| ---------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------ |
| alps / autobahn / canyon / castle / coastal / farmland / foothills / forest / industrial | **精确**：`_fstart.scn` 里起点线 + 终点线                                                                                                |
| skidpad                                                                                  | **精确**：`_st1.scn` 里带 `Start` / `End` 标注的触发器 + 路标序列                                                                    |
| monaco1 ~ monaco5                                                                        | **推断**：NFS5 没给这 5 张图发场景文件，用官方相机路径（`_cameras.scn`，沿着赛道走）落在路面上的第一个机位作为起点，方向取该处的路面切线 |

脚本还会输出 `generated/routes.json`（起点、终点、方向、数据来源、路面距离），便于核对：

```
node tools/extract_routes.mjs --json
```

## 车辆数据来源

五辆车的**车型与性能参数同样来自原版 NFS5 数据**，不是凭空编的：

- **车名 / 车型**：`FEData/Data/nfs5.car`（纯文本车辆表），例如 550 对应 `'56 550 A Spyder`、914 对应 `'74 914/4 1.8`、996 对应 `'98 911 Carrera 3.4L`。
- **物理参数**：`GameData/Simulation/CarData/*.sim`，每个文件 328 字节，头部是车型名，后面是浮点结构：质量（磅）、前进挡数、倒挡比、各挡齿比、终传、峰值扭矩曲线（16 点）、最高转速等。`car_specs.gd` 里的 `mass` / `gears` / `final_drive` / `reverse_ratio` / `max_torque` / `max_rpm` 就直接取自这里（质量按 1 lb = 0.45359 kg 换算）。
- 一个 `.crp` 会被多个车型变体共用（914/4 有 1.7 / 1.8 / 2.0 三档，996 有 3.4 / 4 的硬顶与敞篷四档），共用同一套底盘数据，所以按变体取对应的 `.sim` 即可。

| 车辆         | 原版车型                 | 质量              | 前进挡齿比                              | 终传 / 倒挡 | 峰值扭矩 | 最高转速 | 数据文件           |
| ------------ | ------------------------ | ----------------- | --------------------------------------- | ----------- | -------- | -------- | ------------------ |
| 911 GT1      | 1998 Porsche GT1 3.6     | 2400 lb / 1089 kg | 2.60 / 1.75 / 1.35 / 1.10 / 0.90 / 0.70 | 3.44 / 3.55 | 527 N·m | 7500     | `GT1race.sim`    |
| 356 1.5      | 1952 356 coupe 1.5L      | 2100 lb / 953 kg  | 3.09 / 1.77 / 1.13 / 0.85               | 4.43 / 3.60 | 75 N·m  | 6000     | `356coupe15.sim` |
| 550 A Spyder | 1956 550 A Spyder RS 1.5 | 2100 lb / 953 kg  | 3.09 / 1.89 / 1.32 / 1.00 / 0.76        | 4.20 / 2.80 | 107 N·m | 7500     | `550Arace.sim`   |
| 914/4        | 1974 914/4 coupe 1.8L    | 2450 lb / 1111 kg | 3.09 / 1.89 / 1.32 / 1.00 / 0.76        | 4.43 / 2.80 | 107 N·m | 5800     | `914coupe18.sim` |
| 911 Carrera  | 1998 996 Carrera 3.4L    | 2350 lb / 1066 kg | 3.82 / 2.20 / 1.52 / 1.22 / 1.02 / 0.84 | 3.44 / 3.55 | 258 N·m | 7300     | `996coupe34.sim` |

仍然是我们自己估算的部分：**悬挂行程 / 阻尼 / 防倾杆 / 前后配重 / 重心高度 / 轮胎宽度与刚度 / 碰撞盒 / 相机机位**——原版 `.sim` 里对应的是另一套模型（角度、扭矩曲线采样），不能直接搬过来，按车型特征换算；碰撞盒尺寸由导出模型的包围盒反推（车身宽约 ×0.92、长约 ×0.93，盒底离地约 0.2 m）。

另外，NFS5 的车辆模型里同一块几何常常被写进多个零件（`Body` 里已含车灯与风挡三角、`HoodIn` 与 `HoodOut` 完全重合），构建时按 `allow` 白名单只取其中一份，避免 z-fighting；996 的三个车身变体（`Body` / `Body1` / `Body2`）与敞篷顶（`Cabrio` 系列）同理，只保留硬顶形态。

## 车辆物理：GEVP 接入说明

- 来源：[DAShoe1/Godot-Easy-Vehicle-Physics](https://github.com/DAShoe1/Godot-Easy-Vehicle-Physics)（MIT，含 Dechode/Godot-Advanced-Vehicle 部分），插件代码位于 `addons/gevp/`（随附 LICENSE 与上游 README）。
- 接入方式：`scripts/game/session.gd` 在运行时组装 GEVP `Vehicle`（`RigidBody3D`）与 4 个 `Wheel`（`RayCast3D`，直接子节点，各带 `wheel_node` 显示网格）；全部调校参数在 `scripts/game/car_specs.gd` 中按车配置（质量、前后配重、重心偏移、扭矩曲线、6/5 挡齿比、倒挡比、悬挂行程/阻尼/防倾杆、轮胎宽度与刚度、碰撞盒、相机参数）。车身与轮子几何来自 `generated/*.car.bin`。
- 输入层没有使用 GEVP 自带的 `VehicleController` 与 `camera.gd`，而是由 `session.gd` 自行读取 InputMap 并写入 `throttle_input / brake_input / steering_input / handbrake_input / clutch_input`，以便处理倒挡油门刹车对调、手刹联动离合、中文提示和暂停状态控制。

相对上游的必要修正共 4 处（均带注释说明）：

1. **轮子历史播种**（`scripts/game/session.gd`）：GEVP 的 `Wheel.previous_global_position` 初值为 `(0,0,0)`，首帧会算出极大的轮速并由轮胎模型把车弹飞。现在在车辆加入场景后以及每次重置时，为 `Vehicle` 与每个 `Wheel` 重新播种 `previous_global_position`、清零 `local_velocity / previous_velocity / spin / force_vector / slip_vector / previous_compression`，并把传动系（档位、转速、油门/刹车/离合量、换挡标志）一并复位（否则倒挡高转速下重置会自行倒车）。
2. **弹簧限位量纲修正**（`addons/gevp/scripts/wheel.gd` 第 252 行附近，`# reNFS patch`）：原式把 `spring_force / wheel_mass`（m/s²）与 `spring_speed_mm_per_seconds`（mm/s）相减，快速压缩时把 `max_spring_length` 压到 0，弹簧力清零导致车身沉入地面。改为 `max_spring_length = spring_length`。
3. **重置瞬移走物理服务器**（`scripts/game/session.gd` 的 `reset_car()`）：在输入处理阶段直接给 `RigidBody3D.global_transform` 赋值，会被刚体旧的物理服务器状态在下一物理帧拉回，造成「重置后被弹飞」。现在用 `PhysicsServer3D.body_set_state()` 同步写入 `TRANSFORM / LINEAR_VELOCITY / ANGULAR_VELOCITY`。
4. **起步离合渐进接合**（`addons/gevp/scripts/vehicle.gd` 的 `process_throttle()` / `process_transmission()`）：上游在起步时把离合完全分离，要等发动机空转到 `clutch_out_rpm` 才接合（空挡还要超过该转速才挂 1 挡），低扭矩的 550/914（峰值 107 N·m）停车后再给油要空等 1.2~1.3 s 车才动，倒车同理。现在踩下油门时离合器从怠速开始随转速线性滑磨接合，到 `clutch_out_rpm` 完全锁止；空挡状态下踩油门立即挂 1 挡。挂挡过程中仍完全分离离合，手刹（`clutch_input`）仍能断开离合。

## 测试与验证

```powershell
# 1) 端到端测试（真实主场景，真实鼠标/键盘事件，双地图双车 + 逐车体检，输出截图到 tools/shots/）
godot --path . --resolution 1280x720 --fixed-fps 60 --script res://tools/auto_test.gd
#    加环境变量 RENFS_TEST_NO_SHOTS=1 可跳过截图；无头（--headless）下也会自动跳过截图（逻辑照常验证）

# 2) 全赛道批量验证（15 张图逐张加载、落车、起步，输出截图到 tools/shots/）
godot --path . --resolution 1280x720 --fixed-fps 60 --script res://tools/verify_tracks.gd

# 3) 真实时间冒烟测试（不锁帧率，统计实际 FPS 并截图）
godot --path . --resolution 1280x720 --script res://tools/smoke_realtime.gd
```

最近一次运行结果：

- `auto_test.gd`：**ALL PASSED**。覆盖：进入菜单 → 加载 AUTOBAHN/GT1 → 四轮着地、怠速稳定在出生点 → 全油门约 6 秒到 126 km/h（autobahn 有起伏，峰值随路段变化）→ 转向改变航向 → 刹车到停、行驶 215 m → `Esc` 暂停 → 暂停菜单按钮重置（40 帧后距出生点 0.01 m）→ 再行驶 25 m 后物理 `R` 键重置（距出生点 0.00 m）→ 停住后按刹车自动倒挡（56.7 km/h，gear=-1）→ 倒挡中油门前溜/制动并回到 1 挡 → `Esc` 暂停/恢复 → 暂停菜单返回主菜单释放会话 → 真实鼠标点选 ALPS 与 356 卡片并点击开始 → 加载 ALPS/356 1.5 → 四轮着地、加速到 55 km/h → **逐车体检**：五辆车依次在 SKIDPAD 加载 → 四轮着地（contacts=4）→ 怠速停在出生点（漂移 0.00 m）→ 踩下油门后起步时间（GT1 0.12 / 356 1.5 0.13 / 550 0.22 / 914 0.20 / 996 0.12 s，门槛 0.7 s）→ 全油门 3 秒后的速度（GT1 82.2 / 356 1.5 51.4 / 550 17.1 / 914 17.2 / 996 42.3 km/h）→ 逐辆退回主菜单。
- `verify_tracks.gd`：**ALL PASSED**（15/15 赛道）。逐张图验证：地图加载成功 → 四轮着地（contacts=4）→ 怠速停在出生点（漂移 0.00~3.47 m）→ 全油门 2 秒后 46~68 km/h 并驶离出生点；每张图都留了 `tools/shots/verify_<trackId>.png` 与 `verify_<trackId>_drive.png` 实机截图。
- `smoke_realtime.gd`：**OK**。RTX 4060 Laptop @ 1280×720 D3D12 Forward+：加载 220 ms，6 秒驾驶平均 **99.6 FPS**，最差帧 27 ms，0→85 km/h。
- 所有 GDScript 脚本通过 `--headless --check-only`；`--headless --import` 无报错、无警告。

## 已知限制（原型阶段）

- 玩法目前只有自由驾驶 + 用时/最高速统计：**没有**圈数/检查点计时、对手车、排名或重开整局的规则。终点线坐标已经备好（`car_specs.gd` 的 `finish`），但还没有圈速判定。
- monaco1~5 没有原版路线文件，起点是用官方相机路径 + 路面几何推断的，不是原版起跑线。
- 未接入音效（`addons/gevp/sounds` 随库附带但未使用）。
- 地图碰撞只覆盖 `rd*` 路面表面，护栏/建筑/树木等装饰不参与碰撞；冲出路面可能掉出世界，由自动复位兜底。
- 车辆参数里的质量、齿比、终传、倒挡比、峰值扭矩、最高转速取自原版 NFS5 `.sim` 数据（见「车辆数据来源」）；悬挂、轮胎、转向、碰撞盒等仍是按车型特征估算的，`CARS` 中的参数可直接调整。
- 仅键盘操作（InputMap 在 `main.gd` 运行时注册，改键改 `KEY_BINDINGS` 即可）。

## 许可与致谢

- 车辆物理：[Godot Easy Vehicle Physics](https://github.com/DAShoe1/Godot-Easy-Vehicle-Physics)，MIT License，版权归 Baron Wittman 及 Dechode（Godot-Advanced-Vehicle）所有；许可全文见 `addons/gevp/LICENSE` 与 `addons/gevp/README.md`。
- 地图与车辆素材：来自 `assets/NFS5_export` 的导出文件（The Need for Speed 系列相关素材，版权归原权利方所有），仅用于本地技术演示与学习，请勿再分发。
