# 资源与资产流水线

## 资源来源清单

| 来源 | 内容 | 位置 | 备注 |
| --- | --- | --- | --- |
| **NFS5 导出包** | 赛道的 OBJ、贴图、场景元数据 | `assets/NFS5_export/`（入库） | 9 条赛道全部在内 |
| **reNFS-assets 车模** | 五辆程序化 PBR 车辆的 GLB（保留完整零件树） | `assets/vehicles/`（入库） | 911 GT1 / 996 Turbo / F40 / Model Y / 桑塔纳 2003（车模唯一来源）；源工程在上一级仓库 `../reNFS-assets`，详见 `assets/vehicles/README.md` |
| **原版 NFS5 游戏数据** | 赛道起终点场景文件 | 仓库外（玩家本地的游戏安装目录） | 只用来**取数**，不随仓库分发；取数脚本见下文 |
| **第三方库** | 车辆物理 GEVP（MIT） | `addons/gevp/`（入库） | 含多处 reNFS 补丁，见[车辆物理与配色](vehicle-physics.md) |
| **字体** | UI 字体（英文 / 简体中文 / 日文） | `assets/fonts/`（入库） | 开源 **SIL OFL 1.1**：Anton（拉丁展示）+ Noto Sans SC / JP 可变字重（`wght` 轴）；许可全文随文件（`*-OFL.txt`） |

导出包里**不含**原版游戏的可执行文件与原始美术资源，只有本项目自行导出的中间数据（OBJ / 贴图 / 元数据）。素材版权归原权利方所有，请勿再分发。

### 原版游戏数据怎么用

赛道起终点来自玩家本地的 NFS5 安装目录，脚本直接读绝对路径，不入库：

| 数据 | 用途 | 出处 |
| --- | --- | --- |
| 赛道起终点 | 决定每条赛道的出生点与行车方向 | `<NFS5>/GameData/Track/*_fstart.scn` 等场景文件 |

机器上没有这些文件时，游戏照常能跑 —— 只是赛道起终点会退回到几何推断。

## 离线资产流水线

### 地图

原始地图资源不直接交给 Godot 的 OBJ 导入器（surface 数量会被截断、坐标与绕序不适合），而是离线打包成自定义二进制：

```bash
node tools/build_assets.mjs    # 或 make assets
```

产物在 `generated/`（入库，**不要手改**）：

```
generated/
├─ <trackId>.map.bin   每条赛道一个：地图网格 + 碰撞三角
├─ routes.json         extract_routes.mjs 产出的起终点与方向数据
├─ arch_gaps.json      measure_arch_gaps.mjs 实测的各车轮拱余量
├─ minimap/            extract_minimap.mjs 提取的小地图路网（每条赛道一个 json）
├─ tracks/             build_track.mjs 提取的赛道数据（每条赛道一个 json）
└─ ui/                 菜单缩略图（render_art.gd 生成）
```

#### 二进制格式

magic `"RENFSBIN"` + u32 header 长度 + u32 payload 偏移 + JSON header + 对齐后的二进制块。
位置 / 法线 / UV / 索引分块存放，运行时直接 `PackedByteArray.to_vector3_array()`，不需要逐顶点的 GDScript 循环。

#### 坐标与朝向

| 对象 | 变换 |
| --- | --- |
| 地图 | `(x, z, -y)` |
| 车辆（GLB） | glTF 原生 +Y 向上、+Z 车头；`CarModel` 套一层 Y 轴 180° wrapper 成 Godot 车辆的 -Z 车头 |

地图坐标是保绕序的刚体旋转。UV 的 V 翻转 `1 - v`。

法线与绕序：对朝下的路面三角翻转发线并交换发射顺序（`orientUp`），保证正面朝上、背面剔除正常。

#### 地图

