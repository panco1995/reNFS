extends SceneTree
## 目视复核：落地压缩到底时，轮胎是不是被压扁、胎顶有没有插进翼子板。
##
## 门禁（tools/test_suspension.gd）量的是数字，这个工具出的是眼睛能看的图：
## 把车从 2.5 m 高处摔下来，在前轮压缩最深的几帧从侧面拍下来，对照静止姿态
## 看胎壁压缩与轮拱的关系。
##
## 用法：godot --path . --resolution 1280x720 --fixed-fps 60 -s res://tools/preview_squash.gd
## （必须开窗口：headless 模式下没有渲染帧，截不到图。）
## 输出：tools/shots/squash_gt1_rest.png + squash_gt1_land_*.png

const OUT_DIR := "res://tools/shots/"
const TRACK := "alpine_pass"
const CAR := "gt1"
const DROP_HEIGHT := 2.5

var main: Node
var cam: Camera3D
var _printed := false
var s


func _initialize() -> void:
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(file_name: String) -> void:
	## 不能死等 RenderingServer.frame_post_draw：窗口被别的窗口盖住时它可能
	## 永远不触发（verify_tracks 也会栽在这）。多等几帧读纹理就够了。
	for i in 4:
		await process_frame
	var img := get_root().get_texture().get_image()
	var path := ProjectSettings.globalize_path(OUT_DIR + file_name)
	var err := img.save_png(path)
	print("[SQUASH] %s -> %s (%dx%d)" % [
		"ok" if err == OK else "FAILED", path, img.get_width(), img.get_height()])


func _wait_driving(max_frames: int = 1500) -> bool:
	var waited := 0
	while waited < max_frames:
		if main.state == 2 and main.session != null and main.session.is_active:
			return true
		await process_frame
		waited += 1
	return false


## 整车侧视：能同时看清「胎顶 vs 翼子板」和「胎底 vs 地面」。
func _look_at_wheel(v: Vehicle, wheel: Wheel, side: float) -> void:
	## 引擎盖视角会隐藏车身和轮子，这里要看得见就强制显示。
	if s.body_mi:
		s.body_mi.visible = true
	for wm in s.wheel_meshes:
		wm.visible = true
	var body := v.global_position
	var target := body + Vector3(0.0, 0.45, 0.0)
	var pos := body + Vector3(side * 4.2, 0.75, 0.6)
	var aim := Transform3D().looking_at(target - pos, Vector3.UP)
	cam.global_transform = Transform3D(aim.basis, pos)
	if _printed:
		return
	_printed = true
	print("[SQUASH] 相机 %s → 目标 %s" % [pos, target])
	print("[SQUASH] 车身可见=%s 轮子可见=%s 车体=%s" % [
		s.body_mi.visible if s.body_mi else "null",
		s.wheel_meshes[0].visible if s.wheel_meshes.size() > 0 else "none",
		body])
	await process_frame
	print("[SQUASH] 车投影到屏幕: %s" % cam.unproject_position(body))


func _run() -> void:
	await process_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var scene: PackedScene = load("res://scenes/main.tscn")
	main = scene.instantiate()
	get_root().add_child(main)
	await _frames(40)

	main._on_start_requested(TRACK, CAR)
	if not await _wait_driving():
		print("[SQUASH] FAILED: session did not start")
		quit(1)
		return
	s = main.session
	var v: Vehicle = s.vehicle
	await _frames(120)

	# 自带相机，盯住前轮
	cam = Camera3D.new()
	get_root().add_child(cam)
	cam.fov = 45.0
	cam.current = true
	if s.camera:
		s.camera.current = false
		s.camera.set_process(false)
	await _frames(2)

	var front := v.front_left_wheel as Wheel
	_look_at_wheel(v, front, -1.0)
	await _frames(2)
	await _shot("squash_gt1_rest.png")
	print("[SQUASH] 静止: 胎壁压缩 %.1f mm" % (front.tire_deflection * 1000.0))

	# 摔下去，在前轮压得最深的那一刻截图
	var xform := v.global_transform
	xform.origin.y += DROP_HEIGHT
	PhysicsServer3D.body_set_state(v.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, xform)
	v.global_transform = xform
	v.linear_velocity = Vector3.ZERO
	v.angular_velocity = Vector3.ZERO
	v.previous_global_position = v.global_position
	for w in v.wheel_array:
		var wheel := w as Wheel
		wheel.previous_global_position = wheel.global_position
		wheel.previous_velocity = Vector3.ZERO
		wheel.local_velocity = Vector3.ZERO
		wheel.previous_compression = 0.0

	var best := 0.0
	var shots := 0
	for i in 240:
		await process_frame
		_look_at_wheel(v, front, -1.0)
		if front.tire_deflection > best + 0.002:
			best = front.tire_deflection
			if front.tire_deflection > 0.005 and shots < 4:
				shots += 1
				await _shot("squash_gt1_land_%d.png" % shots)
				print("[SQUASH] 落地压缩 %.1f mm, 胎壁压缩 %.1f mm" % [
					front.current_compression, front.tire_deflection * 1000.0])
	print("[SQUASH] 最大胎壁压缩 %.1f mm, 截图 %d 张" % [best * 1000.0, shots])
	quit(0)
