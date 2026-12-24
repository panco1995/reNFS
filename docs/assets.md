# 资源与资产流水线

## 资源来源清单

| 来源 | 内容 | 位置 | 备注 |
| --- | --- | --- | --- |
| **模型地图** | Blender 建好的整张地图（几何 + 纯色材质 + 顶点色 + `COL_*` 碰撞）+ 路线数据 + 缩略图 | `assets/maps/<id>/`（入库） | **当前正式地图**（`atoll_race` 环礁赛道）；约定见 [`assets/maps/README.md`](../assets/maps/README.md) |
| **模型地图源** | 模型地图的 Blender 工作区（脚本 / `.blend` / 参考路线 / 预览渲染） | `source/maps/<id>/`（入库，`.gdignore`） | 只在 Blender 里用，Godot 不扫；`make maps` 重新构建 |
| **自研赛道描述** | 老的自研赛道手写描述（YAML） | `source/tracks/`（入库） | 已下线（选图页不再列出），数据与编辑器管线保留；见[赛道编辑指南](track-generator.md) |
| **自研赛道素材** | CC0 PBR 贴图 + 低模模型；植被里的棕榈 / 草是 BlendKit 素材（用户提供） | `assets/scenery/`（入库） | 逐文件的来源、许可证与缩放系数见 `assets/scenery/MANIFEST.json` |
| **reNFS-assets 车模** | 五辆程序化 PBR 车辆的 GLB（保留完整零件树） | `assets/vehicles/`（入库） | 911 GT1 / 996 Turbo / F40 / Model Y / 桑塔纳 2003（车模唯一来源）；源工程在上一级仓库 `../reNFS-assets`，详见 `assets/vehicles/README.md` |
| **第三方库** | 车辆物理 GEVP（MIT） | `addons/gevp/`（入库） | 含多处 reNFS 补丁，见[车辆物理与配色](vehicle-physics.md) |
| **字体** | UI 字体（英文 / 简体中文 / 日文） | `assets/fonts/`（入库） | 开源 **SIL OFL 1.1**：Anton（拉丁展示）+ Noto Sans SC / JP 可变字重（`wght` 轴）；许可全文随文件（`*-OFL.txt`） |
| **音效 / 音乐 / 界面图** | 界面与环境音效、4 首循环 BGM、菜单底图 | `assets/sounds/`、`assets/music/`、`assets/image/`（入库） | 音效包自带 `LICENSE.txt` |

## 模型地图（`assets/maps/`）—— 现在的地图方式

**一张地图一个目录**：`assets/maps/<id>/<id>.glb`（整张地图，Godot 导入）+ `<id>.route.json`
（起跑点 / 检查点 / 中心线，Godot 轴向）+ `<id>_thumb.png`（选图页缩略图）。
游戏不再程序化生成路面地形：`scripts/core/map_asset.gd`（`MapAsset`）读地图目录，
`RaceSession._build_map_from_model()` 把模型里的 `COL_*` 网格变成碰撞体（`COL_Road` 进
`Road` 组、其余进 `Grass` 组），检查点门按 `route.json` 摆。

```bash
make maps        # source/maps/atoll_race → assets/maps/atoll_race/{atoll_race.glb, atoll_race.route.json}
make map-check   # Blender 侧验收 34 项（轴向换算 / 碰撞网格 / 面数预算 / 场景内容）
make test-map    # Godot 侧门禁：模型加载 / COL_* 碰撞 / 出生点 / 检查点 / 小地图（无头）
```

细节（目录约定、`COL_*` 命名、轴向、加新地图的步骤）写在 [`assets/maps/README.md`](../assets/maps/README.md)。

## 离线资产流水线（老的自研赛道，已下线）

老管线的整条管线是**描述 → 编译 → 运行时重建**：`source/tracks/<id>.yaml` 是事实来源，
`generated/tracks/<id>.json` 只是它的编译产物。两条老赛道（`straight_test` / `alpine_pass`）
已从选图页下线（`CarSpecs.TRACK_ORDER` 只剩模型地图），但数据、程序和地图编辑器都还在 ——
`CarSpecs.TRACKS` 里仍能按 id 显式开，`make test-track` / `test-track-yaml` / `test-editor`
这些门禁守的就是它。
字段、素材目录和编辑方法都在[赛道编辑指南](track-generator.md)里，这里只列产物与命令。

