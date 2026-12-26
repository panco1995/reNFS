extends SceneTree
## 生成选图页四宫格用的 3 张实机景色截图：assets/maps/<id>/<id>_shot_1..3.png
## （实机画面，1280×720 渲染后缩到 960×540，HUD 收起、车隐藏）。
##
## 必须开窗口跑（headless 没有渲染帧，截不到图）：
##   godot --path . --resolution 1280x720 --fixed-fps 60 --script res://tools/capture_map_art.gd
##   godot --path . --resolution 1280x720 --fixed-fps 60 --script res://tools/capture_map_art.gd -- atoll
##
## 可选参数：`-- <map> [<weather> [<tag>]]` —— 第二个参数指定天气档（不给 = 地图默认档，
## 用来拍 tokyo 的 `day` 白天照），第三个参数是文件名后缀（如 `_day` → `tokyo_shot_day_1.png`，
## 不给时仍是选图页用的 `tokyo_shot_1..3.png`）。
##
## 3 个机位都是「风景照」机位：不追车、不露车，相机按 route.json 中心线自动算出来
## （换地图不用改脚本）：
##   1) 起终点直道：终点前的一段，抬高的侧后方视角 —— 起终点门架 + 维修区大楼 + 沙滩
##   2) 低段：路面最低的一带（atoll = 跨海木栈桥）侧面抬高视角 —— 木栈桥 + 水上屋 + 泻湖
##   3) 最急弯：最急弯外侧抬高视角 —— 弯道红白路缘 + 轮胎墙 + 棕榈
## 选图页把 3 张景色照 + 1 张路线图排成 2×2 四宫格。

const CAR := "gt1"           ## 只为把地图 / 环境 / 天空载进 session；车本身隐藏不拍
const SETTLE_FRAMES := 90
const LOW_BAND := 0.2        ## 路面高度落在「最低点 + 这个值」内的采样算同一段（m）
const SHOT_SIZE := Vector2i(960, 540)
const SPOT_NAMES := ["start_finish", "causeway", "corner"]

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
	if img == null:
		print("[MAPART] FAILED: no frame image for %s" % path)
		return
	if img.get_size() != SHOT_SIZE:
		img.resize(SHOT_SIZE.x, SHOT_SIZE.y, Image.INTERPOLATE_LANCZOS)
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


# ---------------------------------------------------------------- route sampling

## 中心线采样（Godot 轴向）：返回 {pts, cum, total, closed}。闭环把起点接回
## 链尾，这样沿弧长取点时跨终点线也是连续的。
func _route_data(map_id: String) -> Dictionary:
	var route := MapAsset.route(map_id)
	var cl: Array = route.get("centerline", [])
	var pts: Array = []
	for raw in cl:
		var p: Array = raw
		pts.append(Vector3(float(p[0]), float(p[1]), float(p[2])))
	var closed := bool(route.get("closed", false))
	if closed and pts.size() >= 2:
		var a: Vector3 = pts[0]
		var b: Vector3 = pts[pts.size() - 1]
		if Vector2(a.x - b.x, a.z - b.z).length() > 0.05:
			pts.append(a)
		else:
			pts[pts.size() - 1] = a
	var cum := PackedFloat32Array()
	cum.resize(pts.size())
	cum[0] = 0.0
	for i in range(1, pts.size()):
		var prev: Vector3 = pts[i - 1]
		var cur: Vector3 = pts[i]
		cum[i] = cum[i - 1] + Vector2(cur.x - prev.x, cur.z - prev.z).length()
	return {
		"pts": pts,
		"cum": cum,
		"total": cum[pts.size() - 1] if pts.size() > 0 else 0.0,
		"closed": closed,
	}


func _wrap_s(data: Dictionary, s: float) -> float:
	var total: float = data["total"]
	if total <= 0.0:
		return 0.0
	if bool(data["closed"]):
		return fposmod(s, total)
	return clampf(s, 0.0, total)


## 弧长 s 处的中心线位置。
func _point_at(data: Dictionary, s: float) -> Vector3:
	var pts: Array = data["pts"]
	var cum: PackedFloat32Array = data["cum"]
	if pts.size() < 2:
		return Vector3.ZERO
	s = _wrap_s(data, s)
	var lo := 0
	var hi := pts.size() - 1
	while lo + 1 < hi:
		var mid := int((lo + hi) / 2.0)
		if cum[mid] <= s:
			lo = mid
		else:
			hi = mid
	var span := cum[hi] - cum[lo]
	var t := 0.0 if span <= 1e-6 else clampf((s - cum[lo]) / span, 0.0, 1.0)
	var a: Vector3 = pts[lo]
	var b: Vector3 = pts[hi]
	return a.lerp(b, t)


