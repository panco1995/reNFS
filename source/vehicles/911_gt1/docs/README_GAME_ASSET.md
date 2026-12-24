# GT1 重建模型 — 游戏资产使用说明（Game Asset README）

所属项目：**reNFS** ｜ 资产目录：`source/vehicles/911_gt1/`

本文件面向把模型接入游戏引擎的场景（Unity / Unreal / Godot 等）。包含模型硬参数、场景结构、轮组枢轴、导出前必须处理的项、材质对照表、已实测的导出流程和入引擎注意事项。

> 模型是从零重建的程序化可编辑工程，**不含**原参考 OBJ/贴图，也不含任何品牌标识（无盾徽、无 PORSCHE 字样；前风挡遮阳条为纯黑 vinyl，尾翼翼面为纯碳纤维）。

---

## 1. 文件清单

| 路径（相对资产目录 `source/vehicles/911_gt1/`） | 说明 |
|---|---|
| `README.md` | 资产目录总览（一页索引） |
| `source/Porsche_911_GT1.blend` | 主工程（Blender 5.3 制作）。含完整模型、程序化 PBR 材质、影棚 `STUDIO`、4 个相机 |
| `source/scripts/` | 全部建模脚本（可重新生成整个工程，见第 11 节） |
| `renders/01_front_three_quarter.png` … `05_interior_driver_view.png` | 5 张验证渲染（4 张外观 + 1 张驾驶员视角，Cycles，96 samples，1600×1000） |
| `renders/00_contact_sheet.jpg` | 四视图联系表 |
| `docs/PARTS_MANIFEST.md` / `docs/parts_manifest.csv` | 逐对象零件清单（名称、类型、父级、材质、面数、尺寸） |
| `docs/README_GAME_ASSET.md` | 本文件（游戏导出/入引擎说明） |
| `exports/` | 本仓库不保留空目录；游戏 GLB 由 `make vehicles` 导出到仓库根 `assets/vehicles/911_gt1/exports/` |

---

## 2. 模型硬参数

| 项目 | 数值 |
|---|---|
| 单位 | 1 Blender unit = 1 米（场景已设 Metric / Scale 1.0） |
| 朝向 | **+X = 车左（L），−X = 车右（R），−Y = 车头，+Z = 上**（Blender 标准正面朝 −Y） |
| 总尺寸（宽 × 长 × 高） | **2.071 × 4.883 × 1.271 m**（含后视镜/天线；车体本身宽约 2.06 m；**温室已抬高 0.25 m 以容纳驾驶员**，比 NFS5 参考包围盒高 0.196 m） |
| 包围盒 | X −1.0355 … +1.0355；Y −2.4410 … +2.4415；Z 0.0000 … +1.2714 |
| 原点 | 世界 (0, 0, 0)，位于车长中部、**地面 Z = 0**；四轮已落地 |
| 轴距 | 2.625 m（前轴 Y = −1.280，后轴 Y = +1.345） |
| 轮心坐标（世界系） | `Wheel_FL_Root (+0.845, −1.280, 0.331)`、`Wheel_FR_Root (−0.845, −1.280, 0.331)`、`Wheel_RL_Root (+0.848, +1.345, 0.340)`、`Wheel_RR_Root (−0.848, +1.345, 0.340)` |
| 轮胎 | 前：R 0.331 m，宽 0.275 m；后：R 0.340 m，宽 0.315 m（光头赛胎） |
| 轮距 | 轮心距 前 1.690 / 后 1.696 m；胎壁外缘 前 1.965 / 后 2.011 m |
| 网格对象 | 270 个 MESH（**136,760 三角面**） |
| 曲线对象 | 16 个 CURVE（饰条、门缝、灯圈、防滚架等），转网格后合计 **146,428 三角面** |
| 空物体 | 4 个（`Wheel_xx_Root`，轮组枢轴） |
| 材质 | 35 个模型材质（全部 Principled BSDF，无外部贴图/无图片依赖；另 1 个 `Studio_Cyclorama` 属于影棚） |
| 修改器 | 0（布尔/倒角均已应用，导出无需再应用修改器） |
| UV | **0 个 UV 层**（程序化材质用 Object 坐标，无需 UV；进引擎要贴图/烘焙时必须先展 UV，见 5.4） |
| 外部依赖 | 无：`libraries = 0`，`images = 0`，字体已不依赖（无文字对象） |

