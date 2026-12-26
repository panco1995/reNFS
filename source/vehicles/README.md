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

### 2.1 为驾驶员角色做的车内修正（2026-12-26）

角色资产 `assets/characters/driver_casual/` 要在五车里各摆一个坐姿（`source/characters/driver/source/scripts/poses.py` + `verify_fit.py`）。按 Dr_170 的腿长，30° 踏板角下 H 点到脚坑板需要约 0.99 m；实测 996 只有 0.921、F40 0.875、桑塔纳 0.625（实车约 0.90），腿伸不直或塞不进脚坑。另外座椅坐垫偏浅、侧翼夹住髋部。以下修正都在各车 `source/scripts/interior.py`（常量）+ `body.py`（车身凹槽）里，**改完已重建 .blend 并重新导出 GLB**，车辆侧 `verify_cockpit_fit.py` 仍全部通过。

| 车 | 座椅（`SEAT_BACK_DY` / `SEAT_BOLSTER_DX`） | 脚坑（`FOOTWELL_DY` 等） | 仪表台 |
|---|---|---|---|
| 911 GT1 | 0.142 / 0.030 | — | — |
| 996 Turbo | 0.186 / 0.030 | `FOOTWELL_DY = −0.080`（脚坑板前移、地毯延长；前轮拱开孔已挖掉该处壳体，**无需改车身**） | — |
| F40 | 0.181 / 0.030 | `FOOTWELL_DY = −0.140` + 车身 `_cutter_footwell`（1.28×0.14×0.445 @ (0, −0.845, 0.3925)）+ `CARPET_TOP = 0.172`（地毯原本埋在壳体地板下 55 mm，抬到壳体地板上 2 mm） | — |
| Model Y | 0.191 / 0.030 | — | — |
| 桑塔纳 2003 | 0.157 / 0.030 | `FOOTWELL_DY = −0.360` + 车身 `_cutter_footwell`（1.44×0.36×0.34 @ (0, −0.80, 0.43)）+ `FOOTWELL_TOP = 0.600`（下护板底边抬高，让小腿通过） | `DASH_FACE_DY = −0.100`：仪表台盒深度 260 → 160 mm，中控 / 仪表罩 / 出风口等面板组整体前移 100 mm（原来轮缘嵌在仪表台里） |

车身是"实心闭合壳 + 布尔挖座舱凹槽"，所以脚坑前移必须同时挖踏板箱凹槽，否则部件会埋进实体（996 曾试过加凹槽导致布尔失败，已撤回——该处已被前轮拱开孔覆盖）。

五车最终适配结果（`verify_fit.py`，ALL PASS）：头盔净空 GT1 0.041 / 996 0.034 / F40 0.025 / Model Y 0.118 / 桑塔纳 0.039；肩→腕 0.448~0.484（上限 0.560）；硬干涉（穿入 > 3 mm）无。逐项数据见 [`source/characters/driver/docs/POSES.md`](../characters/driver/docs/POSES.md)。

## 3. 五车审计（2026-12-18 实测）

| 资产 | 尺寸 宽×长×高（m） | 轴距（m） | 零件（Mesh+Curve） | GLB 三角面 | 材质 | 功能集合 | GLB |
|---|---|---|---|---|---|---|---|
| 911 GT1 | 2.071 × 4.899 × 1.271（温室抬高；参考 1.075） | 2.625 | 291（275+16） | 163,994 | 37 | 13 | 4.86 MB / 295 节点 |
| 996 Turbo | 1.952 × 4.483 × 1.275 | 2.360 | 297（276+21） | 184,468 | 35 | 13 | 5.57 MB / 301 节点 |
| F40 | 1.978 × 4.440 × 1.227（顶棚抬高 0.105 m） | 2.450 | 300（271+29） | 187,262 | 34 | 13 | 5.59 MB / 304 节点 |
| Model Y | 2.078 × 4.790 × 1.628 | 2.890 | 224（202+22） | 154,450 | 30 | 11 | 4.70 MB / 228 节点 |
| 桑塔纳 2003 | 2.014 × 4.581 × 1.792（高含天线，车顶 1.427） | 2.548 | 263（241+22） | 177,422 | 36 | 11 | 5.16 MB / 267 节点 |

共同项：`METRIC / scale 1.0`、无字体 / 外部库 / 修改器、`STUDIO` 11 对象、每轮 14 件、glTF 导出 0 警告。差异：GT1/996/F40 多 `10_Exhaust` / `11_Rear_Wing` / `13_Rear_Diffuser`；Model Y 与桑塔纳把尾翼 / 排气合并进 `10_Rear_Bumper_And_Diffuser` / `11_Front_Bumper_And_Lip`。

### 3.1 风挡 / 侧窗衔接与格栅（2026-12-26，第二批）

