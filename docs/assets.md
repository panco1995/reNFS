# 资源与资产流水线

## 资源来源清单

本项目用到的素材分四类。前两类是仓库里直接带的导出包，后两类需要玩家自己准备。

| 来源 | 内容 | 位置 | 备注 |
| --- | --- | --- | --- |
| **NFS5 导出包** | 赛道（`maps/`）与车辆（`cars/`）的 OBJ、贴图、场景元数据 | `assets/NFS5_export/`（入库） | 含 911 GT1 / 356 1.5 / 914/4 / 911 Carrera 四辆车与全部赛道 |
| **NFS6 导出包**（Hot Pursuit 2） | M5 的 OBJ、贴图、`skins.json`、`lighting.json` | `assets/NFS6_export/`（入库） | 目前只有 M5 一辆车 |
| **原版 NFS5 游戏数据** | 赛道起终点场景文件、车辆性能参数 `.sim`、车辆表 `nfs5.car` | 仓库外（玩家本地的游戏安装目录） | 只用来**取数**，不随仓库分发；取数脚本见下文 |
| **第三方库** | 车辆物理 GEVP（MIT） | `addons/gevp/`（入库） | 含 1 处 reNFS 补丁，见[车辆物理与配色](vehicle-physics.md) |
| **字体** | UI 字体（英文 / 简体中文 / 日文） | `assets/fonts/`（入库） | 开源 **SIL OFL 1.1**：Anton（拉丁展示）+ Noto Sans SC / JP 可变字重（`wght` 轴）；许可全文随文件（`*-OFL.txt`） |

导出包里**不含**原版游戏的可执行文件与原始美术资源，只有本项目自行导出的中间数据（OBJ / 贴图 / 元数据）。素材版权归原权利方所有，请勿再分发。

### 原版游戏数据怎么用

两类数据来自玩家本地的 NFS5 安装目录，脚本直接读绝对路径，不入库：

| 数据 | 用途 | 出处 |
| --- | --- | --- |
| 赛道起终点 | 决定每条赛道的出生点与行车方向 | `<NFS5>/GameData/Track/*_fstart.scn` 等场景文件 |
| 车辆性能参数 | 质量、齿比、终传、倒挡比、扭矩曲线、最高转速 | `<NFS5>/GameData/Simulation/CarData/*.sim` |
| 车型名 | 车辆显示名与原版车型对应关系 | `<NFS5>/FEData/Data/nfs5.car` |

机器上没有这些文件时，游戏照常能跑 —— 只是赛道起终点会退回到几何推断，NFS5 四辆车的性能参数会退回本仓库内置的值。

## 离线资产流水线

原始资源不直接交给 Godot 的 OBJ 导入器（surface 数量会被截断、坐标与绕序不适合），而是离线打包成自定义二进制：

```bash
node tools/build_assets.mjs
```

产物在 `generated/`（入库，**不要手改**）：

```
generated/
├─ <trackId>.map.bin   每条赛道一个：地图网格 + 路面碰撞三角
├─ <carId>.car.bin     每辆车一个：车身 + 四个轮子
├─ routes.json         extract_routes.mjs 产出的起终点与方向数据
├─ arch_gaps.json      measure_arch_gaps.mjs 实测的各车轮拱余量
├─ minimap/            extract_minimap.mjs 提取的小地图路网（每条赛道一个 json）
└─ ui/                 菜单缩略图（render_art.gd 生成）
```

### 二进制格式

magic `"RENFSBIN"` + u32 header 长度 + u32 payload 偏移 + JSON header + 对齐后的二进制块。
位置 / 法线 / UV / 索引分块存放，运行时直接 `PackedByteArray.to_vector3_array()`，不需要逐顶点的 GDScript 循环。

### 坐标与朝向

| 对象 | 变换 |
| --- | --- |
| 地图 | `(x, z, -y)` |
| NFS5 车辆 | `(-x, z, y)` |
| NFS6 车辆 | `(x, z, -y)` |

三种都是保绕序的刚体旋转。UV 的 V 翻转 `1 - v`。NFS6 导出以地面 `z = -0.70` 为原点，构建时按最低点整体抬到 `y = 0`，让轮胎落在地面上。

法线与绕序：对朝下的路面三角翻转发线并交换发射顺序（`orientUp`），保证正面朝上、背面剔除正常。

### 地图

