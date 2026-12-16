# 测试与验证

门禁只留给**会静默出错、玩家自己看不出来**的核心逻辑：物理、赛道生成、车辆构建、比赛流程、配置持久化。纯 UI 样式改动不写门禁。

## 命令清单

```bash
# 端到端测试（真实主场景 + 真实键鼠事件，双地图双车 + 逐车体检，输出截图到 tools/shots/）
godot --path . --resolution 1280x720 --fixed-fps 60 --script res://tools/auto_test.gd
#    加环境变量 RENFS_TEST_NO_SHOTS=1 可跳过截图；无头（--headless）下也会自动跳过截图
#    窗口会被挪到所有屏幕之外（见下面「窗口别弹在人眼前」）；想看着它跑：RENFS_SHOW_WINDOW=1

# 全赛道批量验证（逐张图加载、落车、起步，输出截图到 tools/shots/）
godot --path . --resolution 1280x720 --fixed-fps 60 --script res://tools/verify_tracks.gd

# 真实时间冒烟测试（不锁帧率，统计实际 FPS 并截图）
godot --path . --resolution 1280x720 --script res://tools/smoke_realtime.gd

# 相机门禁
godot --headless --fixed-fps 60 --path . -s res://tools/test_camera.gd

# 悬挂门禁
godot --headless --fixed-fps 60 --path . -s res://tools/test_suspension.gd

# 车身配色门禁
godot --headless --fixed-fps 60 --path . -s res://tools/test_paint.gd

# 小地图投影门禁
godot --headless --fixed-fps 60 --path . -s res://tools/test_minimap.gd

# 速度表盘门禁
godot --headless --fixed-fps 60 --path . -s res://tools/test_dial.gd

# 车灯门禁
godot --headless --fixed-fps 60 --path . -s res://tools/test_lights.gd

# 车灯目视复核（夜赛道三档，截图到 /tmp/light_*.png）
godot --path . --resolution 1280x720 --fixed-fps 60 --script res://tools/verify_lights.gd

# 悬挂目视复核（把车摔下来，在压缩最深时从侧面截图，需开窗口）
godot --path . --resolution 1280x720 --fixed-fps 60 -s res://tools/preview_squash.gd

# 配色目视复核（每辆车每个方案渲一张特写，需开窗口）
godot --path . --resolution 900x600 --fixed-fps 60 -s res://tools/preview_paint.gd

# 重新生成交付截图（docs/screenshots/，需开窗口）
godot --path . --resolution 1280x720 --fixed-fps 60 --script res://tools/capture_docs.gd
```

或者用 Makefile：`make test` 跑全部门禁，`make test-camera` / `make test-suspension` / `make test-paint` / `make test-minimap` / `make test-dial` / `make test-lights` / `make test-tracks` / `make test-auto` / `make verify-lights` / `make smoke` 单独跑。

Makefile 里的窗口类命令（`test-tracks` / `test-auto` / `smoke` / `screenshots`）都带了 `--position $(GUI_POS)`：那是窗口**创建时**的落点，默认的 `20000,20000` 故意取在所有屏幕之外，免得窗口先在屏幕中央闪一下再被挪走；最终位置由 `WindowHelper.hide_offscreen()` 在启动时按实际屏幕布局算出来。想看着它跑：`make test-auto GUI_POS=0,0`。

## 窗口别弹在人眼前

窗口类门禁（`auto_test` / `verify_tracks` / `capture_docs` / `smoke_realtime`）需要**真的窗口**：合成鼠标事件要走窗口的 GUI 命中测试，无头模式下按不到任何控件。但窗口弹出屏幕正中央会挡住人，还容易被误触 —— 一次误触的 Esc 就能把游戏暂停掉，后面一串检查全红。

所以这四个脚本启动时都会调 `WindowHelper.hide_offscreen()`（`tools/window_helper.gd`），把窗口挪到**所有屏幕之外**：

- 位置是按实际屏幕布局算出来的：取所有屏幕并集的右下角再往外推一大截。macOS 会把窗口拉回「标题栏还在屏幕上」的位置，所以这个落点必须自己算 —— 传一个落在屏幕范围内的坐标，窗口会被整个拖回屏幕中央偏下，双屏机器上尤其明显。
- 渲染与命中测试都不受影响：截图逐字节一致，合成点击照常命中。
- 想亲眼看着门禁跑：`RENFS_SHOW_WINDOW=1`（或 `make test-auto GUI_POS=0,0`）。

## 各门禁查什么