---

## 3. 场景与集合结构

根集合 `GT1_Porsche_911` 下 13 个功能集合，共 **290 个模型对象**（270 Mesh + 16 Curve + 4 Empty）：

| 集合 | 对象数 | 说明 |
|---|---:|---|
| `01_Body_Shell` | 2 | 车身主壳（带座舱槽与四个轮拱布尔）、车顶/立柱壳 |
| `02_Glazing` | 4 | 前风挡、左右侧窗、前风挡黑色遮阳条（纯黑，无字） |
| `03_Trim_And_Seals` | 14 | 窗框/机盖饰条、门缝、门把手、油箱盖、天线 |
| `04_Aero_And_Vents` | 44 | 车顶进气罩、引擎盖散热板、翼子板百叶、侧进气、侧裙、引擎盖百叶 |
| `05_Lighting` | 32 | 圆形大灯组、尾灯组（红/琥珀灯罩、LED 条、中央雨灯） |
| `06_Mirrors` | 8 | 速度黄后视镜壳、镜片、边框、支臂 |
| `07_Wheels` | 60 | 集合本身 0 对象，含 4 个子集合 `Wheel_FL/FR/RL/RR`（各 14 件 + 1 Empty 父级） |
| `08_Interior` | 58 | 仪表台、双圆表、方向盘、桶椅、红色饰条、黄色安全带、防滚架、踏板、中央通道、地板 |
| `09_Chassis_And_Undertray` | 11 | 底盘护板、侧纵梁、轮舱衬板/背板 |
| `10_Exhaust` | 10 | 双出排气尾嘴、内喉、管、卡箍、吊耳 |
| `11_Rear_Wing` | 15 | 尾翼主翼、端板、双天鹅颈支柱、脚座、加强片（无字） |
| `12_Front_Splitter_And_Intakes` | 19 | 碳纤维前唇、端板、拉杆、前进气口 |
| `13_Rear_Diffuser` | 13 | 后下包围、扩散器斜坡、7 片鳍、拉杆 |

另有 **`STUDIO` 集合（11 个对象：1 个圆形无缝影棚 `STUDIO_Cyclorama` + 6 盏灯 + 4 个相机）不属于车**，导出前必须删除或排除。

默认场景状态：活动相机 `CAM_01_Front34`，1600×1000，Cycles GPU/Metal，96 samples，AgX Medium High Contrast，曝光 −0.05。

---

## 4. 轮组结构与动画枢轴

四只轮组各自由空物体 `Wheel_xx_Root` 挂 14 个网格件，Root **在轮心、旋转/缩放为单位值**，子件局部变换也是单位值（几何已按轮心为原点摆放）。单只轮 16,340 三角面，四轮合计 65,360（占全车约 48%）。

单只轮 14 件精确命名（以 FL 为例）：

```
Wheel_FL_Tire               轮胎（光头胎）
Wheel_FL_SidewallBead_I/O   胎壁环 ×2
Wheel_FL_RimBarrel          轮辋筒               Wheel_FL_RimBarrel_Back  轮辋内筒
Wheel_FL_RimLip             抛光轮唇
Wheel_FL_Spokes             五辐
Wheel_FL_Hub                轮毂盘
Wheel_FL_CenterLockNut      红色六角中央锁止螺母  Wheel_FL_CenterLockCap   金色中心盖
Wheel_FL_BrakeDisc          刹车盘               Wheel_FL_BrakeDisc_Drilled 刹车盘钻孔点
Wheel_FL_BrakeHat           盘帽                 Wheel_FL_BrakeCaliper     红色卡钳
```

