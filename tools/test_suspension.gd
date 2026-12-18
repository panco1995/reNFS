extends SceneTree
## 悬挂门禁：轮胎不能插进车身，车身也不能沉进地面。
##
## GEVP 的悬挂是射线模型，轮子没有实体碰撞体，视觉轮子的位置由射线长度决定
## （addons/gevp/scripts/wheel.gd: wheel_node.position.y = min(0, -raw_spring_length)），
## 所以悬挂一压缩，轮胎就相对车身上抬。两条恒等式决定了这个门禁要查什么：
##
##     胎顶上抬量 ≡ 车身下沉量
##
## 轮胎始终贴地（轮心离地恒为 tire_radius），车身一沉，胎心就相对车身上抬。
## 于是「胎顶插进翼子板」和「车身沉进地面」是同一个量的两面：轮拱余量只剩
## 三十几毫米的 996 前后轮，既要落地时胎顶不进翼子板，又要车身不扎进地面，
## 两头都顾不到。
##
## 现在的解法是把两件事解耦：
##   - **胎壁压缩**（wheel.gd：tire_deflection）—— 超出轮拱余量的上抬量由压扁的
##     胎壁吃掉，接触面仍然贴地；
##   - **硬限位**（wheel.gd：bump_stop_rate）—— 车身压过悬挂行程后，力随下沉深度
##     增长，不再像原来那样被钉在上限任其沉进地面。
##
## 所以本门禁同时查三个方向，任何一个退步都算 FAIL：
##   1. 胎顶上抬量（扣掉胎壁压缩后）≤ 该轴轮拱余量；
##   2. 车身（底盘碰撞盒下沿）不得低于地面；
##   3. 轮胎最低点不得低于地面。
##
## 用法：godot --headless --fixed-fps 60 --path . -s res://tools/test_suspension.gd

const CARS := ["gt1", "996", "f40", "model_y", "santana"]
const DROP_HEIGHT := 2.5     # 落地测试的落差（米）
const THROTTLE_FRAMES := 240 # 加速帧数（4 秒 @60fps）
const BRAKE_FRAMES := 150    # 刹车采样帧数（2.5 秒）
const GAP_FILE := "res://generated/arch_gaps.json"
## 允许车身（底盘碰撞盒下沿）低于地面的深度（米）。
const MAX_BODY_SINK := 0.005
## 允许轮胎最低点低于地面的深度（米）。
const MAX_TYRE_SINK := 0.005
## 车壳最低点允许低于地面的深度（米）。
##
## 这是绝对判据：车壳不许刮到路面。911 GT1 的前唇静止时离地只有三十几毫米，
## 急刹点头就会蹭地 —— 这类车靠 scripts/game/car_specs.gd 的 ride_height 抬车高
## 解决，抬车高不改变刚度、阻尼与 CG 离地高度，操控不受影响。
const MAX_MESH_SINK_DRIVE := 0.002
const MAX_MESH_SINK_LANDING := 0.002

var failed := false
var gaps: Dictionary = {}
## 车壳底部顶点，按车型缓存。
var _low_verts: Dictionary = {}


func _initialize() -> void:
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _log(msg: String) -> void:
	print("[SUSP] ", msg)


func _check(cond: bool, msg: String) -> void:
	if not cond:
		failed = true
		print("[SUSP] FAIL: ", msg)
	else:
		print("[SUSP] ok: ", msg)


## 某点正下方的地面高度。
func _ground_y(x: float, z: float) -> float:
	var space := get_root().get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(
		Vector3(x, 60.0, z), Vector3(x, -60.0, z))
	q.collision_mask = 1
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return NAN
	return float(hit.position.y)


## 某个轴的轮胎上抬量（相对静态姿态，向上为正，已扣掉胎壁压缩）。
## 取该轴两个轮子的最大值。
func _rise(session, axle: String) -> float:
	var veh = session.vehicle
	var worst := -1.0e9
	for w in veh.wheel_array:
		var wheel := w as Wheel
		if wheel == null:
			continue
		var is_front: bool = (w == veh.front_left_wheel or w == veh.front_right_wheel)
		if (axle == "front") != is_front:
			continue
		var rise: float = (wheel.current_compression - wheel.rest_compression) * 0.001
		worst = maxf(worst, rise - wheel.tire_deflection * 2.0)
	return worst