- 碰撞**不是**只有路面：`build_assets.mjs` 只跳过 `alpha=blend` 的装饰片，其余表面（路面、护栏、建筑、树木、地形）全部进碰撞块，生成 `ConcavePolygonShape3D`（`backface_collision = true`）。9 条赛道合计 65 万碰撞三角，其中路面只占 31%。
- 静态体加入组 `"Road"`（有赛道数据时另有 `"Grass"` 组装景观）—— GEVP 轮胎按节点第一个 group 查表面参数字典。
- 缺贴图的表面用灰色材质兜底。
- header 额外记录 `road_bounds`（所有路面的包围盒），供缩略图取景与出生点探测使用。
- **单个网格最多 256 个 surface**（Godot 限制），而一张赛道有上百个材质面。`RenfsMesh.build_map()` 会把 surface 拆成多个 `ArrayMesh`，`session.gd` 为每个网格建一个 `MeshInstance3D`。不拆的话，大赛道的面会丢，并刷 `MAX_SURFACES` 报错。

### 赛道数据（赛道数据化）

赛道不再直接用导入模型当路面，而是先被抽成**数据**（`generated/tracks/<id>.json`），运行时再按数据把路面重建出来。导入模型退成景观层。

```bash
make assets    # 先有 generated/*.map.bin
make tracks    # 等价于 node tools/build_track.mjs（--all 跑全部 9 条）
```

产物 `generated/tracks/<id>.json`：

| 字段 | 内容 |
| --- | --- |
| `length` / `closed` | 路线长度（米）、终点是否回到起点 |
| `samples` | 中心线采样：每点 8 个头字段（`s, x, y, z, tx, tz, half_width, segment_count`）+ 逐段的横截面 |
| `segments` | 每个横截面分段 8 个数（`mat, dL, dR, yL, yR, uL, uR, vL`）：哪段用什么材质、左右各多宽多高、UV 怎么走 |
| `materials` | 材质表（材质名、贴图路径、`u_scale`） |
| `checkpoints` | 沿路线每 100 m 一个检查点 |
| `start` / `finish` | 起跑线位置与行车方向。`start` 是**投影到路线中线上的**起点（不是原版游戏抄下来的坐标 —— 那个偏在路线旁边 0.02~0.89 m），方向取该点的路线切线；`finish` 是路线的末端样本 |

数字用 flat 数组存（不是对象数组），autobahn 整条 9.8 km 的路线压到 940 KB。

提取流程（`tools/build_track.mjs`）：

1. **路网中轴**：把 `rd*` 路面栅格化再细化（Zhang-Suen），得到路的中轴 —— 与小地图用的是同一套代码，抽到 `tools/lib/roadnet.mjs` 里共用。
2. **路线**：在路网**栅格**上按（格子, 高度）建图跑 Dijkstra（起点线 → 终点线），边只允许高度差在坡度上限内的连接。骨架图（中轴）在立交和发卡弯会丢掉坡道，2D 路由因此会在那里「跳层」（旧路由：autobahn 13 m、alps 52 m、industrial 64 m），重建路面就多出一堵墙。路由代价再加上「到中轴的距离」，路线会自动贴回路中间（`tools/lib/routenet.mjs`）。得到路线后按曲率自适应采样（最大转向 8°，细处 0.5 m）并做位置平滑，否则死弯处会把路面拧成蝴蝶结、碰撞出洞。
3. **横截面**：沿路线逐点向左右扫描路面（步长 0.5 m），记录每个采样点的材质分段、宽度、高度和 UV。**必须从中心往两侧扫**（从边缘扫会在路口锁到另一条低下去的路上），材质分段必须连续（留 0.5 m 的缝，车轮射线会从缝里穿过去）。
4. **高度沿路线逐点跟踪**（alps 高差 0→260 m，固定种子高度会丢掉 4163 个采样）。

运行时：

- `scripts/core/track_data.gd` —— 加载 JSON、解码采样与分段、空间哈希投影（`project()` 返回 `s / s_along / lateral / on_road / half_width`）。
- `scripts/game/track_builder.gd` —— 把相邻采样的横截面缝成条带，产出 ArrayMesh 与碰撞三角。条带边缘比原网格多盖 1.5 m、原路面瓦片压低 0.03 m，避免边缘漏缝与 z-fighting。
- `scripts/game/track_lines.gd` —— 起跑线 / 终点线的格子带（纯视觉，不进碰撞）。
- `scripts/game/session.gd` 的 `_build_map_from_track()` —— 重建路面（组 `"Road"`）+ 导入模型里没被替换的路面（组 `"Road"`）+ 其余景观（组 `"Grass"`）+ 检查点 Area3D。分成三个碰撞体是因为轮胎参数按「碰撞体的第一个 group」查表：地形得是草地，剩下的沥青路面不能是草地。

