extends SceneTree
## 操控手感探针：把「轮胎抖动」和「转向拖沓」量化成数字。
##
## 用法：godot --headless --fixed-fps 60 --path . -s res://tools/probe_handling.gd
##
## 五组测量（采样频率 = 物理帧率 120 Hz）：
##
##   1. 直行噪声 —— 恒速直行时悬挂压缩 / 弹簧力 / 车身高度 / 轮子视觉高度的逐帧波动。
##   2. 定舵滑梯 —— 固定舵角下改变车速，量横摆角速度与有效侧偏刚度。
##      真轮胎的侧偏刚度与车速无关；刚度随车速线性上升 = 轮胎模型被钳位了。
##   3. 转向响应 —— 满舵后前轮转角爬到 50% / 90% 需要多久，转角有没有被「反打」。
##      带对照组（关掉转向防滑介入）来定位拖沓的来源。
##   4. 手刹漂移反打 —— 手刹漂移后反打满舵，横摆回落到 25% 要多久。
##      锁转角不随车身侧偏放开时，反打转不动（2026-12-21）。
##   5. 落地振荡 —— 落地后车身垂向振荡的频率与衰减。
##
## 这是分析工具，不是门禁：它只打印数据，不返回失败码。

const CARS := ["gt1", "996", "f40", "model_y", "santana"]
## 环境变量筛选车（和 bench_perf 一样）：RENFS_PROBE_CARS=gt1,996,f40,model_y,santana
var _car_filter: Array[String] = []
## 打开落地振荡与山路两项（较重，默认关闭）。
var _extra := false
const TARGET_SPEED := 22.0       ## 直行测试的目标速度（m/s，约 80 km/h）
const SETTLE_FRAMES := 60
const STRAIGHT_FRAMES := 240
const STEER_FRAMES := 240
const LAND_FRAMES := 240
const DROP_HEIGHT := 0.6
const SKID_STEER := 0.35         ## 定舵滑梯用的固定转向输入

var main: Node


func _initialize() -> void:
	_run()


func _log(msg: String) -> void:
	print("[HAND] ", msg)


func _wait_driving(max_frames: int = 1500) -> bool:
	var waited := 0
	while waited < max_frames:
		if main.state == 2 and main.session != null and main.session.is_active:
			return true
		await process_frame
		waited += 1
	return false


func _stats(values: Array) -> Dictionary:
	if values.is_empty():
		return {"min": 0.0, "max": 0.0, "p2p": 0.0, "std": 0.0, "mean": 0.0}
	var mn: float = values[0]
	var mx: float = values[0]
	var sum := 0.0
	for v in values:
		var f: float = float(v)
		mn = minf(mn, f)
		mx = maxf(mx, f)
		sum += f
	var mean := sum / values.size()
	var sq := 0.0
	for v in values:
		var d: float = float(v) - mean
		sq += d * d
	return {"min": mn, "max": mx, "p2p": mx - mn, "std": sqrt(sq / values.size()), "mean": mean}


func _freq(values: Array) -> float:
	if values.size() < 4:
		return 0.0
	var mean := 0.0
	for v in values:
		mean += float(v)
	mean /= values.size()
	var crossings := 0
	var prev := float(values[0]) - mean
	for i in range(1, values.size()):
		var cur := float(values[i]) - mean
		if (prev < 0.0) != (cur < 0.0):
			crossings += 1
		prev = cur
	if crossings < 2:
		return 0.0
	return float(crossings) / 2.0 / (values.size() / 120.0)


## 悬挂的解析阻尼比：ζ = c / (2√(k·m))
func _damping_ratio(w: Wheel) -> Vector2:
	var k := w.spring_rate * 1000.0
	var m := maxf(w.mass_over_wheel, 1.0)
	return Vector2(w.slow_bump * 1000.0 / (2.0 * sqrt(k * m)), w.slow_rebound * 1000.0 / (2.0 * sqrt(k * m)))


## 油门到底，把速度拉到 target_kmh。
func _accelerate_to(v: Vehicle, target_kmh: float, limit: int = 2400) -> float:
	Input.action_press("throttle")
	var guard := 0
	while v.speed * 3.6 < target_kmh and guard < limit:
		await physics_frame
		guard += 1
	Input.action_release("throttle")
	return v.speed * 3.6


