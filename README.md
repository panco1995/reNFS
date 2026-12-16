# reNFS — 开源经典竞速 Demo（原型 v0.1）

在 **Godot 4.8** 中，用 `assets/NFS5_export` 导出的 **15 张赛道**（AUTOBAHN / ALPS / CANYON / CASTLE / COASTAL / FARMLAND / FOOTHILLS / FOREST / INDUSTRIAL / MONACO I-V / SKIDPAD）和五辆车（**911 GT1** / **356 1.5** / **914/4** / **911 Carrera** / **M5**，其中 M5 来自 `assets/NFS6_export`）搭出的可运行驾驶 demo。
首版目标很明确：**能选图选车、能把车开起来**——车辆物理真正接入开源库 **Godot Easy Vehicle Physics（GEVP，MIT）**，不是自写的简化运动学。
每张赛道的**起跑线位置与行车方向都来自原版 NFS5 关卡数据**（不是靠眼睛猜的），详见「赛道起终点数据」一节。

![主菜单](docs/screenshots/menu.png)

![游戏内画面：MONACO I · 911 GT1](docs/screenshots/gameplay.png)

截图位于 `docs/screenshots/`（主菜单与一张游戏内画面，均为实机截取），由 `tools/capture_docs.gd` 重新生成（`make screenshots`，需开窗口）：改完 UI 或车模后跑一次，README 里的图就跟上了。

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

也可以用仓库根目录的 `Makefile` 统一入口（需要 `make`，Windows 上用 Git Bash 或 winget 的 make）：

```powershell
make help            # 看所有目标
make run             # 启动游戏
make test            # 跑全部门禁（相机 / 悬挂 / 赛道 / 端到端）
make assets          # 由 OBJ 重新生成 generated/*.bin
make gaps            # 重新实测各车轮拱余量
make screenshots     # 重新生成 README 的交付截图（docs/screenshots/）
make export          # 导出 Windows 版到 build/（需本机装好导出模板）
```

Godot 不在 PATH 时用 `make GODOT="D:/path/to/godot.exe" <目标>`。

## 下载与发版

- 在 GitHub 上新建一个 Release 并发布后，`.github/workflows/release.yml` 会在 `windows-latest` 上自动：下载 Godot 4.8 与官方导出模板 → 导入资源 → 按 `export_presets.cfg` 导出 Windows 版 → 打成 `reNFS-windows-<tag>.zip` → 挂到该 Release 的附件里（`contents: write` 权限 + `GITHUB_TOKEN` 即可，不需要额外密钥）。
- 也可以在 Actions 里手动触发该工作流（`workflow_dispatch`，tag 留空则用当前分支名）。
- 本地出包：`make export`，产物在 `build/`（`reNFS.exe` + `reNFS.pck`）。导出预设 `export_presets.cfg` 已入库，CI 与本地用的是同一份。
- 导出的包含全部原始美术资源（`assets/NFS5_export` / `assets/NFS6_export`，约 340 MB），所以 zip 体积在百 MB 量级。

## 操作

| 按键                           | 作用                                                 |
| ------------------------------ | ---------------------------------------------------- |
| `W` / `↑`                 | 油门（倒挡时为刹车）                                 |
| `S` / `↓`                 | 刹车；停稳后继续按住自动挂倒挡并倒车（倒挡时为油门） |
| `A` / `←`、`D` / `→` | 左转 / 右转                                          |
| `空格`                       | 手刹（同时分离离合）                                 |
| `V`                          | 切换视角：近身追尾 / 远景追尾 / 引擎盖               |
| 鼠标左右移动                  | 转视角（驾驶时鼠标锁定在屏幕中心）                   |
| `R`                          | 重置回出发点（行驶中、暂停时都可用）                 |
| `Esc`                        | 暂停 / 继续                                          |

菜单：鼠标点击卡片选择赛道与车辆，`Enter` 或点击右下角「开始驾驶 →」开始。暂停菜单：继续驾驶 / 重置车辆 / 返回主菜单，外加「视角设置」（鼠标视角开关 / 灵敏度 / 停手回中 / 镜头视角），改动即时生效并写入 `user://settings.cfg`。

## 首版已实现

- **主菜单**：15 张赛道卡片（四列可滚动网格，缩略图取自赛道俯视图 + 中文简介 + 路面类型 + 已选状态）+ 五张车辆卡片（参数条、已选状态），斜体大标题与荧光黄绿强调色。
- **加载画面**：切换赛道/车辆时的不透明加载层与进度条。
- **自由驾驶**：
  - 4 个 GEVP `Wheel` 射线悬挂 + 刷子轮胎模型 + 自动变速箱（含自动倒挡）+ 手刹，车身碰撞盒 + 地图三角网碰撞。
  - 三组机位的跟随相机（移植自 dirt-rally 的 `CameraRig`，见 `scripts/game/camera_rig.gd`）：`V` 键循环切换「近身追尾 / 远景追尾 / 引擎盖」。相机**独立于车身**，追尾机位不继承车身的侧倾/俯仰/悬挂抖动；机位到车的距离**恒定**（平滑方向、用车当前的位置重建机位，所以提速时镜头不会越跑越远）。鼠标左右移动可以转视角，两种行为按视角分：车外是**绕着车身转**（轨道式，能看到车身侧面），引擎盖**钉死不动**；纵向位移一律丢弃（所有视角都不能上下转），停手 0.45 s 后按设置自动回中。切换视角有 0.32 s 的滑动过渡，撞击时按接触冲量抖镜头。机位参数全部在 `camera_rig.gd` 的 `VIEWS` 一张表里，逐车不再单独调。
  - 掉出世界（低于出生点 45 m）自动复位。