**起跑线 / 终点线**：路面中间画一条**白线 + 黑白格 + 白线**的带子（格子边长 0.8 m，两排格子，中间一条 1.6 m，外侧各一条 0.3 m 的白线，整条带子 2.2 m）。起跑带压在起跑线上（车就停在格子上），终点带收在路线末端（终点线 = 路线的最后一段）。

**格子带必须画在路面上，不能自己算高度**：路面在两个采样之间是**四边形**，横截面本身也不是一条直线（路肩会抬高 2 m 以上）。自己按横截面插值算高度，格子带会在材质边界和路肩上飘出去十几厘米。做法是**直接复用路面自己的切片**（`TrackBuilder.surface()` —— 和路面同一套材质边界、同一套四角），再沿路线细分；门禁逐个角点核对「落在路面三角上、离路面不到 8 cm」。

**条带怎么缝**：**按横向区间平铺**，不按材质配对。相邻两条横截面的材质分段边界取并集作为切分点，每个切分出来的横向区间在两端各取一点连成四边形 —— 区间在两端是同一段横向范围，所以所有区间正好铺满整条路，路面必然闭合。材质在一个区间里变了，两端就拆成两个三角形（共用对角线），两条材质边界都留在原处。

**为什么不能按材质配对**：路面的材质分段逐采样剧变 —— 路口并进来的支路会让某段材质下一采样就没了。按材质配对时，那一段在新采样里没有对应，只能另起一条，于是起点那条的最后一个四边形消失，**路面中间留一个洞**，车开过去直接掉下去。9 条赛道里这种断带过渡有 86~1817 处（alps 起点后 3 m 就是一个 8.5 m 宽的洞）。按横向区间平铺之后 9 条赛道的洞全部归零 —— `tools/test_track.gd` 的「路面在路线下连续」断言逐点、逐中点精确验证。

**导入模型里哪些路面被替换**：同时满足三个条件才替换 —— 在比赛路线的弧长范围内、在该处路宽之内、**和重建路面在同一层**。最后一条很关键：立交下面还有一条路，上面还有一层桥面，重建只覆盖路线跑的那一条，其余的必须留着，删了就等于在世界里挖洞。
- **路线两端之外的原路面要留着**：重建只覆盖比赛路线，路线之外那段原模型路面是车唯一能开的地方（倒着开出起跑线时全靠它）。剔除规则因此同时看横向偏移**和**纵向弧长范围（`TrackBuilder.scenery_filter()`）。

要点：

- **UV 原样保留**（从源几何插值），不做推导 —— 车道线与铺装花纹才能对位。`u_scale` 实测 0.1667（6 m 一个纹理单位），u 是横向、v 是纵向。
- **路面按材质分段重建，不是固定车道带**：原地图是马赛克式铺装（castle 的院子由几十块不同四边形铺成），材质序列逐采样剧变，固定带会把路面均质化。
- **重建路面与原模型路面的高度差 ≤ 5 mm**（`tools/test_track.gd` 门禁逐点比对）。
- 起点与终点**由路线定义**：赛道数据 `generated/tracks/<id>.json` 的 `start`（投影到路线中线上的起点 + 路线切线方向）和 `finish`（路线末端）是唯一来源，车的出生点、地图选择界面的红色起点箭头都读它。`car_specs.gd` 里 `game_spawn` / `game_yaw` 只是「这条赛道没有赛道数据时」的兜底（原版 NFS5 数据，`generated/routes.json`），`finish` 字段已删。

迁移范围：**9 条赛道全部迁到赛道数据**（`build_track.mjs` 里的 `MIGRATED`），`generated/tracks/*.json` 是路面与路线的唯一来源，导入模型退成景观层。

### 自研赛道（YAML 描述 → 赛道数据）

上面这条管线是**从模型反推数据**：数据是派生物，资产一动就得重跑提取。自研赛道把方向反过来 —— **数据是事实来源**：`source/tracks/<id>.yaml` 是手写的，编译出来的 `generated/tracks/<id>.json` 只是它的产物。

