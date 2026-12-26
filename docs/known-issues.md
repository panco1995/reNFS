# 遗留问题

还没做的、或者做了有妥协的部分。

## 玩法缺口

- **只有自由驾驶**：通用标记门已经在模型地图里按 `route.json` 建好（`MapAsset.gate_specs` + `session.gd` 的 `_build_gates`：起终点 `StartFinish` 第 0 道门 + 检查点 `CheckpointNN`，`test_model_map.gd` 校验都在路面上）；过线判定原语也在 `MapAsset`（`gate_crossing(gate, from, to, half_width)` 沿 forward 过线 ±1 / 横向超宽 0、`start_line_crossed(map_id, from, to)` 按起跑线真实位置 + 路宽），但还没接进玩法循环 —— 没有计时、圈数、最佳圈、名次（选图页圈数显示还是 `∞`）。
- **没有存档 / 进度**：只持久化设置（视角 / 画质 / 显示（全屏、分辨率）/ 键位 / 语言 / 音频，`user://settings.cfg`）；成绩、解锁、车身配色都不落盘。

## 已知限制

- **车辆参数有估算成分**：动力参数按实车资料调校并 `make bench` 校准（见 [docs/assets.md](assets.md#车辆数据来源)），悬挂行程 / 阻尼 / 防倾杆 / 配重 / 重心 / 轮胎宽度与摩擦 / 碰撞盒按车型与包围盒估算，`ride_height` 按悬挂门禁实测取值。都在 `car_specs.gd` 的 `CARS` 里。
- **悬挂物理行程受轮拱余量限制**：低前唇车（gt1 / 996 / f40）必须抬车高，轮拱空隙相应变大；再压下去要缩短行程 + 更硬限位。
- **F40 驾驶员兼容暂缓（后期重做）**：F40 按六视图重构后座舱恢复静态比例，游戏内不挂驾驶员角色——`scripts/game/car_specs.gd` F40 `driver` 为空、`driver_f40.glb` 已删除、`poses.json` 无 F40；`verify_cockpit_fit.py` / `verify_fit.py` 只验收其余四车（F40 在 `poses.py` / `verify_cockpit_fit.py` 记在 `DEFERRED`，`verify_fit.py` 的 0.015 净空特例已删）。车内视角靠 `cockpit_eye (0, 0.10, 0)` 抬高眼点、`render_cockpit.py --roof-clearance 0.065` 兜底。撤销项与新尺寸见 `source/vehicles/README.md` §3.4。
- **F40 开门时看到的是门洞内壁**：门板 `Door_L/R` 是从车壳按门缝轮廓切出的外板（切边 / 内侧面 `Trim_Black_Plastic`），座舱门板 `Interior_DoorCard_*` 是内饰静态件不随门移动；门洞在 x 0.700 处留一整面深色内壁（刻意不切穿到座舱，避免与内饰门板 / 地板冲突）。所以开门看到的是门洞深色内壁 + 门板内面，不是真实门槛 / 门框结构；铰链只切到了 F40，其余四车的门缝仍是贴在车身上的线。
- **只有 `Paint_` 材质跟着换色**：玻璃、灯组、轮毂、卡钳、碳纤维、内饰保持原色，扩大换色范围要在 `CarModel` 里加材质归类。
- **渲染**：天气按选图页的天气档切换（`CarSpecs.WEATHERS` 的 `day` / `dawn` / `sunset` / `overcast` / `night`，不是实时昼夜循环），天空 HDRI 由 `scripts/game/sky_drift.gdshader` 缓慢漂移（`SKY_COORDS` 同映射 + 小振幅方位 / 垂直呼吸，`Sky.PROCESS_MODE_INCREMENTAL` 控开销；不是可交互阴晴）。**体积雾**默认开（`Environment.volumetric_fog_enabled`，密度 / 底色 / 各向异性 / 散射长度按天气表的 `vfog_*`），设置 → 画面可关。车辆特效全部程序化（0 贴图）：胎痕 `SkidMarks`（MultiMesh 环形缓冲 2048 段 + `skid.gdshader`）、胎烟 / 离地扬尘 / 雨天水雾 `WheelFx`（`puff.gdshader`）、尾气 + 换挡喷烟 + 高转收油回火 `ExhaustFx`（尾管位置取车模 `Exhaust*Tip*` 节点，Model Y 无排气不建）、撞护栏火花 + 尘土 + 闪光 `ImpactFx`（`spark.gdshader`）、速度感动态 FOV（`CameraRig`，最多 +4°）、海鸥群 `BirdFlock`（单 `MultiMeshInstance3D`、`bird.gdshader` 拍翅）。画质项已接进设置（Glow / SSR / SSAO / 柔光阴影 / 抗锯齿 / 体积雾），显示项已接进设置（全屏 = 桌面分辨率、窗口化可选 16:9 分辨率；全屏时分辨率置灰）。未做：
  - **玻璃折射**：`KHR_materials_transmission`（灯罩 0.92~0.94）Godot 导入器不带，玻璃只是 alpha 透明（清漆层已从 GLB JSON 补回，见 `car_model.gd`）。
  - **色调映射**：现用 ACES + 每图曝光（atoll 0.75），AgX 试过偏暗偏灰，未定。
  - **车辆特效的边界**：胎痕只在 `Road` 组留痕（草地 / 沙地不留）；雨天只有轮后水雾，没有前挡雨滴 / 车身水珠；海鸥群由 `TRACKS[<id>]["birds"]` 按图声明（没配就没有），只是沿 `route.json` 中心线在路侧上空绕圈盘旋（不落水面、不避让车）；撞墙火花 / 尘土在白天强光下对比偏弱（叠加混合），夜里更明显。
  - **模型地图写实化已完成**（贴图 PBR / 运行时噪声 / 植被 · 水面 · 珊瑚 · 鱼群 · 横幅 shader / 建筑与沙滩道具几何细节 / 每档天气下雨，明细见 [`assets/maps/README.md`](../assets/maps/README.md) 与 [`docs/blender-godot.md`](blender-godot.md)）。还剩：① 叶片轮廓是程序化剪影，没有贴图级细节 / alpha 贴图；② 门架横幅底色 / 起步灯仍是纯色平涂（横幅另挂 `banner.gdshader` 布面风吹 + 褶皱 / 布纹 / 透光 + 距离淡出；起步灯由 `StartLights` 运行时 override 发光）；③ 计时塔两块 `Pit_TimingScreen_01..02` 还是空玻璃，没接圈数 / 最佳圈读数。
- **冲出路面会掉出世界**：`COL_Road` / `COL_Shoulder` / `COL_Barrier` / `COL_Terrain` 都是碰撞体，但掉到地形之外不自动复位（只提示按 `R`）。

## 工程待办

- **`auto_test` 不在 CI 跑**：要窗口（合成鼠标事件过不了无头命中测试），只在本地 `make test-auto`；CI 只跑无头门禁。
- **资产重建没有一致性校验**：`make maps` / `make vehicles` 重建后要自己跑对应门禁（`make test-map` / `make test-suspension` + `make gaps`）。
- **地图 4 张**：`atoll`（4.6 km 环岛）、`alpine`（4.4 km 山地）、`cliff`（4.83 km 海岸悬崖，开放路线）、`tokyo`（4.73 km 城市夜景），见 [`assets/maps/README.md`](../assets/maps/README.md)。
