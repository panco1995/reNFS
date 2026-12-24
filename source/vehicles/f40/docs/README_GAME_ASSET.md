# 法拉利 F40 重建模型 — 游戏资产使用说明（Game Asset README）

所属项目：**reNFS** ｜ 资产目录：`source/vehicles/f40/`

本文件面向把模型接入游戏引擎的场景（Unity / Unreal / Godot 等）。包含模型硬参数、场景结构、轮组枢轴、导出前必须处理的项、材质对照表、已实测的导出流程和入引擎注意事项。

> 模型是从零重建的程序化可编辑工程，**不含**任何参考 OBJ/贴图，也**不含任何品牌标识**（无盾徽/车标、无 FERRARI / F40 字样、轮心盖为空白合金盘、无车牌文字、尾部黑色格栅面板无字、引擎盖光面无字）。

---

## 1. 文件清单

| 路径（相对资产目录 `source/vehicles/f40/`） | 说明 |
|---|---|
| `README.md` | 资产目录总览（一页索引） |
| `source/Ferrari_F40.blend` | 主工程（Blender 5.3 制作）。含完整模型、程序化 PBR 材质、影棚 `STUDIO`、4 个相机 |
| `source/scripts/` | 全部建模脚本（可重新生成整个工程，见第 11 节） |
| `renders/01_front_three_quarter.png` … `05_interior_driver_view.png` | 5 张验证渲染（4 张外观 + 1 张驾驶员视角，Cycles，96 samples，1600×1000） |
| `renders/00_contact_sheet.jpg` | 四视图联系表（3200×1676） |
| `docs/PARTS_MANIFEST.md` / `docs/parts_manifest.csv` | 逐对象零件清单（名称、类型、父级、材质、面数、尺寸） |
| `docs/README_GAME_ASSET.md` | 本文件（游戏导出/入引擎说明） |
| `exports/` | 本仓库不保留空目录；游戏 GLB 由 `make vehicles` 导出到仓库根 `assets/vehicles/f40/exports/` |

---

## 2. 模型硬参数

| 项目 | 数值 |
|---|---|
| 单位 | 1 Blender unit = 1 米（场景已设 Metric / Scale 1.0） |
| 朝向 | **+X = 车左（L），−X = 车右（R），−Y = 车头，+Z = 上**（Blender 标准正面朝 −Y） |
| 总尺寸（宽 × 长 × 高） | **1.978 × 4.440 × 1.227 m**（含后视镜/尾翼/前唇；车身主壳本体 1.972 × 4.358 × 0.777 m；公开 F40 尺寸 1.972 × 4.358 × 1.124 m，长度多约 8 cm 来自前唇与排气尾嘴；**高度多 10.3 cm 来自温室顶棚抬高**（车内高 0.105 m），见第 12 节） |
| 包围盒 | X −0.9892 … +0.9892；Y −2.2200 … +2.2200；Z 0.0000 … +1.2270 |
| 原点 | 世界 (0, 0, 0)，位于车长中部、**地面 Z = 0**；四轮已落地 |
| 轴距 | 2.450 m（前轴 Y = −1.230，后轴 Y = +1.220） |
| 轮心坐标（世界系） | `Wheel_FL_Root (+0.7955, −1.230, 0.322)`、`Wheel_FR_Root (−0.7955, −1.230, 0.322)`、`Wheel_RL_Root (+0.8030, +1.220, 0.333)`、`Wheel_RR_Root (−0.8030, +1.220, 0.333)` |
| 轮胎 | 前 R 0.322 m / 后 R 0.333 m；前宽 0.235 m、后宽 0.335 m（公路胎，带 4 条纵向沟槽与胎壁环）；轮辋 R 前 0.216 / 后 0.220 m |
| 轮距 | 轮心距 前 1.591 / 后 1.606 m；胎壁外缘 前 1.826 / 后 1.941 m |
| 网格对象 | 268 个 MESH（80,246 顶点 / 70,602 面 / **145,666 三角面**） |
| 曲线对象 | 29 个 CURVE（门缝、油箱盖缝、机盖缝、大灯胶条/镀铬圈、窗框饰条、雨刷臂/片、仪表圈），转网格后全车 **164,934 三角面** |
| 空物体 | 4 个（`Wheel_xx_Root`，轮组枢轴） |
| 材质 | 32 个模型材质（全部被模型使用，全部 Principled BSDF，无外部贴图/无图片依赖；另 1 个 `Studio_Cyclorama` 属于影棚） |
| 修改器 | 0（布尔/倒角均已应用，导出无需再应用修改器） |
| UV | **0 个 UV 层**（程序化材质用 Object 坐标，无需 UV；进引擎要贴图/烘焙时必须先展 UV，见 5.4） |
| 外部依赖 | 无：`libraries = 0`，无外部图片（仅有 Blender 内置 `Render Result` 缓存），字体已不依赖（无文字对象） |