```bash
make tracks-yaml      # source/tracks/*.yaml → generated/tracks/*.json + generated/minimap/*.json
make test-track-yaml # 编译侧一致性门禁
```

- **描述格式**：`id` / `spacing` / `checkpoint_spacing` / `start_s` / `materials` /
  `cross_section` / `routes[].control_points[]` / `terrain` / `structures`。完整字段见
  `tools/compile_tracks.mjs` 的注释和 `docs/track-generator.md` §3（YAML 参考）。
- **YAML 读取器**：`tools/lib/yaml.mjs` —— 仓库不引第三方依赖，Node 也不自带 YAML，
  所以自己写了一个子集读取器（嵌套映射 / 流式集合 / 标量 / 注释；锚点、别名、
  块标量不支持，遇到了报错而不是默默丢掉）。
- **样条**：`tools/lib/spline.mjs` —— 向心 Catmull-Rom（alpha = 0.5，均匀参数化在
  急弯上会冲出控制点）+ 弧长表 + 等弧长烘焙（牛顿迭代对到真实弧长）。
- **编译出的数据格式和反推出来的完全一样**，所以 `track_data.gd` / `track_builder.gd`
  一行没改，两条来源的赛道在运行时走的是同一条路。
- **没有导入模型的赛道**：`CarSpecs.TRACKS[<id>]` 里没有 `map_bin` 的赛道，
  `session.gd` 的 `_has_imported_model()` 为假 → 只建路面与**自研地形 / 护栏**，
  不建导入景观。缩略图由 `tools/render_art.gd` 从赛道数据画（底下垫一块地面板占位）。
- **第一条自研赛道**：`straight_test`（`source/tracks/straight_test.yaml`）——
  400 m 直道爬坡 10 m，路面宽度从 9 m 收到 7 m，沥青 + 碎石路肩，起跑线在 20 m 处；
  **M1 加了走廊带地形**（前 150 m 是山脊：两边掉下去；后 250 m 是山谷：两边升上来）
  和 **150 m 的双侧护栏**。
- **地形是扫出来的，不是模型**：`scripts/game/track_terrain.gd` 沿路线扫出一条带，
  左右各一套「坡折点」剖面（离路缘多远、相对路面多高、什么材质）。两个坡折点之间
  就是一块地形面 —— `out` 差得多、`dz` 差得多的时候那块就是悬崖。左右独立 →
  「一边悬崖一边山体」天然成立。坡折点数**按侧**一致（交界处逐坡折点混合）；左右
  可以不同 —— 测试道左边 4 个、右边 3 个（前 150 m 左边是悬崖、右边是掉落的山脊；
  后 250 m 左边是山坡、右边是山谷）。
- **护栏也是扫出来的**：`scripts/game/track_structures.gd` 把 W 型横梁断面沿路缘
  拖出来 + 每 4 m 一根立柱。路怎么弯护栏就怎么弯，不需要美术逐段画。
- **地形与结构进 `Grass` 组**（不是 `Road`）：轮胎离地打滑按组查表面参数。
- **植被是散布出来的**（M2）：`scripts/game/track_scatter.gd` 按生物群系的密度
  （每公顷株数）在走廊带里种树 / 灌木 / 石头 / 草；避开路面（按 margin）和陡坡
  （按种类给 max_slope），种子来自赛道 id，所以同一条赛道每次长出来的一样。
  画的时候一个模型一个 MultiMesh；可撞的（树、石）另给一个静态体，每棵一个圆柱。
- **材质用上了自研贴图**（M2）：`materials` 里可以写 `normal` 和 `orm` 两张贴图，
  运行时建 `StandardMaterial3D` 时按 Godot 的通道约定接上（AO 读 R / 粗糙度读 G /
  金属度读 B）。没写的照旧只贴一张 albedo。

### 赛道素材（`assets/scenery`）

自研赛道的素材：**21 套 CC0 PBR 贴图 + 100 个低模模型**。逐文件的来源、许可证、
SHA-256 和缩放系数记在 [`assets/scenery/MANIFEST.json`](../assets/scenery/MANIFEST.json)，
说明在 [`assets/scenery/README.md`](../assets/scenery/README.md)。

