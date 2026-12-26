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

五车驾驶位按参考驾驶者反解（`source/vehicles/tools/`，工具用法见 [`tools/README.md`](tools/README.md)）；**F40 自 2026-12-26 起驾驶员兼容暂缓（后期重做），不再参与解算与验收，见 §3.4**。

参考驾驶者 Dr_170（170 cm + 低矮车用短盔）：坐垫面 → 头盔顶 0.90 m；H 点坐垫面上方 0.08 m；髋 → 肩 0.54 m；肩 → 腕硬上限 0.60 m（目标 ≤ 0.58 m）；肩 → 头心 0.24 m，眼位在头心前 0.10 m；握点轮缘 9:30 / 2:30；头盔顶 → 顶棚 ≥ 0.03 m。

| 车 | 座椅偏移（SEAT_DY / SEAT_DZ） | 连带改动 | 肩→腕 | 头盔净空 | 判定 |
|---|---|---|---|---|---|
| 911 GT1 | −0.257 / −0.077 | 温室顶棚整体抬高 0.25 m（整车高 1.074 → 1.271 m），顶置风道改相对顶棚构建，地板托盘 −0.040，防滚架 / 安全带横杆重定位 | 0.539 | 0.036 | 通过 |
| 996 Turbo | −0.203 / −0.027 | — | 0.567 | 0.030 | 通过 |
| F40 | —（暂缓） | 2026-12-26 起驾驶员兼容暂缓：为 Dr_170 做的座舱下移 / 座椅后移 / 脚坑凹槽 / 方向盘压低全部撤销，座舱恢复静态比例（见 §3.4） | — | — | 暂缓 |
| Model Y | −0.200 / 0.000 | 轭式方向盘后移 0.183，转向柱加长至 0.443 | 0.566 | 0.106 | 通过 |
| 桑塔纳 2003 | −0.125 / −0.027 | — | 0.534 | 0.030 | 通过 |

靠背 / 头枕按参考驾驶者重做（`solve_seat_frame.py` 解算）：靠背上沿 = 肩线 + 0.10 m，头枕中心 = 头心下方 0.02 m 且在其后；四车靠背高 0.600~0.620 → 0.737~0.742 m（F40 暂缓后保持静态靠背高 0.741 m，不再按肩线解算）。验收：`verify_cockpit_fit.py`（四车 ALL PASS）。

### 2.1 为驾驶员角色做的车内修正（2026-12-26）

角色资产 `assets/characters/driver_casual/` 要在五车中的四车里各摆一个坐姿（`source/characters/driver/source/scripts/poses.py` + `verify_fit.py`；F40 暂缓，不再挂角色）。按 Dr_170 的腿长，30° 踏板角下 H 点到脚坑板需要约 0.99 m；实测 996 只有 0.921、桑塔纳 0.625（实车约 0.90），腿伸不直或塞不进脚坑。另外座椅坐垫偏浅、侧翼夹住髋部。以下修正都在各车 `source/scripts/interior.py`（常量）+ `body.py`（车身凹槽）里，**改完已重建 .blend 并重新导出 GLB**，车辆侧 `verify_cockpit_fit.py` 仍全部通过。

| 车 | 座椅（`SEAT_BACK_DY` / `SEAT_BOLSTER_DX`） | 脚坑（`FOOTWELL_DY` 等） | 仪表台 |
|---|---|---|---|
| 911 GT1 | 0.142 / 0.030 | — | — |
| 996 Turbo | 0.186 / 0.030 | `FOOTWELL_DY = −0.080`（脚坑板前移、地毯延长；前轮拱开孔已挖掉该处壳体，**无需改车身**） | — |
| F40 | —（已撤销，见 §3.4） | 暂缓驾驶员兼容后 `SEAT_BACK_DY / SEAT_BOLSTER_DX / FOOTWELL_DY` 与车身 `_cutter_footwell` 全部删除，座舱恢复静态比例 | — |
| Model Y | 0.191 / 0.030 | — | — |
| 桑塔纳 2003 | 0.157 / 0.030 | `FOOTWELL_DY = −0.360` + 车身 `_cutter_footwell`（1.44×0.36×0.34 @ (0, −0.80, 0.43)）+ `FOOTWELL_TOP = 0.600`（下护板底边抬高，让小腿通过） | `DASH_FACE_DY = −0.100`：仪表台盒深度 260 → 160 mm，中控 / 仪表罩 / 出风口等面板组整体前移 100 mm（原来轮缘嵌在仪表台里） |

车身是"实心闭合壳 + 布尔挖座舱凹槽"，所以脚坑前移必须同时挖踏板箱凹槽，否则部件会埋进实体（996 曾试过加凹槽导致布尔失败，已撤回——该处已被前轮拱开孔覆盖）。

四车最终适配结果（`verify_fit.py`，ALL PASS）：头盔净空 GT1 0.041 / 996 0.034 / Model Y 0.118 / 桑塔纳 0.039；肩→腕 0.448~0.484（上限 0.560）；硬干涉（穿入 > 3 mm）无。F40 驾驶员兼容暂缓，不再验收（见 §3.4）。逐项数据见 [`source/characters/driver/docs/POSES.md`](../characters/driver/docs/POSES.md)。

## 3. 五车审计（2026-12-18 实测）

