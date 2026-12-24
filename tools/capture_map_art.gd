extends SceneTree
## 生成选图页用的大截图：assets/maps/<id>/<id>_shot.png（实机画面，1280×720，HUD 收起）。
##
## 必须开窗口跑（headless 没有渲染帧，截不到图）：
##   godot --path . --resolution 1280x720 --fixed-fps 60 --script res://tools/capture_map_art.gd
##   godot --path . --resolution 1280x720 --fixed-fps 60 --script res://tools/capture_map_art.gd -- atoll_race
##
## 机位：把车放到 route.json 中心线上最有代表性的一段 —— 路面最低的那一段
## （环礁赛道 = 跨海木栈桥，两侧是泻湖和水上屋）；没有明显低段就取路线 40% 处。
## 用远景追尾视角开一小段油门截一张，选图页把它按 616×296 居中裁切当「大截图」。

const CAR := "gt1"
const SETTLE_FRAMES := 90
const LOW_BAND := 0.2  ## 路面高度落在「最低点 + 这个值」内的采样算同一段（m）

var main: Node


func _initialize() -> void:
	WindowHelper.hide_offscreen()
	I18n.force("en")
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(path: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var img := get_root().get_texture().get_image()
	var abs_path := ProjectSettings.globalize_path(path)
	var err := img.save_png(abs_path)
	print("[MAPART] %s -> %s (%dx%d)" % [
		"ok" if err == OK else "FAILED", abs_path, img.get_width(), img.get_height()])


func _wait_driving(max_frames: int = 1500) -> bool:
	var waited := 0
	while waited < max_frames:
		if main.state == 2 and main.session != null and main.session.is_active:
			return true
		await process_frame
		waited += 1
	return false


## 截图表用的位置：中心线上「最低那一段」的中点；没有低段就取 40% 处。
## 返回 {"pos": Vector3, "fwd": Vector3}；路线数据缺失时返回空字典。
func _scenic_spot(map_id: String) -> Dictionary:
	var route := MapAsset.route(map_id)
	var cl: Array = route.get("centerline", [])
	if cl.size() < 4:
		return {}
	var min_y := INF
	for raw in cl:
		min_y = minf(min_y, float((raw as Array)[1]))
	var low: Array = []
	for i in cl.size():
		if float((cl[i] as Array)[1]) <= min_y + LOW_BAND:
			low.append(i)
	var idx := int(cl.size() * 0.4)
	if low.size() > 4:
		idx = int(low[low.size() / 2])
	var p: Array = cl[idx]
	var prev: Array = cl[maxi(idx - 1, 0)]
	var next: Array = cl[mini(idx + 1, cl.size() - 1)]
	var fwd := Vector3(float(next[0]) - float(prev[0]), 0.0,
		float(next[2]) - float(prev[2])).normalized()
	return {
		"pos": Vector3(float(p[0]), float(p[1]), float(p[2])) + Vector3(0.0, 0.25, 0.0),
		"fwd": fwd,
	}


func _run() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var map_id := str(args[0]) if args.size() > 0 else "atoll_race"
	var scene: PackedScene = load("res://scenes/main.tscn")
	if scene == null:
		print("[MAPART] FAILED: cannot load main scene")
		quit(1)
		return
	main = scene.instantiate()
	get_root().add_child(main)
	await _frames(40)

	main._on_start_requested(map_id, CAR)
	if not await _wait_driving():
		print("[MAPART] FAILED: session did not start")
		quit(1)
		return
	main.hud.visible = false
	await _frames(SETTLE_FRAMES)

	var cam: CameraRig = main.session.camera
	var spot := _scenic_spot(map_id)
	if not spot.is_empty():
		var fwd: Vector3 = spot.fwd
		var xf := Transform3D(Basis(Vector3.UP, atan2(-fwd.x, -fwd.z)), spot.pos)
		main.session.place_car(xf)
		main.session.place_car(xf)
		# 远档追尾：能看到更多赛道两侧（桥、泻湖、树）
		for i in CameraRig.VIEWS.size():
			if str(CameraRig.VIEWS[i]["id"]) == "far":
				cam.set_view(i)
		await _frames(40)
		Input.action_press("throttle")
		await _frames(55)
		Input.action_release("throttle")
		await _frames(6)

	await _shot("res://assets/maps/%s/%s_shot.png" % [map_id, map_id])
	quit(0)
