extends SceneTree
## 相机门禁：视角表自洽 / 鼠标行为 / 视角切换 / FOV 恒定 / 车身显隐 / 机位距离恒定 /
## 拍照模式（相机脱离车自由飞行）。
##
## 移植自 dirt-rally 的 tools/test_camera.gd，按 reNFS 的结构改写：
##   鼠标面用一台静止的假车（纯 Node3D）单独测 —— 车一动不动，
##   镜头夹角的变化就只可能来自鼠标，测得准。
##   视角面与距离面用真实主场景（真车 + 真赛道）测。
##   拍照面同样用真实主场景测（要真车、真物理：判据是「车瞬移而相机不动」）。
##
## 为什么要有这个门禁：
##   视角表里写死的那些值（FOV / 距离 / 鼠标模式）一旦被「顺手改一下」，
##   游戏里只表现为「手感不对」，不会报错，很容易被当成手感慢慢改回去。
##   所以在这里钉死。
##
## 跑法:
##   godot --headless --fixed-fps 60 --path . -s res://tools/test_camera.gd

# --- 鼠标面 ---
const L_SETTLE := 26         ## 切视角后等过渡结束（0.32 s ≈ 20 帧，留余量）
const L_MEASURE := 4          ## 喂完鼠标后等几帧再量（相机的 _process 要跑过一帧）
const L_TOL := 1.5            ## 角度容差（度）
const L_PIXELS := 100.0       ## 喂给鼠标的横向位移（像素）
const L_EXPECT_DEG := 12.0    ## 100 px × 标准档 0.12 度/像素 = 12 度

# --- 视角面 ---
const V_CYCLE_FRAMES := 24    ## 每个视角停留的帧数
const V_SETTLE := 26         ## 切视角后等过渡结束

# --- 距离面 ---
const D_DRIVE_FRAMES := 600   ## 全油门 10 s
const D_SAMPLE_EVERY := 15
const D_TOL := 0.15           ## 距离容差（米）

var _bad := 0
var _failures: Array = []

## 玩家自己的设置：门禁里会改视角与灵敏度，跑完原样写回去。
var _saved_view := 0
var _saved_enabled := 0
var _saved_sens := 0
var _saved_recenter := 0


func _initialize() -> void:
	print("=== 相机门禁 ===")
	print("  视角表: 每项参数齐全   鼠标模式标对了")
	print("  鼠标面: 车外绕车身转   引擎盖钉死   纵向位移无效   切视角偏转清零")
	print("  视角面: V 键轮得完   FOV 与速度无关   车身显隐跟得上   驾驶员头盔显隐跟得上")
	print("  车内面: 机位在眼点   方向盘跟前轮转   手跟方向盘走")
	print("  距离面: 任何车速下 镜头离车的距离都等于视角表写死的值")
	print("  拍照面: P 键进出   相机脱离车   车不被驾驶输入驱动   能上下转   退出后回到车")
	await _run()


func _fail(msg: String) -> void:
	_bad += 1
	_failures.append(msg)
	print("✗ %s" % msg)


func _ok(msg: String) -> void:
	print("✓ %s" % msg)


func _run() -> void:
	_saved_view = LookSettings.value_of(LookSettings.Opt.VIEW)
	_saved_enabled = LookSettings.value_of(LookSettings.Opt.ENABLED)
	_saved_sens = LookSettings.value_of(LookSettings.Opt.SENSITIVITY)
	_saved_recenter = LookSettings.value_of(LookSettings.Opt.RECENTER)

	_check_view_table()
	_check_interiors()
	await _run_mouse()
	await _run_scene()

	# 门禁不能改人家改好的设置：原样写回去。
	LookSettings.set_value(LookSettings.Opt.VIEW, _saved_view)
	LookSettings.set_value(LookSettings.Opt.ENABLED, _saved_enabled)
	LookSettings.set_value(LookSettings.Opt.SENSITIVITY, _saved_sens)
	LookSettings.set_value(LookSettings.Opt.RECENTER, _saved_recenter)
	LookSettings.refresh()

	print("")
	print("RESULT: " + ("FAILED (%d)" % _bad if _bad > 0 else "ALL PASSED"))
	quit(1 if _bad > 0 else 0)


# ======================================================================
# 视角表自洽
# ======================================================================

## 视角表标错了不会报错 —— 只是引擎盖视角也会跟着鼠标乱晃，
## 玩家一眼就能看出来的 bug，钉死。
func _check_view_table() -> void:
	var bad := ""
	for spec: Dictionary in CameraRig.VIEWS:
		var id := str(spec.get("id", ""))
		var kind := str(spec.get("kind", ""))
		var look := str(spec.get("look", ""))
		if id == "" or str(spec.get("name", "")) == "":
			bad += "有视角缺 id 或 name；"
			continue
		if not spec.has("fov"):
			bad += "视角 %s 缺 fov；" % id
		if look not in ["orbit", "fixed", "glance"]:
			bad += "视角 %s 的 look 模式 %s 不是已知模式；" % [id, look]
			continue
		if kind == "attached" and look == "orbit":
			bad += "视角 %s（%s）是第一人称，不能用 orbit；" % [id, kind]
		if kind == "follow":
			for key in ["distance", "height", "look_ahead"]:
				if not spec.has(key):
					bad += "视角 %s 缺 %s；" % [id, key]
	var hood := ""
	var cockpit: Dictionary = {}
	for i in CameraRig.VIEWS.size():
		var spec: Dictionary = CameraRig.VIEWS[i]
		if str(spec["id"]) == "hood":
			hood = str(spec.get("look", ""))
		if str(spec["id"]) == "cockpit":
			cockpit = spec
	if hood != "fixed":
		bad += "引擎盖的 look 模式是 %s，应为 fixed（视角钉死不动）；" % hood
	# 车内视角的专项检查：它跟别的视角不一样，参数错了不会报错，只是「看着不对」
	if cockpit.is_empty():
		bad += "视角表里没有 cockpit（车内视角）；"
	else:
		if str(cockpit.get("kind", "")) != "attached":
			bad += "车内视角的 kind 应为 attached（跟着车身侧倾俯仰）；"
		if bool(cockpit.get("hide_body", true)):
			bad += "车内视角不该藏车身（藏了就看不到方向盘和仪表台）；"
		if str(cockpit.get("look", "")) != "glance":
			bad += "车内视角的 look 模式应为 glance（原地扭头看侧后方）；"
		if float(cockpit.get("near", 1.0)) > 0.1:
			bad += "车内视角的近平面太大（%.3f m），仪表台会被切掉；" % float(cockpit.get("near", 1.0))
		if float(cockpit.get("look_down", 0.0)) <= 0.0:
			bad += "车内视角没有视线俯角，看不到仪表台；"
		if not bool(cockpit.get("interior", false)):
			bad += "车内视角的机位应来自车模（interior），不该用固定偏移；"
	if bad != "":
		_fail("[视角表] " + bad)
	else:
		_ok("[视角表] %d 个视角参数齐全、鼠标模式标对了" % CameraRig.VIEWS.size())