- 碰撞只取 `rd*` 路面表面，生成单个 `ConcavePolygonShape3D`（`backface_collision = true`），静态体加入组 `"Road"` —— GEVP 轮胎按节点第一个 group 查表面参数字典。
- 缺贴图的表面用灰色材质兜底。
- header 额外记录 `road_bounds`（所有路面的包围盒），供缩略图取景与出生点探测使用。
- **单个网格最多 256 个 surface**（Godot 限制），而一张赛道有上百个材质面。`RenfsMesh.build_map()` 会把 surface 拆成多个 `ArrayMesh`，`session.gd` 为每个网格建一个 `MeshInstance3D`。不拆的话，大赛道的面会丢，并刷 `MAX_SURFACES` 报错。

### 车辆

**NFS5 车贴图一张图集同时干两件事**：`alpha = 0` 的区域是「本该透明」的覆盖件（大灯、门把手、贴花 —— 它们在 NFS5 里是独立的平板零件，悬在车皮外一两厘米），`alpha >= 77` 的区域是车漆的烘焙 AO。

所以构建时按面采样贴图 alpha，把采样到全透明（`alpha < 16`）的面拆成独立的 `cutout` surface（header 里记 `alpha: "cutout"`），运行时用 `TRANSPARENCY_ALPHA_SCISSOR`（阈值 0.25，卡在全透明的 0 与最暗的 AO 之间）裁掉，阴影也按 alpha 抠（`alpha_scissor_shadow`）。

不做这一步，这些平板零件会整块按不透明渲染 —— 透明区域的 RGB 兜底色直接变成一块块浮在车身上的方板。

玻璃类零件（`InteriorGlass` / `DoorWindow` 等）**不参与裁剪**：NFS5 原版的玻璃确实是透明的，但 reNFS 没有内饰模型，抠掉玻璃只会让人看进车壳内侧。

`WheelWell`（轮拱内衬）要取：它不是浮在车皮外的零件 —— 它正好补住轮拱口，少了它轮拱是通的，能一眼看进车壳内侧。它的贴图整块是纯黑（不是 `alpha = 0`），所以不能按 alpha 裁掉，只能当不透明件。

**NFS6 的混合表面**在 header 里带 `blend` 与 `blend_alpha` 字段（`opaque` / `trans` 玻璃 / `add` 灯罩），`RenfsMesh.make_car_material()` 据此设 `TRANSPARENCY_ALPHA` 或 `BLEND_MODE_ADD`。