---

## 3. 场景与集合结构

根集合 `Ferrari_F40` 下 13 个功能集合，共 **301 个模型对象**（268 Mesh + 29 Curve + 4 Empty）：

| 集合 | 对象数 | 说明 |
|---|---:|---|
| `01_Body_Shell` | 2 | 车身主壳 `Body_Shell`（带座舱槽与四个轮拱布尔）、车顶/立柱壳 `Canopy_RoofAndPillars` |
| `02_Glazing` | 4 | 前风挡、左右侧窗、后窗（无遮阳条、无字） |
| `03_Trim_And_Seals` | 21 | 风挡/侧窗/后窗胶条、门缝、门把手、油箱盖、机盖缝、双雨刷（5 Mesh + 16 Curve） |
| `04_Aero_And_Vents` | 23 | 侧裙、后轮前大侧进气口（框/网/双叶片）、引擎盖百叶格栅（框/网/11 片横叶） |
| `05_Lighting` | 42 | 矩形透明罩大灯（黑胶条/镀铬边框/深色底壳/透明罩/双矩形灯组+镀铬圈）、琥珀色侧标灯、4 圆尾灯（黑框/镀铬圈/红灯罩）、2 透明倒车灯、尾部黑色面板（无字） |
| `06_Mirrors` | 10 | 车身同色方形镜壳、黑色边框、镜片、支臂、底座 |
| `07_Wheels` | 60 | 集合本身 0 对象，含 4 个子集合 `Wheel_FL/FR/RL/RR`（各 14 件 + 1 Empty 父级） |
| `08_Interior` | 93 | 仪表台、双大表 + 三小表（表盘/镀铬圈/刻度/指针/中心盖）、三辐方向盘、两张一体头枕桶椅、中央通道/镀铬挡板/挡把/手刹、门板、后隔板、车顶内衬（88 Mesh + 5 Curve） |
| `09_Chassis_And_Undertray` | 11 | 底盘护板、侧纵梁、轮舱衬板/背板 |
| `10_Exhaust` | 8 | 中置双出圆形排气尾嘴、内喉、管、吊耳 |
| `11_Rear_Wing` | 7 | 固定高尾翼：主翼、左右高大端板、双立柱、脚座（无字） |
| `12_Front_Bumper_And_Lip` | 13 | 前保中央宽进气 + 两侧小进气（框/网/2 片横条）、黑色前唇 |
| `13_Rear_Diffuser` | 7 | 后下包围黑区、扩散器斜坡、5 片鳍 |

另有 **`STUDIO` 集合（11 个对象：1 个圆形无缝影棚 `STUDIO_Cyclorama` + 6 盏灯 + 4 个相机）不属于车**，导出前必须删除或排除。

默认场景状态：活动相机 `CAM_01_Front34`，1600×1000，Cycles GPU/Metal，96 samples，AgX Medium High Contrast，曝光 −0.05。

关键建模数值（按公开 F40 数据校准）：

- 公开尺寸：长 4.358 m、宽 1.972 m、高 1.124 m，轴距 2.450 m，前/后轮距 1.591 / 1.606 m。
- 建模取值：`Y_FRONT = −2.179`、`Y_REAR = +2.179`（车身主壳长度 4.358）；最大半宽 0.986（在 Y≈1.05–1.22 的后翼子板处）；车顶最高 1.227（Y≈0.28，温室顶棚抬高 0.105 m）；前/后轮拱半径 0.352 / 0.366；前/后轮心 (±0.7955, −1.230, 0.322) / (±0.8030, +1.220, 0.333)。
- 外观特征位置：大灯矩形罩 X 0.38…0.74、Y −1.99…−1.61；尾部黑色灯板 Z 0.513…0.697；引擎盖百叶格栅 Y 1.02…1.72、X ±0.51；尾翼主翼 X ±0.782、Y 1.82…2.18、Z ≈1.04…1.09，端板 X ±0.790、Z 0.98…1.116；排气尾嘴 X ±0.185、Z ≈0.268、Y 至 +2.22。

---

## 4. 轮组结构与动画枢轴

