# 车辆资产统一规范与五车审计对照

所属项目：**reNFS** ｜ 适用目录：`source/vehicles/<asset>/`

本文件是五台重建车辆（911 GT1、996 Turbo、F40、Model Y、桑塔纳 2003）的**跨车统一规范**与最近一次实测审计记录（2026-12-18，Blender 5.3.1 / macOS Apple M4）。各车细节仍以各自 `README.md` 与 `docs/` 为准。

---

## 1. 统一约定（五车全部遵守）

### 1.1 世界比例与坐标（五车一致）
- 单位：1 Blender unit = 1 米，`METRIC`，`scale_length = 1.0`；全部为**真实 1:1 比例**（按公开尺寸/参考赛车包围盒校准，非缩放模型）。
- 朝向：**+X = 车左（L），−X = 车右（R），−Y = 车头，+Z = 上**（Blender 标准正面朝 −Y）。
- 原点：世界 (0, 0, 0) 位于车长中部、**地面 Z = 0**；四轮落地，轮胎最低点 Z = 0.000（无陷地/悬空）。
- 宽不含后视镜时等于公开车宽；`README.md` 与 `docs/README_GAME_ASSET.md` 中的“总尺寸”均注明是否含后视镜/天线/尾翼。
- 不在资产间共用场景，每车独立 `.blend`；引擎侧统一按 1 unit = 1 m 导入。

### 1.2 目录骨架与命名
```
source/vehicles/<asset>/
├── README.md                     一页索引与资产参数
├── source/<Car>.blend            主工程（含 STUDIO 与 4 机位）
├── source/scripts/               build_<car>.py 入口 + lib/studio/materials/body/details/wheels/interior 等模块
├── renders/00_contact_sheet.jpg  四视图联系表 3200×1676
├── renders/01..04_*.png          4 张 96-sample 验证渲染 1600×1000
├── renders/05_interior_driver_view.png  驾驶员视角渲染 1600×1000
├── docs/README_GAME_ASSET.md     引擎接入说明 + 材质表 + 导出脚本
├── docs/PARTS_MANIFEST.md / .csv 逐对象零件清单
├── exports/README.md            导出产物说明（FBX/GLB 可随时重生成）
└── preview/                     调试小图（.gitignore 忽略，不入库）
```
`source/vehicles/tools/` 另放跨车的人工工具脚本（驾驶位人体工学解算/验收、座舱渲染、联系表，见 [`tools/README.md`](tools/README.md)）。
- 源文件：`Porsche_911_GT1.blend`、`Porsche_996_Turbo.blend`、`Ferrari_F40.blend`、`Tesla_Model_Y.blend`、`Volkswagen_Santana_2003.blend`。
- 入口脚本：`build_gt1.py`、`build_996.py`、`build_f40.py`、`build_model_y.py`、`build_santana.py`；env 前缀分别为 `GT1_*`、`NFS996_*`、`F40_*`、`MY_*`、`SAN_*`（`*_STAGE=preview|full`、`*_RENDER=1`、`*_SAMPLES=96`）。
- 导出名：`GT1_game.fbx/glb`、`996_game.*`、`F40_game.*`、`ModelY_game.*`、`Santana_game.*`（`<asset>_game` 约定，GT1/996/F40/ModelY 沿用早期命名）。

### 1.3 场景与影棚（五车一致）
- 每车一个根集合（`GT1_Porsche_911`、`Porsche_996_Turbo`、`Ferrari_F40`、`Tesla_Model_Y`、`Santana_2003`）+ 功能子集合。
- 共同前缀：`01_Body_Shell`、`02_Glazing`、`03_Trim_And_Seals`、`04_*`、`05_Lighting`、`06_Mirrors`、`07_Wheels`（含 `Wheel_FL/FR/RL/RR` 四个子集合）、`08_Interior`、`09_Chassis_And_Undertray`。
- `STUDIO` 集合固定 **11 个对象**：`STUDIO_Cyclorama` + 6 盏柔光箱/灯条 + 4 个相机 `CAM_01_Front34`（85 mm）、`CAM_02_Rear34`（85 mm）、`CAM_03_SideOrtho`、`CAM_04_TopOrtho`。导出前必须删除/排除。
- 渲染：Cycles（Apple M4 走 Metal GPU），**96 samples + OIDN**，AgX Medium High Contrast，曝光 −0.05；渲染输出 1600×1000（侧/顶正交机位为 1800×760 / 1800×1000 并贴进 3200×1676 联系表）。
- 每车 `Body_Shell` 与 `Canopy_RoofAndPillars` 成对（2 件车身壳）；`09_Chassis_And_Undertray` 统一 11 件（底盘护板 + 左右纵梁 + 4 轮舱衬板 + 4 轮舱背板）。

