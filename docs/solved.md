# 已解决的问题（踩坑记录）

只记录**对当前代码还有用**的坑：现象 → 根因 → 做法 → 防复发。
旧赛道管线（YAML 编译 / 地图编辑器 / 程序化赛道 / 旧渲染环境）相关的历史记录已随管线一起删除，见 git 历史。

## 车辆物理

- **一进场就被弹飞**：GEVP 的 `Wheel.previous_global_position` 初值 `(0,0,0)`，首帧算出的轮速极大。建车与每次重置时都要重种 `previous_global_position` / `previous_velocity` / `spin` / `force_vector` 等并复位传动系（否则倒挡重置会自己倒车）。防复发：`auto_test` 的着地 + 怠速检查。
- **快速压缩车身沉进地面**：上游把 m/s² 与 mm/s 相减，`max_spring_length` 被压成 0。已改成 `max_spring_length = spring_length`（`addons/gevp/scripts/wheel.gd`）。防复发：`test_suspension`。
- **重置后被弹飞**：直接写 `RigidBody3D.global_transform` 会被物理服务器旧状态拉回。改用 `PhysicsServer3D.body_set_state()`（`session.gd` 的 `place_car()`）。
- **低扭矩车起步发木**：上游起步要等发动机空转到 `clutch_out_rpm` 才接合离合。现在踩油门时离合从怠速线性滑磨接合，空挡立即挂 1 挡。
- **落地扎进路面 / 胎顶插翼子板 / 急刹前唇刮地**：胎壁压缩 + 硬限位 + bump stop 改用地面法线，`rest` 统一 0.5；低前唇车抬 `ride_height`（实现为轮子挂点下移，操控零影响）。细节见[车辆物理与配色](vehicle-physics.md#悬挂行程与轮胎穿模)。防复发：`test_suspension`。
- **轮胎 30°~40° 侧偏犁地**：GEVP 刷子胎没有过峰回落，已换成简化 Pacejka（峰值 6.9°、峰后回落、摩擦圆、载荷敏感）。防复发：`make probe` / `make bench`。
- **高速满舵反而转不动 / 手刹漂移反打没反应**：锁转角不随车速、车身侧偏收紧；防滑介入误判且介入时挡掉反打。已改成速度敏感锁转角 + 漂移反打放开 + 横摆误差判据（见 vehicle-physics）。防复发：`make probe`。

## 音频

- 全局音频用静态类 `AudioManager`（不是 autoload —— 无头 `-s` 脚本里 autoload 还没注册），播放器挂在懒创建的 `_AudioRoot`（`PROCESS_MODE_ALWAYS`，暂停时 BGM 照常响）。总线 Music / SFX（Engine、Vehicle 子总线）；UI 音效由 `node_added` 自动挂到 `MenuItem` / `Button`：每个音效两个变体随机、聚焦刚落下有 `HOVER_GRACE_MSEC` 静音期。防复发：`make test-audio`。

## 相机

- 追尾机位**独立于车身**（用车的当前位置重建，不挂车上，所以距离恒定、不跟着侧倾晃）；纵向鼠标位移一律丢弃、停手自动回中；切换视角有过渡。防复发：`test_camera`。

## 资产与渲染

- **F40 落地内饰穿进路面**：资产侧那次座舱下移把地板压到了底盘护板以下。在资产侧抬高温室 0.105 m（整车高 1.227 m），游戏侧 `ride_height` 调 0.035。防复发：`test_suspension` 的「车壳最低点高于地面」。
- **开辉光后亮场景整片发白**：天空太阳圆盘与路面亮度挨着，阈值一低路面一起被点亮。阈值 0.95、`glow_levels` 收窄到 `1/0.5/0.15`、`glow_bloom = 0`。改辉光参数要看最亮和最暗两个极端场景。
- **截图脚本卡死**：`await RenderingServer.frame_post_draw` 在窗口被遮挡时可能永不触发。一律改用有界帧等待（`for i in N: await process_frame`）。
- **地图地形发黑、棕榈发黄绿**：glb 的顶点色是**数据通道**（地形 `masks`：R=礁石 / G=植被、植物 `Wind`：R=摆动 / G=高度，B 都是 0），Godot 导入器一律 `vertex_color_use_as_albedo = true`，B 通道 0 把颜色乘没。`MapMaterials.apply()` 统一关掉；读顶点色的 shader 直接读 `COLOR` 即可，不靠 albedo 乘色。防复发：`test_model_map` 检查没有材质开着 `vertex_color_use_as_albedo`。
- **自定义 shader 里法线图采样出「朝下的法线」**：法线图按 `compress/normal_map=1` 导入会压成 RGTC（只有 R/G 两通道，Godot 自己的材质在 shader 里重建 B），自定义 shader 直接 `texture()` 取不到蓝通道，法线方向整个翻掉（地形全黑）。做法：法线图改 BC7 三通道（`compress/normal_map=0` + `compress/high_quality=true`），shader 里也不加 `hint_normal`。防复发：地形 shader 渲染结果看得到正常受光（见 `terrain_blend.gdshader`）。
- **把 `sampler2D` 传给同一个 helper 函数会编译失败**：报 `Sampler argument 0 of function 'tri_sample' called more than once using textures that differ in either filter, repeat, or texture hint setting` —— 噪声图没写 `filter_linear_mipmap_anisotropic`，和贴图 sampler 的 hint 不一致。做法：所有会传进同一个三平面 helper 的 sampler 用完全相同的 filter/repeat hint（`foliage.gdshader` 的 `detail_noise` 和贴图一致）。

## 测量方法

- 余量要用**轮胎圆柱**做实体求交，不能用球体到网格的最近距离（轮拱内衬、底盘的合法重叠会算成穿模）。
- 车壳最低点用**真实低位顶点**量，不用 AABB 角点（过度悲观）。
- 「胎顶上抬量」推导依赖 vehicle-physics 里的三条恒等式，别漏掉静态悬挂长度。

## 配色与悬挂调参

- GEVP 的 `calculate_spring_rate` 用 `行程 × rest`：改任一个都要保持乘积不变，否则刚度 / 阻尼 / 手感都变。
- 抬车高是下移轮子挂点而不是加长悬挂，静态长度 / 刚度 / 阻尼 / CG 都不变，实测加速不变。

## 工程与工具

- **门禁跑到一半静默挂住**：同样是死等 `frame_post_draw`，已改有界帧等待。
- **CI 导出 Windows 失败**：Godot 版本号两种格式别用混 —— release tag / 资产文件名用短横线（`4.8-stable`），导出模板目录名用点（`4.8.stable`）。
- **CI 导出显示成功但没产物**：Windows 版 Godot 是 GUI 程序，PowerShell 用 `&` 不等待。改在 `ubuntu-latest` 用 Linux 版交叉导出；每步查退出码并扫日志里的脚本错误（Godot 编译失败也返回 0）。
- **资源导入静默失败**：`.blend` 会被 Godot 交给 Blender 导入器，没有 Blender 的环境会连累整条导入队列。`.blend` 只能放在带 `.gdignore` 的 `source/` 下（`source/maps/`、`source/vehicles/`）；CI 导入后核对产物数量与关键图集。
