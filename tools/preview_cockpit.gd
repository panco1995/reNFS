extends SceneTree
## 车内视角目视复核：方向盘转不转、仪表指针动不动、内饰取景对不对。
##
## 门禁（tools/test_camera.gd）量的是数字（机位在不在驾驶位、方向盘转角对不对），
## 这个工具出的是眼睛能看的图：每辆车拍三张 —— 静止、打左舵、打右舵。
##
## 用法：godot --path . --resolution 1280x720 --fixed-fps 60 -s res://tools/preview_cockpit.gd
##       （可加 -- <car|all>；默认 all）
##       必须开窗口：headless 模式下没有渲染帧，截不到图。
## 输出：tools/shots/cockpit_<car>_{idle,left,right}.png

const OUT_DIR := "res://tools/shots/"
const TRACK := "autobahn"

var main: Node
var _cars: Array[String] = []


func _initialize() -> void:
	# 门禁的窗口挪到所有屏幕之外：别在用户面前弹窗（见 window_helper.gd）
	WindowHelper.hide_offscreen()
	I18n.force("en")
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var img := get_root().get_texture().get_image()
	var path := ProjectSettings.globalize_path(OUT_DIR + name)
	var err := img.save_png(path)
	print("[COCKPIT] %s -> %s" % ["ok" if err == OK else "FAILED", path])


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var wanted := "all"
	for a in args:
		if not a.begins_with("-"):
			wanted = a
			break
	if wanted == "all":
		# assign() 而不是 duplicate()：CAR_ORDER 是无类型数组常量，
		# duplicate() 出来还是无类型 Array，赋给 Array[String] 会报
		# 「Trying to assign an array of type Array to a variable of type Array[String]」，
		# 脚本当场中断、进程还不退出 —— 看起来就像「跑半天没动静」。
		_cars.assign(CarSpecs.CAR_ORDER)
	else:
		_cars = [wanted]

	var scene: PackedScene = load("res://scenes/main.tscn")
	if scene == null:
		print("[COCKPIT] 无法加载主场景")
		quit(1)
		return
	main = scene.instantiate()
	get_root().add_child(main)
	await _frames(40)

	var idx := 0
	for i in CameraRig.VIEWS.size():
		if str(CameraRig.VIEWS[i]["id"]) == "cockpit":
			idx = i

	for cid: String in _cars:
		main._on_start_requested(TRACK, cid)
		var waited := 0
		while waited < 1500:
			if main.state == 2 and main.session != null and main.session.is_active:
				break
			await process_frame
			waited += 1
		if main.session == null:
			print("[COCKPIT] %s 会话没起来" % cid)
			continue
		main.session.camera.set_view(idx)
		await _frames(90)
		var eye: Vector3 = main.session.interior.driver_eye()
		var jspec := InteriorCamera.spec(cid)
		var jeye: Vector3 = jspec.get("eye", Vector3.ZERO)
		print("[COCKPIT] %s 眼点 %s（JSON %s）轮心 %s" % [
			cid, str(eye), str(jeye), str(main.session.interior.wheel_center())])
		await _shot("cockpit_%s_idle.png" % cid)

		Input.action_press("steer_left")
		await _frames(40)
		await _shot("cockpit_%s_left.png" % cid)
		Input.action_release("steer_left")
		await _frames(30)

		Input.action_press("steer_right")
		await _frames(40)
		await _shot("cockpit_%s_right.png" % cid)
		Input.action_release("steer_right")
		await _frames(20)

		main._exit_to_menu()
		await _frames(30)

	quit(0)
