# 车辆物理与车身配色

## GEVP 接入

- 来源：[DAShoe1/Godot-Easy-Vehicle-Physics](https://github.com/DAShoe1/Godot-Easy-Vehicle-Physics)（MIT，含 Dechode/Godot-Advanced-Vehicle 部分），插件代码位于 `addons/gevp/`（随附 LICENSE 与上游 README）。
- 接入方式：`scripts/game/session.gd` 在运行时组装 GEVP `Vehicle`（`RigidBody3D`）与 4 个 `Wheel`（`RayCast3D`，直接子节点，各带 `wheel_node` 显示网格）。全部调校参数在 `scripts/game/car_specs.gd` 中按车配置：质量、前后配重、重心偏移、扭矩曲线、挡位齿比、倒挡比、悬挂行程 / 阻尼 / 防倾杆、轮胎宽度与刚度、碰撞盒。车身与轮子几何来自 `generated/*.car.bin`。
- 相机不用 GEVP 自带的 `camera.gd`，改用移植自 dirt-rally 的 `scripts/game/camera_rig.gd`（三组机位 + 鼠标视角）。
- 输入层没有使用 GEVP 自带的 `VehicleController`，而是由 `session.gd` 自行读取 InputMap 并写入 `throttle_input / brake_input / steering_input / handbrake_input / clutch_input`，以便处理倒挡油门刹车对调、手刹联动离合、中文提示和暂停状态控制。

### 对上游的修正

共五处，均带注释说明：

1. **轮子历史播种**（`scripts/game/session.gd`）：GEVP 的 `Wheel.previous_global_position` 初值为 `(0,0,0)`，首帧会算出极大的轮速并由轮胎模型把车弹飞。现在在车辆加入场景后以及每次重置时，为 `Vehicle` 与每个 `Wheel` 重新播种 `previous_global_position`、清零 `local_velocity / previous_velocity / spin / force_vector / slip_vector / previous_compression`，并把传动系（档位、转速、油门 / 刹车 / 离合量、换挡标志）一并复位 —— 否则倒挡高转速下重置会自行倒车。

2. **弹簧限位量纲修正**（`addons/gevp/scripts/wheel.gd`，标了 `# reNFS patch`）：原式把 `spring_force / wheel_mass`（m/s²）与 `spring_speed_mm_per_seconds`（mm/s）相减，快速压缩时把 `max_spring_length` 压到 0，弹簧力清零导致车身沉入地面。改为 `max_spring_length = spring_length`。

3. **重置瞬移走物理服务器**（`scripts/game/session.gd` 的 `reset_car()`）：在输入处理阶段直接给 `RigidBody3D.global_transform` 赋值，会被刚体旧的物理服务器状态在下一物理帧拉回，造成「重置后被弹飞」。现在用 `PhysicsServer3D.body_set_state()` 同步写入 `TRANSFORM / LINEAR_VELOCITY / ANGULAR_VELOCITY`。

4. **起步离合渐进接合**（`addons/gevp/scripts/vehicle.gd` 的 `process_throttle()` / `process_transmission()`）：上游在起步时把离合完全分离，要等发动机空转到 `clutch_out_rpm` 才接合（空挡还要超过该转速才挂 1 挡），低扭矩的车停车后再给油要空等一秒以上车才动，倒车同理。现在踩下油门时离合器从怠速开始随转速线性滑磨接合，到 `clutch_out_rpm` 完全锁止；空挡状态下踩油门立即挂 1 挡。挂挡过程中仍完全分离离合，手刹（`clutch_input`）仍能断开离合。

5. **马达阻力被扣了两次**（`addons/gevp/scripts/vehicle.gd` 的 `process_motor()`）：`torque_output` 里已经减过一次 `drag_torque`，转速积分那一行又减了一次，等于发动机内部阻力算了两遍。上游写法是 `motor_rpm += ... * (torque_output - drag_torque) / motor_moment`，改成只用一个 `torque_output`。影响很大：107 N·m 的 914 在 5700 rpm 只有 18 N·m 真正传到离合器（而不是 46 N·m），车被按在 83 km/h 上不去。

## 加速与极速：三个致命问题

这一节记录的是「车太慢」的真正原因。**不是参数保守，是三处硬伤**，修完之后同一套参数直接快了 2~3 倍。

### 1. 刚体的线性阻尼（最大的一个）

Godot 默认给每个 `RigidBody3D` `linear_damp = 0.1`（项目设置 `physics/3d/default_linear_damp`）。线性阻尼是「速度每秒衰减 10%」，对车来说等于凭空多出一份 **F = 0.1 × 质量 × v** 的阻力：

| 车 | 速度 | 线性阻尼的阻力 | 真正的空气阻力 |
| --- | --- | --- | --- |
| 996（1066 kg） | 100 km/h | **2.8 kN** | 0.28 kN |
| m5（1795 kg） | 100 km/h | **4.9 kN** | 0.36 kN |

阻尼比风阻大一个数量级，车会被死死按在终端速度上：实测 **996 永远卡在 100 km/h、914 卡在 44 km/h**，而且都卡在某个挡位里升不上去。

修法：`project.godot` 里加 `3d/default_linear_damp=0.0`。

> **坑：改 `RigidBody3D.linear_damp` 属性没用。** 实测确认过：Godot 4.8 + Jolt 后端下，设置 `vehicle.linear_damp = 0.0` 后终点速度一点没变（属性不会同步到物理服务器）。只有项目设置这一条路管用 —— `scripts/game/session.gd` 里那两行只是把意图写明，别以为改它就能生效。

### 2. 马达阻力被扣了两次

见上面「对上游的修正」第 5 条。

### 3. 自动挡的升挡点在红断油上

上游 GEVP 是「理想转速超过红断油才升挡」。真车自动挡在 90~95% 红线就升挡了；而游戏里这条规则有个致命副作用：**扭矩稍弱的车会永远卡在低挡上** —— 914 就卡在 2 挡 5712 rpm（红断油 5800）上不去，升挡条件差 88 rpm 永远不满足。

修法（`addons/gevp/scripts/vehicle.gd`）：升挡点提前到 93% 红线（`UPSHIFT_RPM_RATIO`）。降挡判据用的是**低一挡**的转速，所以不会来回打齿。

### 调参工具

`tools/bench_perf.gd`：在无限大的平直路面上全油门，量每台车的 0-100 / 0-200 / 0-300 和极速。真实赛道有坡有弯，数值不可比；平直路面才能横向对比各车的动力参数。

```bash
make bench                                   # 全部车
RENFS_PERF_CARS=996,m5 make bench            # 只跑指定车
RENFS_PERF_SECONDS=30 make bench             # 只跑 30 秒
```

改完 `scripts/game/car_specs.gd` 的动力参数**必须**跑一遍复测 —— 光看参数看不出极速对不对。各车的目标值与三个参数（扭矩 / 齿比 / 风阻）之间的关系写在 `car_specs.gd` 的文件头注释里。


## 悬挂行程与轮胎穿模

GEVP 的轮子只是射线，没有实体碰撞体，视觉轮子的位置由射线长度决定（`addons/gevp/scripts/wheel.gd`）。这里有三条必须记住的恒等式：

```
静态悬挂长度 = 行程 × (1 − rest)                 # 车身能下沉多少才把悬挂压到底
胎顶上抬量 ≡ 车身下沉量                          # 轮胎始终贴地，车身一沉轮胎就相对车身上抬
触底支撑力   = 行程 × 1000 × 弹簧刚度 = 单轮重量 / rest
```

第一条和第三条会互相牵制：把 `rest` 调大能压住胎顶上抬，但触底支撑力会按 `1/rest` 缩水，落地时刹不住剩余速度，车身一路扎进路面。

所以现在的做法是**把两件事解耦**，而不是靠调参数二选一：

- **胎壁压缩**（`addons/gevp/scripts/wheel.gd`）：GEVP 没有胎壁模型，轮胎是一根贴地的刚性圆柱，「胎顶不插翼子板」和「车身不沉进路面」天然打架。真实车靠胎壁压扁解决：侧壁压下去，接触面仍然贴地，胎顶不再往上爬。现在把超出轮拱余量的那部分上抬量用压扁的胎壁吃掉（轮心下沉多少，胎顶就降多少，胎面始终贴地），胎顶就卡在余量上。压缩量有上限，超限就顶在上限。

- **硬限位**（`addons/gevp/scripts/wheel.gd` 的 `bump_stop_rate`）：原代码把车身压过行程的深度 clamp 掉，弹簧力被钉在上限，bump stop 既看不到下沉速度也没有深度项，于是车身继续下沉。现在保留超程深度，力随深度增长（刚度由 `addons/gevp/scripts/vehicle.gd` 的 `bump_stop_stiffness_multiplier` 控制）；bump stop 的重力分量也改用**地面法线**而不是车身 up 轴 —— 落地俯仰时 `basis.y` 会让这一项塌掉，恰好在最需要的时候失去支撑。

- **抬车高**（`scripts/game/car_specs.gd` 的 `ride_height`）：NFS5 车模的离地余量天差地别，gt1 的前扰流板静止时离地很浅，而车头又在两米开外 —— 急刹点头一点就是几十毫米下坠，前唇直接插进路面。急刹点头由弹簧刚度决定（改刚度就改手感），缩短行程也治不了，只能抬车高。实现是**把轮子挂点往下挪同样的距离**：车身离地 X，轮胎照样贴地，悬挂静态长度、刚度、阻尼、CG 离地高度全都不变，**操控零影响**；代价是胎顶相对翼子板下降 X，轮拱余量随之变大（实测余量与胎壁压缩上限都要加上 `ride_height`）。

- `scripts/game/car_specs.gd`：各车 `rest` 一律 0.5，触底力回到单轮重量的两倍。改 `rest` / 行程时**必须保持 `行程 × rest` 不变**，否则弹簧刚度与阻尼都会变（GEVP 的 `calculate_spring_rate` 用的就是这个乘积），操控手感会跟着变。

门禁 `tools/test_suspension.gd` 在真实场景里跑落地与急刹，四个方向一起查：胎顶有效上抬量 ≤ 轮拱余量、底盘碰撞盒不入地、**车壳最低点始终在地面之上（绝对判据，不许刮地）**、轮胎最低点始终在地面上。

## 车身配色

菜单里选车时可以选车身配色（色板在车卡片下面），每辆车各存一份，存进 `user://settings.cfg` 的 paint 段。

**两代车模的换色机制完全不同**，但对外是同一份色板（`scripts/game/car_specs.gd` 的 `PAINT_SCHEMES`：白 / 红 / 蓝 / 绿 / 黑 / 银，m5 另有原生的「警车涂装」）：

| | NFS5（gt1 / 356_1 / 914 / 996） | NFS6（m5） |
|---|---|---|
| 颜色存在哪 | 烘焙在 `page_N.png` 图集里，每辆车独一份，**没有多套配色资源** | `textures/skins/skin00..07-skin.png` 多套原生配色（`skins.json` 里有名字和高光参数） |
| 怎么换 | 只能对「涂装面」做**乘法染色**（贴图白 × 目标色，AO 暗部跟着变暗） | **换整张 skin 贴图**，一次换掉整车（连内饰、底盘一起换） |
| 精度 | 只染涂装面；贴花（`Decal`）、副涂装件保持原色，和 NFS5 原版行为一致 | 100% 原生，还原度最高 |

NFS5 能换色的前提是**实测确认车漆是中性白底**（不是每个零件都白，所以不能用球体判定）。这一点可以用 `node tools/build_assets.mjs --diag-paint` 验证 —— 它逐零件打印贴图主色与涂装归属。

实现要点：

- **NFS5 的涂装面**在构建时单独拆成 `paint: true` 的 surface（`tools/build_assets.mjs` 的 `PAINT_PARTS`）：`article.flags & 1`（NFS5 原版标记的「随车身涂装」零件）**并上**一份语义名单（Body / Roof / HoodOut / DoorOut / 裙边 / 尾翼…）。两个来源都要 —— flags 在各车之间不一致（有的车的门板在里面、有的不在），光靠 flags 会出现「红车身 + 白尾翼」的半成品配色。乘法染色对深色像素天然无影响（黑 × 任何颜色还是黑），所以原本就是黑色的排气 / 扩散器不会被染坏。
- `scripts/core/paint_settings.gd` 是配色的唯一定义处：菜单写入、RaceSession 建车时读取。存的是**方案 id** 而不是下标 —— 色板以后增删条目时，下标会错位（选好的红车突然变蓝）。
- `tools/test_paint.gd` 门禁：每辆车每个方案都建一次车，逐 surface 检查涂装面上了色、副涂装面和轮子没被染、surface 数量没变，外加持久化往返（写进去读得回来、非法 id 不写盘、每辆车互不串）。
- `tools/preview_paint.gd`：目视复核工具，把每辆车每个方案渲成一张特写（需开窗口）。
