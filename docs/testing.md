# 测试与验证

门禁只留给**会静默出错、玩家自己看不出来**的核心逻辑；纯 UI 样式改动不写门禁。

## 门禁（`make test` 跑全套，无截图快速模式）

| 命令 | 脚本（`tools/`） | 查什么 | 窗口 |
| --- | --- | --- | --- |
| `make test-camera` | `test_camera.gd` | 视角表自洽、追尾机位独立于车身、第一人称藏车身、车内视角转向 / 眼点 / 五车同侧、拍照模式（进出不跳、脱离车、屏蔽驾驶输入、俯仰限 85°、HUD 开关、车自动刹停） | 无头 |
| `make test-suspension` | `test_suspension.gd` | 落地与急刹：胎顶上抬 ≤ 轮拱余量、底盘不入地、车壳最低点在地面之上、轮胎贴地 | 无头 |
| `make test-paint` | `test_paint.gd` | 每车 4 轮 + `Paint_` 材质、卡钳不在轮组、原厂 / 方案配色与还原、选色语义、不写 `settings.cfg` | 无头 |
| `make test-carmodel` | `test_carmodel.gd` | 车模按材质合并（`CarModel._merge_scene` / `_merge_wheel`）：上屏节点数确实降到 ≤ 60、包围盒 / 车漆材料数 / `Body_Shell` 不变、灯光各通道与左右转向灯都在、SpotLight 仍 2 盏、方向盘能转 / 指针数量 / 眼点与不合并时一致、材质细节（金属漆 flake 贴图、纯色漆不带、碳纤织纹、灯罩 specular 1.0、三平面为物体空间）、P2 车窗换 `car_glass.gdshader`（风挡 / 侧窗 2 个、灯罩仍是 StandardMaterial3D）、车牌（GLB 零件树里 `Plate_Front` + `Plate_Rear` 都在且材质名 `Plate_Base`、带 UV；`CarPlate.number_for(cid)` 与 `CarSpecs.CARS[cid].plate` 一致；合并后只有 1 份车牌材质且就是 `CarPlate.material_for(cid)`、带号码贴图）、驾驶员（`CarSpecs.CARS[cid].driver` 非空的车：路径存在、`CarDriver.build` 挂到 `BodyModel` 后变换为单位、骨架 19 根骨、`Driver_Body` + `Driver_Helmet` 蒙皮完整、头盔能单独藏、合并后眼点不变；`driver == ""` 的车跳过 §7 / §8 并打印 `driver skipped (deferred)`，目前是暂缓驾驶员兼容的 F40）、车门（`Door_*_Hinge` 子树合并后保持独立、`CarDoors` 开满 fraction 1 且门板 AABB 位移 ≥ 0.05 m、关回 fraction 0 且 AABB 回原位；没有铰链的车跳过） | 无头 |
| `make test-minimap` | `test_minimap.gd` | 小地图投影（车头朝上、左右不反、四朝向的北向、面板量程与前瞻）、每张地图有路网且出生点在路网上、闭环链首尾相接（开放路线 `cliff` 不补链尾、走终点门）、里程 / 下一个检查点（按里程顺移、跑过最后一个回到第一个）/ 终点门 | 无头 |
| `make test-dial` | `test_dial.gd` | 速度表盘指针角度随速度线性、刻度与量程对齐 | 无头 |
| `make test-audio` | `test_audio.gd` | 总线结构、BGM 随机轮播、音量、UI 与车辆音效 | 无头 |
| `make test-map` | `test_model_map.gd` | 模型地图：glb 可加载、`route.json` 自洽、`COL_*` 碰撞体与分组、射线落在路面、通用标记门（起终点 `StartFinish` + 每个 `route.json` 检查点各一道门）都在路面上、小地图链条有数据且清空拷贝后缓存不丢、材质写实化（没有材质用顶点色当 albedo、贴图表里的材质都有 albedo/法线/粗糙度贴图、地形混合 shader 挂上贴图、两张水面材质都跑 water shader 且噪声贴图挂了、`FOLIAGE` 表里的植被材质都跑 foliage shader 且噪声 / 摆幅 / 树干树皮贴图挂了、`NOISE` 表的材质都有粗糙度 + 法线噪声且开了世界三平面、`SWIM` 表的 3 个鱼材质挂 `reef_swim.gdshader` 且 `Fish_School_*` 带 `COLOR` + UV、`CORAL` 表的珊瑚 / 珠光贝壳材质挂 `coral.gdshader`（带花纹 / 虹彩参数）、配了 `sky_hdri` 的图天空挂 `PanoramaSkyMaterial`（`radiance_size=256`）或带 `panorama` 参数的 `sky_drift.gdshader` `ShaderMaterial`、起跑线 `Track_StartLine` 贴地落在起点采样上 + 12 个 `Track_SlotNum_*` 格号存在 + `MapAsset.start_line_crossed` 前进 +1 / 反向 -1 / 线外 20 m 为 0、天气预设表键名 / 默认档 / 水面合并校验、天气图标可加载、空 / 未知天气回退默认且不落盘、每档天气真的落到 `WorldEnvironment` + `Sun`（天空类型 / 太阳 / 曝光 / 环境光 / 雾；体积雾开关跟设置走、开着时密度 / 底色 / 各向异性 = 该档天气的 `vfog_*`）、海鸥群 `TRACKS[<id>]["birds"]` 配置合法（键名 / 数组长度 / sample 递增）且真建出 groups × 9 只（没配就不建节点）、雨景：每档天气都有 `rain_chance` / `rain`（0..1，概率>0 ⇒ 雨强>0）、`roll_rain` 边界（roll=0 必中且雨强=rain、roll≥概率必不下）、默认天气固定骰子干爽（无 `RainOverlay` + 路面无清漆水膜）、阴天固定骰子没掷中也不建 `RainOverlay`、每档 roll=0 探针 `RainOverlay.intensity` = 该档雨强、雨档 session（雨强最大档、roll=0）路面 roughness / albedo / clearcoat 真被湿化且水面 `rain_ripple` = 本局雨强、窗户材质是 `building_window.gdshader` 且 `glow` = 天气 `window_glow`、混凝土外墙走 `city_wall.gdshader`（三张贴图 / `night_dim` / `glow` 一致）、夜色档 `glow_threshold` / `ssao_radius` / `ssao_intensity` 真落到 `Environment` 且辉光开关只听设置（`glow_enabled == RenderSettings.glow_enabled()`）） | 无头 |
| `make test-tracks` | `verify_tracks.gd` | 每个模型地图逐张：加载 → 四轮着地 → 怠速不漂 → 油门起步 | 无头（`--fixed-fps 60`） |
| `make test-auto` | `auto_test.gd` | 真实主场景端到端：Options（选项 / Keys 改键落盘 / Language 切换）→ 选赛道页 → 选车页（配色）→ 开赛 → 画质项跟随设置 → 驾驶 / 转向 / 刹车 / 暂停 / 设置 / 重置 / 重开 / 掉出世界 / 倒挡 → 返回主菜单 → 逐车体检；输出截图到 `tools/shots/` | **必须窗口** |