```bash
make scenery         # 拉素材（Poly Haven 贴图 + Kenney 素材包）+ 挑模型入库，幂等
make scenery-models  # 只从已下载的包里重新挑模型（不动网络）
```

- **贴图**：Poly Haven（CC0），每套 1024² 三张 —— `albedo` / `normal`（OpenGL 约定）/
  `orm`（ARM 打包：AO / 粗糙度 / 金属度）。落在 `assets/scenery/textures/<名字>/`，
  名字就是赛道描述里的材质名。
- **模型**：Kenney 的五个包（CC0）—— Nature Kit（树 / 灌木 / 草 / 石头 / 枯木 / 花）、
  City Kit Roads（隔离墩 / 护栏段 / 围挡 / 路锥 / 路灯 / 路牌 / 桥墩 / 电杆 / 交通灯）、
  City Kit Commercial / Suburban / Industrial（商业楼 14 + 高层 5 / 郊区房 21 / 工业建筑 20）。
  落在 `assets/scenery/models/<组>/`，组是 `vegetation` / `structures` / `buildings` /
  `houses` / `industrial`。
- **尺度不是米制的**：Kenney 的包每个都自带缩放，`MANIFEST.json` 的 `scale` 是换算成
  米的系数（City Kit 10、Nature Kit 的树 8 / 灌木 3 / 草 2.5 / 石 4 / 枯木 3）。散布时
  乘上去，所以改模型不用改代码。
- **还缺什么**（没有 CC0 现成源，打算自研）：隧道洞门 / 洞内灯槽、桥箱梁 / 桥台 / 栏杆、
  里程碑 / 里程桩 / 排水沟盖板、水面、枯树（现在用老树桩 + 倒木顶替）。清单在
  `assets/scenery/README.md` 的「还缺什么」。
- **看得见的局限**：Kenney 的树是它自己的青绿色调（低模玩具风），写实配色要等 M5
  自研贴图那一步整体调。

### 车辆

五辆车都来自上一级仓库 `../reNFS-assets` 的程序化 PBR 模型，以 GLB 形式入库（`assets/vehicles/<资产>/exports/*.glb`）。**车模唯一来源是 `reNFS-assets`** —— 以后新增或替换车模也从那里导出，不在本仓库直接建模：

- 模型保留了**完整零件树**（224~301 个带语义名字的 MeshInstance3D）：车身、玻璃、饰条、空气动力件、灯组、后视镜、轮组×4（每个 `Wheel_xx_Root` 下 14 个零件）、内饰、底盘、排气、尾翼、前唇、扩散器。灯组已接入灯光系统（`scripts/game/car_lights.gd`，按节点名通配映射成前照灯 / 日行灯 / 刹车示宽 / 倒车 / 转向双闪通道），卡钳、车门等细节后续按节点名取用即可。
- 材质是标准 glTF PBR：车漆材质名以 `Paint_` 开头（GT1 `Paint_SpeedYellow`、996 Turbo `Paint_LapisBlue_Metallic`、F40 `Paint_RossoCorsa`、Model Y `Paint_MidnightSilver_Metallic`、桑塔纳 2003 `Paint_MagicBlack_Metallic`），玻璃 / 灯罩带透明度，其余是橡胶、金属、碳纤维等。
- 源 `.blend` 不进本仓库（Godot 见到 `.blend` 会调用 Blender 导入器，在没有 Blender 的环境里会中断整条资源导入队列）。导出脚本 `tools/export_vehicles.py` 在 Blender 里删影棚、曲线转 Mesh、应用旋转缩放、Smart UV、压平程序化材质连线，再导出 GLB：

```bash
make vehicles    # 等价于 Blender -b --python tools/export_vehicles.py
# 源仓库不在 ../reNFS-assets 时：RENFS_ASSETS_DIR=/path/to/reNFS-assets make vehicles
```

导出后跑一次 `godot --headless --path . --import` 重新导入 GLB。详细的零件约定、轮组命名和加载规则见 `assets/vehicles/README.md` 与 `scripts/core/car_model.gd`。

#### 运行时加载（`scripts/core/car_model.gd`）

