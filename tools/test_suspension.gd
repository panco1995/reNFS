extends SceneTree
## 悬挂穿模门禁：轮胎在落地 / 急刹时会不会插进车身。
##
## GEVP 的悬挂是射线模型，轮子没有实体碰撞体，视觉轮子的位置由射线长度决定
## （addons/gevp/scripts/wheel.gd: wheel_node.position.y = min(0, -spring_current_length)），
## 所以悬挂一压缩，轮胎就相对车身上抬：
##
##     上抬量 = 行程 × (1 - rest) - 当前弹簧长度
##
## 胎顶一旦高过翼子板就会「插进车身」。每辆车的轮拱余量（NFS5 车模差别很大，
## gt1 前轮只剩 7.5 mm）由 tools/measure_arch_gaps.mjs 实测并写进
## generated/arch_gaps.json，本门禁在真实场景里跑落地与急刹，量实测上抬量，
## 核对它有没有超过余量。
##
## 用法：godot --headless --fixed-fps 60 --path . -s res://tools/test_suspension.gd

const CARS := ["gt1", "356_1", "914", "996", "m5"]
const TRACK := "skidpad"
const DROP_HEIGHT := 2.5     # 落地测试的落差（米）
const THROTTLE_FRAMES := 240 # 加速帧数（4 秒 @60fps）
const BRAKE_FRAMES := 150    # 刹车采样帧数（2.5 秒）
const GAP_FILE := "res://generated/arch_gaps.json"

var main: Node
var failed := false
var gaps: Dictionary = {}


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


## 某个轴的轮胎上抬量（相对静态姿态，向上为正）。取该轴两个轮子的最大值。
func _rise(session, axle: String) -> float:
	var veh = session.vehicle
	var rest: float = veh.front_resting_ratio if axle == "front" else veh.rear_resting_ratio
	var worst := -1.0e9
	for w in veh.wheel_array:
		var wheel := w as Wheel
		if wheel == null:
			continue
		var is_front: bool = (w == veh.front_left_wheel or w == veh.front_right_wheel)
		if (axle == "front") != is_front:
			continue
		var static_len: float = wheel.spring_length * (1.0 - rest)
		worst = maxf(worst, static_len - wheel.spring_current_length)
	return worst


## 设计上允许的最大上抬量：行程 × (1 - rest)。
func _design_rise(session, axle: String) -> float:
	var veh = session.vehicle
	var length: float = veh.front_spring_length if axle == "front" else veh.rear_spring_length
	var rest: float = veh.front_resting_ratio if axle == "front" else veh.rear_resting_ratio
	return length * (1.0 - rest)


## 把车放到半空让它自由落下，量落地瞬间的上抬量。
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
	var impact := false
	for i in 180:
		await process_frame
		front = maxf(front, _rise(session, "front"))
		rear = maxf(rear, _rise(session, "rear"))
		if not impact and v.get_wheel_contact_count() >= 3:
			impact = true
	return {"front": front, "rear": rear, "impact": impact}


## 先加速到速度再急刹，量刹车点头时的上抬量。
func _braking_test(session) -> Dictionary:
	session.reset_car()
	await _frames(90)
	Input.action_press("throttle")
	for i in THROTTLE_FRAMES:
		await process_frame
	var speed_kmh: float = session.vehicle.speed * 3.6
	Input.action_release("throttle")
	Input.action_press("brake")
	var front := -1.0e9
	var rear := -1.0e9
	for i in BRAKE_FRAMES:
		await process_frame
		front = maxf(front, _rise(session, "front"))
		rear = maxf(rear, _rise(session, "rear"))
	Input.action_release("brake")
	return {"front": front, "rear": rear, "speed": speed_kmh}


func _wait_driving(max_frames: int = 1500) -> bool:
	var waited := 0
	while waited < max_frames:
		if main.state == 2 and main.session != null and main.session.is_active:
			return true
		await process_frame
		waited += 1
	return false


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

	var scene: PackedScene = load("res://scenes/main.tscn")
	if scene == null:
		print("[SUSP] FAIL: cannot load main scene")
		quit(1)
		return
	main = scene.instantiate()
	get_root().add_child(main)
	await _frames(40)

	for car_id in CARS:
		main._on_start_requested(TRACK, car_id)
		if not await _wait_driving():
			_check(false, "%s: session did not start" % car_id)
			break
		var s = main.session
		var v: Vehicle = s.vehicle
		await _frames(120) # 静置，让悬挂稳定
		var gap: Dictionary = gaps.get(car_id, {})
		_log("%s: arch gap front = %.1f mm, rear = %.1f mm | design rise front = %.1f mm, rear = %.1f mm" % [
			car_id, float(gap.get("front", 0.0)) * 1000.0, float(gap.get("rear", 0.0)) * 1000.0,
			_design_rise(s, "front") * 1000.0, _design_rise(s, "rear") * 1000.0])

		var land := await _landing_test(s, v)
		_check(land["impact"], "%s: landing test actually hit the ground" % car_id)
		_log("%s landing: rise front = %.1f mm, rear = %.1f mm" % [
			car_id, land["front"] * 1000.0, land["rear"] * 1000.0])
		_check(land["front"] <= float(gap.get("front", 0.0)) + 1e-6,
			"%s: landing keeps the front tyres below the fender (%.1f mm rise, %.1f mm gap)" % [
				car_id, land["front"] * 1000.0, float(gap.get("front", 0.0)) * 1000.0])
		_check(land["rear"] <= float(gap.get("rear", 0.0)) + 1e-6,
			"%s: landing keeps the rear tyres below the fender (%.1f mm rise, %.1f mm gap)" % [
				car_id, land["rear"] * 1000.0, float(gap.get("rear", 0.0)) * 1000.0])

		var brake := await _braking_test(s)
		_log("%s braking from %.0f km/h: rise front = %.1f mm, rear = %.1f mm" % [
			car_id, brake["speed"], brake["front"] * 1000.0, brake["rear"] * 1000.0])
		_check(brake["front"] <= float(gap.get("front", 0.0)) + 1e-6,
			"%s: hard braking keeps the front tyres below the fender (%.1f mm rise, %.1f mm gap)" % [
				car_id, brake["front"] * 1000.0, float(gap.get("front", 0.0)) * 1000.0])
		_check(brake["rear"] <= float(gap.get("rear", 0.0)) + 1e-6,
			"%s: hard braking keeps the rear tyres below the fender (%.1f mm rise, %.1f mm gap)" % [
				car_id, brake["rear"] * 1000.0, float(gap.get("rear", 0.0)) * 1000.0])

		main._exit_to_menu()
		await _frames(20)

	if failed:
		print("[SUSP] RESULT: FAILED")
		quit(1)
	else:
		print("[SUSP] RESULT: ALL PASSED")
		quit(0)