**游戏内挂接要点**

- **滚动自转**：绕 `Wheel_xx_Root` 的 **局部 X 轴**旋转（车轮轴向沿 X），滚动角速度 `ω = v / R`（前 R=0.331，后 R=0.340）。
- **转向**：前轮 Root 绕 **Z 轴**偏航；建议在引擎里给 FL/FR 各加一层 `Steering` 父节点再挂 Root，避免转向与滚动轴耦合。
- **卡钳陷阱**：`Wheel_xx_BrakeCaliper` 目前是 Root 的子级。真实车辆卡钳不随轮转——做旋转动画时把 `Wheel_xx_BrakeCaliper` 移到车身下（或单独挂到悬架节点），只让 `Tire / Rim* / Spokes / Hub / CenterLock* / SidewallBead* / BrakeDisc*` 绕 X 轴转。`BrakeDisc / BrakeDisc_Drilled / BrakeHat` 应随轮转。
- **四个轮组几何完全相同**（前 R0.331 / 后 R0.340，宽度不同）：游戏中可导出前后两个轮子资产各实例化 2 次，比 4 套独立网格省约 32k 三角面。

---

## 5. 进引擎前必须处理的 5 件事

### 5.1 删除影棚集合
`STUDIO` 的 11 个对象（`STUDIO_Cyclorama`、6 灯、4 相机）不属于车辆，导出时不要选中或直接删除。

### 5.2 16 个曲线对象转网格
下列 CURVE 对象带 bevel 截面，FBX/部分导出器不会把它们当网格输出，必须先 `Object ▸ Convert ▸ Mesh`（或 `bpy.ops.object.convert(target='MESH')`）：

```
Windshield_Trim, EngineCover_Trim, SideWindow_L/R_Trim,
DoorSeam_L/R, Headlight_L/R_Bezel, Headlight_L/R_Gasket,
Interior_Gauge_1/2_Bezel, Interior_RollBar_MainHoop,
Interior_RollBar_HarnessBar, Interior_RollBar_Brace_L/R
```

转换后全车 **146,396 三角面**（已实测：286 个网格，与 GLB 三角化后一致）。

### 5.3 应用旋转与缩放
模型有 **93 个对象**带非单位旋转或缩放（车灯组、车顶进气罩叶片等），另有 `RoofScoop_Vane_1 / _2` 带极小非 1 缩放（(0.01, 0.056, 0.01)）。导出前对全部对象执行 `Apply ▸ Rotation & Scale`（**不要 Apply Location**，轮组 Root 的位置就是轮心）。附录脚本已处理，实测后无残留。

### 5.4 展 UV（当前 0 个 UV 层）
模型的程序化材质基于 Object 坐标，所以 270 个网格**都没有 UV**。如果只在引擎里用纯色/标量 PBR，可跳过；**只要要烘焙贴图或用法线/粗糙度贴图，必须先展 UV**。
- 脚本（附录）用 `Smart UV Project`（angle_limit 1.15 rad，island_margin 0.02）对全部网格逐个展开，实测 270 个对象约 0.6 s。
- 若要 2K 图集，建议展完 UV 后按材质组把对象 join 成 5–8 个大网格再烘焙，避免 270 个小 UV 岛打包浪费空间。

### 5.5 程序化材质处理（导出会丢或失真）
**9 个材质**在 Principled BSDF 的输入上接了程序化节点，FBX/glTF 无法携带（`Carbon_Weave` 的 Base Color 直接连 Checker，若不处理导出会变默认灰白！）：