- **朝向**：glTF 是 +Z 车头、+Y 向上；`CarModel.build()` 给 GLB 根节点套一层 `rotation.y = PI` 的 `BodyModel` wrapper，让车头朝 Godot 车辆前进方向（-Z），零件名与层级不变。
- **轮组**：4 个 `Wheel_xx_Root` 子树从车身拆出来，套一层居中节点挂到 GEVP 的 `WheelNode` 下，随物理轮滚动 / 转向；轮心位置和轮胎半径 / 宽度从 `Wheel_xx_Tire` 网格包围盒算出。
- **卡钳**：`Wheel_xx_BrakeCaliper` 留在车身（`BodyModel` 下），不随轮子旋转。
- **轮组左右**：资产里的 `Wheel_FL_Root` 等标签是给建模人看的，跟 Godot 车辆坐标（车头 -Z 时司机左侧是 -X）未必对得上 —— reNFS-assets 2026-12-18 之前五车是右舵，FL 标签落在司机右侧；之后统一成 L=车左才对上。所以 `CarModel` 一律按变换后的实际 x 坐标重新标记 L/R，与 GEVP 的 `front_left_wheel / front_right_wheel` 对齐，资产改左右约定也不用改代码。
- **驾驶侧**：车内视角的驾驶位**从方向盘位置反推**（`scripts/game/car_interior.gd`）—— 车模里座椅叫 `Interior_Seat_L_*` / `Seat_R_*`，但 L / R 只是标签，资产把五车从右舵改成左舵时方向盘连同座椅搬了家、名字没变。写死 `Seat_L` 的话哪天资产再改一次方向盘方向，眼点就会坐到副驾去，而游戏里看得很正常。
- **车内眼点**：驾驶位眼点 = **座椅推算基准 + 逐车微调**。基准由 `scripts/game/car_interior.gd` 按座椅靠背算（横向跟着方向盘那一侧走，资产换手不用改），微调量在 `CarSpecs.CARS[car].cockpit_eye` 里逐车给（只调前后 / 上下）。微调是**手调的**：资产侧给的机位是**参考渲染**用的取景，照着摆并不合驾驶用途。资产仓库 2026-12-22 重做五车驾驶位（靠背按肩线、GT1 / F40 抬高温室）后基准整体上移，五个车的微调量都重调过一轮。改完用 `tools/preview_cockpit.gd` 出图目视。
- **车漆**：`Paint_` 前缀材质每个实例复制一份，换色只改副本的 `albedo_color`；glTF 导入不带清漆层，复制时补上 `clearcoat_enabled / clearcoat 1.0 / clearcoat_roughness 0.02`。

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
- **终点线**：同文件里 `flags == 1` 的触发器。运行时不用它 —— 终点就是**路线的末端**（赛道数据 `generated/tracks/<id>.json` 的 `finish`），当前玩法还没用上圈速，留着以后做检查点。

脚本还会输出 `generated/routes.json`（起点、终点、方向、数据来源、路面距离），便于核对：

```bash
node tools/extract_routes.mjs --json
```

数据来源情况：

| 赛道 | 起终点数据 |
| --- | --- |
| 全部 9 条赛道 | **精确**：`_fstart.scn` 里的起点线 + 终点线 |

## 车辆数据来源

五辆车的性能参数在 `scripts/game/car_specs.gd` 的 `CARS` 里，可直接调整：

