# 测试与验证

门禁只留给**会静默出错、玩家自己看不出来**的核心逻辑：物理、赛道生成、车辆构建、比赛流程、配置持久化。纯 UI 样式改动不写门禁。

## 命令清单

```bash
# 端到端测试（真实主场景 + 真实键鼠事件，ALPINE PASS 全流程 + 逐车体检（五辆），输出截图到 tools/shots/；~45s）
godot --path . --resolution 1280x720 --fixed-fps 60 --script res://tools/auto_test.gd
#    加快 4 倍（~11s）：RENFS_TEST_NO_SHOTS=1 跳过截图并加 --disable-render-loop
#    关掉渲染循环 —— 门禁逻辑不依赖渲染，固定帧率下帧跑满
#    无头（--headless）下也会自动跳过截图（但 auto_test 必须开窗口，见下）
#    窗口会被挪到所有屏幕之外（见下面「窗口别弹在人眼前」）；想看着它跑：RENFS_SHOW_WINDOW=1

# 全赛道批量验证（2 条赛道逐张加载、落车、起步，**无头可跑**，~2s）
godot --headless --fixed-fps 60 --path . --script res://tools/verify_tracks.gd
#    要出每赛道截图就去掉 --headless 开窗口跑（48s，输出截图到 tools/shots/）：
#    godot --path . --resolution 1280x720 --fixed-fps 60 --script res://tools/verify_tracks.gd

# 真实时间冒烟测试（不锁帧率，统计实际 FPS 并截图；不是门禁，看性能用）
godot --path . --resolution 1280x720 --script res://tools/smoke_realtime.gd

# 相机门禁
godot --headless --fixed-fps 60 --path . -s res://tools/test_camera.gd

# 悬挂门禁
godot --headless --fixed-fps 60 --path . -s res://tools/test_suspension.gd

# 车身配色门禁
godot --headless --fixed-fps 60 --path . -s res://tools/test_paint.gd

# 小地图投影门禁
godot --headless --fixed-fps 60 --path . -s res://tools/test_minimap.gd

# 地图编辑器数据层门禁（按行改写 YAML、注释保住、撤销重做逐字还原，无头可跑）
godot --headless --fixed-fps 60 --path . --script res://tools/test_editor_yaml.gd

# 地图编辑器场景门禁（场景能起来 / 各个分类（含横截面、材质）都能改 / 新建地图走完整条流程 / 保存后读回来一样，无头可跑）
godot --headless --fixed-fps 60 --path . --script res://tools/test_editor.gd

# 速度表盘门禁
godot --headless --fixed-fps 60 --path . -s res://tools/test_dial.gd

# 音频门禁（总线 / BGM 随机 / 音量 / UI 与车辆音效，无头可跑）
godot --headless --fixed-fps 60 --path . -s res://tools/test_audio.gd

# 赛道模型门禁（路线 / 重建路面 / 检查点 / 地形 / 植被 / 桥隧 / 支线 / 道具 / 聚落，无头可跑）
godot --headless --fixed-fps 60 --path . --script res://tools/test_track.gd
#    换一条赛道：godot --headless --fixed-fps 60 --path . --script res://tools/test_track.gd -- straight_test

# 模型地图门禁（glb 能加载 / COL_* 碰撞体 / 出生点落在路面 / 检查点门 / 小地图链条，无头可跑）
godot --headless --fixed-fps 60 --path . -s res://tools/test_model_map.gd
#    换一张地图：... -s res://tools/test_model_map.gd -- atoll_race

# 动力基准（平直路面全油门，量 0-100 / 0-200 / 极速）
godot --headless --fixed-fps 60 --path . -s res://tools/bench_perf.gd
#    加环境变量 RENFS_PERF_CARS=gt1,996,f40,model_y,santana 只跑指定车，RENFS_PERF_SECONDS=30 只跑 30 秒

# 悬挂目视复核（把车摔下来，在压缩最深时从侧面截图，需开窗口）
godot --path . --resolution 1280x720 --fixed-fps 60 -s res://tools/preview_squash.gd

# 配色目视复核（每辆车每个方案渲一张特写，需开窗口）
godot --path . --resolution 900x600 --fixed-fps 60 -s res://tools/preview_paint.gd

# 车内视角目视复核（每辆车拍静止 / 左舵 / 右舵三张，需开窗口）
godot --path . --resolution 1280x720 --fixed-fps 60 -s res://tools/preview_cockpit.gd

# 地图编辑器目视复核（路线 / 近景 / 地形剖面 / 结构件 / 群系五张，需开窗口）
godot --path . --resolution 1600x900 --fixed-fps 60 -s res://tools/preview_editor.gd

# 拍照模式目视复核（提示条 / 相机绕车 / 俯拍 / 退出回车，需开窗口）
godot --path . --resolution 1280x720 --fixed-fps 60 -s res://tools/preview_photo.gd

# 车灯目视复核（夜色场景：前照灯 / 日行灯 / 刹车+双闪 / 前照灯光束；可加 -- <car|all> <view|all>，需开窗口）
godot --path . --resolution 900x600 --fixed-fps 60 -s res://tools/preview_lights.gd

# 重新生成交付截图（docs/screenshots/，需开窗口）
godot --path . --resolution 1280x720 --fixed-fps 60 --script res://tools/capture_docs.gd
```