### 1.4 轮组规范（五车一致）
- 每轮一个空物体 `Wheel_FL/FR/RL/RR_Root`（位于轮心，旋转/缩放为单位值）+ **14 个网格件**父级挂接；全车 4 轮共 56 网格 + 4 Empty。
- 标准 14 件命名：`Tire`、`SidewallBead_I`、`SidewallBead_O`、`RimBarrel`、`RimBarrel_Back`、`RimLip`、`Spokes`、`Hub`、`CenterCap`（空白无标）、`LugBolts`（5 颗）、`BrakeDisc`、`BrakeDisc_Drilled`、`BrakeHat`、`BrakeCaliper`。
- **唯一例外**：GT1 为赛车中心锁结构，`CenterLockNut` + `CenterLockCap` 替换 `CenterCap` + `LugBolts`（仍为 14 件）。
- 滚动自转绕 Root 局部 X 轴；`BrakeCaliper` 需拆出旋转子树（各车 `README_GAME_ASSET.md` 第 4 节均有说明）。

### 1.5 材质与无品牌标识
- 全部为程序化 Principled BSDF，无外部贴图、无外部库、无字体对象（`FONT = 0`）、无修改器、无 UV；每车额外 1 个 `Studio_Cyclorama` 仅属影棚，模型材质全部被使用。
- 共享材质词汇：`Trim_Black_Plastic`、`Intake_Dark`、`Rubber_Trim`、`Door_Seam`、`Glass_Windscreen`、`Glass_Tinted_Auto`、`Mirror_Glass`、`Headlight_*`、`TailLight_*`、`Tire_Rubber`、`Rim_*`、`Chrome_Polished`、`Brake_Disc_Steel`、`Brake_Hat`、`Brake_Caliper_*`、`Interior_*`；车漆按车命名：`Paint_RossoCorsa`（F40 红）、`Paint_SpeedYellow`（GT1 黄）、`Paint_LapisBlue_Metallic`（996 青金石蓝）、`Paint_MidnightSilver_Metallic`（Model Y 冷光银）、`Paint_MagicBlack_Metallic`（桑塔纳 魔力黑）。
- **无品牌标识强制约定**：无车标/徽标、无厂商/型号字样、无车牌文字、轮心盖空白、机盖/尾门光面；已写入每车 `README.md`、`docs/README_GAME_ASSET.md`、`docs/PARTS_MANIFEST.md`。
- 约 8 个材质带 Object 坐标程序化连线（车漆 Roughness/Normal、黑塑料 Roughness/Normal、刹车盘、底盘/轮胎/内饰凹凸）；导出前需扁平化或烘焙，见各车 `README_GAME_ASSET.md` 第 5.5 节。

### 1.6 导出规范（五车一致，均已实测）
1. 删除 `STUDIO`；
2. CURVE → MESH；
3. 全部对象 Apply Rotation & Scale（保留 Location，轮心不动）；
4. 如需贴图：Smart UV Project（angle_limit 1.15 rad，island_margin 0.02）；
5. 断开 Base Color / Roughness / Normal 程序化连线；
6. FBX（`object_types={'EMPTY','MESH'}`、`axis_forward='-Z'`、`axis_up='Y'`、`FBX_SCALE_ALL`）+ GLB（`export_yup=True`、`export_apply=True`、`export_materials='EXPORT'`）。
- 各车 `README_GAME_ASSET.md` 第 7.2 节脚本可一键重跑，FBX/GLB 实测大小与节点/材质/三角面数记录在 `exports/README.md` 与本文件第 2 节。

---

## 2. 驾驶位人体工学（五车统一）

五车内饰最初是程序化摆放的：仪表台/方向盘按车身壳体定位、座椅按中控台定位，两边从未做过人体工学联调。结果是驾驶位**够不着方向盘、头盔穿顶棚**。2026-12-22 起，驾驶位统一按参考驾驶者反解。

### 2.1 参考驾驶者（`source/vehicles/tools/ergonomics.py` 的 `DRIVER`）

