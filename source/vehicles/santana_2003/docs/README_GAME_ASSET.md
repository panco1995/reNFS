# 大众桑塔纳 2003（普桑）重建模型 — 游戏资产使用说明（Game Asset README）

所属项目：**reNFS** ｜ 资产目录：`source/vehicles/santana_2003/`

本文件面向把模型接入游戏引擎的场景（Unity / Unreal / Godot 等）。包含模型硬参数、场景结构、轮组枢轴、导出前必须处理的项、材质对照表、已实测的导出流程和入引擎注意事项。

> 模型是从零重建的程序化可编辑工程，**不含**任何参考 OBJ/贴图，也**不含任何品牌标识**（无车标/徽标、无 VW 标志、无 SANTANA / 上海大众 字样、格栅为空白横条、机盖与后备箱盖光面、轮心盖为空白银色圆盘、无车牌文字、无文字对象 FONT=0）。

---

## 1. 文件清单

| 路径（相对资产目录 `source/vehicles/santana_2003/`） | 说明 |
|---|---|
| `README.md` | 资产目录总览（一页索引） |
| `source/Volkswagen_Santana_2003.blend` | 主工程（Blender 5.3 制作）。含完整模型、程序化 PBR 材质、影棚 `STUDIO`、4 个相机 |
| `source/scripts/` | 全部建模脚本（可重新生成整个工程，见第 11 节） |
| `renders/01_front_three_quarter.png` … `05_interior_driver_view.png` | 5 张验证渲染（4 张外观 + 1 张驾驶员视角，Cycles，96 samples，1600×1000） |
| `renders/00_contact_sheet.jpg` | 四视图联系表（3200×1676） |
| `docs/PARTS_MANIFEST.md` / `docs/parts_manifest.csv` | 逐对象零件清单（名称、类型、父级、材质、面数、尺寸） |
| `docs/README_GAME_ASSET.md` | 本文件（游戏导出/入引擎说明） |
| `exports/` | 本仓库不保留空目录；游戏 GLB 由 `make vehicles` 导出到仓库根 `assets/vehicles/santana_2003/exports/` |

---

## 2. 模型硬参数

| 项目 | 数值 |
|---|---|
| 单位 | 1 Blender unit = 1 米（场景已设 Metric / Scale 1.0） |
| 朝向 | **+X = 车左（L），−X = 车右（R），−Y = 车头，+Z = 上**（Blender 标准正面朝 −Y） |
| 总尺寸（宽 × 长 × 高） | **2.014 × 4.564 × 1.792 m**（含后视镜/黑色前后杠带/前杠进气口与下护板/排气尾管/车顶天线；漆面车壳本体 1.710 × 4.400 m，车顶高 1.427 m；公开桑塔纳 2003 尺寸 1.710 × 4.546 × 1.427 m，宽不含后视镜） |
| 包围盒 | X −1.0070 … +1.0070；Y −2.2780 … +2.2865；Z 0.0000 … +1.7919 |
| 原点 | 世界 (0, 0, 0)，位于车长中部、**地面 Z = 0**；四轮已落地 |
| 轴距 | 2.548 m（前轴 Y = −1.393，后轴 Y = +1.155） |
| 轮心坐标（世界系） | `Wheel_FL_Root (+0.7070, −1.393, 0.295)`、`Wheel_FR_Root (−0.7070, −1.393, 0.295)`、`Wheel_RL_Root (+0.7110, +1.155, 0.295)`、`Wheel_RR_Root (−0.7110, +1.155, 0.295)` |
| 轮胎 | 四轮同规格 R 0.295 m × 宽 0.195 m（195/60 R14 公路胎，带 4 条纵向沟槽与胎壁环）；轮辋 R 0.178 m（14 英寸，6J） |
| 轮距 | 轮心距 前 1.414 / 后 1.422 m；胎壁外缘 前 1.609 / 后 1.617 m |
| 网格对象 | 237 个 MESH（70,638 顶点 / 62,445 面 / **127,882 三角面**） |
| 曲线对象 | 22 个 CURVE（四门缝 ×8、机盖缝、后备箱缝、玻璃饰条 ×6、车顶滴水条 ×2、雨刷臂/片 ×4），转网格后全车 **141,330 三角面**（259 个 Mesh） |
| 空物体 | 4 个（`Wheel_xx_Root`，轮组枢轴） |
| 材质 | 34 个模型材质（全部被模型使用，全部 Principled BSDF，无外部贴图/无图片依赖；另 1 个 `Studio_Cyclorama` 属于影棚） |
| 修改器 | 0（布尔/倒角均已应用，导出无需再应用修改器） |
| UV | **0 个 UV 层**（程序化材质用 Object 坐标，无需 UV；进引擎要贴图/烘焙时必须先展 UV，见 5.4） |
| 外部依赖 | 无：`libraries = 0`，无外部图片（仅有 Blender 内置 `Render Result` 缓存），`FONT` 对象 0 个 |

