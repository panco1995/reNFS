# 遗留问题

还没做的、或者做了有妥协的部分。

## 玩法缺口

- **只有自由驾驶**：通用标记门已经在模型地图里按 `route.json` 建好（`MapAsset.gate_specs` + `session.gd` 的 `_build_gates`：起终点 `StartFinish` 第 0 道门 + 检查点 `CheckpointNN`，`test_model_map.gd` 校验都在路面上）；过线判定原语也在 `MapAsset`（`gate_crossing(gate, from, to, half_width)` 沿 forward 过线 ±1 / 横向超宽 0、`start_line_crossed(map_id, from, to)` 按起跑线真实位置 + 路宽），但还没接进玩法循环 —— 没有计时、圈数、最佳圈、名次（选图页圈数显示还是 `∞`）。
- **没有存档 / 进度**：只持久化设置（视角 / 画质 / 显示（全屏、分辨率）/ 键位 / 语言 / 音频，`user://settings.cfg`）；成绩、解锁、车身配色都不落盘。

## 已知限制

- **车辆参数有估算成分**：动力参数按实车资料调校并 `make bench` 校准（见 [docs/assets.md](assets.md#车辆数据来源)），悬挂行程 / 阻尼 / 防倾杆 / 配重 / 重心 / 轮胎宽度与摩擦 / 碰撞盒按车型与包围盒估算，`ride_height` 按悬挂门禁实测取值。都在 `car_specs.gd` 的 `CARS` 里。
- **悬挂物理行程受轮拱余量限制**：低前唇车（gt1 / 996 / f40）必须抬车高，轮拱空隙相应变大；再压下去要缩短行程 + 更硬限位。
- **只有 `Paint_` 材质跟着换色**：玻璃、灯组、轮毂、卡钳、碳纤维、内饰保持原色，扩大换色范围要在 `CarModel` 里加材质归类。
- **渲染**：天气按选图页的天气档切换（`CarSpecs.WEATHERS` 的 `day` / `dawn` / `sunset` / `overcast` / `night`，不是实时昼夜循环），天空 HDRI 由 `scripts/game/sky_drift.gdshader` 缓慢漂移（`SKY_COORDS` 同映射 + 小振幅方位 / 垂直呼吸，`Sky.PROCESS_MODE_INCREMENTAL` 控开销；不是可交互阴晴）。**体积雾**默认开（`Environment.volumetric_fog_enabled`，密度 / 底色 / 各向异性 / 散射长度按天气表的 `vfog_*`），设置 → 画面可关。车辆特效全部程序化（0 贴图）：胎痕 `SkidMarks`（MultiMesh 环形缓冲 2048 段 + `skid.gdshader`）、胎烟 / 离地扬尘 / 雨天水雾 `WheelFx`（`puff.gdshader`）、尾气 + 换挡喷烟 + 高转收油回火 `ExhaustFx`（尾管位置取车模 `Exhaust*Tip*` 节点，Model Y 无排气不建）、撞护栏火花 + 尘土 + 闪光 `ImpactFx`（`spark.gdshader`）、速度感动态 FOV（`CameraRig`，最多 +4°）、海鸥群 `BirdFlock`（4 群 × 9 只、单 MultiMesh 1 draw call、`bird.gdshader` 拍翅）。画质项已接进设置（Glow / SSR / SSAO / 柔光阴影 / 抗锯齿 / 体积雾），显示项已接进设置（全屏 = 桌面分辨率、窗口化可选 16:9 分辨率；全屏时分辨率置灰）。未做：
  - **玻璃折射**：`KHR_materials_transmission`（灯罩 0.92~0.94）Godot 导入器不带，玻璃只是 alpha 透明（清漆层已从 GLB JSON 补回，见 `car_model.gd`）。
  - **色调映射**：现用 ACES + 每图曝光（atoll 0.75），AgX 试过偏暗偏灰，未定。
  - **车辆特效的边界**：胎痕只在 `Road` 组留痕（草地 / 沙地不留）；雨天只有轮后水雾，没有前挡雨滴 / 车身水珠；海鸥群由 `TRACKS[<id>]["birds"]` 按图声明（atoll 4 群，没配就没有），只是沿 `route.json` 中心线在路侧上空绕圈盘旋（不落水面、不避让车）；撞墙火花 / 尘土在白天强光下对比偏弱（叠加混合），夜里更明显。
  - **模型地图写实化做了大半**：路面 / 沙地 / 土 / 礁石 / 木桥面 / 木作 / 茅草 / 混凝土墙 / 路缘已换贴图 PBR（`MapMaterials` + `terrain_blend.gdshader`），护栏 / 轮胎墙 / 轮胎墙白带 / 路漆 / 非珠光贝壳叠了运行时噪声微变化（`MapMaterials.NOISE`），珊瑚 6 种 + 珠光贝壳 3 种已换 `coral.gdshader`（脑纹 Voronoi / 扇面放射肋 / 鹿角环纹与枝梢 / 珠光 Fresnel 虹彩），维修区大楼 / 水上屋已换混凝土墙、条纹卷帘门、木挂板、反射玻璃（两栋建筑也都补了几何细节：大楼是壁柱 / 腰线 / 雨棚 / 窗竖梃 / 门框卷帘盒 / 门号牌 / 屋顶女儿墙立边设备 / 落水管 / 端墙门窗，门口另摆轮胎堆 / 工具箱 + 气瓶、屋顶空调机组、计时塔 + 两块玻璃屏（还没接圈数 / 最佳圈读数）、女儿墙 4 面竖旗（`Pit_TireStacks` / `Pit_GarageClutter` / `Pit_RoofUnits` / `Pit_TimingTower` / `Pit_TimingScreen_01..02` / `Pit_Flags`），水上屋是墙角柱 / 踢脚 / 檐口梁 / 窗框窗台中梃百叶 / 门框 / 深色屋脊斜脊卷 + 脊饰 / 檐下椽头 / 甲板收边龙骨 / 躺椅小桌），水面已换 `water.gdshader`（深度 RGB 吸收水色 / 4 层噪声法线 + 域扭曲 + 解析远波 / 顶点位移波浪（水道加密块 + `Wave` 顶点色权重）/ Fresnel 天空反射 + 平面反射（镜像相机 SubViewport，栈桥 / 水上屋 / 棕榈有倒影）/ 动态岸线泡沫 + 浪尖白沫；地形另有水位线湿沙带 + 水下焦散），每档天气都有下雨概率（天气表 `rain_chance`：阴天 75% 最高，白天 8% / 清晨 15% / 日落 12% / 夜晚 15%；开赛掷一次骰子，掷中才按该档 `rain` 雨强下雨）：`rain_screen.gdshader` 全屏雨丝遮罩（`RainOverlay` CanvasLayer 5，三层斜落细丝，0 几何）+ `MapMaterials.WET` 表湿化路面 / 路缘 / 混凝土（roughness 降 + albedo 压暗 + 清漆水膜）+ `water.gdshader` 的 `rain_ripple`（两层网格雨点圆环涟漪），三者都由本局实际雨强 `session.rain` 统一驱动（没掷中就是干爽的这一档），植被已换 `foliage.gdshader`（双面 + 逆光透光 + 顶点色 `Wind` 驱动风摆 + 叶尖渐变 + 树干三平面树皮 + 程序化 alpha 轮廓：按叶卡 UV `discard` 裁叶形 / 锯齿 / 撕裂边 + 叶片级细节：中脉 / 侧脉叶脉、噪声打散枯边、每叶色相明度抖动，叶脉随视距淡出防闪），鱼群已换 `reef_swim.gdshader`（整群慢转 + 上下浮动 + 按 `Swim` 顶点色侧向轴摆尾；9 组 / 455 条），天空已换 HDRI + `sky_drift.gdshader`（云缓慢漂移；4k CC0 全景，见 [`assets/textures/README.md`](../assets/textures/README.md)），路面已补纯白起跑横带（0.45 m × 12 m）+ 12 个双位发车格号（`Track_StartLine` / `Track_SlotNum_01..12`），海岸补了沙滩生活道具（船 / 皮划艇 / 冲浪板 / 遮阳伞 / 毛巾 / 浮标 / 救生圈 / 木箱，`Prop_*` 走 glb 平色，未进 `MapMaterials` 表），见 [`assets/maps/README.md`](../assets/maps/README.md)。还差：叶片轮廓仍是程序化剪影（叶脉 / 枯边已在 shader 里做，但没有贴图级细节 / alpha 贴图）；标牌只剩门架横幅底色 / 起步灯是纯色（横幅另挂 `banner.gdshader`：布面风吹 + 褶皱 / 布纹 / 透光；起步灯由 `StartLights` 运行时 override 发光），距离牌 / 箭头牌 / 文字已走 `NOISE` 漆面噪声。
- **冲出路面会掉出世界**：`COL_Road` / `COL_Shoulder` / `COL_Barrier` / `COL_Terrain` 都是碰撞体，但掉到地形之外不自动复位（只提示按 `R`）。

## 工程待办

- **`auto_test` 不在 CI 跑**：要窗口（合成鼠标事件过不了无头命中测试），只在本地 `make test-auto`；CI 只跑 8 个无头门禁。
- **资产重建没有一致性校验**：`make maps` / `make vehicles` 重建后要自己跑对应门禁（`make test-map` / `make test-suspension` + `make gaps`）。
- **地图只有 1 张**：`atoll`，见 [`assets/maps/README.md`](../assets/maps/README.md)。