| 材质 | 被节点接管的输入 | 处理方式 |
|---|---|---|
| `Carbon_Weave` | Base Color、Normal | **必须**断开并写入深色底值；最好烘焙碳纤维斜纹 |
| `Paint_SpeedYellow` | Roughness、Normal | 断开，用标量 roughness 0.20 |
| `Trim_Black_Plastic` | Roughness、Normal | 断开，roughness 0.54 |
| `Brake_Disc_Steel` | Roughness、Normal | 断开，roughness 0.33 |
| `Carbon_Matte`、`Tire_Rubber`、`Metal_Dark`、`Interior_Leather_Black`、`Interior_Alcantara_Charcoal` | Normal（噪声凹凸） | 断开 Normal 即可，标量值本身正确 |

完整做法二选一：
1. **快速扁平化**（附录脚本已实现，实测可用）：断开 Base Color / Roughness / Normal 连线，`Carbon_Weave` 写入 base (0.010, 0.011, 0.014)、metallic 0.0、roughness 0.62；其余材质保留原标量值。失去的是程序化噪声凹凸/碳纤维棋盘纹，对大场景可接受。
2. **高质量烘焙**：先按 5.4 展 UV，Cycles 烘焙 Base Color / Roughness / Normal（或 AO）到 2K 图集，再导出带贴图模型。

---

## 6. 关键材质数值对照表（给引擎内重建材质用）

Blender 的 Base Color 为**线性 RGB**。本表覆盖 21 个主要外观材质；其余 14 个（`Banner_Black_Vinyl`、`Brake_Disc_Steel`、`Brake_Hat`、`Door_Seam`、`Interior_*` 6 个、`Metal_Dark`、`Rim_Barrel_Dark`、`Rubber_Trim`）均为普通标量 Principled（Base / Metallic / Roughness 即可复现）。

| 材质名 | Base Color (线性 RGB) | Metallic | Roughness | 其他 |
|---|---|---:|---:|---|
| `Paint_SpeedYellow` | (0.66, 0.38, 0.004) | 0.06 | 0.20 | Coat 1.0，Coat Rough 0.02（速度黄清漆） |
| `Carbon_Weave` | 棋盘 #0B0C0F ↔ #1A1B1F 平均≈(0.010, 0.011, 0.014) | 0.0 | 0.62 | 原为 45° 斜纹棋盘（scale 95），Specular 0.105 |
| `Carbon_Matte` | (0.012, 0.013, 0.016) | 0.0 | 0.58 | |
| `Trim_Black_Plastic` | (0.010, 0.011, 0.013) | 0.0 | 0.54 | |
| `Intake_Dark` | (0.003, 0.003, 0.004) | 0.0 | 0.78 | 进气格栅内部 |
| `Tire_Rubber` | (0.016, 0.016, 0.017) | 0.0 | 0.76 | |
| `Rim_Silver` | (0.80, 0.81, 0.83) | 0.88 | 0.36 | 五辐主体 |
| `Rim_Silver_Bright` | (0.82, 0.83, 0.85) | 1.0 | 0.09 | 抛光轮唇 |
| `Chrome_Polished` | (0.86, 0.87, 0.90) | 1.0 | 0.045 | 大灯圈等 |
| `Aluminum_Satin` | (0.58, 0.60, 0.63) | 1.0 | 0.28 | |
| `Anodized_Gold` | (0.72, 0.42, 0.06) | 0.9 | 0.24 | 轮心盖 |
| `Anodized_Red` / `Brake_Caliper_Red` | (0.52, 0.018, 0.012) / (0.55, 0.016, 0.012) | 0.85 / 0.3 | 0.24 / 0.26 | 锁止螺母 / 卡钳，带清漆 |
| `Mirror_Glass` | (0.82, 0.84, 0.87) | 1.0 | 0.02 | 后视镜片 |
| `Glass_Windscreen` | (0.016, 0.022, 0.032) | 0.0 | 0.02 | **Alpha 0.64**，IOR 1.52，Coat 1.0 |
| `Glass_Tinted_Auto` | (0.018, 0.024, 0.034) | 0.0 | 0.025 | **Alpha 0.72**，侧窗 |
| `Headlight_ClearLens` | (0.90, 0.93, 1.0) | 0.0 | 0.01 | Alpha 0.55，Transmission 0.94 |
| `Headlight_Projector` | (0.85, 0.90, 1.0) | 0.4 | 0.06 | Emission (0.8, 0.88, 1.0) × 1.6 |
| `Indicator_Amber` | (0.90, 0.30, 0.02) | 0.0 | 0.08 | Alpha 0.85，Emission (1.0, 0.28, 0.02) × 0.7 |
| `TailLight_Red` | (0.26, 0.002, 0.001) | 0.0 | 0.08 | Emission (0.75, 0.006, 0.0015) × 0.16 |
| `TailLight_Amber` | (0.42, 0.050, 0.001) | 0.0 | 0.08 | Emission (0.95, 0.055, 0.002) × 0.20 |
| `TailLight_LED_Bar` | (0.75, 0.06, 0.01) | 0.0 | 0.20 | Emission (1.0, 0.06, 0.006) × 0.55 |