或者用 Makefile：`make test` 跑全部门禁（无截图快速模式，~25s），`make test-camera` / `make test-suspension` / `make test-paint` / `make test-minimap` / `make test-dial` / `make test-audio` / `make test-track` / `make test-map` / `make test-track-yaml` / `make test-tracks` / `make test-auto` / `make smoke` / `make bench` 单独跑；`make test-auto NO_SHOTS=1` 跳过截图并关渲染循环（45s → 11s），`make test-auto` 默认照旧带截图。

Makefile 里的窗口类命令（`test-tracks` / `test-auto` / `smoke` / `screenshots`）都带了 `--position $(GUI_POS)`：那是窗口**创建时**的落点，默认的 `20000,20000` 故意取在所有屏幕之外，免得窗口先在屏幕中央闪一下再被挪走；最终位置由 `WindowHelper.hide_offscreen()` 在启动时按实际屏幕布局算出来。想看着它跑：`make test-auto GUI_POS=0,0`。

## 窗口别弹在人眼前

窗口类脚本（`auto_test` / `capture_docs` / `smoke_realtime`，以及要出截图时的 `verify_tracks`）需要**真的窗口**：合成鼠标事件要走窗口的 GUI 命中测试，无头模式下按不到任何控件。但窗口弹出屏幕正中央会挡住人，还容易被误触 —— 一次误触的 Esc 就能把游戏暂停掉，后面一串检查全红。

所以这几个脚本启动时都会调 `WindowHelper.hide_offscreen()`（`tools/window_helper.gd`），把窗口挪到**所有屏幕之外**：

- 位置是按实际屏幕布局算出来的：取所有屏幕并集的右下角再往外推一大截。macOS 会把窗口拉回「标题栏还在屏幕上」的位置，所以这个落点必须自己算 —— 传一个落在屏幕范围内的坐标，窗口会被整个拖回屏幕中央偏下，双屏机器上尤其明显。
- 渲染与命中测试都不受影响：截图逐字节一致，合成点击照常命中。
- 想亲眼看着门禁跑：`RENFS_SHOW_WINDOW=1`（或 `make test-auto GUI_POS=0,0`）。

## 门禁跑的时候别抢你的鼠标

驾驶类门禁（`auto_test` / `verify_tracks` / `smoke_realtime`）启动时调的是 `WindowHelper.prepare_for_test()`，除了挪窗口还做两件事：