---

## 3. 场景与集合结构

根集合 `Santana_2003` 下 11 个功能集合，共 **263 个模型对象**（237 Mesh + 22 Curve + 4 Empty；其中非空物体 259 件）：

| 集合 | 对象数 | 说明 |
|---|---:|---|
| `01_Body_Shell` | 2 | 车身主壳 `Body_Shell`（带座舱槽与四个轮拱布尔）、车顶/立柱壳 `Canopy_RoofAndPillars` |
| `02_Glazing` | 6 | 前风挡、后窗、左右前门窗、左右后门窗（均为深色玻璃，无遮阳条、无字） |
| `03_Trim_And_Seals` | 32 | 风挡/后窗/侧窗橡胶饰条 ×6、B 柱黑色饰条 ×2、车顶滴水条 ×2、四门缝 ×8（前/B 柱中/后/下）、机盖缝、后备箱缝、外拉式门把手 ×4、白色侧转向灯 ×2、双雨刷（臂/片/枢轴）（10 Mesh + 22 Curve） |
| `04_Exterior_Trim` | 10 | 黑色防擦条 ×6（前翼子板/两门/后翼子板 ×2 侧）、进气格栅盖板 `Cowl_Vent_Grille`（外框 + 内芯）、车顶天线（底座 + 鞭状杆） |
| `05_Lighting` | 26 | 全白组合大灯 ×2（深色底壳 / 双圆反射碗 ×2 / 双白炽灯泡 ×2 / 透明外罩 / 白色前转向灯）、矩形尾灯 ×2（黑框 / 红灯罩 / 透明倒车灯 / 琥珀转向灯 / 侧面包角黑框 + 红灯罩） |
| `06_Mirrors` | 10 | 黑色镜壳、黑色边框、镜片、支臂、底座 ×2 |
| `07_Wheels` | 60 | 集合本身 0 对象，含 4 个子集合 `Wheel_FL/FR/RL/RR`（各 14 件 + 1 Empty 父级） |
| `08_Interior` | 92 | 仪表台（主体/下饰板/中控面板/手套箱盖/仪表罩/银色仪表外框/暗色表盘底板/双圆表（表盘/银圈/中心轴/红针）/3 个指示块）、中控（双出风口/收音机头/显示屏/双旋钮/三空调旋钮 + 刻度）、四辐方向盘（轮缘/4 辐/空白喇叭盖/转向柱/双拨杆）、中央通道（通道体/挡杆防尘套/挡杆/挡把/手刹防尘套/手刹杆/手刹握把）、前排双座椅（导轨/坐垫/织物嵌片/侧翼/靠背/背嵌片/背侧翼/头枕）、后排三座长椅（坐垫/嵌片/靠背/背嵌片/3 头枕）、后搁物板、车内后视镜（杆/壳/镜片）、门板（卡/织物上饰/扶手/手摇窗摇柄（轴/臂/柄））、地毯、前围板、顶衬 |
| `09_Chassis_And_Undertray` | 11 | 底盘护板、左右侧纵梁、轮舱衬板/背板 ×4 |
| `10_Rear_Bumper_And_Diffuser` | 6 | 黑色环绕式后保险杠带、左右红色反光条、单出排气（前段管/镀铬尾管/管口） |
| `11_Front_Bumper_And_Lip` | 8 | 黑色环绕式前保险杠带、下进气口网、黑色下护板、空白格栅（黑框/深色底/3 条横格栅条） |

另有 **`STUDIO` 集合（11 个对象：1 个无缝影棚 `STUDIO_Cyclorama` + 6 盏灯 + 4 个相机）不属于车**，导出前必须删除或排除。

默认场景状态：活动相机 `CAM_01_Front34`，1600×1000，Cycles GPU/Metal，96 samples，AgX Medium High Contrast，曝光 −0.05。

关键建模数值（按公开桑塔纳 2003 数据校准）：