## 直行噪声测量。
func _straight_test(s) -> Dictionary:
	var v: Vehicle = s.vehicle
	await _accelerate_to(v, TARGET_SPEED * 3.6)
	for i in SETTLE_FRAMES:
		await physics_frame

	var comp := []
	var force := []
	var body_y := []
	var wheel_y := []
	var dvel := []
	var d3d := []
	var fy := []
	var spin := []
	var prev_comp: float = NAN
	var w: Wheel = v.front_left_wheel
	for i in STRAIGHT_FRAMES:
		await physics_frame
		comp.append(w.current_compression)
		force.append(w.spring_force)
		body_y.append(v.global_position.y)
		wheel_y.append(w.wheel_node.global_position.y)
		fy.append(w.force_vector.y)
		spin.append(w.spin)
		if not is_nan(prev_comp):
			dvel.append((w.current_compression - prev_comp) * 120.0)
		prev_comp = w.current_compression
		## 弹簧长度用的是「挂点到打点的三维距离」，不是垂直距离。
		## 两者之差 = 路面坡度 / 打点横向偏移对悬挂长度的污染量（毫米）。
		if w.is_colliding():
			var mount := w.global_position
			var hit := w.get_collision_point()
			d3d.append(((mount.distance_to(hit) - w.tire_radius) - ((mount.y - hit.y) - w.tire_radius)) * 1000.0)

	return {
		"speed": v.speed * 3.6,
		"comp": _stats(comp), "comp_freq": _freq(comp),
		"force": _stats(force), "dvel": _stats(dvel),
		"body_y": _stats(body_y), "wheel_y": _stats(wheel_y),
		"d3d": _stats(d3d), "fy": _stats(fy), "spin": _stats(spin),
		"static_load": v.mass * 9.8 * v.front_weight_distribution * 0.5,
	}


## 定舵滑梯：固定转向输入，改变车速，量稳态横摆角速度与前轮侧偏角。
##
## 真轮胎：侧偏刚度 C 与车速无关，横向加速度随车速上升并饱和。
## 若 C 随车速线性上升 = 横向力被 wheel.gd 的 max_x_force 钳住了
## （钳位上限 = 单轮质量 × 侧向速度 / 帧长 = 单轮质量 × 车速 / 帧长）。
func _steady_steer_test(s) -> Dictionary:
	var v: Vehicle = s.vehicle
	var rows := []
	for target_kmh in [50.0, 90.0]:
		s.reset_car()
		await physics_frame
		for i in 30:
			await physics_frame
		await _accelerate_to(v, target_kmh)
		Input.action_press("steer_left")
		for i in 180:  ## 等弯道稳定
			await physics_frame
		var yaw := 0.0
		var slip := 0.0
		var speed := 0.0
		var angle := 0.0
		var n := 0
		for i in 120:
			await physics_frame
			yaw += absf(v.angular_velocity.y)
			slip += absf(v.get_max_steering_slip_angle())
			speed += v.speed
			angle += absf(v.front_left_wheel.rotation.y)
			n += 1
		Input.action_release("steer_left")
		yaw /= maxf(n, 1)
		slip /= maxf(n, 1)
		speed /= maxf(n, 1)
		angle /= maxf(n, 1)
		var a_lat := speed * yaw                       ## m/s²
		var m_front := v.mass * v.front_weight_distribution
		var c_eff := 0.0
		if slip > 0.001:
			c_eff = m_front * a_lat / slip             ## N/rad
		rows.append({
			"speed": speed * 3.6, "yaw": yaw, "slip": slip, "angle": rad_to_deg(angle),
			"a_lat": a_lat, "c_eff": c_eff,
			"clamp": m_front * 0.5 * speed / (1.0 / 120.0),
		})
	return {"rows": rows}


