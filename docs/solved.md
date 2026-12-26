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
- **撞车音效 / 镜头抖动 / 火花一直不触发**：`RigidBody3D` 没有 `get_contact_impulse`（只有 `get_contact_count`），早先的 `_on_body_entered` 调它拿到 null、冲量恒为 0 → `strength` 永远 0。接触点 / 法线 / 冲量要走 `PhysicsServer3D.body_get_direct_state(vehicle.get_rid())`：遍历 `get_contact_count()`，优先本次碰撞对象且冲量最大的那个接触（`get_contact_impulse(ci).length()` 42 km/h 撞地形约 12500），`get_contact_local_position/local_normal` 都是全局坐标。`body_entered` 回调和 `_physics_process` 里都能读。防复发：`auto_test` 的撞墙段（镜头抖动 / 火花）与 `test_camera` 的震动检查。
- **高速满舵反而转不动 / 手刹漂移反打没反应**：锁转角不随车速、车身侧偏收紧；防滑介入误判且介入时挡掉反打。已改成速度敏感锁转角 + 漂移反打放开 + 横摆误差判据（见 vehicle-physics）。防复发：`make probe`。

## 音频

- 全局音频用静态类 `AudioManager`（不是 autoload —— 无头 `-s` 脚本里 autoload 还没注册），播放器挂在懒创建的 `_AudioRoot`（`PROCESS_MODE_ALWAYS`，暂停时 BGM 照常响）。总线 Music / SFX（Engine、Vehicle 子总线）；UI 音效由 `node_added` 自动挂到 `MenuItem` / `Button`：每个音效两个变体随机、聚焦刚落下有 `HOVER_GRACE_MSEC` 静音期。防复发：`make test-audio`。

## 相机

- 追尾机位**独立于车身**（用车的当前位置重建，不挂车上，所以距离恒定、不跟着侧倾晃）；纵向鼠标位移一律丢弃、停手自动回中；切换视角有过渡。防复发：`test_camera`。

## 资产与渲染

- **F40 落地内饰穿进路面**：资产侧那次座舱下移把地板压到了底盘护板以下。当时在资产侧抬高温室 0.105 m（整车高 1.227 m），游戏侧 `ride_height` 调 0.035。防复发：`test_suspension` 的「车壳最低点高于地面」。
  - 2026-12-26 六视图重构把车高压回参考 1.120 m、改由座舱整体下移（不再抬高温室），护板底变成最低点 6.3 cm；`ride_height` 0.035 → 0.040，落地余量实测 +9.0 mm（静止离地 103 mm），`test_suspension` 仍通过。