Dr_170：170 cm 驾乘者 + **低矮车用短盔**（真全盔高 0.08 m，五车里至少三台塞不下）。

| 部位 | 数值 |
|---|---|
| 坐垫上表面 → 头盔顶 | 0.90 m |
| H 点（髋关节） | 坐垫面上方 0.08 m，纵向取坐垫后缘前 0.04 m |
| 髋 → 肩（沿靠背轴） | 0.54 m；肩宽半宽 0.19 m |
| 肩 → 腕 | 上臂 0.30 + 前臂 0.26；**硬上限 0.60 m，设计目标 ≤ 0.58 m** |
| 肩 → 头心 | 0.24 m；眼位在头心前 0.10 m |
| 握点 | 轮缘 9:30 / 2:30（水平线上 30°），五车辐条均避让 |
| 头盔顶 → 顶棚 | ≥ 0.03 m（F40 物理极限 0.015 m） |

### 2.2 五车驾驶位实测与修正结果

| 车 | 座椅偏移（SEAT_DY / SEAT_DZ） | 连带改动 | 肩→腕 | 头盔净空 | 靠背顶/肩 | 判定 |
|---|---|---|---|---|---|---|
| 911 GT1 | −0.257 / −0.077 | **温室顶棚整体抬高 0.25 m**，顶置风道改相对顶棚构建，地板托盘 −0.040，防滚架与安全带横杆重定位 | 0.539 | 0.036 | +0.100 | 通过 |
| 996 Turbo | −0.203 / −0.027 | — | 0.567 | 0.030 | +0.100 | 通过 |
| F40 | −0.093 / −0.070 | **温室顶棚整体抬高 0.105 m**（整车高 1.122 → 1.227 m），地板/隧道/中控台 +0.084，门板与后隔板延伸对齐，方向盘轮心后移 0.125（转向柱加长），底盘护板下移 20 mm | 0.548 | 0.019 | +0.100 | 通过（F40 取例外净空 0.015） |
| Model Y | −0.200 / 0.000 | 轭式方向盘后移 0.183，转向柱加长至 0.443 | 0.566 | 0.106 | +0.100 | 通过 |
| 桑塔纳 2003 | −0.125 / −0.027 | — | 0.534 | 0.030 | +0.100 | 通过 |

「靠背顶/肩」= 靠背上沿高出参考驾驶者肩线的量，验收要求 0～0.15 m（见 2.5）。
除 GT1 外，改动只影响车内：整车尺寸、三角面数、材质与导出规格均未变。

### 2.3 工具（`source/vehicles/tools/`）

| 脚本 | 作用 |
|---|---|
| `ergonomics.py` | 参考驾驶者模型 + 座舱几何类 + 求解器（无 bpy 依赖） |
| `solve_cockpit_fit.py` | 读 .blend → 解算目标座椅位姿 → 打印 SEAT_DY / SEAT_DZ |
| `solve_seat_frame.py` | 读 .blend → 解算靠背高度 / 中心与头枕沿倾轴偏移 |
| `verify_cockpit_fit.py` | 读 .blend → 判定可达性 / 净空 / 座椅框架，输出 PASS / FAIL |
| `render_cockpit.py` | 按驾驶者眼位渲座舱视角（`renders/05_interior_driver_view.png`） |
| `dump_cockpit_table.py` | 导出五车驾驶位几何表（角色资产 `poses.py` 的数据源） |

```bash
# 验收五车驾驶位
/Applications/Blender.app/Contents/MacOS/Blender -b --python source/vehicles/tools/verify_cockpit_fit.py
```

### 2.4 GT1 温室改造（已决：抬高温室，GT1 放驾驶员）

GT1 原本是 NFS5 风格化赛车（整车高 1.074 m，温室只有 0.33 m 高），坐垫面到顶棚仅 0.629 m，而戴盔驾驶者需要 0.90 m → **头盔要穿出车顶 0.27 m**。座椅再下移也不成立（地板托盘下面是护板与侧纵梁，压不下去）；靠背放到 35° 躺姿仍差 0.16 m。结论：原尺寸座舱放不进任何成人驾驶者。

**决定（2026-12-22，覆盖早前「GT1 不放驾驶员」的结论）：抬高温室，GT1 也放驾驶员。**

