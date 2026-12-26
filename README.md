# reNFS — 经典竞速游戏

在 **Godot 4.8** 里搭的可驾驶原型：选地图、选天气、选车、选车身配色，开车。地图是**模型地图**（Blender 建整张地图导出成 `assets/maps/<id>/<id>.glb` + `<id>.route.json`：路面、地形、布景、碰撞都在模型里）；车辆是 `source/vehicles/` 里建模的五辆程序化 PBR 车型（`.blend` + 建模脚本 + GLB 都在本仓库）。

车辆物理用开源库 **Godot Easy Vehicle Physics（GEVP，MIT）**；起跑线位置与朝向写在 `route.json` 里。

![主菜单](docs/screenshots/menu.png)

![游戏内画面](docs/screenshots/gameplay.png)

![车内视角](docs/screenshots/cockpit.png)

截图由 `tools/capture_docs.gd` 重新生成（`make screenshots`，需开窗口）。

## 当前状态

| | |
| --- | --- |
| **能玩** | 4 张模型地图（`atoll` 环岛 / `alpine` 山路 / `cliff` 海岸悬崖 / `tokyo` 城市夜景）× 5 辆车自由驾驶；选图页选地图 + 天气（白天 / 清晨 / 日落 / 阴天 / 夜晚，每档带降雨概率，雨天湿路面 + 全屏雨丝）；选车配色；起步 5 盏灯倒计时；拍照模式；车灯（前照灯 / 日行灯 / 刹车 / 倒车 / 转向 / 双闪）；暂停菜单（继续 / 重开本局 / 设置 / 回主菜单）；设置页（视角、画面、音频、键位改键、界面语言、全屏与分辨率） |
| **没做** | Career / Multiplayer（置灰）；比赛流程（圈数固定 ∞，无计时 / 名次 / 对手）；部分设置项置灰占位 |

## 快速开始

环境：Godot **4.8**（Jolt Physics、Forward+、120 Hz 物理步进）。全新检出先导入一次：`godot --headless --path . --import`。

```bash
godot --path .        # 运行（主场景 scenes/main.tscn），或编辑器打开后 F5
make help             # 所有快捷目标（Makefile 是统一入口）
make test             # 全部门禁（无截图快速模式）
make maps MAP=tokyo   # Blender 侧重新构建某张地图（source/maps/<id>/ → assets/maps/<id>/）
make vehicles         # 由 source/vehicles 的 .blend 重新导出五辆车 GLB
make screenshots      # 重新生成 README 截图
make export           # 导出 Windows 版到 build/
```

Godot 不在 PATH 时：`make GODOT="/path/to/godot" <目标>`。地图相关目标都吃 `MAP=<id>`（`atoll|alpine|cliff|tokyo`，默认 `atoll`）；Blender 侧命令见 `make help`。

## 操作

| 按键 | 作用 |
| --- | --- |
| `W` / `↑` | 油门（倒挡时为刹车） |
| `S` / `↓` | 刹车；停稳后继续按住自动挂倒挡倒车（倒挡时为油门） |
| `A` / `←`、`D` / `→` | 左转 / 右转 |
| `空格` | 手刹（同时分离离合） |
| `L` | 前照灯开 / 关 |
| `Q` / `E` | 左 / 右转向灯（1.5 Hz 闪烁） |
| `H` | 双闪 |
| `V` | 切换视角：近身追尾 / 远景追尾 / 引擎盖 / 车内 |
| 鼠标左右移动 | 转视角（驾驶时锁定鼠标；停手后按设置自动回中） |
| `R` | 重置回出发点 |
| `F` | 开关车门（仅 F40 有可开合车门，两扇门一起开 / 关；其余四车按键无反应） |
| `P` | 拍照模式（相机脱离车，自由飞行） |
| `U` | 隐藏 / 显示 HUD |
| `Esc` | 暂停 / 继续 |

除 `Esc`、`P`、`U` 外都能在 **Options → Keys** 改键（每个动作 2 个键位槽，存 `user://settings.cfg` 的 `bindings` 段）。

**拍照模式**（`P`）：相机脱离车在世界里自由飞。鼠标能上下转（俯仰 ±85°），油门 / 刹车键前后、左右转键横移、手刹键上升、`Ctrl` 下降、`Shift` 加速。移动键复用驾驶动作；模式内驾驶输入被屏蔽、车自动刹停；`U` 的隐藏状态整局保持。

