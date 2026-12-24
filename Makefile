# reNFS —— 开发常用命令的快捷入口
#
#   make help          看这份帮助
#   make vehicles      由 ../reNFS-assets 的 .blend 重新导出五辆车的 GLB
#   make test          跑全部门禁
#   make screenshots   重新生成 README 的交付截图
#   make export        导出 Windows 版到 build/
#
# 依赖：Godot 4.8（用 GODOT=/path/to/godot 指定）、Node.js 18+
# 说明：Makefile 面向 POSIX shell（Linux / macOS / Windows 上的 Git Bash）。
#       Windows 原生 PowerShell 用户直接照 README「测试与验证」里的命令跑即可。
#
# 注意：recipe 里不要出现 ASCII 的 ">" —— make 会把它当成输出重定向，
#       从而把后面的文件名当成本步的输出文件覆盖掉（这里统一用 "→"）。

GODOT ?= godot
NODE  ?= node
BUILD_DIR ?= build
# Godot 的版本字符串是「主.次.stable」（4.8.stable），不是三段号 4.8.0。
# 导出模板目录名要用这个格式，见 .github/workflows/release.yml。
GODOT_VERSION ?= 4.8.stable
# 窗口类门禁的窗口位置：默认放到屏幕外，别在用户面前弹窗。
#
# 为什么不能改成 --headless：auto_test 的合成鼠标事件要走**窗口的** GUI
# 命中测试，无头模式下按不到任何控件（见 docs/testing.md）。窗口是真窗口，
# 只是挪到看不见的地方。
#
# 这个值只是「窗口一创建时」的落点（macOS 会把它拉到最近的屏幕边上），
# 真正精确的位置由 tools/window_helper.gd 在启动时按实际屏幕布局算出来。
# 想看着它跑：make test-auto GUI_POS=0,0
GUI_POS ?= 20000,20000

# 端到端门禁加速：关了截图就没必要真渲染 —— 加 --disable-render-loop 后固定帧率
# 下帧可以跑满（实测 45s → 11s）。默认（不设 RENFS_TEST_NO_SHOTS）照旧开渲染，
# 门禁会往 tools/shots/ 出截图。
NO_SHOTS ?= $(RENFS_TEST_NO_SHOTS)
FAST_AUTO_FLAGS := $(if $(filter 1,$(NO_SHOTS)),--disable-render-loop,)

.DEFAULT_GOAL := help
.PHONY: help vehicles art menu-bars gaps tracks-yaml maps map-check import run test test-camera test-suspension test-paint test-minimap test-dial test-audio test-track test-track-yaml test-tracks test-editor test-editor-yaml test-map track-stats test-chunks preview-track preview-editor test-auto smoke bench probe screenshots export clean

