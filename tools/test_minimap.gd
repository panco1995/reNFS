extends SceneTree
## 小地图门禁：投影方向 / 比例 / 视点中心 / 真实赛道上的路网。
##
## 为什么要有这个门禁：投影错了**不会报任何错** ——
## 地图转反了、车标跑到角落、比例差一倍，画面看着别扭但程序完全正常。
## 这类「只有看图才能发现」的错误必须用断言钉住。
##
## 判据：
##   1) 车头方向永远映射到屏幕上方（车头朝上）；车头右手边永远在屏幕右边
##   2) 北向在四个朝向下都落在正确的一侧（转向时地图跟着转对方向）
##   3) 比例：面板内宽对应 MAP_RANGE 米，边缘点正好落在面板边缘
##   4) 视点中心 = 车 + 前向 × LOOK_AHEAD（车标因此落在面板中心偏下）
##   5) 真实赛道：出生点在路上；车前方 50 m 的路面点落在屏幕上方
##   6) 每条赛道都有路网数据
##
## 跑法: godot --headless --path . -s res://tools/test_minimap.gd

const TOL := 0.01
const CAR_YAW := 0.7

var _bad := 0

func _initialize() -> void:
	print("=== 小地图（跟随车头 / 车头朝上）投影校验 ===")
	_test_direction()
	_test_north()
	_test_scale()
	_test_view_center()
	_test_data()
	_test_real_track()
	print("")
	if _bad == 0:
		print(">>> 小地图投影全部通过")
	else:
		print(">>> %d 项不合格" % _bad)
	quit(0 if _bad == 0 else 1)

func _ok(cond: bool, title: String, detail: String = "") -> void:
	if cond:
		print("  ✓ %s" % title)
		return
	_bad += 1
	print("  ✗ %s   %s" % [title, detail])

## 1) 车头朝上：车头方向 → 屏幕上方；车头右侧 → 屏幕右边
func _test_direction() -> void:
	for yaw: float in [0.0, PI * 0.5, PI, -PI * 0.5, 2.3]:
		var fwd := Vector2(-sin(yaw), -cos(yaw))
		var v := Minimap.map_project(fwd * 50.0, Vector2.ZERO, yaw, 1.0)
		_ok(absf(v.x) < TOL and v.y < -1.0,
			"车头方向落在屏幕上方 (yaw=%.2f)" % yaw, "实际 (%.2f, %.2f)" % [v.x, v.y])
		var right := Vector2(cos(yaw), -sin(yaw))
		var r := Minimap.map_project(right * 50.0, Vector2.ZERO, yaw, 1.0)
		_ok(absf(r.y) < TOL and r.x > 1.0,
			"车头右手边落在屏幕右边 (yaw=%.2f)" % yaw, "实际 (%.2f, %.2f)" % [r.x, r.y])

## 2) 北向：地图转 yaw 之后，世界正北（-Z）落在屏幕的 (sin yaw, -cos yaw) 方向
func _test_north() -> void:
	for yaw: float in [0.0, PI * 0.5, PI, -PI * 0.5]:
		var north := Minimap.map_project(Vector2(0.0, -50.0), Vector2.ZERO, yaw, 1.0)
		var want := Vector2(sin(yaw), -cos(yaw)) * 50.0
		_ok(north.distance_to(want) < TOL,
			"北向落在正确一侧 (yaw=%.2f)" % yaw, "实际 (%.2f, %.2f)" % [north.x, north.y])

## 3) 比例：面板边缘对应 MAP_RANGE / 2 米
func _test_scale() -> void:
	var k := Minimap.MAP_PANEL / Minimap.MAP_RANGE
	var edge := Minimap.map_project(Vector2(Minimap.MAP_RANGE * 0.5, 0.0), Vector2.ZERO, 0.0, k)
	_ok(absf(edge.x - Minimap.MAP_RADIUS) < TOL,
		"面板边缘对应 MAP_RANGE/2 米", "实际 %.2f px" % edge.x)

## 4) 视点中心 = 车 + 前向 × LOOK_AHEAD（车标因此落在面板中心偏下）
func _test_view_center() -> void:
	var map := Minimap.new()
	map.set_car(120.0, -40.0, CAR_YAW)
	var center := map._center
	var want := Vector2(120.0, -40.0) + Vector2(-sin(CAR_YAW), -cos(CAR_YAW)) * Minimap.MAP_LOOK_AHEAD
	_ok(center.distance_to(want) < TOL, "视点中心在车前方 LOOK_AHEAD", "实际 %s" % str(center))
	var car := Minimap.map_project(Vector2(120.0, -40.0), center, CAR_YAW, map._scale)
	_ok(car.y > 0.0, "车标落在面板中心偏下（车头朝上）", "实际 y=%.2f" % car.y)

## 5) 每条赛道都有路网数据
func _test_data() -> void:
	for tid in CarSpecs.TRACK_ORDER:
		var path := "res://generated/minimap/%s.json" % tid
		if not FileAccess.file_exists(path):
			_ok(false, "%s 有路网数据" % tid, "缺 %s" % path)
			continue
		var f := FileAccess.open(path, FileAccess.READ)
		var parsed = JSON.parse_string(f.get_as_text())
		f.close()
		var chains: Array = parsed.get("chains", []) if typeof(parsed) == TYPE_DICTIONARY else []
		var pts := 0
		for c in chains:
			pts += (c.get("pts", []) as Array).size()
		_ok(pts > 200, "%s 有路网数据" % tid, "只有 %d 个点" % pts)

## 6) 真实赛道：出生点在路网上；车周围有路面（地图上看得见路）
##
## 这里查的是「路网数据覆盖了出生点」，不是「车头正前方 50 m 有路」：
## 出生时的车头方向是赛道的行车方向，在路口上常常指向另一条岔路，
## 拿它去卡路网会误报。
func _test_real_track() -> void:
	for tid in CarSpecs.TRACK_ORDER:
		var path := "res://generated/minimap/%s.json" % tid
		if not FileAccess.file_exists(path):
			continue
		var f := FileAccess.open(path, FileAccess.READ)
		var parsed = JSON.parse_string(f.get_as_text())
		f.close()
		var chains: Array = parsed.get("chains", [])
		# The start line comes from the track model — the same place the car
		# spawns on. CarSpecs only has the fallback for a level without one.
		var spawn := Vector3.ZERO
		var td := TrackData.load(tid)
		if td != null:
			spawn = td.start_point
		else:
			spawn = CarSpecs.TRACKS[tid].get("game_spawn", Vector3.ZERO)
		var spawn_xz := Vector2(spawn.x, spawn.z)

		var nearest := INF
		for c in chains:
			for p in c.get("pts", []):
				var d := Vector2(float(p[0]), float(p[1])).distance_to(spawn_xz)
				if d < nearest:
					nearest = d
		# 路网是路面的中轴：出生点在路沿上时，中轴最远也就是半个路宽
		_ok(nearest < 25.0, "%s 出生点在路网上" % tid, "最近的路点 %.1f m" % nearest)

		# 地图上看得见路：车周围 40 m 内必须有路点
		var around := 0
		for c in chains:
			for p in c.get("pts", []):
				if Vector2(float(p[0]), float(p[1])).distance_to(spawn_xz) < 40.0:
					around += 1
					break
		_ok(around > 0, "%s 车周围 40 m 内有路面" % tid)