四只轮组各自由空物体 `Wheel_xx_Root` 挂 14 个网格件，Root **在轮心、旋转/缩放为单位值**，子件局部变换也是单位值（几何已按轮心为原点摆放）。单只轮 **19,172 三角面**，四轮合计 **76,688**（占全车约 53%）。

单只轮 14 件精确命名（以 FL 为例）：

```
Wheel_FL_Tire               轮胎（公路胎，带沟槽）
Wheel_FL_SidewallBead_I/O   胎壁环 ×2
Wheel_FL_RimBarrel          轮辋筒               Wheel_FL_RimBarrel_Back  轮辋内筒
Wheel_FL_RimLip             抛光轮唇
Wheel_FL_Spokes             辐条（5 粗辐星形轮辐，F40 五辐星风格）
Wheel_FL_Hub                轮毂盘
Wheel_FL_CenterCap          空白中心盖（无 logo）  Wheel_FL_LugBolts        5 颗轮毂螺栓
Wheel_FL_BrakeDisc          刹车盘               Wheel_FL_BrakeDisc_Drilled 刹车盘钻孔点
Wheel_FL_BrakeHat           盘帽                 Wheel_FL_BrakeCaliper     红色卡钳
```

**游戏内挂接要点**

- **滚动自转**：绕 `Wheel_xx_Root` 的 **局部 X 轴**旋转（车轮轴向沿 X），滚动角速度 `ω = v / R`（前轮 R = 0.322 m，后轮 R = 0.333 m）。
- **转向**：前轮 Root 绕 **Z 轴**偏航；建议在引擎里给 FL/FR 各加一层 `Steering` 父节点再挂 Root，避免转向与滚动轴耦合。
- **卡钳陷阱**：`Wheel_xx_BrakeCaliper` 目前是 Root 的子级。真实车辆卡钳不随轮转——做旋转动画时把 `Wheel_xx_BrakeCaliper` 移到车身下（或单独挂到悬架节点），只让 `Tire / SidewallBead* / Rim* / Spokes / Hub / CenterCap / LugBolts / BrakeDisc* / BrakeHat` 绕 X 轴转。
- **前后轮只差宽度与半径**：前轮（宽 0.235 / 轮辋 R0.216 / 胎 R0.322）与后轮（宽 0.335 / 轮辋 R0.220 / 胎 R0.333）几何结构一致，游戏中可导出前后两个轮子资产各实例化 2 次，省掉一半轮组三角面（约 38k）。

---

## 5. 进引擎前必须处理的 5 件事

### 5.1 删除影棚集合
`STUDIO` 的 11 个对象（`STUDIO_Cyclorama`、6 灯、4 相机）不属于车辆，导出时不要选中或直接删除。

### 5.2 29 个曲线对象转网格
下列 CURVE 对象带 bevel 截面，FBX/部分导出器不会把它们当网格输出，必须先 `Object ▸ Convert ▸ Mesh`（或 `bpy.ops.object.convert(target='MESH')`）：

```
DoorSeam_L_Bottom, DoorSeam_L_Front, DoorSeam_L_Rear,
DoorSeam_R_Bottom, DoorSeam_R_Front, DoorSeam_R_Rear,
FuelDoor_Seam, Hood_Seam,
Headlight_L_Bezel, Headlight_L_Gasket, Headlight_L_High_Ring, Headlight_L_Low_Ring,
Headlight_R_Bezel, Headlight_R_Gasket, Headlight_R_High_Ring, Headlight_R_Low_Ring,
Interior_AuxGauge_Boost_Bezel, Interior_AuxGauge_OilPressure_Bezel,
Interior_AuxGauge_Temp_Bezel, Interior_Gauge_Speedo_Bezel, Interior_Gauge_Tach_Bezel,
RearWindow_Trim, SideWindow_L_Trim, SideWindow_R_Trim, Windshield_Trim,
Wiper_L_Arm, Wiper_L_Blade, Wiper_R_Arm, Wiper_R_Blade
```

转换后全车 **164,934 三角面**（已实测：297 个网格，与 GLB 三角化后一致）。

### 5.3 应用旋转与缩放
模型有 **62 个对象**带非单位旋转或缩放（大灯灯泡组、后视镜、座椅、方向盘、中控表、排气、雨刷等），导出前对全部对象执行 `Apply ▸ Rotation & Scale`（**不要 Apply Location**，轮组 Root 的位置就是轮心）。附录脚本已处理，实测后无残留。

