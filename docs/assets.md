# 资源与资产流水线

## 资源来源

| 来源 | 内容 | 位置 | 备注 |
| --- | --- | --- | --- |
| **模型地图** | Blender 建好的整张地图（几何 + 纯色材质 + 顶点色 + `COL_*` 碰撞）+ `route.json` + 3 张实机景色照 | `assets/maps/<id>/`（入库） | 见 [`assets/maps/README.md`](../assets/maps/README.md) |
| **地图源码** | 模型地图的 Blender 工作区（脚本 / `.blend`） | `source/maps/<id>/`（`.gdignore`） | `make maps` 重新构建 |
| **车模 GLB** | 五辆程序化 PBR 车辆的 GLB（保留完整零件树） | `assets/vehicles/<id>/exports/`（入库） | 见 [`assets/vehicles/README.md`](../assets/vehicles/README.md) |
| **车模源码** | 五辆车的 Blender 工作区（`.blend` + 建模脚本 + 零件清单 + 验证渲染）与工具脚本 | `source/vehicles/<id>/`、`source/vehicles/tools/`（`.gdignore`） | `make vehicles` 重新导出；工具见 [`source/vehicles/tools/README.md`](../source/vehicles/tools/README.md) |
| **驾驶员角色** | 四车各一份坐姿烘死的角色 GLB（`driver_<资产>.glb`，身体 + 头盔两个蒙皮网格；F40 暂缓，后期重做，`car_specs.gd` `driver` 为空不挂角色） | `assets/characters/driver_casual/`（入库）、`source/characters/driver/`（`.gdignore`） | 游戏侧 `scripts/core/car_driver.gd`（`CarDriver`）；车内视角藏头盔、手跟方向盘由 `car_driver_hands.gd` 两骨 IK；资产说明见 [`source/characters/driver/README.md`](../source/characters/driver/README.md) |
| **第三方库** | 车辆物理 GEVP（MIT） | `addons/gevp/`（入库） | 含多处 reNFS 补丁，见[车辆物理与配色](vehicle-physics.md) |
| **地图 PBR 贴图** | CC0 贴图（albedo / 法线 / ORM，1k JPG） | `assets/textures/pbr/`（入库） | Poly Haven CC0，见 [`assets/textures/README.md`](../assets/textures/README.md)；映射表在 `scripts/game/map_materials.gd` |
| **天空 HDRI** | CC0 全景 HDRI（4k equirect HDR） | `assets/textures/sky/`（入库） | Poly Haven CC0，见 [`assets/textures/README.md`](../assets/textures/README.md)；按地图配在 `CarSpecs.TRACKS` 的 `sky_hdri` / `sky_rotation` / `sky_energy` |
| **字体** | UI 字体（英文 / 简体中文 / 日文） | `assets/fonts/`（入库） | SIL OFL 1.1：Anton + Noto Sans SC / JP（许可全文随文件） |
| **天气图标** | 天气 SVG 图标（白天 / 清晨 / 日落 / 阴天 / 夜晚） | `assets/icons/weather/`（入库） | Meteocons（Bas Milius）MIT，静态 fill SVG；见 `assets/icons/weather/README.md` |
| **音效 / 音乐 / 界面图** | 界面与环境音效、4 首循环 BGM、菜单底图 | `assets/sounds/`、`assets/music/`、`assets/image/` | 音效包自带 `LICENSE.txt` |

## 模型地图

`assets/maps/<id>/`：`<id>.glb` + `<id>.route.json` + `<id>_shot_1..3.png`（选图页四宫格里的 3 张实机景色照；第 4 格是选图页用中心线现画的路线图；tokyo 另有白天档景照 `<id>_shot_day_1..3.png`，不入四宫格）。约定、`COL_*` 碰撞命名、做新图的步骤都写在 [`assets/maps/README.md`](../assets/maps/README.md)。

glb 本身只有纯色材质；写实材质在 Godot 侧按**材质名**补：`scripts/game/map_materials.gd` 的分表（`MATERIALS` 贴图集 / 平铺米数 / 投影方式 / 色调 / 粗糙度倍率 / 法线强度；`NOISE` 无贴图材质叠粗糙度 / 法线噪声；`FOLIAGE` / `WATER` / `SWIM` / `CORAL` / `WINDOW` / `WALL` / `LAMPS` / `NIGHT_DIM` / `WET` 按材质名换 shader / 自发光能量 / 夜间压暗 / 雨湿），再加上地形 shader：`scripts/game/terrain_blend.gdshader`（atoll 地形沙 / 土 / 礁石三层按顶点色 masks 混合、三平面投影）与 `scripts/game/terrain_alpine.gdshader`（alpine 草甸 / 裸岩 / 积雪，cliff 草甸 / 裸岩 / 干草与 tokyo 街道 / 人行道 / 公园复用它，同样三层按 masks 归一化混合、双尺度采样压平铺重复），建筑走 `building_window.gdshader`（程序化窗户，随天气 `window_glow` 收放）与 `city_wall.gdshader`（混凝土外墙）。各表含义与 Blender 与 Godot 两端在材质名 / 顶点色 / UV / 节点名上的约定见 [`docs/blender-godot.md`](blender-godot.md)。

