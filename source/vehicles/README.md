# 车辆资产统一规范与五车审计

适用目录：`source/vehicles/<asset>/`（Blender 源工程，`.gdignore`，Godot 不扫）。五台重建车辆：911 GT1、996 Turbo、F40、Model Y、桑塔纳 2003。各车细节见各自 `README.md` 与 `docs/`。

## 1. 统一约定

- **比例与坐标**：1 unit = 1 m（`METRIC`，真实 1:1）；**+X = 车左，−X = 车右，−Y = 车头，+Z = 上**；原点在车长中部、地面 Z = 0，轮胎最低点 Z = 0.000。每车独立 `.blend`。
- **目录骨架**：`<车>/` 下 `README.md`、`source/<Car>.blend`、`source/scripts/`（入口 `build_*.py` + `lib/studio/materials/body/details/wheels/interior` 等模块）、`renders/`（00 联系表 + 01–05 验证渲染）、`docs/`（`README_GAME_ASSET.md`、`PARTS_MANIFEST.md/.csv`）。
- **源文件**：`Porsche_911_GT1.blend`、`Porsche_996_Turbo.blend`、`Ferrari_F40.blend`、`Tesla_Model_Y.blend`、`Volkswagen_Santana_2003.blend`。
- **入口脚本 / env 前缀**：`build_gt1.py` / `GT1_*`、`build_996.py` / `NFS996_*`、`build_f40.py` / `F40_*`、`build_model_y.py` / `MY_*`、`build_santana.py` / `SAN_*`（`*_STAGE=preview|full`、`*_RENDER=1`、`*_SAMPLES=96`）。
- **场景**：每车一个根集合（`GT1_Porsche_911` / `Porsche_996_Turbo` / `Ferrari_F40` / `Tesla_Model_Y` / `Santana_2003`）+ 功能子集合 `01_Body_Shell`…`09_Chassis_And_Undertray` + `STUDIO`（11 对象：Cyclorama、6 灯、4 机位；导出前必须删）。渲染 Cycles（Metal GPU）96 samples + OIDN，AgX Medium High Contrast。
- **轮组**：每轮 `Wheel_FL/FR/RL/RR_Root`（空物体，位于轮心）+ **14 个网格件**（`Tire / SidewallBead_I/O / RimBarrel / RimBarrel_Back / RimLip / Spokes / Hub / CenterCap / LugBolts / BrakeDisc / BrakeDisc_Drilled / BrakeHat / BrakeCaliper`；GT1 用 `CenterLockNut` + `CenterLockCap` 替换 `CenterCap` + `LugBolts`）。卡钳要能拆出旋转子树。
- **材质与无品牌**：全程序化 Principled BSDF，无外部贴图 / 库 / 字体 / 修改器；车漆 `Paint_<颜色>` 每车一个。**强制无品牌标识**：无车标 / 字样，轮心盖空白。**车牌**是两块白板 `Plate_Front` / `Plate_Rear`（材质 `Plate_Base`，440×140×10 mm，`details.py::build_plates`，位置按车型调），牌面 0..1 平面 UV 由 `tools/export_vehicles.py` 4b 段给；号码文字不写进资产，由 Godot 侧 `scripts/core/car_plate.gd` 按 `CarSpecs.CARS[car].plate` 印（GLB 保持无贴图）。
- **导出规范**：删 `STUDIO` → CURVE 转 MESH → Apply Rotation & Scale（保留 Location）→ 需要时 Smart UV Project → 断开程序化材质连线 → 导出 GLB（`export_yup=True`、`export_apply=True`）。实际导出用仓库根的 `tools/export_vehicles.py`（`make vehicles`）。

## 2. 驾驶位人体工学

五车驾驶位按参考驾驶者反解（`source/vehicles/tools/`，工具用法见 [`tools/README.md`](tools/README.md)）。

参考驾驶者 Dr_170（170 cm + 低矮车用短盔）：坐垫面 → 头盔顶 0.90 m；H 点坐垫面上方 0.08 m；髋 → 肩 0.54 m；肩 → 腕硬上限 0.60 m（目标 ≤ 0.58 m）；肩 → 头心 0.24 m，眼位在头心前 0.10 m；握点轮缘 9:30 / 2:30；头盔顶 → 顶棚 ≥ 0.03 m（F40 例外 0.015）。