`make test-auto NO_SHOTS=1` 跳过截图并关渲染循环（45s → 11s）。其余调参工具：`make bench`（动力基准，`RENFS_PERF_CARS` / `RENFS_PERF_SECONDS`）、`make probe`（操控探针，`RENFS_PROBE_CARS` / `RENFS_PROBE_EXTRA`）、`make smoke`（实时 FPS）。单独跑脚本：`godot --headless --fixed-fps 60 --path . -s res://tools/<脚本>.gd`。

CI（`.github/workflows/gates.yml`，每次 push）跑无头门禁；`auto_test` 要窗口，只在本地跑。发版 `.github/workflows/release.yml`（Release 发布 / 手动触发）只导入资源、导出 Windows 版、打包挂到 Release，不跑门禁。

## 目视复核工具（需开窗口）

| 脚本（`tools/`） | 看什么 |
| --- | --- |
| `preview_squash.gd` | 轮胎压扁、胎顶是否插进翼子板 |
| `preview_paint.gd` | 每个配色方案的实际观感 |
| `preview_built.gd` | GLB 车模静态预览（`rise_mm` 可模拟悬挂压到底） |
| `preview_cockpit.gd` | 五车座舱：静止 / 打左舵 / 打右舵 |
| `preview_lights.gd` | 夜色下车灯：前照灯 / 日行灯 / 刹车 + 双闪 / 光束（`-- <car\|all> <view\|all>`） |
| `preview_photo.gd` | 拍照模式提示条、绕车、俯拍、藏 HUD、退出 |
| `capture_map_art.gd` | 选图页的 3 张实机景色照 → `assets/maps/<id>/<id>_shot_1..3.png`（`make map-shot`）；可带参数 `-- <map> [<weather> [<tag>]]` 指定天气档与文件名后缀（如 `tokyo day _day` → `tokyo_shot_day_1..3.png`） |
| `capture_docs.gd` | README 交付截图 → `docs/screenshots/`（`make screenshots`） |
| `render_art.gd` | 车辆缩略图 → `generated/ui/car_*.png`（`make art`） |
| `make_menu_bars.gd` | 主菜单条底图 |

含 `--fixed-fps 60` + `--resolution 1280x720` 即可，如 `godot --path . --resolution 1280x720 --fixed-fps 60 -s res://tools/preview_cockpit.gd`；`make` 目标见 `make help`。

## 注意事项

- **`auto_test.gd` 必须开窗口**：合成鼠标事件要走窗口的 GUI 命中测试，无头下点不到任何控件；其余门禁无头即可。
- **窗口不弹在人眼前**：窗口类脚本调 `WindowHelper.prepare_for_test()`（`tools/window_helper.gd`）把窗口挪到所有屏幕之外、关掉鼠标视角、不抢焦点。想看着跑：`RENFS_SHOW_WINDOW=1` 或 `make test-auto GUI_POS=0,0`。
- **截图等待不要死等 `RenderingServer.frame_post_draw`**：窗口被遮挡时可能永不触发（门禁会静默挂住）。用有界帧等待。
- **别在门禁运行时另开 Godot 窗口**（抢渲染资源）；长输出重定向到文件再看，不要管道接 `grep`（缓冲会吞输出）。
- **瞬移车用 `session.place_car(xf)`**：只改 transform 会注入竖直速度并让 GEVP 轮子历史留在旧位置（曾弹到 355 km/h）；`place_car()` 会连速度、输入、挡位、轮转和历史一起重置。
- **`I18n.force("en")`**：门禁启动时固定英文界面（只改内存），否则系统地区不是英文时按英文文案写的断言会红。
- **重导车模（`make vehicles`）后要重跑 `make gaps`**（重写 `generated/arch_gaps.json`，悬挂门禁的比对基准）**和 `make solids`**（重写 `generated/car_solid_materials.json`，背面剔除材质名单）；改地图后跑 `make maps` → `make import` → `make test-map`。
- **门禁不写玩家设置**：配色不落盘；语言测试会临时写 `settings.cfg` 并在结束时还原。
- **探针脚本里 `Input.action_press` 每帧要重按一次**：窗口被挪到屏幕外时窗口失焦会清掉按住状态（一次性 press 只生效一两秒，之后油门自己松开、车开始滑行 —— 看着像物理抽风）。开窗口的截图 / 探针脚本按住按键时循环里每帧 `Input.action_press(...)`。
