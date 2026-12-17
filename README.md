# reNFS — 经典竞速游戏

在 **Godot 4.8** 里用原版 NFS 导出素材搭的可驾驶原型：选赛道、选车、选车身配色，开车。

车辆物理接入开源库 **Godot Easy Vehicle Physics（GEVP，MIT）**，不是自写的简化运动学。
赛道起跑线的位置与行车方向来自原版 NFS5 关卡数据，不是靠眼睛猜的（少数赛道例外，见[资源文档](docs/assets.md#赛道起终点数据)）。

![主菜单](docs/screenshots/menu.png)

![游戏内画面](docs/screenshots/gameplay.png)

截图由 `tools/capture_docs.gd` 重新生成（`make screenshots`，需开窗口），改完 UI 或车模后跑一次就跟上了。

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
make assets        # 由 OBJ 重新生成 generated/*.bin
make screenshots   # 重新生成交付截图
make export        # 导出 Windows 版到 build/
```

Godot 不在 PATH 时用 `make GODOT="/path/to/godot" <目标>`。

## 操作

| 按键 | 作用 |
| --- | --- |
| `W` / `↑` | 油门（倒挡时为刹车） |
| `S` / `↓` | 刹车；停稳后继续按住自动挂倒挡并倒车（倒挡时为油门） |
| `A` / `←`、`D` / `→` | 左转 / 右转 |
| `空格` | 手刹（同时分离离合） |
| `V` | 切换视角：近身追尾 / 远景追尾 / 引擎盖 |
| 鼠标左右移动 | 转视角（驾驶时鼠标锁定在屏幕中心） |
| `R` | 重置回出发点（行驶中、暂停时都可用） |
| `Esc` | 暂停 / 继续 |

主菜单是 NFS 风格的选项菜单（Quick Race / Career / Multiplayer / Options / Quit，Career 与 Multiplayer 尚未实现、置灰）：Quick Race 进**选地图页**（左列赛道缩略图 + 大预览 + 路线路径图），选完点 `NEXT` 进**选车页**（左列车辆缩略图 + 3D 车模实时预览 + 四项属性条 + 配色色板），选好点 `START` 开赛。Options 里可调视角与画面设置。
暂停菜单按设计稿（`design/pause.png`）重做：左上「PAUSED」标题牌 + 左侧四条斜切菜单条（**Resume Game / Restart Race / Options / Quit to Main Menu**，右端阶梯状收窄）。整页压黑、HUD 收起，屏幕上只剩菜单。Restart Race 重开本局（同赛道 + 同车，车回出发点）。Options 进的是跟主菜单 Options 同一个设置页，视角与画面设置只在一处改，改动即时生效并写入 `user://settings.cfg`。

## 已实现的玩法

### 赛道与车辆

**赛道**（原版 NFS5 关卡数据给出的起跑线与行车方向）：

`AUTOBAHN` · `ALPS` · `CANYON` · `CASTLE` · `COASTAL` · `FARMLAND` · `FOOTHILLS` · `FOREST` · `INDUSTRIAL` · `MONACO I` ~ `MONACO V` · `SKIDPAD`

**车辆**（车型与性能参数取自原版数据，不是凭空编的）：

| 车辆 | 来源 | 驱动 |
| --- | --- | --- |
| 911 GT1 | NFS5 | 四驱 |
| 356 1.5 | NFS5 | 后驱 |
| 914/4 | NFS5 | 后驱 |
| 911 Carrera | NFS5 | 后驱 |
| M5 (E39) | NFS6（Hot Pursuit 2） | 后驱 |

### 功能

- **主菜单**：NFS 风格选项菜单（背景大图 + 文字 LOGO + 斜切菜单条），两个二级页面按设计稿重做：
  - **选地图页**：左列赛道缩略图（15 条，滚动）、大预览、赛道名 + 长度 / 圈数 / 最好单圈、右下角路线路径图（带红色起点标记）、`NEXT` 去选车。
  - **选车页**：左列车辆缩略图（选中项蓝框发光）、右侧 **3D 车模实时预览**（展台上往复摆动，点色板当场换漆）、品牌 + 车型名、右上角属性条（Top Speed / Acceleration / Handling / Braking）、底部配色色板、`START` 开赛。车色**不保存**：每次进选车页都从默认色（红）重新开始，不接着上次选的来。
  - **Options**：按设计稿做的整页设置 —— 左边四个分类（Gameplay / Audio / Video / Controls，带剪影图标），右边是当前分类的选项行（◀ 名称 值 ▶），底部是当前项说明 + 左下 `BACK`（红，退回上一层）/ 右下 `APPLY`（绿，应用并返回）两个按钮。**没实现的项一律置灰**：真正接上的只有 Video 的 Glow / Camera View 和 Controls 的 Mouse Look / Sensitivity / Auto Recenter，其余（难度、驾驶风格、变速箱、小地图、损伤、分辨率、音频等）先摆出位置。主菜单的 Options 和暂停菜单的「设置」进的是**同一个页面实例**，改完退回各自来的地方。
- **加载画面**：切换赛道 / 车辆时的加载层与进度条。
- **自由驾驶**：
  - 四轮射线悬挂 + 刷子轮胎模型 + 自动变速箱（含自动倒挡）+ 手刹；车身碰撞盒 + 地图三角网碰撞。
  - 跟随相机：追尾机位独立于车身，不继承侧倾/俯仰/悬挂抖动，机位到车的距离恒定；鼠标横向移动绕车转视角（引擎盖视角钉死不动），纵向位移一律丢弃，停手后按设置自动回中。
  - 掉出世界不自动复位 —— 只弹一句提示，按 `R` 手动回到出发点。
- **车身配色**：菜单里选车时挑色板，每辆车各存一份；两代车模的换色机制不同但对外统一（详见 [车辆物理与配色](docs/vehicle-physics.md#车身配色)）。
- **HUD**：**圆形小地图**（左下角，车头朝上，显示车周围的真实路网）+ **圆形仪表盘**（右下角，速度 / 档位，指针 + 40 格刻度，进红区变色），以及操作提示 toast。驾驶画面上不摆按键说明，也不摆赛道名与用时读数。暂停时 HUD 整个收起 —— 小地图和速度表在暂停页上只会跟菜单抢注意力。
- **暂停 / 重置**：`Esc` 暂停后可继续游戏、重开本局（Restart Race）、进设置页或返回主菜单并释放会话；行驶中 / 暂停时按 `R` 也能让车辆稳定静止回出发点。

## 下载与发版

- 发布 Release 后，`.github/workflows/release.yml` 会在 `windows-latest` 上自动：下载 Godot 与官方导出模板 → 导入资源 → 按 `export_presets.cfg` 导出 Windows 版 → 打成 zip → 挂到该 Release 的附件（`GITHUB_TOKEN` 即可，不需要额外密钥）。
- 也可以在 Actions 里手动触发该工作流（tag 留空则用当前分支名）。
- 本地出包：`make export`，产物在 `build/`。导出预设已入库，CI 与本地共用同一份。

## 文档

| 文档 | 内容 |
| --- | --- |
| [资源与资产流水线](docs/assets.md) | 素材来源清单（NFS5 / NFS6 / 原版游戏数据）、离线资产打包流程、赛道起终点与车辆参数的出处 |
| [车辆物理与车身配色](docs/vehicle-physics.md) | GEVP 接入方式与对上游的修正、悬挂行程与穿模的解耦、两代车模的换色机制 |
| [测试与验证](docs/testing.md) | 门禁清单：每条查什么、怎么跑、哪些必须开窗口 |
| [已解决的问题](docs/solved.md) | 历史上踩过的坑：现象、根因、怎么修的 |
| [遗留问题](docs/known-issues.md) | 已知限制与还没做的部分 |

## 许可与致谢

- 车辆物理：[Godot Easy Vehicle Physics](https://github.com/DAShoe1/Godot-Easy-Vehicle-Physics)，MIT License，版权归 Baron Wittman 及 Dechode（Godot-Advanced-Vehicle）所有；许可全文见 `addons/gevp/LICENSE`。
- 地图与车辆素材：来自 NFS5 / NFS6 的导出文件（The Need for Speed 系列相关素材，版权归原权利方所有），仅用于本地技术演示与学习，**请勿再分发**。导出包内不含原版游戏的可执行文件与受版权保护的原始美术资源，仅包含本项目自行导出的中间数据。