- 公开尺寸：长 4.546 m、宽 1.710 m（不含后视镜）、高 1.427 m，轴距 2.548 m，前/后轮距 1.414 / 1.422 m，轮胎 195/60 R14（6J×14 钢轮毂）。
- 建模取值：车身主壳 `Y_FRONT = −2.200`、`Y_REAR = +2.200`（漆面本体长 4.400，黑色前后杠带外缘恰好到 ±2.273，总长 4.546）；最大半宽 0.855；车顶最高 1.427（`Canopy_RoofAndPillars`，平顶段 Y 0.28…0.52）；前/后轮拱半径 0.352；四轮轮心 (±0.7070, −1.393, 0.295) / (±0.7110, +1.155, 0.295)。
- 外观特征位置：大灯底壳中心 X ±0.545、Z 0.612（半宽 0.182、半高 0.066），外罩 0.176×0.061，白色前转向灯 X ±0.694；格栅 Z 0.628（半宽 0.345、半高 0.054）；前杠带 Z 0.290…0.520、外缘 Y −2.273（下进气口 Y −2.278…−2.262、Z 0.362…0.437；下护板 Y −2.277…−2.183、Z 0.210…0.290）；后杠带 Z 0.290…0.520、外缘 Y +2.273；尾灯中心 X ±0.545、Z 0.700（0.190×0.086），侧面包角 Y 2.115；后反光条 X ±0.600、Z 0.400；排气尾管 X 0.420、Z 0.235、口部 Y 2.286；防擦条 Z 0.620；门把手 Z 0.845（前门 Y −0.210 / 后门 Y 0.640）；侧转向灯 Y −0.860、Z 0.730；后视镜镜壳中心 (±0.968, −0.560, 0.988)，外缘 X ±1.007；车顶天线底座 Y 1.030、尖端 Z 1.792；前风挡 Y −0.640…−0.170（底半宽 X 0.680 → 顶半宽 0.610）；后窗 Y 1.170…1.570（半宽系数 0.756 → 0.840）；侧窗下缘 s 0.995 → 上缘 0.775，B 柱 Y 0.055…0.165；座舱槽 Y −0.62…1.12、Z 0.26…1.58。
- 内饰位置：方向盘中心 (+0.370, −0.330, 0.885)、轮缘半径 0.190（四辐）；仪表台 (0, −0.500, 0.905)；车速表 (+0.462, 0.930) r 0.046、转速表 (+0.278, 0.930) r 0.040（表盘面前移到 y −0.340，位于暗色表盘底板前方）；手套箱盖 (−0.360, −0.360, 0.885)；前排座椅 X ±0.370、坐垫中心 Y −0.060；后排长椅坐垫中心 Y 0.700；挡杆 (0, −0.180)、手刹 (0.060, 0.240)。

---

## 4. 轮组结构与动画枢轴

四只轮组各自由空物体 `Wheel_xx_Root` 挂 14 个网格件，Root **在轮心、旋转/缩放为单位值**，子件局部变换也是单位值（几何已按轮心为原点摆放）。单只轮 **16,412 三角面**，四轮合计 **65,648**（占全车约 51%）。

单只轮 14 件精确命名（以 FL 为例）：

```
Wheel_FL_Tire               轮胎（195/60 R14 公路胎，带沟槽）
Wheel_FL_SidewallBead_I/O   胎壁环 ×2
Wheel_FL_RimBarrel          钢轮辋筒           Wheel_FL_RimBarrel_Back  轮辋内筒
Wheel_FL_RimLip             钢轮辋唇
Wheel_FL_Spokes             辐条（5 辐银色轮盖）
Wheel_FL_Hub                轮毂盘
Wheel_FL_CenterCap          空白中心盖（无 logo）  Wheel_FL_LugBolts        5 颗轮毂螺栓
Wheel_FL_BrakeDisc          刹车盘               Wheel_FL_BrakeDisc_Drilled 刹车盘钻孔点
Wheel_FL_BrakeHat           盘帽                 Wheel_FL_BrakeCaliper     灰色卡钳
```

**游戏内挂接要点**

- **滚动自转**：绕 `Wheel_xx_Root` 的 **局部 X 轴**旋转（车轮轴向沿 X），滚动角速度 `ω = v / R`（四轮 R = 0.295 m）。
- **转向**：前轮 Root 绕 **Z 轴**偏航；建议在引擎里给 FL/FR 各加一层 `Steering` 父节点再挂 Root，避免转向与滚动轴耦合。
- **卡钳陷阱**：`Wheel_xx_BrakeCaliper` 目前是 Root 的子级。真实车辆卡钳不随轮转——做旋转动画时把 `Wheel_xx_BrakeCaliper` 移到车身下（或单独挂到悬架节点），只让 `Tire / SidewallBead* / Rim* / Spokes / Hub / CenterCap / LugBolts / BrakeDisc* / BrakeHat` 绕 X 轴转。
- **四轮同规格**：前后轮轮胎 R 0.295 / 宽 0.195 / 轮辋 R 0.178 完全一致（仅刹车盘外径前 0.280 / 后 0.256 不同，卡钳半径 0.106…0.152），游戏中可只导出一个轮子资产实例化 4 次，省掉约 49k 三角面。

---