func _index_of(view_id: String) -> int:
	for i in CameraRig.VIEWS.size():
		if str(CameraRig.VIEWS[i]["id"]) == view_id:
			return i
	return 0


## 两个钟表角之间的差（度），取 ±180 内的最短差。
func _ang_diff(a: float, b: float) -> float:
	var d := fmod(a - b + 540.0, 360.0) - 180.0
	return d


# ======================================================================
# 五车驾驶位（不改已有门禁覆盖的核心路径，这里只补一条新事实）
# ======================================================================

## 五辆车的驾驶位必须在**方向盘那一侧**。
##
## 车模资产 2026-12-18 把五车从右舵改成左舵：方向盘、仪表、
## 座椅整体搬到车的另一侧，但座椅零件名 Interior_Seat_L_* / Seat_R_*
## 里的 L / R 只是标签、没跟着改。写死 Seat_L 的话，哪天资产再改一次
## 方向盘方向，眼点就会坐到副驾去 —— 而且游戏里看得很正常，
## 只是「方向盘不在眼前」。所以这里按方向盘位置反推驾驶侧，五车全查。
##
## 直接建车模 + 内饰，不开赛道：五份 GLB 加载几秒钟就跑完，
## 比开五局比赛快得多，也不会跟别的门禁抢赛道资源。
func _check_interiors() -> void:
	var bad := ""
	var sides: Array = []
	for cid: String in CarSpecs.CAR_ORDER:
		var spec: Dictionary = CarSpecs.CARS[cid]
		## 眼点的逐车微调（CarSpecs 的 cockpit_eye）
		var eye_offset: Vector3 = spec.get("cockpit_eye", Vector3.ZERO)
		var model := CarModel.build(str(spec["glb"]), cid)
		if model.is_empty():
			bad += "%s 载入车模失败；" % cid
			continue
		var body: Node3D = model["body"]
		var interior := CarInterior.build(body,
			float(spec.get("max_rpm", 8000.0)),
			float(spec.get("gauge_speed_full", 320.0)),
			eye_offset)
		var wheel_x: float = interior.wheel_center().x
		var seat_x: float = interior.driver_seat_x()
		var eye: Vector3 = interior.driver_eye()
		var eye_x: float = eye.x
		# 眼点：微调必须真的加上，而且只加该加的量。
		#
		# 微调量在 CarSpecs 的 cockpit_eye 里逐车给（前后 / 上下）。
		# 「没微调」不会报错，只是眼点回到座椅推算的基准值 —— 那种位置多半
		# 看不见路、或者陷进座舱里，所以这里把「微调确实生效」钉死。
		if eye_offset == Vector3.ZERO:
			bad += "%s 没有 cockpit_eye 微调（眼点会停在座椅基准上）；" % cid
		if eye.distance_to(interior.driver_eye_base() + eye_offset) > 0.001:
			bad += "%s 的眼点不是「座椅基准 + 微调」（%s）；" % [cid, str(eye)]
		# 离地高度：抓「y / z 搞混」这类换算错误（y 会变成 −0.06 之类）
		if eye.y < 0.80 or eye.y > 1.45:
			bad += "%s 的眼点离地高度离谱（%.3f m）；" % [cid, eye.y]
		# 眼点必须在方向盘轮心**后面**：驾驶员总是坐在轮子后面，
		# 往前挪过头会变成「坐在方向盘上」。
		if eye.z < interior.wheel_center().z + 0.1:
			bad += "%s 的眼点跑到方向盘前面去了（眼点 z=%.3f，轮心 z=%.3f）；" % [
				cid, eye.z, interior.wheel_center().z]
		sides.append("%s:%s" % [cid, "左" if interior.driver_side() < 0.0 else "右"])
		if absf(wheel_x) < 0.05:
			bad += "%s 方向盘轮心在车辆中轴上（x=%.3f），左右没法判；" % [cid, wheel_x]
		elif signf(seat_x) != signf(wheel_x):
			bad += "%s 驾驶位和方向盘不在同一侧（座椅 x=%.3f，方向盘 x=%.3f）；" % [
				cid, seat_x, wheel_x]
		elif signf(eye_x) != signf(wheel_x):
			bad += "%s 眼点和方向盘不在同一侧（眼点 x=%.3f，方向盘 x=%.3f）；" % [
				cid, eye_x, wheel_x]
		elif absf(seat_x - wheel_x) > 0.2:
			bad += "%s 驾驶位离方向盘太远（%.3f m）；" % [cid, absf(seat_x - wheel_x)]
		# 速度表：空挡 0 km/h 应指 225°（7:30），满量程应指 135°（4:30）
		# Model Y 没有仪表盘（资产里就没有 Interior_Gauge_*），整条跳过。
		var speed_full := float(spec.get("gauge_speed_full", 320.0))
		var speed_idx := -1
		var any_needle := false
		for i in 8:
			var kind := interior.needle_kind(i)
			if kind == "":
				continue
			any_needle = true
			if kind == "speed":
				speed_idx = i
				break
		if any_needle and speed_idx < 0:
			bad += "%s 有仪表指针但认不出速度表；" % cid
		elif speed_idx >= 0:
			interior.update(0.0, 0.0, 0.0)
			var c0 := interior.needle_clock(speed_idx)
			interior.update(0.0, speed_full, 0.0)
			var c1 := interior.needle_clock(speed_idx)
			if absf(_ang_diff(c0, 225.0)) > 3.0:
				bad += "%s 速度表空挡没指 225°（指了 %.1f°）；" % [cid, c0]
			elif absf(_ang_diff(c1, 135.0)) > 3.0:
				bad += "%s 速度表满量程没指 135°（指了 %.1f°）；" % [cid, c1]
		body.free()
	if bad != "":
		_fail("[车内] " + bad)
	else:
		_ok("[车内] 五辆车的驾驶位都跟方向盘同侧，眼点 = 座椅基准 + 逐车微调（%s）" % ", ".join(sides))


