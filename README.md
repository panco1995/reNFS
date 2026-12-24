# reNFS — 经典竞速游戏

在 **Godot 4.8** 里搭的可驾驶原型：选赛道、选车、选车身配色，开车。赛道是**自研管线**生成的（一份 YAML 描述编译成路线、地形、桥隧与布景，素材以 CC0 的贴图与低模为主，植被里的棕榈和草是用户挑的 BlendKit 素材）；车辆是 `reNFS-assets` 里的五辆程序化 PBR 车型（保留完整零件树的 GLB）。

车辆物理接入开源库 **Godot Easy Vehicle Physics（GEVP，MIT）**，不是自写的简化运动学。
赛道起跑线的位置与行车方向写在赛道描述里，不是靠眼睛猜的。

![主菜单](docs/screenshots/menu.png)

![游戏内画面](docs/screenshots/gameplay.png)

![车内视角](docs/screenshots/cockpit.png)

截图由 `tools/capture_docs.gd` 重新生成（`make screenshots`，需开窗口），改完 UI 或车模后跑一次就跟上了。

---

## 当前状态

| | |
| --- | --- |
| **能玩** | 模型地图 `ATOLL CIRCUIT`（环礁赛道，4.6 km 环岛 × 跨海木栈桥）× 5 辆车自由驾驶（老的两条自研赛道已下线，管线保留）；**可视化地图编辑器**（主菜单 Map Editor：路线 / 地形剖面 / 群系 / 结构件 / 道具 / 特征 / 支线 / 建筑群，改完写回 YAML）；选赛道 → 选车 → 配色三段流程；拍照模式（`P` 键让相机脱离车，在整个世界自由飞行、上下俯仰）；车灯（前照灯 / 日行灯 / 刹车灯 / 倒车灯 / 转向灯 / 双闪）；暂停菜单（继续 / 重开本局 / 设置 / 回主菜单）；设置页可调视角、画质（画面辉光 / 屏幕空间反射 / 环境光遮蔽 / 柔和阴影 / 抗锯齿）、键位（每个动作 2 个键）、界面语言（英文 / 简体中文 / 日文，首次启动按系统地区自动选）与音频（主音量 / 音乐音量 / 音效音量 / 界面音效 / 引擎声 / 轮胎与碰撞） |
| **没做** | Career / Multiplayer（菜单里置灰）；**比赛流程**（圈数固定 ∞，没有计时、名次、对手）；设置页里尚未实现的选项（难度、驾驶风格、分辨率等，全部置灰） |