## 底盘碰撞盒下沿四角到地面的最小间隙（负数 = 陷进地面）。
func _body_clearance(session) -> float:
	var veh = session.vehicle
	var worst := 1.0e9
	for c in veh.get_children():
		if not (c is CollisionShape3D) or c.name != "BodyShape":
			continue
		var col := c as CollisionShape3D
		var box := col.shape as BoxShape3D
		var hx := box.size.x * 0.5
		var hz := box.size.z * 0.5
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var local: Vector3 = col.position + Vector3(sx * hx, -box.size.y * 0.5, sz * hz)
				var world: Vector3 = veh.global_transform * local
				var g := _ground_y(world.x, world.z)
				if is_nan(g):
					continue
				worst = minf(worst, world.y - g)
	return worst


## 车壳网格最低点到地面的间隙（负数 = 车身网格扎进地面）。
##
## 用真实顶点而不是包围盒角点：包围盒的角点在车身俯仰时会比实际几何低得多，
## 会把正常的落地俯仰误判成大幅穿模。只取贴近地面那一圈的顶点，逐帧变换。
func _body_mesh_clearance(session) -> float:
	var veh = session.vehicle
	var verts := _shell_low_vertices(session)
	if verts.is_empty():
		return 1.0e9
	var ground := _ground_y(veh.global_position.x, veh.global_position.z)
	if is_nan(ground):
		return 1.0e9
	var xf: Transform3D = veh.global_transform
	var worst := 1.0e9
	for p in verts:
		var w: Vector3 = xf * p
		worst = minf(worst, w.y - ground)
	return worst


## 车壳底部那一圈的顶点（只取贴近地面的部分），按车型缓存。
##
## 车模是 GLB 完整零件树（约 290 个 MeshInstance3D），不是一颗 BodyMesh：
## 遍历车身根节点下的全部网格，把顶点换算到**车辆局部坐标**（车身 wrapper 带
## 180° 朝向，各零件还带自己的 glTF 变换），只留下离整车最低点 0.25 m 以内的。
func _shell_low_vertices(session) -> PackedVector3Array:
	var key := str(session.car_id)
	if _low_verts.has(key):
		return _low_verts[key]
	var verts := PackedVector3Array()
	var root := session.body_mi as Node3D
	if root == null:
		return verts
	var root_xf: Transform3D = root.transform
	var min_y := _min_shell_y(root, root_xf)
	if min_y > 1.0e8:
		return verts
	_collect_low_verts(root, root_xf, min_y + 0.25, verts)
	# 顶点多的时候抽样，量最低点不需要全精度
	if verts.size() > 1500:
		var stride := int(verts.size() / 1500) + 1
		var thin := PackedVector3Array()
		for i in range(0, verts.size(), stride):
			thin.append(verts[i])
		verts = thin
	_low_verts[key] = verts
	return verts


## 车身子树在车辆局部坐标里的最低点（用各网格包围盒估）。
func _min_shell_y(node: Node, xf: Transform3D) -> float:
	var mn := 1.0e9
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var bb: AABB = xf * mi.mesh.get_aabb()
			mn = minf(mn, bb.position.y)
	for c in node.get_children():
		if c is Node3D:
			mn = minf(mn, _min_shell_y(c, xf * (c as Node3D).transform))
	return mn


## 收集 y ≤ cutoff 的顶点（已经换算到车辆局部坐标）。
func _collect_low_verts(node: Node, xf: Transform3D, cutoff: float, out: PackedVector3Array) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var bb: AABB = xf * mi.mesh.get_aabb()
			if bb.position.y <= cutoff:
				for s in mi.mesh.get_surface_count():
					var arrays := mi.mesh.surface_get_arrays(s)
					var v = arrays[Mesh.ARRAY_VERTEX]
					if v == null:
						continue
					for p in (v as PackedVector3Array):
						var q: Vector3 = xf * p
						if q.y <= cutoff:
							out.append(q)
	for c in node.get_children():
		if c is Node3D:
			_collect_low_verts(c, xf * (c as Node3D).transform, cutoff, out)