导出后透明材质在 glTF 中会自动成 `BLEND`（已实测：`Glass_Windscreen`、`Glass_Tinted_Auto`、`Headlight_ClearLens`、`Indicator_Amber` 共 4 个）。FBX 不带 alpha 模式，需要引擎里手动设为 Transparent。

---

## 7. 导出步骤（已实测）

环境：Blender 5.3.1 / macOS Apple M4。实测 FBX 4.03 MB（脚本用 `FBX_SCALE_ALL`，入引擎后若尺寸差 100 倍改用 `FBX_SCALE_UNITS`）、GLB 4.46 MB，全程约 2.1 s。

导出后实测统计：286 个网格、**146,428 三角面**（Blender 侧与 GLB 三角化后一致）、35 个材质、290 个 GLB 节点、4 个 `Wheel_xx_Root` 层级保留、4 个 BLEND 透明材质（`Indicator_Amber`、`Headlight_ClearLens`、`Glass_Tinted_Auto`、`Glass_Windscreen`），glTF 导出 0 警告。

> 轮舱背板 `WheelWell_Back_*` 为单面三角扇（材质默认双面渲染 `use_backface_culling = False`），不再生成反向重复三角形——重复面曾导致 glTF 导出报 "Mesh WheelWell_Back_* is not valid"（每轮多 44 个三角面，四轮共 176 个）。

### 7.1 手动导出要点
1. 打开 `Porsche_911_GT1.blend`，另存副本（脚本会改动数据，别覆盖源文件）。
2. 删除 `STUDIO` 集合全部对象；把 16 个 Curve 转 Mesh；全选模型对象 `Ctrl+A ▸ Rotation & Scale`。
3. 需要贴图则先展 UV（5.4）；处理程序化材质（5.5）。
4. 导出 FBX：`Selected Objects`，Forward `−Z`、Up `Y`，`Apply Scalings: FBX Units Scale`，`Object Types: Empty + Mesh`，`Path Mode: Auto`。这样 Blender 的 **−Y 车头**对应 FBX 的 +Z（Unity 前向），到引擎里核对一次朝向即可。若引擎导入后尺寸差 100 倍或朝向不对，改 `Apply Scalings` 为 `FBX All` / 检查导入器的单位换算与轴向设置。
5. 导出 glTF：`Format: glTF Binary (.glb)`，勾选 `+Y Up`，材质 `Export`。GLB 下透明材质自动为 BLEND，四个 `Wheel_xx_Root` 层级保留（已实测 290 节点 / 286 网格 / 146,428 三角面 / 35 材质 / 0 警告）。

### 7.2 可直接复用的脚本（写入 `scripts/export_game_asset.py` 后运行）