## 界面

### 流程

主菜单（Quick Race / Career / Multiplayer / Options / Quit，Career 与 Multiplayer 置灰）→ **选赛道页**（左列地图名；右上 2×2 四宫格 = 3 张实机景色照 + 1 张路线图；右下地图名 + 长度 / 圈数（∞）/ 最佳单圈（原型占位 `--:--:--`）+ 当前车辆；右列天气图标卡 2 列 × 3 行，卡面是图标 + 天气名 + 降雨概率角标，默认选中该地图的默认档，选择不落盘）→ `NEXT` → **选车页**（左列车辆文字选项、右侧 3D 车模实时预览 + 点色板当场换漆、属性条；换车走后台加载，展台上转圈加载动画）→ `START` → **载入画面**（随机一张地图实机景色照做底 + 深浅遮罩保证文字清楚，右侧路线图卡片）→ 开赛。

暂停菜单：Resume Game / Restart Race / Options / Quit to Main Menu。Restart Race 同赛道同车同天气重开。

### 设置页（Options）

左边 6 个分类（Gameplay / Audio / Video / Controls / Keys / Language），右边「◀ 名称 值 ▶」选项行，底部 `BACK` / `APPLY`。未实现的项置灰占位。

| 分类 | 可用 | 置灰 |
| --- | --- | --- |
| Gameplay | — | 难度 / 驾驶风格 / 变速箱 / 小地图 / 路线线 / 损伤 |
| Audio | 主音量 / 音乐音量 / 音效音量 / 界面音效 / 引擎声 / 轮胎与碰撞 + 底部「恢复默认」 | — |
| Video | Glow、SSR、SSAO、体积雾、柔光阴影、抗锯齿、Camera View、全屏、分辨率（窗口化可选；全屏跟显示器走，分辨率置灰） | — |
| Controls | Mouse Look / Sensitivity / Auto Recenter | 转向设置 |
| Keys | 12 个动作（11 个驾驶动作 + 车门），每个 2 个键位槽 + RESET TO DEFAULTS | 暂停 / 拍照 / 隐藏 HUD 不开放 |
| Language | 界面语言（English / 简体中文 / 日本語） | — |

Video 默认值：**辉光关**（白天护栏金属反光会过曝发白，夜里要车灯光晕再手动开）、SSR / SSAO / 体积雾 / 柔光阴影开、抗锯齿 4×；全屏关、分辨率 1280×720（16:9 档位：1280×720 / 1600×900 / 1920×1080 / 2560×1440 / 3840×2160，只列不超过本机屏幕尺寸的档位，如 4K 屏才有 3840×2160）。

改动即时生效并写入 `user://settings.cfg`。Keys 页：点格子收键（再按同键清空），`Esc` 取消，同一动作同键自动挪位；键盘也可用 ← → / Enter 操作。主菜单与暂停菜单的 Options 是同一页面实例。

### 音频

- BGM：菜单曲循环；开赛后 3 首竞速曲随机轮播（不连续重复），回菜单切回，两路播放器交叉淡入淡出。
- UI 音效：`AudioManager` 通过 `node_added` 自动挂到 `MenuItem` / `Button`。
- 车辆音效：引擎声（音高跟转速、音量跟油门）、换挡、胎噪（滑移量）、碰撞（冲量）。
- 实现：`scripts/core/audio_manager.gd`（静态类，`_AudioRoot` 懒创建，`PROCESS_MODE_ALWAYS`；Music / SFX 总线，SFX 下分 Engine、Vehicle）。门禁 `make test-audio`。

### 多语言

界面支持 English / 简体中文 / 日本語，文案在 `res://locales/<lang>.json`（三张表 key 对齐）。

- 首次启动按 `OS.get_locale()` 自动选（`zh*` → 简体中文、`ja*` → 日文、其余英文）；之后以 Options → Language 的玩家选择为准。
- 缺 key：当前语言 → 英文 → key 本身。不翻译的拉丁专名（LOGO / 版本号 / 地图名 / 车型名）固定用拉丁展示字。
- 实现：`scripts/core/i18n.gd`（静态类，无头脚本也能用）；切换语言各页面 `retranslate()` 整页重建（字库随语言换）。字体在 `assets/fonts/`（SIL OFL 1.1）：Anton + Noto Sans SC / JP。