## 轮胎最低点到地面的最小间隙（负数 = 陷进地面）。
func _tyre_clearance(session) -> float:
	var veh = session.vehicle
	var worst := 1.0e9
	for w in veh.wheel_array:
		var wheel := w as Wheel
		if wheel == null or wheel.wheel_node == null:
			continue
		var bottom: float = wheel.wheel_node.global_position.y - (wheel.tire_radius - wheel.tire_deflection)
		var g := _ground_y(wheel.global_position.x, wheel.global_position.z)
		if is_nan(g):
			continue
		worst = minf(worst, bottom - g)
	return worst


## 把车放到半空让它自由落下，量落地瞬间的三个指标。
func _landing_test(session, v: Vehicle) -> Dictionary:
	var xform := v.global_transform
	xform.origin.y += DROP_HEIGHT
	PhysicsServer3D.body_set_state(v.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, xform)
	v.global_transform = xform
	v.linear_velocity = Vector3.ZERO
	v.angular_velocity = Vector3.ZERO
	v.previous_global_position = v.global_position
	v.local_velocity = Vector3.ZERO
	for w in v.wheel_array:
		var wheel := w as Wheel
		if wheel == null:
			continue
		wheel.previous_global_position = wheel.global_position
		wheel.previous_velocity = Vector3.ZERO
		wheel.local_velocity = Vector3.ZERO
		wheel.previous_compression = 0.0
	var front := -1.0e9
	var rear := -1.0e9
	var body := 1.0e9
	var mesh := 1.0e9
	var tyre := 1.0e9
	var impact := false
	for i in 180:
		await process_frame
		front = maxf(front, _rise(session, "front"))
		rear = maxf(rear, _rise(session, "rear"))
		body = minf(body, _body_clearance(session))
		mesh = minf(mesh, _body_mesh_clearance(session))
		tyre = minf(tyre, _tyre_clearance(session))
		if not impact and v.get_wheel_contact_count() >= 3:
			impact = true
	return {"front": front, "rear": rear, "body": body, "mesh": mesh, "tyre": tyre, "impact": impact}


## 先加速到速度再急刹，量刹车点头时的三个指标。
func _braking_test(session) -> Dictionary:
	var v: Vehicle = session.vehicle
	session.reset_car()
	await _frames(90)
	v.throttle_input = 1.0
	for i in THROTTLE_FRAMES:
		await process_frame
	var speed_kmh: float = v.speed * 3.6
	v.throttle_input = 0.0
	v.brake_input = 1.0
	var front := -1.0e9
	var rear := -1.0e9
	var body := 1.0e9
	var mesh := 1.0e9
	var tyre := 1.0e9
	for i in BRAKE_FRAMES:
		await process_frame
		front = maxf(front, _rise(session, "front"))
		rear = maxf(rear, _rise(session, "rear"))
		body = minf(body, _body_clearance(session))
		mesh = minf(mesh, _body_mesh_clearance(session))
		tyre = minf(tyre, _tyre_clearance(session))
	v.brake_input = 0.0
	return {"front": front, "rear": rear, "body": body, "mesh": mesh, "tyre": tyre, "speed": speed_kmh}


## 三个方向一起查：胎顶不越余量、车身不入地、轮胎不入地。
func _check_pose(car_id: String, tag: String, data: Dictionary, gap: Dictionary, mesh_limit: float) -> void:
	_check(data["front"] <= float(gap.get("front", 0.0)) + 1e-6,
		"%s: %s keeps the front tyres below the fender (%.1f mm rise, %.1f mm gap)" % [
			car_id, tag, data["front"] * 1000.0, float(gap.get("front", 0.0)) * 1000.0])
	_check(data["rear"] <= float(gap.get("rear", 0.0)) + 1e-6,
		"%s: %s keeps the rear tyres below the fender (%.1f mm rise, %.1f mm gap)" % [
			car_id, tag, data["rear"] * 1000.0, float(gap.get("rear", 0.0)) * 1000.0])
	_check(data["body"] >= -MAX_BODY_SINK,
		"%s: %s keeps the chassis above the road (chassis %.1f mm above ground)" % [
			car_id, tag, data["body"] * 1000.0])
	_check(data["mesh"] >= -mesh_limit,
		"%s: %s keeps the body shell off the road (lowest bodywork %.1f mm above ground)" % [
			car_id, tag, data["mesh"] * 1000.0])
	_check(data["tyre"] >= -MAX_TYRE_SINK,
		"%s: %s keeps the contact patch on the road (tyre %.1f mm above ground)" % [
			car_id, tag, data["tyre"] * 1000.0])