```bash
make tracks-yaml      # source/tracks/*.yaml → generated/tracks/*.json + generated/minimap/*.json
make test-track-yaml  # 编译侧一致性门禁
```

产物在 `generated/`（入库，**不要手改**）：

```
generated/
├─ tracks/            编译出的赛道数据（每条赛道一个 json）
├─ minimap/           小地图路网（编译时顺带产出，每条赛道一个 json）
├─ arch_gaps.json      measure_arch_gaps.mjs 实测的各车轮拱余量
└─ ui/                 菜单缩略图（render_art.gd 生成）
```

赛道数据（`generated/tracks/<id>.json`）的主要字段：

| 字段 | 内容 |
| --- | --- |
| `length` / `closed` | 路线长度（米）、终点是否回到起点 |
| `samples` | 中心线采样：每点 8 个头字段（`s, x, y, z, tx, tz, half_width, segment_count`）+ 逐段的横截面 |
| `segments` | 每个横截面分段 8 个数（`mat, dL, dR, yL, yR, uL, uR, vL`）：哪段用什么材质、左右各多宽多高、UV 怎么走 |
| `materials` | 材质表（材质名、贴图路径、`u_scale`） |
| `checkpoints` | 沿路线每 `checkpoint_spacing` 米一个检查点 |
| `start` / `finish` | 起跑线位置与行车方向（起点由 `start_s` 决定，方向取该点的路线切线） |
| `terrain` / `structures` / `biomes` / `features` / `branches` / `props` / `settlements` | 地形、护栏、植被、桥隧、支路、路边道具、聚落 |

运行时：

- `scripts/core/track_data.gd` —— 加载 JSON、解码采样与分段、空间哈希投影（`project()` 返回 `s / s_along / lateral / on_road / half_width`）。
- `scripts/game/track_builder.gd` —— 把相邻采样的横截面缝成条带，产出 ArrayMesh 与碰撞三角，并按 `CHUNK_SAMPLES` 切块（M6 分块剔除）。
- `scripts/game/track_terrain.gd` / `track_structures.gd` / `track_scatter.gd` / `track_features.gd` / `track_branches.gd` / `track_highways.gd` / `track_props.gd` / `track_settlements.gd` —— 地形、护栏、植被、桥隧、支路、道具、聚落。
- `scripts/game/track_lines.gd` —— 起跑线 / 终点线的格子带（纯视觉，不进碰撞）。
- `scripts/game/session.gd` 的 `_build_map_from_track()` —— 把以上各层装进场景，路面进 `"Road"` 组、其余（地形 / 护栏 / 景观）进 `"Grass"` 组，另建检查点 Area3D。分组成两个碰撞体是因为轮胎参数按「碰撞体的第一个 group」查表：地形得是草地，沥青路面不能是草地。

**起跑线 / 终点线**：路面中间画一条**白线 + 黑白格 + 白线**的带子（格子边长 0.8 m，两排格子，中间一条 1.6 m，外侧各一条 0.3 m 的白线，整条带子 2.2 m）。起跑带压在起跑线上（车就停在格子上），终点带收在路线末端（终点线 = 路线的最后一段）。

**格子带必须画在路面上，不能自己算高度**：路面在两个采样之间是**四边形**，横截面本身也不是一条直线（路肩会抬高 2 m 以上）。自己按横截面插值算高度，格子带会在材质边界和路肩上飘出去十几厘米。做法是**直接复用路面自己的切片**（`TrackBuilder.surface()` —— 和路面同一套材质边界、同一套四角），再沿路线细分；门禁逐个角点核对「落在路面三角上、离路面不到 8 cm」。