```python
import bpy, os, time
ROOT = "source/vehicles/911_gt1"
OUT  = os.path.join(ROOT, "exports"); os.makedirs(OUT, exist_ok=True)
bpy.ops.wm.open_mainfile(filepath=os.path.join(ROOT, "source", "Porsche_911_GT1.blend"))

# 1) 删影棚
st = bpy.data.collections.get("STUDIO")
if st:
    for o in list(st.all_objects):
        bpy.data.objects.remove(o, do_unlink=True)

# 2) 曲线转网格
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

# 5) 材质扁平化：断开程序化连线，写入标量近似值
FLAT_BASE = {"Carbon_Weave": (0.010, 0.011, 0.014, 1.0)}
for m in bpy.data.materials:
    if not m.use_nodes or not m.node_tree:
        continue
    nt = m.node_tree
    b = nt.nodes.get("Principled BSDF")
    if not b:
        continue
    for key in ("Base Color", "Roughness", "Normal"):
        for l in list(b.inputs[key].links):
            nt.links.remove(l)
    if m.name in FLAT_BASE:
        b.inputs["Base Color"].default_value = FLAT_BASE[m.name]
    if m.name == "Carbon_Weave":
        b.inputs["Metallic"].default_value = 0.0
        b.inputs["Roughness"].default_value = 0.62

# 6) 导出 FBX 与 GLB
bpy.ops.object.select_all(action='DESELECT')
for o in bpy.data.objects:
    o.select_set(True)
bpy.ops.export_scene.fbx(
    filepath=os.path.join(OUT, "GT1_game.fbx"), use_selection=True,
    object_types={'EMPTY', 'MESH'}, axis_forward='-Z', axis_up='Y',
    apply_scale_options='FBX_SCALE_ALL', bake_space_transform=False,
    path_mode='AUTO', embed_textures=False, mesh_smooth_type='FACE')
bpy.ops.export_scene.gltf(
    filepath=os.path.join(OUT, "GT1_game.glb"), export_format='GLB',
    use_selection=True, export_yup=True, export_apply=True,
    export_materials='EXPORT')
print("exported to", OUT)
```

> 该脚本不保存 `.blend`，只读取并导出，源工程不会被改动。

---

## 8. 入引擎速查

| 引擎 | 推荐格式 | 尺寸与朝向 | 材质注意 | 轮组 |
|---|---|---|---|---|
| **Unity** | FBX | 1 unit = 1 m，Scale 1。FBX 按 −Z Forward / Y Up 导出时车头对应 +Z；若导入后车头不在 +Z，在 Model Inspector 里调 Rotation 或用 `Bake Axis Conversion`。Target 约 2.07 × 4.88 × 1.27 m | 从 FBX 提取材质后改 URP/HDRP Lit：车漆开 Clear Coat，玻璃改 Transparent（alpha 0.64/0.72），尾灯/大灯用 Emission | 4 个 `Wheel_xx_Root` 作为子 Transform 保留；碰撞用 WheelCollider + 半径 0.331/0.340 |
| **Unreal 5** | FBX | 导入时开 `Convert Scene`，米→厘米，模型约 **207 × 488 × 127 cm**；车头方向以导入结果为准，需要时绕 Z 旋转对齐 +X（或勾 `Force Front XAxis`） | 玻璃改 Translucent + 高 Specular；车漆用 Clear Coat 着色模型；尾灯/大灯 Emissive 接灯光函数 | 静态网格可拆成车身 + 4 轮；蓝图里用轮心位置驱动 |
| **Godot 4** | **GLB 优先** | glTF 1 unit = 1 m，+Y Up；Blender 的 −Y 车头在 glTF 中为 **+Z**，Godot 车辆脚本常用 −Z 为前，可给模型根节点加 Y 轴 180° 旋转 | StandardMaterial3D：透明材质自动为 Alpha 混合；清漆可用 Clearcoat；Emissive 直接可用 | 节点名 `Wheel_xx_Root` 保留，可直接 `get_node` 取用 |