## 已实现内容

### 赛道

模型地图 4 张（目录约定、材质契约与各图细节见 [`assets/maps/README.md`](assets/maps/README.md)）：

| 地图 | 长度 / 检查点 | 路线 | 内容 |
| --- | --- | --- | --- |
| `atoll` | 4.6 km · 12 | 闭环 · 顺时针 | 环岛 + 跨海木栈桥、6 栋水上屋、泻湖 / 珊瑚 / 鱼群、维修区 + 发车格 |
| `alpine` | 4.4 km · 12 | 闭环 · 顺时针 | 山路（路面高程 37.6–109.8 m，坡度 -9.1%–+9.9%）、两段岩石隧道（145 m / 160 m）、针叶林 + 雪顶 |
| `cliff` | 4.83 km · 12 | **开放路线**（起点终点分开） | 海岸悬崖盘山路（z 43.5–146.6 m，7 个 15 m 级发卡弯）、海侧石护墙 + 山侧钢护栏、灯塔 / 石屋 / 观景台 |
| `tokyo` | 4.73 km · 12 | 闭环 · 顺时针 | 街网 + z = 11 m 高架快速路、258 栋楼 + 外圈 74 栋 + 156 栋远景天际线、夜景（默认 `night` 档） |

- 天气：`atoll` / `alpine` / `cliff` 5 档（`day` 默认），`tokyo` 默认 `night`、可选 `night / sunset / dawn / overcast / day`。每档有独立的降雨概率与雨强（雨天叠全屏雨丝、湿路面 / 路缘、水面涟漪）；夜景档另带冷蓝环境光补光 + 前照灯倍率。参数在 `scripts/game/car_specs.gd` 的 `WEATHERS` / `TRACKS`。
- 物体与生成代码清单：`source/maps/<id>/OBJECTS.md`（数据版 `objects.json`，`make map-inventory` 生成）。

### 地图公共库（Blender 侧）

`source/maps/lib/` 是新地图直接复用的公共库，**16 个模块都有名字**（模块详表、地图私有 `layout` 协议、材质 / 节点 / 顶点色最低契约见 [`source/maps/lib/README.md`](source/maps/lib/README.md)；两端关联约定见 [`docs/blender-godot.md`](docs/blender-godot.md)）：

| 模块 | 管什么 |
| --- | --- |
| `blender_kit.py` | Blender 基础：`reset_scene`、8 个顶层集合、`mesh_data` / `MB` / `NB`、`instance`、`simple_material`、张量网格 `grid_faces_mesh` / `grid_collision_sheet` |
| `math_kit.py` | numpy 数学：`smoothstep` / `perlin2` / `fbm2` / `se_dist` / `min_dist` / `thin_axis` / `face_mean` / `Spacing` 撒点 |
| `palette.py` | **地图材质的唯一来源**（名字 / 颜色 / 粗糙度 / 金属度 + `NAME_PREFIXES` 前缀白名单） |
| `track_kit.py` | 路面 / 路缘 / 护栏 / 轮胎墙 / 桥面 / 维修区 / 起跑线 + 发车格 + 格号 / 门架与标牌 / 碰撞 / 中心线（`build_track()`） |
| `route_export.py` | `route.json` / 中心线 JSON 写出（Godot 轴换算）与 `export_glb` |
| `water_kit.py` | 海面 `Water_Surface` 网格（分泻湖 / 大海材质 + 加密带 + `Wave` 顶点色） |
| `reef_kit.py` | 礁石 / 珊瑚 / 鱼群（带 `Swim` 顶点色 + UV）/ 贝壳网格生成器 |
| `beach_kit.py` | 海边道具：船 / 皮划艇 / 冲浪板 / 遮阳伞 / 毛巾 / 浮标 / 救生圈 / 木箱 |
| `flora_kit.py` | 植被：椰树 / 阔叶树 / 针叶树 / 芭蕉 / 露兜 / 灌木 / 草丛（带 `Wind` 顶点色 + 叶卡 UV） |
| `villa_kit.py` | 水上茅草屋 `villa_mesh` + 木栈桥 `jetty` |
| `city_kit.py` | 城市楼房套件：19 套建筑原型、窗格 UV + 顶点色编码、街块垫板 / 街网标线 / 远景天际线 |
| `street_kit.py` | 城市街具 10 套：路灯 / 信号灯 / 售货机 / 电线杆 / 停放车 / 公交站 / 长椅 / 垃圾桶 / 配电箱 / 路牌 |
| `expressway_kit.py` | 高架快速路：桥面 / 防撞墙 / 桥墩 / 桥面标线 / 门架基柱（`build_expressway()`） |
| `scene_kit.py` | 预览用世界 / 灯光 / Cycles 渲染设置（不进游戏） |
| `verify_kit.py` | 验收框架 `CheckRunner` + 共用检查（构建契约 / 碰撞网格 / 窗户数据 / 起跑灯） |
| `inventory_kit.py` | 物体清单 `objects.json`（`make map-inventory`） |