| 门禁 | 查什么 |
| --- | --- |
| `auto_test.gd` | 主菜单 → 加载赛道与车辆 → 四轮着地、怠速不漂移 → 起步 → 转向改变航向 → 刹车到停 → 暂停 → 暂停菜单重置 → 物理 `R` 键重置 → 停住后自动倒挡 → 倒挡中回 1 挡 → 返回主菜单释放会话 → 逐辆车体检（着地 / 怠速 / 起步时间 / 加速） |
| `verify_tracks.gd` | 每条赛道：地图加载成功 → 四轮着地 → 怠速停在出生点附近 → 油门能起步并驶离出生点 |
| `test_camera.gd` | 视角表自洽（每个视角的参数齐全、鼠标模式标对）→ 车外横移时绕车转且机位距离恒定 → 引擎盖视角鼠标位移不动 → 切视角后偏转清零 → 每个视角的 FOV 等于视角表写死的值 → 第一人称藏车身其余露车身 → 高速时机位距离不变 |
| `test_suspension.gd` | 每辆车：落地（从高处落下）与急刹两种工况下 —— 胎顶有效上抬量 ≤ 轮拱余量、底盘碰撞盒不入地、**车壳最低点始终在地面之上**、轮胎最低点始终贴地 |
| `test_paint.gd` | 每辆车每个配色方案：涂装面材质颜色等于方案色、副涂装面与轮子保持原色、选色不改变 surface 数量；外加持久化往返 |
| `test_minimap.gd` | 小地图投影：车头永远映射到屏幕上方、车头右手边永远在右边、北向在四个朝向下都落在正确一侧、面板边缘对应 MAP_RANGE/2 米、视点中心在车前方 LOOK_AHEAD；外加每条赛道都有路网数据、出生点落在路网上 |
| `test_dial.gd` | 速度表盘：0 速指针在弧起点、满程在终点、角度随速度单调递增（顺时针）、半速在正上方；9 个刻度的速度值线性铺满量程且都是整数（表盘上排得齐）、最后一个刻度正好是满程、指针与刻度用的是同一套角度换算 |
| `test_lights.gd` | 车灯档位解析：自动档夜里开近光白天关灯、玩家选定的档位不看昼夜；设置持久化往返（越界值被夹回、负值不写进盘、循环走完四档回到原点）；大灯的状态机（远/近/关的角度·射程·能量·可见性）；夜赛道标记（至少有一条、不是全部、alps 是夜赛道） |
| `smoke_realtime.gd` | 不锁帧率跑一段驾驶，统计平均 FPS 与最差帧，截图存证 |

## 注意事项

- **`auto_test.gd` 必须开窗口跑**（别加 `--headless`）：合成鼠标事件要经过窗口的 GUI 命中测试，无头模式下按不到任何控件 —— 主菜单卡片和暂停菜单按钮都不响应，门禁会从「暂停菜单点重置」那一步整片变红，后面全是连锁反应。`test_camera.gd` 不点鼠标，无头跑即可。
- **截图等待不要死等 `RenderingServer.frame_post_draw`**：窗口被别的窗口盖住时它可能永远不触发，整个门禁会静默挂在这里。现在的做法是有界帧等待（`for i in 4: await process_frame`）。
- **别在门禁运行时另开 Godot 窗口**：会抢渲染资源。
- **重建车资产后要重跑 `node tools/measure_arch_gaps.mjs`**：悬挂门禁的比对基准来自 `generated/arch_gaps.json`。
- **配色门禁会写设置文件**：它跑完会还原玩家原本的配色，不会把你的车漆改掉。
- **车灯门禁不碰玩家存档**：`GameSettings.path_override` 把设置路径指到临时文件，测完删掉。
- **车灯目视复核也不碰玩家存档**：同样走临时配置文件 —— 门禁改掉玩家在玩的存档，症状是「我明明设了远光，怎么又变回自动了」，玩家自己根本查不出是谁改的。
- 长门禁的输出重定向到文件再看，**不要用管道接 grep** —— grep 的缓冲会让输出全看不到。

## 门禁之外

有些问题门禁查不出来，只能靠眼睛：

- `tools/preview_squash.gd` —— 轮胎压扁、胎顶有没有插进翼子板。
- `tools/preview_paint.gd` —— 每个配色方案的实际观感。
- `tools/preview_built.gd` —— 车身网格的静态预览。
- `tools/render_art.gd` —— 菜单缩略图。
- `tools/verify_lights.gd` —— 车灯的实际观感：光斑落在车前还是天上、三档的差别够不够明显。