通用建议：无论哪个引擎，导入后先核对三个数——总长约 4.88 m、车高约 1.07 m、轮心高度约 0.33–0.34 m；不对就检查导入缩放/单位换算，而不是改模型本身。

---

## 9. 游戏内使用建议

1. **拆件导出**（比整体一个网格更好用）：
   - `Body`：`Body_Shell` + `Canopy_RoofAndPillars` + 所有空气动力件 + 底盘件（静态）
   - `Wheels`：4 个 `Wheel_xx_Root` 子树（前/后各出一个共享资产再实例化）
   - `Interior`：`08_Interior`（座舱视角/破坏时可单独控制）
   - `Glass`：`02_Glazing`（可单独控制透明度/破碎）
   - `Lights`：`05_Lighting` 里的灯罩与发光件（刹车灯、转向灯需独立材质槽）
2. **LOD 建议**（当前 146.4k 三角面适合英雄车/展厅）：
   - LOD0：146.4k（现状）
   - LOD1 ≈ 40–60k：四轮先在 Wheel 资产层减面（每轮 16k → 3–4k），`Body_Shell`（16.7k）保持，内饰减半
   - LOD2 ≈ 12–20k：去掉内饰与看不见的底盘/刹车内件（刹车盘、钻孔点、卡钳内侧、轮辋内筒）
   - LOD3 ≈ 3–5k：仅外观轮廓 + 烘焙法线；远景用公告板
   - **隐藏面优先删**：轮毂轴内侧、轮辋内筒 `RimBarrel_Back`、刹车盘背侧、内饰地毯下表面
3. **材质合并**：35 个材质对单台英雄车没问题；同屏多车时建议合并为 6–8 个共享组（车漆 / 碳纤维 / 黑塑料 / 金属 / 玻璃 / 灯 / 内饰 / 轮组）。
4. **碰撞体**：不要用 270 个零件直接做碰撞。建议车身一个凸包或盒体（约 2.0 × 4.86 × 1.25 m，略收窄），四轮用圆柱/胶囊（前 R 0.331 × W 0.275，后 R 0.340 × W 0.315），其余忽略。
5. **可动件接口**：
   - 车轮：`Wheel_xx_Root` 绕局部 X 自转；前轮转向另建 Steering 节点绕 Z。
   - 卡钳：先按第 4 节从轮组子树拆到车身/悬架节点，再启用车轮自转。
   - 车门/引擎盖/尾翼目前是独立网格但未切铰链、无骨骼动画，需要动画时按对象名单独选件绑定即可。
6. **刹车灯/转向灯**：`TailLight_Red`、`TailLight_Amber`、`TailLight_LED_Bar`、`Indicator_Amber` 已分开命名，引擎里复制材质实例改 Emission 即可做刹车/转向点亮。

---

## 10. 已知限制与验收清单

已知限制：
- 无 UV、无 LOD、无骨骼/动画、无碰撞体（均按第 9 节自行生成）。
- 35 个程序化材质在 FBX/glTF 中只能带标量近似（碳纤维棋盘纹/噪声凹凸需烘焙才能保留）。
- 玻璃是 alpha 半透明（非折射），大灯透明罩同理；引擎中按透明材质处理。
- 无任何品牌标识/文字对象（需求变更后已移除盾徽与 PORSCHE 字样）。
- 文件名与场景标题仍含 `Porsche_911_GT1` 作为工程标识，模型表面无对应文字。

进引擎前检查清单：
- [ ] `STUDIO` 已删除或未选中导出
- [ ] 16 个 Curve 已转 Mesh
- [ ] 所有对象 Rotation & Scale 已应用（Location 保留，轮心不偏移）
- [ ] 需要贴图时已生成 UV（当前 0 层）
- [ ] `Carbon_Weave` 等 9 个材质已断开程序化连线或已烘焙
- [ ] 导入后核对：长 ≈ 4.88、宽 ≈ 2.07、高 ≈ 1.27（或 UE 的 cm 值）；轮心高 ≈ 0.331 / 0.340；轮距 1.690 / 1.696
- [ ] 玻璃/灯罩材质在引擎中设为透明模式
- [ ] 若启用轮子自转，`BrakeCaliper` 已从旋转子树移出