## 5. 进引擎前必须处理的 5 件事

### 5.1 删除影棚集合
`STUDIO` 的 11 个对象（`STUDIO_Cyclorama`、6 灯、4 相机）不属于车辆，导出时不要选中或直接删除。

### 5.2 22 个曲线对象转网格
下列 CURVE 对象带 bevel 截面，FBX/部分导出器不会把它们当网格输出，必须先 `Object ▸ Convert ▸ Mesh`（或 `bpy.ops.object.convert(target='MESH')`）：

```
DoorSeam_L_Bottom, DoorSeam_L_Front, DoorSeam_L_Mid, DoorSeam_L_Rear,
DoorSeam_R_Bottom, DoorSeam_R_Front, DoorSeam_R_Mid, DoorSeam_R_Rear,
Hood_Seam, Trunk_Seam,
RearWindow_Trim, Windshield_Trim, RoofDripRail_L, RoofDripRail_R,
SideWindow_Front_L_Trim, SideWindow_Front_R_Trim,
SideWindow_Rear_L_Trim, SideWindow_Rear_R_Trim,
Wiper_L_Arm, Wiper_L_Blade, Wiper_R_Arm, Wiper_R_Blade
```

转换后全车 **141,330 三角面**（已实测：259 个网格，与 GLB 三角化后一致）。

### 5.3 应用旋转与缩放
模型有 **43 个对象**带非单位旋转或缩放（后视镜支臂、天线杆、雨刷枢轴/臂/片、座椅与座椅嵌片、方向盘轮辐/喇叭盖/转向柱/拨杆、仪表指针、手刹杆/握把、挡杆、车内地毯上部分件等），导出前对全部对象执行 `Apply ▸ Rotation & Scale`（**不要 Apply Location**，轮组 Root 的位置就是轮心）。附录脚本已处理，实测后无残留。

### 5.4 展 UV（当前 0 个 UV 层）
模型的程序化材质基于 Object 坐标，所以 237 个车辆网格**都没有 UV**。如果只在引擎里用纯色/标量 PBR，可跳过；**只要要烘焙贴图或用法线/粗糙度贴图，必须先展 UV**。
- 脚本（附录）用 `Smart UV Project`（angle_limit 1.15 rad，island_margin 0.02）对全部网格逐个展开（含曲线转出的网格），实测约 0.9 s。
- 若要 2K 图集，建议展完 UV 后按材质组把对象 join 成 5–8 个大网格再烘焙，避免 259 个小 UV 岛打包浪费空间。

### 5.5 程序化材质处理（导出会丢或失真）
**8 个材质**在 Principled BSDF 的输入上接了程序化节点（均为 Object 坐标 Noise → Roughness 和/或 Normal 凹凸，**没有 Base Color 连线**），FBX/glTF 无法携带：

| 材质 | 被节点接管的输入 | 处理方式 |
|---|---|---|
| `Paint_MagicBlack_Metallic` | Roughness、Normal | 断开，用标量 roughness 0.22（清漆层 Coat 1.0 保留） |
| `Trim_Black_Plastic` | Roughness、Normal | 断开，roughness 0.54 |
| `Brake_Disc_Steel` | Roughness、Normal | 断开，roughness 0.33 |
| `Underbody_Plastic_Dark` | Normal | 断开 Normal，标量值本身正确 |
| `Tire_Rubber`、`Interior_Vinyl_Dark`、`Interior_Fabric_Grey`、`Interior_Carpet` | Normal（噪声凹凸） | 断开 Normal 即可，标量值本身正确 |

完整做法二选一：
1. **快速扁平化**（附录脚本已实现，实测可用）：断开 Base Color / Roughness / Normal 连线，保留原标量值即可。失去的是程序化噪声凹凸/粗糙度扰动，对大场景可接受。
2. **高质量烘焙**：先按 5.4 展 UV，Cycles 烘焙 Base Color / Roughness / Normal（或 AO）到 2K 图集，再导出带贴图模型。

---

## 6. 关键材质数值对照表（给引擎内重建材质用）

Blender 的 Base Color 为**线性 RGB**。34 个模型材质全部为 Principled BSDF，按外观完整列出如下：