- **关掉鼠标视角**（`LookSettings.set_mouse_look_enabled(false)`，运行时开关，不碰设置文件）。门禁跑自动驾驶，鼠标一动镜头就跟着转 —— 镜头角度一变，车跑出来的轨迹和断言都会跟着飘；曾出现过「油门踩了 3 秒只跑 8.3 km/h，门槛 28」这种飘掉的结果。用户同时在用鼠标的话，门禁这边转镜头也碍手。
- **不抢键盘焦点**（窗口 `focus_mode = FOCUS_NONE`）：门禁跑的时候用户该能接着用电脑。门禁自己的键盘输入走 `Input.parse_input_event` 直接投递，不依赖窗口焦点。

测相机本身的 `test_camera.gd` **不**用这个准备函数 —— 它就是要测鼠标视角（会把「鼠标视角」设成开再测行为）。

## 各门禁查什么

| 门禁 | 查什么 |
| --- | --- |
| `auto_test.gd` | 主菜单 → **Options 覆盖层：点分类标签切页 → 点选项行改值（值变 + 行内文字跟着变）→ Keys 页：点键位格收键 → 按 Y 改键（InputMap + 格子文字跟上）→ 落盘（`settings.cfg` 的 bindings 段）→ 抹掉 InputMap 重跑 `register_all()` 读回 Y → 同键再按清空该格 → 收键期间 `Esc` 取消（绑定不动、面板不关）→ `RESET TO DEFAULTS` 回到出厂键位 → 还原玩家原键位 → 点 BACK 关闭回主菜单（还原用户设置）→ 再开一次点 APPLY 关闭** → **i18n：三张翻译表 key 对齐 / 值非空、未知 key 回退 key 名、`I18n.detect()` 地区映射（zh* → zh_CN、ja* → ja、其余 → en）→ Language 页点行循环切语言：English → 简体中文 → 日本語 → English，验证设置页 / 主菜单按钮 / 键名跟着变、语言落盘、还原玩家语言** → Quick Race 进选地图页（点 ATOLL CIRCUIT 缩略图选赛道）→ 点 NEXT 进选车页（点 996 缩略图选车）→ **点色板：新进选车页默认原厂配色 → 点配色色块切换 + 3D 车模当场换漆 → 点第一块原厂配色还原 GLB 原始车漆色（车色不落盘，验完清回默认原厂配色）** → 点 START 加载赛道与车辆 → 四轮着地、怠速不漂移 → **画质项跟随设置**（屏幕空间反射 / 环境光遮蔽 / 辉光 / 天空背景 / 抗锯齿逐项核对，防「环境被别的 WorldEnvironment 抢走」）→ 起步 → 转向改变航向 → 刹车到停 → 暂停 → **暂停菜单点「设置」进设置页 → BACK 关掉回暂停菜单 → 「继续游戏」回驾驶** → 物理 `R` 键重置 → **Restart Race 重开同一局（同赛道 + 同车 + 新 session）** → **掉出世界不自动复位（`R` 仍能救回）** → 停住后自动倒挡 → 倒挡中回 1 挡 → 返回主菜单释放会话 → 两页里真实点缩略图 + 点 NEXT + 点 START（ATOLL CIRCUIT + 996）→ 逐辆车体检（5 辆车：GT1 / 996 Turbo / F40 / Model Y / 桑塔纳 2003：着地 / 怠速 / 起步时间 / 加速） |
| `test_model_map.gd` | 模型地图（`assets/maps/<id>/`）：`MapAsset` 看得到地图目录、`<id>.glb` 导入成 PackedScene、`route.json` 自洽（长度 / 闭环 / 7 个检查点在中心线上 / 起跑点与朝向对切线）→ `session.build()` 成功、`MapModel` 进场景、4 个 `COL_*` 网格都在且隐藏、`RoadBody` 第一个组是 `Road`（轮胎按 `groups[0]` 查抓地）、`MapGroundBody` 进 `Grass` 组并带 3 个碰撞体（路肩 / 护栏 / 地形）→ 从出生点向下打射线打在 `RoadBody` 上、高度和 `route.json` 一致 → 四轮着地、怠速不漂 → 7 个检查点门都在路面上 → 小地图链条 > 200 点且出生点周围有路。这些错全是静默的：glb 没导入、`COL_*` 改名、轴向反了、碰撞体忘了分组，程序都不报错 |
| `verify_tracks.gd` | 每条赛道：地图加载成功 → 四轮着地 → 怠速停在出生点附近 → 油门能起步并驶离出生点 |
| `test_camera.gd` | 视角表自洽（每个视角的参数齐全、鼠标模式标对）→ 车外横移时绕车转且机位距离恒定 → 引擎盖视角鼠标位移不动 → **车内视角：纵向位移无效、横向原地扭头且限幅 60°** → 切视角后偏转清零 → 每个视角的 FOV 等于视角表写死的值 → 第一人称藏车身其余露车身 → **车内视角：机位落在驾驶位眼点、车身保留（内饰可见）、方向盘跟着前轮转（同向）** → 高速时机位距离不变 → **五车驾驶位与方向盘同侧（左舵）、速度表空挡指 225° / 满量程指 135°** → **五车眼点 = 座椅基准 + 逐车微调（微调确实生效、离地高度合理、眼点仍在方向盘轮心后方）** → **拍照模式：`P` 键进出、进场机位不跳、车瞬移 40 m 相机原地不动（已脱离车）、驾驶输入被屏蔽（踩油门车不加速）、按住上升键相机升高、**松手后相机立刻停住（残余滑行 ≤ 0.5 m，不许自己滑出去）**、鼠标上下能转且俯仰限在 85°、退出后滑回追尾机位并重新跟车、`U` 键把整个 HUD 藏起来 / 放回来、**拍照模式里车自己刹停（18 → 0 m/s）** |
| `test_suspension.gd` | 每辆车：落地（从高处落下）与急刹两种工况下 —— 胎顶有效上抬量 ≤ 轮拱余量、底盘碰撞盒不入地、**车壳最低点始终在地面之上**、轮胎最低点始终贴地 |
| `test_paint.gd` | 每辆车：GLB 能建出 4 轮 + `Paint_` 车漆材质、卡钳在车身而不在轮组、轮组里没有车漆材质；色板第一项固定是原厂配色（`factory` 还原 GLB 原始车漆色），其它方案把 `Paint_` 材质设成方案色、`Body_Shell` 用到该材质、其它材质（玻璃 / 灯组 / 轮毂 / 轮胎）颜色不变；先套别的色再切回原厂配色能完全还原；选色语义：默认原厂配色、`clear_all()` 回落各自第一个、合法方案设得进读得回、非法方案 id 拒绝、全局一份（五车共有方案一起变，色板里没有的回落默认）、不写 `settings.cfg` |
| `test_minimap.gd` | 小地图投影：车头永远映射到屏幕上方、车头右手边永远在右边、北向在四个朝向下都落在正确一侧、面板边缘对应 MAP_RANGE/2 米、视点中心在车前方 LOOK_AHEAD；外加每条赛道都有路网数据、出生点落在路网上 |
| `test_dial.gd` | 速度表盘：0 速指针在弧起点、满程在终点、角度随速度单调递增（顺时针）、半速在正上方；9 个刻度的速度值线性铺满量程且都是整数（表盘上排得齐）、最后一个刻度正好是满程、指针与刻度用的是同一套角度换算 |
| `test_audio.gd` | 音频：总线结构、BGM 随机播放、音量、UI 音效与车辆音效 |
| `test_track.gd` | 赛道模型（赛道数据化的核心，2 条赛道逐条查）：赛道文件能加载、路线长度与连续性（中心线不断裂、不跳、不换层）、重建出的路面有面且三角都贴着路线、**路面在路线下连续**（逐采样点 + 逐采样点中点做精确的点-三角判定，路面中间不能有洞）、**路线附近的路面要平躺**（不能是竖起来的墙）、**起跑线落在中线样本上且行车方向与路线一致**（横向偏差 < 0.5 m、朝向偏差 < 5°）、**终点线就是路线末端**、**起跑线 / 终点线的格子带画在路面上**（带子盖住起跑线、终点带收在路线末端、每个角点都落在路面三角上且离路面 < 8 cm）、检查点沿路线有序且都落在路面上并一直盖到终点；**地形与护栏**（只有带地形 / 结构的赛道才查）：地面能建出来且有面（> 100 三角）、地面不向上侵进路面（桥下补的谷底可以在路面正下方）、地面没有翻面（法线朝上）、地面在每个采样点都接到路缘、**两边剖面不一样**（至少一个采样点左右不同）、**有悬崖面**（坡度 > 1.5 的坡折点存在）、护栏立在路缘上（横向偏差 < 1.5 m）、护栏有横梁（横梁在 0.35~0.95 m 高）、护栏不高于 1.3 m、**护栏的碰撞盒站在路缘上**（横向偏差 < 0.6 m）**且和护栏一样高**（0.5~1.3 m，M6 把护栏的三角碰撞换成了解析盒）；**植被**（只有带生物群系的赛道才查）：能散布出实例（> 0）、模型文件存在、**没有植物长在路面上**、**没有植物长在陡坡上**（所在位置的坡度不超过该类上限）、**每株都站在地上**（离地面 < 0.25 m，高度以**地形网格三角面**为准 —— M7 改成把植物放在网格的三角形上，不再放在剖面上）、**每次重建结果一样**（逐实例比对位置）；**桥与隧道**（只有带特征的赛道才查）：桥有箱梁（路面下方 0.15~1.8 m 有三角）、不高于防撞墙（路面以上 1.2 m 内没有三角）、两侧都有防撞墙、**两端各有桥台**（≥ 24 个三角）、**每根桥墩落在桥下的地面上**（墩柱附近最低顶点与地形网格高度差 ≤ 0.3 m，找不到地形算失败）；隧道两侧有墙、拱顶封住路面、有外壳（路缘外 2.2 m 的侧墙 + 壳顶）、两端有朝外的洞门（入口法线朝 −切线、出口朝 +切线）、**有混凝土洞门套环且伸出洞两端**、有灯带（`lights: true` 时）、**有洞内光源**（≥ 2 盏、每盏在路面之内 / 之上、拱顶之下、相邻间距不超过一个灯距 + 1 m）、洞里不长植被；**地面没有翻面**（正面朝上）；**支线**（只有带 `branches` 的赛道才查）：两端接主线（≤ 0.1 m）、中线连续（采样间隔误差 < spacing×0.25、最大转角 < 35°）、真的离开主线（最远 ≥ 6 m）、每个采样点都有路面（点-三角判定）且三角 > 100、路面在主线高度上（< 0.15 m）、外侧肩线贴地（< 0.5 m）、支线上没有植被；**沿路小件**（只有带 `props` 的赛道才查）：能建出来（> 0 个）、不在路面上、不在桥上 / 隧道里、不在支线路上、不在陡坡上（坡度 ≤ 0.8）、站在地上（离地 < 0.05 m）、沿规则等间距（步长是 spacing 的整数倍、误差 ≤ 0.05 m）、规则要求的侧都摆得到；**建筑群**（只有带 `settlements` 的赛道才查）：能建出来（> 0 栋）、不在路面上、不在桥上 / 隧道里、不在支线路上（10 m 余量）、不在陡坡上（坡度 ≤ 0.3）、落在 offset 带里、站在地上（离地 < 0.1 m）、沿规则等间距、规则要求的侧都摆得到；**平行高速路**（只有带 `highways` 的赛道才查）：能建出来、路面与桥面有面（> 100 三角）、桥墩柱数 > 0、采样在指定一侧且离中线 = `lateral`（< 0.2 m）、不压在主线上、高度 = 主线表面 + `height`（< 0.05 m）、桥面高于地面（净空 > 0.5 m）、路面盖住自己的中线（0 洞）、植被不长在高速路上（0 株）、护栏高出桥面（0.6~1.25 m）且 < 1.3 m、每根墩柱整箱、墩脚落在主线地形上（沉 `PIER_SINK`、< 0.15 m）、墩顶接到箱梁底（< 0.2 m）；**跨路龙门架**（只有带 `mount: gantry` 的 prop 才查）：站在中线上（横向偏差 < 0.2 m）、脚下是路面（沉 0.2 m、< 0.05 m）、牌面朝来车（yaw 差 < 0.02 rad）、不在隧道里、没有碰撞盒、按 spacing 排开；**高速路车流**（只有带 `highways` 的赛道才查）：车都在自己的高速路上、在自己的车道里（< 0.05 m）、站在路面上、没有一辆跑到比赛主线上、每辆车都在动、每次摆出来一样；**三角面预算**（M6）：静态几何（路面 / 地形 / 护栏 / 桥隧 / 支线 / 高速路）≤ 35,000 三角/km、实例化布景（植被 / 小件 / 建筑，按实例数算）≤ 650,000 三角/km（M7 按真实赛道 alpine_pass 重新标定：566,946/km，占 87 %；换成 BlendKit 的草之后草只在离路缘 40 m 内长，重标定 alpine_pass 约 580,000/km、占 89 %） |
| `test_chunks.gd` | 分块剔除门禁（M6，无头）：植被按「模型部件 × chunk」建（不是整条赛道一个 mesh）、**多部件的植物两个部件都建出来**（棕榈 = 树冠 + 树干 → 2 个 MultiMesh、2 个不同的 mesh，session 和编辑器两条路都查）、远处 chunk 丢碰撞、远处 chunk 不投阴影、近处 chunk 保留碰撞、车流在跑、龙门架没有碰撞体（否则是路中间一堵墙）、**植物碰撞圆柱不伸到路面上**（逐个数真正建出来的 `CollisionShape3D`，半径算错就会变成透明空气墙）；**静态几何分块**（第二步）：路面按 50 m 一块建、**每块都有碰撞**、碰撞**覆盖整条路线**（少一块 = 路上一个洞）、**护栏是解析盒不是三角网**、**射线从路边打过去必须撞到护栏**（画出来但不碰 = 装饰品）、**每一块被剔除的东西都淡出**（`visibility_range_end_margin` + `FADE_SELF`，远处化在雾里而不是硬切）。这些毛病都是**静默**的：不剔除只是帧率掉，漏一块碰撞只是车偶尔穿模，门禁不红 |
| `track_stats.gd` | 赛道三角面预算表（不是门禁，是量表）：每个子系统多少三角、几个 draw call、每公里多少，外加一张**碰撞表**（物理服务器要走的三角面 vs 站在旁边的解析盒）—— `make track-stats TRACK=alpine_pass`。M6 的每次改动先看它；alpine_pass 是 3.93 km 的真实山路，量出来的数才是真实的（植被占全场 95 %） |
| `test_track_yaml.mjs` | 赛道编译（手写描述 → 赛道数据，纯 Node）：YAML 读取器读得对（嵌套 / 流式 / 标量 / 注释，重复键和制表符缩进要报错）、样条量出的弧长对（四分之一圆接近真值）、**烘焙出来的采样点沿弧长均匀**（不是等参数）、编译出来的模型就是描述说的（采样点间隔精确、横截面的材质带首尾相接、路宽跟着路线变、起跑线落在采样点上、终点线是路线末端、检查点有序且在路线上、小地图的路点跟着路线走）、**地形与结构**（左右**按侧**各自的坡折点数一致、坡折点的 `out` 递增且 `dz` 合法、分段首尾相接没有缺口、铺到路线末端、剖面名都存在、`blend` 长度合法、结构类型 / 范围 / 边合法）、**生物群系**（分段首尾相接且铺到路线末端、群系名都存在、密度非负、模型路径都指向 `res://assets/scenery/models/` 且每个都带缩放系数）、**特征**（类型 / 范围 / 最短 10 m / 互不重叠、桥墩在桥段内且间距 ≥ 6 m、隧道 `lights` 是布尔）、**每个材质的 `normal` / `orm` 都写进了产物且文件存在**（防编译器漏写贴图字段）、测试道上有桥也有隧道、**支线**（id / 范围 / 至少 20 m / 不与特征重叠 / 采样间隔误差 ≤ 0.02 m / 横截面带相接 / 两端接主线 ≤ 0.1 m / 至少一个采样离开主线 > 6 m / 末采样 `s` 与 `length` 差 ≤ 0.1 m，并打印每条支线的范围 / 长 / 采样数）、**沿路小件**（`props` 非空、模型路径在 `structures/` 下且文件存在、`scale > 0`、`side` / `facing` 合法、范围 / `spacing ≥ 2` / `offset ≥ 0` / `yaw` 合法；测试道上有 lamp_curved / sign_warning / barrier_new_jersey / fence_construction / cone，并打印每条规则）、**建筑群**（`settlements` 非空、模型池在 houses / buildings / industrial 组且文件存在、`scale > 0`、`side` / `facing` 合法、范围 / `spacing ≥ 8` / `offset_min ≥ 5` / `offset_max ≥ offset_min` / `yaw` 合法；测试道上有郊区房与商业楼，并打印每条规则）、**平行高速路**（`highways` 非空、id / 侧 / 范围 / 长度 ≥ 40 / `lateral > 0` / `width > 1` / `height` 是数字 / `railings` 合法 / `pier_spacing ≥ 6` / 不与隧道重叠；采样步长 = spacing、带首尾相接、横向偏移 = `lateral` 且符号对侧、高度 = 主线 + `height`、末采样与 `length` 一致；测试道上有带护栏的高速路，并打印每条路）、**跨路龙门架与车流**（prop 的 `mount` ∈ ground / gantry、测试道上有龙门架；高速路的 `traffic` 与 `gantries` 字段合法，测试道上有车流与龙门架） |
| `smoke_realtime.gd` | 不锁帧率跑一段驾驶，统计平均 FPS 与最差帧，截图存证（不是门禁，看性能用） |
| `bench_perf.gd` | 动力基准：在平直路面全油门，量每台车的 0-100 / 0-200 / 0-300 与极速，用来核对 `car_specs.gd` 的扭矩 / 齿比 / 风阻（不是门禁，是调参工具） |