- **F40 后盖「拱起一块、跟后窗接不上」**：为了让侧视对上参考快背线，`BODY_TABLE` 把车壳后甲板抬成 y≈1.0 处的宽圆顶（zc/zf 0.996/1.000），比只到 y 0.974、冠线 0.990 的后窗还高——侧面/后 3/4 就是一块跟玻璃不相干的红色鼓包，还把后窗后缘埋掉（`RearWindow_Glass` 对 `Body_Shell` 18 对相交）。做法：**快背整段交给温室，车壳退到玻璃边线以下**——`CANOPY_TABLE` 从 20 行扩到 26 行直到 y 1.650（后段冠线 1.036 → 0.856，末三行 0.830 / 0.790 / 0.760 陡插甲板）、后窗 `REAR_GLASS_Y1 0.974 → 1.440` + 圆角后缘 `rear_glass_y1(t) = 1.440 − 0.105·(|t|/0.86)^4`、温室网格 `ny 128 → 172`（y 到 1.650）、`canopy_normal` 上界跟着放到 1.649（不改会在尾段落到 0.999 截断、法线算错）、发动机百叶 9 → 19 片跟到 y 1.340；`BODY_TABLE` 后段（y 0.85–1.45）降成比玻璃边线低 22–60 mm 的**单调**肩台（y 0.90–1.05 zc/zf 0.890/0.897 → 0.892/0.899）。两条踩过的坑：① 温室尾端若跟甲板差 1–4 mm 几乎相切，两个面在渲染里互相穿插出条纹 → 尾端要陡插（末 5 cm 掉 7 cm）；② 甲板在 y 0.90 若起一个 0.95 的脊（比 C 柱根部高），会在温室侧壁交点冒出一个尖角折痕（bt 侧视特写能看到）→ 甲板从肩线到尾必须单调，不要局部鼓包。验收：侧视顶部轮廓 0.50–1.60 m 段与参考差 ≤ ±9 mm（修前 0.90–1.50 为 −8…−12 mm）、`RearWindow_Glass` 对 `Body_Shell` 0 相交、`make gaps` 无变化、`test-carmodel`/`test-suspension`/全量 `test` 通过。诊断手法：`/tmp/check_fastback.py` 式纯 Python 复算（复刻 `hermite()` 读 `BODY_TABLE`/`CANOPY_TABLE`，逐 y 比冠线、玻璃边线、甲板肩台与尾端埋深），改表前先算一遍，别靠肉眼猜。
- **开辉光后亮场景整片发白**：天空太阳圆盘与路面亮度挨着，阈值一低路面一起被点亮。阈值 0.95、`glow_levels` 收窄到 `1/0.5/0.15`、`glow_bloom = 0`。改辉光参数要看最亮和最暗两个极端场景。调完白天护栏金属反光和车尾高光仍会过曝成白斑 → **辉光默认关**（`RenderSettings` 的 `glow.default = 1`），夜里想要车灯光晕再手动开；默认值按实机对比图定。夜色档的**阈值**可在天气表里写 `glow_threshold`（tokyo `weather_over.night` = 1.10，让亮窗 / 霓虹刚过阈值起小光晕），但辉光**开关**只听设置（`RenderSettings.glow_enabled()`），天气表不能强制开关。
- **截图脚本卡死**：`await RenderingServer.frame_post_draw` 在窗口被遮挡时可能永不触发。一律改用有界帧等待（`for i in N: await process_frame`）。
- **地图地形发黑、棕榈发黄绿**：glb 的顶点色是**数据通道**（地形 `masks`：R=礁石 / G=植被、植物 `Wind`：R=摆动 / G=高度，B 都是 0），Godot 导入器一律 `vertex_color_use_as_albedo = true`，B 通道 0 把颜色乘没。`MapMaterials.apply()` 统一关掉；读顶点色的 shader 直接读 `COLOR` 即可，不靠 albedo 乘色。防复发：`test_model_map` 检查没有材质开着 `vertex_color_use_as_albedo`。
- **自定义 shader 里法线图采样出「朝下的法线」**：法线图按 `compress/normal_map=1` 导入会压成 RGTC（只有 R/G 两通道，Godot 自己的材质在 shader 里重建 B），自定义 shader 直接 `texture()` 取不到蓝通道，法线方向整个翻掉（地形全黑）。做法：法线图改 BC7 三通道（`compress/normal_map=0` + `compress/high_quality=true`），shader 里也不加 `hint_normal`。防复发：地形 shader 渲染结果看得到正常受光（见 `terrain_blend.gdshader`）。
- **把 `sampler2D` 传给同一个 helper 函数会编译失败**：报 `Sampler argument 0 of function 'tri_sample' called more than once using textures that differ in either filter, repeat, or texture hint setting` —— 噪声图没写 `filter_linear_mipmap_anisotropic`，和贴图 sampler 的 hint 不一致。做法：所有会传进同一个三平面 helper 的 sampler 用完全相同的 filter/repeat hint（`foliage.gdshader` 的 `detail_noise` 和贴图一致）。
- **一次性发射器「在发射」却一个粒子都没有**：`GPUParticles3D.amount_ratio` 默认 1，但 `FxAssets.new_emitter()` 为省开销建好即设 0（平时不模拟的发射器）；回火这类按需 `restart()` 的 one_shot 发射器要先写 `amount_ratio = 1.0`，否则 `emitting` 走过一轮、`restart()` 也不出粒子（尾气烟常驻发射所以看不出来，只有回火 / 火花这种一次性发射会空）。撞墙火花在 `burst()` 里同时写 `amount_ratio`，回火在 `_make_flame()` 里写死 1.0。
- **木屋细节件配太暗会糊成一团黑**：`Villa_Trim` 第一次给 glb 基色 (0.10, 0.066, 0.042)（线性转 sRGB ≈ 0.35）加 planks `tint 0.34`，叠上阴影面后门窗框 / 椽头 / 甲板收边和墙板分不出层次；木件 `tint` 要落在门（0.42）和墙板（0.86）之间、约 0.55–0.60（最终 0.58/0.47/0.37），阴面阳面都读得出框线。
- **弯道箭头牌插进护栏**：`Sign_Arrow_Boards` 原来中心按 `bar_off + 0.7` 摆，但牌宽 1.9 m、立柱在 ±0.8 m，内侧立柱落到 `bar_off - 0.10`、牌面内缘落到 `bar_off - 0.25`，与护栏带（`bar_off -0.08..+0.04`、立柱 `+0.10`）直接穿插。中心要退到 `bar_off + 1.25`（内侧立柱 `+0.45`、牌内缘 `+0.30`）才完全在护栏外；距离牌（`bar_off + 1.3`）本来就够远。
- **木桥的三处穿帮**：① 横梁（原宽 12.6 m）两头露出 12 m 甲板 0.3 m、下面没东西托着，侧视是一排悬空小方块 → 横梁收到 12.3 m，甲板边缘 ±(5.98..6.20) 加一道 0.22×0.34 纵向边梁（`Track_Deck_Rails`，`Timber`），梁端藏进边梁里；② 桥上检查点门架的立柱原来 `half = 6.15`（套在栏杆 6.02..6.32 里、外侧管还悬出甲板 0.4 m 贴水面）→ deck 段改 `half = 5.70`（管外缘 5.995 离栏杆内面 6.02 还差 2.5 cm，整簇站在甲板上），腿底从 `-0.6` 抬到 `0` 并加 0.6 m 钢底板；横幅列数按 `2*half-1.4` 自动收成 18 列（9.9 m）；③ 甲板侧面 / 底面沿用的是桥面贴图（`track_kit.ribbon` 的 u = lat，竖直侧面上 u 恒为 ±6 → 纹理抽成一列竖条）→ `build_road` 的 deck 剖面把侧面 / 底面分到第 4 个材质槽 `Timber_Dark`（三平面），顶面仍 `Track_Deck_Planks`。防复发：改 `build_deck_structure` / `build_gantry` 后跑 `make maps && make map-check && make test-map`，实机看桥侧面（竖直面贴图方向）与桥上那座门架的立柱是否立在甲板上。
- **远海一片雪花噪点**：`water.gdshader` 的浪尖白沫 `crest` 直接取 `fn2 = texture(foam_noise, fuv * 2.1 ...)` 再 `smoothstep(0.55, 0.80)`，百米外每像素跨好几个噪声周期（欠采样 / aliasing），外海 `crest_foam = 0.35` 把随机采样点打成一整片白雪花；同时远海补的解析波坡度 `gw.yz * far_mix` 给的是**未归一化**梯度（满幅度时 `wave_strength` 0.85 乘上去法线倾角近 30°，反射在映天 / 映深水间逐像素跳变）。做法：`crest` 乘 `1 - smoothstep(60, 300, cam_dist)` 距离淡出，远海坡度 `gw.yz * far_mix * 0.5`，外海 `rough_max` 0.18 → 0.24（高光更散）；不要把 `crest_foam` 当噪点滤镜加大。
- **浅水珊瑚被「漂白」**：三层叠加 —— ① 岸线泡沫只看垂直水深（`rim` / `shore` 带 ~1 m），花园礁墩在 `layout.py` 里偏移 64/76 设计单位，偶数号落到 `lg = 9`（`floor = -0.40 - 1.5*smoothstep(0,30,lg)` 只 -0.8 m），礁墩顶被 `min(h, floor)` 钳到贴水面，整座花园盖满白沫；② `Water_Lagoon` `shallow` (0.30,0.78,0.76) 太亮 + `absorb 0.85`（2 m 水深 alpha 已 0.82）把水下一切洗成亮青；③ 地形焦散 `caustic_strength 0.9` + 近白 `caustic_color`。做法：数据侧 `place_coral` 按源 mesh 实际高度 × 实例缩放把珊瑚顶压在水面下 ≥1.2 m（`CORAL_CLEAR`，放不下就跳过），花园礁墩移到 56/60（`lg >= 25`）并把泻湖底加深到 `-0.40 - 1.9*smoothstep(0,30,lg)`（最深 2.3 m）；`Water_Lagoon` `absorb` 0.85 → 0.50、`shallow` → (0.20,0.60,0.58)；焦散 `caustic_strength` 0.9 → 0.34、`caustic_color` → (0.58,0.85,0.92)。防复发：改 `layout.py` 花园偏移 / `smoothstep` 过渡带时用 numpy 数一下花园范围内 `terrain <= -1.2` 的面积；改 `props.py` 摆放后核对 `Coral_*` 顶点最高 z ≤ -1.2（Blender 脚本 `max((matrix_world @ v.co).z)`）。
- **沙滩贴图看着像干裂泥滩**：旧 `sand_01` 1k 贴图裂缝和深浅斑块在 7 m 三平面平铺下变成大块龟裂硬壳，沙滩像干掉的泥地。换成 Poly Haven `dense_sand`（细密压实沙，diff/nor_gl/arm 1k JPG），按平均色换算 tint（新图 mean sRGB 0.577/0.504/0.390，旧 0.648/0.586/0.436，旧 tint 0.92 → 新 tint (1.03,1.06,1.03)），`tile` 7.0 → 6.0、`normal` 0.7 → 0.55；旧 `sand_01` 目录删掉，`.import` 照抄模板（diff/nor `high_quality=true`、arm `false`、`normal_map=0`）再 `godot --headless --import` 生成 uid / remap。
- **沙滩红伞变粉、奶油毛巾变白**：`palette.py` 里的 `Prop_*` 颜色是按设计稿写的 sRGB 数值，却直接塞进了 Principled Base Color（线性空间）——线性当 sRGB 用会整体提亮去饱和，红 (0.72, 0.16, 0.10) 渲染出来是粉红，奶油 (0.86, 0.80, 0.62) 直接白掉。做法：`palette.py` 加 `_srgb_to_linear()`，只给 `Prop_*` 材质加 `srgb=True` 标志、`material()` 按标志转换，glTF / Godot 导入（线性→sRGB）后最终 `albedo_color` 正好等于设计 sRGB（实测 `Prop_Canvas_Red` (0.72, 0.16, 0.10)、`Prop_Canvas_Cream` (0.86, 0.80, 0.62)）。别把它套到其他材质上 —— 那些颜色本来就是按线性调的，会变暗。防复发：改了 palette 的 sRGB 材质后跑 headless 脚本读实例材质 `albedo_color` 对比设计值（Linear→sRGB ≈ `pow(c, 1/2.2)`）。
- **沙滩毛巾是一张 3×5 的纸片**：原来 `towel_object` 只铺一层平面网格，平躺在地形上像一块白卡片（颜色削白后更明显）。做法：`beach_kit.towel_mesh(rng, width, length, thick, nx, ny)` 生成 6×12 曲面 —— 上下两层布 + 卷边 + 圆角 + 3 道织纹色带，返回 `(V, F, M)` 双材质槽（槽 0 布身 / 槽 1 条纹），`props.py::towel_object` 逐顶点 `terrain(px, py) + 0.032 + lz` 贴地形铺放、红 / 奶油交替。注意抬升别低于 ~3 cm：地形渲染网格是粗网格线性插值，0.012 m 的抬升会被沙面在格子中间戳穿（毛巾露出一块块沙）。
- **路缘红 / 白太纯像塑料**：`Kerb_Red` / `Kerb_White` 在 `MapMaterials.MATERIALS` 里 tint 太平（(1.0, 0.24, 0.20) / (0.97, 0.97, 0.95)），乘在同一张 `concrete_wall_009` 上仍然是一整条鲜红 / 惨白，跟做旧的混凝土纹理打架。做法：只调 tint 做旧 —— 红 → (0.62, 0.17, 0.13)、白 → (0.83, 0.81, 0.77)（暖灰白），贴图 / 结构不动；`Pit_GarageClutter` / `Pit_TimingTower` 共用 `Kerb_Red` 的地方一起变做旧色。
- **阔叶树太稀像一把伞**：`flora_kit.tree_mesh` 原来每棵就几根枝 + 70 片大折叶，冠内空、远看稀疏。做法：重写成 13 簇两层密冠（1 顶 + 5 内环主枝从 fork 出发 + 6 外环次枝挂在最近内环枝 0.58 处），每簇 15 片小折叶（l 0.42..0.74、宽比 0.58..0.80），冠幅仍收在 `crown_r` 内、树数与源 mesh 数不变；单棵约 476 → 1,016 tri，实例化总三角仍在 5,000,000 预算内（`make map-check` 的 `instancing_and_budget`，当前数字看输出）。再加叶前先看预算。
- **门架横幅远处白格出细噪点**：`banner.gdshader` 的布纹 `weave`（`weave_freq = 28`）与静态褶皱 `cloth_fold` 都是高频：几十米外一个像素跨好几个布纹周期 / 褶皱采样点，白格上就打成一层细噪点（MSAA 也压不住，因为发生在纹理 / 程序噪声采样而非几何边缘）。做法：fragment 按布面像素足迹 `fw = max(fwidth(p.x), fwidth(p.y))` 做距离淡出 —— `weave_fade = 1 - smoothstep(0.022, 0.065, fw)`（ALBEDO 用 `weave * weave_fade`）、`fold_fade = 1 - smoothstep(0.07, 0.20, fw)`（`fold = (fold_h - 0.5) * fold_fade`）；同时把 `cloth_fold` 低频化（`vnoise(p) * 0.70 + vnoise(p * 1.63 + ...) * 0.30`）、顶点位移降频（`wp = vec2(z, y) * 0.92 + ...`，原 1.15 / 2.17）防 2×2 顶点欠采样。验证：近景 / 42 m / 90 m 实机截图白格干净。
- **礁石像光滑土包，加细节时又把整套摆放挪了位**：`reef_kit.rock_mesh` 原来是 10×7 UV 球 + 3 组低频 sin×sin，面宽到分米级、轮廓是大平面；改成 22×12，极点收成单个顶 / 底顶点（扇面封口，不留退化四边形），低频三项原样保留，底部仍钳平 `-0.28*radius`（中途加过 ridged 折痕，观感问题见下一条）。坑：`rock_mesh` 开头的 `rng.uniform(0, 6.28, 6)` 用的是共享 rng，多抽 / 少抽一个数会把后面全部礁石 / 珊瑚 / 海边道具的摆放序列整体挪位（before/after 对比图机位错位）——新细节只能复用这 6 个相位或常量，不能再加 rng 调用；`beach_kit` 的 boat / kayak / surfboard / umbrella / buoy 同理，它们本来就不抽 rng。
- **礁石加了 ridged 折痕后变成直角槽 / 刀切面**：22×12 UV 球上原本加的 3 组 ridged `abs(sin)` 折痕 + `sharp_angle=42` 拆法线，实机近看是几类穿帮：正中的硬边长方形暗凹槽（`Rock_049` 最明显）、大块刀切平板、碎皱硬棱，局部的 facet 像低模宝石 / 板砖。根因是 `abs(sin)` 在零点成折线，每格约 0.3 m 的顶点密度下阈值一拆法线，相邻面就成硬边，平面化后像机械切口——这种碎折细节在这个网格密度下补不回来。做法：撤掉 ridged 三项，换成 2 组中频平滑乘性起伏 `0.070*sin(5.3 d0 + 3.7 d2 + ph1)*sin(4.3 d1 + 0.6 ph2) + 0.048*sin(7.9 d0 - 4.6 d1 + ph4)*sin(6.2 d2 + ph5)`（仍只用原来那 6 个相位，rng 消耗不变，实例位置不挪），`sharp_angle` 42→58（只让大拐角出硬边）；当前 `rock_mesh` 的位移公式与相位就是这一版（对比图当时留在 `tools/shots/`，不入库）。防复发：礁石这类圆润不规则的形体用低 / 中频平滑起伏 + 顶点密度做轮廓，不要用 `abs(sin)` ridged 折痕；`sharp_angle` 起步 55+。
- **小船座板从白船壳两侧顶出来**：`boat_mesh` 的 2 块座板半宽按 0.90 × 外层船宽算，但座板高度处内壳只有外层宽度的 ~0.85，两个棕色三角形从船壳两侧穿出。座板半宽改 0.82 × 外宽（留 2~3 cm 缝）。同一轮里：船 13 站 × 11 点超椭圆截面（原 7 站 × 7 点）、皮划艇 13 站 × 9 点半椭圆壳 + 拱形甲板（原 7 站 × 5 点 + 一条平甲板）、冲浪板 12 站 × 12 点超椭圆截面（原 8 站 × 8 点）、雨伞 24 边双面伞面 + 中环拱肩 + 12 道波浪下摆 + 顶套（原 12 边单锥）、浮标 14 边 × 12 站车削 + 8 边锥形桅杆 + 八边顶灯（红 / 白带 z 边界 -0.03..0.10 保持不变）。横幅 `track_kit.build_gantry` 的 `sub` 2→4（每格 0.1375 m）：`verify.py` 的 `banner_cover`（full-bleed、两色、背面面数 ≥ 正面）照样过，但静帧 8.5 m 机位几乎看不出差别（布浪波长 2.7 / 1.2 m，原 0.275 m 网格已够平滑），收益在近距离与摆动时的下摆曲线。
- **珊瑚加细分把整套摆放挪了位 / 被水面压扁**：`reef_kit` 的 `brain_mesh` / `staghorn_mesh` / `fan_mesh` 都吃共享 rng，而且 `props.py::place_coral` 用每个源 mesh 的 `max(z)`（`coral_h`）算 `room` 上限来钳实例缩放（`sc = min(sc, room)`，还决定 `room < 0.25` 时跳过摆放）。改细分时两件事都必须守住：① rng 消耗数量 / 顺序不变 —— `fan_mesh` 旧版每顶点抽一次 `rng.uniform(0, 0.2)`（10×15 = 150 个），改成 12×28 扇格后仍然先抽这 150 个（`rng.uniform(0, 0.2, 150)`，向量化与逐次调用序列一致）再把旧抖动表双线性重采样到新网格；`staghorn_mesh` 只动 `mb.cyl` 的边数 / 分段，不碰 `branch()` 里的 `rng.random/normal/uniform`；`brain_mesh` 仍只抽 3 个相位。② 高度归一到旧网格的 `max z`（旧网格公式不带新项重算一遍当基准，再把新顶点 z 乘 `old_h / new_h`）。防复发：改完重建后从 `atoll.blend` 导一份 `Coral_*`/`Palm_*` 的 `matrix_world` 快照和改前比对（本轮 1431 个实例 0 处差异），别只看 `make map-check` 过没过。
- **`mathutils.Vector.length` 是属性不是方法**：`reef_kit.staghorn_mesh` 里写 `ax.length()` 会报 `TypeError: 'float' object is not callable`；`normalized()` 才是方法。
- **给非标牌物体加文字漏了 flush**：`_text()` 只是排队，`_flush_texts()` 才把排队的 FONT 曲线转成 mesh —— 现在 `build_markings`（发车格格号）/ `build_signage` / `build_pit_building`（门号牌 / 楼名）各自在末尾调一次。在任何别的函数里排了文字就得自己再调一次 `_flush_texts()`，否则文字永远不生成也不报错（门号牌只剩空蓝板）。建筑文字用 `coll_name="Props"`，`verify.py` 的 Signage 文本检查不会管它们。
- **玻璃补了反射却不亮 / 太亮变蓝塑料**：`StandardMaterial3D.albedo_color` 是 **sRGB**，深色 tint（如 0.12）转线性只有 ~0.013，再乘 `metallic` 几乎不反光（看着还是黑片）；想让它像玻璃，tint 要提到 sRGB 0.3–0.4、`metallic` 0.5 左右（Pit_Glass / Villa_Glass 最终 0.34–0.41 / 0.55），提到 0.46+ / 0.68 又会变成一整条亮蓝塑料。卷帘门（`NOISE` 的 `ribbed` 档）用运行时 `Image.create` 生成 96×96 的条纹 albedo / roughness / 法线三张 `ImageTexture`（12 条板，法线斜率 0.55），不用新贴图文件。
- **金属 / 轮胎墙叠噪声后出现大块云斑、发蓝**：`NoiseTexture2D` 当 roughness_texture 时噪声 0..1 全幅映射到粗糙度，低频噪声会产出半个车身大的明暗云斑；`tint` 压太暗 + 金属度 0.9 时天空反射的蓝会被放大成塑料蓝。做法（`MapMaterials.NOISE` 表）：噪声频率按材质分档（镀锌钢 0.11 细颗粒、橡胶 / 路漆 0.015 低频），粗糙度噪声用 `Gradient` 收窄到 0.30–0.70 再乘，倍率按「噪声均值 ≈ 0.5」配（`rough = 目标粗糙度 / (glb 原值 × 0.5)`）；镀锌钢 `tint` 保持中性灰（≈0.75，别偏蓝）。
- **HDRI 天空过曝 / 太阳和方向光对不上**：换 `PanoramaSkyMaterial` 后整场发白（HDRI 比程序化天空亮得多），而且贴图里的太阳和 `DirectionalLight` 不是同一个方向（车漆 / 水面的天空反射里会出现第二个太阳高光）。做法：
  - 亮度：`CarSpecs.TRACKS` 里 `sky_energy`（贴图 `energy_multiplier`，背景 / 反射 / 环境光一起缩放）压到 0.7，`ambient` 0.85→0.45、曝光 0.95→0.75，再不压沙地冲白、白云糊成一片。
  - 对齐：Godot 全景映射 `u = atan2(x, -z)/(2π)`（0=-Z、0.25=+X、0.5=+Z、0.75=-X）、`v = acos(y)/π`（0 天顶、0.5 地平）—— 在 HDR 里找最亮像素 `(u, v)` 得太阳高度 `(0.5 - v)·180°`、方位 `u·360°`。`sun_rot` 俯仰设成 `-高度`、偏航设成 `180 - 方位`（`φ_target = 180 - yaw`）；`sky_rotation.y`（度，`Environment.sky_rotation` 本身是**弧度**，session 里转换）设成 `φ_sun - φ_target`（正偏航让画面里的太阳向方位角减小方向移动）。atoll：太阳 u=0.5947、v=0.2334 → 高度 48°、方位 214° → `sun_rot (-48, -32, 0)`、`sky_rotation.y = 2.1`。实测残差 < 0.2°。
  - 导入：HDR 用 `compress/mode=0`（无损）+ `mipmaps/generate=true` + `detect_3d/compress_to=0`（有损压缩会在平滑天空上出色带；`detect_3d` 默认 1 会自动转 VRAM 压缩）。
  - 顺便：GDScript 里 `Sky.sky_material` 的类型是 `Material`（没有 `SkyMaterial` 这个可声明类型）。防复发：`test_model_map` 检查配了 `sky_hdri` 的图天空必须是 `PanoramaSkyMaterial` 或带 `panorama` 参数的 `sky_drift.gdshader` `ShaderMaterial`，且 `radiance_size=256`。