| 材质名 | Base Color (线性 RGB) | Metallic | Roughness | 其他 |
|---|---|---:|---:|---|
| `Paint_MagicBlack_Metallic` | (0.008, 0.008, 0.010) | 0.45 | 0.22 | Coat 1.0，Coat Rough 0.025，Specular 0.55（魔力黑金属漆） |
| `Underbody_Plastic_Dark` | (0.012, 0.013, 0.016) | 0.0 | 0.58 | Specular 0.12（底盘护板/纵梁） |
| `Trim_Black_Plastic` | (0.010, 0.011, 0.013) | 0.0 | 0.54 | Specular 0.14（保险杠带/防擦条/门把手/后视镜/格栅条/滴水条/拨杆/天线） |
| `Intake_Dark` | (0.003, 0.003, 0.004) | 0.0 | 0.78 | Specular 0.07（下进气网/格栅底/轮舱衬板/刹车盘钻孔/排气口内壁） |
| `Rubber_Trim` | (0.011, 0.011, 0.012) | 0.0 | 0.62 | 风挡/后窗/侧窗密封饰条 |
| `Door_Seam` | (0.045, 0.046, 0.050) | 0.0 | 0.55 | 四门缝/机盖缝/后备箱缝 |
| `Glass_Windscreen` | (0.016, 0.022, 0.032) | 0.0 | 0.09 | **Alpha 0.58**，IOR 1.52，Coat 0.12，Specular 0.28（前风挡） |
| `Glass_Tinted_Auto` | (0.018, 0.024, 0.034) | 0.0 | 0.095 | **Alpha 0.68**，IOR 1.52，Coat 0.12，Specular 0.28（侧窗/后窗） |
| `Mirror_Glass` | (0.82, 0.84, 0.87) | 1.0 | 0.02 | 车外后视镜片/车内镜片 |
| `Headlight_ClearLens` | (0.90, 0.93, 1.0) | 0.0 | 0.01 | Alpha 0.35，Transmission 0.92，IOR 1.5，Coat 0.6 |
| `Headlight_Housing_Dark` | (0.015, 0.016, 0.019) | 0.4 | 0.32 | Coat 0.3 |
| `Headlight_Reflector_Chrome` | (0.82, 0.84, 0.88) | 1.0 | 0.08 | 双圆反射碗 |
| `Headlight_Bulb_White` | (0.88, 0.90, 0.92) | 0.0 | 0.12 | Emission (1.0, 0.96, 0.86) × 0.35（白炽灯泡） |
| `Indicator_Clear` | (0.85, 0.87, 0.88) | 0.0 | 0.10 | Coat 0.8，Coat Rough 0.04（全白转向灯罩：前转向灯 + 侧面转向灯） |
| `TailLight_Red` | (0.26, 0.002, 0.001) | 0.0 | 0.08 | Coat 1.0，Emission (0.75, 0.006, 0.0015) × 0.12（尾灯红罩/包角/后反光条） |
| `TailLight_Amber` | (0.42, 0.050, 0.001) | 0.0 | 0.08 | Coat 1.0，Emission (0.95, 0.055, 0.002) × 0.15（尾灯琥珀转向段） |
| `TailLight_Clear` | (0.72, 0.74, 0.76) | 0.0 | 0.10 | Coat 1.0，Coat Rough 0.03（倒车灯） |
| `Tire_Rubber` | (0.016, 0.016, 0.017) | 0.0 | 0.76 | Specular 0.32 |
| `Rim_Steel_Painted` | (0.12, 0.125, 0.13) | 0.6 | 0.42 | Coat 0.2（钢轮辋筒/轮辋唇） |
| `Rim_Silver` | (0.72, 0.74, 0.77) | 0.85 | 0.34 | Specular 0.55（5 辐轮盖/轮毂盘） |
| `Rim_Silver_Bright` | (0.82, 0.83, 0.85) | 0.95 | 0.14 | 空白中心盖 |
| `Rim_Barrel_Dark` | (0.08, 0.082, 0.088) | 0.85 | 0.36 | 轮辋内筒 |
| `Chrome_Polished` | (0.86, 0.87, 0.90) | 1.0 | 0.045 | 轮毂螺栓/排气尾管 |
| `Aluminum_Satin` | (0.58, 0.60, 0.63) | 1.0 | 0.28 | 排气前段管 |
| `Brake_Disc_Steel` | (0.46, 0.46, 0.48) | 1.0 | 0.33 | 刹车盘 |
| `Brake_Hat` | (0.10, 0.10, 0.11) | 0.85 | 0.38 | 盘帽 |
| `Brake_Caliper_Grey` | (0.18, 0.185, 0.20) | 0.5 | 0.34 | Coat 0.3（灰色卡钳） |
| `Interior_Vinyl_Dark` | (0.020, 0.020, 0.022) | 0.0 | 0.58 | Coat 0.05（座椅侧翼/头枕/仪表台主体/门扶手/方向盘轮缘/挡把/手刹） |
| `Interior_Fabric_Grey` | (0.105, 0.110, 0.118) | 0.0 | 0.88 | 灰色花纹织物（座椅嵌片/门板上饰/顶衬） |
| `Interior_Plastic_Dark` | (0.013, 0.013, 0.015) | 0.0 | 0.52 | 仪表台下饰板/中控/门板卡/方向盘盖与辐条/座椅导轨/手摇柄/搁物板 |
| `Interior_Carpet` | (0.020, 0.021, 0.023) | 0.0 | 0.86 | 地毯 |
| `Interior_Trim_Silver` | (0.62, 0.64, 0.67) | 0.9 | 0.22 | 仪表盘银框/表圈/收音机旋钮/空调刻度/挡杆 |
| `Interior_GaugeFace` | (0.015, 0.015, 0.018) | 0.0 | 0.18 | 表盘底板/表盘罩/收音机显示屏 |
| `Interior_GaugeNeedle` | (0.75, 0.16, 0.02) | 0.0 | 0.35 | 红色指针/仪表小指示块 |