## 水平合成路面（和 bench_perf.gd 一样）：悬挂门禁量的是落地 / 急刹时车身与
## 路面的间隙，需要一块平坦的长直路面；真实赛道有坡度与弯道，单点地面基准会
## 把坡度误判成车壳穿地。
func _build_ground(parent: Node3D) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "SuspGround"
	body.collision_layer = 1
	body.collision_mask = 0
	body.add_to_group("Road")
	var shape := BoxShape3D.new()
	shape.size = Vector3(20000.0, 4.0, 20000.0)
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	body.position = Vector3(0.0, -2.0, 0.0)
	parent.add_child(body)
	return body


func _run() -> void:
	await process_frame
	if not FileAccess.file_exists(GAP_FILE):
		print("[SUSP] FAIL: missing ", GAP_FILE, " (run: node tools/measure_arch_gaps.mjs)")
		quit(1)
		return
	var f := FileAccess.open(GAP_FILE, FileAccess.READ)
	gaps = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(gaps) != TYPE_DICTIONARY:
		print("[SUSP] FAIL: cannot parse ", GAP_FILE)
		quit(1)
		return

	var world := Node3D.new()
	world.name = "SuspWorld"
	get_root().add_child(world)
	_build_ground(world)
	await physics_frame

	for car_id in CARS:
		var s := RaceSession.new()
		s.name = "Susp_" + car_id
		world.add_child(s)
		s.car_id = car_id
		s.spec = (CarSpecs.CARS[car_id] as Dictionary).duplicate(true)
		s.track = {}
		s.spawn_point = Vector3.ZERO
		s.spawn_yaw = 0.0
		s.spawn_transform = Transform3D.IDENTITY
		if not s._build_vehicle():
			_check(false, "%s: vehicle build failed" % car_id)
			world.remove_child(s)
			s.queue_free()
			continue
		var v: Vehicle = s.vehicle
		await _frames(120) # 静置，让悬挂稳定
		## 轮拱余量是按原厂车高量的；抬了 ride_height 之后翼子板也跟着抬高，
		## 实际余量要加上抬升量（session.gd 给每个轮子的 max_visual_rise 同理）。
		var ride := float(s.spec.get("ride_height", 0.0))
		var raw_gap: Dictionary = gaps.get(car_id, {})
		var gap := {
			"front": float(raw_gap.get("front", 0.0)) + ride,
			"rear": float(raw_gap.get("rear", 0.0)) + ride,
		}
		_log("%s: arch gap front = %.1f mm, rear = %.1f mm (ride height %.0f mm)" % [
			car_id, float(gap.get("front", 0.0)) * 1000.0, float(gap.get("rear", 0.0)) * 1000.0,
			ride * 1000.0])
		var rest_shell := _body_mesh_clearance(s)
		_log("%s: resting body shell %.1f mm above the road" % [car_id, rest_shell * 1000.0])

		var land := await _landing_test(s, v)
		land["rest_shell"] = rest_shell
		_check(land["impact"], "%s: landing test actually hit the ground" % car_id)
		_log("%s landing: rise front = %.1f mm, rear = %.1f mm | chassis %.1f mm, shell %.1f mm, tyre %.1f mm" % [
			car_id, land["front"] * 1000.0, land["rear"] * 1000.0,
			land["body"] * 1000.0, land["mesh"] * 1000.0, land["tyre"] * 1000.0])
		_check_pose(car_id, "landing", land, gap, MAX_MESH_SINK_LANDING)

		var brake := await _braking_test(s)
		brake["rest_shell"] = rest_shell
		_log("%s braking from %.0f km/h: rise front = %.1f mm, rear = %.1f mm | chassis %.1f mm, shell %.1f mm, tyre %.1f mm" % [
			car_id, brake["speed"], brake["front"] * 1000.0, brake["rear"] * 1000.0,
			brake["body"] * 1000.0, brake["mesh"] * 1000.0, brake["tyre"] * 1000.0])
		_check_pose(car_id, "hard braking", brake, gap, MAX_MESH_SINK_DRIVE)

		world.remove_child(s)
		s.queue_free()
		await _frames(20)

	if failed:
		print("[SUSP] RESULT: FAILED")
		quit(1)
	else:
		print("[SUSP] RESULT: ALL PASSED")
		quit(0)