---

## 11. 从脚本重建工程（可选）

整个模型由 `scripts/build_gt1.py` 程序化生成，可随时重建并覆盖 `.blend` 与清单：

```bash
cd source/vehicles/911_gt1
# 完整构建 + 4 张 96-sample 渲染（约 60 s，Apple M4 实测）
GT1_STAGE=full GT1_RENDER=1 GT1_SAMPLES=96 \
  /Applications/Blender.app/Contents/MacOS/Blender -b --python source/scripts/build_gt1.py
```

产物落点：`.blend` → `source/`；渲染 → `renders/`；清单 → `docs/`；调试预览 → `preview/`（不进仓库）。只用 `GT1_STAGE=full`（不设 `GT1_RENDER=1`）可在约 1 s 内只重建 `.blend` 与清单。

参考使用边界：建模阶段曾用 `reference/gt1` 做 LOD1 非 damaged 网格的轮廓/比例/轮心尺寸测量，未导入参考 OBJ/MTL/贴图；未读取 `reference/996`。参考数据已移出仓库（重建不依赖它），`.blend` 无外部链接依赖，可直接拷贝到其他机器打开。

---

## 12. 驾驶位（车内驾驶员）几何基准（2026-12-22 更新）

GT1 原本是 NFS5 风格化赛车（整车高 1.074 m、温室净高 0.33 m），坐垫面到顶棚只有 0.629 m，戴盔驾驶者需要 0.90 m —— 任何成人驾驶者都坐不进去。**已决定抬高温室，GT1 同样放驾驶员。**

驾驶位按参考驾驶者（`source/vehicles/tools/ergonomics.py` 的 Dr_170 + 低矮车用短盔）解算后调整，装车放角色时以此为准：

| 项 | 值 |
|---|---|
| 温室改造 | `body.py` 的 `CANOPY_TABLE` 顶棚整体抬高 0.25 m（冠线峰值 0.996 → 1.246）；挡风玻璃根部与车尾不变 |
| 顶置风道 | `build_roof_scoop` 改为相对顶棚构建（`canopy_params()` 冠线高度 + 偏移），温室再改高度也不会脱座；进气口与两片导流片按开口尺寸重做 |
| 座椅偏移 | `SEAT_DY = −0.257` / `SEAT_DZ = −0.077`（`source/scripts/interior.py`）；地板托盘 `FLOOR_DZ = −0.040` |
| 连带改动 | 防滚架主环与安全带横杆按参考驾驶者肩线重定位；安全带肩带改从横杆过肩接到腰带扣 |
| 驾驶位 H 点（坐垫面上方 0.08 m） | 车辆世界坐标，见 `source/vehicles/tools/dump_cockpit_table.py` 输出 |
| 肩→腕（轮缘 9:30 / 2:30 握点） | 0.539 / 0.540 m（上限 0.60，目标 ≤ 0.58） |
| 头盔顶→顶棚净空 | **0.036 m**（要求 ≥ 0.03） |
| 座椅框架 | 靠背高 0.620 → 0.742 m，靠背上沿高出参考驾驶者肩线 0.100 m，头枕中心落在头心下方 0.020 m |
| 整车高 | 1.074 → **1.271 m**（比 NFS5 参考 1.075 高 0.196 m，比真实 911 GT1 的 1.16 m 高 0.111 m） |
| 座舱相机（驾驶者眼位） | `source/vehicles/tools/render_cockpit.py`：俯角 12°、水平 FOV 90°、1600×1000 |

1.271 m 是当前车身比例下的物理下限：坐垫面离地板托盘只剩 0.157 m，再低就贴地，而驾驶者头顶需要坐垫面上方 0.93 m。