> 说明：无未使用材质；`materials.py` 中定义的 34 个模型材质全部被场景使用。

导出后透明材质在 glTF 中会自动成 `BLEND`（已实测：`Headlight_ClearLens`、`Glass_Tinted_Auto`、`Glass_Windscreen` 共 3 个）。FBX 不带 alpha 模式，需要引擎里手动设为 Transparent。

---

## 7. 导出步骤（已实测）

环境：Blender 5.3.1 / macOS Apple M4。实测 FBX **4.00 MB**（脚本用 `FBX_SCALE_ALL`，入引擎后若尺寸差 100 倍改用 `FBX_SCALE_UNITS`）、GLB **4.57 MB**，全程约 **1.1 s**。

导出后实测统计：259 个网格、**141,330 三角面**（Blender 侧与 GLB 三角化后一致）、34 个材质、263 个 GLB 节点、4 个 `Wheel_xx_Root` 层级保留、3 个 BLEND 透明材质，glTF 导出无警告。

> 轮舱背板 `WheelWell_Back_*` 为单面三角扇（材质默认双面渲染 `use_backface_culling = False`），不生成反向重复三角形，避免 glTF 导出报 "Mesh ... is not valid"。

### 7.1 手动导出要点
1. 打开 `Volkswagen_Santana_2003.blend`，另存副本（脚本会改动数据，别覆盖源文件）。
2. 删除 `STUDIO` 集合全部对象；把 22 个 Curve 转 Mesh；全选模型对象 `Ctrl+A ▸ Rotation & Scale`。
3. 需要贴图则先展 UV（5.4）；处理程序化材质（5.5）。
4. 导出 FBX：`Selected Objects`，Forward `−Z`、Up `Y`，`Apply Scalings: FBX Units Scale`，`Object Types: Empty + Mesh`，`Path Mode: Auto`。这样 Blender 的 **−Y 车头**对应 FBX 的 +Z（Unity 前向），到引擎里核对一次朝向即可。若引擎导入后尺寸差 100 倍或朝向不对，改 `Apply Scalings` 为 `FBX All` / 检查导入器的单位换算与轴向设置。
5. 导出 glTF：`Format: glTF Binary (.glb)`，勾选 `+Y Up`，材质 `Export`。GLB 下透明材质自动为 BLEND，四个 `Wheel_xx_Root` 层级保留。

### 7.2 可直接复用的脚本（写入 `exports/` 外的临时位置或 `source/scripts/export_game_asset.py` 后运行）

```python
import bpy, os, time
ROOT = "source/vehicles/santana_2003"
OUT  = os.path.join(ROOT, "exports"); os.makedirs(OUT, exist_ok=True)
bpy.ops.wm.open_mainfile(filepath=os.path.join(ROOT, "source", "Volkswagen_Santana_2003.blend"))

# 1) 删影棚
st = bpy.data.collections.get("STUDIO")
if st:
    for o in list(st.all_objects):
        bpy.data.objects.remove(o, do_unlink=True)

# 2) 曲线转网格（22 个）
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
    filepath=os.path.join(OUT, "Santana_game.fbx"), use_selection=True,
    object_types={'EMPTY', 'MESH'}, axis_forward='-Z', axis_up='Y',
    apply_scale_options='FBX_SCALE_ALL', bake_space_transform=False,
    path_mode='AUTO', embed_textures=False, mesh_smooth_type='FACE')
bpy.ops.export_scene.gltf(
    filepath=os.path.join(OUT, "Santana_game.glb"), export_format='GLB',
    use_selection=True, export_yup=True, export_apply=True,
    export_materials='EXPORT')
print("exported to", OUT)
```

> 该脚本不保存 `.blend`，只读取并导出，源工程不会被改动。

---

## 8. 入引擎速查