**涂装面**（可换色的车身外覆盖板）在构建时单独拆成 `paint: true` 的 surface，判定见[车身配色](vehicle-physics.md#车身配色)。

**多份重叠几何**只取一份：NFS5 的车辆模型里同一块几何常常被写进多个零件（`Body` 里已含车灯与风挡三角、`HoodIn` 与 `HoodOut` 完全重合），构建时按 `allow` 白名单只取其中一份，避免 z-fighting；996 的三个车身变体与敞篷顶同理，只保留硬顶形态。

### 菜单缩略图

```bash
godot --path . --script res://tools/render_art.gd          # 全部
godot --path . --script res://tools/render_art.gd -- cars  # 只重渲车辆图
```

生成 `generated/ui/car_<carId>.png`（透明底 3/4 视角）与 `generated/ui/map_<trackId>.png`（透明底俯视图）。

## 赛道起终点数据

导出包（`assets/NFS5_export/maps/<id>/`）里**没有**任何路线信息：`geometry_extra.json` 的 `curves` / `dummies` 都是空数组，OBJ 里的 `FinishLine` 对象是一个固定放在原点的占位片，`.blend` 里它的变换也是单位矩阵。

但**原版 NFS5 关卡数据里有精确的起终点线**，在 `<NFS5>/GameData/Track/` 下，是纯文本的场景文件：

```
alps_fstart.scn
TRIGGER_ELEMENT 5
-143.124573 0.340156 235.736008                                  ← 起点线位置（Y-up）
-0.403315 0.000924 -0.915061  0.000372 1.000000 0.000845  -0.902250 0.000000 0.431214   ← 朝向基向量
2 1 1.000000 19.033834 0.250000 0.000000 200.000000 ...           ← flags：2 = 起点线，1 = 终点线
-151.711212 0.340156 239.839828  -134.537933 0.340156 231.632187   ← 线的两个端点
```

`tools/extract_routes.mjs` 解析这些文件并转成游戏坐标：

- **起点线位置**：直接取触发器位置，再吸附到最近的路面三角（误差在一米以下，全部赛道都精确落在路面上）。
- **行车方向**：触发器基向量只给出「线」的轴向，不带正负号 —— 正赛起点和反赛起点用的是同一套矩阵，所以方向必须从**路线**推出来：脚本把路面离散成网格，在网格上从起点 BFS 到终点，取第一步作为方向扇区，再沿路面步进精修成精确切线。
- **终点线**：同文件里 `flags == 1` 的触发器，写在 `car_specs.gd` 的 `finish` 字段（当前玩法还没用上圈速，留着以后做检查点）。

脚本还会输出 `generated/routes.json`（起点、终点、方向、数据来源、路面距离），便于核对：

```bash
node tools/extract_routes.mjs --json
```

数据来源情况：

| 赛道 | 起终点数据 |
| --- | --- |
| 除 monaco 外的全部赛道 | **精确**：`_fstart.scn` 里的起点线 + 终点线 |
| skidpad | **精确**：`_st1.scn` 里带 `Start` / `End` 标注的触发器 + 路标序列 |
| monaco 系列 | **推断**：NFS5 没给这几张图发场景文件，用官方相机路径（`_cameras.scn`，沿着赛道走）落在路面上的第一个机位作为起点，方向取该处的路面切线 |

## 车辆数据来源

前四辆（GT1 / 356 1.5 / 914/4 / 911 Carrera）的**车型与性能参数来自原版 NFS5 数据**，不是凭空编的：

- **车名 / 车型**：`FEData/Data/nfs5.car`（纯文本车辆表），例如 914 对应 `'74 914/4 1.8`、996 对应 `'98 911 Carrera 3.4L'`。
- **物理参数**：`GameData/Simulation/CarData/*.sim`，每个文件头部是车型名，后面是浮点结构：质量、挡数、齿比、终传、扭矩曲线、最高转速等。`car_specs.gd` 里的对应字段直接取自这里（质量按 1 lb = 0.45359 kg 换算）。
- 一个 `.crp` 会被多个车型变体共用（914/4 有三档排量，996 有硬顶与敞篷四档），共用同一套底盘数据，所以按变体取对应的 `.sim` 即可。
- 第五辆 **M5** 来自 NFS6 导出包。导出包里只有模型，没有 NFS5 那样的 `.sim` 车辆数据，所以 M5 的性能参数按实车资料填写：2000 款宝马 M5 (E39)，4.9 L V8 自然吸气，整备质量与四驱/后驱、后轮驱动、6 挡手动等按公开资料。

仍然是我们自己估算的部分：**悬挂行程 / 阻尼 / 防倾杆 / 前后配重 / 重心高度 / 轮胎宽度与刚度 / 碰撞盒** —— 原版 `.sim` 里对应的是另一套模型（角度、扭矩曲线采样），不能直接搬过来，按车型特征换算；碰撞盒尺寸由导出模型的包围盒反推。相机机位是全局的（`camera_rig.gd` 的 `VIEWS`），逐车不再单独调。

车辆清单与各自的参数在 `scripts/game/car_specs.gd` 的 `CARS` 里，可直接调整。

## NFS5 与 NFS6 车辆模型导出格式区别

两代导出包都是 `geometry.obj` + `geometry_extra.json` + `material.mtl`，但对象命名、LOD 组织、材质和坐标约定完全不同，`tools/build_assets.mjs` 里是两条解析分支：

| 对比项 | NFS5 导出 | NFS6 导出 |
| --- | --- | --- |
| `geometry_extra.json` 顶层 | `nfs5Car`（`articles` 零件表：零件号、可用 LOD 列表、动画帧） | `curves` / `dummies` / `objects`：`dummies` 是挂点（四轮、`PLAYER`、`hood`、`door_left`、各 `LIGHT_*`、`EXHAUST_*` 等）；`objects` 是对象名 → `{eaglBlend, eaglShader, eaglVertexAlpha?}` |
| OBJ 对象命名 | `Body_a17_LOD1_ai0_page_0`：`零件名_a零件号_LOD档_ai动画帧_贴图页` | `hp_0_ALPHA_OPAQUE_RUBBER_WRLShape`、`mp_26_MIDLOD_BODYShape`、`lp_11_ALPHA_OPAQUE_RUBBER_LOD_WFLShape`：`hp_/mp_/lp_` 前缀 + 编号 + `GEOM_` 或 `ALPHA_(类型)_` + 零件名 |
| LOD 组织 | 同一零件的不同 LOD 各有对象，`articles.lods` 列出可用档位，构建取 LOD1 | 高 / 中 / 低模是**整车三套**：`hp_` 高模零件、`mp_26` 中模整壳、`lp_20` 低模整壳；构建只取 `hp_`，否则与整壳重叠闪烁 |
| 多帧零件 / 附加件 | 用 `aiN` 后缀区分动画帧（如天线 2 帧、雨刮多帧），全部取会叠出多根天线 / 扇形雨刮，构建只取 `ai0` | 没有 `aiN` 帧；有可选附加件 `ADDON_1/2/3`，M5 的 `ADDON_2/3` 是悬在车顶上方的附加架，构建用 `exclude` 排除 |
| 材质 / 贴图 | 每零件一套材质页 `page_x.png`（部分带 `_alpha`），`material.mtl` 有多个 `newmtl`，`alpha_mode` 写在 mtl | 全车只有 3 个材质：`skin`（全车共用一张图集）、`wl00`（高模轮毂 / 刹车）、`wlod`（低模轮子）；`material.mtl` 只有 3 条 |
| 混合模式 | 由材质页 / 贴图 alpha 决定；同一材质页按 alpha 拆成「不透明」与「cutout」两个 surface | 写在 `geometry_extra.objects` 的 `eaglBlend`：`opaque` / `trans`（风挡、车窗）/ `add`（灯罩）；构建按对象拆成三个表面，header 记 `blend` 与 `blend_alpha` |
| 坐标与原点 | Z 向上、-Y 为车头；车体已摆在落地位置 | Z 向上、+Y 为车头（左 = -X）；整车悬在原点下方，构建时旋转并整体抬高 |
| 轮子 | `WheelFront` / `WheelRear` 零件对象（左右轮是同一零件的不同零件号），按包围盒中心自动分 FL/FR/RL/RR | 每个轮子单独对象：高模 `hp_*_WFL/WFR/WRL/WRR`（材质 `wl00`），低模 `lp_*_LOD_W*`（材质 `wlod`）；构建只取高模，按后缀分四角；刹车盘也是独立对象（不随轮转），留在车身里 |
| 其它文件 | `body.blend` + 导出附带的贴图页 | 额外有 `skins.json`（多套车漆，带 specular 参数）、`lighting.json`（环境光照 / 反射贴图配置）、`textures/skins/*`、`textures/glows/*`、`textures/environment/*` |

### Blender 源文件放在 `assets/blender_source/`

导出包里的 `body.blend` 是原始 Blender 工程，**游戏与资产流水线都不用它**（几何走 `geometry.obj`，走的是自研的 `tools/build_assets.mjs` 打包，见下文）。它们被单独挪到 `assets/blender_source/` 并放了一个 `.gdignore`，让 Godot 完全跳过这个目录。

原因不是洁癖，是个会咬人的坑：Godot 见到 `.blend` 就会调用 Blender 导入器，而**没有 Blender 的环境（CI、新机器、容器）里这一步会失败，并且连带把整个资源导入队列中断** —— 结果是所有贴图一张都没导入，命令却照样返回 0，只能等到门禁报「贴图加载失败」才看得出问题。挪走之后，本项目在任何环境下都不需要装 Blender。

## 轮拱余量实测

`tools/measure_arch_gaps.mjs` 用**轮胎圆柱**（不是球）与车身三角形做实体求交，逐轮量出「胎顶还能抬多高才顶到外覆车身」，结果写进 `generated/arch_gaps.json`。轮拱内衬（`WheelWell` / `Bottom` / `BRAKE_*`）与被 alpha 裁剪掉的覆盖件不计入。

`scripts/game/session.gd` 读这份数据交给每个轮子，作为胎壁压缩的上限。重建车资产后需要重跑：

```bash
node tools/measure_arch_gaps.mjs
```

## 小地图路网提取

`tools/extract_minimap.mjs` 从地图几何里抽出**路网中轴**，写进 `generated/minimap/<trackId>.json`，供游戏里的小地图画路用。重建地图资产后需要重跑：

```bash
node tools/extract_minimap.mjs          # 全部赛道
node tools/extract_minimap.mjs alps     # 只跑一条
node tools/extract_minimap.mjs --preview alps   # 顺带写一张俯视对照图到 build/
```

四步：

1. **栅格化**：把路面（材质名以 `rd` 开头、且接近水平）的三角形扫描线填进 2 m 一格的二值网格；小于 10 格的碎块丢掉。
2. **细化**：Zhang-Suen 细化把路面削成一格宽的骨架 —— 骨架就是路面的中轴，也就是路的中线。
3. **追踪**：骨架是图：度数不是 2 的像素是节点（死路与岔口），其余是链路。链路首尾相接处会被合并成整条路（`mergeChains`），否则斜着走的台阶会把路网切成几千段。
4. **量宽**：每个点垂直于路的方向扫一遍栅格，量出路面的半宽。

产物每条赛道一个 json：`{ "track": id, "chains": [ { "pts": [[x, z, 半宽], ...] } ] }`。运行时 `scripts/ui/minimap.gd` 把这些点投影到小地图上，按半宽画成一条浅色路面（底下垫一圈深色路肩）。

> 坑：合并链路时，岔口处要把节点**重复一次**再接下一段。直接拼接会在岔口拉出一条斜线穿过去；节点重复则只是多一个重合点，渲染时会被跳过。
