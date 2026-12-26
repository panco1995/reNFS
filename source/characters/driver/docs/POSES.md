# 四车坐姿与适配验收 · driver_casual（F40 暂缓）

数据来源：`poses.py`（姿态解算）+ `verify_fit.py`（适配验收）+ `export_driver.py`（导出 `assets/characters/driver_casual/poses.json`）。
坐标为**车辆坐标系**：`+X = 车左，−Y = 车头，+Z = 上`，1 unit = 1 m。

> **F40 驾驶员兼容暂缓（2026-12-26，后期重做）**：F40 按六视图重构后座舱恢复静态比例（撤掉为 Dr_170 做的座舱下移 / 座椅后移 / 脚坑凹槽 / 方向盘压低），不再解算坐姿、不再导出 `driver_f40.glb`（该文件已删除，`poses.json` 中无 F40），本文件只保留其余四车。F40 在 `poses.py` 里记在 `DEFERRED`；后期重做时把它加回 `CARS` 并重跑本页的复现命令。

## 1. 交付文件

| 文件 | 内容 |
| --- | --- |
| `assets/characters/driver_casual/driver.glb` | 绑定静止 A 姿（建模姿态），`Driver_Rig` 19 根骨 + `Driver_Body` / `Driver_Helmet` 两个蒙皮网格 |
| `assets/characters/driver_casual/driver_<car>.glb` | 同一套骨架，**该车坐姿已烘成 rest pose**（顶点已变形、骨架 rest = 坐姿、蒙皮恒等），坐标即车辆坐标（四车：`911_gt1` / `996_turbo` / `tesla_model_y` / `santana_2003`） |
| `assets/characters/driver_casual/poses.json` | 每车姿态数值（本文件表格的原始数据，四车） |

Godot 侧用法：把 `driver_<car>.glb` 挂在**车辆模型的 BodyModel 节点下**、变换保持单位即可（BodyModel 自带 Y 轴 180° 朝向修正，角色与车模同一套坐标），**不需要动画、不需要额外摆放**。已接好，见 `scripts/core/car_driver.gd` + `scripts/game/session.gd`（F40 的 `car_specs.gd` `driver` 为空，不挂角色）。
车内视角隐藏头部：隐藏 `Driver_Helmet` 网格节点（头盔与身体是两个独立蒙皮网格）。
方向盘转动时手跟着轮缘走：由 `scripts/core/car_driver_hands.gd` 在运行时解两骨 IK（不改动这里的坐姿数据），详见 `README.md` §4.1。

骨骼（19）：`hips / spine / chest / neck / head / shoulder.L / upperarm.L / forearm.L / hand.L / shoulder.R / upperarm.R / forearm.R / hand.R / thigh.L / shin.L / foot.L / thigh.R / shin.R / foot.R`。

## 2. 姿态解算规则

| 部位 | 规则 |
| --- | --- |
| 髋 | 落在该车座椅的 H 点（坐垫面上方 0.080 m），躯干随靠背倾角后仰 |
| 头 | 抵消靠背倾角（颈部承担一半），再前俯 4° |
| 手 | 轮缘 9:30 / 2:30 握点（高于水平 30°），解析双骨 IK，手指绕轮缘管 |
| 脚 | 脚跟落在脚坑地板上，鞋尖上翘（默认 30° 踏板角），按 30°→20°→40°→10°→50°→0°→60° 顺序取第一个塞得进脚坑的角度 |

## 3. 四车姿态表

| 车 | 座椅 x | 坐垫面 z | 靠背倾角 | H 点 (x, y, z) | 膝 L (x, y, z) | 踝 L (x, y, z) | 踝 R (x, y, z) |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 911 GT1 | 0.300 | 0.270 | 14° | (0.300, −0.294, 0.350) | (0.390, −0.711, 0.400) | (0.390, −1.070, 0.212) | (0.210, −1.080, 0.234) |
| 996 Turbo | 0.365 | 0.315 | 13° | (0.365, 0.031, 0.395) | (0.455, −0.386, 0.445) | (0.455, −0.751, 0.269) | (0.275, −0.751, 0.269) |
| Model Y | 0.370 | 0.542 | 15° | (0.370, 0.014, 0.622) | (0.460, −0.403, 0.672) | (0.460, −0.725, 0.426) | (0.280, −0.725, 0.426) |
| 桑塔纳 2003 | 0.370 | 0.478 | 14° | (0.370, 0.029, 0.558) | (0.460, −0.388, 0.608) | (0.460, −0.730, 0.392) | (0.280, −0.730, 0.392) |

## 4. 适配验收（`verify_fit.py`，四车 ALL PASS）