| 引擎 | 推荐格式 | 尺寸与朝向 | 材质注意 | 轮组 |
|---|---|---|---|---|
| **Unity** | FBX | 1 unit = 1 m，Scale 1。FBX 按 −Z Forward / Y Up 导出时车头对应 +Z；若导入后车头不在 +Z，在 Model Inspector 里调 Rotation 或用 `Bake Axis Conversion`。Target 约 2.01 × 4.56 × 1.79 m（车高不含天线 1.43，车壳本体 1.71 × 4.40） | 从 FBX 提取材质后改 URP/HDRP Lit：车漆开 Clear Coat，玻璃改 Transparent（alpha 0.58/0.68），尾灯/灯泡用 Emission | 4 个 `Wheel_xx_Root` 作为子 Transform 保留；碰撞用 WheelCollider + 半径 0.295 |
| **Unreal 5** | FBX | 导入时开 `Convert Scene`，米→厘米，模型约 **201 × 456 × 179 cm**（车高不含天线 143，车壳本体约 171 × 440 cm）；车头方向以导入结果为准，需要时绕 Z 旋转对齐 +X（或勾 `Force Front XAxis`） | 玻璃改 Translucent + 高 Specular；车漆用 Clear Coat 着色模型；尾灯/灯泡 Emissive 接灯光函数 | 静态网格可拆成车身 + 4 轮；蓝图里用轮心位置驱动 |
| **Godot 4** | **GLB 优先** | glTF 1 unit = 1 m，+Y Up；Blender 的 −Y 车头在 glTF 中为 **+Z**，Godot 车辆脚本常用 −Z 为前，可给模型根节点加 Y 轴 180° 旋转 | StandardMaterial3D：透明材质自动为 Alpha 混合；清漆可用 Clearcoat；Emissive 直接可用 | 节点名 `Wheel_xx_Root` 保留，可直接 `get_node` 取用 |

通用建议：无论哪个引擎，导入后先核对三个数——总长约 4.56 m（车壳本体 4.40 + 前后杠带）、车高约 1.43 m（不含车顶天线）、轮心高度 0.295 m；不对就检查导入缩放/单位换算，而不是改模型本身。

---

## 9. 游戏内使用建议

1. **拆件导出**（比整体一个网格更好用）：
   - `Body`：`Body_Shell` + `Canopy_RoofAndPillars` + 黑色包围/饰件 + 底盘件（静态）
   - `Wheels`：4 个 `Wheel_xx_Root` 子树（四轮同规格，导出一个轮子资产实例化 4 次即可）
   - `Interior`：`08_Interior`（座舱视角/破坏时可单独控制）
   - `Glass`：`02_Glazing`（风挡 + 侧窗 + 后窗，可单独控制透明度/破碎）
   - `Lights`：`05_Lighting` 里的灯罩与发光件（组合大灯反射碗/灯泡、尾灯红/倒车/琥珀段需独立材质槽）
2. **LOD 建议**（当前 141k 三角面适合英雄车/展厅）：
   - LOD0：141k（现状）
   - LOD1 ≈ 40–55k：四轮先在 Wheel 资产层减面（每轮 16.4k → 3–4k），`Body_Shell` 与 `Canopy_RoofAndPillars`（合计 23.2k）保持，内饰减半
   - LOD2 ≈ 10–18k：去掉内饰与看不见的底盘/刹车内件（刹车盘、钻孔点、卡钳内侧、轮辋内筒）
   - LOD3 ≈ 3–5k：仅外观轮廓 + 烘焙法线；远景用公告板
   - **隐藏面优先删**：轮毂轴内侧、轮辋内筒 `RimBarrel_Back`、刹车盘背侧、内饰地毯下表面、`Canopy_Headliner`
3. **材质合并**：34 个材质对单台英雄车没问题；同屏多车时建议合并为 6–8 个共享组（车漆 / 黑塑料 / 金属 / 玻璃 / 灯 / 内饰 / 轮组 / 刹车）。
4. **碰撞体**：不要用 259 个零件直接做碰撞。建议车身一个凸包或盒体（约 1.7 × 4.5 × 1.4 m，略收窄），四轮用圆柱/胶囊（R 0.295 × W 0.195），其余忽略。
5. **可动件接口**：
   - 车轮：`Wheel_xx_Root` 绕局部 X 自转；前轮转向另建 Steering 节点绕 Z。
   - 卡钳：先按第 4 节从轮组子树拆到车身/悬架节点，再启用车轮自转。
   - 车门/机盖/后备箱盖目前是独立网格但未切铰链、无骨骼动画，需要动画时按对象名单独选件绑定即可。
   - 外拉式门把手 `DoorHandle_{L,R}_{Front,Rear}` 已独立成件，可做拉动动画；手摇窗摇柄 `Interior_WindowCrank_{L,R}_{Arm,Knob}` 同理。