- **HUD**：左上赛道/车辆，右上用时/最高速，右下档位角标 + 速度 + 分段 RPM 条 + 转速，左下按键提示，顶部 toast（如「已重置到出发点」）。
- **暂停/重置**：`Esc` 暂停，暂停菜单可继续、重置或返回主菜单并释放当前会话；`R` 与暂停菜单重置在行驶中复位后车辆稳定静止，不再弹飞。暂停时鼠标释放（菜单按钮要点），收起菜单重新锁回屏幕中心。

## 工程结构

```
re-nfs/
├─ project.godot            工程配置（1280×720、Jolt、120Hz 物理、D3D12、MSAA 2x）
├─ export_presets.cfg       Windows 导出预设（入库，CI 与本地共用）
├─ Makefile                 开发命令快捷入口（make help）
├─ .github/workflows/       release.yml：发版时在 CI 上导出 Windows 包
├─ scenes/main.tscn         唯一主场景：根 Node + scripts/main.gd
├─ scripts/
│  ├─ main.gd               状态机 MENU → LOADING → DRIVING ⇄ PAUSED，运行时注册 InputMap
│  ├─ game/
│  │  ├─ car_specs.gd       15 张赛道与五辆车的全部静态参数（出生点、环境、GEVP 参数）
│  │  ├─ camera_rig.gd      三组机位的跟随相机 + 鼠标视角（CameraRig，移植自 dirt-rally）
│  │  └─ session.gd         单局：环境/地图碰撞/车辆构建/输入/相机接线/重置
│  ├─ core/
│  │  ├─ renfs_mesh.gd      读取 generated/*.bin → ArrayMesh + 碰撞三角（RenfsMesh）
│  │  ├─ game_settings.gd   user://settings.cfg 读写（GameSettings）
│  │  ├─ look_settings.gd   视角设置：开关/灵敏度/回中/当前视角（LookSettings）
│  │  └─ ui_theme.gd        配色、字体、面板与按钮样式（RenfsUI）
│  └─ ui/                   menu.gd / hud.gd / rpm_bar.gd / pause_menu.gd / loading.gd
├─ addons/gevp/             Godot Easy Vehicle Physics（MIT，含 1 处 reNFS 补丁）
├─ generated/               资产流水线产物：*.bin 与 ui/*.png（不要手改）
├─ assets/NFS5_export/      原始导出资源（只读，未做任何修改）
├─ assets/NFS6_export/      NFS6（Hot Pursuit 2）车辆导出，目前含 M5（只读）
├─ tools/
│  ├─ build_assets.mjs      OBJ 导出 → generated/*.bin
│  ├─ render_art.gd         → generated/ui/*.png 菜单缩略图
│  ├─ nfs5_scn.mjs          解析原版 NFS5 场景文件（起点线 / 终点线 / 路标）
│  ├─ extract_routes.mjs    原版关卡数据 → 各赛道起点 / 终点 / 行车方向
│  ├─ road_frame.mjs / find_spawn.mjs / probe_surface.mjs / preview_built.gd  排查辅助
│  ├─ auto_test.gd          端到端自动化测试（真实主场景 + 真实键鼠事件 + 截图）
│  ├─ test_camera.gd        相机门禁（视角表 / 两种鼠标行为 / FOV / 车身显隐 / 机位距离）
│  ├─ test_suspension.gd    悬挂门禁（落地 / 急刹时轮胎上抬量 vs 轮拱余量）
│  ├─ measure_arch_gaps.mjs 实测各车轮拱余量 → generated/arch_gaps.json
│  ├─ verify_tracks.gd      逐赛道批量验证（落车 / 起步 / 截图）
│  ├─ capture_docs.gd       重新生成 README 的交付截图 → docs/screenshots/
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
├─ gt1.car.bin         911 GT1 车身（8 surfaces）+ 4 个轮子
├─ 356_1.car.bin       356 1.5 车身（7 surfaces）+ 4 个轮子
├─ 914.car.bin         914/4 车身（6 surfaces）+ 4 个轮子
├─ 996.car.bin         911 Carrera 车身（8 surfaces）+ 4 个轮子
├─ m5.car.bin          M5 车身（4 surfaces）+ 4 个轮子（NFS6 导出）
├─ routes.json         extract_routes.mjs 产出的起终点与方向数据
└─ ui/                 菜单缩略图（由 tools/render_art.gd 生成）
   ├─ car_gt1.png / car_356_1.png / car_914.png / car_996.png / car_m5.png
   └─ map_<trackId>.png × 15
```

