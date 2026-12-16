extends SceneTree
## Real-time smoke test (no --fixed-fps): boots main.tscn, drives for
## ~6 real seconds and reports average FPS plus speed. Saves a screenshot.
## Usage: godot --path . --resolution 1280x720 --script res://tools/smoke_realtime.gd
##
## 赛道默认 autobahn（白天）。换赛道：RENFS_SMOKE_TRACK=alps
## （alps 是夜赛道，车灯全开 —— 用来量夜间渲染的开销）。

func _initialize() -> void:
	# 门禁的窗口挪到所有屏幕之外：别在用户面前弹窗（见 window_helper.gd）
	WindowHelper.hide_offscreen()
	_run()

func _wait_driving(main, max_ms: int) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < max_ms:
		if main.state == 2 and main.session != null and main.session.is_active:
			return true
		await process_frame
	return false

func _run() -> void:
	await process_frame
	var main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_root().add_child(main)
	for i in 20:
		await process_frame
	var t_load := Time.get_ticks_msec()
	var track := OS.get_environment("RENFS_SMOKE_TRACK")
	if track == "":
		track = "autobahn"
	main._on_start_requested(track, "gt1")
	var ok: bool = await _wait_driving(main, 60000)
	print("[SMOKE] track=%s load ok=%s in %d ms" % [track, str(ok), Time.get_ticks_msec() - t_load])
	if not ok:
		quit(1)
		return
	var s = main.session
	var v: Vehicle = s.vehicle
	var settle_frames := 0
	var t_settle := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t_settle < 1500:
		await process_frame
		settle_frames += 1
	print("[SMOKE] settle frames=%d contacts=%d dist=%.2f gear=%d" % [settle_frames, v.get_wheel_contact_count(), v.global_position.distance_to(s.spawn_point), v.current_gear])

	Input.action_press("throttle")
	var frames := 0
	var t0 := Time.get_ticks_msec()
	var worst_ms := 0.0
	var last_t := t0
	while Time.get_ticks_msec() - t0 < 6000:
		await process_frame
		var now := Time.get_ticks_msec()
		var dt := float(now - last_t)
		last_t = now
		if dt > worst_ms:
			worst_ms = dt
		frames += 1
	Input.action_release("throttle")
	var total := float(Time.get_ticks_msec() - t0)
	var avg_fps := float(frames) / (total / 1000.0)
	print("[SMOKE] drive 6s: frames=%d avg_fps=%.1f worst_frame=%.1fms speed=%.1f km/h gear=%d rpm=%.0f pos=%s" % [frames, avg_fps, worst_ms, v.speed * 3.6, v.current_gear, v.motor_rpm, str(v.global_position.snapped(Vector3(0.1, 0.1, 0.1)))])
	## 窗口被别的窗口盖住时 frame_post_draw 可能永远不触发，别死等。
	for i in 4:
		await process_frame
	get_root().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://tools/shots/smoke_realtime.png"))
	print("[SMOKE] shot smoke_realtime.png")
	print("[SMOKE] RESULT: " + ("OK" if v.speed * 3.6 > 60.0 and avg_fps > 30.0 else "CHECK"))
	quit(0)