# ======================================================================
# 鼠标面：一台不会动的假车
# ======================================================================

## 喂一个合成的鼠标位移。
func _feed_mouse(rig: CameraRig, rel: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.relative = rel
	rig._unhandled_input(ev)


## 相机相对车的水平偏移（XZ 平面），以及它的方位角（度）。
##
## 方位角用 atan2(x, z)：机位在车正后方时是 0，
## 鼠标往右移（_look_yaw 变负）时方位角也跟着变负 —— 一一对应。
func _offset_angle(rig: CameraRig, car: Node3D) -> float:
	var off := rig.global_position - car.global_position
	return rad_to_deg(atan2(off.x, off.z))


func _offset_len(rig: CameraRig, car: Node3D) -> float:
	var off := rig.global_position - car.global_position
	return Vector2(off.x, off.z).length()


## 相机视线的仰角（度）：抬头为正。
func _pitch_of(rig: CameraRig) -> float:
	var fwd := -rig.global_transform.basis.z
	return rad_to_deg(asin(clampf(fwd.y, -1.0, 1.0)))


## 相机视线的偏航角（度）：0 = 朝 −Z。
func _yaw_of(rig: CameraRig) -> float:
	var fwd := -rig.global_transform.basis.z
	return rad_to_deg(atan2(-fwd.x, -fwd.z))


func _run_mouse() -> void:
	# 测量期间把「停手回中」关掉：回中会在停手 0.45 s 之后把偏转慢慢拉回 0，
	# 测出来的角度会偏小，偏小多少还取决于测量落在哪一帧 —— 断言就钉不死了。
	LookSettings.set_value(LookSettings.Opt.ENABLED, 0)   # 0 = 开
	LookSettings.set_value(LookSettings.Opt.SENSITIVITY, 2)  # 标准档 0.12 度/像素
	LookSettings.set_value(LookSettings.Opt.RECENTER, 1)  # 1 = 关（回中）
	LookSettings.refresh()

	var car := Node3D.new()
	car.name = "FakeCar"
	root.add_child(car)
	var rig := CameraRig.new()
	rig.name = "TestRig"
	root.add_child(rig)
	rig.setup(car, _index_of("close"))

	await _frames(L_SETTLE)
	rig.set_view(_index_of("close"))
	await _frames(L_SETTLE)

	# --- 车外：横向 = 绕着车身转 ---
	var a0 := _offset_angle(rig, car)
	var d0 := _offset_len(rig, car)
	_feed_mouse(rig, Vector2(0, 200))  # 纵向位移
	await _frames(L_MEASURE)
	var a_vp := _offset_angle(rig, car)
	if absf(a_vp - a0) > 0.01:
		_fail("[鼠标] 车外视角的纵向位移不该转镜头（方位角 %.2f° → %.2f°）" % [a0, a_vp])
	else:
		_ok("[鼠标] 车外视角的纵向位移完全无效（不能上下转）")

	_feed_mouse(rig, Vector2(L_PIXELS, 0))
	await _frames(L_MEASURE)
	var a1 := _offset_angle(rig, car)
	var d1 := _offset_len(rig, car)
	if absf(absf(a1 - a0) - L_EXPECT_DEG) > L_TOL:
		_fail("[鼠标] 车外横移 %.0f px，机位只转了 %.2f°，应为 %.0f°（绕车身转，不是原地扭头）" % [
			L_PIXELS, absf(a1 - a0), L_EXPECT_DEG])
	else:
		_ok("[鼠标] 车外横移 %.0f px，机位绕车身转了 %.2f°（期望 %.0f°）" % [
			L_PIXELS, absf(a1 - a0), L_EXPECT_DEG])
	if absf(d1 - d0) > 0.05:
		_fail("[鼠标] 绕车身转的时候距离变了（%.2f m → %.2f m）" % [d0, d1])
	else:
		_ok("[鼠标] 绕车身转的过程中距离恒定（%.2f m）" % d1)

	# --- 车外：限幅 180° ---
	_feed_mouse(rig, Vector2(5000, 0))
	await _frames(L_MEASURE)
	var a2 := _offset_angle(rig, car)
	if absf(absf(a2 - a0) - 180.0) > L_TOL:
		_fail("[鼠标] 车外视角没顶到 180° 上限（转了 %.2f°）" % absf(a2 - a0))
	else:
		_ok("[鼠标] 车外视角顶在 180°（绕到车头正前方）")

	# --- 切到引擎盖：鼠标完全不管用 ---
	rig.set_view(_index_of("hood"))
	await _frames(L_SETTLE)
	var p0 := rig.global_position
	var b0 := rig.global_transform.basis
	_feed_mouse(rig, Vector2(400, 0))
	await _frames(L_MEASURE)
	var p1 := rig.global_position
	var b1 := rig.global_transform.basis
	if p0.distance_to(p1) > 0.001 or b0.get_rotation_quaternion().angle_to(b1.get_rotation_quaternion()) > 0.001:
		_fail("[鼠标] 引擎盖视角的鼠标位移不该动镜头（机位动了 %.4f m）" % p0.distance_to(p1))
	else:
		_ok("[鼠标] 引擎盖视角鼠标完全不管用（机位与朝向一动不动）")

	# --- 车内视角：横向 = 原地扭头（机位不动，只转视线） ---
	rig.set_cockpit_eye(Vector3(0.3, 1.0, 0.0))
	rig.set_view(_index_of("cockpit"))
	await _frames(L_SETTLE)
	var cp0 := rig.global_position
	var cf0 := -rig.global_transform.basis.z
	_feed_mouse(rig, Vector2(0, 200))  # 纵向位移
	await _frames(L_MEASURE)
	var cp1 := rig.global_position
	if cp0.distance_to(cp1) > 0.001:
		_fail("[鼠标] 车内视角的纵向位移不该动镜头（机位动了 %.4f m）" % cp0.distance_to(cp1))
	else:
		_ok("[鼠标] 车内视角的纵向位移完全无效（不能上下看）")
	_feed_mouse(rig, Vector2(L_PIXELS, 0))
	await _frames(L_MEASURE)
	var cp2 := rig.global_position
	var cf2 := -rig.global_transform.basis.z
	var yaw_delta := rad_to_deg(cf0.angle_to(cf2))
	if cp0.distance_to(cp2) > 0.001:
		_fail("[鼠标] 车内视角是原地扭头，机位不该移动（动了 %.4f m）" % cp0.distance_to(cp2))
	elif absf(yaw_delta - L_EXPECT_DEG) > L_TOL:
		_fail("[鼠标] 车内视角横移 %.0f px，视线只转了 %.2f°，应为 %.0f°" % [
			L_PIXELS, yaw_delta, L_EXPECT_DEG])
	else:
		_ok("[鼠标] 车内视角横移 %.0f px，原地扭头 %.2f°（机位不动）" % [L_PIXELS, yaw_delta])
	# 限幅 60°：喂一个夸张的位移，视线不能超过上限
	_feed_mouse(rig, Vector2(5000, 0))
	await _frames(L_MEASURE)
	var cf3 := -rig.global_transform.basis.z
	var yaw_max := rad_to_deg(cf0.angle_to(cf3))
	if absf(yaw_max - 60.0) > L_TOL:
		_fail("[鼠标] 车内视角没顶到 60° 上限（转了 %.2f°）" % yaw_max)
	else:
		_ok("[鼠标] 车内视角顶在 60°（扭头看侧后方的极限）")

	# --- 切回车外：偏转清零 ---
	# 切视角前机位被鼠标转到了 180°（绕到车头正前方），带着走的话
	# 切回来镜头会歪在一边，看着像 bug。
	rig.set_view(_index_of("close"))
	await _frames(L_SETTLE)
	var a3 := _offset_angle(rig, car)
	if absf(a3) > L_TOL:
		_fail("[鼠标] 切回车外后偏转没清零（机位方位角 %.2f°，应为 0°）" % a3)
	else:
		_ok("[鼠标] 切视角后偏转清零（机位回到车后正方向）")

	rig.queue_free()
	car.queue_free()
	await _frames(2)


# ======================================================================
# 视角面 + 距离面：真实主场景
# ======================================================================

func _tap_key(code: int) -> void:
	var down := InputEventKey.new()
	down.physical_keycode = code
	down.keycode = code
	down.pressed = true
	Input.parse_input_event(down)
	await process_frame
	var up := InputEventKey.new()
	up.physical_keycode = code
	up.keycode = code
	up.pressed = false
	Input.parse_input_event(up)
	await process_frame


func _frames(n: int) -> void:
	for i in n:
		await process_frame


## 把车放到它正下方的地面上（跟游戏里出生点一个算法：地面高度 + 0.25 m）。
## 瞬移只挪水平位置时，车会留在原地的高度上 —— 路面下坡时就是悬空。
func _land_car(car: Vehicle) -> bool:
	var space := get_root().get_world_3d().direct_space_state
	var p := car.global_position
	var query := PhysicsRayQueryParameters3D.create(
		p + Vector3(0.0, 30.0, 0.0), p + Vector3(0.0, -30.0, 0.0))
	query.collision_mask = 1
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		return false
	var t := car.global_transform
	t.origin = Vector3(p.x, (hit.get("position", Vector3.ZERO) as Vector3).y + 0.25, p.z)
	var rid := car.get_rid()
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM, t)
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
	car.global_transform = t
	return true


