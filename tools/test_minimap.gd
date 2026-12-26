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
##   7) 闭环赛道链首尾相接（小地图不在起跑线留缺口）
##   8) 里程 / 下一个检查点 / 终点：起跑点在 0 附近、检查点里程对得上
##      route.json，下一个检查点按里程顺移，跑过最后一个回到第一个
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
	_test_closed_chain()
	_test_route_features()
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
	for tid in CarSpecs.TRACKS.keys():
		var chains: Array[PackedVector3Array] = MapAsset.chains(tid)
		var pts := 0
		for c in chains:
			pts += c.size()
		_ok(pts > 200, "%s 有路网数据" % tid, "只有 %d 个点" % pts)

## 6) 真实赛道：出生点在路网上；车周围有路面（地图上看得见路）
##
## 这里查的是「路网数据覆盖了出生点」，不是「车头正前方 50 m 有路」：
## 出生时的车头方向是赛道的行车方向，在路口上常常指向另一条岔路，
## 拿它去卡路网会误报。
func _test_real_track() -> void:
	for tid in CarSpecs.TRACKS.keys():
		var chains: Array[PackedVector3Array] = MapAsset.chains(tid)
		if chains.is_empty():
			continue
		# The start line comes from the map itself — the same place the car spawns on
		# (MapAsset.start：读模型地图目录里的 route.json)。
		var spawn: Vector3 = MapAsset.start(tid).get("point", Vector3.ZERO)
		var spawn_xz := Vector2(spawn.x, spawn.z)

		var nearest := INF
		for c in chains:
			for p in c:
				var d := Vector2(p.x, p.y).distance_to(spawn_xz)
				if d < nearest:
					nearest = d
		# 路网是路面的中轴：出生点在路沿上时，中轴最远也就是半个路宽
		_ok(nearest < 25.0, "%s 出生点在路网上" % tid, "最近的路点 %.1f m" % nearest)

		# 地图上看得见路：车周围 40 m 内必须有路点
		var around := 0
		for c in chains:
			for p in c:
				if Vector2(p.x, p.y).distance_to(spawn_xz) < 40.0:
					around += 1
					break
		_ok(around > 0, "%s 车周围 40 m 内有路面" % tid)

## 7) 闭环链首尾相接：小地图路带和选图页路线图都在起跑线闭合
func _test_closed_chain() -> void:
	for tid in CarSpecs.TRACKS.keys():
		if not MapAsset.is_closed(tid):
			continue
		var chains: Array[PackedVector3Array] = MapAsset.chains(tid)
		if chains.is_empty():
			continue
		var c := chains[0]
		var gap := Vector2(c[c.size() - 1].x - c[0].x, c[c.size() - 1].y - c[0].y).length()
		_ok(gap < 0.05, "%s 闭环路网首尾相接" % tid, "首尾差 %.2f m" % gap)

## 8) 里程 / 下一个检查点：投影和顺移不能错（错了不会报错，只会把标记指到
## 错误的门上）
func _test_route_features() -> void:
	for tid in CarSpecs.TRACKS.keys():
		var gates := MapAsset.gate_specs(tid)
		if gates.size() < 2:
			_ok(false, "%s 缺少起终点 / 检查点数据" % tid)
			continue
		var map := Minimap.new()
		map.setup(tid)
		var start: Dictionary = MapAsset.start_spec(tid)
		var p0: Vector3 = start.get("position", Vector3.ZERO)
		var s0 := map.progress_at(p0.x, p0.z)
		var total := MapAsset.length(tid)
		# 起点线的里程以 route.json 为准（闭环图恒为 0；开放路线可以留一段发车引道，
		# 例如 cliff 的 start.s=30，所以不能再硬编码「必须 <15 m」）。闭环图另外允许
		# 投影落在接缝另一侧（≈ total）。
		var s_ref := float(start.get("s", 0.0))
		var on_line := absf(s0 - s_ref) < 15.0 \
			or (MapAsset.is_closed(tid) and absf(s0 - total) < 15.0)
		_ok(on_line, "%s 起跑点里程在起点 / 终点线附近" % tid,
			"s=%.1f / start.s=%.1f / %.1f m" % [s0, s_ref, total])

		var cps: Array = MapAsset.checkpoint_specs(tid)
		var cp1: Dictionary = cps[0]
		var p1: Vector3 = cp1.get("position", Vector3.ZERO)
		var s1 := map.progress_at(p1.x, p1.z)
		_ok(absf(s1 - float(cp1.get("s", 0.0))) < 15.0,
			"%s 检查点 1 里程与 route.json 一致" % tid,
			"投影 %.1f vs 数据 %.1f" % [s1, float(cp1.get("s", 0.0))])

		var before := map.next_checkpoint(s1 - 50.0)
		_ok(int(before.get("index", -1)) == int(cp1.get("index", -2)),
			"%s 检查点 1 之前的下一个检查点是 1" % tid, "实际 %s" % str(before.get("index", -1)))
		var after := map.next_checkpoint(s1 + 20.0)
		_ok(int(after.get("index", -1)) == int(cps[1].get("index", -2)),
			"%s 过了检查点 1 之后的下一个是 2" % tid, "实际 %s" % str(after.get("index", -1)))

		var last_cp: Dictionary = cps[cps.size() - 1]
		var wrap := map.next_checkpoint(float(last_cp.get("s", 0.0)) + 20.0)
		_ok(int(wrap.get("index", -1)) == int(cp1.get("index", -2)),
			"%s 跑过最后一个检查点后回到检查点 1" % tid,
			"实际 %s" % str(wrap.get("index", -1)))
		var fin := map.finish_gate()
		_ok(str(fin.get("kind", "")) == "start" and int(fin.get("index", -1)) == 0,
			"%s 有终点门（kind=start, index=0）" % tid)
