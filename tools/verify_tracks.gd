extends SceneTree
## Batch check for every playable track: loads the map, settles the car on the
## road, drives for a moment and saves a screenshot of the spawn.
##
## 无头可跑（**推荐**）：不渲染，固定帧率下帧跑满，2 条赛道几秒就完（开窗口慢一些）。
##   godot --headless --fixed-fps 60 --path . --script res://tools/verify_tracks.gd
## 要出每赛道的截图就去掉 --headless 开窗口跑（无头下 _shot 自动跳过）：
##   godot --path . --resolution 1280x720 --fixed-fps 60 --script res://tools/verify_tracks.gd

const SHOT_DIR := "res://tools/shots/"

var main: Node
var failed := 0

func _initialize() -> void:
	# 门禁的窗口挪到所有屏幕之外：别在用户面前弹窗（见 window_helper.gd）
	WindowHelper.prepare_for_test()
	_run()

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _shot(name: String) -> void:
	# 无头模式没有渲染帧，frame_post_draw 永远不会触发；窗口被遮挡时也可能等不到。
	# 跳过截图便于快速跑逻辑回归（RENFS_TEST_NO_SHOTS=1 同理）。
	if DisplayServer.get_name() == "headless" or OS.has_environment("RENFS_TEST_NO_SHOTS"):
		return
	## 不能死等 RenderingServer.frame_post_draw：窗口被别的窗口盖住时它可能
	## 永远不触发，整个门禁会挂在这里。多等几帧读纹理就够了。
	for i in 4:
		await process_frame
	var img := get_root().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(SHOT_DIR + name))
	print("[SHOT] ", name)

func _log(msg: String) -> void:
	print("[TRACK] ", msg)

func _check(cond: bool, msg: String) -> void:
	if not cond:
		failed += 1
		_log("FAIL: " + msg)
	else:
		_log("ok: " + msg)

func _wait_driving(max_frames: int = 3000) -> bool:
	var waited := 0
	while waited < max_frames:
		if main.state == 2 and main.session != null and main.session.is_active:
			return true
		await process_frame
		waited += 1
	return false

func _run() -> void:
	await process_frame
	var scene: PackedScene = load("res://scenes/main.tscn")
	main = scene.instantiate()
	get_root().add_child(main)
	await _frames(30)
	await _shot("verify_menu.png")

	for tid in CarSpecs.TRACK_ORDER:
		main._on_start_requested(tid, "gt1")
		var ok := await _wait_driving()
		if not ok:
			_check(false, "%s: session failed to load" % tid)
			main.state = 0
			await _frames(10)
			continue
		var s = main.session
		var v: Vehicle = s.vehicle
		await _frames(150)  # let the suspension settle
		var contacts := v.get_wheel_contact_count()
		var drift: float = v.global_position.distance_to(s.spawn_point)
		_log("%s: spawn=%s pos=%s contacts=%d drift=%.2f" % [tid, str(s.spawn_point.snapped(Vector3(0.1, 0.1, 0.1))), str(v.global_position.snapped(Vector3(0.1, 0.1, 0.1))), contacts, drift])
		_check(contacts >= 3, "%s: wheels rest on the ground (contacts=%d)" % [tid, contacts])
		_check(drift < 4.0, "%s: car stays on the spawn (drift=%.2f m)" % [tid, drift])
		await _shot("verify_%s.png" % tid)

		# 起步倒计时结束（GO）才给驱动输入：倒计时期间油门被锁
		var go_guard := 0
		while not s.racing and go_guard < 600:
			await process_frame
			go_guard += 1

		# Drive forward: the car must accelerate and actually move.
		Input.action_press("throttle")
		await _frames(120)
		var speed := v.speed * 3.6
		var travelled: float = v.global_position.distance_to(s.spawn_point)
		Input.action_release("throttle")
		_log("%s: after 2s throttle speed=%.1f km/h travelled=%.1f m" % [tid, speed, travelled])
		_check(speed > 20.0, "%s: car accelerates (%.1f km/h)" % [tid, speed])
		_check(travelled > 5.0, "%s: car drives away from the spawn (%.1f m)" % [tid, travelled])
		await _shot("verify_%s_drive.png" % tid)

		main._exit_to_menu()
		await _frames(20)

	print("[TRACK] %d failures" % failed)
	quit(1 if failed > 0 else 0)