func _run_scene() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _frames(20)

	main._on_start_requested("atoll", "gt1")
	var waited := 0
	while waited < 1500:
		if main.state == 2 and main.session != null and main.session.is_active:
			break
		await process_frame
		waited += 1
	if main.state != 2 or main.session == null or not main.session.is_active:
		_fail("[场景] 会话没能启动，视角面与距离面跳过")
		return

	var session: RaceSession = main.session
	var cam: CameraRig = session.camera
	var car: Vehicle = session.vehicle
	await _frames(60)  # 让悬挂稳定

	# --- 视角面：V 键轮得完 ---
	var seen := {}
	for i in CameraRig.VIEWS.size():
		await _tap_key(KEY_V)
		await _frames(4)
		seen[str(CameraRig.VIEWS[cam.view]["id"])] = true
	var missing := ""
	for spec: Dictionary in CameraRig.VIEWS:
		if not seen.has(str(spec["id"])):
			missing += "%s " % str(spec["id"])
	if missing != "":
		_fail("[视角] V 键没轮到这些视角：%s" % missing)
	else:
		_ok("[视角] V 键能轮完 %d 个视角" % CameraRig.VIEWS.size())

	# --- 视角面：FOV 与车身显隐 ---
	var fov_bad := ""
	var body_bad := ""
	var head_bad := ""
	for i in CameraRig.VIEWS.size():
		cam.set_view(i)
		await _frames(4)
		var spec: Dictionary = CameraRig.VIEWS[cam.view]
		var want_fov := float(spec["fov"])
		if absf(cam.fov - want_fov) > 0.01:
			fov_bad += "%s 的 FOV 是 %.1f，应为 %.1f；" % [str(spec["id"]), cam.fov, want_fov]
		var want_hidden := bool(spec.get("hide_body", false))
		var hidden: bool = session.body_mi == null or not session.body_mi.visible
		if hidden != want_hidden:
			body_bad += "%s 的车身%s，应为%s；" % [str(spec["id"]),
				"被藏起来了" if hidden else "还露着",
				"藏起来" if want_hidden else "露着"]
		## 驾驶员头盔：车内视角的机位就在眼点上，头盔必须藏；其它视角要露。
		## 引擎盖视角车身整个藏了，角色跟着一起没，头盔的 visible 标志仍应为「露」。
		var want_head := str(spec["id"]) != "cockpit"
		if session.driver == null:
			head_bad += "%s 这局没有驾驶员；" % str(spec["id"])
		else:
			var head := CarDriver.head_node(session.driver)
			if head == null:
				head_bad += "%s 找不到头盔节点 %s；" % [str(spec["id"]), CarDriver.HEAD_NODE]
			elif head.visible != want_head:
				head_bad += "%s 的头盔%s，应为%s；" % [str(spec["id"]),
					"露着" if head.visible else "被藏了",
					"露着" if want_head else "藏起来"]
	if fov_bad != "":
		_fail("[视角] " + fov_bad)
	else:
		_ok("[视角] 每个视角的 FOV 都等于视角表写死的值")
	if body_bad != "":
		_fail("[视角] " + body_bad)
	else:
		_ok("[视角] 第一人称视角藏车身、其它视角露车身")
	if head_bad != "":
		_fail("[视角] " + head_bad)
	else:
		_ok("[视角] 车内视角藏头盔、其它视角露头盔")

	# --- 车内视角：机位落在驾驶位，方向盘跟着前轮转 ---
	cam.set_view(_index_of("cockpit"))
	await _frames(V_SETTLE)
	var interior: CarInterior = session.interior
	var eye: Vector3 = interior.driver_eye()
	var eye_dist: float = cam.global_position.distance_to(car.global_transform * eye)
	if eye_dist > 0.05:
		_fail("[车内] 机位不在驾驶位眼点上（差 %.3f m，眼点 %s）" % [eye_dist, str(eye)])
	else:
		_ok("[车内] 机位落在驾驶位眼点 %s（偏差 %.3f m）" % [str(eye), eye_dist])
	# 眼点必须跟方向盘**同侧**：资产把五车从右舵改成左舵后，
	# 写死 Seat_L 就会坐到副驾去 —— 游戏里看得很正常，只是方向盘不在眼前。
	var live_wheel_x: float = interior.wheel_center().x
	if absf(live_wheel_x) < 0.05:
		_fail("[车内] 方向盘轮心在车辆中轴上（x=%.3f），左右没法判" % live_wheel_x)
	elif signf(eye.x) != signf(live_wheel_x):
		_fail("[车内] 眼点和方向盘不在同一侧（眼点 x=%.3f，方向盘 x=%.3f）" % [
			eye.x, live_wheel_x])
	else:
		_ok("[车内] 眼点和方向盘同侧（眼点 x=%.3f，方向盘 x=%.3f）" % [eye.x, live_wheel_x])
	if session.body_mi == null or not session.body_mi.visible:
		_fail("[车内] 车内视角不该把车身藏起来（看不到方向盘和仪表台）")
	else:
		_ok("[车内] 车内视角保留车身（内饰可见）")
	# 驾驶员：挂在 BodyModel 下、变换单位、头盔藏了、身体留着（握方向盘的手臂和腿可见）
	if session.driver == null:
		_fail("[车内] 这局没有驾驶员（CarSpecs.driver 缺失或资源不存在）")
	elif session.driver.get_parent() != session.body_mi:
		_fail("[车内] 驾驶员没挂在 BodyModel 下（挂在 %s）" % str(session.driver.get_parent()))
	elif not session.driver.transform.is_equal_approx(Transform3D.IDENTITY):
		_fail("[车内] 驾驶员变换不是单位（%s）" % str(session.driver.transform))
	else:
		var dhead := CarDriver.head_node(session.driver)
		var dbody := CarDriver.body_node(session.driver)
		if dhead == null or dbody == null:
			_fail("[车内] 驾驶员缺 %s / %s 节点" % [CarDriver.HEAD_NODE, CarDriver.BODY_NODE])
		elif dhead.visible:
			_fail("[车内] 车内视角没藏头盔（机位在眼点上，画面会被头盔壳包住）")
		elif not dbody.visible:
			_fail("[车内] 车内视角把驾驶员身体也藏了（看不到握方向盘的手臂）")
		else:
			_ok("[车内] 驾驶员在驾驶位，头盔已藏、身体保留")
	# 方向盘转角 = 前轮转角 × 转向比
	var hands: CarDriverHands = session.driver_hands
	var hand_before := Transform3D.IDENTITY
	if hands != null and hands.is_active():
		hand_before = hands.hand_pose("L")
	Input.action_press("steer_left")
	await _frames(50)
	var wheel_angle: float = interior.steering_angle()
	var road_angle: float = car.front_left_wheel.rotation.y
	var hand_after := Transform3D.IDENTITY
	var hand_stretch := 0.0
	if hands != null and hands.is_active():
		hand_after = hands.hand_pose("L")
		hand_stretch = maxf(hands.stretch("L"), hands.stretch("R"))
	Input.action_release("steer_left")
	if absf(wheel_angle) < 0.05:
		_fail("[车内] 打左舵时方向盘没转（转角 %.3f rad）" % wheel_angle)
	elif signf(wheel_angle) != signf(road_angle):
		_fail("[车内] 方向盘与前轮转向方向相反（方向盘 %.3f rad，前轮 %.3f rad）" % [
			wheel_angle, road_angle])
	else:
		_ok("[车内] 方向盘跟着前轮转（方向盘 %.1f°，前轮 %.1f°）" % [
			rad_to_deg(wheel_angle), rad_to_deg(road_angle)])
	# 手跟方向盘：握着轮缘的手必须跟着转，而且不能被拉离轮缘
	if hands == null or not hands.is_active():
		_fail("[车内] 手跟方向盘的 IK 没建起来（driver_hands=%s）" % str(hands))
	else:
		var hand_moved := hand_after.origin.distance_to(hand_before.origin)
		if hand_moved < 0.05:
			_fail("[车内] 方向盘转了 %.1f°，握方向盘的手却没动（位移 %.3f m）" % [
				rad_to_deg(wheel_angle), hand_moved])
		elif hand_stretch > 1e-3:
			_fail("[车内] 手被拉离轮缘 %.1f mm" % (hand_stretch * 1000.0))
		else:
			_ok("[车内] 手跟着方向盘走（左手腕位移 %.3f m，离轮缘 %.2f mm）" % [
				hand_moved, hand_stretch * 1000.0])

	# --- 距离面：提速过程中距离恒定 ---
	#
	# 两个口径：
	#   1) 相机自测的机位距离（focus_distance_h）—— 跟机位用的是同一个车位置，
	#      所以它就是画面里的真实距离，必须严格等于视角表的值。
	#   2) 外部测量（机位 vs 车身变换）—— Godot 的 process_frame 在节点 _process
	#      **之前**发，此刻读到的机位是上一帧摆的，车身变换却已经是这一帧的，
	#      两者相减会凭空多出一帧的车速路程。所以外部口径允许「一帧的路程」，
	#      超出这个量就说明机位真的在随速度往后跑。
	# 起步倒计时结束（GO）再测加速段：倒计时期间油门被锁，车速拉不起来
	var go_guard := 0
	while not session.racing and go_guard < 900:
		await process_frame
		go_guard += 1
	var dist_bad := ""
	for view_id in ["close", "far"]:
		## 每个视角都从起跑点重新加速。第一段全油门 10 s 已经开出 ~300 m，
		## 弯道里不重置的话第二段就是在撞墙后的车上测的 ——
		## 车趴着不动，车速永远拉不起来，这一段判据就空转了（实测 0.1 m/s）。
		session.reset_car()
		cam.set_view(_index_of(view_id))
		await _frames(V_SETTLE)
		var want := float(CameraRig.VIEWS[cam.view]["distance"])
		Input.action_press("throttle")
		var worst := 0.0
		var worst_ext := 0.0
		var top_speed := 0.0
		for f in D_DRIVE_FRAMES:
			await process_frame
			if f % D_SAMPLE_EVERY == 0:
				worst = maxf(worst, absf(cam.focus_distance_h() - want))
				var off := cam.global_position - car.global_position
				var dh := Vector2(off.x, off.z).length()
				worst_ext = maxf(worst_ext, dh - want)
				top_speed = maxf(top_speed, car.speed)
		Input.action_release("throttle")
		# 外部口径允许的额外量：一帧（1/60 s）的车速路程
		var slack := top_speed / 60.0 + D_TOL
		if top_speed < 8.0:
			dist_bad += "%s 视角下车速没拉起来（%.1f m/s），判据空转；" % [view_id, top_speed]
		elif worst > D_TOL:
			dist_bad += "%s 视角的机位距离偏差 %.3f m（期望 %.2f m）；" % [view_id, worst, want]
		elif worst_ext > slack:
			dist_bad += "%s 视角的外部机位距离超出 %.2f m（实际 %.2f m，车速 %.1f m/s 时一帧路程 %.2f m）；" % [
				view_id, slack, want + worst_ext, top_speed, top_speed / 60.0]
		else:
			_ok("[距离] %s 视角：车速最高 %.1f m/s，机位距离一直是 %.2f m（自测偏差 %.3f m，外部偏差 %.3f m）" % [
				view_id, top_speed, want, worst, worst_ext])
	if dist_bad != "":
		_fail("[距离] " + dist_bad)

	await _check_photo_mode(main, session, cam, car)

	main.session.queue_free()
	main.session = null
	await _frames(2)