| 资产 | 尺寸 宽×长×高（m） | 轴距（m） | 零件（Mesh+Curve） | GLB 三角面 | 材质 | 功能集合 | GLB |
|---|---|---|---|---|---|---|---|
| 911 GT1 | 2.071 × 4.899 × 1.271（温室抬高；参考 1.075） | 2.625 | 291（275+16） | 163,994 | 37 | 13 | 4.86 MB / 295 节点 |
| 996 Turbo | 1.952 × 4.483 × 1.275 | 2.360 | 297（276+21） | 184,468 | 35 | 13 | 5.57 MB / 301 节点 |
| F40 | 1.978 × 4.430 × 1.121（六视图参考 1.985 × 4.374 × 1.120） | 2.450 | 316（289+27） | 199,728 | 34 | 13 | 5.96 MB / 322 节点 |
| Model Y | 2.078 × 4.790 × 1.628 | 2.890 | 224（202+22） | 154,450 | 30 | 11 | 4.70 MB / 228 节点 |
| 桑塔纳 2003 | 2.014 × 4.581 × 1.792（高含天线，车顶 1.427） | 2.548 | 263（241+22） | 177,422 | 36 | 11 | 5.16 MB / 267 节点 |

共同项：`METRIC / scale 1.0`、无字体 / 外部库 / 修改器、`STUDIO` 11 对象、每轮 14 件、glTF 导出 0 警告。差异：GT1/996/F40 多 `10_Exhaust` / `11_Rear_Wing` / `13_Rear_Diffuser`；Model Y 与桑塔纳把尾翼 / 排气合并进 `10_Rear_Bumper_And_Diffuser` / `11_Front_Bumper_And_Lip`。

### 3.1 风挡 / 侧窗衔接与格栅（2026-12-26，第二批）

- **风挡 A 柱**：原来 `ws_half_t(y)` 用「世界半宽 xlim ÷ w(y)」并用 `min(0.96x, …)` 截顶，风挡在风挡根部（cowl）一路外扩贴到温室肩部，跟侧窗玻璃重叠（GT1 重叠 434 个采样、A 柱洞口只剩 1 cm；GT1 更是一块固定 `s<0.822` 的矩形）。现在五车统一成 **t 空间梯形** `lerp(WS_T_BASE=0.900, WS_T_TOP, p)`（`WS_T_TOP`：GT1 0.635 / 996 0.655 / F40 0.620 / Model Y 0.745 / 桑塔纳 0.695，按「可见 A 柱 ≥ 60 mm 且玻璃不重叠」解出；F40 这一项在 §3.2 六视图重构中改为 `WS_T_BASE 0.820 / WS_T_TOP 0.580` + 弧形风挡底边 `WS_BASE_SWEEP 0.300`，§3.6 再改为 `WS_T_BASE 0.950` + `WS_BASE_SWEEP 0.170 / WS_BASE_POW 2.4`），GT1 另补 `WS_Y0/WS_Y1` + `ws_half_t()` + `side_rear()`，玻璃 / 饰条 / sunstrip 全部跟随梯形。审计实测可见柱宽 73–77 mm、玻璃重叠 0、洞口被玻璃全覆盖。
- **洞口与饰条**：`canopy_hole` 的洞口边界按格心判定，边界抖动 ±半格（5–10 mm）。原来洞口比饰条线内缩 12–30 mm，抖动后的阶梯边从饰条内侧透出来（透过玻璃能看到锯齿）。现在洞口收到贴近饰条线（t 内缩 0.004 / y 0.008），饰条管加粗（风挡 14–15 mm、侧窗 12 mm、后窗 12–13 mm），玻璃边缘齐到饰条线；Model Y / 桑塔纳风挡玻璃原比洞口小 6–8 mm（y 两端有缝）已补到 ±0.002。顶棚 `canopy_hole_pad()` 把洞口再放大 30 mm，顶棚边藏到蒙皮洞口后面（F40 自 §3.5 起例外：顶棚与蒙皮共用同一开孔，且开孔边界顶点吸附到理想开孔环）。
- **细分**：车身 `nst` GT1 61→97 / 996·F40 71→101 / Model Y·桑塔纳 75→105；温室蒙皮网格 ny×nt 翻倍（GT1 124×116、996·F40 128×116、Model Y 160×124、桑塔纳 152×128；F40 在 §3.2 后甲板修复后拉长到 y 1.650、网格 172×116）。
- **格栅**：新增材质 `Intake_Slat`（深枪灰缎面金属，metallic 0.82 / roughness 0.30 / coat 0.15），前格栅叶片从「跟网面同黑的平面贴片」改成凸起叶片几何（`front_slat()`：圆角截面向外鼓 13 mm、叶片根部贴网面），叶片数 GT1 3+2×2、996 3+2×2、F40 3+2×2、Model Y 1×2（新增）、桑塔纳 3 + 下进气 2；GT1 机盖散热格栅 / 翼子板百叶与侧进气叶片同步改用 `Intake_Slat`，996/F40 发动机盖格栅叶片同样。
- **前格栅穿面（毛刺，F40 / GT1 / 桑塔纳）**：`front_patch()` 是沿世界 −Y 偏移的贴片，法向间隙 = 偏移 × `|n.y|`。三辆车的格栅框顶边都跨过了「前脸转机盖 / 引擎盖前沿」的转折线，顶排射线打到上斜面、网格弦切进车身，渲染成框顶一条锯齿毛刺：
  - **F40**：转折线 x=0 处 z=0.351、x=0.15 处 0.361；原顶边 z=0.366（射线打到机盖，`n.z` 0.87，5 mm 偏移法向只剩 2.4 mm）。改后 Frame `cz 0.282→0.286, rz 0.084→0.058`（z 0.228–0.344，余量 7 mm）、Mesh `rz 0.066→0.044`、Slat z (0.252, 0.286, 0.320)；中网高 168→116 mm。（F40 这一组数值已被 §3.2 六视图重构再次重测取代：Frame 1.000 × 0.144 m @ z 0.158–0.302，顶边余量约 49 mm。）
  - **GT1**：转折线 x=0 处 z=0.300（x 0.15 处 0.314、x 0.36 处 0.346）；原中央框顶边 z=0.340。改后 `cz 0.262→0.238, rz 0.078→0.054`（z 0.184–0.292，余量 8 mm）、Mesh `rz 0.060→0.045`、Slat z (0.211, 0.238, 0.265)；高 156→108 mm。侧进气（L/R Frame/Mesh/Slat）验证为 0 互穿，未动。
  - **桑塔纳**：引擎盖前沿 x=0 处 z=0.660（x 0.20 处 0.678、x 0.345 处 0.700）；原 `Front_Grille_Frame` 顶边 z=0.682。改后 `cz 0.628→0.613, rz 0.054→0.039`（z 0.574–0.652，余量 8 mm）、`Front_Grille_Back` `rz 0.044→0.030`、Slat gz (0.594, 0.613, 0.632)；高 108→78 mm。
  - 复检：用「剔除面积 < 1e-9 的退化三角 + `intersect_ray_tri` 精确线段-三角形验证」重审（`BVHTree.overlap` 单独会被车身上的零面积折叠面误报：GT1 右侧框的 10 对 / 侧进气的负 clearance 均为假信号），三车格栅 Frame / Mesh / Slat / 车牌 对 `Body_Shell` 全部 **0 互穿**。`front_patch` 算法未动，缩后的高度反而更接近各自 Cycles 参考渲染。