- 格式：magic `"RENFSBIN"` + u32 header 长度 + u32 payload 偏移 + JSON header + 对齐后的二进制块（位置/法线/UV/索引分块，运行时直接 `PackedByteArray.to_vector3_array()`，无需逐顶点 GDScript 循环）。
- 坐标变换：地图 `(x, z, -y)`，NFS5 车辆 `(-x, z, y)`，NFS6 车辆 `(x, z, -y)`（两者都是保绕序的刚体旋转）；NFS6 导出以地面 z = -0.70 为原点，构建时按最低点整体抬高 0.697 m 让轮胎落在地面 y = 0。UV 的 V 翻转 `1 - v`。
- 法线/绕序：对朝下的路面三角翻转发线并交换发射顺序（`orientUp`），保证正面朝上、背面剔除正常。
- 地图碰撞：只取 `rd*` 路面表面生成单个 `ConcavePolygonShape3D`（`backface_collision = true`），静态体加入组 `"Road"`（GEVP 轮胎按节点第一个 group 查表面参数字典）。`alps/untextured` 缺失贴图的表面用灰色材质兜底。
- 地图 header 额外记录 `road_bounds`（所有路面的包围盒），供缩略图取景与出生点探测使用。
- **单个网格最多 256 个 surface**（Godot 限制），而一张赛道有上百个材质面；`RenfsMesh.build_map()` 会把 surface 拆成多个 `ArrayMesh`，`session.gd` 为每个网格建一个 `MeshInstance3D`。否则 castle / monaco1 / monaco2 / monaco4 会丢面并刷 `MAX_MESH_SURFACES` 报错。
- 菜单缩略图：`godot --path . --script res://tools/render_art.gd` 生成 `generated/ui/car_gt1.png`、`car_356_1.png`、`car_914.png`、`car_996.png`、`car_m5.png`（900×520 透明底 3/4 视角）和全部 15 张 `map_<trackId>.png`（720×480 透明底俯视图）；加参数 `-- cars` 可只重渲车辆图。
- NFS6 的 `trans` / `add` 混合表面在 header 里带 `blend` 与 `blend_alpha` 字段，`RenfsMesh.make_car_material()` 据此设 `TRANSPARENCY_ALPHA`（玻璃 0.6）/ `BLEND_MODE_ADD`（灯罩 0.7）。
- **NFS5 车贴图一张图集同时干两件事**：`alpha=0` 的区域是「本该透明」的覆盖件（大灯、门把手、贴花 —— 它们在 NFS5 里是独立的平板零件，悬在车皮外一两厘米），`alpha>=77` 的区域是车漆的烘焙 AO。所以构建按面采样贴图 alpha，把采样到全透明（alpha<16）的面拆成独立的 `cutout` surface（header 里记 `alpha: "cutout"`），运行时用 `TRANSPARENCY_ALPHA_SCISSOR`（阈值 0.25，卡在全透明的 0 与最暗的 AO 77/255≈0.30 之间）裁掉，阴影也按 alpha 抠（`alpha_scissor_shadow`）。
  - 不做这一步的话，这些平板零件会整块按不透明渲染 —— 透明区域的 RGB 兜底色（黑或白）直接变成一块块浮在车身上的方板：gt1 侧裙上浮一块白板、机盖上一块黑楔子、车门上一个黑方块。
  - 玻璃类零件（`InteriorGlass` / `DoorWindow` 等）不参与裁剪：NFS5 原版的玻璃确实是透明的，但 reNFS 没有内饰模型，抠掉玻璃只会让人看进车壳内侧。
  - `WheelWell`（轮拱内衬）要取：它是沿车身侧面延伸的平板（gt1 长 3.60 m、宽 2.04 m），但不是浮在车皮外的零件 —— 它正好补住轮拱口，少了它轮拱是通的，能一眼看进车壳内侧（对面那侧的内翼子板直接露出来）。它的贴图整块是纯黑（rgb 0,0,0，不是 alpha=0），所以不能按 alpha 裁掉，只能当不透明件。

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

前四辆（GT1 / 356 1.5 / 914/4 / 911 Carrera）的**车型与性能参数来自原版 NFS5 数据**，不是凭空编的：

- **车名 / 车型**：`FEData/Data/nfs5.car`（纯文本车辆表），例如 914 对应 `'74 914/4 1.8`、996 对应 `'98 911 Carrera 3.4L`。
- **物理参数**：`GameData/Simulation/CarData/*.sim`，每个文件 328 字节，头部是车型名，后面是浮点结构：质量（磅）、前进挡数、倒挡比、各挡齿比、终传、峰值扭矩曲线（16 点）、最高转速等。`car_specs.gd` 里的 `mass` / `gears` / `final_drive` / `reverse_ratio` / `max_torque` / `max_rpm` 就直接取自这里（质量按 1 lb = 0.45359 kg 换算）。
- 一个 `.crp` 会被多个车型变体共用（914/4 有 1.7 / 1.8 / 2.0 三档，996 有 3.4 / 4 的硬顶与敞篷四档），共用同一套底盘数据，所以按变体取对应的 `.sim` 即可。
- 第五辆 **M5** 来自 NFS6（Hot Pursuit 2）导出包 `assets/NFS6_export/cars/m5`。导出包里只有模型（`geometry.obj` / 贴图 / `skins.json` / `lighting.json`），没有 NFS5 那样的 `.sim` 车辆数据，所以 M5 的性能参数按实车资料填写：2000 款宝马 M5 (E39)，4.9 L S62 V8 自然吸气 400 PS / 500 N·m，6 挡手动、整备质量 1795 kg、后驱。