### 5.4 展 UV（当前 0 个 UV 层）
模型的程序化材质基于 Object 坐标，所以 268 个车辆网格**都没有 UV**。如果只在引擎里用纯色/标量 PBR，可跳过；**只要要烘焙贴图或用法线/粗糙度贴图，必须先展 UV**。
- 脚本（附录）用 `Smart UV Project`（angle_limit 1.15 rad，island_margin 0.02）对全部网格逐个展开（含曲线转出的网格），实测约 0.6 s。
- 若要 2K 图集，建议展完 UV 后按材质组把对象 join 成 5–8 个大网格再烘焙，避免 297 个小 UV 岛打包浪费空间。

### 5.5 程序化材质处理（导出会丢或失真）
**8 个材质**在 Principled BSDF 的输入上接了程序化节点（均为 Object 坐标 Noise → Roughness 和/或 Normal 凹凸，**没有 Base Color 连线**），FBX/glTF 无法携带：

| 材质 | 被节点接管的输入 | 处理方式 |
|---|---|---|
| `Paint_RossoCorsa` | Roughness、Normal | 断开，用标量 roughness 0.22（清漆层 Coat 1.0 保留） |
| `Trim_Black_Plastic` | Roughness、Normal | 断开，roughness 0.54 |
| `Underbody_Plastic_Dark` | Normal | 断开 Normal，标量值本身正确 |
| `Brake_Disc_Steel` | Roughness、Normal | 断开，roughness 0.33 |
| `Tire_Rubber`、`Interior_Leather_Black`、`Interior_Alcantara_Charcoal`、`Interior_Carpet` | Normal（噪声凹凸） | 断开 Normal 即可，标量值本身正确 |

完整做法二选一：
1. **快速扁平化**（附录脚本已实现，实测可用）：断开 Base Color / Roughness / Normal 连线，保留原标量值即可。失去的是程序化噪声凹凸/粗糙度扰动，对大场景可接受。
2. **高质量烘焙**：先按 5.4 展 UV，Cycles 烘焙 Base Color / Roughness / Normal（或 AO）到 2K 图集，再导出带贴图模型。

---

## 6. 关键材质数值对照表（给引擎内重建材质用）

Blender 的 Base Color 为**线性 RGB**。32 个模型材质全部为 Principled BSDF，按外观完整列出如下：