6. **灯光点亮**：`TailLight_Red`（尾灯红罩 + 包角 + 后反光条）、`TailLight_Clear`（倒车灯）、`TailLight_Amber`（尾灯琥珀转向段）、`Indicator_Clear`（前转向灯 + 侧转向灯）、`Headlight_Bulb_White`（大灯灯泡）已分开命名，引擎里复制材质实例改 Emission 即可做刹车/倒车/转向/大灯点亮。

---

## 10. 已知限制与验收清单

已知限制：
- 无 UV、无 LOD、无骨骼/动画、无碰撞体（均按第 9 节自行生成）。
- 34 个程序化材质在 FBX/glTF 中只能带标量近似（车漆粗糙度扰动/噪声凹凸需烘焙才能保留）。
- 玻璃是 alpha 半透明（非折射），大灯透明罩同理；引擎中按透明材质处理。
- 无任何品牌标识/文字对象（车标、VW 徽标、SANTANA/上海大众 字样、轮心盖 logo、车牌文字均未建模）。
- 文件名与场景标题仍含 `Volkswagen_Santana_2003` 作为工程标识，模型表面无对应文字。
- 本车无原模型参考套件，造型为按公开尺寸程序化重建的近似 2003 款普桑比例，非 1:1 复刻；后制动器按统一结构建模为盘式（实车为鼓式），属结构简化。

进引擎前检查清单：
- [ ] `STUDIO` 已删除或未选中导出
- [ ] 22 个 Curve 已转 Mesh
- [ ] 所有对象 Rotation & Scale 已应用（Location 保留，轮心不偏移）
- [ ] 需要贴图时已生成 UV（当前 0 层）
- [ ] 8 个程序化材质已断开节点连线或已烘焙
- [ ] 导入后核对：长 ≈ 4.56、宽 ≈ 2.01（车身 1.71）、高 ≈ 1.43（不含天线，含天线 1.79）；轮心高 ≈ 0.295；轴距 2.548；轮距 1.414 / 1.422
- [ ] 玻璃/灯罩材质在引擎中设为透明模式
- [ ] 若启用轮子自转，`BrakeCaliper` 已从旋转子树移出

---

## 11. 从脚本重建工程（可选）

整个模型由 `source/scripts/build_santana.py` 程序化生成，可随时重建并覆盖 `.blend` 与清单：

```bash
cd source/vehicles/santana_2003
# 完整构建 + 4 张 96-sample 渲染（约 56 s，Apple M4 实测）
SAN_STAGE=full SAN_RENDER=1 SAN_SAMPLES=96 \
  /Applications/Blender.app/Contents/MacOS/Blender -b --python source/scripts/build_santana.py
```

产物落点：`.blend` → `source/`；渲染 → `renders/`；清单 → `docs/`；调试预览 → `preview/`（不进仓库）。只用 `SAN_STAGE=full`（不设 `SAN_RENDER=1`）可在约 1.7 s 内只重建 `.blend` 与清单。

参考使用边界：本车没有原模型参考套件，仅用公开桑塔纳 2003 尺寸/轴距/轮距/轮胎规格校准比例，未导入任何参考 OBJ/MTL/贴图。`.blend` 无外部链接依赖，可直接拷贝到其他机器打开。

## 12. 驾驶位（车内驾驶员）几何基准（2026-12-22 更新）

驾驶位按参考驾驶者（`source/vehicles/tools/ergonomics.py` 的 Dr_170 + 低矮车用短盔）解算后调整，装车放角色时以此为准：

| 项 | 值 |
|---|---|
| 座椅偏移 | `SEAT_DY = −0.125` / `SEAT_DZ = −0.027`（`source/scripts/interior.py`） |
| 连带改动 | 无 |
| 驾驶位 H 点（坐垫面上方 0.08 m） | 车辆世界坐标，见 `source/vehicles/tools/dump_cockpit_table.py` 输出 |
| 肩→腕（轮缘 9:30 / 2:30 握点） | 0.534 m（上限 0.60，目标 ≤ 0.58） |
| 头盔顶→顶棚净空 | 0.030 m（F40 取物理极限 0.015） |
| 座椅框架 | 靠背高 0.600 → 0.738 m，靠背上沿高出参考驾驶者肩线 0.100 m，头枕中心落在头心下方 0.020 m（`SEAT_BACK_CZ / SEAT_BACK_H / SEAT_HEAD_OFFSET`） |
| 座舱相机（驾驶者眼位） | `source/vehicles/tools/render_cockpit.py`：俯角 12°、水平 FOV 90°、1600×1000 |

整车尺寸、三角面数与导出规格未受此次调整影响。