## 转向响应测量。
func _steer_test(s) -> Dictionary:
	var v: Vehicle = s.vehicle
	## 先把方向盘放下 —— 上一个测试（定舵滑梯）收尾时可能刚松开输入，
	## 残留的 steering_amount 会让 t50/t90 变成「半个响应」。
	Input.action_release("steer_left")
	Input.action_release("steer_right")
	for i in 60:
		await physics_frame
	## 阈值按**当前车速的锁转角**算 —— 速度敏感锁转角生效后，80 km/h 的前轮
	## 根本到不了静态 31° 的一半，拿静态值当阈值会让 t50/t90 永远是 -1。
	var max_angle: float = v.get_steer_lock() if v.has_method("get_steer_lock") else v.max_steering_angle
	var t50 := -1.0
	var t90 := -1.0
	var t_yaw90 := -1.0
	var max_slip := 0.0
	var pushbacks := 0
	var assist_frames := 0
	var max_grip := 0.0
	var max_yaw := 0.0
	var yaw_limit := 0.0
	## 旧版 vehicle.gd 没有这个参数（那时用侧偏角判据）—— 统一按「关掉介入」处理，
	## 这样探针在改动前后跑的是同一套代码路径。
	var spin_assist: float = 1000.0
	if "steering_spin_assist" in v:
		spin_assist = v.steering_spin_assist
	var angles := []
	var yaw := []
	var amounts := []
	var last_amount := 0.0
	Input.action_press("steer_left")
	for i in STEER_FRAMES:
		await physics_frame
		var angle := absf(v.front_left_wheel.rotation.y)
		angles.append(angle)
		yaw.append(absf(v.angular_velocity.y))
		amounts.append(v.steering_amount)
		if t50 < 0.0 and angle >= max_angle * 0.5:
			t50 = float(i) / 120.0
		if t90 < 0.0 and angle >= max_angle * 0.9:
			t90 = float(i) / 120.0
		max_slip = maxf(max_slip, absf(v.get_max_steering_slip_angle()))
		if v.has_method("get_max_front_grip_utilization"):
			max_grip = maxf(max_grip, v.get_max_front_grip_utilization())
		max_yaw = maxf(max_yaw, absf(v.angular_velocity.y))
		yaw_limit = v.get_grip_yaw_limit() if v.has_method("get_grip_yaw_limit") else 0.0
		if v.get("_spin_assist_active"):
			assist_frames += 1
		## 「反打」：输入没变，转向量却往回退 —— 说明有东西在跟玩家抢方向。
		if i > 0 and absf(v.steering_amount) < absf(last_amount) - 1e-6:
			pushbacks += 1
		last_amount = v.steering_amount
	Input.action_release("steer_left")

	var yaw_tail := 0.0
	var tail_n := 0
	for i in range(yaw.size() - 60, yaw.size()):
		yaw_tail += float(yaw[i])
		tail_n += 1
	yaw_tail /= maxf(tail_n, 1)
	for i in yaw.size():
		if float(yaw[i]) >= yaw_tail * 0.9:
			t_yaw90 = float(i) / 120.0
			break

	return {
		"t50": t50, "t90": t90, "t_yaw90": t_yaw90, "yaw_tail": yaw_tail,
		"max_slip": max_slip, "slip_assist": spin_assist, "pushbacks": pushbacks,
		"assist_frames": assist_frames, "max_grip": max_grip,
		"max_yaw": max_yaw, "yaw_limit": yaw_limit,
		"angle_final": float(angles[angles.size() - 1]),
		"angle_p2p": _stats(angles)["p2p"],
		"max_angle": max_angle,
		"amount_final": float(amounts[amounts.size() - 1]),
	}