- **风挡 A 柱**：原来 `ws_half_t(y)` 用「世界半宽 xlim ÷ w(y)」并用 `min(0.96x, …)` 截顶，风挡在风挡根部（cowl）一路外扩贴到温室肩部，跟侧窗玻璃重叠（GT1 重叠 434 个采样、A 柱洞口只剩 1 cm；GT1 更是一块固定 `s<0.822` 的矩形）。现在五车统一成 **t 空间梯形** `lerp(WS_T_BASE=0.900, WS_T_TOP, p)`（`WS_T_TOP`：GT1 0.635 / 996 0.655 / F40 0.620 / Model Y 0.745 / 桑塔纳 0.695，按「可见 A 柱 ≥ 60 mm 且玻璃不重叠」解出），GT1 另补 `WS_Y0/WS_Y1` + `ws_half_t()` + `side_rear()`，玻璃 / 饰条 / sunstrip 全部跟随梯形。审计实测可见柱宽 73–77 mm、玻璃重叠 0、洞口被玻璃全覆盖。
- **洞口与饰条**：`canopy_hole` 的洞口边界按格心判定，边界抖动 ±半格（5–10 mm）。原来洞口比饰条线内缩 12–30 mm，抖动后的阶梯边从饰条内侧透出来（透过玻璃能看到锯齿）。现在洞口收到贴近饰条线（t 内缩 0.004 / y 0.008），饰条管加粗（风挡 14–15 mm、侧窗 12 mm、后窗 12–13 mm），玻璃边缘齐到饰条线；Model Y / 桑塔纳风挡玻璃原比洞口小 6–8 mm（y 两端有缝）已补到 ±0.002。顶棚 `canopy_hole_pad()` 把洞口再放大 30 mm，顶棚边藏到蒙皮洞口后面。
- **细分**：车身 `nst` GT1 61→97 / 996·F40 71→101 / Model Y·桑塔纳 75→105；温室蒙皮网格 ny×nt 翻倍（GT1 124×116、996·F40 128×116、Model Y 160×124、桑塔纳 152×128）。
- **格栅**：新增材质 `Intake_Slat`（深枪灰缎面金属，metallic 0.82 / roughness 0.30 / coat 0.15），前格栅叶片从「跟网面同黑的平面贴片」改成凸起叶片几何（`front_slat()`：圆角截面向外鼓 13 mm、叶片根部贴网面），叶片数 GT1 3+2×2、996 3+2×2、F40 3+2×2、Model Y 1×2（新增）、桑塔纳 3 + 下进气 2；GT1 机盖散热格栅 / 翼子板百叶与侧进气叶片同步改用 `Intake_Slat`，996/F40 发动机盖格栅叶片同样。
- **前格栅穿面（毛刺，F40 / GT1 / 桑塔纳）**：`front_patch()` 是沿世界 −Y 偏移的贴片，法向间隙 = 偏移 × `|n.y|`。三辆车的格栅框顶边都跨过了「前脸转机盖 / 引擎盖前沿」的转折线，顶排射线打到上斜面、网格弦切进车身，渲染成框顶一条锯齿毛刺：
  - **F40**：转折线 x=0 处 z=0.351、x=0.15 处 0.361；原顶边 z=0.366（射线打到机盖，`n.z` 0.87，5 mm 偏移法向只剩 2.4 mm）。改后 Frame `cz 0.282→0.286, rz 0.084→0.058`（z 0.228–0.344，余量 7 mm）、Mesh `rz 0.066→0.044`、Slat z (0.252, 0.286, 0.320)；中网高 168→116 mm。
  - **GT1**：转折线 x=0 处 z=0.300（x 0.15 处 0.314、x 0.36 处 0.346）；原中央框顶边 z=0.340。改后 `cz 0.262→0.238, rz 0.078→0.054`（z 0.184–0.292，余量 8 mm）、Mesh `rz 0.060→0.045`、Slat z (0.211, 0.238, 0.265)；高 156→108 mm。侧进气（L/R Frame/Mesh/Slat）验证为 0 互穿，未动。
  - **桑塔纳**：引擎盖前沿 x=0 处 z=0.660（x 0.20 处 0.678、x 0.345 处 0.700）；原 `Front_Grille_Frame` 顶边 z=0.682。改后 `cz 0.628→0.613, rz 0.054→0.039`（z 0.574–0.652，余量 8 mm）、`Front_Grille_Back` `rz 0.044→0.030`、Slat gz (0.594, 0.613, 0.632)；高 108→78 mm。
  - 复检：用「剔除面积 < 1e-9 的退化三角 + `intersect_ray_tri` 精确线段-三角形验证」重审（`BVHTree.overlap` 单独会被车身上的零面积折叠面误报：GT1 右侧框的 10 对 / 侧进气的负 clearance 均为假信号），三车格栅 Frame / Mesh / Slat / 车牌 对 `Body_Shell` 全部 **0 互穿**。`front_patch` 算法未动，缩后的高度反而更接近各自 Cycles 参考渲染。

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