设置页的选项按设计稿摆全了，没实现的先占位置（置灰、点不动），等实现了再接上 —— 详见下面的[设置页](#设置页options)。

---

## 快速开始

环境要求：Godot **4.8**（工程已配置 Jolt Physics、Forward+、120 Hz 物理步进）。

```bash
# 方式一：命令行直接运行（主场景 scenes/main.tscn）
godot --path .

# 方式二：用 Godot 编辑器打开本目录，按 F5 运行

# 若 .godot 缓存不存在（全新检出），先导入一次再运行
godot --headless --path . --import
```

仓库根目录有 `Makefile` 作为统一入口（需要 `make`）：

```bash
make help          # 看所有目标
make run           # 启动游戏
make test          # 跑全部门禁
make tracks-yaml   # 由手写赛道描述编译赛道数据 generated/tracks/*.json
make vehicles      # 由 ../reNFS-assets 的 .blend 重新导出五辆车 GLB（需 Blender）
make screenshots   # 重新生成交付截图
make test-editor  # 地图编辑器门禁（场景 + 八个分类 + 保存回读）
make export        # 导出 Windows 版到 build/
```

Godot 不在 PATH 时用 `make GODOT="/path/to/godot" <目标>`。

---

## 操作

| 按键 | 作用 |
| --- | --- |
| `W` / `↑` | 油门（倒挡时为刹车） |
| `S` / `↓` | 刹车；停稳后继续按住自动挂倒挡并倒车（倒挡时为油门） |
| `A` / `←`、`D` / `→` | 左转 / 右转 |
| `空格` | 手刹（同时分离离合） |
| `L` | 前照灯开 / 关（开了才有前照灯 + 示宽尾灯，同时打开两盏 `SpotLight3D` 光源） |
| `Q` / `E` | 左 / 右转向灯（再按一次同侧关闭；1.5 Hz 闪烁） |
| `H` | 双闪（危险报警闪光灯） |
| `V` | 切换视角：近身追尾 / 远景追尾 / 引擎盖 / 车内视角 |
| 鼠标左右移动 | 转视角（驾驶时鼠标锁定在屏幕中心） |
| `R` | 重置回出发点（行驶中、暂停时都可用） |
| `P` | 拍照模式：相机脱离车，自由飞行（再按一次回到车视角） |
| `U` | 隐藏 / 显示整个 HUD（拍照要一张干净画面时用） |
| `Esc` | 暂停 / 继续 |

除 `Esc`、`P`、`U` 外都能在 **Options → Keys** 里改键（每个动作 2 个键）：`user://settings.cfg` 的 `bindings` 段存物理键码，启动时由 `KeyBindings.register_all()` 写进 InputMap。

`Esc` 打开暂停菜单：**Resume Game**（继续）/ **Restart Race**（重开本局）/ **Options**（设置）/ **Quit to Main Menu**（回主菜单）。

### 拍照模式

`P` 一按，相机就从车里飞出来，整个世界都能去 —— 位置和朝向都在世界坐标里算，跟车的变换彻底脱钩。进模式那一刻接住当前机位（不跳），退出时用视角表那套过渡滑回车上的视角。

| 操作 | 作用 |
| --- | --- |
| 鼠标 | 转视角（**能上下转** —— 驾驶视角刻意丢弃纵向位移，拍照模式不丢；俯仰限在 ±85°，不会万向节翻滚） |
| 油门 / 刹车键 | 沿视线前进 / 后退 |
| 左 / 右转键 | 左右横移 |
| 手刹键（空格） | 上升 |
| `Ctrl` | 下降 |
| `Shift` | 加速（6 → 24 m/s） |
| `U` | 隐藏 / 显示整个 HUD —— 小地图、速度表、提示条、toast 全没，一张干净画面 |

移动键直接复用驾驶动作，所以改过键、或者用手柄的玩家不用记第二套键位。拍照模式里那几个键不再驱动车（车自己刹停 —— 不刹的话车会一路滑出去上百米，等你摆好机位它早就开走了）；HUD 收掉小地图与速度表，换成一条操作提示条，键名跟着当前键位走。`U` 的隐藏状态是整局的：进出拍照模式都不改它，只有再按一次键才翻回来。

---

## 界面

四个菜单按 NFS 原版风格复刻，设计稿都在 `design/`（`main.png` / `map_select.png` / `car_select.png` / `option.png` / `pause.png`）。

### 主菜单

背景大图 + 文字 LOGO + 直角菜单条（Quick Race / Career / Multiplayer / **Map Editor** / Options / Quit）。Career 与 Multiplayer 还没做，置灰标 SOON。

**Map Editor** 进**可视化地图编辑器**（M8）：不想手写 YAML 时用它改赛道 —— 3D 视口里拖控制点、底下拖规则的时间轴、旁边填属性，改完写回 `source/tracks/<id>.yaml`。

![地图编辑器](docs/screenshots/editor.png)

视口里的路面和地形用的是游戏那套构建代码，看到的就是游戏里跑出来的那张图。详见[自研地图：编辑指南 §1.2](docs/track-generator.md#12-可视化地图编辑器m8)。

Quick Race 进**选赛道页**，选完点 `NEXT` 进**选车页**，选好点 `START` 开赛：

- **选赛道页** —— 左列赛道缩略图（2 条，滚动）、大预览、赛道名 + 长度（km）/ 圈数（∞）/ 最好单圈（占位 `--:--:--`）、右下角路线路径图（带红色起点标记）。
- **选车页** —— 左列车辆缩略图（选中项蓝框发光）、右侧 **3D 车模实时预览**（展台上往复摆动，点色板当场换漆）、品牌 + 车型名、右上角属性条（Top Speed / Acceleration / Handling / Braking）、底部配色色板。

### 暂停菜单

左上「PAUSED」标题牌 + 左侧四条直角菜单条（**Resume Game / Restart Race / Options / Quit to Main Menu**，右端阶梯状收窄）。整页压黑、HUD 收起，屏幕上只剩菜单。

**Restart Race** 重开本局：同赛道 + 同车，车回出发点。

### 设置页（Options）

左边六个分类（Gameplay / Audio / Video / Controls / **Keys** / **Language**，带自绘剪影图标），右边是当前分类的选项行（◀ 名称 值 ▶），左下 `BACK`（红，退回上一层）/ 右下 `APPLY`（绿，应用并返回）。

**没实现的项一律置灰**（点不动）—— 设计稿上有的项先摆出来，位置和节奏才是真的，等实现了再接上：

| 分类 | 项数 | 能用 | 置灰 |
| --- | --- | --- | --- |
| Gameplay | 6 | — | 难度 / 驾驶风格 / 变速箱 / 小地图 / 路线线 / 损伤 |
| Audio | 6 | 主音量 / 音乐音量 / 音效音量 / 界面音效 / 引擎声 / 轮胎与碰撞 | — |
| Video | 7 | Glow、SSR（屏幕空间反射）、SSAO（环境光遮蔽）、柔光阴影、抗锯齿、Camera View | 分辨率 |
| Controls | 4 | Mouse Look / Sensitivity / Auto Recenter | 转向设置 |
| Keys | 11 动作 × 2 键位 | 除 Esc（暂停）外的全部驾驶动作 | — |
| Language | 1 | 界面语言（English / 简体中文 / 日本語） | — |

合计 21 项 + 11 组键位，接上 12 项 + 11 组键位。改动即时生效并写入 `user://settings.cfg`。

**Keys 页**是后加的第五个分类（设计稿上只有前四个）—— 11 个动作 × 2 个键位格塞不进 Controls 那 4 行里，索性单开一页。每个动作一行（名字 + 两个键位格），末尾一条 `RESET TO DEFAULTS`；动作多时行距 / 行高按面板可用高度自动压紧（11 行 + RESET 一屏放下，不挤到下面的按钮）：

- 点一个格子进入收键，按下的键写进这一格；**再按同一个键 = 清空这一格**
- 收键期间按 `Esc` = 取消（绑定不动，也不关设置页）
- 同一个动作里同一个键只会出现一次（绑到另一格会从原来那格挪走）
- 键位存 `user://settings.cfg` 的 `bindings` 段（存物理键码），启动时 `KeyBindings.register_all()` 写进 InputMap
- 暂停键 `Esc` 故意不开放改键 —— 免得把自己锁在菜单里
- 键盘也能改：焦点落到行上用 ← → 选格子，Enter 开始收键

**Language 页**是第六个分类：一行「◀ 语言 日本語 ▶」，点一下循环切（English → 简体中文 → 日本語），**切换当场生效**（所有页面整页重挂文案与字库），并写进 `user://settings.cfg` 的 `[language] code`。

主菜单的 Options 和暂停菜单的 Options 进的是**同一个页面实例**，改完退回各自来的地方。

### 音频

| 类别 | 内容 |
| --- | --- |
| BGM | 菜单曲 `bgm_menu_synthwave.mp3` 循环播放；开赛后切到竞速曲（`bgm_race_dnb` / `bgm_race_electro` / `bgm_race_techno`），**开赛随机挑一首，播完自动随机换下一首**（不连着放同一首），回主菜单切回菜单曲；两路播放器交叉淡入淡出 |
| UI 音效 | 按钮悬停 / 点击 / 确认（绿键）/ 取消（红键）/ 设置切档 / 置灰项报错 / 菜单开关 / 暂停；`MenuItem` 和 `Button` 子类由 `AudioManager` 通过 `node_added` **自动挂上**，不用逐页接 |
| 车辆音效 | 引擎循环声（音高跟转速、音量跟油门）、自动换挡声、轮胎打滑循环声（按轮胎滑角 / 滑移率）、撞车声（按接触冲量定音量） |
| 设置 | `Options → Audio`：主音量 / 音乐音量 / 音效音量（0–100%，10% 一档；主音量默认 100%，音乐 / 音效默认 80%）、界面音效开关、引擎声开关、轮胎与碰撞开关（默认开），底部「恢复默认」一键回默认值；存 `user://settings.cfg` 的 `audio` 段，改动即时生效 |

实现：`scripts/core/audio_manager.gd`（静态类 `AudioManager`，懒创建挂在场景树根下的 `AudioRoot` 节点，`PROCESS_MODE_ALWAYS` —— 暂停菜单里 BGM 和 UI 音效照常响；音乐走 `Music` 总线、音效走 `SFX` 总线，音量由 `AudioSettings` 控制）。车辆音效播放器挂在 `RaceSession` 下，跟 session 一起暂停 / 释放。门禁：`make test-audio`。

### 多语言

界面支持**英文 / 简体中文 / 日文**，全部文案在 `res://locales/<lang>.json`（三张表 110 个 key，键完全对齐）。

| | |
| --- | --- |
| 第一次打开 | 按系统地区（`OS.get_locale()`）自动选：`zh*` → 简体中文、`ja*` → 日文、其余 → 英文 |
| 切换 | **Options → Language** 里点那一行循环切（English / 简体中文 / 日本語），改动立即生效并写进 `user://settings.cfg` 的 `[language] code`；以后启动以玩家选过的为准 |
| 缺 key | 当前语言没有 → 回退英文 → 再没有就把 key 本身显示出来（一眼看得出漏翻，不会空白） |
| 不翻译的 | LOGO / `HOT PURSUIT` / 版本号 / 赛道名 / 品牌与车型名 —— 拉丁专名，固定用拉丁展示字 |

实现：`scripts/core/i18n.gd`（静态类 `I18n`：`t(key, args)` / `lang()` / `set_lang()` / `detect()`；不用 autoload，无头门禁里的 `-s` 脚本也能解析）。切换语言时各页面走自己的 `retranslate()` **整页重建** —— 字库随语言选，连字体一起换；节点名保持英文 id（`QuickRace` / `Options` …），门禁按名字找节点不受语言影响。

字库在 `assets/fonts/`（都是 **SIL OFL 1.1**，许可全文随文件放在旁边）：**Anton** 拉丁展示字 + **Noto Sans SC / JP** 可变字体（同一文件按 `wght` 轴取字重；`ui_theme.gd` 里缺字兜底链 Anton → SC → JP，单向避免 fallback 成环）。三语言统一的展示字都是正体 —— 不做合成的斜切（skew），斜体字会让整行往右倒看着像歪了。

---

## 已实现的玩法

### 赛道

**模型地图**（现在是唯一的做图方式：Blender 建好整张地图 → `assets/maps/<id>/<id>.glb` + `<id>.route.json`，见 [`assets/maps/README.md`](assets/maps/README.md)）：

`ATOLL CIRCUIT`（环礁赛道，4.6 km 顺时针环岛：16 弯 · 起跑大直道 · 跨海木栈桥 · 穿越椰林的 S 弯 · 6 栋水上屋 · 7 个检查点）

老的自研赛道（`source/tracks/*.yaml` → 运行时程序化生成路面 / 地形，见[编辑指南](docs/track-generator.md)）已下线（选图页不再列出），`ALPINE PASS`（云岭盘山道）与 `TEST TRACK`（直线测试道）的数据和地图编辑器管线保留。

### 车辆

**车辆**（模型来自 `reNFS-assets`，性能参数按实车资料调校，详见[资源文档](docs/assets.md#车辆数据来源)）：

| 车辆 | 模型 | 驱动 | 0-100 / 极速（`make bench`） |
| --- | --- | --- | --- |
| 911 GT1 | `assets/vehicles/911_gt1`（程序化 PBR，290 节点） | 四驱 | 3.31 s / 328.2 km/h |
| 996 Turbo | `assets/vehicles/996_turbo`（程序化 PBR，298 节点） | 四驱 | 3.94 s / 303.8 km/h |
| F40 | `assets/vehicles/f40`（程序化 PBR，301 节点） | 后驱 | 3.68 s / 322.3 km/h |
| Model Y | `assets/vehicles/tesla_model_y`（程序化 PBR，224 节点） | 四驱 · 纯电单速 | 5.07 s / 217.0 km/h |
| 桑塔纳 2003 | `assets/vehicles/santana_2003`（程序化 PBR，263 节点） | 前驱 | 12.60 s / 168.9 km/h |

### 驾驶

- 四轮射线悬挂 + 简化 Pacejka 轮胎模型（峰值-回落曲线、载荷敏感性、摩擦圆）+ 自动变速箱（含自动倒挡）+ 手刹；车身碰撞盒 + 地图三角网碰撞。
- 跟随相机：追尾机位独立于车身，不继承侧倾/俯仰/悬挂抖动，机位到车的距离恒定；鼠标横向移动绕车转视角（引擎盖视角钉死不动，车内视角是原地扭头看侧后方），纵向位移一律丢弃，停手后按设置自动回中。
- **车内视角**：坐在驾驶位上开车 —— 方向盘跟着前轮转（3 倍转向比，绕斜着的转向柱轴转），仪表台、仪表指针、座椅、门板都是车模上的真内饰，指针按车速 / 转速摆（左下起顺时针扫 3/4 圈）。机位是从车模算出来的驾驶位眼点，五辆车各坐各的位置。
- 掉出世界不自动复位 —— 只弹一句提示，按 `R` 手动回到出发点。
- **拍照模式**（`P` 键）：相机脱离车，在整个世界自由飞行 —— 位置与朝向都在世界坐标里算，跟车的变换彻底脱钩（车瞬移相机也不动）。鼠标能上下转（俯仰限 ±85°），移动键复用驾驶动作键；拍照时那几个键不再驱动车（车会自己刹停，不会滑着开走），HUD 收掉小地图与速度表、换成操作提示条，按 `U` 可以把整个 HUD 藏掉拍一张干净画面。

### 车灯

五辆车 GLB 零件树里的灯组节点已接入灯光系统（`scripts/game/car_lights.gd`），按车显式映射、受控 surface 复制 `StandardMaterial3D` 单独控制 emission：

| 通道 | 行为 |
| --- | --- |
| 前照灯 | `L` 切换；灯芯 / 灯罩发光 + 左右各一盏 `SpotLight3D` 照明路面（不投阴影） |
| 日行灯 | 大灯关着时自动亮（只有 Model Y 有独立 DRL 零件；其余车的模型里没有 DRL 节点） |
| 刹车 / 示宽灯 | 踩刹车亮（随 `brake_input`，倒挡时跟真正踩刹车那一路）；开大灯时尾灯示宽常亮 |
| 倒车灯 | 挂倒挡（`current_gear == -1`）自动亮（GT1 模型没有倒车灯零件） |
| 转向 / 双闪 | `Q` / `E` 左右转向，`H` 双闪；1.5 Hz 闪烁，转向灯左右按节点几何位置判（资产 `*_L` 节点是镜像命名，不按名字分） |

状态优先级：刹车 > 转向（亮相位）> 倒车 > 前照灯 > 日行灯 > 示宽。模型缺独立零件的车用现有灯组覆盖颜色补位（Model Y 用 DRL 灯带 / 尾灯 Wrap 罩做转向，F40 用尾灯外罩做后转向）。目视复核：`tools/preview_lights.gd`。

### 车身配色

色板第一项固定是**原厂配色**（通用工厂图标色块，用 GLB 车模自带的 `Paint_` 车漆色：GT1 黄、996 蓝、F40 红、Model Y 银、桑塔纳 2003 黑），后面是 12 个可换配色（白 / 银 / 灰 / 黑 / 红 / 橙 / 黄 / 绿 / 蓝 / 紫 / 香槟金 / 摩卡棕）。选车时点色板当场换漆：车模里名字以 `Paint_` 开头的 PBR 车漆材质会被复制一份，换色只改它的 `albedo_color`（金属度 / 粗糙度 / 清漆保持不变），玻璃、灯组、轮毂、碳纤维不受影响（详见 [车辆物理与配色](docs/vehicle-physics.md#车身配色)）。

车色**不保存**：每次进选车页都从原厂配色重新开始，不接着上次选的来。

### HUD

**圆形小地图**（左下角，车头朝上，显示车周围的真实路网）+ **圆形仪表盘**（右下角，速度 / 档位，指针 + 40 格刻度，进红区变色），以及操作提示 toast。

驾驶画面上不摆按键说明，也不摆赛道名与用时读数。暂停时 HUD 整个收起 —— 小地图和速度表在暂停页上只会跟菜单抢注意力。

---

## 下载与发版

- 每次 push，`.github/workflows/gates.yml` 会在 `ubuntu-latest` 上跑全部 9 个无头门禁 + 赛道编译门禁（相机 / 悬挂 / 配色 / 小地图 / 表盘 / 音频 / 赛道模型 / 分块剔除 / 全赛道 / 赛道 YAML 编译；`auto_test` 要开窗口，只在本地跑）。
- 发布 Release 后，`.github/workflows/release.yml` 会在 `ubuntu-latest` 上自动：下载 Godot 与官方导出模板 → 导入资源 → 按 `export_presets.cfg` 导出 Windows 版 → 打成 zip → 挂到该 Release 的附件（`GITHUB_TOKEN` 即可，不需要额外密钥）。发版流程**不跑门禁**（门禁在 push 时已经跑过）。
- 也可以在 Actions 里手动触发该工作流（tag 留空则用当前分支名）。
- 本地出包：`make export`，产物在 `build/`。导出预设已入库，CI 与本地共用同一份。

---

## 文档

| 文档 | 内容 |
| --- | --- |
| [资源与资产流水线](docs/assets.md) | 素材来源清单（reNFS-assets 车模 / CC0 贴图与模型 / BlendKit 植被）、赛道描述 → 赛道数据的编译与自研素材的拉取、车辆 GLB 导出 |
| [自研地图：编辑指南与资产目录](docs/track-generator.md) | **怎么改地图**（可视化地图编辑器 / 改 YAML → 编译 → 预览 → 门禁）、**地图能放哪些资产**（21 套贴图 / 99 个模型 / 程序化生成的桥隧护栏）、YAML 字段参考 |
| [自研地图：开发日志 M0~M8](docs/track-history.md) | 自研赛道的开发过程：每个里程碑定了哪些规矩、踩过哪些坑、为什么是这样设计的 |
| [车辆物理与车身配色](docs/vehicle-physics.md) | GEVP 接入方式与对上游的修正、悬挂行程与穿模的解耦、Paint_ 车漆换色机制 |
| [测试与验证](docs/testing.md) | 门禁清单：每条查什么、怎么跑、哪些必须开窗口 |
| [已解决的问题](docs/solved.md) | 历史上踩过的坑：现象、根因、怎么修的 |
| [遗留问题](docs/known-issues.md) | 已知限制与还没做的部分 |

---

## 许可与致谢

- 车辆物理：[Godot Easy Vehicle Physics](https://github.com/DAShoe1/Godot-Easy-Vehicle-Physics)，MIT License，版权归 Baron Wittman 及 Dechode（Godot-Advanced-Vehicle）所有；许可全文见 `addons/gevp/LICENSE`。
- 字体（均 **SIL Open Font License 1.1**，许可全文随文件放在 `assets/fonts/`）：
  - [**Anton**](https://fonts.google.com/specimen/Anton) —— 拉丁展示字（英文界面、LOGO 旁的品牌字、版本号、赛道 / 车型名）
  - [**Noto Sans SC**](https://fonts.google.com/noto/specimen/Noto+Sans+SC) / [**Noto Sans JP**](https://fonts.google.com/noto/specimen/Noto+Sans+JP) —— 简体中文 / 日文正文与标题，可变字重（`wght` 轴）
- 赛道素材：`assets/scenery/` 以 **CC0** 为主（Poly Haven 贴图 + Kenney 模型）；植被里的 `tree_palm` / `grass_a` 是用户提供的 **BlendKit** 素材（许可证原文待补到 `assets/scenery/licenses/`）。逐文件的来源与许可见 `assets/scenery/MANIFEST.json`。
- 车辆模型：由上一级仓库 `../reNFS-assets` 程序化建模导出的 GLB（无品牌标识）。