## 弯道测量：稳态过弯时各条信号的逐帧波动。
##
## 用 0.25 的转向输入（不是满舵）——满舵在 80 km/h 下必然把车推到大角度
## 打滑并冲到护栏上，采样窗口后半段全是碰撞后的废数据，量不出稳态。
func _corner_test(s) -> Dictionary:
	var v: Vehicle = s.vehicle
	s.reset_car()
	for i in 30:
		await physics_frame
	await _accelerate_to(v, 60.0)
	Input.action_press("steer_left", 0.25)
	for i in 120:
		await physics_frame
	var fl: Wheel = v.front_left_wheel
	var rl: Wheel = v.rear_left_wheel
	var angles := []
	var slip_f := []
	var slip_r := []
	var fx := []
	var load := []
	var lat_clamped := 0
	var assist_frames := 0
	var grip_util := []
	var probe := {}
	var body_y := []
	var yaw := []
	for i in 240:
		await physics_frame
		angles.append(rad_to_deg(fl.rotation.y))
		slip_f.append(fl.slip_vector.x)
		slip_r.append(rl.slip_vector.x)
		fx.append(fl.force_vector.x)
		load.append(fl.spring_force)
		body_y.append(v.global_position.y)
		yaw.append(v.angular_velocity.y)
		var max_x := absf(fl.mass_over_wheel * fl.local_velocity.x) / (1.0 / 120.0)
		if absf(fl.force_vector.x) >= max_x - 1.0:
			lat_clamped += 1
		## 轮胎自己算的抓地利用率（横向力 / 可用摩擦力），诊断用。
		grip_util.append(fl.grip_utilization if "grip_utilization" in fl else 0.0)
		if v.get("_spin_assist_active"):
			assist_frames += 1
		if i == 0:
			probe = {
				"lv": fl.local_velocity, "lvl": fl.local_velocity.length(),
				"max_x": max_x, "fx": fl.force_vector.x,
				"slip_x": fl.slip_vector.x, "slip_y": fl.slip_vector.y,
				"steer_deg": rad_to_deg(fl.rotation.y),
				"body_lv": v.local_velocity, "yaw_signed": v.angular_velocity.y,
			}
	Input.action_release("steer_left")
	return {
		"angle": _stats(angles), "slip_f": _stats(slip_f), "slip_r": _stats(slip_r),
		"fx": _stats(fx), "load": _stats(load), "lat_clamped": lat_clamped,
		"grip": _stats(grip_util), "body_y": _stats(body_y), "yaw": _stats(yaw),
		"assist_frames": assist_frames,
		"probe": probe,
	}


## 刹车减速度测量：加速到 100 km/h 然后全力踩刹车，量减速度（g）。
##
## 胎摩擦系数直接决定刹车力（calculate_brake_force 用的是同一个系数），
## 所以改 cof 之后必须复测这个数 —— 改之前 0-100 成绩掉了一半就是这里。
func _brake_test(s) -> Dictionary:
	var v: Vehicle = s.vehicle
	s.reset_car()
	for i in 30:
		await physics_frame
	await _accelerate_to(v, 100.0)
	var v0 := v.speed
	Input.action_press("brake")
	var t_elapsed := 0.0
	var min_speed := v0
	for i in 300:
		await physics_frame
		t_elapsed += 1.0 / 120.0
		min_speed = minf(min_speed, v.speed)
		if v.speed < 0.5:
			break
	Input.action_release("brake")
	var decel := (v0 - min_speed) / maxf(t_elapsed, 0.001)
	return {"v0": v0 * 3.6, "decel": decel, "g": decel / 9.8}


## 手刹漂移反打测量。
##
## 120 km/h 手刹 + 左满舵漂移 0.5 s，然后**保持手刹**反打右满舵，量横摆回落到
## 起点 25% 以下（或反向）要多久。手刹一直拉着（后轮持续抱死），只靠反打救车；
## 若反打时放掉手刹，后轮恢复抓地，车自己就能回正，测量不出锁转角的问题。
## 车速取 120 km/h：80 km/h 的基础锁角（10.8°）本身已接近车身侧偏，反打勉强够用；
## 120 km/h 锁角只有 5.2°，而车身侧偏已经十几度 —— 锁转角只按车速收紧、不随侧偏
## 放开时，反打满舵的前轮侧偏角还停在胎峰值之后，横向力不升反降，横摆一直掉不下来
## —— 手感就是「手刹漂移时打转向没反应，转不动」（2026-12-21）。
func _drift_test(s) -> Dictionary:
	var v: Vehicle = s.vehicle
	Input.action_release("steer_left")
	Input.action_release("steer_right")
	Input.action_release("handbrake")
	Input.action_release("throttle")
	s.reset_car()
	for i in 30:
		await physics_frame
	await _accelerate_to(v, 120.0)
	Input.action_press("steer_left")
	Input.action_press("handbrake")
	var yaw_peak := 0.0
	for i in 60:
		await physics_frame
		yaw_peak = maxf(yaw_peak, absf(v.angular_velocity.y))
	Input.action_release("steer_left")
	Input.action_press("steer_right")
	var lv := v.local_velocity
	var planar := Vector2(lv.x, lv.z).length()
	var body_slip := rad_to_deg(asin(clampf(absf(lv.x) / maxf(planar, 0.001), 0.0, 1.0)))
	var drift_kmh := v.speed * 3.6
	var yaw_start := absf(v.angular_velocity.y)
	var yaw_sign := signf(v.angular_velocity.y)
	var lock_start: float = v.get_steer_lock() if v.has_method("get_steer_lock") else v.max_steering_angle
	var yaw_05 := 0.0
	var yaw_end := yaw_start
	var t_recover := -1.0
	var frames := 180
	for i in frames:
		await physics_frame
		var y := absf(v.angular_velocity.y)
		if i == 59:
			yaw_05 = y
		yaw_end = y
		if t_recover < 0.0 and yaw_start > 0.05 and (y <= yaw_start * 0.25 or v.angular_velocity.y * yaw_sign < 0.0):
			t_recover = float(i + 1) / 120.0
			break
	Input.action_release("steer_right")
	Input.action_release("handbrake")
	return {
		"yaw_peak": yaw_peak, "yaw_start": yaw_start, "yaw_05": yaw_05,
		"yaw_end": yaw_end, "t_recover": t_recover, "lock_start": lock_start,
		"max_steer": v.max_steering_angle, "frames": frames,
		"drift_kmh": drift_kmh, "body_slip": body_slip,
	}