### 3.2 F40 六视图重构（2026-12-26）

按参考六视图（标注 4.374 × 1.985 × 1.120 m、轴距 2.450 m、轮距 1.591 / 1.606 m）重做 F40 的形状与比例，其余四车未动。

- **参考图各视图互不自洽**：轮胎画大约 19%、前视比顶视宽约 0.1 m、后视窗高 0.2 m 与侧视的快背线矛盾、顶视的 y 比例与 x 不同。取舍是「标注数字定尺寸、形状逐视图取最大公约数」：尺寸取 4.374 / 1.985 / 1.120，侧视轮廓逐点对齐（参考像素标定后，模型侧视顶部轮廓与参考差 ≤ ±1.2 cm）。
- **轴距 / 轮轴**：前轴 −1.230 → −1.143、后轴 +1.220 → +1.307（按参考图的轮轴位置）；轮胎半径 0.322 / 0.333 与轮拱半径 0.352 / 0.366 保留。
- **车顶 / 后窗**：`CANOPY_TABLE` 冠线按参考压回 1.120 m（风挡段整体抬高约 0.02 m 后接 1.120 顶）；删 `rear_glass_halft()`，后窗改为环绕后柱的宽玻璃，发动机百叶格栅从后甲板移进后窗玻璃下方（新 `canopy_patch()`），后甲板恢复红色实体。后窗 / 后甲板的具体几何见下一条（后甲板与后窗衔接修复，最终值：`REAR_GLASS_Y1 1.440`、圆角 0.105、百叶 y 0.580 → 1.340 共 19 片）。
- **尾部**：`BODY_TABLE` 尾部加宽（y 1.750: 0.935 → 0.938、1.900: 0.906 → 0.935、2.050: 0.866 → 0.905、2.187: 0.816 → 0.870）；尾翼删掉 2 根立柱 + 2 个脚座（`RearWing_Upright_L/R`、`RearWing_Foot_L/R`，共 4 件），改由两块端板支撑（端板 0.536 × 0.284 m，前缘 y 1.66 起）；尾灯面板 / 四圆尾灯（外琥珀 r 0.076、内红 r 0.060）/ 倒车灯 / 中置三出排气（x −0.10 / 0 / +0.10）/ 扩散器按参考重排，尾部零件名称与材质约定不变。
- **前脸**：鼻锥截面公式重写（`z_hi = max(zs − 0.040, zsil + 0.010)`、`dd = z_hi − zsil`，各控制点按 `0.30 / 0.58 / 1.00 dd` 比例取高），修掉旧公式在鼻底折进底面的问题（修前壳最低 z=0.045，修后 ≥ 0.070）；**用 `max(z, zfl)` 夹取的做法会破坏布尔差集（壳只剩 884 面），不要用**。头灯改为机盖斜面贴合矩形双单元（`HL_CX/CY = 0.690 / −1.885`、16° 斜切，Low / High 两个方形单元）；温室玻璃同步按参考重排：风挡 `WS_Y0/WS_Y1 = −0.900 / −0.060`、`WS_T_BASE 0.820`、`WS_T_TOP 0.580`、弧形底边 `WS_BASE_SWEEP 0.300`（新 `ws_base_y()` / `ws_in()`；其中 `WS_T_BASE` 与底边参数已由 §3.6 的下角修正再定为 `0.950` / `0.170` / 幂 `2.4`），侧窗前缘 `SIDE_FRONT_PTS` 与后缘 `SIDE_REAR = (0.800, 0.480)` 重解；实测风挡玻璃与侧窗玻璃 0 重叠、可见 A 柱最窄 68 mm（y=−0.18，§3.6 后为 57 mm）、洞口全部被玻璃盖住；格栅、侧标、前唇、前牌照重定位；新增机盖三角 NACA 通风口（`HoodVent_L/R`）与侧腰线饰条（`SideMolding_L/R`）；门缝重写为直前缝 + 弧后缝 + z=0.225 底缝；后视镜加大。（机盖三角 NACA 通风口 `HoodVent_L/R` 与侧腰线饰条 `SideMolding_L/R` 在 §3.7 被取代 / 删除：机盖改为车壳实切凹槽 + 横条，侧进气 `SideIntake*` 与腰线饰条全部移除。）
- **贴片互穿**：新格栅框（1.000 × 0.144 m）的圆角下缘在鼻锥平面圆角（|x| > 0.45 处表面后卷）被壳弦切埋入 0.8 mm，渲染出红色小三角；把中央格栅框 / 网 / 叶片整体外移 3 mm（offset 0.005 / 0.009 / base 0.011 → 0.008 / 0.012 / base 0.014）后 0 互穿。全部新外饰件（格栅、头灯、通风口、侧标、饰条、侧进气、尾板、牌照、百叶、尾翼）对 `Body_Shell` 精确求交 0 互穿。
- **座舱**：§3.2 当时改由座舱整体下移保人体工学（`SEAT_DZ` −0.070 → 0、`CARPET_TOP` 0.172 → 0.093、方向盘轮心 z 0.650 → 0.568、仪表台原位），并重导了 `driver_f40.glb` / `poses.json`；**该方案已被 §3.4「驾驶员兼容暂缓」整体撤销**，现座舱为静态比例（无驾驶者妥协）。
- **悬挂**：最低点变成底盘护板底 0.063 m，`scripts/game/car_specs.gd` F40 `ride_height` 0.035 → 0.040（落地余量 +0.9 → +9.0 mm，静止离地 103 mm），`make test-suspension` ALL PASS。
- **结果**：**316 零件（289 + 27）**、**182,540** 三角面（清单口径，曲线转网格后合计 **199,728**）、34 材质；GLB **5.96 MB / 199,728 三角面 / 316 网格 / 322 节点**（§3.2 当时为 318 / 182,912 / 200,100 / 5.94 MB，经 §3.4 撤销驾驶员妥协、§3.5 风挡修复、§3.6 下角修正、§3.7 机盖风口与车门切分后重测）；`test-carmodel`、`test-suspension`、全量 `NO_SHOTS=1 make test` 全部通过；`make gaps` 无变化（F40 0.0275 / 0.0325）。

