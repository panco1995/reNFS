# driver_casual — 驾驶员角色资产

适配 `source/vehicles/` 下四台车（911 GT1、996 Turbo、Model Y、桑塔纳 2003）的驾驶员角色。**F40 驾驶员兼容暂缓（2026-12-26，后期重做）**：F40 按六视图重构后座舱恢复静态比例，不再解算 / 导出角色，`driver_f40.glb` 已删除，`poses.py` 把它记在 `DEFERRED`，游戏侧 `car_specs.gd` F40 的 `driver` 为空。
人体基准与车辆侧共用同一套数值：`source/vehicles/tools/ergonomics.py` 的 `DRIVER`（Dr_170，170 cm 瘦型 + 低矮车用短盔）。

- 设定卡（造型 / 配色 / 尺寸）：[`docs/DESIGN_CARD.md`](docs/DESIGN_CARD.md)
- 四车坐姿与验收数据：[`docs/POSES.md`](docs/POSES.md)
- 三视图：`renders/driver_turnaround.png`、`renders/driver_turnaround_grid.png`（带网格与标尺）
- 座舱验证图：`renders/cockpit_<car>_side.png`、`renders/cockpit_<car>_quarter.png`

## 1. 规格

| 项 | 值 |
| --- | --- |
| 比例 / 坐标 | 1 unit = 1 m；`+X = 角色左，−Y = 前，+Z = 上`（与车辆资产一致） |
| 身高 / 头身比 | 1.700 m（穿鞋）/ 7.5 |
| 骨架 | `Driver_Rig`，19 根骨（hips·spine·chest·neck·head + 双侧 shoulder/upperarm/forearm/hand + 双侧 thigh/shin/foot） |
| 网格 | `Driver_Body` 5,160 三角面 / `Driver_Helmet` 624 三角面（两个独立蒙皮网格，便于车内视角隐藏头部） |
| 材质 | 9 个程序化 Principled BSDF（`Driver_suit` / `suit_light` / `accent` / `glove` / `shoe` / `sole` / `zip` / `helmet` / `visor`），无贴图、无品牌标识 |
| 建模姿态 | A 姿（直立、双脚与肩同宽、双臂外展约 30°、手肘微屈） |

## 2. 目录

```
source/characters/driver/
  docs/DESIGN_CARD.md        设定卡
  docs/POSES.md              四车坐姿表 + 验收 + GLB 回读校验（F40 暂缓）
  renders/                   三视图与座舱验证图
  source/Driver.blend        建模工程（rest = A 姿）
  source/scripts/
    lib.py                   关节表 / rest 框架 / 网格构建器（MeshBuilder）
    body.py                  角色网格（躯干·四肢·手·鞋·头盔，按环放样 + 逐环权重）
    materials.py             程序化材质
    build_driver.py          入口：网格 + 骨架 -> Driver.blend
    render_turnaround.py     三视图
    poses.py                 读车辆 .blend 解算该车坐姿（解析 IK；F40 在 DEFERRED）
    verify_fit.py            四车适配验收
    export_driver.py         导出 GLB + poses.json（四车）
    verify_glb.py            GLB 回读校验
    render_cockpit_fit.py    座舱验证图
assets/characters/driver_casual/
  driver.glb                 绑定静止 A 姿
  driver_<car>.glb           该车坐姿（已烘成 rest pose，车辆坐标；四车，无 F40）
  poses.json                 姿态数值（四车）
```

## 3. 与车辆的接口

1. `ergonomics.py::DRIVER` 是**唯一事实源**：改了它，四车驾驶位验收与角色坐姿同步变化（F40 暂缓，不参与）。
2. `poses.py::read_cockpit(key)` 直接打开车辆 `.blend`，从场景里量出座椅（坐垫面、靠背倾角）、方向盘（轮心、轴向、半径）与脚坑地板，再解算坐姿——不依赖任何手填数值。
3. `verify_fit.py` 把摆好姿态的角色放回该车场景做验收：头盔净空、肩→腕可达、握点误差、脚踝离地、以及与车辆部件的穿入深度。
4. 为让角色能坐进去而做的**车内修正**（座椅深度、脚坑长度、桑塔纳仪表台深度）记录在 [`source/vehicles/README.md`](../../vehicles/README.md) §2（F40 的修正已随驾驶员兼容暂缓撤销，见 §3.4）。

## 4. Godot 接入（已接好）

| 位置 | 内容 |
| --- | --- |
| `scripts/core/car_driver.gd` | `CarDriver`：加载 GLB、找骨架 / 身体 / 头盔节点、`set_head_visible()` |
| `scripts/core/car_driver_hands.gd` | `CarDriverHands`：手跟方向盘的两骨 IK（见 §4.1） |
| `scripts/game/car_specs.gd` | 每辆车的 `driver` 字段 → `res://assets/characters/driver_casual/driver_<资产>.glb`；**F40 暂缓，字段为空**（`CarDriver.build("")` 返回 null，不挂角色） |
| `scripts/game/session.gd` | `_build_vehicle()` 末尾把角色挂到 `body_mi`（BodyModel）下、变换单位，并建 `driver_hands`；`_process()` 里 `interior.update()` 之后调 `driver_hands.update()`；`_apply_body_visibility()` 按视角决定头盔显隐 |
| `tools/test_carmodel.gd` §7 / §8 | 资产级门禁：§7 路径 / 节点名 / 19 根骨 / 蒙皮 / 单位变换 / 头盔能单独藏 / 人在车身包围盒内 / 与方向盘同侧；§8 满舵扫一遍手不离轮缘、骨长不变、回正逐位复位；`driver` 为空的车跳过 §7 / §8 并打印 `driver skipped (deferred)` |
| `tools/test_camera.gd` | 会话级门禁：车内视角藏头盔、其它视角露、拍照模式露、角色挂在 BodyModel 下且变换单位、打舵时手跟着方向盘走 |

