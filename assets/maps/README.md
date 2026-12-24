# 模型地图资产目录（`assets/maps/`）

**一张地图一个目录**，目录名 = 地图 id（必须和 `scripts/game/car_specs.gd` 的 `TRACKS` / `TRACK_ORDER` 里的 key 一致）。
地图就是 Blender 建好的一个 `.glb` —— 路面、地形、布景、碰撞全在模型里，游戏不再程序化生成。

```
assets/maps/<id>/
├─ <id>.glb            整张地图（Godot 导入，.import 一起入库）：
│                      几何 + 纯色材质 + 顶点色 + COL_* 碰撞网格；不含相机 / 灯光 / 动画
├─ <id>.route.json     路线数据（Godot 轴向）：起跑点与朝向、检查点、中心线
├─ <id>_thumb.png      选图页列表缩略图（720×480，从俯视渲染裁出来）
└─ <id>_shot.png       选图页大截图（1280×720 实机画面，`make map-shot` 生成）
```

## 游戏怎么读它

| 位置 | 作用 |
| --- | --- |
| `scripts/core/map_asset.gd`（`MapAsset`） | 游戏侧唯一读取口：`has_model()` / `model_path()` / `route()` / `start()` / `checkpoint_specs()` / `chains()` / `length()` |
| `RaceSession._build_map_from_model()` | 实例化 `.glb` → 把 `COL_*` 变成碰撞体 → 按 `route.json` 建检查点门 |
| `CarSpecs.TRACKS["<id>"]` | 显示名 / 中文名 / 缩略图 `thumb` / 大截图 `shot` / 天空·太阳·雾·曝光（环境参数只在这里给）；选图页显示的名字与介绍走 `locales` 的 `map.<id>.name` / `map.<id>.tagline` |
| `CarSpecs.TRACK_ORDER` | 选图页列出来的地图（目前只有 `atoll_race`） |

## `atoll_race`（环礁湾环海赛道）

- 4.6 km / 16 弯 / 顺时针，路宽 12 m，最小弯半径 17.6 m；跨海段 420 m 木桥面（路面降到 1.0 m，陆上 2.6 m）。
- 检查点 7 个（`route.json` 的 `checkpoints`），门架是模型里的静态几何（`Sign_Gantry_*`），过线判定是 session 按 `route.json` 摆的 Area3D。
- 环境参数：热带正午（`sun_rot` (-58, -32, 0)，曝光 0.95）。海面平面 ±4386 m，相机 far 已调到 9000 m（`camera_rig.gd`）。

### Blender 侧（源在 `source/maps/atoll_race/`，`.gdignore` 不让 Godot 扫）

```bash
# 重新构建：写 atoll_race.blend / track_centerline.json / atoll_race.glb / atoll_race.route.json
make maps
# 验收 34 项（只读交付文件，写 source/maps/atoll_race/verify_report.json）
make map-check
```

目录：

```
source/maps/atoll_race/
├─ scripts/             Blender Python（build.py 入口，layout / track / terrain / water / props / flora / buildings / scene_setup / verify）
├─ atoll_race.blend     可编辑源文件（中心线是 cyclic 曲线对象 Track_Centerline）
├─ route_reference.png  用户提供的参考路线图；route_trace.json 是从它提取的中心线（trace_route.py）
├─ track_centerline.json 中心线采样（Blender 坐标，+Z 上；给 Path3D / AI 线用）
├─ renders/             各机位的预览渲染（top.png 裁出选图缩略图）
├─ build_manifest.json  构建清单（面数 / 集合 / 材质 / 地形统计）
└─ verify_report.json   验收明细
```

## 模型里的硬约定（改名或删掉会**静默**坏掉，`make test-map` 会挡）

| 网格对象 | 内容 | 碰撞体分组 | 轮胎抓地 |
| --- | --- | --- | --- |
| `COL_Road` | 路面 12 m 宽（含 3–5° 内倾） | `RoadBody` → 组 `Road` | 沥青 |
| `COL_Shoulder` | 路肩到护栏之间的沙地缓冲区 | `MapGroundBody` → 组 `Grass` | 草地 |
| `COL_Barrier` | 护栏 / 轮胎墙的竖直面（墙） | `MapGroundBody` → 组 `Grass` | 草地 |
| `COL_Terrain` | 地形粗网格（14 m 步长，~3.6 万三角） | `MapGroundBody` → 组 `Grass` | 草地 |

- 每个 `COL_*` 在 Blender 里是 `hide_render=True` + 自定义属性 `collision=true`（glTF 的 `extras`）；游戏里 `session.gd` 还会把它设成不可见，并用 `Mesh.create_trimesh_shape()` 建碰撞体。
- 轮胎按碰撞体的**第一个 group** 查抓地力（`addons/gevp/scripts/wheel.gd` 的 `get_groups()[0]`）——`RoadBody` 的第一组必须是 `Road`。
- 轴向：Blender `(x, y, z)`（Z 上）→ glTF / Godot `(x, z, -y)`（Y 上）。`route.json` 已经换算好并在 `verify.py` 里逐点核对过。
- 检查点 / 起跑点由 `route.json` 给，不是从门架网格反推的 —— 门架是装饰，`route.json` 才是判定源。

## 做一张新地图

1. 在 `source/maps/<id>/` 建 Blender 工作区（照 `source/maps/atoll_race/scripts/` 改 `build.py` 的 `MAP_ID` 和输出路径），含 `.gdignore` 由 `source/maps/.gdignore` 覆盖。
2. `make maps`（实际是 `Blender -b --factory-startup --python source/maps/atoll_race/scripts/build.py -- --save`；新地图换成自己的 build.py）→ `<id>.glb` + `<id>.route.json` 写进 `assets/maps/<id>/`。
3. 从俯视预览裁 720×480 的 `<id>_thumb.png`（对照 `assets/maps/atoll_race/atoll_race_thumb.png`）。
4. 大截图：`make map-shot MAP=<id>`（实机远景追尾，自动放到中心线路面最低的一段）→ `<id>_shot.png`。
5. `scripts/game/car_specs.gd`：`TRACKS` 加一条（显示名、`thumb`、`shot`、环境参数），`TRACK_ORDER` 加 id；
   `locales/{en,zh_CN,ja}.json` 加 `map.<id>.name` / `map.<id>.tagline`。
6. `make import`（导入 glb / png）→ `make test-map`（模型加载 / `COL_*` 碰撞 / 出生点 / 检查点 / 小地图）。

## 已知取舍

- `atoll_race.glb` 是 2156 个平铺的 MeshInstance3D（124 个共享 Mesh 资源）——桌面端没问题；要压 draw call 的话可以在 Godot 里把 `Palm_*` / `Shrub_*` / `Rock_*` / `Coral_*` 转成 MultiMeshInstance3D（模型不改）。
- 模型只带纯色材质与顶点色（`masks` 植被/礁石权重、`Wind` 摆动权重在顶点色里）；贴图、着色器、水面波动都在 Godot 里按材质名配。