### 3.3 F40 后甲板与后窗衔接修复（2026-12-26 追加）

用户反馈「车后盖看着很奇怪，有一块拱起来了，跟后玻璃窗没有衔接上」。原因是 §3.2 为了让侧视轮廓对上参考快背线，把车壳后甲板抬成 y≈1.0 处的宽圆顶（`BODY_TABLE` y 1.000: zc/zf = 0.996 / 1.000，顶 z 1.000），它比温室本身（当时后窗只到 y 0.974、冠线 0.990）还高，从侧面/后 3/4 看就是一块跟玻璃不相干的红色鼓包，还把玻璃后缘埋掉。

改为「快背由温室承担、车壳退到玻璃边线以下」：

- **温室延长成整段快背**：`CANOPY_TABLE` 由 20 行（y −0.920 → 1.000）扩到 26 行（→ 1.650），尾段落点（y: zt）0.930: 1.036、1.000: 1.017、1.100: 0.994、1.200: 0.967、1.300: 0.937、1.400: 0.910、1.480: 0.888、1.530: 0.874、1.570: 0.856，随后 1.600: 0.830 / 1.630: 0.790 / 1.650: 0.760 陡插进车壳平甲板（0.84）——尾端留一个干净的「快背收进甲板」的唇边而不是两层几乎相切的面（后者会互相穿插出条纹）。蒙皮网格 `ny 128 → 172`、y 范围 −0.920 → 1.650（格距仍约 15 mm），`canopy_normal` 上限 0.999 → 1.649。
- **后窗延伸到甲板**：`REAR_GLASS_Y1 0.974 → 1.440`，新增圆角后缘 `rear_glass_y1(t) = 1.440 − 0.105·(|t|/0.86)^4`（t=±0.86 处收到 y 1.335）；`rear_win_in()` / `canopy_hole()` / `rear_fn()`（nv 22 → 40）/ `RearWindow_Trim`（后缘沿 `rear_glass_y1(t)+0.006` 走、两侧边 t=±0.870 从 `rear_glass_y0(T)−0.006` 拉到 `rear_glass_y1(T)+0.006`）同步改写。
- **发动机百叶随玻璃延长**：`EngineLid_Grille_Frame` y 0.580 → 1.340（t ±0.720，nv 30）、`Mesh` 0.600 → 1.320（t ±0.690）、`Slat` 9 → 19 片（`cy = 0.626 + k·0.0370`，末片 1.292，密度不变）。
- **车壳后甲板降到玻璃边线以下**：`BODY_TABLE` 后段改为单调的肩台（不再有自己的鼓包），`zc/zf`：0.850: 0.880/0.888、0.900: 0.890/0.897、0.950: 0.892/0.899、1.000: 0.890/0.897、1.050: 0.886/0.893、1.150: 0.876/0.883、1.307: 0.862/0.869、1.450: 0.844/0.850（1.600 / 1.750+ 保持 0.840/0.846、0.836/0.840）。玻璃边线（t=±0.86）全程比甲板高 22–60 mm，温室在甲板外侧只剩约 3.5–5.3 cm 的红色窗框带，甲板再向外滚到肩线（zs 0.80–0.82 不动）。中途试过「甲板在 y 0.90 起一个 0.95 的脊」，从侧视看它在 C 柱根部与温室侧壁相交冒出一个尖角折痕，已改成上面这条无脊的单调肩台。
- **轮廓校核**：侧视顶部轮廓与参考六视图差 0.50–1.60 m 段收进 ±9 mm（0.90: +5、1.00: +5、1.30: +9、1.50: +6 mm；修复前 0.90–1.50 为 −8…−12 mm），0.45–0.50 段不变。
- **互穿复检**：`RearWindow_Glass` 对 `Body_Shell` 由 18 对相交 → **0 对**；全部 19 片百叶 / 格栅框网 / 尾翼对 `Body_Shell` 仍 0 互穿；`make gaps` 无变化，`verify_cockpit_fit.py` / `verify_fit.py` ALL PASS（座舱与人体工学未受影响），`test-carmodel`（f40 45 → 40 节点、lamps 14 → 9）、`test-suspension`、全量 `NO_SHOTS=1 make test` 通过，`make solids` F40 318 网格 / 94 open（`Door_Seam`、`Rubber_Trim` 加入全局开面材质表）。