| 车 | 头盔净空（门槛） | 肩→腕 L / R（上限 0.560） | 握点误差 | 脚踝离地 L / R | 脚掌俯仰 L / R | 硬干涉（穿入 > 3 mm） |
| --- | --- | --- | --- | --- | --- | --- |
| 911 GT1 | 0.041（0.030） | 0.456 / 0.457 | 0.000 | 0.087 / 0.093 | 20° / 40° | 无 |
| 996 Turbo | 0.034（0.030） | 0.479 / 0.479 | 0.000 | 0.092 / 0.092 | 30° / 30° | 无 |
| Model Y | 0.118（0.030） | 0.484 / 0.484 | 0.000 | 0.092 / 0.092 | 30° / 30° | 无 |
| 桑塔纳 2003 | 0.039（0.030） | 0.448 / 0.448 | 0.000 | 0.092 / 0.092 | 30° / 30° | 无 |

判定口径：

- **头盔净空**：头盔顶到顶棚的垂直射线距离。
- **硬干涉**：驾驶员三角面与车辆部件（`Interior_*` / `Body_*` / `Canopy_*` / `Roof*` / `SideGlass*` / `Windshield*`）求交后，按最近面法线算**穿入深度**，只有穿入 > 3 mm 才算干涉；贴靠（≤ 3 mm）记为预期接触。
- **预期接触**：方向盘轮缘（手套握持，穿入 6–8 mm）、座椅（软泡沫，允许）。
- **脚踝离地**：脚跟落地后踝关节相对脚下地板的高度，取鞋底足迹内最高的地板（GT1 右脚横跨轮拱开孔留下的 15 mm 台阶，所以右踝比左踝高 21 mm）。
- **GT1 左右脚俯仰不对称**：座舱前壁只覆盖 x < 0.20 的内侧，右脚按 20° 会被前壁挡住，解算自动改用 40°。

## 5. GLB 回读校验（`verify_glb.py`，ALL PASS）

把导出的 GLB 重新导入空场景，与管线结果比对：

| 检查 | 结果 |
| --- | --- |
| 对象名 `Driver_Rig` / `Driver_Body` / `Driver_Helmet`、19 根骨、蒙皮与材质 | 全部保留 |
| `driver.glb` bbox 与 `Driver.blend` 一致 | 偏差 0.00 mm |
| 四车坐姿 GLB bbox 与管线摆姿 bbox 一致 | 偏差 0.00 mm |
| 膝 / 踝关节世界坐标与解算值一致 | 偏差 0.00 mm |
| 姿态偏移（pose 是否已烘成 rest） | < 5e-7（恒等） |
| 蒙皮一致性（`关节全局 × 逆绑定` 是否为单位阵） | 偏差 4.4e-7（恒等） |

> 导出时**不能**只靠 `export_rest_position_armature=False`：那样写出的文件是"节点 = 坐姿、逆绑定 = A 姿"，虽然能正确渲染，但绑定姿态与静止姿态不一致，依赖引擎按 glTF 逆绑定矩阵蒙皮。`export_driver.py` 改为先把形变写进顶点、再把骨架 rest 换成坐姿（`bake_pose_as_rest`），绑定与 rest 一致。

各车坐姿 GLB 的网格包围盒（车辆坐标，m）：

| 车 | x | y | z |
| --- | --- | --- | --- |
| 911 GT1 | 0.056 ~ 0.554 | −1.278 ~ −0.063 | 0.125 ~ 1.166 |
| 996 Turbo | 0.115 ~ 0.615 | −0.956 ~ 0.252 | 0.178 ~ 1.213 |
| Model Y | 0.115 ~ 0.625 | −0.929 ~ 0.254 | 0.335 ~ 1.436 |
| 桑塔纳 2003 | 0.109 ~ 0.631 | −0.935 ~ 0.260 | 0.300 ~ 1.373 |

## 6. 复现

```bash
B=/Applications/Blender.app/Contents/MacOS/Blender
S=source/characters/driver/source/scripts
$B -b --python $S/build_driver.py          # 角色网格 + 骨架 -> source/Driver.blend
$B -b --python $S/render_turnaround.py     # 三视图 -> renders/
$B -b --python $S/poses.py                 # 打印四车姿态表（F40 暂缓）
$B -b --python $S/verify_fit.py            # 四车适配验收
$B -b --python $S/export_driver.py         # GLB + poses.json（四车）
$B -b --python $S/verify_glb.py            # GLB 回读校验（driver.glb + 四车）
$B -b --python $S/render_cockpit_fit.py    # 座舱验证图 -> renders/cockpit_*.png
```

座舱验证图：`renders/cockpit_<car>_side.png`（左侧视）与 `renders/cockpit_<car>_quarter.png`（左前 3/4），渲染时隐藏车身外壳、玻璃、轮组与驾驶员外侧的内饰板。