执行内容：
- `body.py` 的 `CANOPY_TABLE` 温室顶棚整体抬高（峰值 0.996 → 1.246 m，+0.25 m），挡风玻璃根部与车尾不变；
- 顶置风道（`build_roof_scoop`）改为**相对顶棚构建**（`canopy_params()` 取冠线高度 + 偏移），温室再改高度也不会脱座；进气口与两片导流片按开口尺寸重做，不再超出风道；
- `interior.py`：座椅前移 0.257 / 下移 0.077，地板托盘 −0.040，防滚架主环与安全带横杆按参考驾驶者肩线重定位，安全带肩带改从横杆过肩接到腰带扣。

| 项 | 原值 | 现值 |
|---|---|---|
| 整车高 | 1.074 m（NFS5 参考 1.075） | **1.271 m**（比参考高 0.196 m / 18%；比真实 911 GT1 的 1.16 m 高 0.111 m） |
| 坐垫顶 | 0.347 | 0.270 |
| 头盔顶 / 顶棚 | — | 1.170 / 1.206（净空 **0.036**） |
| 肩→腕 | — | 0.539 / 0.540（目标 ≤ 0.58） |

1.271 m 是当前车身比例下的**物理下限**：坐垫面离地板托盘只剩 0.157 m（再低就贴地），而驾驶者头顶需要坐垫面上方 0.93 m。若还想要更低的车顶，只能牺牲坐姿高度（坐垫再降 100 mm 才能到 1.20 m），代价是驾驶者几乎坐在地板上。

### 2.5 座椅框架（2026-12-22 补做）

审计时发现五车的座椅**靠背都短了一截**：靠背上沿低于参考驾驶者的肩线 30–80 mm，肩线以上的靠背是空的，头枕也因此浮在头后 160–260 mm 处。座椅整体位移修好了"够不着方向盘"，但没有修"靠背托不住人"。

按参考驾驶者重做靠背与头枕（`solve_seat_frame.py` 解算，判定写进 `verify_cockpit_fit.py`）：

| 车 | 靠背高（原 → 新） | 靠背顶高出肩线 | 头枕中心（成品） | 头心（成品） |
|---|---|---|---|---|
| 911 GT1 | 0.620 → 0.742 | +0.100 | (−0.114, 1.094) | (−0.163, 1.114) |
| 996 Turbo | 0.610 → 0.741 | +0.100 | (0.156, 1.141) | (0.152, 1.161) |
| F40 | 0.600 → 0.741 | +0.100 | (0.136, 0.991) | (0.127, 1.011) |
| Model Y | 0.620 → 0.737 | +0.100 | (0.166, 1.364) | (0.154, 1.384) |
| 桑塔纳 2003 | 0.600 → 0.738 | +0.100 | (0.203, 1.302) | (0.160, 1.322) |

规则：靠背上沿 = 肩线 + 0.10 m；头枕中心 = 头心下方 0.02 m 且在头心之后。靠背增高后各车与顶棚仍有 0.216–0.310 m 余量。

---

## 3. 五车审计对照（2026-12-18 实测）

| 资产 | 根集合 | 尺寸 宽×长×高（m） | 轴距（m） | 轮心高（m） | 零件（Mesh+Curve，另 4 Empty） | 三角面 Mesh → 曲线后 | GLB 三角面 | 模型材质 | 功能集合 | 导出实测（FBX / GLB / 耗时） |
|---|---|---|---|---|---|---|---|---|---|---|
| 911 GT1 | `GT1_Porsche_911` | 2.071 × 4.883 × **1.271**（温室抬高以容纳驾驶员；NFS5 参考 1.075，高差 +0.196） | 2.625 | 0.331（前）/ 0.340（后） | 286（270+16） | 136,760 → 146,428 | 146,428 | 35 | 13 | 4.03 MB / 4.46 MB / ~2.1 s；290 节点 / 286 网格 / 4 BLEND / 0 警告 |
| 996 Turbo | `Porsche_996_Turbo` | 1.952 × 4.467 × 1.275（参考 1.951 × 4.436 × 1.276） | 2.360 | 0.315 | 294（273+21） | 150,446 → 161,554 | 161,554 | 33 | 13 | 4.69 MB / 5.3 MB / ~2.0 s；298 节点 / 294 网格 / 4 BLEND / 0 警告 |
| F40 | `Ferrari_F40` | 1.978 × 4.440 × 1.227（公开 1.972 × 4.358 × 1.124，温室顶棚抬高 0.105 m） | 2.450 | 0.322（前）/ 0.333（后） | 297（268+29） | 145,666 → 164,934 | 164,934 | 32 | 13 | 4.72 MB / 5.34 MB / ~1.9 s；301 节点 / 297 网格 / 4 BLEND / 0 警告 |
| Model Y | `Tesla_Model_Y` | 2.078 × 4.778 × 1.628（公开 1.921 × 4.750 × 1.624，宽不含后视镜） | 2.890 | 0.356 | 220（198+22） | 128,404 → 140,180 | 140,180 | 28 | 11 | 4.01 MB / 4.58 MB / 0.9 s；224 节点 / 220 网格 / 3 BLEND / 0 警告 |
| 桑塔纳 2003 | `Santana_2003` | 2.014 × 4.564 × 1.792（公开 1.710 × 4.546 × 1.427；宽含后视镜，高含车顶天线，车顶 1.427） | 2.548 | 0.295 | 259（237+22） | 127,882 → 141,330 | 141,330 | 34 | 11 | 4.00 MB / 4.57 MB / 1.1 s；263 节点 / 259 网格 / 3 BLEND / 0 警告 |