每次 push 时 GitHub runner 会跑 `.github/workflows/gates.yml`：10 个无头门禁 `test_camera` / `test_suspension` / `test_paint` / `test_minimap` / `test_dial` / `test_audio` / `test_track` / `test_model_map` / `test_chunks` / `verify_tracks` + 纯 Node 的 `test_track_yaml.mjs`（合计约 15s，外加 Godot 下载与资源导入）。`auto_test` 要开窗口，runner 上跑不了，只在本地跑 `make test-auto`。
发版走 `.github/workflows/release.yml`（`release: published` / 手动触发）：只导入资源 + 打包 Windows 版 + 挂到 Release，**不跑门禁**。

## 注意事项

- **`auto_test.gd` 必须开窗口跑**（别加 `--headless`）：合成鼠标事件要经过窗口的 GUI 命中测试，无头模式下按不到任何控件 —— 主菜单卡片和暂停菜单按钮都不响应，门禁会从「暂停菜单点设置」那一步整片变红，后面全是连锁反应。其余门禁（`test_camera` / `test_suspension` / `test_paint` / `test_minimap` / `test_dial` / `test_track` / `test_model_map` / `verify_tracks`）都不点鼠标，无头跑即可 —— `verify_tracks` 无头比开窗口快 9 倍（5.4s vs 48s）。
- **关截图时加 `--disable-render-loop`**：门禁逻辑不依赖渲染，关掉渲染循环后固定帧率下帧跑满，`auto_test` 从 45s 降到 11s。只有要截图时才需要真渲染。
- **截图等待不要死等 `RenderingServer.frame_post_draw`**：窗口被别的窗口盖住时它可能永远不触发，整个门禁会静默挂在这里。现在的做法是有界帧等待（`for i in 4: await process_frame`）。
- **别在门禁运行时另开 Godot 窗口**：会抢渲染资源。
- **重新导出车模（`make vehicles`）后要重跑 `node tools/measure_arch_gaps.mjs`**：悬挂门禁的比对基准来自 `generated/arch_gaps.json`。
- **配色门禁不再写设置文件**：选色只在内存里（不落盘），门禁还会校验 `settings.cfg` 前后逐字节不变。
- **门禁 / 截图脚本启动时 `I18n.force("en")`**：本机系统地区不是英文时界面会按地区变成中文 / 日文，按英文文案写的断言会全红。`force()` 只改内存、不写 `settings.cfg`。语言相关的那段测试会往 `settings.cfg` 的 `[language]` 段写，跑完会还原玩家原来的语言设置。
- 长门禁的输出重定向到文件再看，**不要用管道接 grep** —— grep 的缓冲会让输出全看不到。
- **刚体瞬移会注入速度**：`PhysicsServer3D.body_set_state(TRANSFORM)` 挪完位置后，车会带着一股竖直速度（实测 +2.5 m/s），而且瞬移不改高度 —— 路面下坡时车会悬空。门禁里凡是瞬移车的，都要先把车放回地面再量速度（见 `tools/test_camera.gd` 的 `_land_car`）。
- **瞬移整台车（连轮胎历史一起重置）用 `session.place_car(xf)`**：只改 transform 不够 —— GEVP 每个轮子记着上一帧的 `previous_global_position` / `previous_velocity`，位置一跳它就会算出一个巨大的轮速，车被弹飞（`auto_test.gd` 反向测试的传送曾实测 355 km/h）。`place_car()` 在瞬移的同时把速度、输入、挡位、轮转和每轮的历史全部归零重种。