## 弧长 s 处的平面朝向（单位向量，x/z）。
func _dir_at(data: Dictionary, s: float) -> Vector3:
	var p_prev := _point_at(data, s - 5.0)
	var p_next := _point_at(data, s + 5.0)
	var fwd := Vector3(p_next.x - p_prev.x, 0.0, p_next.z - p_prev.z)
	if fwd.length() < 1e-4:
		fwd = Vector3(0.0, 0.0, -1.0)
	return fwd.normalized()


# ---------------------------------------------------------------- camera views

## 3 个风景机位：eye 在中心线 s 处朝右偏 side 米、抬高 height 米，看向 s_look。
## 方向：side 正 = 行车方向右手边（right = (-fwd.z, 0, fwd.x)）。
func _scenic_views(map_id: String) -> Array:
	var data := _route_data(map_id)
	if data.is_empty() or float(data["total"]) <= 10.0:
		return []
	var total: float = data["total"]
	var pts: Array = data["pts"]
	var cum: PackedFloat32Array = data["cum"]
	var n := pts.size()
	var closed := bool(data["closed"])

	# 1) 起终点：终点线前的直道。闭环图以 route.json 的 `start.s`（起终点线的真实里程）
	#    为准 —— atoll / alpine 是 0（等于原来的 total - 45），tokyo 的线在 s = 70 m。
	var line_s := 0.0
	if closed:
		line_s = float(MapAsset.start_spec(map_id).get("s", 0.0))
	var s_start := _wrap_s(data, line_s - 45.0)

	# 2) 低段：路面最低的一带的中点（没有明显低段就用 40% 处）。
	#    开放赛道（悬崖图）没有「跨海低段」，第二个机位改拍最高的那段垭口 —— 崖顶俯瞰海面
	var min_y := INF
	var max_y := -INF
	for p in pts:
		min_y = minf(min_y, (p as Vector3).y)
		max_y = maxf(max_y, (p as Vector3).y)
	var low: Array = []
	var high: Array = []
	for i in n:
		if (pts[i] as Vector3).y <= min_y + LOW_BAND:
			low.append(i)
		if (pts[i] as Vector3).y >= max_y - LOW_BAND:
			high.append(i)
	var low_i := int(n * 0.4)
	if low.size() > 4:
		low_i = int(low[int(low.size() / 2.0)])
	var s_low := float(cum[low_i])
	var high_i := int(n * 0.55)
	if high.size() > 4:
		high_i = int(high[int(high.size() / 2.0)])
	var s_high := float(cum[high_i])

	# 3) 最急弯：跨 ±2 点的转角最大处，并记下转向（决定机位放弯外侧）
	var max_angle := -1.0
	var corner_i := 0
	var corner_cross := 0.0
	for i in n:
		var ia := i - 2
		var ic := i + 2
		if closed:
			ia = posmod(ia, n - 1)
			ic = posmod(ic, n - 1)
		else:
			ia = maxi(ia, 0)
			ic = mini(ic, n - 1)
		var a: Vector3 = pts[ia]
		var b: Vector3 = pts[i]
		var c: Vector3 = pts[ic]
		var v1 := Vector2(b.x - a.x, b.z - a.z)
		var v2 := Vector2(c.x - b.x, c.z - b.z)
		if v1.length_squared() < 1e-6 or v2.length_squared() < 1e-6:
			continue
		var cross := v1.x * v2.y - v1.y * v2.x
		var ang := absf(atan2(cross, v1.x * v2.x + v1.y * v2.y))
		if ang > max_angle:
			max_angle = ang
			corner_i = i
			corner_cross = cross
	var s_corner := float(cum[corner_i])
	# cross > 0 = 右转（朝右侧拐），外侧在左边；反之亦然
	var outside := -1.0 if corner_cross > 0.0 else 1.0

	# 视角参数（s 都是相对机位 / 观看点；数值按上面 3 个路段的风景调）。
	# `side_sign`：机位落在行进方向的哪一侧（+1 右手边 / −1 左手边）—— 最急弯的机位
	# 放在弯外侧，地图级覆盖（art_views）里的 `side` 是「离中心线多少米」，方向仍跟它走。
	var second := {
		"name": SPOT_NAMES[1],
		"eye_s": s_low - 92.0, "side": 26.0, "side_sign": 1.0, "height": 13.0,
		"look_s": s_low + 52.0, "look_height": 1.6, "fov": 46.0,
	}
	# 地图可以在 `TRACKS[<id>]["art_spot2"]` 里指定第二个机位拍哪一段：
	#   ""（缺省）      闭环图拍路面最低段，开放赛道拍最高段（垭口）
	#   "high"          强制拍最高段（tokyo：第 2 张要拍高架首都高速，不是街面低段）
	var spot2 := str(CarSpecs.TRACKS.get(map_id, {}).get("art_spot2", ""))
	if not closed or spot2 == "high":
		# 最高那段（开放赛道 = 垭口 / tokyo = 高架）：机位在弯道外侧抬高
		second = {
			"name": SPOT_NAMES[1],
			"eye_s": s_high - 84.0, "side": 30.0, "side_sign": 1.0, "height": 15.0,
			"look_s": s_high + 44.0, "look_height": 2.0, "fov": 46.0,
		}
	var specs := [
		{
			"name": SPOT_NAMES[0],
			"eye_s": s_start - 58.0, "side": 13.0, "side_sign": 1.0, "height": 7.2,
			"look_s": s_start + 34.0, "look_height": 2.6, "fov": 48.0,
		},
		second,
		{
			"name": SPOT_NAMES[2],
			"eye_s": s_corner - 18.0, "side": 23.0, "side_sign": outside, "height": 9.0,
			"look_s": s_corner + 6.0, "look_height": 1.7, "fov": 50.0,
		},
	]
	# 地图级机位微调：`TRACKS[<id>]["art_views"]` = { 机位名: { side / height / look_height /
	# eye_s / look_s / fov }} —— 按机位名覆盖上面的默认值。城市图（tokyo）楼房贴着赛道
	# （离中心线 9.5 m），默认 13..30 m 的侧向机位会钻进楼里，只能收回路面走廊内。
	var art_views: Variant = CarSpecs.TRACKS.get(map_id, {}).get("art_views", {})
	if art_views is Dictionary:
		for sp in specs:
			var ov: Variant = (art_views as Dictionary).get(str(sp["name"]), {})
			if ov is Dictionary:
				for key in (ov as Dictionary):
					if sp.has(key):
						sp[key] = (ov as Dictionary)[key]
	var views: Array = []
	for sp in specs:
		var eye_s := _wrap_s(data, float(sp["eye_s"]))
		var look_s := _wrap_s(data, float(sp["look_s"]))
		var fwd := _dir_at(data, eye_s)
		var right := Vector3(-fwd.z, 0.0, fwd.x)
		var side := float(sp["side"]) * float(sp.get("side_sign", 1.0))
		var eye := _point_at(data, eye_s) + right * side + Vector3.UP * float(sp["height"])
		var target := _point_at(data, look_s) + Vector3.UP * float(sp["look_height"])
		views.append({
			"name": sp["name"],
			"eye": eye,
			"target": target,
			"fov": float(sp["fov"]),
			"eye_s": eye_s,
		})
	return views