五车共同项实测：`METRIC / scale 1.0`；FONT = 0；libraries = 0；images = 1（仅内置 Render Result 缓存）；修改器 = 0；STUDIO = 11 对象；`Wheel_xx_Root` = 4 个；每轮 14 件；曲线对象 16–29 条（门缝、饰条、雨刷、灯圈等）。所有车 Blender 曲线转网格后与 GLB 三角化后三角面数完全一致，glTF 导出 0 警告。

---

## 4. 各车集合与零件差异

**完全同名的集合（五车）**：`01_Body_Shell`、`02_Glazing`、`03_Trim_And_Seals`、`05_Lighting`、`06_Mirrors`、`07_Wheels`（+ 4 个轮子集合）、`08_Interior`、`09_Chassis_And_Undertray`。

**有差异的集合**：

| 编号 | GT1 | 996 Turbo | F40 | Model Y | 桑塔纳 2003 |
|---|---|---|---|---|---|
| `04` | `04_Aero_And_Vents` | `04_Aero_And_Vents` | `04_Aero_And_Vents` | `04_Aero_And_Vents` | **`04_Exterior_Trim`** |
| `10` | `10_Exhaust` | `10_Exhaust` | `10_Exhaust` | `10_Rear_Bumper_And_Diffuser` | `10_Rear_Bumper_And_Diffuser` |
| `11` | `11_Rear_Wing` | `11_Rear_Wing` | `11_Rear_Wing` | `11_Front_Bumper_And_Lip` | `11_Front_Bumper_And_Lip` |
| `12` | `12_Front_Splitter_And_Intakes` | `12_Front_Bumper_And_Lip` | `12_Front_Bumper_And_Lip` | — | — |
| `13` | `13_Rear_Diffuser` | `13_Rear_Diffuser` | `13_Rear_Diffuser` | — | — |
| 根集合名 | **`GT1_Porsche_911`** | `Porsche_996_Turbo` | `Ferrari_F40` | `Tesla_Model_Y` | `Santana_2003` |

**零件密度（非固定定额，按车型特征）**：
- 零件总数 220–297，三角面 127.9k–150.4k（曲线转网格后 140.2k–164.9k），均落在“英雄车/展厅”量级；每车 4 轮合计 65.4k–80.8k 三角面（约占 45%–54%）。
- GT1/996/F40 因赛车尾翼、独立排气集合、尾扩散器多出 `10_Exhaust`/`11_Rear_Wing`/`13_Rear_Diffuser` 三组（13 个集合）；Model Y 与桑塔纳合并在 `10_Rear_Bumper_And_Diffuser`、`11_Front_Bumper_And_Lip`（11 个集合）。
- 内饰 58–98 件、后视镜 8–10 件、玻璃 4–6 件、灯组 18–42 件，按实车结构差异浮动；轮组 14 件/轮与底盘 11 件、车身壳 2 件为固定规格。
- 轮组：GT1 中心锁 2 件替换螺栓 2 件（仍 14 件/轮）；桑塔纳为钢圈 + 5 辐银轮盖；其余为合金轮辐造型。

---

## 5. 已知待办与文档缺口

