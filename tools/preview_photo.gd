extends SceneTree
## 拍照模式目视复核：相机真的脱离车了吗？HUD 是不是换成了操作提示条？
##
## 门禁（tools/test_camera.gd）量的是数字（机位跟不跟车、俯仰限没限住），
## 这个工具出的是眼睛能看的图：
##   photo_hud.png    进拍照模式那一瞬（提示条在、小地图与速度表收起来了）
##   photo_orbit.png  相机绕到车外侧，回头拍这台车
##   photo_top.png    相机升到车顶上方俯拍（俯仰能压下去）
##   photo_clean.png  按 U 藏掉整个 HUD 之后的干净画面
##   photo_back.png   退出拍照模式，回到车上的视角
##
## 用法：godot --path . --resolution 1280x720 --fixed-fps 60 -s res://tools/preview_photo.gd
##       （可加 -- <en|zh_CN|ja>，默认 en；非英文会加语言后缀）
##       必须开窗口：headless 模式下没有渲染帧，截不到图。
## 输出：tools/shots/photo_*.png

const OUT_DIR := "res://tools/shots/"
const TRACK := "alpine_pass"
const CAR := "gt1"

var main: Node
var _lang := "en"


func _initialize() -> void:
	# 门禁的窗口挪到所有屏幕之外：别在用户面前弹窗（见 window_helper.gd）
	WindowHelper.hide_offscreen()
	for a in OS.get_cmdline_user_args():
		if a in ["en", "zh_CN", "ja"]:
			_lang = a
	I18n.force(_lang)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var img := get_root().get_texture().get_image()
	var prefix := "photo" if _lang == "en" else "photo_%s" % _lang
	var path := ProjectSettings.globalize_path(OUT_DIR + "%s_%s.png" % [prefix, name])
	var err := img.save_png(path)
	print("[PHOTO] %s -> %s" % ["ok" if err == OK else "FAILED", path])


## 把自由相机摆到某个位置，并让它看向一个点。
##
## 朝向用的是 CameraRig 自己的约定：yaw = atan2(-x, -z)、pitch 抬头为正，
## 跟 set_photo_mode() 反推视线方向用的是同一套。
func _aim_photo(cam: CameraRig, from: Vector3, look_at: Vector3) -> void:
	var dir := (look_at - from).normalized()
	cam._photo_pos = from
	cam._photo_yaw = atan2(-dir.x, -dir.z)
	cam._photo_pitch = asin(clampf(dir.y, -1.0, 1.0))
	cam._photo_vel = Vector3.ZERO


func _run() -> void:
	var scene: PackedScene = load("res://scenes/main.tscn")
	if scene == null:
		print("[PHOTO] 无法加载主场景")
		quit(1)
		return
	main = scene.instantiate()
	get_root().add_child(main)
	await _frames(40)

	main._on_start_requested(TRACK, CAR)
	var waited := 0
	while waited < 1500:
		if main.state == 2 and main.session != null and main.session.is_active:
			break
		await process_frame
		waited += 1
	if main.session == null:
		print("[PHOTO] 会话没起来")
		quit(1)
		return

	var cam: CameraRig = main.session.camera
	var car: Node3D = main.session.vehicle
	await _frames(90)

	# --- 进拍照模式：HUD 换提示条 ---
	main.session.toggle_photo_mode()
	await _frames(6)
	await _shot("hud")

	# --- 相机绕到车外侧回头拍 ---
	_aim_photo(cam, car.global_position + Vector3(4.2, 1.6, 5.4),
		car.global_position + Vector3.UP * 0.7)
	await _frames(4)
	await _shot("orbit")

	# --- 相机升到车顶上方俯拍 ---
	_aim_photo(cam, car.global_position + Vector3(0.5, 14.0, 6.0),
		car.global_position + Vector3.UP * 0.5)
	await _frames(4)
	await _shot("top")

	# --- 按 U 藏掉整个 HUD：一张干净画面 ---
	_aim_photo(cam, car.global_position + Vector3(4.2, 1.6, 5.4),
		car.global_position + Vector3.UP * 0.7)
	main.session.toggle_hud()
	await _frames(6)
	await _shot("clean")
	main.session.toggle_hud()
	await _frames(4)

	# --- 退出拍照模式：回到车上的视角，HUD 复原 ---
	main.session.toggle_photo_mode()
	await _frames(40)
	await _shot("back")

	quit(0)