规则：

- 角色必须挂在 **BodyModel** 下，不是车辆根节点：BodyModel 自带 Y 轴 180° 的朝向修正（车模是 −Y 车头，Godot 车辆朝 +Z），角色与车模同一套坐标，跟着转一次就对了，自身变换保持单位。
- **车内视角只藏 `Driver_Helmet`**（机位就在眼点上，不藏会被头盔壳包住画面），身体保留 —— 握方向盘的手臂和腿照常可见。拍照模式相机在车外，头盔要露出来。
- 引擎盖视角 `hide_body = true` 会把整个 BodyModel 藏掉，角色跟着一起没。
- GLB 导入后的节点树：`driver_<car>` → `Driver_Rig`（Node3D）→ `Skeleton3D`（19 根骨）→ `Driver_Body` / `Driver_Helmet`（MeshInstance3D，都带 skin）。

### 4.1 手跟方向盘（运行时 IK）

坐姿是烘死的静态姿态，所以"手跟着方向盘转"是**运行时**解的，不在资产里：

1. 读轮圈节点（`Interior_SteeringWheel_Rim`）此刻相对骨架的变换，与建表时（转角 0）相除，得到轮圈在骨架空间里的刚体运动 `D`；
2. 手刚性跟着轮缘走：手腕目标 = `D · 初始手腕`，手掌朝向 = `D` 的旋转 · 初始手掌朝向；
3. 肩 → 肘 → 腕解析两骨 IK（骨长不变，肘部极向量 = 初始肘位在新肩腕连线法平面上的投影）；
4. 满舵时手要够到轮盘另一侧，肩腕距离会超过臂展（实测最多超 49 mm）—— 这时让**锁骨朝目标方向前伸**（肩关节前送，上限 70 mm），把差的那几厘米补回来。

要点：

- 跟的是**轮圈节点的实际变换**，不去问 `CarInterior` 要转角和转向柱轴 —— 斜柱子、转角正负号、`STEERING_RATIO` 都已经在 `CarInterior._update_wheel` 里，两边各算各的容易错位。
- 骨架的全局姿态一律**自己沿骨链累乘**（`get_bone_pose`）：`get_bone_global_pose` 返回的是引擎缓存值，写完姿态不刷新，拿它读肩位会拿到旧值。
- 锁骨每帧从**建表时的局部姿态**起算并写回，否则前伸过一次就退不回去。
- 只动上肢四根骨（shoulder / upperarm / forearm / hand），躯干、头、腿不碰。
- 方向盘回正时 `D` 是单位阵，姿态逐位回到烘死的坐姿（门禁核对：偏差 < 1e-5 m）。
- 实测（`max_steer_deg` 满舵扫 21 档）：四车手离轮缘均为 0.00 mm，锁骨前伸 10~49 mm（F40 暂缓，不参与该门禁）。

## 5. 复现

```bash
B=/Applications/Blender.app/Contents/MacOS/Blender
S=source/characters/driver/source/scripts
$B -b --python $S/build_driver.py
$B -b --python $S/render_turnaround.py
$B -b --python $S/poses.py
$B -b --python $S/verify_fit.py
$B -b --python $S/export_driver.py
$B -b --python $S/verify_glb.py
$B -b --python $S/render_cockpit_fit.py
```

## 6. 已知取舍

- **不做五官、不做安全带**：全盔 + 深色镜片遮脸；安全带由车辆资产或 Godot 侧另做（与车辆"无品牌、无贴图"一致）。
- **不做动画**：交付的是"每车一个静态坐姿"，手已握在 9:30 / 2:30 轮缘上；方向盘转动时手由 Godot 侧的两骨 IK 跟随（§4.1），不需要 AnimationPlayer。要做别的动画（换挡、踩踏板、头部动作）时用 `driver.glb`（A 姿）自行驱动骨骼。
- **手不会"换把"**：手始终钉在轮缘的同一个相对位置上跟着转，没有交叉换手 / 倒手。满舵（方向盘 ±93~105°）时手会转到轮盘另一侧，锁骨前伸补足臂展 —— 观感是"探身够方向盘"，不是真实车手的换把动作。
- **GT1 左右脚不对称**：右脚横跨轮拱台阶且座舱前壁只挡内侧，解算结果为左脚 20°、右脚 40° 俯仰（详见 `docs/POSES.md`）。
- **头枕落在头盔后上部**：`DRIVER["shoulder_to_head_centre"]` 实际是头盔后上部的靠枕接触点，不是解剖学头心；角色侧按 Dr_170 原值执行，不改数值。