help: ## 显示这份帮助
	@echo reNFS 常用命令：
	@echo   make vehicles        由 ../reNFS-assets 重新导出五辆车 GLB（需 Blender）
	@echo   make art             重新渲染菜单缩略图与赛道缩略图
	@echo   make menu-bars       重新生成主菜单的菜单条底图
	@echo   make gaps            重新实测各车轮拱余量（写回 generated/arch_gaps.json）
	@echo   make tracks-yaml    从手写赛道描述编译赛道数据（source/tracks/*.yaml → generated/tracks/*.json）
	@echo   make maps            构建模型地图（Blender 侧，需 Blender）→ assets/maps/<id>/{<id>.glb,<id>.route.json}
	@echo   make map-check       模型地图验收（Blender 侧 34 项，只读交付文件）
	@echo   make import          导入资源（首次拉仓库后跑一次）
	@echo   make run             启动游戏
	@echo   make test            跑全部门禁（无截图快速模式，~20s）
	@echo   make test-camera     只跑相机门禁
	@echo   make test-suspension 只跑悬挂门禁
	@echo   make test-paint     只跑车身配色门禁
	@echo   make test-minimap   只跑小地图投影门禁
	@echo   make test-dial       只跑速度表盘门禁
	@echo   make test-audio      只跑音频门禁
	@echo   make test-track      只跑赛道模型门禁
	@echo   make test-map        只跑模型地图门禁（模型加载 / COL_* 碰撞 / 出生点 / 检查点，无头可跑）
	@echo   make test-track-yaml 只跑赛道编译门禁（YAML → 赛道数据的一致性）
	@echo   make test-tracks     全赛道批量验证（无头，~5s）
	@echo   make test-editor     地图编辑器门禁（场景加载 / 逐分类编辑 / 保存回读，无头可跑）
	@echo   make test-editor-yaml 地图编辑器数据层门禁（按行改写 YAML，注释保住）
	@echo   make test-auto       端到端测试（开窗口，要截图；NO_SHOTS=1 快 4 倍）
	@echo   make smoke           只跑实时冒烟测试（统计 FPS）
	@echo   make bench           跑动力基准（平直路面全油门，量 0-100 与极速）
	@echo   make probe           跑操控手感探针（量化抖动 / 转向拖沓 / 轮胎模型）
	@echo   make screenshots     重新生成 README 的交付截图
	@echo   make track-stats     赛道的三角面预算（TRACK=straight_test）
	@echo   make preview-track  预览自研赛道（TRACK=alpine_pass MODE=top|eye）
	@echo   make preview-editor 地图编辑器目视复核（输出 tools/shots/editor_*.png，要开窗口）
	@echo   make test-chunks     分块剔除门禁（远处的 chunk 关碰撞 / 关阴影）
	@echo   make export          导出 Windows 版到 build/
	@echo   make clean           删掉构建产物

vehicles: ## 由 ../reNFS-assets 的 .blend 重新导出五辆车 GLB（需 Blender）
	$(BLENDER) -b --python tools/export_vehicles.py

# Blender 不在 PATH 时用 make BLENDER="/Applications/Blender.app/Contents/MacOS/Blender" vehicles
BLENDER ?= /Applications/Blender.app/Contents/MacOS/Blender

art: ## 重新渲染菜单缩略图与赛道缩略图
	$(GODOT) --path . --script res://tools/render_art.gd

menu-bars: ## 重新生成主菜单的菜单条底图（assets/image/Menu_Bar_*.png）
	$(GODOT) --headless --path . --script res://tools/make_menu_bars.gd

gaps: ## 重新实测各车轮拱余量 → generated/arch_gaps.json
	$(NODE) tools/measure_arch_gaps.mjs

tracks-yaml: ## 从手写赛道描述编译赛道数据 → generated/tracks/*.json + generated/minimap/*.json
	$(NODE) tools/compile_tracks.mjs

maps: ## 构建模型地图（Blender 侧）：source/maps/<id>/ → assets/maps/<id>/{<id>.glb,<id>.route.json}
	$(BLENDER) -b --factory-startup --python source/maps/atoll_race/scripts/build.py -- --save

map-check: ## 模型地图验收（Blender 侧，只读交付文件）
	$(BLENDER) -b source/maps/atoll_race/atoll_race.blend --python source/maps/atoll_race/scripts/verify.py

scenery: ## 拉取自研赛道的素材（Poly Haven 贴图 + Kenney 模型，CC0）→ assets/scenery/
	$(NODE) tools/fetch_scenery_assets.mjs all
	$(NODE) tools/import_scenery_models.mjs

scenery-models: ## 只从已下载的素材包里重新挑模型（不动网络）
	$(NODE) tools/import_scenery_models.mjs

scenery-bk: ## 把 bk_assets/ 里挑好的 BlendKit 模型导入素材目录（不动网络）
	$(NODE) tools/import_bk_assets.mjs

import: ## 导入资源（首次拉仓库后跑一次）
	$(GODOT) --headless --path . --import

run: ## 启动游戏
	$(GODOT) --path .

test-camera: ## 相机门禁（无头可跑）
	$(GODOT) --headless --fixed-fps 60 --path . -s res://tools/test_camera.gd

test-suspension: ## 悬挂门禁（无头可跑）
	$(GODOT) --headless --fixed-fps 60 --path . -s res://tools/test_suspension.gd

test-paint: ## 车身配色门禁（无头可跑）
	$(GODOT) --headless --fixed-fps 60 --path . -s res://tools/test_paint.gd

test-minimap: ## 小地图投影门禁（无头可跑）
	$(GODOT) --headless --fixed-fps 60 --path . -s res://tools/test_minimap.gd

test-dial: ## 速度表盘门禁（无头可跑）
	$(GODOT) --headless --fixed-fps 60 --path . -s res://tools/test_dial.gd

test-audio: ## 音频门禁（无头可跑）
	$(GODOT) --headless --fixed-fps 60 --path . -s res://tools/test_audio.gd

test-track: ## 赛道模型门禁（路线 / 重建路面 / 检查点，无头可跑）
	$(GODOT) --headless --fixed-fps 60 --path . --script res://tools/test_track.gd

test-map: ## 模型地图门禁（模型加载 / COL_* 碰撞 / 出生点 / 检查点 / 小地图，无头可跑）
	$(GODOT) --headless --fixed-fps 60 --path . -s res://tools/test_model_map.gd

test-track-yaml: ## 赛道编译门禁（YAML 读取器 / 样条 / 编译出来的模型）
	$(NODE) tools/test_track_yaml.mjs

test-editor: ## 地图编辑器门禁（场景能起来 / 各个分类（含横截面、材质）都能改 / 新建地图走完整条流程 / 保存后读回来一样，无头可跑）
	$(GODOT) --headless --fixed-fps 60 --path . --script res://tools/test_editor.gd

test-editor-yaml: ## 地图编辑器数据层门禁（按行改写 / 注释保住 / 撤销重做逐字还原）
	$(GODOT) --headless --fixed-fps 60 --path . --script res://tools/test_editor_yaml.gd

track-stats: ## 赛道的三角面预算：各子系统多少三角、几个 draw call（TRACK=straight_test）
	$(GODOT) --headless --fixed-fps 60 --path . --script res://tools/track_stats.gd -- $(or $(TRACK),straight_test)

preview-track: ## 预览自研赛道：TRACK=alpine_pass MODE=top|eye [S=100] OUT=tools/shots/x.png（要开窗口）
	$(GODOT) --path . --resolution 1600x900 --position $(GUI_POS) --script res://tools/preview_track.gd -- \
		$(or $(TRACK),alpine_pass) $(or $(MODE),top) $(or $(OUT),tools/shots/preview.png) $(or $(S),0)

preview-editor: ## 地图编辑器目视复核（输出 tools/shots/editor_*.png，要开窗口）
	$(GODOT) --path . --resolution 1600x900 --position $(GUI_POS) --fixed-fps 60 --script res://tools/preview_editor.gd

test-chunks: ## 分块剔除门禁（远处的 chunk 关碰撞 / 关阴影、车流在跑，无头可跑）
	$(GODOT) --headless --fixed-fps 60 --path . --script res://tools/test_chunks.gd -- $(or $(TRACK),straight_test)

test-tracks: ## 全赛道批量验证（无头，~5s；要出截图去 docs/testing.md 看窗口跑法）
	$(GODOT) --headless --fixed-fps 60 --path . --script res://tools/verify_tracks.gd

test-auto: ## 端到端测试（必须开窗口；NO_SHOTS=1 跳过截图并关渲染，快 4 倍）
	$(if $(filter 1,$(NO_SHOTS)),env RENFS_TEST_NO_SHOTS=1,) $(GODOT) --path . --resolution 1280x720 --position $(GUI_POS) --fixed-fps 60 $(FAST_AUTO_FLAGS) --script res://tools/auto_test.gd

smoke: ## 实时冒烟测试（统计实际 FPS）
	$(GODOT) --path . --resolution 1280x720 --position $(GUI_POS) --script res://tools/smoke_realtime.gd

bench: ## 动力基准（平直路面全油门，量 0-100 / 0-200 与极速）
	$(GODOT) --headless --fixed-fps 60 --path . -s res://tools/bench_perf.gd

probe: ## 操控手感探针（量化直行噪声 / 转向响应 / 定舵滑梯 / 落地振荡）
	$(GODOT) --headless --fixed-fps 60 --path . -s res://tools/probe_handling.gd

test: ## 跑全部门禁（无截图快速模式，~25s；要看截图单独跑 make test-auto）
	$(MAKE) NO_SHOTS=1 test-camera test-suspension test-paint test-minimap test-dial test-audio test-track test-map test-track-yaml test-tracks test-editor test-editor-yaml track-stats test-chunks test-auto

screenshots: ## 重新生成 README 的交付截图（docs/screenshots/，需开窗口）
	$(GODOT) --path . --resolution 1280x720 --position $(GUI_POS) --fixed-fps 60 --script res://tools/capture_docs.gd

export: ## 导出 Windows 版到 build/（需要本机装好导出模板）
	$(NODE) -e "require('fs').mkdirSync('$(BUILD_DIR)',{recursive:true})"
	$(GODOT) --headless --path . --export-release "Windows Desktop" $(BUILD_DIR)/reNFS.exe

clean: ## 删掉构建产物（不动 generated/ 与 assets/）
	$(NODE) -e "require('fs').rmSync('$(BUILD_DIR)',{recursive:true,force:true})"