| 材质名 | Base Color (线性 RGB) | Metallic | Roughness | 其他 |
|---|---|---:|---:|---|
| `Paint_RossoCorsa` | (0.42, 0.014, 0.010) | 0.15 | 0.22 | Coat 1.0，Coat Rough 0.02，Specular 0.55（Rosso Corsa 红金属漆） |
| `Underbody_Plastic_Dark` | (0.012, 0.013, 0.016) | 0.0 | 0.58 | 底盘/扩散器/座椅滑轨 |
| `Trim_Black_Plastic` | (0.010, 0.011, 0.013) | 0.0 | 0.54 | 黑塑料饰条/侧裙/进气框/前唇/百叶 |
| `Intake_Dark` | (0.003, 0.003, 0.004) | 0.0 | 0.78 | 进气格栅内部/轮舱/刹车孔点 |
| `Rubber_Trim` | (0.011, 0.011, 0.012) | 0.0 | 0.62 | 窗框/大灯胶条 |
| `Door_Seam` | (0.045, 0.046, 0.050) | 0.0 | 0.55 | 门缝/油箱盖缝/机盖缝 |
| `Glass_Windscreen` | (0.016, 0.022, 0.032) | 0.0 | 0.09 | **Alpha 0.58**，IOR 1.52，Coat 0.12，Specular 0.28 |
| `Glass_Tinted_Auto` | (0.018, 0.024, 0.034) | 0.0 | 0.095 | **Alpha 0.68**，侧/后窗 |
| `Headlight_ClearLens` | (0.90, 0.93, 1.0) | 0.0 | 0.01 | Alpha 0.35，Transmission 0.92，Coat 0.6 |
| `Headlight_Housing_Dark` | (0.015, 0.016, 0.019) | 0.4 | 0.32 | Coat 0.3 |
| `Headlight_Reflector_Chrome` | (0.82, 0.84, 0.88) | 1.0 | 0.08 | 灯碗 |
| `Headlight_Projector` | (0.85, 0.90, 1.0) | 0.4 | 0.06 | Emission (0.8, 0.88, 1.0) × 1.2 |
| `Indicator_Amber` | (0.90, 0.30, 0.02) | 0.0 | 0.08 | Alpha 0.85，Emission (1.0, 0.28, 0.02) × 0.6 |
| `TailLight_Red` | (0.26, 0.002, 0.001) | 0.0 | 0.08 | Emission (0.75, 0.006, 0.0015) × 0.16 |
| `TailLight_Clear` | (0.72, 0.74, 0.76) | 0.0 | 0.10 | 倒车灯罩，Coat 1.0 |
| `Tire_Rubber` | (0.016, 0.016, 0.017) | 0.0 | 0.76 | Specular 0.32 |
| `Rim_Silver` | (0.74, 0.76, 0.79) | 0.9 | 0.33 | 轮辐/轮辋/中心盖 |
| `Rim_Silver_Bright` | (0.84, 0.85, 0.87) | 1.0 | 0.07 | 抛光轮唇 |
| `Rim_Barrel_Dark` | (0.08, 0.082, 0.088) | 0.85 | 0.36 | 轮辋内筒 |
| `Chrome_Polished` | (0.86, 0.87, 0.90) | 1.0 | 0.045 | 排气尾嘴/表圈/大灯圈/螺栓 |
| `Aluminum_Satin` | (0.58, 0.60, 0.63) | 1.0 | 0.28 | 排气内管/挡杆/挡板 |
| `Brake_Disc_Steel` | (0.46, 0.46, 0.48) | 1.0 | 0.33 | 刹车盘 |
| `Brake_Hat` | (0.10, 0.10, 0.11) | 0.85 | 0.38 | 盘帽 |
| `Brake_Caliper_Red` | (0.55, 0.016, 0.012) | 0.3 | 0.26 | Coat 0.9 |
| `Mirror_Glass` | (0.82, 0.84, 0.87) | 1.0 | 0.02 | 后视镜片 |
| `Interior_Leather_Black` | (0.022, 0.022, 0.024) | 0.0 | 0.56 | Coat 0.1 |
| `Interior_Alcantara_Charcoal` | (0.045, 0.046, 0.050) | 0.0 | 0.78 | 仪表台/座椅嵌片/顶衬/隔板 |
| `Interior_Plastic_Dark` | (0.013, 0.013, 0.015) | 0.0 | 0.52 | 中控/门板/方向盘辐/仪表下饰板 |
| `Interior_Carpet` | (0.020, 0.021, 0.023) | 0.0 | 0.86 | 地毯/通道/后隔板 |
| `Interior_Trim_Silver` | (0.62, 0.64, 0.67) | 0.9 | 0.22 | 内饰银饰条/仪表刻度/大灯边框/侧进气叶片 |
| `Interior_GaugeFace` | (0.015, 0.015, 0.018) | 0.0 | 0.18 | 表盘面 |
| `Interior_GaugeNeedle` | (0.75, 0.16, 0.02) | 0.0 | 0.35 | 表针（橙红） |

> 说明：`materials.py` 里另外定义了 `TailLight_Amber`（尾灯琥珀段），本车造型未使用该材质，保存 `.blend` 时因无用户被自动丢弃，导出文件里不含它。

导出后透明材质在 glTF 中会自动成 `BLEND`（已实测：`Headlight_ClearLens`、`Glass_Tinted_Auto`、`Indicator_Amber`、`Glass_Windscreen` 共 4 个）。FBX 不带 alpha 模式，需要引擎里手动设为 Transparent。

---

## 7. 导出步骤（已实测）

环境：Blender 5.3.1 / macOS Apple M4。实测 FBX **4.72 MB**（脚本用 `FBX_SCALE_ALL`，入引擎后若尺寸差 100 倍改用 `FBX_SCALE_UNITS`）、GLB **5.34 MB**，全程约 **1.9 s**。

导出后实测统计：297 个网格、**164,934 三角面**（Blender 侧与 GLB 三角化后一致）、32 个材质、301 个 GLB 节点、4 个 `Wheel_xx_Root` 层级保留、4 个 BLEND 透明材质（`Headlight_ClearLens`、`Glass_Tinted_Auto`、`Indicator_Amber`、`Glass_Windscreen`），glTF 导出 0 警告。

> 轮舱背板 `WheelWell_Back_*` 为单面三角扇（材质默认双面渲染 `use_backface_culling = False`），不再生成反向重复三角形——重复面曾导致 glTF 导出报 "Mesh WheelWell_Back_* is not valid"（每轮多 44 个三角面，四轮共 176 个）。