## 落地振荡测量。
func _landing_test(s) -> Dictionary:
	var v: Vehicle = s.vehicle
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
		wheel.previous_global_position = wheel.global_position
		wheel.previous_velocity = Vector3.ZERO
		wheel.local_velocity = Vector3.ZERO
		wheel.previous_compression = 0.0
	var ys := []
	var comps := []
	for i in LAND_FRAMES:
		await physics_frame
		ys.append(v.global_position.y)
		comps.append((v.front_left_wheel as Wheel).current_compression)
	var start := 0
	for i in ys.size():
		if float(ys[i]) > float(ys[maxi(i - 1, 0)]):
			start = maxi(i - 2, 0)
			break
	var seg := ys.slice(start, ys.size())
	return {"y": _stats(seg), "freq": _freq(seg), "comp": _stats(comps)}


## 水平合成路面（和 bench_perf.gd 一样）：常规测量要在平坦长直场地上做，
## 真实赛道有坡度与弯道，会给直行噪声 / 定舵测量叠进路面起伏。
func _build_ground(parent: Node3D) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "ProbeGround"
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
	KeyBindings.register_all()
	_extra = OS.get_environment("RENFS_PROBE_EXTRA") != ""
	var filter_env := OS.get_environment("RENFS_PROBE_CARS")
	if filter_env != "":
		for part in filter_env.split(",", false):
			_car_filter.append(part.strip_edges())

	var world := Node3D.new()
	world.name = "ProbeWorld"
	get_root().add_child(world)
	_build_ground(world)
	await physics_frame

	for car_id in CARS:
		if not _car_filter.is_empty() and not _car_filter.has(car_id):
			continue
		var s := RaceSession.new()
		s.name = "Probe_" + car_id
		world.add_child(s)
		s.car_id = car_id
		s.spec = (CarSpecs.CARS[car_id] as Dictionary).duplicate(true)
		s.track = {}
		s.spawn_point = Vector3.ZERO
		s.spawn_yaw = 0.0
		s.spawn_transform = Transform3D.IDENTITY
		if not s._build_vehicle():
			print("[HAND] FAIL: ", car_id, " vehicle build failed")
			world.remove_child(s)
			s.queue_free()
			continue
		s.is_active = true
		var v: Vehicle = s.vehicle
		for i in 90:
			await physics_frame

		var w: Wheel = v.front_left_wheel
		var zeta := _damping_ratio(w)
		var k := w.spring_rate * 1000.0
		var m := maxf(w.mass_over_wheel, 1.0)
		_log("%s | 前轴 刚度 %.0f N/m  单轮载荷 %.0f kg  固有频率 %.2f Hz  阻尼比 ζ压 %.2f / ζ弹 %.2f" % [
			car_id, k, m, sqrt(k / m) / TAU, zeta.x, zeta.y])

		var st := await _straight_test(s)
		_log("%s | 直行 %.0f km/h：压缩 %.2f±%.2f mm(%.2f mm p-p, %.1f Hz) | 弹簧力 %.0f±%.0f N | 阻尼速度 %.0f±%.0f mm/s | 车身高 %.2f mm p-p | 轮子高 %.2f mm p-p | 三维距离偏差 %.2f mm p-p | 纵向力 %.0f±%.0f N | 轮速 %.1f±%.1f rad/s" % [
			car_id, st["speed"], st["comp"]["mean"], st["comp"]["std"], st["comp"]["p2p"], st["comp_freq"],
			st["force"]["mean"], st["force"]["std"], st["dvel"]["mean"], st["dvel"]["std"],
			st["body_y"]["p2p"] * 1000.0, st["wheel_y"]["p2p"] * 1000.0, st["d3d"]["p2p"],
			st["fy"]["mean"], st["fy"]["std"], st["spin"]["mean"], st["spin"]["std"]])
		_log("    静态载荷 %.0f N，弹簧力噪声占载荷 %.1f%%" % [
			st["static_load"], 100.0 * st["force"]["std"] / maxf(st["static_load"], 1.0)])

		## 定舵滑梯：有效侧偏刚度随车速怎么变。
		var sk := await _steady_steer_test(s)
		for r in sk["rows"]:
			_log("%s | 定舵 %.0f km/h：舵角 %.1f° | 前轮侧偏 %.3f rad | 横摆 %.2f rad/s | 横向加速度 %.1f m/s² | 有效侧偏刚度 %.0f N/rad (钳位上限 %.0f N/rad)" % [
				car_id, r["speed"], r["angle"], r["slip"], r["yaw"], r["a_lat"], r["c_eff"], r["clamp"]])

		## 转向响应：默认 vs 关掉转向防滑介入。
		await _accelerate_to(v, TARGET_SPEED * 3.6)
		var sr := await _steer_test(s)
		_log("%s | 满舵(默认)：到 50%% 转角 %.2f s，到 90%% %.2f s | 峰值横摆 %.2f rad/s (抓地极限 %.2f, 阈值×%.2f) | 前轮峰值侧偏 %.3f rad | 介入 %d/%d 帧 | 反打 %d/%d 帧 | 终态转角 %.1f°/%.1f° (%.0f%%) | steering_amount %.2f" % [
			car_id, sr["t50"], sr["t90"], sr["max_yaw"], sr["yaw_limit"], sr["slip_assist"],
			sr["max_slip"], sr["assist_frames"], STEER_FRAMES, sr["pushbacks"], STEER_FRAMES,
			rad_to_deg(sr["angle_final"]), rad_to_deg(sr["max_angle"]),
			100.0 * sr["angle_final"] / sr["max_angle"], sr["amount_final"]])

		var saved_assist: float = v.get("steering_spin_assist")
		v.set("steering_spin_assist", 1000.0)
		await _accelerate_to(v, TARGET_SPEED * 3.6)
		var sr0 := await _steer_test(s)
		_log("%s | 满舵(关防滑)：到 50%% 转角 %.2f s，到 90%% %.2f s | 反打 %d/%d 帧 | 终态转角 %.1f°/%.1f° (%.0f%%) | steering_amount %.2f | 前轮峰值侧偏 %.3f rad" % [
			car_id, sr0["t50"], sr0["t90"], sr0["pushbacks"], STEER_FRAMES,
			rad_to_deg(sr0["angle_final"]), rad_to_deg(sr0["max_angle"]),
			100.0 * sr0["angle_final"] / sr0["max_angle"], sr0["amount_final"], sr0["max_slip"]])
		v.set("steering_spin_assist", saved_assist)

		var c1 := await _corner_test(s)
		_log("%s | 弯道：转角 %.1f°±%.2f(p-p %.2f°) | 前侧偏 %.3f±%.3f rad | 后侧偏 %.3f rad | 轮胎力 fx %.0f±%.0f N | 载荷 %.0f N | 抓地利用率 %.2f±%.2f | 介入 %d/%d 帧 | 横向clamp %d/240 | 车身高 p-p %.1f mm | 横摆 %.2f rad/s" % [
			car_id, c1["angle"]["mean"], c1["angle"]["std"], c1["angle"]["p2p"],
			c1["slip_f"]["mean"], c1["slip_f"]["std"], c1["slip_r"]["mean"],
			c1["fx"]["mean"], c1["fx"]["std"], c1["load"]["mean"],
			c1["grip"]["mean"], c1["grip"]["std"], c1["assist_frames"], 240,
			c1["lat_clamped"],
			c1["body_y"]["p2p"] * 1000.0, c1["yaw"]["mean"]])
		var p: Dictionary = c1["probe"]
		if not p.is_empty():
			_log("    弯道内态：轮局部速度 %s (模 %.2f) | 前轮转角 %.1f° | 侧偏 x %.4f | fx %.0f N (钳位上限 %.0f N)" % [
				str(p["lv"]), p["lvl"], p["steer_deg"], p["slip_x"], p["fx"], p["max_x"]])

		var bt := await _brake_test(s)
		_log("%s | 刹车：%.0f km/h 全力刹 → 减速度 %.2f m/s² (%.2f g)" % [
			car_id, bt["v0"], bt["decel"], bt["g"]])

		var dt := await _drift_test(s)
		var rec := "%.2f s" % dt["t_recover"] if dt["t_recover"] >= 0.0 else "未回正(%.1f s 时横摆 %.2f)" % [float(dt["frames"]) / 120.0, dt["yaw_end"]]
		_log("%s | 手刹漂移反打：漂移峰值横摆 %.2f → 反打起点 %.2f rad/s | 反打 0.5 s 横摆 %.2f rad/s | 回正 %s | 漂移末 %.0f km/h 车身侧偏 %.0f° | 反打起点锁角 %.1f° (静态 %.1f°)" % [
			car_id, dt["yaw_peak"], dt["yaw_start"], dt["yaw_05"], rec,
			dt["drift_kmh"], dt["body_slip"],
			rad_to_deg(dt["lock_start"]), rad_to_deg(dt["max_steer"])])

		if _extra:
			var ld := await _landing_test(s)
			_log("%s | 落地 %.0f mm：车身振荡 %.1f Hz，p-p %.1f mm，压缩 p-p %.1f mm" % [
				car_id, ld["y"]["p2p"] * 1000.0, ld["freq"], ld["y"]["p2p"] * 1000.0, ld["comp"]["p2p"]])

		world.remove_child(s)
		s.queue_free()
		await process_frame
		for i in 20:
			await process_frame

	if _extra:
		## --- 起伏赛道：同一个测量跑在有坡有弯的路面上 ---
		var scene: PackedScene = load("res://scenes/main.tscn")
		if scene == null:
			print("[HAND] FAIL: cannot load main scene")
			quit(1)
			return
		main = scene.instantiate()
		get_root().add_child(main)
		await process_frame
		for car_id in CARS:
			if not _car_filter.is_empty() and not _car_filter.has(car_id):
				continue
			main._on_start_requested("atoll", car_id)
			if not await _wait_driving():
				continue
			var s2 = main.session
			var v2: Vehicle = s2.vehicle
			for i in 90:
				await physics_frame
			# 起步倒计时结束（GO）才给驱动输入
			var go_guard := 0
			while not s2.racing and go_guard < 600:
				await process_frame
				go_guard += 1
			await _accelerate_to(v2, 55.0)
			var w2: Wheel = v2.front_left_wheel
			var d3 := []
			var comp := []
			var fy := []
			for i in 300:
				await physics_frame
				if w2.is_colliding():
					var mount := w2.global_position
					var hit := w2.get_collision_point()
					d3.append(((mount.distance_to(hit) - w2.tire_radius) - ((mount.y - hit.y) - w2.tire_radius)) * 1000.0)
				comp.append(w2.current_compression)
				fy.append(w2.spring_force)
			var d3s := _stats(d3)
			var cs := _stats(comp)
			var fs := _stats(fy)
			_log("%s | ALPINE PASS 山路 %.0f km/h：三维距离偏差 %.2f mm p-p (均值 %.2f) | 压缩 %.1f±%.1f mm (p-p %.1f) | 弹簧力 %.0f±%.0f N" % [
				car_id, v2.speed * 3.6, d3s["p2p"], d3s["mean"],
				cs["mean"], cs["std"], cs["p2p"], fs["mean"], fs["std"]])
			main._exit_to_menu()
			await process_frame
			for i in 20:
				await process_frame

	print("[HAND] DONE")
	quit(0)