- **轮舱背板重复面（五车已全部修复）**：GT1、996、F40 的 `WheelWell_Back_*` 原先为双面重复三角扇（每轮多 44 个三角面，四轮共 176 个），导出时 glTF 对 4 块背板报 “Mesh WheelWell_Back_* is not valid”，GLB 比 Blender 少 176 三角面。2026-12-18 三车均改为单面三角扇（材质默认 `use_backface_culling = False` 双面渲染）；现五车导出 0 警告、Blender 与 GLB 三角面一致。三角面变化：GT1 136,904→136,728，996 150,622→150,446，F40 145,842→145,666。
- GT1 原轮胎顶 `(0, R + 0.001)` 造成 −1 mm 陷地，已改为 `(0, R)`（轮心 = 滚动半径，胎面最低点 Z=0.000）；总高由 1.075 变为 1.074 m（距参考 1.075 差 1 mm）。**这是 P0 抬高温室前的基线**，抬高后整车高为 1.271 m（见第 2.4 节）。996 与 F40 轮胎最低点实测同为 Z=0.000。
- 全部车型当前**无 UV / LOD / 骨骼动画 / 碰撞体**，导出脚本按需展 UV；程序化连线材质导出前需扁平化或烘焙。
- **GT1 温室已抬高以容纳驾驶员**（详见第 2.4 节）：整车高由 1.074 变为 **1.271 m**，比 NFS5 参考（1.075）高 0.196 m（+18%），比真实 911 GT1（1.16）高 0.111 m。GT1 已纳入角色资产的适配范围。
- **五车座椅框架已按参考驾驶者重做**（详见第 2.5 节）：原靠背上沿低于驾驶者肩线 30–80 mm、头枕浮在头后 160–260 mm；现靠背上沿 = 肩线 + 0.10 m、头枕中心 = 头心下方 0.02 m。该项已并入 `verify_cockpit_fit.py` 的验收判定。
- `source/vehicles/tools/` 已启用：目前只放**跨资产复用**的驾驶位人体工学工具（`ergonomics.py` 与五个脚本），见第 2.3 节；五车脚本各自的 `lib.py`/`studio.py`/`materials.py` 仍各自一份，尚未迁移。
- 五车内饰**均未建踏板区**，驾驶者小腿部无踏板可对齐（角色侧按简化段处理）。

---

## 6. 文档索引

| 车辆 | 资产索引 | 引擎说明 | 零件清单 | 导出说明 |
|---|---|---|---|---|
| 911 GT1 | [`911_gt1/README.md`](911_gt1/README.md) | [`911_gt1/docs/README_GAME_ASSET.md`](911_gt1/docs/README_GAME_ASSET.md) | [`911_gt1/docs/PARTS_MANIFEST.md`](911_gt1/docs/PARTS_MANIFEST.md) | [`911_gt1/exports/README.md`](911_gt1/exports/README.md) |
| 996 Turbo | [`996_turbo/README.md`](996_turbo/README.md) | [`996_turbo/docs/README_GAME_ASSET.md`](996_turbo/docs/README_GAME_ASSET.md) | [`996_turbo/docs/PARTS_MANIFEST.md`](996_turbo/docs/PARTS_MANIFEST.md) | [`996_turbo/exports/README.md`](996_turbo/exports/README.md) |
| F40 | [`f40/README.md`](f40/README.md) | [`f40/docs/README_GAME_ASSET.md`](f40/docs/README_GAME_ASSET.md) | [`f40/docs/PARTS_MANIFEST.md`](f40/docs/PARTS_MANIFEST.md) | [`f40/exports/README.md`](f40/exports/README.md) |
| Model Y | [`tesla_model_y/README.md`](tesla_model_y/README.md) | [`tesla_model_y/docs/README_GAME_ASSET.md`](tesla_model_y/docs/README_GAME_ASSET.md) | [`tesla_model_y/docs/PARTS_MANIFEST.md`](tesla_model_y/docs/PARTS_MANIFEST.md) | [`tesla_model_y/exports/README.md`](tesla_model_y/exports/README.md) |
| 桑塔纳 2003 | [`santana_2003/README.md`](santana_2003/README.md) | [`santana_2003/docs/README_GAME_ASSET.md`](santana_2003/docs/README_GAME_ASSET.md) | [`santana_2003/docs/PARTS_MANIFEST.md`](santana_2003/docs/PARTS_MANIFEST.md) | [`santana_2003/exports/README.md`](santana_2003/exports/README.md) |