## 测量方法

- 余量要用**轮胎圆柱**做实体求交，不能用球体到网格的最近距离（轮拱内衬、底盘的合法重叠会算成穿模）。
- 车壳最低点用**真实低位顶点**量，不用 AABB 角点（过度悲观）。
- 「胎顶上抬量」推导依赖 vehicle-physics 里的三条恒等式，别漏掉静态悬挂长度。

## 配色与悬挂调参

- GEVP 的 `calculate_spring_rate` 用 `行程 × rest`：改任一个都要保持乘积不变，否则刚度 / 阻尼 / 手感都变。
- 抬车高是下移轮子挂点而不是加长悬挂，静态长度 / 刚度 / 阻尼 / CG 都不变，实测加速不变。

## 工程与工具

- **同一进程里第二次加载 glb 地图材质不生效 / 湿化乘两遍**：`load(glb)` 的 `PackedScene` 走资源缓存，多局实例共享同一批 `Mesh`；`MapMaterials.apply()` 把表面材质原地换成了新资源（水 / 植被 / 地形 / 珊瑚是 `ShaderMaterial`），下一局 apply 第一遍 `as StandardMaterial3D` 拿到 null 就跳过、旧的 `StandardMaterial3D` 又被当原材质再加工一遍。做法：`session.gd::_build_map_from_model()` 用 `ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)` 每局拿一份独立资源（glb 无内嵌贴图，约 70 ms）。防复发：`test_model_map` 的雨档探针同时验两局材质不是同一个对象。

- **门禁跑到一半静默挂住**：同样是死等 `frame_post_draw`，已改有界帧等待。
- **CI 导出 Windows 失败**：Godot 版本号两种格式别用混 —— release tag / 资产文件名用短横线（`4.8-stable`），导出模板目录名用点（`4.8.stable`）。
- **CI 导出显示成功但没产物**：Windows 版 Godot 是 GUI 程序，PowerShell 用 `&` 不等待。改在 `ubuntu-latest` 用 Linux 版交叉导出；每步查退出码并扫日志里的脚本错误（Godot 编译失败也返回 0）。
- **资源导入静默失败**：`.blend` 会被 Godot 交给 Blender 导入器，没有 Blender 的环境会连累整条导入队列。`.blend` 只能放在带 `.gdignore` 的 `source/` 下（`source/maps/`、`source/vehicles/`、`source/characters/`）；CI 导入后核对产物数量与关键图集。