# ---------------------------------------------------------------- run

func _run() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var map_id := str(args[0]) if args.size() > 0 else "atoll"
	var weather_id := str(args[1]) if args.size() > 1 else ""
	var tag := str(args[2]) if args.size() > 2 else ""
	var scene: PackedScene = load("res://scenes/main.tscn")
	if scene == null:
		print("[MAPART] FAILED: cannot load main scene")
		quit(1)
		return
	main = scene.instantiate()
	get_root().add_child(main)
	await _frames(40)

	main._on_start_requested(map_id, CAR, weather_id)
	if not await _wait_driving():
		print("[MAPART] FAILED: session did not start")
		quit(1)
		return
	# 天气档的下雨是每局掷骰的（night / sunset 等有 30–35% 概率下）：选图页的景色照要
	# 可重现，掷中雨就重开一局（最多 4 次），拍到干天那一版。
	for _try in 4:
		if main.session.rain <= 0.0:
			break
		await main._start_session(map_id, CAR, weather_id)
		if not await _wait_driving():
			break
	main.hud.visible = false
	# 跳过起步倒计时并把灯全灭：实景照里不要留下倒计时灯的亮灭状态（截图时机不同颜色会不一样）
	main.session.skip_countdown()
	await _frames(SETTLE_FRAMES)

	# 景色照不露车：把车（连同轮组 / 车灯）藏起来
	if main.session.vehicle != null:
		main.session.vehicle.visible = false

	var views := _scenic_views(map_id)
	if views.is_empty():
		print("[MAPART] FAILED: no route data for %s" % map_id)
		quit(1)
		return

	# 自由机位：新建一台相机放在 session 里，不挂追尾视角
	var cam := Camera3D.new()
	cam.name = "ScenicCamera"
	cam.near = 0.1
	cam.far = 9000.0
	main.session.add_child(cam)
	await process_frame

	for i in views.size():
		var v: Dictionary = views[i]
		cam.fov = float(v["fov"])
		cam.look_at_from_position(v["eye"], v["target"], Vector3.UP)
		cam.current = true
		await _frames(8)
		print("[MAPART] view %d/%d %s eye_s=%.1f m" % [
			i + 1, views.size(), str(v["name"]), float(v["eye_s"])])
		print("[MAPART] %s eye=%s target=%s fov=%.0f" % [str(v["name"]), str(v["eye"]), str(v["target"]), float(v["fov"])])
		await _shot("res://assets/maps/%s/%s_shot%s_%d.png" % [map_id, map_id, tag, i + 1])
	quit(0)