### 3.4 F40 驾驶员兼容暂缓（2026-12-26 追加）

检查 §3.2 / §3.3 重构结果里残留的「驾驶员妥协效果」后，决定**暂时放弃 F40 驾驶员兼容（后期重做）**：撤掉只为塞进参考驾驶者 Dr_170 而做的建模妥协，座舱按六视图形体（车高 1.120 m）下的静态比例重建。

- **撤掉的建模妥协**：`source/vehicles/f40/source/scripts/interior.py` 删除 `SEAT_DY / SEAT_DZ / FLOOR_DZ / SEAT_BACK_DY / SEAT_BOLSTER_DX / FOOTWELL_DY` 常量与 `build_shifted_seat` / `build_lowered_floor`：座椅中心回 ±0.330、坐垫恢复 0.096 m 厚（坐垫顶 0.238 m，绕 X −4°）、导轨 0.032 m（z 0.109）、靠背高 0.741 m / 倾角 13° / 靠背顶 0.903 m、头枕顶 1.099 m；方向盘轮心回 (0.330, −0.235, 0.610)（轮圈外缘 z 0.433–0.787，不再挡仪表）；传动隧道 / 中控台 / 挡板 / 挡杆套 / 杆 / 球头 / 手刹同步回抬（z 0.158 / 0.188 / 0.286 / 0.306 / 0.373 / 0.450 / 0.288），门板扶手 0.470 / 拉手 0.545 / 顶条 0.752；仪表台、仪表、后隔板、地毯宽度 1.24 × 1.50 m 不动。`body.py` 删除 `_cutter_footwell`，`_cutter_cockpit` 由 1.28 × 1.535 m 收回 1.28 × 1.450 m @ (0, −0.050, 0.735)（槽底仍 0.085）。
- **游戏侧停用**：删除 `assets/characters/driver_casual/driver_f40.glb` 与 `.import`；`poses.json` 移出 F40（由 `export_driver.py` 重写）；`scripts/game/car_specs.gd` F40 `driver` 置空（`CarDriver.build("")` 返回 null，`session.gd` 各分支已判空），`cockpit_eye` 由 (0, 0.01, 0) 改为 (0, 0.10, 0)（眼点基准 0.953 → 1.053，低于顶棚内衬 ~1.10、高于轮缘 0.787）；`tools/test_carmodel.gd` 对空路径不再失败，输出 `driver skipped (deferred)` 并跳过驾驶员检查（§7/§8）。
- **工具 / 验收范围收窄**：`source/characters/driver/source/scripts/poses.py` 把 F40 从 `CARS` 移到 `DEFERRED`（`verify_fit.py` / `export_driver.py` / `verify_glb.py` / `render_cockpit_fit.py` 默认只处理四车），`verify_fit.py` 删除 F40 的 `HEADROOM_MIN = 0.015` 特例；`source/vehicles/tools/verify_cockpit_fit.py` 同样把 F40 移出 `CARS`、加 `DEFERRED` 并删除净空特例；`solve_cockpit_fit.py` / `solve_seat_frame.py` / `dump_cockpit_table.py` 注释掉 F40 条目；`render_cockpit.py` 新增 `--roof-clearance`（默认 0.065），对不参与驾驶者解算的车把参考眼位钳到车顶下方（F40：z 1.084 → 1.052，相机 (0.330, 0.206, 1.052)），其余四车不触发。
- **重建与重导**：`.blend`（333 对象含影棚）、清单（`docs/PARTS_MANIFEST.md` / `parts_manifest.csv`：**316 零件 / 182,540 三角面**，Body_Shell 28,676 → 28,148 → 27,818）、5 张渲染（01–04 96-sample + 座舱视角 05）、联系表 `00_contact_sheet.jpg`、GLB（**5.96 MB / 316 网格 / 199,728 三角面 / 322 节点 / 34 材质**）、`driver.glb` + 四车坐姿 GLB + `poses.json` 全部重出，缩略图 `generated/ui/car_f40.png` 重渲（以上为 §3.4 撤销驾驶员妥协、§3.5 风挡修复、§3.6 下角修正与 §3.7 机盖风口 / 车门切分后的最终数字）。
- **门禁**：`verify_cockpit_fit.py`（四车 ALL PASS）、`verify_fit.py`（四车 ALL PASS）、`verify_glb.py`（`driver.glb` + 四车 PASS）、`test-carmodel`（f40 55 → 50 节点、lamps 14 → 9、driver skipped、doors ok）、`test-camera` / `test-suspension` / `test-paint` / `test-minimap` / `test-dial` / `test-audio` / `test-map-all`（四图 0 failures）/ `test-tracks` / `NO_SHOTS=1 test-auto` 全部通过；`make gaps` 无变化（F40 0.0275 / 0.0325），`make solids` F40 316 网格 / 83 open（§3.5 后 `Windshield_Trim` 闭合、`Rubber_Trim` 退出开面材质，§3.7 后 `Door_Seam` 也闭合，开面材质 14 → 13）。

