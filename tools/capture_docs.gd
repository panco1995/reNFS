extends SceneTree
## 重新生成 README 用的交付截图（docs/screenshots/）。
##
## 主菜单 + 一张追尾视角的游戏内画面（ALPINE PASS · 911 GT1）+ 一张车内视角，均为实机截取。
## 改完 UI 或车模后跑一次即可让 README 的图跟上代码。
##
## 用法：godot --path . --resolution 1280x720 --fixed-fps 60 --script res://tools/capture_docs.gd
## （必须开窗口：headless 模式下没有渲染帧，截不到图。）
##
## 只重拍主菜单（改了菜单项时用，省得把游戏内那两张也重拍一遍）：
##   godot --path . --resolution 1280x720 --fixed-fps 60 --script res://tools/capture_docs.gd -- menu

const OUT_DIR := "res://docs/screenshots/"
const TRACK := "alpine_pass"
const CAR := "gt1"
const DRIVE_FRAMES := 150 # 开一段油门，让画面停在赛道上而不是起点
const COCKPIT_CAR := "996"    # 车内视角用 996：仪表台层次最清楚

var main: Node


func _initialize() -> void:
	# 门禁的窗口挪到所有屏幕之外：别在用户面前弹窗（见 window_helper.gd）
	WindowHelper.hide_offscreen()
	# README 的截图固定英文（跟截图新鲜时的界面一致），不随本机系统地区变
	I18n.force("en")
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(file_name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var img := get_root().get_texture().get_image()
	var path := ProjectSettings.globalize_path(OUT_DIR + file_name)
	var err := img.save_png(path)
	print("[DOC] %s -> %s (%dx%d)" % [
		"ok" if err == OK else "FAILED", path, img.get_width(), img.get_height()])


func _wait_driving(max_frames: int = 1500) -> bool:
	var waited := 0
	while waited < max_frames:
		if main.state == 2 and main.session != null and main.session.is_active:
			return true
		await process_frame
		waited += 1
	return false


func _run() -> void:
	await process_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var scene: PackedScene = load("res://scenes/main.tscn")
	if scene == null:
		print("[DOC] FAILED: cannot load main scene")
		quit(1)
		return
	main = scene.instantiate()
	get_root().add_child(main)
	await _frames(60) # 等菜单入场动画与缩略图贴图就位
	await _shot("menu.png")

	# 只拍菜单就到此为止（改了菜单项的时候用）
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and str(args[0]) == "menu":
		print("[DOC] menu only")
		quit(0)
		return

	main._on_start_requested(TRACK, CAR)
	if not await _wait_driving():
		print("[DOC] FAILED: session did not start")
		quit(1)
		return
	await _frames(30)
	# 视角写死：截图不能跟着玩家上次用的视角变（设置里存的是「上次用的视角」）
	var cam: CameraRig = main.session.camera
	for i in CameraRig.VIEWS.size():
		if str(CameraRig.VIEWS[i]["id"]) == "close":
			cam.set_view(i)
	await _frames(60)
	Input.action_press("throttle")
	await _frames(DRIVE_FRAMES)
	Input.action_release("throttle")
	await _frames(10)
	await _shot("gameplay.png")

	# --- 车内视角：单独开一局，切到 cockpit 视角再截一张 ---
	main._exit_to_menu()
	await _frames(30)
	main._on_start_requested(TRACK, COCKPIT_CAR)
	if not await _wait_driving():
		print("[DOC] FAILED: cockpit session did not start")
		quit(1)
		return
	# 注意：上一局的相机已经被释放，这里要重新取当前这局的
	var cam2: CameraRig = main.session.camera
	for i in CameraRig.VIEWS.size():
		if str(CameraRig.VIEWS[i]["id"]) == "cockpit":
			cam2.set_view(i)
	await _frames(60)
	Input.action_press("throttle")
	await _frames(DRIVE_FRAMES)
	Input.action_release("throttle")
	await _frames(10)
	await _shot("cockpit.png")
	quit(0)