**条带怎么缝**：**按横向区间平铺**，不按材质配对。相邻两条横截面的材质分段边界取并集作为切分点，每个切分出来的横向区间在两端各取一点连成四边形 —— 区间在两端是同一段横向范围，所以所有区间正好铺满整条路，路面必然闭合。材质在一个区间里变了，两端就拆成两个三角形（共用对角线），两条材质边界都留在原处。

**为什么不能按材质配对**：路面的材质分段逐采样会变 —— 支路并进来的地方、材质切换的地方，某一段下一采样就没了。按材质配对时，那一段在新采样里没有对应，只能另起一条，于是起点那条的最后一个四边形消失，**路面中间留一个洞**，车开过去直接掉下去。按横向区间平铺之后洞归零 —— `tools/test_track.gd` 的「路面在路线下连续」断言逐点、逐中点精确验证。

要点：

- **UV 随采样写入**（`segments` 的 `uL/uR/vL`），运行时原样使用，不重新推导。`u_scale` 实测 0.1667（6 m 一个纹理单位），u 是横向、v 是纵向。
- **路面按材质分段重建，不是固定车道带**：横截面分段由 YAML 的 `cross_section` 描述。
- 起点与终点**由赛道数据定义**：`start` / `finish` 是唯一来源，车的出生点、地图选择界面的红色起点箭头都读它。

### 赛道素材（`assets/scenery`）

自研赛道的素材：**21 套 CC0 PBR 贴图 + 99 个模型**（Kenney 低模 + 2 个 BlendKit 植被）。逐文件的来源、许可证、
SHA-256 和缩放系数记在 [`assets/scenery/MANIFEST.json`](../assets/scenery/MANIFEST.json)，
说明在 [`assets/scenery/README.md`](../assets/scenery/README.md)。

```bash
make scenery         # 拉素材（Poly Haven 贴图 + Kenney 素材包）+ 挑模型入库，幂等
make scenery-models  # 只从已下载的包里重新挑模型（不动网络）
make scenery-bk      # 把 bk_assets/ 里挑好的 BlendKit 模型导入（不动网络）
```

- **贴图**：Poly Haven（CC0），每套 1024² 三张 —— `albedo` / `normal`（OpenGL 约定）/
  `orm`（ARM 打包：AO / 粗糙度 / 金属度）。落在 `assets/scenery/textures/<名字>/`，
  名字就是赛道描述里的材质名。
- **模型**：Kenney 的五个包（CC0）—— Nature Kit（树 / 灌木 / 石头 / 枯木 / 花）、
  City Kit Roads（隔离墩 / 护栏段 / 围挡 / 路锥 / 路灯 / 路牌 / 桥墩 / 电杆 / 交通灯）、
  City Kit Commercial / Suburban / Industrial（商业楼 14 + 高层 5 / 郊区房 21 / 工业建筑 20）；
  另有两件**用户挑的 BlendKit 素材**：`tree_palm`（棕榈树）和 `grass_a`（一丛草），
  来自 `bk_assets/` 暂存目录，由 `tools/import_bk_assets.mjs` 导入（GLB 贴图内嵌）。
  落在 `assets/scenery/models/<组>/`，组是 `vegetation` / `structures` / `buildings` /
  `houses` / `industrial`。
- **尺度不是米制的**：`MANIFEST.json` 的 `scale` 是换算成米的系数（City Kit 10、
  Nature Kit 的树 8 / 灌木 3 / 石 4 / 枯木 3、BlendKit 棕榈 0.8 / 草 4.8）。散布时乘上去，
  所以改模型不用改代码。
- **还缺什么**（没有 CC0 现成源，打算自研）：隧道洞门 / 洞内灯槽、桥箱梁 / 桥台 / 栏杆、
  里程碑 / 里程桩 / 排水沟盖板、水面、枯树（现在用老树桩 + 倒木顶替）。清单在
  `assets/scenery/README.md` 的「还缺什么」。
