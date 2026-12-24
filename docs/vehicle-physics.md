# 车辆物理与车身配色

## GEVP 接入

- 来源 [DAShoe1/Godot-Easy-Vehicle-Physics](https://github.com/DAShoe1/Godot-Easy-Vehicle-Physics)（MIT，含 Dechode/Godot-Advanced-Vehicle 部分），代码在 `addons/gevp/`。
- `scripts/game/session.gd` 在运行时组装 `Vehicle`（`RigidBody3D`）+ 4 个 `Wheel`（`RayCast3D`）。调校参数全部在 `scripts/game/car_specs.gd` 的 `CARS`；车身与轮子几何来自 `assets/vehicles/*/exports/*.glb`（`scripts/core/car_model.gd`）。
- 相机不用 GEVP 自带的，用 `scripts/game/camera_rig.gd`；输入层不用 `VehicleController`，由 `session.gd` 读 InputMap 写入各输入量（倒挡油门刹车对调、手刹联动离合等）。
- 物理步进 120 Hz，Jolt；项目设置 `3d/default_linear_damp = 0.0`。

### 对上游的修正（均带 `# reNFS patch` 注释）

| # | 位置 | 改了什么 |
| --- | --- | --- |
| 1 | `session.gd` | 建车 / 重置时为 `Vehicle` 与每个 `Wheel` 重种 `previous_global_position` 并清零速度 / 轮转 / 悬挂历史，同时复位传动系 |
| 2 | `wheel.gd` | 弹簧限位量纲修正（m/s² 与 mm/s 相减 → `max_spring_length = spring_length`） |
| 3 | `session.gd` `reset_car()` | 重置走 `PhysicsServer3D.body_set_state()`，不直接写 `global_transform` |
| 4 | `vehicle.gd` | 起步离合从怠速随转速线性滑磨接合；空挡踩油门立即挂 1 挡 |
| 5 | `vehicle.gd` | 马达阻力只扣一次（`torque_output` 里已减 `drag_torque`） |
| 6 | `wheel.gd` | 刷子胎换简化 Pacejka 模型（见下） |
| 7 | `vehicle.gd` | 单速纯电倒挡越界修复（`gears` 只有一项时 `current_gear = -1` 不再取负下标） |
| 8 | `vehicle.gd` | 升挡点提前到 93% 红线（`UPSHIFT_RPM_RATIO`）；锁转角 / 转向速率 / 防滑介入（见下） |
| 9 | `wheel.gd` | 胎壁压缩与硬限位（`bump_stop_rate`、`bump_stop_stiffness_multiplier`），见「悬挂行程与轮胎穿模」 |

## 动力

三个坑导致过「车太慢」：

- **刚体线性阻尼**：项目默认 `linear_damp = 0.1` 等于凭空多出 `F = 0.1·m·v` 的阻力。修法是在 `project.godot` 设 `3d/default_linear_damp = 0.0`；改 `RigidBody3D.linear_damp` 属性在 Godot 4.8 + Jolt 下无效。
- **马达阻力扣两次**（上表 #5）。
- **升挡点在红断油上**（上表 #8）：扭矩弱的车会永远卡在低挡。

调参工具 `tools/bench_perf.gd`（`make bench`）：无限平直路面全油门，量每车 0-100 / 0-200 / 0-300 与极速；`RENFS_PERF_CARS=gt1,996` 只测指定车，`RENFS_PERF_SECONDS=30` 限时。改完 `car_specs.gd` 的动力参数必须复测；五车实测 0-100 / 极速见 README 的车辆表。

## 操控：Pacejka 胎与转向介入

**简化 Pacejka**（`wheel.gd` `process_tires()`）：

- 横向 `Fx = sign(α)·μ_eff·Fz·sin(C·atan(B_lat·|α|))`，纵向同理乘 `long_ratio`；`C = 1.5` → 横向约 0.12 rad（6.9°）达峰、纵向约 11% 滑移率达峰，峰后回落到峰值 ~71%。
- 摩擦圆：合力超 `μ_eff·Fz` 等比缩放；载荷敏感 `μ_eff = cof·(Fz_ref/Fz)^0.08`（限幅 0.82~1.20）。
- `cof = {"Road": 2.0, "Dirt": 1.4, "Grass": 1.0}`；`stiffness` / `lateral_assist` 不再参与胎力（字段保留）。
- `long_ratio` 只影响纵向力，不是转向手感旋钮。

**转向介入**（`vehicle.gd`，`# reNFS patch`）：

- **速度敏感锁转角**：`lock(v) = min(静态锁转角, 7.7° × (80 km/h ÷ v)^1.31)`，约 27 km/h 以下回到静态锁角。
- **转向速率封顶**：`decay_speed = min(max(speed, 0.5), 14)` m/s；分母仍用静态 `max_steering_angle`。
- **手刹漂移反打**：只在反打方向（`steering_input` 与 `local_velocity.x` 反号）且侧偏 `β` 超基础锁角后线性放开 `lock = β + 6.9°·clamp(...)`，上限静态锁角，让前轮侧偏角能翻到胎峰值另一侧。
- **防滑介入判据**：横摆角速度超过 `ω_max × 1.15`（`ω_max = a_max / v`）**且**后轴侧偏角 > 前轴侧偏角；`brake_amount > 0.05` 时不判甩尾并立即解除；介入时只在玩家同向压舵才抢方向，反打正常通过。

调参工具 `tools/probe_handling.gd`（`make probe`）：直行噪声 / 定舵滑梯 / 转向响应 / 稳态弯道 / 刹车 / 手刹漂移反打（`RENFS_PROBE_CARS=...`、`RENFS_PROBE_EXTRA=1` 加落地振荡）。改手感前后各跑一遍对比数字；**必须**搭配复测 `make bench`、`make test-suspension`。

## 悬挂行程与轮胎穿模

GEVP 的轮子只是射线，视觉轮位置由射线长度决定。三条恒等式：

```
静态悬挂长度 = 行程 × (1 − rest)
胎顶上抬量 ≡ 车身下沉量
触底支撑力 = 行程 × 1000 × 弹簧刚度 = 单轮重量 / rest
```

- **胎壁压缩**：超出轮拱余量的上抬量由压扁胎壁吃掉（胎顶卡在余量上，胎面仍贴地），压缩量上限来自 `generated/arch_gaps.json`。
- **硬限位**：保留超程深度，力随深度增长；bump stop 的重力分量用**地面法线**。
- **抬车高**：`car_specs.gd` 的 `ride_height` 实现为轮子挂点下移（车身离地 X、轮胎仍贴地，悬挂静态长度 / 刚度 / 阻尼 / CG 全不变）。取值：gt1 0.07、996 0.04、f40 0.035、model_y / 桑塔纳 0；轮拱余量与胎壁压缩上限都要加上 `ride_height`。
- 各车 `rest` 一律 0.5；改 `rest` / 行程时保持 `行程 × rest` 不变。

门禁 `tools/test_suspension.gd`（落地 + 急刹两种工况）：胎顶有效上抬量 ≤ 轮拱余量、底盘碰撞盒不入地、车壳最低点始终高于地面、轮胎最低点始终贴地。

## 车身配色

色板在选车页车卡片下面，**不落盘**（每次进选车页都从原厂配色开始）：

- 第一项固定为**原厂配色**（`PaintSettings.FACTORY`）：用 GLB 自带车漆色，色块画工厂图标；后面 12 个可换方案在 `car_specs.gd` 的 `PAINT_SCHEMES`（白 / 银 / 灰 / 黑 / 红 / 橙 / 黄 / 绿 / 蓝 / 紫 / 香槟金 / 摩卡棕），五车通用。
- 换色只改 `Paint_` 前缀车漆材质的 `albedo_color`；玻璃 / 灯组 / 轮毂 / 卡钳 / 碳纤维 / 内饰不动。
- `scripts/core/car_model.gd`：加载时把 `Paint_` 材质**每实例复制一份**（glTF 材质是共享资源），原始色记进 `paint_originals`；复制时补 `clearcoat_enabled = true / clearcoat = 1.0 / clearcoat_roughness = 0.02`。`apply_paint(model, {"color": ...})` 套方案色、`{"factory": true}` 还原原厂色。
- `scripts/core/paint_settings.gd` 是唯一定义处：存方案 id 不存下标，全局一份选择（不按车分）；选车页预览与开赛建车都走 `CarModel.build()` + `apply_paint()`。
- 门禁 `tools/test_paint.gd`；目视复核 `tools/preview_paint.gd`。
- 清漆层：glTF 导入器不带 `KHR_materials_clearcoat`，`CarModel._restore_clearcoat()` 读 GLB 的 JSON 块把原值补回（每车 10~12 个材质）。`KHR_materials_transmission`（灯罩折射）仍未还原，见[遗留问题](known-issues.md)。