## 门禁之外

有些问题门禁查不出来，只能靠眼睛：

- `tools/preview_squash.gd` —— 轮胎压扁、胎顶有没有插进翼子板。
- `tools/preview_paint.gd` —— 每个配色方案的实际观感。
- `tools/preview_built.gd` —— GLB 车模静态预览（可带 `rise_mm` 把轮组抬高，模拟悬挂压到底检查轮胎与翼子板）。
- `tools/preview_lights.gd` —— 夜色下车灯观感：前照灯 / 日行灯 / 刹车 + 双闪 / 前照灯 SpotLight 光束（`-- <car|all> <view|all>`，输出 `tools/shots/lights_<car>_<view>.png`）。
- `tools/preview_cockpit.gd` —— 车内视角观感：每辆车拍静止 / 打左舵 / 打右舵三张（输出 `tools/shots/cockpit_<car>_{idle,left,right}.png`）。
- `tools/preview_photo.gd` —— 拍照模式观感：提示条长什么样、相机绕到车外能不能拍到这台车、俯拍能不能压下去、按 `U` 藏掉 HUD 之后的干净画面、退出后有没有回到车视角（输出 `tools/shots/photo_{hud,orbit,top,clean,back}.png`）。
- `tools/render_art.gd` —— 菜单缩略图。

## 车内仪表怎么看

资产侧 2026-12-18 把五车的穿模修好了：996 / F40 的表盘原先整个埋在
`Interior_Instrument_Binnacle`（仪表罩椭球）里 —— 仪表罩比表盘大，表盘整个埋在
罩体中，从驾驶位只看得见两个模糊的圆边；现在表盘前移 / 下移、下辐条归位，
驾驶位**能直接看到表盘**。桑塔纳的表盘也前移了 14 mm、方向盘轮毂下移。

现在两条路都能走：

- 眼睛：`tools/preview_cockpit.gd`（五车各三张：静止 / 打左舵 / 打右舵）。
  GT1 的双圆表、996 的五表组、F40 的主表 + 3 个副表都能看清。
- 数字：`test_camera.gd` 的「五车驾驶位同侧 + 速度表 225°/135°」断言
  （`CarInterior.needle_clock()` 直接量针尖在**表盘平面**里的钟表角）。

数字那条路**不依赖穿模修没修** —— 表针是绕表盘中心算的，资产改表盘位置，
指针照样摆对；穿模只影响看不看得见，不影响读数对不对。