| 车辆         | 原版车型                 | 质量              | 前进挡齿比                              | 终传 / 倒挡 | 峰值扭矩 | 最高转速 | 数据来源           |
| ------------ | ------------------------ | ----------------- | --------------------------------------- | ----------- | -------- | -------- | ------------------ |
| 911 GT1      | 1998 Porsche GT1 3.6     | 2400 lb / 1089 kg | 2.60 / 1.75 / 1.35 / 1.10 / 0.90 / 0.70 | 3.44 / 3.55 | 527 N·m | 7500     | `GT1race.sim`    |
| 356 1.5      | 1952 356 coupe 1.5L      | 2100 lb / 953 kg  | 3.09 / 1.77 / 1.13 / 0.85               | 4.43 / 3.60 | 75 N·m  | 6000     | `356coupe15.sim` |
| 914/4        | 1974 914/4 coupe 1.8L    | 2450 lb / 1111 kg | 3.09 / 1.89 / 1.32 / 1.00 / 0.76        | 4.43 / 2.80 | 107 N·m | 5800     | `914coupe18.sim` |
| 911 Carrera  | 1998 996 Carrera 3.4L    | 2350 lb / 1066 kg | 3.82 / 2.20 / 1.52 / 1.22 / 1.02 / 0.84 | 3.44 / 3.55 | 258 N·m | 7300     | `996coupe34.sim` |
| M5           | 2000 BMW M5 (E39)        | 1795 kg（实车）   | 4.23 / 2.52 / 1.66 / 1.22 / 1.00 / 0.83 | 3.62 / 3.75 | 500 N·m | 6600     | 实车参数（NFS6 模型） |

仍然是我们自己估算的部分：**悬挂行程 / 阻尼 / 防倾杆 / 前后配重 / 重心高度 / 轮胎宽度与刚度 / 碰撞盒**——原版 `.sim` 里对应的是另一套模型（角度、扭矩曲线采样），不能直接搬过来，按车型特征换算；碰撞盒尺寸由导出模型的包围盒反推（车身宽约 ×0.92、长约 ×0.93，盒底离地约 0.2 m）。相机机位是全局的（`camera_rig.gd` 的 `VIEWS`），逐车不再单独调。

另外，NFS5 的车辆模型里同一块几何常常被写进多个零件（`Body` 里已含车灯与风挡三角、`HoodIn` 与 `HoodOut` 完全重合），构建时按 `allow` 白名单只取其中一份，避免 z-fighting；996 的三个车身变体（`Body` / `Body1` / `Body2`）与敞篷顶（`Cabrio` 系列）同理，只保留硬顶形态。

## NFS5 与 NFS6 车辆模型导出格式区别

两代导出包都是 `geometry.obj` + `geometry_extra.json` + `material.mtl`，但对象命名、LOD 组织、材质和坐标约定完全不同，`tools/build_assets.mjs` 里是两条解析分支：

| 对比项 | NFS5 导出（`assets/NFS5_export/cars/*`） | NFS6 导出（`assets/NFS6_export/cars/m5`） |
| --- | --- | --- |
| `geometry_extra.json` 顶层 | `nfs5Car`（`articles` 零件表：零件号、可用 LOD 列表、动画帧） | `curves` / `dummies` / `objects`：`dummies` 是 32 个挂点（`WHEEL_FRONT_LEFT` 等四轮、`PLAYER`、`hood`、`door_left`、各 `LIGHT_*`、`EXHAUST_*` 等）；`objects` 是对象名 → `{eaglBlend, eaglShader, eaglVertexAlpha?}` |
| OBJ 对象命名 | `Body_a17_LOD1_ai0_page_0`：`零件名_a零件号_LOD档_ai动画帧_贴图页` | `hp_0_ALPHA_OPAQUE_RUBBER_WRLShape`、`mp_26_MIDLOD_BODYShape`、`lp_11_ALPHA_OPAQUE_RUBBER_LOD_WFLShape`：`hp_/mp_/lp_` 前缀 + 编号 + `GEOM_` 或 `ALPHA_(类型)_` + 零件名 |
| LOD 组织 | 同一零件的不同 LOD 各有对象，`articles.lods` 列出可用档位，构建取 LOD1 | 高 / 中 / 低模是**整车三套**：`hp_` 高模零件、`mp_26` 中模整壳、`lp_` 低模（`lp_20` 低模整壳 + 4 个低模轮子）；构建只取 `hp_`，否则与整壳重叠闪烁 |
| 多帧零件 / 附加件 | 用 `aiN` 后缀区分动画帧（如 `Ant` 2 帧、`Wiper1a` 6 帧），全部取会叠出多根天线 / 扇形雨刮，构建只取 `ai0` | 没有 `aiN` 帧；有可选附加件 `ADDON_1/2/3`，M5 的 `ADDON_2/3` 是悬在车顶上方的附加架，构建用 `exclude` 排除 |
| 材质 / 贴图 | 每零件一套材质页 `page_x.png`（部分带 `_alpha`），`material.mtl` 有多个 `newmtl`，`alpha_mode` 写在 mtl | 全车只有 3 个材质：`skin`（全车共用一张 512×512 `textures/skin.png` 图集）、`wl00`（高模轮毂 / 刹车）、`wlod`（低模轮子）；`material.mtl` 只有 3 条 |
| 混合模式 | 由材质页 / 贴图 alpha 决定；同一材质页按 alpha 拆成「不透明」与「cutout」两个 surface（见上文） | 写在 `geometry_extra.objects` 的 `eaglBlend`：`opaque` / `trans`（风挡、车窗，`eaglVertexAlpha=0.6`）/ `add`（灯罩，0.698）；构建按对象拆成 `skin` / `skin_trans` / `skin_add` 表面，header 记 `blend` 与 `blend_alpha` |
| 坐标与原点 | Z 向上、-Y 为车头；车体已摆在落地位置（轮胎底部约在 y=0） | Z 向上、+Y 为车头（左 = -X）；整车悬在原点下方，轮胎接地最低点在 z=-0.70；构建用 `(x, z, -y)` 旋转并整体抬高 0.697 m |
| 轮子 | `WheelFront` / `WheelRear` 零件对象（左右轮是同一零件的不同零件号，例如 `WheelFront_a26` 与 `WheelFront_a132`），按包围盒中心自动分 FL/FR/RL/RR | 每个轮子单独对象：高模 `hp_*_WFL/WFR/WRL/WRR`（575 三角/轮，材质 `wl00`），低模 `lp_*_LOD_W*`（138 三角，材质 `wlod`）；构建只取高模，按 `W**` 后缀分四角；刹车盘 `BRAKE_LF/LR/RR/RF` 也是独立对象（不随轮转），留在车身里 |
| 其他文件 | `body.blend` + 导出附带的贴图页 | 额外有 `skins.json`（10 种车漆，带 specular 参数）、`lighting.json`（6 个环境的光照 / 反射贴图配置）、`textures/skins/*`、`textures/glows/*`、`textures/environment/*`；当前游戏只用默认 `textures/skin.png`（白色车漆） |