| 车 | 座椅偏移（SEAT_DY / SEAT_DZ） | 连带改动 | 肩→腕 | 头盔净空 | 判定 |
|---|---|---|---|---|---|
| 911 GT1 | −0.257 / −0.077 | 温室顶棚整体抬高 0.25 m（整车高 1.074 → 1.271 m），顶置风道改相对顶棚构建，地板托盘 −0.040，防滚架 / 安全带横杆重定位 | 0.539 | 0.036 | 通过 |
| 996 Turbo | −0.203 / −0.027 | — | 0.567 | 0.030 | 通过 |
| F40 | −0.093 / −0.070 | 温室顶棚抬高 0.105 m（整车高 1.122 → 1.227 m），地板 / 中控台 +0.084，方向盘后移 0.125，底盘护板下移 20 mm | 0.548 | 0.019 | 通过 |
| Model Y | −0.200 / 0.000 | 轭式方向盘后移 0.183，转向柱加长至 0.443 | 0.566 | 0.106 | 通过 |
| 桑塔纳 2003 | −0.125 / −0.027 | — | 0.534 | 0.030 | 通过 |

靠背 / 头枕按参考驾驶者重做（`solve_seat_frame.py` 解算）：靠背上沿 = 肩线 + 0.10 m，头枕中心 = 头心下方 0.02 m 且在其后；五车靠背高 0.600~0.620 → 0.737~0.742 m。验收：`verify_cockpit_fit.py`。

## 3. 五车审计（2026-12-18 实测）

| 资产 | 尺寸 宽×长×高（m） | 轴距（m） | 零件（Mesh+Curve） | GLB 三角面 | 材质 | 功能集合 | GLB |
|---|---|---|---|---|---|---|---|
| 911 GT1 | 2.071 × 4.883 × 1.271（温室抬高；参考 1.075） | 2.625 | 286（270+16） | 146,428 | 35 | 13 | 4.46 MB / 290 节点 |
| 996 Turbo | 1.952 × 4.467 × 1.275 | 2.360 | 294（273+21） | 161,554 | 33 | 13 | 5.3 MB / 298 节点 |
| F40 | 1.978 × 4.440 × 1.227（顶棚抬高 0.105 m） | 2.450 | 297（268+29） | 164,934 | 32 | 13 | 5.34 MB / 301 节点 |
| Model Y | 2.078 × 4.778 × 1.628 | 2.890 | 220（198+22） | 140,180 | 28 | 11 | 4.58 MB / 224 节点 |
| 桑塔纳 2003 | 2.014 × 4.564 × 1.792（高含天线，车顶 1.427） | 2.548 | 259（237+22） | 141,330 | 34 | 11 | 4.57 MB / 263 节点 |

共同项：`METRIC / scale 1.0`、无字体 / 外部库 / 修改器、`STUDIO` 11 对象、每轮 14 件、glTF 导出 0 警告。差异：GT1/996/F40 多 `10_Exhaust` / `11_Rear_Wing` / `13_Rear_Diffuser`；Model Y 与桑塔纳把尾翼 / 排气合并进 `10_Rear_Bumper_And_Diffuser` / `11_Front_Bumper_And_Lip`。

## 4. 已知限制

- 全部车型**无 UV / LOD / 骨骼动画 / 碰撞体**；程序化连线材质导出前要扁平化。
- 五车内饰**未建踏板区**。
- 各车脚本的 `lib.py` / `studio.py` / `materials.py` 仍各自一份，未迁移到公共模块。

## 5. 文档索引

| 车辆 | 资产索引 | 引擎接入说明 | 零件清单 |
| --- | --- | --- | --- |
| 911 GT1 | [`911_gt1/README.md`](911_gt1/README.md) | [`911_gt1/docs/README_GAME_ASSET.md`](911_gt1/docs/README_GAME_ASSET.md) | [`911_gt1/docs/PARTS_MANIFEST.md`](911_gt1/docs/PARTS_MANIFEST.md) |
| 996 Turbo | [`996_turbo/README.md`](996_turbo/README.md) | [`996_turbo/docs/README_GAME_ASSET.md`](996_turbo/docs/README_GAME_ASSET.md) | [`996_turbo/docs/PARTS_MANIFEST.md`](996_turbo/docs/PARTS_MANIFEST.md) |
| F40 | [`f40/README.md`](f40/README.md) | [`f40/docs/README_GAME_ASSET.md`](f40/docs/README_GAME_ASSET.md) | [`f40/docs/PARTS_MANIFEST.md`](f40/docs/PARTS_MANIFEST.md) |
| Model Y | [`tesla_model_y/README.md`](tesla_model_y/README.md) | [`tesla_model_y/docs/README_GAME_ASSET.md`](tesla_model_y/docs/README_GAME_ASSET.md) | [`tesla_model_y/docs/PARTS_MANIFEST.md`](tesla_model_y/docs/PARTS_MANIFEST.md) |
| 桑塔纳 2003 | [`santana_2003/README.md`](santana_2003/README.md) | [`santana_2003/docs/README_GAME_ASSET.md`](santana_2003/docs/README_GAME_ASSET.md) | [`santana_2003/docs/PARTS_MANIFEST.md`](santana_2003/docs/PARTS_MANIFEST.md) |

游戏用 GLB 在仓库根 `assets/vehicles/<id>/exports/`（见 [`assets/vehicles/README.md`](../../assets/vehicles/README.md)）。