### 3.5 F40 风挡饰条与开孔边界修复（2026-12-26 追加）

用户反馈「车内视角玻璃上怎么有一根杆子」「车前面的玻璃下面不对，怎么斜着往上切」：

- **玻璃上的横杆**：`body.py` 的 `Windshield_Trim` 点列第三段误把风挡底边又写了一遍（本意是左右 A 柱两条边），`cyclic=True` 闭合时从风挡上沿 `-WS_T_TOP` 直接连到对侧底角 `+WS_T_BASE`，变成一根悬空对角弦斜穿整块玻璃——车内相机正对成一根粗杆，车外透过玻璃也能看到。改为完整闭合四边：底边（`ws_base_y(t)`）→ +t 侧 A 柱（底角 `(yb, WS_T_BASE)` → 上沿角 `(WS_Y1 + 0.008, WS_T_TOP)`）→ 上沿 → -t 侧 A 柱；统一玻璃外侧 +6 mm、半径 13 mm，跳过首尾重复点避免退化段。
- **玻璃下沿斜切锯齿**：温室蒙皮按格心挖孔，斜边（A 柱两侧边、`ws_base_y()` 的弧形底边角、侧窗前缘）露出约 15 mm 的红漆锯齿（车外透过玻璃、车内视角都可见，原饰条又缺 A 柱两边压不住）。`build_canopy` 新增 `_canopy_opening_loops()`（风挡 / 左右侧窗 / 后窗的理想开孔边界环，边距与 `canopy_hole()` 一致），把同时邻接「保留格」与「挖掉格」的网格顶点吸附到最近的环点再算 `canopy_point()`：保留格共用这批顶点，网格仍水密，开孔边缘变成沿理想曲线的干净折线，不再有锯齿；吸附后若 4 角重合/共线则退化为三角或跳过。
- **顶棚**：`Canopy_Headliner` 改用与蒙皮相同的 `canopy_hole()` 和同一批吸附顶点，删除 `canopy_hole_pad()`（原洞口放大 30 mm 会在窗框内侧露出一圈红漆蒙皮背面，从座舱看也是锯齿边；其余四车仍保留该函数）。
- **结果 / 门禁**：318 零件 / 184,856 三角面（清单口径，曲线转网格后合计 **202,044**；`Canopy_RoofAndPillars` 15,032 → 14,652、`Canopy_Headliner` +2,120 面、`Windshield_Trim` 点列 57 → 72 点 +256 三角面）；GLB **5.99 MB / 202,044 三角面 / 322 节点 / 34 材质**；`.blend`、清单、4 张 96-sample 渲染、座舱视角 05、联系表、`generated/ui/car_f40.png` 重出；`verify_cockpit_fit.py` / `verify_fit.py` 四车 ALL PASS、`test-carmodel`（f40 45 → 40 节点、lamps 9、driver skipped）、`test-camera` / `test-suspension` / `test-paint` / `test-minimap` / `test-dial` / `test-audio` / `test-map-all`（四图 0 failures）/ `test-tracks` / `NO_SHOTS=1 test-auto` 全部通过；`make gaps` 不变（F40 27.5 / 32.5 mm），`make solids` F40 318 网格 / open 94 → **93**、`Rubber_Trim` 退出 F40 开面材质（`Windshield_Trim` 闭合后成为封闭管）。

### 3.6 F40 风挡下沿左右下角修正（2026-12-27 追加）

用户反馈「前玻璃左右下角不对，故意少了一块玻璃，看设计图不是这样的」：