- **911 GT1（游戏 id `gt1`）**：性能参数沿用 `.sim` 调校数据（`'98 911 GT1`，质量按 1 lb = 0.45359 kg 换算）；`make bench` 实测 0-100 **3.31 s**、极速 **328.2 km/h**。
- **996 Turbo（游戏 id `996`）**：996 世代双涡轮宽体，性能参数按实车资料填写（3.6 L 双涡轮水平对置六缸、整备质量 1540 kg、560 N·m、7200 rpm、四驱），再用 `make bench` 校准到实车水平：0-100 **3.94 s**（实车约 4.2 s）、极速 **303.8 km/h**（实车约 305 km/h）。
- **F40（游戏 id `f40`）**：1987 中置 V8 双涡轮后驱（3.0 L 双涡轮 V8、1369 kg、577 N·m → 实测 `max_torque` 540、7700 rpm、6 速手动），`make bench` 校准到 0-100 **3.68 s**（实车约 4.1 s）、极速 **322.3 km/h**（实车约 324 km/h）。
- **Model Y（游戏 id `model_y`）**：2020 长续航双电机纯电四驱（2000 kg、单速 `gears = [1.0]`、终传 10.78、640 N·m、16000 rpm），极速由红限转速卡死而非风阻平衡；`make bench` 校准到 0-100 **5.07 s**（实车约 5.1 s）、极速 **217.0 km/h**（实车 217 km/h）。GEVP 变速箱对单速车倒挡的数组越界已打补丁（`vehicle.gd`）。
- **桑塔纳 2003（游戏 id `santana`）**：2003 普桑 1.8L 前驱（1040 kg、152 N·m、6200 rpm、5 速手动、前驱 `front_split = 1.0`），`make bench` 校准到 0-100 **12.60 s**（实车约 12.5 s）、极速 **168.9 km/h**（实车约 170 km/h）。

仍然是我们自己估算的部分：**悬挂行程 / 阻尼 / 防倾杆 / 前后配重 / 重心高度 / 轮胎宽度与摩擦系数 / 碰撞盒**，按车型特征与模型包围盒估算；`ride_height` 按悬挂门禁实测的车壳余量取值（GT1 0.07 m、996 Turbo 0.04 m、F40 0.035 m、Model Y 与桑塔纳 0 —— 后两辆底盘够高，归零仍过门禁，不需要抬）。相机机位是全局的（`camera_rig.gd` 的 `VIEWS`），逐车不再单独调。

## Blender 源文件放在 `assets/blender_source/`

NFS5 导出包里的 `body.blend`（仅剩地图的源工程）是原始 Blender 工程，**游戏与资产流水线都不用它**（地图几何走 `geometry.obj`，由 `tools/build_assets.mjs` 打包）。它们被单独挪到 `assets/blender_source/` 并放了一个 `.gdignore`，让 Godot 完全跳过这个目录。车模的 `.blend` 源文件只留在上一级仓库 `../reNFS-assets`，不在本仓库。

原因不是洁癖，是个会咬人的坑：Godot 见到 `.blend` 就会调用 Blender 导入器，而**没有 Blender 的环境（CI、新机器、容器）里这一步会失败，并且连带把整个资源导入队列中断** —— 结果是所有贴图一张都没导入，命令却照样返回 0，只能等到门禁报「贴图加载失败」才看得出问题。挪走之后，本项目在任何环境下都不需要装 Blender。

## 轮拱余量实测

`tools/measure_arch_gaps.mjs` 直接解析五辆车的 GLB：从 `Wheel_xx_Root` 取轮心和 `Wheel_xx_Tire` 的半径 / 胎宽，用**轮胎圆柱**（不是球）与车身外覆件（`Body_Shell` + `Canopy_RoofAndPillars`，按有向体积判断翻转面）的三角形做求交，逐轴量出「胎顶还能抬多高才顶到翼子板」，结果写进 `generated/arch_gaps.json`：

| 车 | 前轮余量 | 后轮余量 |
| --- | --- | --- |
| 911 GT1 | 50.0 mm | 55.0 mm |
| 996 Turbo | 30.0 mm | 32.5 mm |
| F40 | 27.5 mm | 32.5 mm |
| Model Y | 75.0 mm | 75.0 mm |
| 桑塔纳 2003 | 55.0 mm | 55.0 mm |

`scripts/game/session.gd` 读这份数据交给每个轮子，作为胎壁压缩的上限。重新导出或改动车模后需要重跑：

```bash
node tools/measure_arch_gaps.mjs    # 或 make gaps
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

栅格化 / 细化 / 追踪 / 量宽这四步现在住在 `tools/lib/roadnet.mjs` 里，小地图提取与赛道数据提取共用同一套实现（重构后小地图产物逐字节不变）。

> 坑：合并链路时，岔口处要把节点**重复一次**再接下一段。直接拼接会在岔口拉出一条斜线穿过去；节点重复则只是多一个重合点，渲染时会被跳过。