M5 的 `geometry.obj` 共 38 个对象（32 个 `hp_` + 5 个 `lp_` + 1 个 `mp_`）；构建时取 26 个 `hp_` 车体件（排除 4 个轮子和 `ADDON_2/3`）加 4 个 `hp_` 高模轮子，`m5.car.bin` 约 0.33 MB。

## 车辆物理：GEVP 接入说明

- 来源：[DAShoe1/Godot-Easy-Vehicle-Physics](https://github.com/DAShoe1/Godot-Easy-Vehicle-Physics)（MIT，含 Dechode/Godot-Advanced-Vehicle 部分），插件代码位于 `addons/gevp/`（随附 LICENSE 与上游 README）。
- 接入方式：`scripts/game/session.gd` 在运行时组装 GEVP `Vehicle`（`RigidBody3D`）与 4 个 `Wheel`（`RayCast3D`，直接子节点，各带 `wheel_node` 显示网格）；全部调校参数在 `scripts/game/car_specs.gd` 中按车配置（质量、前后配重、重心偏移、扭矩曲线、6/5 挡齿比、倒挡比、悬挂行程/阻尼/防倾杆、轮胎宽度与刚度、碰撞盒）。车身与轮子几何来自 `generated/*.car.bin`。相机不用 GEVP 自带的 `camera.gd`，改用移植自 dirt-rally 的 `scripts/game/camera_rig.gd`（三组机位 + 鼠标视角）。
- 输入层没有使用 GEVP 自带的 `VehicleController` 与 `camera.gd`，而是由 `session.gd` 自行读取 InputMap 并写入 `throttle_input / brake_input / steering_input / handbrake_input / clutch_input`，以便处理倒挡油门刹车对调、手刹联动离合、中文提示和暂停状态控制。

相对上游的必要修正共 4 处（均带注释说明）：

1. **轮子历史播种**（`scripts/game/session.gd`）：GEVP 的 `Wheel.previous_global_position` 初值为 `(0,0,0)`，首帧会算出极大的轮速并由轮胎模型把车弹飞。现在在车辆加入场景后以及每次重置时，为 `Vehicle` 与每个 `Wheel` 重新播种 `previous_global_position`、清零 `local_velocity / previous_velocity / spin / force_vector / slip_vector / previous_compression`，并把传动系（档位、转速、油门/刹车/离合量、换挡标志）一并复位（否则倒挡高转速下重置会自行倒车）。
2. **弹簧限位量纲修正**（`addons/gevp/scripts/wheel.gd` 第 252 行附近，`# reNFS patch`）：原式把 `spring_force / wheel_mass`（m/s²）与 `spring_speed_mm_per_seconds`（mm/s）相减，快速压缩时把 `max_spring_length` 压到 0，弹簧力清零导致车身沉入地面。改为 `max_spring_length = spring_length`。
3. **重置瞬移走物理服务器**（`scripts/game/session.gd` 的 `reset_car()`）：在输入处理阶段直接给 `RigidBody3D.global_transform` 赋值，会被刚体旧的物理服务器状态在下一物理帧拉回，造成「重置后被弹飞」。现在用 `PhysicsServer3D.body_set_state()` 同步写入 `TRANSFORM / LINEAR_VELOCITY / ANGULAR_VELOCITY`。
4. **起步离合渐进接合**（`addons/gevp/scripts/vehicle.gd` 的 `process_throttle()` / `process_transmission()`）：上游在起步时把离合完全分离，要等发动机空转到 `clutch_out_rpm` 才接合（空挡还要超过该转速才挂 1 挡），低扭矩的 914（峰值 107 N·m）停车后再给油要空等 1.2 s 以上车才动，倒车同理。现在踩下油门时离合器从怠速开始随转速线性滑磨接合，到 `clutch_out_rpm` 完全锁止；空挡状态下踩油门立即挂 1 挡。挂挡过程中仍完全分离离合，手刹（`clutch_input`）仍能断开离合。

### 悬挂行程与轮胎穿模

GEVP 的轮子只是射线，没有实体碰撞体，视觉轮子的位置由射线长度决定（`addons/gevp/scripts/wheel.gd`：`wheel_node.position.y = -raw_spring_length - 胎壁压缩`）。这里有两条必须记住的恒等式：

```
静态悬挂长度 = 行程 × (1 − rest)                 # 车身能下沉多少才把悬挂压到底
胎顶上抬量 ≡ 车身下沉量                          # 轮胎始终贴地，车身一沉轮胎就相对车身上抬
触底支撑力   = 行程 × 1000 × 弹簧刚度 = 单轮重量 / rest
```

第一条和第三条会互相牵制：把 `rest` 调大能压住胎顶上抬，但触底支撑力会按 `1/rest` 缩水，落地时刹不住剩余速度，车身一路扎进路面。改前 GT1 前轮 `rest = 0.5`（触底力 2 倍单轮重量），改后 `rest = 0.933` 只剩 1.07 倍，实测落地车身下沉 190 mm、轮胎整个埋进地里。

所以现在的做法是**把两件事解耦**，而不是靠调参数二选一：

- **胎壁压缩**（`addons/gevp/scripts/wheel.gd`）：GEVP 没有胎壁模型，轮胎是一根贴地的刚性圆柱，「胎顶上抬多少」和「车身下沉多少」是同一个数，于是「胎顶不插翼子板」和「车身不沉进路面」天然打架。真实车靠胎壁压扁解决：侧壁压下去，接触面仍然贴地，胎顶不再往上爬。现在把超出轮拱余量的那部分上抬量用压扁的胎壁吃掉（轮心下沉多少，胎顶就降多少，胎面始终贴地），胎顶就卡在余量上。
- **硬限位**（`addons/gevp/scripts/wheel.gd` 的 `bump_stop_rate`）：原代码把车身压过行程的深度 clamp 掉，弹簧力被钉在上限，bump stop 既看不到下沉速度也没有深度项，于是车身继续下沉。现在保留超程深度，力随深度增长；bump stop 的重力分量也改用**地面法线**而不是车身 up 轴（落地俯仰时 `basis.y` 会让这一项塌掉，恰好在最需要的时候失去支撑）。
- **抬车高**（`scripts/game/car_specs.gd` 的 `ride_height`）：NFS5 车模的离地余量天差地别，gt1 的前扰流板静止时离地只有 31 mm，而车头在 2.41 m 外 —— 急刹点头 0.9° 就是 38 mm 下坠，前唇直接插进路面。急刹点头由弹簧刚度决定（改刚度就改手感），缩短行程也治不了，只能抬车高。实现是**把轮子挂点往下挪同样的距离**：车身离地 X，轮胎照样贴地，悬挂静态长度、刚度、阻尼、CG 离地高度全都不变，**操控零影响**；代价是胎顶相对翼子板下降 X，轮拱余量随之变大（实测余量与胎壁压缩上限都要加上 ride_height）。
- `scripts/game/car_specs.gd`：各车 `rest` 一律 0.5（触底力 2 倍单轮重量），行程 70~100 mm。改 `rest`/行程时必须保持 `行程 × rest` 不变，否则弹簧刚度与阻尼都会变（GEVP 的 `calculate_spring_rate` 用的就是这个乘积），操控手感会跟着变。
- `tools/measure_arch_gaps.mjs` 用**轮胎圆柱**（不是球）与车身三角形做实体求交，逐轮量出「胎顶还能抬多高才顶到外覆车身」，结果写进 `generated/arch_gaps.json`。轮拱内衬（WheelWell / Bottom / BRAKE_*）与被 alpha 裁剪掉的覆盖件不计入。`scripts/game/session.gd` 读这份数据交给每个轮子，作为胎壁压缩的上限。
- `tools/test_suspension.gd` 在真实场景里跑落地（2.5 m 落差）与急刹，四个方向一起查：胎顶有效上抬量 ≤ 轮拱余量、底盘碰撞盒不入地、**车壳最低点始终在地面之上（绝对判据，不许刮地）**、轮胎最低点始终在地面上。

### 车身配色

菜单里选车时可以选车身配色（色板在车卡片下面），每辆车各存一份，存进 `user://settings.cfg` 的 paint 段。

**两代车模的换色机制完全不同**，但对外是同一份色板（`scripts/game/car_specs.gd` 的 `PAINT_SCHEMES`：白 / 红 / 蓝 / 绿 / 黑 / 银，m5 另有原生的「警车涂装」）：

| | NFS5（gt1 / 356_1 / 914 / 996） | NFS6（m5） |
|---|---|---|
| 颜色存在哪 | 烘焙在 `assets/page_N.png` 图集里，每辆车独一份，**没有多套配色资源** | `textures/skins/skin00..07-skin.png` 共 9 套原生配色（`skins.json` 里有名字和高光参数） |
| 怎么换 | 只能对「涂装面」做**乘法染色**（贴图白 × 目标色，AO 暗部跟着变暗） | **换整张 skin 贴图**，一次换掉整车（连内饰、底盘一起换） |
| 精度 | 只染涂装面；贴花（`Decal`）、副涂装件保持原色，和 NFS5 原版行为一致 | 100% 原生，还原度最高 |

实现要点：

- **NFS5 的涂装面**在构建时单独拆成 `paint: true` 的 surface（`tools/build_assets.mjs` 的 `PAINT_PARTS`）：`article.flags & 1`（NFS5 原版标记的「随车身涂装」零件）**并上**一份语义名单（Body / Roof / HoodOut / DoorOut / 裙边 / 尾翼…）。两个来源都要：flags 在各车之间不一致（914 的门板在里面、gt1 的不在），光靠 flags 会出现「红车身 + 白尾翼」的半成品配色。乘法染色对深色像素天然无影响（黑 × 任何颜色还是黑），所以原本就是黑色的排气 / 扩散器不会被染坏。
- **实测确认 NFS5 的车漆是中性白底**（gt1 214/232、356_1 214、914 216、996 210），这是乘法染色能成立的前提。用 `node tools/build_assets.mjs --diag-paint` 可以逐零件打印贴图主色与涂装归属。
- `scripts/core/paint_settings.gd` 是配色的唯一定义处：菜单写入、RaceSession 建车时读取。存的是**方案 id** 而不是下标 —— 色板以后增删条目时，下标会错位（选好的红车突然变蓝）。
- `tools/test_paint.gd` 门禁：每辆车每个方案都建一次车，逐 surface 检查涂装面上了色、副涂装面和轮子没被染、surface 数量没变，外加持久化往返（写进去读得回来、非法 id 不写盘、每辆车互不串）。
- `tools/preview_paint.gd`：目视复核工具，把每辆车每个方案渲成一张特写（需开窗口）。

## 测试与验证

```powershell
# 1) 端到端测试（真实主场景，真实鼠标/键盘事件，双地图双车 + 逐车体检，输出截图到 tools/shots/）
godot --path . --resolution 1280x720 --fixed-fps 60 --script res://tools/auto_test.gd
#    加环境变量 RENFS_TEST_NO_SHOTS=1 可跳过截图；无头（--headless）下也会自动跳过截图（逻辑照常验证）

# 2) 全赛道批量验证（15 张图逐张加载、落车、起步，输出截图到 tools/shots/）
godot --path . --resolution 1280x720 --fixed-fps 60 --script res://tools/verify_tracks.gd

# 3) 真实时间冒烟测试（不锁帧率，统计实际 FPS 并截图）
godot --path . --resolution 1280x720 --script res://tools/smoke_realtime.gd

# 4) 相机门禁（视角表自洽 / 两种鼠标行为 / FOV 恒定 / 车身显隐 / 机位距离恒定）
godot --headless --fixed-fps 60 --path . -s res://tools/test_camera.gd

# 5) 悬挂门禁（落地 + 急刹：胎顶上抬量、车身下沉量、轮胎贴地四项一起查）
#    轮拱余量来自 generated/arch_gaps.json，重新构建车资产后需先跑：
#    node tools/measure_arch_gaps.mjs
godot --headless --fixed-fps 60 --path . -s res://tools/test_suspension.gd

# 5b) 悬挂目视复核（把车摔下来，在压缩最深时从侧面截图，需开窗口）
godot --path . --resolution 1280x720 --fixed-fps 60 -s res://tools/preview_squash.gd

# 5c) 车身配色门禁（涂装面上色 / 副涂装件与轮子不被染 / 持久化往返）
godot --headless --fixed-fps 60 --path . -s res://tools/test_paint.gd

# 5d) 配色目视复核（每辆车每个方案渲一张特写，需开窗口）
godot --path . --resolution 900x600 --fixed-fps 60 -s res://tools/preview_paint.gd

# 6) 重新生成 README 的交付截图（docs/screenshots/，需开窗口）
godot --path . --resolution 1280x720 --fixed-fps 60 --script res://tools/capture_docs.gd
```

> ⚠️ `auto_test.gd` 必须**开窗口**跑（就是上面第 1 条命令，别加 `--headless`）：
> 合成鼠标事件要经过窗口的 GUI 命中测试，无头模式下按不到任何控件 ——
> 主菜单卡片和暂停菜单按钮都不响应，门禁会从「暂停菜单点重置」那一步整片变红，
> 后面十几条都是连锁反应。`test_camera.gd` 不点鼠标，无头跑即可。

最近一次运行结果：

- `auto_test.gd`：**ALL PASSED**。覆盖：进入菜单 → 加载 AUTOBAHN/GT1 → 四轮着地、怠速稳定在出生点 → 全油门约 6 秒到 126 km/h（autobahn 有起伏，峰值随路段变化）→ 转向改变航向 → 刹车到停、行驶 215 m → `Esc` 暂停 → 暂停菜单按钮重置（40 帧后距出生点 0.01 m）→ 再行驶 25 m 后物理 `R` 键重置（距出生点 0.00 m）→ 停住后按刹车自动倒挡（56.7 km/h，gear=-1）→ 倒挡中油门前溜/制动并回到 1 挡 → `Esc` 暂停/恢复 → 暂停菜单返回主菜单释放会话 → 真实鼠标点选 ALPS 与 356 卡片并点击开始 → 加载 ALPS/356 1.5 → 四轮着地、加速到 55 km/h → **逐车体检**：五辆车依次在 SKIDPAD 加载 → 四轮着地（contacts=4）→ 怠速停在出生点（漂移 0.00 m）→ 踩下油门后起步时间（GT1 0.12 / 356 1.5 0.13 / 914 0.20 / 996 0.12 / M5 0.12 s，门槛 0.7 s）→ 全油门 3 秒后的速度（GT1 82.2 / 356 1.5 51.4 / 914 17.2 / 996 42.3 / M5 58.1 km/h）→ 逐辆退回主菜单。
- `test_camera.gd`：**ALL PASSED**（12 项）。视角表自洽（3 个视角参数齐全、鼠标模式标对）→ 鼠标面：车外横移 100 px 机位绕车身转 12.00°（标准档 0.12 度/像素）、绕车过程中距离恒定 4.60 m、顶在 180° 上限、纵向位移完全无效；引擎盖的鼠标位移机位与朝向一动不动；切视角后偏转清零 → 视角面：`V` 键轮完 3 个视角、每个视角的 FOV 等于视角表写死的值、第一人称藏车身其余露车身 → 距离面：车速最高 37.5 m/s 时机位距离仍是 4.60 m / 7.20 m（自测偏差 0.000 m）。
- `verify_tracks.gd`：**ALL PASSED**（15/15 赛道）。逐张图验证：地图加载成功 → 四轮着地（contacts=4）→ 怠速停在出生点（漂移 0.00~3.47 m）→ 全油门 2 秒后 46~68 km/h 并驶离出生点；每张图都留了 `tools/shots/verify_<trackId>.png` 与 `verify_<trackId>_drive.png` 实机截图。
- `test_suspension.gd`：**ALL PASSED**（五辆车 × 落地 + 急刹）。GEVP 的轮子没有实体碰撞体，悬挂一压缩轮胎就相对车身上抬，上抬量 = 行程 × (1 − rest) − 当前弹簧长度；门禁在真实场景里把车从 2.5 m 高处落下、再全油门后急刹，量实测上抬量并与实测轮拱余量对比。实测余量（`tools/measure_arch_gaps.mjs` 产出）：GT1 前 7.5 / 后 57.5 mm，356 1.5 前 135 / 后 10 mm，914 前 65 / 后 156 mm，996 前 72.5 / 后 45 mm，M5 前 57.5 / 后 35 mm；当前设定的上抬量分别是 5.0/30.0、29.9/5.3、29.7/30.0、25.0/29.9、25.0/29.9 mm，全部落在余量内。
- `test_paint.gd`：**ALL PASSED**（五辆车 × 每个配色方案）。逐 surface 查：涂装面材质颜色等于方案色、副涂装面（尾翼 / 裙边 / 贴花）与轮子保持原色、选色不改变 surface 数量；外加持久化往返（写进去读得回来、非法方案 id 不写盘、每辆车互不串）。门禁跑完会还原玩家原本的配色。
- `smoke_realtime.gd`：**OK**。RTX 4060 Laptop @ 1280×720 D3D12 Forward+：加载 220 ms，6 秒驾驶平均 **99.6 FPS**，最差帧 27 ms，0→85 km/h。
- 所有 GDScript 脚本通过 `--headless --check-only`；`--headless --import` 无报错、无警告。

## 已知限制（原型阶段）

- 玩法目前只有自由驾驶 + 用时/最高速统计：**没有**圈数/检查点计时、对手车、排名或重开整局的规则。终点线坐标已经备好（`car_specs.gd` 的 `finish`），但还没有圈速判定。
- monaco1~5 没有原版路线文件，起点是用官方相机路径 + 路面几何推断的，不是原版起跑线。
- 未接入音效（`addons/gevp/sounds` 随库附带但未使用）。
- 地图碰撞只覆盖 `rd*` 路面表面，护栏/建筑/树木等装饰不参与碰撞；冲出路面可能掉出世界，由自动复位兜底。
- 车辆参数里的质量、齿比、终传、倒挡比、峰值扭矩、最高转速：NFS5 四辆车取自原版 `.sim` 数据，M5 按实车资料填写（见「车辆数据来源」）；悬挂、轮胎、转向、碰撞盒等仍是按车型特征估算的，`CARS` 中的参数可直接调整。
- 悬挂行程受车模轮拱余量限制：GT1 前轮与 356 1.5 后轮的余量只有 7.5 / 10 mm，为了不让轮胎插进翼子板，这两个轴的压缩行程只剩几毫米，过坎时更容易离地。要换回更软的悬挂，只能先把车身网格整体抬高（抬车身＝加大轮拱余量），目前没有做。
- 键盘操作（InputMap 在 `main.gd` 运行时注册，改键改 `KEY_BINDINGS` 即可）+ 鼠标视角（横向移动转视角，灵敏度与回中在暂停菜单里调，存在 `user://settings.cfg`）。

## 许可与致谢

- 车辆物理：[Godot Easy Vehicle Physics](https://github.com/DAShoe1/Godot-Easy-Vehicle-Physics)，MIT License，版权归 Baron Wittman 及 Dechode（Godot-Advanced-Vehicle）所有；许可全文见 `addons/gevp/LICENSE` 与 `addons/gevp/README.md`。
- 地图与车辆素材：来自 `assets/NFS5_export` 与 `assets/NFS6_export` 的导出文件（The Need for Speed 系列相关素材，版权归原权利方所有），仅用于本地技术演示与学习，请勿再分发。