### 7.1 手动导出要点
1. 打开 `Ferrari_F40.blend`，另存副本（脚本会改动数据，别覆盖源文件）。
2. 删除 `STUDIO` 集合全部对象；把 29 个 Curve 转 Mesh；全选模型对象 `Ctrl+A ▸ Rotation & Scale`。
3. 需要贴图则先展 UV（5.4）；处理程序化材质（5.5）。
4. 导出 FBX：`Selected Objects`，Forward `−Z`、Up `Y`，`Apply Scalings: FBX Units Scale`，`Object Types: Empty + Mesh`，`Path Mode: Auto`。这样 Blender 的 **−Y 车头**对应 FBX 的 +Z（Unity 前向），到引擎里核对一次朝向即可。若引擎导入后尺寸差 100 倍或朝向不对，改 `Apply Scalings` 为 `FBX All` / 检查导入器的单位换算与轴向设置。
5. 导出 glTF：`Format: glTF Binary (.glb)`，勾选 `+Y Up`，材质 `Export`。GLB 下透明材质自动为 BLEND，四个 `Wheel_xx_Root` 层级保留。

### 7.2 可直接复用的脚本（写入 `scripts/export_game_asset.py` 后运行）

```python
import bpy, os, time
ROOT = "source/vehicles/f40"
OUT  = os.path.join(ROOT, "exports"); os.makedirs(OUT, exist_ok=True)
bpy.ops.wm.open_mainfile(filepath=os.path.join(ROOT, "source", "Ferrari_F40.blend"))

# 1) 删影棚
st = bpy.data.collections.get("STUDIO")
if st:
    for o in list(st.all_objects):
        bpy.data.objects.remove(o, do_unlink=True)

# 2) 曲线转网格（29 个）
bpy.ops.object.select_all(action='DESELECT')
for o in list(bpy.data.objects):
    if o.type == 'CURVE':
        o.select_set(True); bpy.context.view_layer.objects.active = o
bpy.ops.object.convert(target='MESH')

# 3) 应用旋转与缩放（保留位置，轮心枢轴不动）
for o in list(bpy.data.objects):
    if o.type in {'MESH', 'EMPTY'}:
        bpy.ops.object.select_all(action='DESELECT')
        o.select_set(True); bpy.context.view_layer.objects.active = o
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

# 4) Smart UV Project（若要烘焙/贴图；只做标量材质可删掉这段）
for o in [x for x in bpy.data.objects if x.type == 'MESH']:
    bpy.ops.object.select_all(action='DESELECT')
    o.select_set(True); bpy.context.view_layer.objects.active = o
    if len(o.data.uv_layers) == 0:
        o.data.uv_layers.new(name="UVMap")
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.02)
    bpy.ops.object.mode_set(mode='OBJECT')

# 5) 材质扁平化：断开程序化连线，保留标量近似值
for m in bpy.data.materials:
    if not m.use_nodes or not m.node_tree:
        continue
    nt = m.node_tree
    b = nt.nodes.get("Principled BSDF")
    if not b:
        continue
    for key in ("Base Color", "Roughness", "Normal"):
        if key in b.inputs:
            for l in list(b.inputs[key].links):
                nt.links.remove(l)

# 6) 导出 FBX 与 GLB
bpy.ops.object.select_all(action='DESELECT')
for o in bpy.data.objects:
    o.select_set(True)
bpy.ops.export_scene.fbx(
    filepath=os.path.join(OUT, "F40_game.fbx"), use_selection=True,
    object_types={'EMPTY', 'MESH'}, axis_forward='-Z', axis_up='Y',
    apply_scale_options='FBX_SCALE_ALL', bake_space_transform=False,
    path_mode='AUTO', embed_textures=False, mesh_smooth_type='FACE')
bpy.ops.export_scene.gltf(
    filepath=os.path.join(OUT, "F40_game.glb"), export_format='GLB',
    use_selection=True, export_yup=True, export_apply=True,
    export_materials='EXPORT')
print("exported to", OUT)
```

> 该脚本不保存 `.blend`，只读取并导出，源工程不会被改动。

---

## 8. 入引擎速查