- **定位**：修完 §3.5 的饰条与锯齿后，风挡开孔下沿仍是 `ws_base_y(t) = −0.900 + 0.300·(|t|/0.820)^3.2`——底边在左右下角向后掠 0.30 m，且高次幂让角部曲线很陡。正视下沿高度从中心 z 0.784 一路抬到角部 z 0.879（+9.5 cm），角部落在 (±0.560, −0.600, 0.879)；从车外 3/4 看，角部与风挡底边饰条之间就是一大块红漆前围，像玻璃在角上被切掉一块。对照设计图正视图逐列量得风挡下沿（含黑色胶条）在 |x| = 0…0.62 m 内几乎水平：中心 z 0.774、|x| 0.31 → 0.768、|x| 0.56 → 0.758，且玻璃底边一直延伸到 |x| ≈ 0.62。
- **改法（`body.py`）**：`WS_T_BASE 0.820 → 0.950`（底边加宽，角部 x 0.560 → 0.615）、`WS_BASE_SWEEP 0.300 → 0.170`（后掠减到 0.17 m）、新增 `WS_BASE_POW = 2.4` 替代原硬编码 3.2（底边更平），`WS_Y0 = −0.900`、`WS_Y1 = −0.060`、`WS_T_TOP = 0.580` 与侧窗 `SIDE_FRONT_PTS` / `SIDE_REAR` 不动。改后角部为 (±0.615, −0.730, 0.810)：前视下沿 0.784 → 0.810（仅 +2.6 cm），角部内角 128° → 101°。
- **联动**：风挡开孔（`ws_in` / `ws_half_t` / `canopy_hole`）、`_canopy_opening_loops()` 开孔环、蒙皮/顶棚顶点吸附、`Windshield_Trim` 四边循环、`Windshield_Glass` 网格全部由这几个函数派生，自动跟随；可见 A 柱宽（风挡侧边到侧窗前缘）68–115 mm → **57–78 mm**（y −0.18…−0.56，仍 ≥ 57 mm 且风挡/侧窗玻璃 0 重叠），`Windshield_Glass` 尺寸 1.122 × 0.839 × 0.324 → **1.233 × 0.839 × 0.324**。`details.py` 雨刷片改为按 `ws_base_y(t) + 0.036 / 0.034 / 0.030`（t = ±0.50 / ±0.34 / ±0.12）贴在新底边上方（原来压在旧底边线上，会与新饰条管重叠）；雨刷臂枢轴与枢轴座不动（仍在风挡底边前方的蒙皮上，y = −0.876）。
- **结果 / 门禁**：318 零件 / **182,912** 三角面（清单口径，曲线转网格后合计 **200,100**；`Canopy_RoofAndPillars` 与 `Canopy_Headliner` 各 13,680）；GLB **5.94 MB（6,229,932 B）/ 200,100 三角面 / 318 网格 / 322 节点 / 34 材质**；`.blend`、清单、4 张 96-sample 渲染、座舱视角 05、联系表、`generated/ui/car_f40.png` 重出；`verify_cockpit_fit.py` / `verify_fit.py` 四车 ALL PASS、`verify_glb.py` PASS、`test_carmodel`（f40 45 → 40 节点、lamps 14 → 9、driver skipped）、`test_camera` / `test_suspension` / `test_paint` / `test_minimap` / `test_dial` / `test_audio` / `test_model_map`（四图 0 failures）/ `verify_tracks`（0 failures）/ `NO_SHOTS=1 test-auto` 全部通过；`make gaps` 不变（F40 27.5 / 32.5 mm），`make solids` F40 318 网格 / open 93 不变。

### 3.7 F40 机盖风口、侧饰件与可开关车门（2026-12-27 追加）

用户反馈三条：①「前盖的两个三角能做成通风口吗，凹陷进去的几个横条」②「侧面去掉中间的横线和两个三角，保留车门线」③「车门线是否能改成车门零件可以开门关门」（范围确认为**资产零件 + 游戏内按键开关**）。