### 车辆

性能参数按实车资料调校，详见[资源文档](docs/assets.md#车辆数据来源)：

| 车辆 | 模型目录 | 驱动 | 0-100 / 极速（`make bench`） |
| --- | --- | --- | --- |
| 911 GT1 | `assets/vehicles/911_gt1` | 四驱 | 3.31 s / 328.2 km/h |
| 996 Turbo | `assets/vehicles/996_turbo` | 四驱 | 3.94 s / 303.8 km/h |
| F40 | `assets/vehicles/f40` | 后驱 | 3.68 s / 322.3 km/h |
| Model Y | `assets/vehicles/tesla_model_y` | 四驱 · 纯电单速 | 5.07 s / 217.0 km/h |
| 桑塔纳 2003 | `assets/vehicles/santana_2003` | 前驱 | 12.60 s / 168.9 km/h |

### 驾驶

- 四轮射线悬挂 + 简化 Pacejka 轮胎（峰值-回落、载荷敏感、摩擦圆）+ 自动变速箱（含自动倒挡）+ 手刹；车身碰撞盒 + 地图三角网碰撞。
- 起步倒计时：起点门架的 5 盏灯（`Sign_StartLight_01..05`）每 0.8 s 亮一盏红灯，全亮后灭灯闪绿 GO；结束前驾驶输入被锁（手刹 + 离合锁车，转向保留），HUD 居中大字同步显示 5..1 / GO。
- 跟随相机：追尾机位独立于车身；鼠标横向绕车转，纵向位移丢弃，停手自动回中。车内视角：真内饰、方向盘随前轮转、指针按车速 / 转速摆；眼点按车模算，五车各坐各的。
- 驾驶员：四车各一份坐姿烘死的角色模型（`assets/characters/driver_casual/driver_<资产>.glb`，`CarDriver`；F40 驾驶员兼容暂缓、后期重做，游戏内暂不挂角色）；车内视角藏头盔、手随方向盘（`CarDriverHands` 两骨 IK）。
- 车门：F40 的两扇门（`Door_L/R`）挂在门前缘铰链空物体 `Door_L/R_Hinge` 下，按 `F`（可改键）由 `CarDoors`（`scripts/game/car_doors.gd`）绕竖直轴平滑开合（62°、190°/s，左门 −角 / 右门 +角），toast 提示开 / 关；门缝曲线与门把手随门一起动。其余四车没有铰链节点，按键无反应。
- 掉出世界不自动复位，只提示按 `R`。
- 拍照模式见上面「操作」。物理细节见[车辆物理与配色](docs/vehicle-physics.md)。

### 车灯

五辆车 GLB 的灯组节点已接入 `scripts/game/car_lights.gd`（受控材质复制单独副本控制 emission）：

| 通道 | 行为 |
| --- | --- |
| 前照灯 | `L` 切换；灯芯 / 灯罩发光 + 两盏 `SpotLight3D` 照路面（能量 = 基准 4.0 × 天气档 `headlight` 倍率：白天 1.0 / `sunset`·`dawn` 2.2 / `overcast` 2.0 / `night` 6.0） |
| 日行灯 | 大灯关时亮（仅 Model Y 有独立 DRL 零件） |
| 刹车 / 示宽 | 踩刹车亮；开大灯时尾灯示宽常亮 |
| 倒车灯 | 倒挡自动亮（GT1 无此零件） |
| 转向 / 双闪 | `Q` / `E` / `H`；左右按节点几何位置判，不按 `*_L` 名字 |

优先级：刹车 > 转向 > 倒车 > 前照灯 > 日行灯 > 示宽；缺独立零件的车用现有灯组覆盖颜色补位。目视复核 `tools/preview_lights.gd`。

### 车身配色

色板第一项固定为**原厂配色**（GLB 自带车漆色：GT1 黄、996 蓝、F40 红、Model Y 银、桑塔纳黑），后面 12 个可换配色。改 `Paint_` 前缀材质的 `albedo_color`，其他材质不动。车色不落盘，每次进选车页从原厂配色开始；细节见 [车辆物理与配色](docs/vehicle-physics.md#车身配色)。

### HUD

左下**圆形小地图**（车头朝上，显示车周围真实路网，标出下一个检查点与终点）+ 右下**圆形仪表盘**（车速 / 档位，40 格刻度，红区变色）+ 操作提示 toast。暂停时 HUD 收起。

## 下载与发版

- push 到 GitHub 时 `.github/workflows/gates.yml` 在 `ubuntu-latest` 跑无头门禁（`auto_test` 要窗口，只在本地跑）。
- 发布 Release 后 `.github/workflows/release.yml` 自动导入资源 → 导出 Windows 版 → 打包挂到 Release（也可手动触发）。发版不跑门禁。
- 本地出包 `make export` → `build/`；导出预设 `export_presets.cfg` 入库，CI 共用。

## 文档

| 文档 | 内容 |
| --- | --- |
| [地图公共库（Blender 侧）](source/maps/lib/README.md) | 16 个可复用模块的职责、新地图 `layout` 协议、材质 / 节点 / 顶点色最低契约、开放路线分支 |
| [模型地图目录约定](assets/maps/README.md) | 目录结构、`COL_*` 碰撞命名、轴向、做新地图的步骤、四张图的实现说明 |
| [Blender 建模 ↔ Godot 关联约定](docs/blender-godot.md) | 材质名、顶点色数据通道、UV 单位、节点名、`route.json` 的两端契约；做新地图 / 新物体时照它扩展 |
| [车辆资产与加载](assets/vehicles/README.md) | 车模 GLB 清单、重新导出、加载约定 |
| [贴图与天空](assets/textures/README.md) | PBR 贴图集、HDRI、天气图标来源 |
| [资源与资产流水线](docs/assets.md) | 资源来源、导出命令、车辆数据来源、轮拱余量、小地图 |
| [车辆物理与车身配色](docs/vehicle-physics.md) | GEVP 接入与上游修正、Pacejka 胎与转向、悬挂、配色实现 |
| [测试与验证](docs/testing.md) | 门禁与目视工具清单、注意事项 |
| [已解决的问题](docs/solved.md) | 踩坑记录（现象 → 根因 → 做法 → 防复发） |
| [遗留问题](docs/known-issues.md) | 已知限制与工程待办 |
| [source/vehicles/README.md](source/vehicles/README.md) | 五车建模统一规范与审计对照（Blender 侧） |
| [source/characters/driver/README.md](source/characters/driver/README.md) | 驾驶员角色资产：规格 / 四车坐姿与验收（F40 暂缓）/ 三视图（Blender 侧） |

## 许可与致谢

- 车辆物理：[Godot Easy Vehicle Physics](https://github.com/DAShoe1/Godot-Easy-Vehicle-Physics)，MIT，许可见 `addons/gevp/LICENSE`。
- 字体（SIL OFL 1.1，许可全文在 `assets/fonts/`）：[Anton](https://fonts.google.com/specimen/Anton)、[Noto Sans SC](https://fonts.google.com/noto/specimen/Noto+Sans+SC) / [Noto Sans JP](https://fonts.google.com/noto/specimen/Noto+Sans+JP)。
- 地图 PBR 贴图与天空 HDRI：[Poly Haven](https://polyhaven.com) 的 CC0 资产（1k 贴图 + 4k 全景 HDRI），见 [`assets/textures/README.md`](assets/textures/README.md)；天气图标：[Meteocons](https://meteocons.com)（MIT），见 [`assets/icons/weather/README.md`](assets/icons/weather/README.md)。
- 模型地图布景是 Blender 侧自建几何（glb 里只有纯色材质，贴图在 Godot 侧按材质名补，见 `scripts/game/map_materials.gd`）；车辆模型由 `source/vehicles/` 的 Blender 脚本程序化建模导出（无品牌标识）。