| 引擎 | 推荐格式 | 尺寸与朝向 | 材质注意 | 轮组 |
|---|---|---|---|---|
| **Unity** | FBX | 1 unit = 1 m，Scale 1。FBX 按 −Z Forward / Y Up 导出时车头对应 +Z；若导入后车头不在 +Z，在 Model Inspector 里调 Rotation 或用 `Bake Axis Conversion`。Target 约 1.98 × 4.44 × 1.23 m | 从 FBX 提取材质后改 URP/HDRP Lit：车漆开 Clear Coat，玻璃改 Transparent（alpha 0.58/0.68），尾灯/大灯用 Emission | 4 个 `Wheel_xx_Root` 作为子 Transform 保留；碰撞用 WheelCollider + 半径 0.322（前）/ 0.333（后） |
| **Unreal 5** | FBX | 导入时开 `Convert Scene`，米→厘米，模型约 **198 × 444 × 112 cm**；车头方向以导入结果为准，需要时绕 Z 旋转对齐 +X（或勾 `Force Front XAxis`） | 玻璃改 Translucent + 高 Specular；车漆用 Clear Coat 着色模型；尾灯/大灯 Emissive 接灯光函数 | 静态网格可拆成车身 + 4 轮；蓝图里用轮心位置驱动 |
| **Godot 4** | **GLB 优先** | glTF 1 unit = 1 m，+Y Up；Blender 的 −Y 车头在 glTF 中为 **+Z**，Godot 车辆脚本常用 −Z 为前，可给模型根节点加 Y 轴 180° 旋转 | StandardMaterial3D：透明材质自动为 Alpha 混合；清漆可用 Clearcoat；Emissive 直接可用 | 节点名 `Wheel_xx_Root` 保留，可直接 `get_node` 取用 |

通用建议：无论哪个引擎，导入后先核对三个数——总长约 4.44 m、车高约 1.23 m、轮心高度 0.322 / 0.333 m；不对就检查导入缩放/单位换算，而不是改模型本身。

---

## 9. 游戏内使用建议

1. **拆件导出**（比整体一个网格更好用）：
   - `Body`：`Body_Shell` + `Canopy_RoofAndPillars` + 所有空气动力件 + 底盘件（静态）
   - `Wheels`：4 个 `Wheel_xx_Root` 子树（前/后各出一个共享资产再实例化）
   - `Interior`：`08_Interior`（座舱视角/破坏时可单独控制）
   - `Glass`：`02_Glazing`（可单独控制透明度/破碎）
   - `Lights`：`05_Lighting` 里的灯罩与发光件（刹车灯、转向灯需独立材质槽）
2. **LOD 建议**（当前 165k 三角面适合英雄车/展厅）：
   - LOD0：165k（现状）
   - LOD1 ≈ 45–65k：四轮先在 Wheel 资产层减面（每轮 19.2k → 3–4k），`Body_Shell` 与 `Canopy_RoofAndPillars`（合计 21.0k）保持，内饰减半
   - LOD2 ≈ 12–20k：去掉内饰与看不见的底盘/刹车内件（刹车盘、钻孔点、卡钳内侧、轮辋内筒）
   - LOD3 ≈ 3–5k：仅外观轮廓 + 烘焙法线；远景用公告板
   - **隐藏面优先删**：轮毂轴内侧、轮辋内筒 `RimBarrel_Back`、刹车盘背侧、内饰地毯下表面、`Canopy_Headliner`
3. **材质合并**：32 个材质对单台英雄车没问题；同屏多车时建议合并为 6–8 个共享组（车漆 / 黑塑料 / 金属 / 玻璃 / 灯 / 内饰 / 轮组 / 刹车）。
4. **碰撞体**：不要用 297 个零件直接做碰撞。建议车身一个凸包或盒体（约 1.9 × 4.4 × 1.05 m，略收窄），四轮用圆柱/胶囊（R 0.322 × W 0.235 / R 0.333 × W 0.335），其余忽略。
5. **可动件接口**：
   - 车轮：`Wheel_xx_Root` 绕局部 X 自转；前轮转向另建 Steering 节点绕 Z。
   - 卡钳：先按第 4 节从轮组子树拆到车身/悬架节点，再启用车轮自转。
   - 车门/引擎盖/尾翼目前是独立网格但未切铰链、无骨骼动画，需要动画时按对象名单独选件绑定即可。
6. **刹车灯/转向灯**：`TailLight_Red`、`TailLight_Clear`、`Indicator_Amber` 已分开命名，引擎里复制材质实例改 Emission 即可做刹车/转向点亮。

---

## 10. 已知限制与验收清单