```bash
make maps MAP=tokyo      # Blender 侧重新构建 → assets/maps/<id>/（MAP=atoll|alpine|cliff|tokyo，缺省 atoll）
make map-check MAP=tokyo # Blender 侧验收（轴向 / 碰撞网格 / 面数预算 / 场景内容）
make map-shot MAP=tokyo  # 选图页的 3 张实机景色照（自由机位、不拍车，要开窗口）
make test-map            # Godot 侧模型地图门禁（MAP=atoll|alpine|cliff|tokyo；test-map-all 逐张跑）
```

## 车辆

- 源码在 `source/vehicles/<id>/`（`.blend` + `source/scripts/build_*.py`），导出的 GLB 在 `assets/vehicles/<id>/exports/*.glb`；目录带 `.gdignore` 是因为 Godot 扫到 `.blend` 会调 Blender 导入器，没有 Blender 的环境会中断整条导入队列。
- 导出：`make vehicles`（`tools/export_vehicles.py` 在 Blender 里删影棚、曲线转 Mesh、应用旋转缩放、Smart UV、压平程序化材质连线后导出 GLB，不改源 `.blend`）。导出后跑 `godot --headless --path . --import` 重新导入，再跑 `make gaps` 重测轮拱余量。
- 加载约定（朝向、轮组拆分、左右重排、驾驶位、车漆、清漆层）见 [`assets/vehicles/README.md`](../assets/vehicles/README.md) 与 `scripts/core/car_model.gd`。车门：GLB 里带 `Door_<L|R>_Hinge` 子树的车（目前只有 F40）由 `CarModel` 保持独立，`CarDoors`（`scripts/game/car_doors.gd`）按可改键动作 `doors`（默认 F）同步开关两扇门，详见 [`blender-godot.md`](blender-godot.md)。
- 车辆缩略图：`make art`（`tools/render_art.gd`）→ `generated/ui/car_<id>.png`。地图的 3 张实机景色照不在这里出（`<id>_shot_1..3.png` 来自 `make map-shot`）。选车页左侧列表现在是文字选项，不用这批缩略图。

### 车辆数据来源

五车性能参数在 `scripts/game/car_specs.gd` 的 `CARS`，改完必须 `make bench` 复测：

| 车型 | id | 依据 | `make bench` |
| --- | --- | --- | --- |
| 911 GT1 | `gt1` | `.sim` 调校数据（'98 911 GT1） | 0-100 3.31 s / 328.2 km/h |
| 996 Turbo | `996` | 实车资料（3.6 L 双涡轮、1540 kg、560 N·m、四驱） | 3.94 s / 303.8 km/h |
| F40 | `f40` | 1987 V8 双涡轮后驱（3.0 L、1369 kg、577 N·m、6 速） | 3.68 s / 322.3 km/h |
| Model Y | `model_y` | 2020 长续航双电机纯电（2000 kg、单速、640 N·m） | 5.07 s / 217.0 km/h |
| 桑塔纳 2003 | `santana` | 2003 普桑 1.8L 前驱（1040 kg、152 N·m、5 速） | 12.60 s / 168.9 km/h |

估算项：悬挂行程 / 阻尼 / 防倾杆 / 配重 / 重心高度 / 轮胎宽度与摩擦 / 碰撞盒；`ride_height` 按悬挂门禁实测取值（gt1 0.07、996 0.04、f40 0.040、model_y 与桑塔纳 0）。相机机位全局共享（`camera_rig.gd` 的 `VIEWS`）。

## 轮拱余量实测

`tools/measure_arch_gaps.mjs` 解析五车 GLB：从 `Wheel_xx_Root` 取轮心、`Wheel_xx_Tire` 取半径 / 胎宽，用**轮胎圆柱**与车身外覆件（`Body_Shell` + `Canopy_RoofAndPillars`）三角形求交，得到胎顶到翼子板的余量，写 `generated/arch_gaps.json`（`session.gd` 读它做胎壁压缩上限）。改车模后重跑 `node tools/measure_arch_gaps.mjs`（`make gaps`）。

| 车 | 前轮 | 后轮 |
| --- | --- | --- |
| 911 GT1 | 50.0 mm | 55.0 mm |
| 996 Turbo | 30.0 mm | 32.5 mm |
| F40 | 27.5 mm | 32.5 mm |
| Model Y | 75.0 mm | 75.0 mm |
| 桑塔纳 2003 | 55.0 mm | 55.0 mm |

## 小地图

路网来自 `route.json` 中心线：`MapAsset.chains(id)` 按 2 m 步长抽点成链 `[x, z, 半路宽]`（闭环赛道把起点补在链尾，首尾相接）；游戏里 `scripts/ui/minimap.gd` 把可见路段画成一整条抗锯齿路带（斜接多边形 + 同色羽化边），并叠加「下一个检查点」（蓝菱形）和「终点」（黑白方格旗）标记（不在小地图范围内时贴圈边、带向外箭头）；选图页的路线图用同一份数据现画。门禁 `make test-minimap`。
