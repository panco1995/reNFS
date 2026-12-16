extends SceneTree
## 车灯目视验证：夜赛道默认开灯、远光 / 近光 / 关三档。
##
## 这不是门禁（判断逻辑在 tools/test_lights.gd 里断言），这里是**看图**用的：
## 跑一遍把各档位截下来，肉眼确认光斑落在车前而不是天上。
##
## 用法（窗口会挪到屏幕外，不会在用户面前弹出来）：
##   godot --path . --resolution 1280x720 --position 20000,20000 \
##         --fixed-fps 60 --script res://tools/verify_lights.gd
##
## 截图写到 /tmp/light_*.png。
##
## ⚠️ 跑之前会把设置路径指到临时文件上 —— 玩家真正的 settings.cfg 一格都不动
## （见 GameSettings.path_override）。测完删掉临时文件。

const TMP_CFG := "user://_verify_lights.cfg"

var main: Node
var failed := 0

func _initialize() -> void:
	WindowHelper.hide_offscreen()
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(path: String) -> void:
	await _frames(6)
	var img := get_root().get_texture().get_image()
	img.save_png(path)
	print("[SHOT] ", path)


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("[VERIFY] ok: ", msg)
	else:
		failed += 1
		print("[VERIFY] FAIL: ", msg)


## 把画面上的提示条藏掉 —— 截图里不该有「已重置到出发点」「视角：远景追尾」。
func _hide_toast() -> void:
	var hud = main.hud
	if hud == null:
		return
	if hud._toast_tween != null and hud._toast_tween.is_valid():
		hud._toast_tween.kill()
	if hud.toast_panel != null:
		hud.toast_panel.modulate.a = 0.0


## 开一条赛道，等它开赛。
func _start(track_id: String) -> void:
	main._on_start_requested(track_id, "gt1")
	var waited := 0
	while waited < 3000:
		if main.state == 2 and main.session != null and main.session.is_active:
			return
		await process_frame
		waited += 1


## 把车复位到出发点，并把复位提示藏掉。
##
## alps 是个 250 m 落差的陡坡，车放出来就会自己溜车；不复位的话溜到一半
## 手刹一拉直接飞出赛道，截出来的是翻滚中的车，根本没法看灯。
func _reset_and_settle() -> void:
	main.session.reset_car()
	await _frames(6)
	_hide_toast()
	# 视角归位：鼠标视角关着，但偏转量可能是之前攒下来的。
	main.session.camera._look_yaw = 0.0
	await _frames(6)


func _run() -> void:
	# 设置走临时文件：玩家存档不碰。
	GameSettings.path_override = TMP_CFG
	RenderSettings.set_value(RenderSettings.Opt.HEADLIGHTS, 0)  # 0 = 自动
	# 鼠标视角关掉（ENABLED 的值 0 = 开、1 = 关）：窗口挪到屏幕外之后鼠标
	# 位移是乱的，相机会被鼠标带着绕车转一大圈（实测 look_yaw 能转到 145°，
	# 镜头绕到车头正面去），截图就没法看了。设置同样写在临时文件里。
	LookSettings.set_value(LookSettings.Opt.ENABLED, 1)

	await process_frame
	var scene: PackedScene = load("res://scenes/main.tscn")
	main = scene.instantiate()
	get_root().add_child(main)
	await _frames(30)

	# ---------------- 白天赛道：自动档不该开灯
	await _start("autobahn")
	await _frames(30)
	var s = main.session
	var lights: CarLights = s.car_lights
	var head: SpotLight3D = lights.get_node("HeadLightL")
	print("[DAY] is_night=", s.is_night, " mode=", lights.mode)
	_check(not s.is_night, "autobahn 不是夜赛道")
	_check(lights.mode == CarLights.MODE_OFF, "白天赛道自动档 → 关灯")
	_check(not head.visible, "白天赛道大灯是隐藏的")
	await _reset_and_settle()
	await _shot("/tmp/light_day_off.png")

	# ---------------- 换到夜赛道
	await main._exit_to_menu()
	await _frames(10)
	await _start("alps")
	await _frames(30)
	s = main.session
	lights = s.car_lights
	head = lights.get_node("HeadLightL")
	print("[NIGHT] is_night=", s.is_night, " mode=", lights.mode, " (LOW=", CarLights.MODE_LOW, ")")
	_check(s.is_night, "alps 是夜赛道")
	_check(lights.mode == CarLights.MODE_LOW, "夜赛道自动档 → 近光")
	_check(head.visible and is_equal_approx(head.light_energy, CarLights.LOW_ENERGY),
		"近光灯是亮的，能量 = LOW_ENERGY")
	await _reset_and_settle()
	print("[CAM] car pos=", str(s.vehicle.global_position.snapped(Vector3(0.1, 0.1, 0.1))),
		" fwd=", str((-s.vehicle.global_transform.basis.z).snapped(Vector3(0.01, 0.01, 0.01))),
		" cam=", str(s.camera.global_position.snapped(Vector3(0.1, 0.1, 0.1))),
		" look_yaw=", s.camera._look_yaw, " view=", s.camera.view)
	await _shot("/tmp/light_night_low.png")

	# ---------------- 暂停菜单：车灯那一行
	main._pause()
	await _frames(12)
	_check(main.pause_ui.visible, "暂停菜单打开了")
	print("[MENU] 车灯行显示 = ", RenderSettings.headlight_label(true))
	await _shot("/tmp/light_pause_menu.png")
	main._resume()
	await _frames(8)

	# ---------------- 远光
	lights.set_mode(CarLights.MODE_HIGH)
	await _frames(4)
	print("[HIGH] energy=", head.light_energy, " angle=", head.spot_angle,
		" range=", head.spot_range)
	_check(is_equal_approx(head.light_energy, CarLights.HIGH_ENERGY), "远光能量正确")
	_check(is_equal_approx(head.spot_angle, CarLights.HIGH_ANGLE), "远光角度正确")
	await _shot("/tmp/light_night_high.png")

	# ---------------- 关灯
	await _reset_and_settle()
	lights.set_mode(CarLights.MODE_OFF)
	await _frames(4)
	print("[OFF] energy=", head.light_energy, " visible=", head.visible)
	_check(is_equal_approx(head.light_energy, 0.0) and not head.visible, "关灯后大灯不亮")
	await _shot("/tmp/light_night_off.png")

	# ---------------- 清理
	GameSettings.path_override = ""
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP_CFG))
	print("[VERIFY] %d failures" % failed)
	quit(1 if failed > 0 else 0)