已知限制：
- 无 UV、无 LOD、无骨骼/动画、无碰撞体（均按第 9 节自行生成）。
- 32 个程序化材质在 FBX/glTF 中只能带标量近似（车漆粗糙度扰动/噪声凹凸需烘焙才能保留）。
- 玻璃是 alpha 半透明（非折射），大灯透明罩同理；引擎中按透明材质处理。
- 无任何品牌标识/文字对象（盾徽、FERRARI/F40 字样、轮心盖 logo、车牌文字均未建模）。
- 文件名与场景标题仍含 `Ferrari_F40` 作为工程标识，模型表面无对应文字。
- 本车无原模型参考套件，造型为按公开尺寸程序化重建的近似 F40 比例，非 1:1 复刻。

进引擎前检查清单：
- [ ] `STUDIO` 已删除或未选中导出
- [ ] 29 个 Curve 已转 Mesh
- [ ] 所有对象 Rotation & Scale 已应用（Location 保留，轮心不偏移）
- [ ] 需要贴图时已生成 UV（当前 0 层）
- [ ] 8 个程序化材质已断开节点连线或已烘焙
- [ ] 导入后核对：长 ≈ 4.44、宽 ≈ 1.98、高 ≈ 1.23（或 UE 的 cm 值）；轮心高 ≈ 0.322 / 0.333；轮距 1.591 / 1.606
- [ ] 玻璃/灯罩材质在引擎中设为透明模式
- [ ] 若启用轮子自转，`BrakeCaliper` 已从旋转子树移出

---

## 11. 从脚本重建工程（可选）

整个模型由 `source/scripts/build_f40.py` 程序化生成，可随时重建并覆盖 `.blend` 与清单：

```bash
cd source/vehicles/f40
# 完整构建 + 4 张 96-sample 渲染（约 52 s，Apple M4 实测）
F40_STAGE=full F40_RENDER=1 F40_SAMPLES=96 \
  /Applications/Blender.app/Contents/MacOS/Blender -b --python source/scripts/build_f40.py
```

产物落点：`.blend` → `source/`；渲染 → `renders/`；清单 → `docs/`；调试预览 → `preview/`（不进仓库）。只用 `F40_STAGE=full`（不设 `F40_RENDER=1`）可在约 1.5 s 内只重建 `.blend` 与清单。

参考使用边界：本车没有原模型参考套件，仅用公开 F40 尺寸/轴距/轮距校准比例，未导入任何参考 OBJ/MTL/贴图。`.blend` 无外部链接依赖，可直接拷贝到其他机器打开。

## 12. 驾驶位（车内驾驶员）几何基准（2026-12-22 更新）

驾驶位按参考驾驶者（`source/vehicles/tools/ergonomics.py` 的 Dr_170 + 低矮车用短盔）解算后调整，装车放角色时以此为准：

| 项 | 值 |
|---|---|
| 座椅偏移 | `SEAT_DY = −0.093` / `SEAT_DZ = −0.070`（`source/scripts/interior.py`） |
| 温室顶棚 | 冠线抬高 0.105 m（`body.py` `CANOPY_TABLE`），整车高 1.122 → 1.227 m。原顶棚下参考驾驶者只能坐在地板上：座椅压到 14 cm、地板托盘 3.5 cm，掉到底盘护板（8.2 cm）以下，护板从地毯与滑轨里穿过；抬高温室后座椅回到 28 cm、地板托盘 11.5 cm，护板下移到 6.2 cm |
| 连带改动 | 地板/隧道/中控台上移 0.084 m，门板与后隔板延伸；方向盘轮心后移 0.125 m（转向柱加长）保持肩→腕不变；底盘护板与侧梁下移 20 mm |
| 驾驶位 H 点（坐垫面上方 0.08 m） | 车辆世界坐标，见 `source/vehicles/tools/dump_cockpit_table.py` 输出 |
| 肩→腕（轮缘 9:30 / 2:30 握点） | 0.548 m（上限 0.60，目标 ≤ 0.58） |
| 头盔顶→顶棚净空 | 0.019 m（F40 取物理极限 0.015） |
| 座椅框架 | 靠背高 0.600 → 0.741 m，靠背上沿高出参考驾驶者肩线 0.100 m，头枕中心落在头心下方 0.020 m（`SEAT_BACK_CZ / SEAT_BACK_H / SEAT_HEAD_OFFSET`） |
| 座舱相机（驾驶者眼位） | `source/vehicles/tools/render_cockpit.py`：俯角 12°、水平 FOV 90°、1600×1000 |

除温室顶棚抬高外，轮距 / 轴距 / 三角面数与导出规格均未受此次调整影响；车高是唯一偏离公开尺寸的一项。