- **机盖风口改实切凹槽 + 横条**：原 `HoodVent_L/R` 是贴在机盖上的暗色三角贴片。改为 `build_body_shell` 在材质重置成只剩 `Paint_RossoCorsa` 之后用精确布尔（`lib.py::apply_boolean(..., operation="DIFFERENCE", material_mode="TRANSFER")`，切面继承 `Intake_Dark`）切出两个 26 mm 深的三角凹槽：`HOOD_VENT_XC 0.310`、`HOOD_VENT_Y0 / Y1 −1.440 / −1.585`、`HOOD_VENT_HW 0.050`、`HOOD_VENT_DEPTH 0.026`，槽底按机盖斜面 `hood_vent_floor_z(x,y) = 0.6982 + 0.311·(y+1.440) + 0.037·(|x|−0.310) − 0.026`；`details.build_hood_vents` 在槽底放 4 根横向 `Intake_Slat` 格栅条 `HoodVent_xx_Slat_1..4`（u = 12 / 34 / 56 / 78 % → y −1.457 / −1.489 / −1.521 / −1.553，半长 `0.050·(1−u) − 1 mm`，截面 7 × 28 mm、倒角 2.5 mm；条顶低于机盖面 4 mm、条底埋入槽底 6 mm）。`lib.py` 新增 `apply_boolean` 与 `normalize_materials`（去掉未用 / 重复材质槽并按原槽顺序重排 `material_index`；车漆始终留在槽 0，`test_paint` 的「`Body_Shell` 表面 0 是 Paint_」契约不受影响）。
- **侧面去饰件**：`details.py` 删除 `SideIntake_L/R_Frame / _Mesh`、`SideIntakeLower_L/R_Frame / _Mesh`（8 件）与腰线饰条 `SideMolding_L/R`（2 件），共 −10 件；侧裙 `SideSkirt_L/R`、后轮前 4 条竖百叶、门缝 / 把手 / 油箱盖保留。`Door_Seam` 也因此在此时退出 F40 开面材质——它原来的单面贴片只剩门缝 / 机盖缝 / 油箱盖缝这些封闭管。
- **车门改成可开合零件**：`body.py` 新增门洞常量 `DOOR_Y_FRONT = −0.650`、`DOOR_Z_BOT = 0.225`、`DOOR_Z_TOP = 0.744`、`DOOR_REAR_CURVE`（10 点后缘弧，末点 z 0.225）与 `door_outline_yz()`，门缝曲线与门板共用同一轮廓。`build_doors(M, bvh)` 每侧：在 (y −0.650, z 0.480) 处射线取外皮 x（0.9482）建铰链空物体 `Door_L/R_Hinge`（(±0.9482, −0.650, 0.480)，无旋转）；把「切门前的车壳副本」与沿 X 的轮廓棱柱（x 0.700…1.150）求交（`INTERSECT` + `TRANSFER` `Trim_Black`）得到门板 `Door_L / Door_R`（0.256 × 1.150 × 0.519 m，外侧保留车漆、切边与内侧面 `Trim_Black`），挂到铰链下（`matrix_parent_inverse = I`、子级 location = 世界位置 − 铰链位置，世界位置不变）；再对 `Body_Shell` 做 `DIFFERENCE` 切门洞（内壁 `Trim_Black`；x 0.700 处是一整面深色内壁，刻意不切穿到座舱，避开内饰门板 / 地板）。`DoorSeam_xx_Front / Rear / Bottom` 与 `DoorHandle_xx` 通过 `to_hinge()` 挂到铰链下随门转动；`build_bvh()` 改为 `BVHTree.FromPolygons` 快照并在 `build_doors` 之前建立（门洞切开后细节贴片仍按合拢外表面取 x）。
- **游戏侧**：`scripts/core/car_model.gd` 的 `_collect_merge_groups(..., keep)` 对名字 `Door_*_Hinge` 的节点整棵子树保持独立（其余四车没有这种节点，节点数不受影响），`build()` 返回字典新增 `doors = _collect_doors(scene_root)`；新增 `scripts/game/car_doors.gd`（`CarDoors`：两扇门在父空间绕竖直轴旋转，左门 −62° / 右门 +62°，190°/s 平滑开合）；`session.gd` 接入新可改键动作 `doors`（`key_bindings.gd`，默认 **F**）并在 `_process` 推进，`locales/{en,zh_CN,ja}.json` 加 `toast.doors_open / closed` 与 `keys.action.doors`；`tools/test_carmodel.gd` 新增 §2b 车门门禁（合并后铰链 / 门板 / 把手 / 门缝都在铰链下、`CarDoors` 开满 fraction 1 且门板 AABB 位移 ≥ 0.05 m、关回 fraction 0 且 AABB 回原位）。其余四车 `CarDoors.available()` 为 false、按键不响。`interior.py` 门板（`Interior_DoorCard_*`）保持静态不随门移动。
- **结果 / 门禁**：**316 零件（289 Mesh + 27 Curve）+ 6 Empty（4 轮组枢轴 + 2 车门铰链）= 322 对象**；清单 **182,540** 三角面（MESH 121,082 顶点 / 88,947 面；`Body_Shell` 28,148 → 27,818、`Door_L` 658 / `Door_R` 668 三角、8 根横条各 108），曲线 17,188，合计 **199,728**；GLB **5.96 MB（6,250,496 B）/ 199,728 三角面 / 316 网格 / 322 节点 / 34 材质 / 152,353 顶点**；`.blend`（333 对象含影棚）、清单、4 张 96-sample 渲染、座舱视角 05、联系表、`generated/ui/car_f40.png` 重出；`test-carmodel`（f40 55 → 50 节点、lamps 14 → 9、driver skipped、`doors ok`）、`test-camera` / `test-suspension` / `test-paint` / `test-minimap` / `test-dial` / `test-audio` / `test_model_map`（四图 0 failures）/ `verify_tracks`（0 failures）/ `NO_SHOTS=1 test-auto`（`RESULT: ALL PASSED`）全部通过，四车 `verify_cockpit_fit` / `verify_fit` / `verify_glb` ALL PASS；`make gaps` 不变（F40 27.5 / 32.5 mm）；`make solids` F40 316 网格 / open 93 → **83**、开面材质 14 → **13**（`Door_Seam` 进入全局 `solid_materials`）。

## 4. 已知限制

- 全部车型**无 UV / LOD / 骨骼动画 / 碰撞体**；程序化连线材质导出前要扁平化。
- 五车内饰**未建踏板区**。
- **F40 驾驶员兼容暂缓（后期重做）**：游戏内 F40 不挂驾驶员角色、不参与人体工学验收；座舱按静态比例布置（详见 §3.4 与 [`f40/README.md`](f40/README.md)「座舱比例」）。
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