- **看得见的局限**：植被正在换成用户挑的美术素材（棕榈树和草已经是 BlendKit 的），
  其余树 / 灌木 / 石头还是 Kenney 的低模玩具风（青绿色调）。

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
- **清漆层**：Godot 的 glTF 导入器**不带** `KHR_materials_clearcoat` —— 五辆车共 50 多个材质（碳纤维尾翼 1/0.25、车窗玻璃 1/0.01、灯罩 0.6、卡钳 0.9、内饰皮 0.1 …）在 GLB 里写了清漆，导进来全是「无清漆」。`CarModel._restore_clearcoat()` 直接读 **GLB 的 JSON 块**把原值补回材质（不手抄表，资产改了自动跟上），补完每车 10~12 个材质带上原值清漆。`KHR_materials_transmission`（灯罩折射）导入器同样不带，玻璃目前只是 alpha 透明。

### 菜单缩略图

```bash
godot --path . --script res://tools/render_art.gd          # 全部
godot --path . --script res://tools/render_art.gd -- cars  # 只重渲车辆图
```

生成 `generated/ui/car_<carId>.png`（透明底 3/4 视角）与 `generated/ui/map_<trackId>.png`（透明底俯视图，从赛道数据画）。

### 小地图

`make tracks-yaml` 编译赛道描述时顺带写 `generated/minimap/<trackId>.json`：
`{ "track": id, "chains": [ { "pts": [[x, z, 半宽], ...] } ] }`。运行时 `scripts/ui/minimap.gd`
把这些点投影到小地图上，按半宽画成一条浅色路面（底下垫一圈深色路肩）。门禁 `make test-minimap`。

## 车辆数据来源

五辆车的性能参数在 `scripts/game/car_specs.gd` 的 `CARS` 里，可直接调整：

- **911 GT1（游戏 id `gt1`）**：性能参数沿用 `.sim` 调校数据（`'98 911 GT1`，质量按 1 lb = 0.45359 kg 换算）；`make bench` 实测 0-100 **3.31 s**、极速 **328.2 km/h**。
- **996 Turbo（游戏 id `996`）**：996 世代双涡轮宽体，性能参数按实车资料填写（3.6 L 双涡轮水平对置六缸、整备质量 1540 kg、560 N·m、7200 rpm、四驱），再用 `make bench` 校准到实车水平：0-100 **3.94 s**（实车约 4.2 s）、极速 **303.8 km/h**（实车约 305 km/h）。
- **F40（游戏 id `f40`）**：1987 中置 V8 双涡轮后驱（3.0 L 双涡轮 V8、1369 kg、577 N·m → 实测 `max_torque` 540、7700 rpm、6 速手动），`make bench` 校准到 0-100 **3.68 s**（实车约 4.1 s）、极速 **322.3 km/h**（实车约 324 km/h）。
- **Model Y（游戏 id `model_y`）**：2020 长续航双电机纯电四驱（2000 kg、单速 `gears = [1.0]`、终传 10.78、640 N·m、16000 rpm），极速由红限转速卡死而非风阻平衡；`make bench` 校准到 0-100 **5.07 s**（实车约 5.1 s）、极速 **217.0 km/h**（实车 217 km/h）。GEVP 变速箱对单速车倒挡的数组越界已打补丁（`vehicle.gd`）。
- **桑塔纳 2003（游戏 id `santana`）**：2003 普桑 1.8L 前驱（1040 kg、152 N·m、6200 rpm、5 速手动、前驱 `front_split = 1.0`），`make bench` 校准到 0-100 **12.60 s**（实车约 12.5 s）、极速 **168.9 km/h**（实车约 170 km/h）。

仍然是我们自己估算的部分：**悬挂行程 / 阻尼 / 防倾杆 / 前后配重 / 重心高度 / 轮胎宽度与摩擦系数 / 碰撞盒**，按车型特征与模型包围盒估算；`ride_height` 按悬挂门禁实测的车壳余量取值（GT1 0.07 m、996 Turbo 0.04 m、F40 0.035 m、Model Y 与桑塔纳 0 —— 后两辆底盘够高，归零仍过门禁，不需要抬）。相机机位是全局的（`camera_rig.gd` 的 `VIEWS`），逐车不再单独调。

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