# ======================================================================
# 拍照模式：相机脱离车，自由飞行
# ======================================================================

## 拍照模式要钉死的几条事实（错了游戏里只会「看着不对劲」，不会报错）：
##   1) P 键进出，进模式时机位**接住当前视角**（不跳）；
##   2) 相机脱离车 —— 车瞬移，相机原地不动；
##   3) 驾驶输入被屏蔽 —— 踩油门车不加速（那几个键变成了相机的移动键）；
##   4) 相机能自由飞行，而且**能上下转**（普通视角刻意丢弃纵向位移）；
##   5) 退出后滑回车上的视角。
func _check_photo_mode(main: Node, session: RaceSession, cam: CameraRig, car: Vehicle) -> void:
	# 先把车停稳：拍照模式的机位断言要的是静止状态下的机位。
	session.reset_car()
	await _frames(40)

	# --- 0) 驾驶员头盔：车内视角藏头，进拍照模式（相机在车外）要露出来 ---
	if session.driver != null:
		cam.set_view(_index_of("cockpit"))
		await _frames(V_SETTLE)
		var head := CarDriver.head_node(session.driver)
		if head == null:
			_fail("[拍照] 找不到驾驶员头盔节点 %s" % CarDriver.HEAD_NODE)
		elif head.visible:
			_fail("[拍照] 车内视角没藏头盔")
		else:
			await _tap_key(KEY_P)
			await _frames(4)
			var shown := head.visible
			await _tap_key(KEY_P)
			await _frames(4)
			if not shown:
				_fail("[拍照] 拍照模式里头盔还藏着（相机在车外，头要露着）")
			elif head.visible:
				_fail("[拍照] 退出拍照模式后头盔没藏回去")
			else:
				_ok("[拍照] 车内视角藏头盔 → 拍照模式露头盔 → 退出后藏回去")

	cam.set_view(_index_of("close"))
	await _frames(V_SETTLE)

	var want_dist := float(CameraRig.VIEWS[cam.view]["distance"])
	var chase_dist := _offset_len(cam, car)
	if absf(chase_dist - want_dist) > 0.25:
		_fail("[拍照] 进场前机位就不对（离车 %.2f m，应为 %.2f m）" % [chase_dist, want_dist])
		return
	var before := cam.global_position

	# --- 1) P 键进入：机位接住当前视角 ---
	await _tap_key(KEY_P)
	await _frames(4)
	if not session.photo_mode or not cam.photo_mode():
		_fail("[拍照] P 键没进拍照模式")
		return
	var jump := cam.global_position.distance_to(before)
	if jump > 0.05:
		_fail("[拍照] 进拍照模式时机位跳了（%.3f m）" % jump)
	else:
		_ok("[拍照] P 键进入拍照模式，机位接住当前视角，没有跳")

	# --- 2) 相机脱离车：把车直接瞬移 40 m，相机必须原地不动 ---
	#
	# 瞬移走物理服务器（跟 reset_car 同一套写法）：在刚体上直接改
	# global_transform 会被下一帧的服务器状态覆盖回去，车会弹回原处。
	var cam_before := cam.global_position
	var car_before := car.global_position
	var rid := car.get_rid()
	var moved_to := car.global_transform
	moved_to.origin -= car.global_transform.basis.z * 40.0   # 往车头方向挪 40 m
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM, moved_to)
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
	car.global_transform = moved_to
	# 瞬移只挪了水平位置，高度没跟着路面走 —— 路面下坡时车会悬在半空。
	# 而且 body_set_state(TRANSFORM) 会给车身注入一股竖直假速度（实测 +2.5 m/s，
	# 跟新旧位置的高度差无关）：自由落体与弹跳的竖直速度都算进 car.speed，
	# 看起来就像「车在加速」。所以瞬移完把车放回它脚下的地面、清零速度，
	# 等它落到四轮贴地静止，再量车速 —— 那才是地面行驶。
	if not _land_car(car):
		_fail("[拍照] 瞬移后找不到地面，车悬空了")
		return
	await _frames(3)
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
	await _frames(30)
	var car_moved := car.global_position.distance_to(car_before)
	if car_moved < 5.0:
		_fail("[拍照] 车没被瞬移（只动了 %.1f m），判据空转" % car_moved)
	elif cam.global_position.distance_to(cam_before) > 0.25:
		_fail("[拍照] 车瞬移 %.1f m，相机却跟着跑了（%.2f m）" % [
			car_moved, cam.global_position.distance_to(cam_before)])
	else:
		_ok("[拍照] 车瞬移 %.1f m，相机原地不动（已脱离车）" % car_moved)

	# --- 3) 驾驶输入被屏蔽 ---
	#
	# 拍照模式里油门 / 刹车 / 转向 / 手刹是**相机的移动键**，
	# 车不该再被它们驱动（车自己滑行停下）。
	#
	# 光看「车速没涨」是查不出屏蔽坏没坏的：拍照模式本来就踩死了刹车
	# （下面 session.gd 里 vehicle.brake_input = 1.0），刹车能把车按住，
	# 油门有没有被屏蔽都一样不加速。所以这里直接查输入本身 ——
	# 油门键按着时，throttle_input 必须是 0。
	var speed_before := car.speed
	Input.action_press("throttle")
	await _frames(30)
	var speed_after := car.speed
	var throttle_leak := car.throttle_input
	Input.action_release("throttle")
	await _frames(2)
	if absf(throttle_leak) > 0.01:
		_fail("[拍照] 拍照模式里油门没被屏蔽（throttle_input = %.2f）" % throttle_leak)
	elif speed_after > speed_before + 0.5:
		_fail("[拍照] 拍照模式里踩油门车还在加速（%.2f → %.2f m/s）" % [speed_before, speed_after])
	else:
		_ok("[拍照] 拍照模式里驾驶输入被屏蔽（车速 %.2f → %.2f m/s）" % [speed_before, speed_after])

	# --- 4) 自由飞行：按住上升键，相机往上飞 ---
	var y_before := cam.global_position.y
	Input.action_press("handbrake")
	await _frames(45)
	Input.action_release("handbrake")
	await _frames(2)
	var rise := cam.global_position.y - y_before
	if rise < 2.0:
		_fail("[拍照] 按住上升键相机没飞起来（只升高了 %.2f m）" % rise)
	else:
		_ok("[拍照] 相机自由飞行：按住上升键升高了 %.2f m" % rise)
	# 松手后不许再自己滑：滑行距离要小
	#
	# 速度是「跟随」出来的（松手只是把目标速度归零），衰减慢的话相机会
	# 继续飘出去好几米 —— 看着像视角在自己动。这里钉死「松手就停」。
	var pos_at_release := cam.global_position
	await _frames(30)
	var glide := cam.global_position.distance_to(pos_at_release)
	if glide > 0.5:
		_fail("[拍照] 松手后相机还在自己滑（残余滑行 %.2f m）" % glide)
	else:
		_ok("[拍照] 松手后相机立刻停住（残余滑行 %.2f m）" % glide)

	# --- 5) 能上下转（普通视角是刻意丢弃纵向位移的，拍照模式不能丢） ---
	#
	# Godot 的鼠标位移是屏幕坐标：relative.y 为负 = 鼠标往上移。
	# 所以往上移（-200）应该抬头。
	#
	# 比的是**变化量**：进场时相机的俯角是从追尾视角继承来的（略微低头看车），
	# 绝对值带着那个偏移，比变化量才准。
	var pitch0 := _pitch_of(cam)
	_feed_mouse(cam, Vector2(0, -200))
	await _frames(L_MEASURE)
	var pitch1 := _pitch_of(cam)
	var pitch_delta := pitch1 - pitch0
	if absf(pitch_delta - L_EXPECT_DEG * 2.0) > L_TOL:
		_fail("[拍照] 鼠标上移 200 px 相机抬头 %.2f°，应为 %.0f°（纵向位移不该被丢弃）" % [
			pitch_delta, L_EXPECT_DEG * 2.0])
	else:
		_ok("[拍照] 鼠标上移 200 px，相机抬头 %.2f°（纵向位移没被丢弃）" % pitch_delta)
	# 限幅 85°：不能正好竖着看，竖了 basis 会翻
	#
	# 一次喂 200 px（24°），喂够 5 次就该顶到 85° 上限 ——
	# 不能一次喂几千像素：那种位移被「不是人手动的」守卫丢掉了。
	for i in 5:
		_feed_mouse(cam, Vector2(0, -200))
		await _frames(L_MEASURE)
	var pitch_max := _pitch_of(cam)
	if pitch_max > 86.0 or pitch_max < 84.0:
		_fail("[拍照] 俯仰没限在 85°（抬头 %.1f°）" % pitch_max)
	else:
		_ok("[拍照] 俯仰限在 %.1f°（上限 85°，不会万向节翻滚）" % pitch_max)
	# 超大位移（失焦补发 / 光标瞬移）要被丢掉：不然视角会猛地甩一下
	var yaw_before := _yaw_of(cam)
	_feed_mouse(cam, Vector2(5000, 0))
	await _frames(L_MEASURE)
	if absf(_yaw_of(cam) - yaw_before) > 0.5:
		_fail("[拍照] 超大鼠标位移被照单全收了（视角转了 %.1f°）" % absf(_yaw_of(cam) - yaw_before))
	else:
		_ok("[拍照] 超大鼠标位移被丢掉（失焦补发不会甩视角）")

	# --- 6) P 键退出：滑回车上的视角 ---
	await _tap_key(KEY_P)
	await _frames(V_SETTLE)
	if session.photo_mode or cam.photo_mode():
		_fail("[拍照] P 键没退出拍照模式")
		return
	var back_dist := _offset_len(cam, car)
	if absf(back_dist - want_dist) > 0.25:
		_fail("[拍照] 退出后相机没回到追尾机位（离车 %.2f m，应为 %.2f m）" % [back_dist, want_dist])
	else:
		_ok("[拍照] P 键退出拍照模式，相机滑回追尾机位（离车 %.2f m）" % back_dist)
	# 退出后相机要重新跟着车走
	var car_after := car.global_position
	session.reset_car()
	await _frames(10)
	if cam.global_position.distance_to(car_after) < 2.0:
		_fail("[拍照] 退出后相机不再跟着车（车瞬移，相机没动）")
	else:
		_ok("[拍照] 退出拍照模式后相机重新跟着车走")

	# --- 7) U 键：整个 HUD 藏起来 / 放回来 ---
	#
	# 拍照要的是一张干净画面 —— 小地图、速度表、操作提示条、toast 都得没。
	# 藏的是 HUD 的 root 整层，所以这里看 root.visible 就够。
	var hud_root: Control = main.hud.get("root")
	if hud_root == null:
		_fail("[拍照] 找不到 HUD，隐藏开关这一项跳过")
		return
	await _tap_key(KEY_U)
	await _frames(4)
	if hud_root.visible:
		_fail("[拍照] U 键没把 HUD 藏起来")
	elif not session.hud_hidden:
		_fail("[拍照] HUD 藏起来了但 session.hud_hidden 还是 false")
	else:
		_ok("[拍照] U 键把整个 HUD 藏了起来（干净画面）")
	await _tap_key(KEY_U)
	await _frames(4)
	if not hud_root.visible:
		_fail("[拍照] 再按 U 键 HUD 没放回来")
	else:
		_ok("[拍照] 再按 U 键 HUD 放回来")

	# --- 8) 拍照模式里车自己刹停 ---
	#
	# 只屏蔽驾驶输入的话车会一路滑行，从 100 km/h 能滑出去上百米 ——
	# 等玩家摆好机位车早就开走了，拍照拍不到东西。所以拍照时要给一脚刹车。
	# 此刻已经退出拍照模式（第 6 步退的），先把车开起来再进拍照模式。
	Input.action_press("throttle")
	await _frames(120)              # 全油门 2 s
	Input.action_release("throttle")
	await _frames(2)
	var fast := car.speed
	if fast < 8.0:
		_fail("[拍照] 车没跑起来（%.1f m/s），判据空转" % fast)
		return
	await _tap_key(KEY_P)          # 进拍照模式
	await _frames(120)              # 2 s
	var stopped := car.speed
	if stopped > 1.0:
		_fail("[拍照] 拍照模式里车没停住（%.1f → %.1f m/s）" % [fast, stopped])
	else:
		_ok("[拍照] 拍照模式里车自己刹停（%.1f → %.1f m/s）" % [fast, stopped])
