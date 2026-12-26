# vehicles — 车模资产（GLB 入库，源码在 source/vehicles/）

由 `source/vehicles/<资产>/source/*.blend` 导出的游戏车模，运行时由 `scripts/core/car_model.gd` 加载。五辆车都是程序化 PBR 模型（无品牌标识），GLB 保留完整零件树（228~322 个带名字的节点）。

| 车型 | 游戏 id | GLB | 源码 |
| --- | --- | --- | --- |
| 911 GT1（Speed Yellow） | `gt1` | `911_gt1/exports/GT1_game.glb` | `source/vehicles/911_gt1` |
| 996 Turbo（Lapis Blue） | `996` | `996_turbo/exports/996_game.glb` | `source/vehicles/996_turbo` |
| F40（Rosso Corsa） | `f40` | `f40/exports/F40_game.glb` | `source/vehicles/f40` |
| Model Y（Midnight Silver） | `model_y` | `tesla_model_y/exports/ModelY_game.glb` | `source/vehicles/tesla_model_y` |
| 桑塔纳 2003（Magic Black） | `santana` | `santana_2003/exports/Santana_game.glb` | `source/vehicles/santana_2003` |

| 车 | GLB 节点 | 材质 | 三角面 | 车漆材质 |
| --- | --- | --- | --- | --- |
| 911 GT1 | 295 | 37 | 163,994 | `Paint_SpeedYellow` |
| 996 Turbo | 301 | 35 | 184,468 | `Paint_LapisBlue_Metallic` |
| F40 | 322 | 34 | 199,728 | `Paint_RossoCorsa` |
| Model Y | 228 | 30 | 154,450 | `Paint_MidnightSilver_Metallic` |
| 桑塔纳 2003 | 267 | 36 | 177,422 | `Paint_MagicBlack_Metallic` |

零件树：车身（`Body_Shell` + `Canopy_RoofAndPillars`）、玻璃、饰条、空气动力件、灯组、后视镜、轮组×4（每个 `Wheel_xx_Root` 下 14 个零件）、内饰、底盘、排气、尾翼、前唇、扩散器；F40 另有可开关车门（`Door_L_Hinge` / `Door_R_Hinge` 各挂 `Door_xx` + `DoorHandle_xx` + `DoorSeam_xx_*`）。

## 重新导出

```bash
make vehicles          # Blender 跑 tools/export_vehicles.py（约 10 s）
# 源目录不在默认位置时：RENFS_ASSETS_DIR=/path/to/source/vehicles make vehicles
```

导出脚本会删影棚、曲线转网格、应用旋转缩放、展 UV、压平程序化材质连线，然后导出 GLB；不改源 `.blend`。导出后跑一次 `godot --headless --path . --import` 重新导入 GLB，再 `make gaps` 重测轮拱余量。

## 加载约定（`scripts/core/car_model.gd`）

- **朝向**：glTF +Z 车头、+Y 向上；`CarModel.build()` 套一层 Y 轴 180° 的 wrapper，让车头朝 Godot 前进方向 −Z，零件名与层级不变。
- **轮组**：4 个 `Wheel_xx_Root` 子树拆出来挂在物理轮下（轮心归零，随 GEVP 滚动 / 转向）；`Wheel_xx_BrakeCaliper` 留在车身。轮组 L/R 按变换后的实际 x 坐标重排（车头 −Z 时司机左侧为 −X），不吃资产里的 `FL / FR` 标签。
- **驾驶位**：车内视角的驾驶位从**方向盘位置**反推（`scripts/game/car_interior.gd`），不吃 `Interior_Seat_L/R` 标签。眼点 = 座椅靠背推算基准（横向跟着方向盘侧）+ `CarSpecs.CARS[car].cockpit_eye` 前后 / 上下微调；改完用 `tools/preview_cockpit.gd` 目视。
- **车门**：`Door_<L|R>_Hinge` 空物体节点（无旋转，位于门前缘）的整棵子树在按材质合并时保持独立，`CarModel.build()` 返回的 `doors` 交给 `CarDoors`（`scripts/game/car_doors.gd`）；游戏内动作 `doors`（可改键，默认 **F**）开关两扇门（绕竖直轴 62°、190°/s，左门 −角 / 右门 +角）。目前只有 F40 带铰链，其余四车的 `DoorSeam_*` / `DoorHandle_*` 仍并入静态车身。
- **车漆**：名字以 `Paint_` 开头的材质每个实例复制一份，换色只改副本 `albedo_color`；复制时补 `clearcoat`，并用 GLB JSON 里的原值还原 `KHR_materials_clearcoat`（glTF 导入器不带），再叠程序化清漆层（橙皮纹 + flake 颗粒法线 / roughness，纯色漆 metallic 抬到 0.20）；`albedo_color` 不受影响。
- **其它材质细节**：轮胎 / 刹车盘 / 塑料饰件 / 内饰皮革绒面 / 拉丝金属与轮辋按材质名补程序化 surface noise（`CarModel.SURFACE_NOISE_MATERIALS`），碳纤织纹、玻璃 / 灯罩 shader（`car_glass.gdshader` / `car_lens.gdshader`）、车牌贴图同样在 Godot 侧运行时生成 —— 这些都不需要改 GLB；给 GLB 加新材质名后按需往那张表里补。
- **格栅**：前进气 / 发动机盖格栅的叶片是独立凸起几何（`front_slat()`，圆角截面），材质 `Intake_Slat`（深枪灰缎面金属，metallic 0.82 / roughness 0.30），跟背后的 `Intake_Dark` 网面区分开；侧进气叶片（F40 已删）与 F40 机盖风口横条 `HoodVent_xx_Slat_n` 用同一材质。F40 中网（1.000×0.144 m；六视图重构后）、GT1 中央中网（0.720×0.108 m）、桑塔纳上格栅（0.690×0.078 m）整体压在前脸转折线以下，避免贴片穿进 `Body_Shell` 出毛刺。
- **渲染层与反射**：车模（车身 + 4 轮组）与司机放独占的 `CarModel.CAR_RENDER_LAYER`（2），游戏内跟随车的 `ReflectionProbe` 用 `cull_mask` 排除它；选车页 3D 预览与 `generated/ui/car_*.png` 缩略图共用 `scripts/core/car_studio.gd`（`CarStudio`）的程序化影棚天空作反射源。
- **轮拱余量**：`tools/measure_arch_gaps.mjs` 直接读 GLB 量出，写 `generated/arch_gaps.json`（改模型后重跑 `make gaps`）。

五车建模统一规范、零件清单与审计数据见 [`source/vehicles/README.md`](../../source/vehicles/README.md)。
