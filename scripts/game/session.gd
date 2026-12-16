class_name RaceSession
extends Node3D
## One playable driving session: environment, map collision, GEVP vehicle,
## chase camera, input handling and reset logic.

signal toast(text: String)

const ROAD_GROUP := "Road"
const GROUND_RAY_UP := 60.0
const GROUND_RAY_DOWN := 180.0
## Measured wheel-arch clearances (see tools/measure_arch_gaps.mjs). Each entry
## is { front: <m>, rear: <m> }: how far the tyre top may rise inside the arch
## before it would poke through the fender.
const ARCH_GAPS_FILE := "res://generated/arch_gaps.json"

var map_id := ""
var car_id := ""
var track: Dictionary = {}
var spec: Dictionary = {}

var vehicle: Vehicle
var camera: CameraRig
var map_body: StaticBody3D
var spawn_point := Vector3.ZERO
var spawn_normal := Vector3.UP
var spawn_yaw := 0.0
var spawn_transform := Transform3D.IDENTITY
var is_active := false

var max_steer_rad := 0.6

# camera state
var body_mi: MeshInstance3D
var wheel_meshes: Array[MeshInstance3D] = []
var _shake_cd := 0.0
# 车灯（车头射灯 + 刹车灯）
var car_lights: CarLights

## 这条赛道是夜里的吗（car_specs 的 "night" 字段）。
##
## 夜赛道用一套通用的夜间环境（见 NIGHT_ENV），车灯也默认开近光。
var is_night := false

## 夜间赛道的通用环境。夜间赛道只有一条规则：整体压暗、天空变深蓝、
## 光源变成冷色月光、雾变浓。赛道想微调就在 car_specs 里加同名字段覆盖。
const NIGHT_ENV := {
	"sky_top": Color(0.020, 0.028, 0.062),
	"sky_horizon": Color(0.075, 0.095, 0.165),
	"ground_horizon": Color(0.045, 0.055, 0.075),
	"ground_bottom": Color(0.015, 0.018, 0.026),
	"sun_rot": Vector3(-34.0, -60.0, 0.0),
	"sun_color": Color(0.62, 0.70, 0.92),
	"sun_energy": 0.30,
	"ambient": 0.22,
	"fog_color": Color(0.050, 0.060, 0.100),
	"fog_density": 0.00055,
	"exposure": 1.05,
}

func build(p_track_id: String, p_car_id: String) -> bool:
	map_id = p_track_id
	car_id = p_car_id
	track = CarSpecs.TRACKS[map_id]
	spec = CarSpecs.CARS[car_id]

	_build_environment()

	var built: Dictionary = RenfsMesh.build_map(str(track.map_bin))
	if built.is_empty():
		push_error("RaceSession: failed to load map %s" % map_id)
		return false
	_build_map(built)

	# Let the physics server register the new concave body before probing the ground.
	await get_tree().physics_frame
	await get_tree().physics_frame
	_find_ground()

	if not _build_vehicle():
		return false

	_build_camera()
	is_active = true
	return true

# ---------------------------------------------------------------- environment

func _build_environment() -> void:
	is_night = bool(track.get("night", false))
	# 夜赛道：整套环境换成夜间值。默认用 NIGHT_ENV，赛道自己在 "night_env"
	# 里写的同名键会覆盖它 —— 所以「夜里但天空想自己配」的赛道也能单独调。
	var t := track
	if is_night:
		t = NIGHT_ENV.duplicate()
		var over: Dictionary = track.get("night_env", {})
		for k in over:
			t[k] = over[k]

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.background_energy_multiplier = 1.0

	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = t.sky_top
	sky_mat.sky_horizon_color = t.sky_horizon
	sky_mat.sky_curve = 0.12
	sky_mat.ground_horizon_color = t.ground_horizon
	sky_mat.ground_bottom_color = t.ground_bottom
	sky_mat.ground_curve = 0.06
	sky_mat.sun_angle_max = 10.0
	sky_mat.sun_curve = 0.1
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.sky = sky

	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = float(t.ambient)
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = float(t.exposure)
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.1
	var fog_density: float = float(t.fog_density)
	if fog_density > 0.0:
		env.fog_enabled = true
		env.fog_light_color = t.fog_color
		env.fog_density = fog_density
		env.fog_sky_affect = 0.1

	# --- 辉光
	#
	# 阈值 0.95 = ACES 色调映射**之前**的 HDR 值。亮沥青（约 0.8）和雪地
	# （约 0.9）都在阈值附近或以下，不会被整片带亮；真正过曝的才会发光：
	# 太阳圆盘（1.0）、镜面高光、以后加的车灯。
	#
	# levels 收得很紧是关键。Godot 默认是 0 / 0.8 / 0.4 / 0.1 —— 第 2、3 级
	# 是大范围模糊，只要路面有一个像素过阈，整条路就糊成一片白（实测雪地
	# 赛道整车被冲淡）。改成 1 / 0.5 / 0.15 之后光晕只贴着亮像素本身，
	# 雪地赛道的画面与不开辉光几乎无差别。
	#
	# bloom 保持 0：bloom 会给低于阈值的暗部也加一层泛光，整幅画面发灰。
	#
	# 要按赛道微调就在 car_specs 的该赛道里加 "glow" 字段（不给就用默认值）。
	env.glow_enabled = RenderSettings.glow_enabled()
	env.glow_intensity = float(track.get("glow", 1.5))
	env.glow_strength = 1.5
	env.glow_bloom = 0.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.glow_hdr_threshold = 0.95
	env.glow_hdr_scale = 2.0
	env.glow_hdr_luminance_cap = 12.0
	env.glow_normalized = false
	var glow_levels := [1.0, 0.5, 0.15, 0.0, 0.0, 0.0, 0.0]
	for i in 7:
		env.set("glow_levels/" + str(i + 1), glow_levels[i])

	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = t.sun_rot
	sun.light_color = t.sun_color
	sun.light_energy = float(t.sun_energy)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 140.0
	sun.directional_shadow_split_1 = 0.22
	sun.directional_shadow_blend_splits = true
	sun.shadow_bias = 0.08
	sun.shadow_normal_bias = 1.6
	add_child(sun)


## 把画面设置应用到已经建好的环境（暂停菜单里改了辉光 / 车灯时调）。
##
## 必须立刻生效：菜单上写着「关」、画面里还有辉光，玩家会以为这个开关没用。
func apply_render_settings() -> void:
	var we := get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we != null and we.environment != null:
		we.environment.glow_enabled = RenderSettings.glow_enabled()
	if car_lights != null:
		car_lights.set_mode(RenderSettings.headlight_mode(is_night))

# ---------------------------------------------------------------- map

func _build_map(built: Dictionary) -> void:
	# A level has one surface per material and Godot allows 256 surfaces per
	# mesh, so big tracks are split over several mesh instances.
	var meshes: Array = built.meshes
	for i in meshes.size():
		var mi := MeshInstance3D.new()
		mi.name = "MapMesh%d" % i
		mi.mesh = meshes[i]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mi)

	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(built.collision_faces)

	var col := CollisionShape3D.new()
	col.name = "MapShape"
	col.shape = shape

	map_body = StaticBody3D.new()
	map_body.name = "MapBody"
	map_body.collision_layer = 1
	map_body.collision_mask = 0
	map_body.add_to_group(ROAD_GROUP)
	map_body.add_child(col)
	add_child(map_body)

func _find_ground() -> void:
	spawn_point = _vec3_from_any(track.spawn)
	spawn_yaw = float(track.yaw)
	var space := get_world_3d().direct_space_state
	if space != null:
		var from := spawn_point + Vector3(0.0, GROUND_RAY_UP, 0.0)
		var to := spawn_point - Vector3(0.0, GROUND_RAY_DOWN, 0.0)
		var query := PhysicsRayQueryParameters3D.create(from, to)
		query.collision_mask = 1
		var hit: Dictionary = space.intersect_ray(query)
		if not hit.is_empty():
			spawn_point = hit.position
			var n: Vector3 = hit.normal
			if n.y > 0.5:
				spawn_normal = n.normalized()

func _vec3_from_any(v) -> Vector3:
	if v is Vector3:
		return v
	if v is Array and v.size() >= 3:
		return Vector3(float(v[0]), float(v[1]), float(v[2]))
	return Vector3.ZERO

## Wheel-arch clearance for this car, as measured by tools/measure_arch_gaps.mjs.
## Returns { front: <m>, rear: <m> }; zeros when the measurements are missing,
## which leaves the tyre squash limit switched off.
func _load_arch_gaps() -> Dictionary:
	if not FileAccess.file_exists(ARCH_GAPS_FILE):
		push_warning("RaceSession: %s missing, tyre arch limit disabled (run: make gaps)" % ARCH_GAPS_FILE)
		return {}
	var f := FileAccess.open(ARCH_GAPS_FILE, FileAccess.READ)
	if f == null:
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	var entry = parsed.get(car_id, {})
	if typeof(entry) != TYPE_DICTIONARY:
		return {}
	return {"front": float(entry.get("front", 0.0)), "rear": float(entry.get("rear", 0.0))}

# ---------------------------------------------------------------- vehicle

func _build_vehicle() -> bool:
	## paint：车模的配色方案。两代车模的实现不同，参数由 PaintSettings 统一给出
	## （NFS5 用 tint 涂装面，NFS6 用 skin 贴图换整车，见 CarSpecs.PAINT_SCHEMES）。
	var car: Dictionary = RenfsMesh.build_car(str(spec.bin), PaintSettings.build_params(car_id))
	if car.is_empty():
		push_error("RaceSession: failed to load car %s" % car_id)
		return false

	vehicle = Vehicle.new()
	vehicle.name = "PlayerCar"

	# --- Vehicle tuning
	vehicle.vehicle_mass = float(spec.mass)
	vehicle.front_weight_distribution = float(spec.front_weight)
	vehicle.center_of_gravity_height_offset = float(spec.cog_offset)
	vehicle.inertia_multiplier = float(spec.inertia_mult)
	vehicle.max_torque = float(spec.max_torque)
	vehicle.max_rpm = float(spec.max_rpm)
	vehicle.idle_rpm = float(spec.idle_rpm)
	vehicle.clutch_out_rpm = float(spec.clutch_out_rpm)
	vehicle.gear_ratios.assign(spec.gears)
	vehicle.final_drive = float(spec.final_drive)
	vehicle.reverse_ratio = float(spec.reverse_ratio)
	vehicle.shift_time = float(spec.shift_time)
	vehicle.automatic_transmission = true
	vehicle.front_torque_split = float(spec.front_split)
	vehicle.coefficient_of_drag = float(spec.drag)
	vehicle.frontal_area = float(spec.frontal_area)
	max_steer_rad = deg_to_rad(float(spec.max_steer_deg))
	vehicle.max_steering_angle = max_steer_rad
	vehicle.steering_speed = float(spec.steering_speed)
	vehicle.countersteer_speed = float(spec.countersteer_speed)
	vehicle.steering_speed_decay = float(spec.steer_decay)
	vehicle.countersteer_assist = float(spec.countersteer_assist)
	vehicle.steering_exponent = float(spec.steer_exponent)
	vehicle.front_spring_length = float(spec.front_spring)
	vehicle.rear_spring_length = float(spec.rear_spring)
	vehicle.front_damping_ratio = float(spec.front_damping)
	vehicle.rear_damping_ratio = float(spec.rear_damping)
	vehicle.front_resting_ratio = float(spec.front_rest)
	vehicle.rear_resting_ratio = float(spec.rear_rest)
	vehicle.front_arb_ratio = float(spec.front_arb)
	vehicle.rear_arb_ratio = float(spec.rear_arb)
	vehicle.contact_patch = float(spec.contact_patch)
	vehicle.braking_grip_multiplier = float(spec.braking_grip_mult)
	vehicle.traction_control_max_slip = float(spec.traction_control)
	vehicle.wheel_to_body_torque_multiplier = float(spec.wheel_to_body_torque)
	vehicle.tire_stiffnesses = spec.stiffness
	vehicle.coefficient_of_friction = spec.cof
	vehicle.rolling_resistance = spec.rolling
	vehicle.lateral_grip_assist = spec.lateral_assist
	vehicle.longitudinal_grip_ratio = spec.long_ratio
	vehicle.front_tire_width = float(spec.front_tire_width)
	vehicle.rear_tire_width = float(spec.rear_tire_width)
	vehicle.front_wheel_mass = float(spec.front_wheel_mass)
	vehicle.rear_wheel_mass = float(spec.rear_wheel_mass)

	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.56))
	curve.add_point(Vector2(0.35, 0.88))
	curve.add_point(Vector2(0.62, 1.0))
	curve.add_point(Vector2(0.86, 0.9))
	curve.add_point(Vector2(1.0, 0.68))
	vehicle.torque_curve = curve

	# --- Body visuals & collision
	body_mi = MeshInstance3D.new()
	body_mi.name = "BodyMesh"
	body_mi.mesh = car.body_mesh
	vehicle.add_child(body_mi)

	# --- 车灯
	#
	# 挂在车身下（不是车体下）：车身会随悬挂上下俯仰，灯跟着车皮走才对。
	# 灯位从车模包围盒推（见 CarLights 的注释）。
	var bounds: Dictionary = car.get("bounds", {})
	if bounds.has("min") and bounds.has("max"):
		car_lights = CarLights.new()
		car_lights.name = "CarLights"
		car_lights.setup(_vec3_from_any(bounds["min"]), _vec3_from_any(bounds["max"]))
		body_mi.add_child(car_lights)
		car_lights.set_mode(RenderSettings.headlight_mode(is_night))

	var box := BoxShape3D.new()
	box.size = spec.collision_size
	var col := CollisionShape3D.new()
	col.name = "BodyShape"
	col.shape = box
	## 车壳与碰撞盒都是车体的子节点，车体整体抬高 ride 时它们跟着一起抬，
	## 这里不用单独补偿（要补偿的是轮子挂点，见下面的 ride_height 注释）。
	col.position = spec.collision_pos
	vehicle.add_child(col)

	# --- Wheels
	var wheels: Array = car.wheels
	var wheel_by_name: Dictionary = {}
	var arch_gaps := _load_arch_gaps()
	for wi in wheels:
		var wd: Dictionary = wi
		var wname := str(wd.name)
		var axle := str(wd.axle)
		var radius := float(wd.radius)
		var is_front := axle == "front"
		var spring := float(spec.front_spring if is_front else spec.rear_spring)
		var rest := float(spec.front_rest if is_front else spec.rear_rest)
		if is_front:
			vehicle.front_tire_radius = radius
		else:
			vehicle.rear_tire_radius = radius

		var center: Vector3 = wd.center
		var wheel := Wheel.new()
		wheel.name = "Wheel" + wname
		## ride_height：车身抬高多少（米）。
		##
		## 实现是把轮子挂点往下挪同样的距离：车身离地 X，轮胎照样贴地，
		## 悬挂的静态长度、刚度、阻尼、CG 离地高度全都不变（操控零影响），
		## 代价是胎顶相对翼子板下降 X —— 轮拱余量随之变大。
		##
		## NFS5 车模的离地余量天差地别：gt1 的前扰流板静止时离地只有 31 mm，
		## 急刹点头 0.9° 就会让它蹭到路面（车头在 2.41 m 外，点头 0.9° 就是
		## 38 mm 下坠）。这种车必须抬。
		var ride := float(spec.get("ride_height", 0.0))
		wheel.position = Vector3(center.x, radius + spring * (1.0 - rest) - ride, center.z)
		wheel.enabled = true
		wheel.collide_with_bodies = true
		wheel.collide_with_areas = false
		wheel.collision_mask = 1
		wheel.exclude_parent = true
		## Compression the suspension sits at when the car is at rest (mm) and
		## the clearance the tyre has inside the wheel arch (m). Together they
		## let the wheel work out how far the tyre has climbed into the fender
		## and squash the sidewall before it gets there.
		##
		## The measured clearance (generated/arch_gaps.json) was taken at the
		## stock ride height, so lifting the body adds exactly that much more
		## room under the fender.
		wheel.rest_compression = spring * rest * 1000.0
		wheel.max_visual_rise = float(arch_gaps.get(axle, 0.0)) + ride

		var wn := Node3D.new()
		wn.name = "WheelNode"
		wn.position = Vector3(0.0, -spring * (1.0 - rest), 0.0)
		wheel.add_child(wn)

		var wm := MeshInstance3D.new()
		wm.name = "WheelMesh"
		wm.mesh = wd.mesh
		wn.add_child(wm)
		wheel_meshes.append(wm)
		wheel.wheel_node = wn

		vehicle.add_child(wheel)
		wheel_by_name[wname] = wheel

	if not (wheel_by_name.has("FL") and wheel_by_name.has("FR") and wheel_by_name.has("RL") and wheel_by_name.has("RR")):
		push_error("RaceSession: car %s is missing wheel meshes (%s)" % [car_id, str(wheel_by_name.keys())])
		return false
	vehicle.front_left_wheel = wheel_by_name["FL"]
	vehicle.front_right_wheel = wheel_by_name["FR"]
	vehicle.rear_left_wheel = wheel_by_name["RL"]
	vehicle.rear_right_wheel = wheel_by_name["RR"]

	# --- RigidBody settings
	vehicle.can_sleep = false
	vehicle.continuous_cd = true
	vehicle.collision_layer = 2
	vehicle.collision_mask = 1
	vehicle.axis_lock_angular_x = false
	# 接触监测：撞到东西时按冲量抖镜头（见 _on_body_entered）。
	# max_contacts_reported 必须 > 0 才会记录接触点与冲量。
	vehicle.contact_monitor = true
	vehicle.max_contacts_reported = 4
	vehicle.body_entered.connect(_on_body_entered)

	spawn_transform = Transform3D(Basis(Vector3.UP, spawn_yaw), spawn_point + Vector3(0.0, 0.25, 0.0))
	vehicle.transform = spawn_transform
	add_child(vehicle)

	# GEVP's Wheel keeps its own previous_global_position, which starts at (0,0,0).
	# Without seeding it here, the first physics frame computes an enormous wheel
	# velocity and the tire model launches the car. Also seed Vehicle's own tracker.
	vehicle.previous_global_position = vehicle.global_position
	for w in vehicle.wheel_array:
		var wheel := w as Wheel
		if wheel != null:
			wheel.previous_global_position = wheel.global_position
			wheel.previous_velocity = Vector3.ZERO
			wheel.local_velocity = Vector3.ZERO
	return true

# ---------------------------------------------------------------- camera

## 相机：移植自 dirt-rally 的 CameraRig（四视角 + 鼠标视角 + 切视角过渡）。
##
## 相机挂在场景上而不是车身上：车身侧倾/俯仰/悬挂抖动不会 1:1 传给镜头，
## 也不会跟着车身一起滚转导致画面歪掉。
func _build_camera() -> void:
	camera = CameraRig.new()
	camera.name = "ChaseCamera"
	add_child(camera)
	camera.current = true
	camera.view_changed.connect(_on_camera_view_changed)
	# 开赛用上次用的视角（存在设置里）。
	camera.setup(vehicle, LookSettings.view_index())
	_apply_body_visibility()
	camera.snap()

## 视角切换：车身显隐 + 提示。
##
## 显隐放在这里做，是因为车身网格是 session 拼出来的（GEVP 车辆是运行时组装的），
## CameraRig 拿不到这些 MeshInstance3D。
func _on_camera_view_changed(index: int) -> void:
	_apply_body_visibility()
	if camera != null:
		toast.emit("视角：" + camera.view_name())

## 第一人称（引擎盖）要藏掉自己的车身和轮子，
## 否则会看到车壳内侧 —— NFS5 车身材质是双面渲染（见 renfs_mesh.make_car_material）。
func _apply_body_visibility() -> void:
	var hide := camera != null and camera.hides_body()
	if body_mi != null:
		body_mi.visible = not hide
	for wm in wheel_meshes:
		wm.visible = not hide

## V 键：切到下一个视角（循环）。
##
## 切完写回设置：下次开赛还是这个视角。
func cycle_camera() -> void:
	if camera == null:
		return
	camera.cycle_view()
	LookSettings.set_value(LookSettings.Opt.VIEW, camera.view)

## 立即把机位摆到目标位姿（出生 / 重置后用）。
func snap_camera() -> void:
	if camera != null:
		camera.snap()

## ------------------------------------------------------------------ 撞击
#
# 撞击时抖一下镜头（CameraRig.shake）。强度按接触冲量算：
# 冲量 = 质量 × 速度变化，所以同样「蹭一下」，重车抖得更狠。
#
# 只有冲量够大才抖：车身碰撞盒贴着地面蹭过去也会触发接触，
# 每次都抖的话画面会一直在晃。
const SHAKE_IMPULSE_SCALE := 14000.0
const SHAKE_MIN_STRENGTH := 0.12
const SHAKE_COOLDOWN := 0.25

## 撞到东西：抖镜头。
func _on_body_entered(_body: Node) -> void:
	if camera == null or vehicle == null:
		return
	if _shake_cd > 0.0:
		return
	var impulse := 0.0
	if vehicle.has_method("get_contact_impulse"):
		impulse = float(vehicle.get_contact_impulse())
	var strength := clampf(impulse / SHAKE_IMPULSE_SCALE, 0.0, 1.0)
	if strength < SHAKE_MIN_STRENGTH:
		return
	_shake_cd = SHAKE_COOLDOWN
	camera.shake(strength)

# ---------------------------------------------------------------- runtime

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("reset") and is_active:
		reset_car()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("camera_cycle") and is_active:
		cycle_camera()
		get_viewport().set_input_as_handled()

func _physics_process(_delta: float) -> void:
	if not is_active or vehicle == null or not vehicle.is_ready:
		return
	var raw_throttle := Input.get_action_strength("throttle")
	var raw_brake := Input.get_action_strength("brake")
	var raw_steer := Input.get_action_strength("steer_left") - Input.get_action_strength("steer_right")
	var hand := Input.get_action_strength("handbrake")

	if vehicle.current_gear == -1:
		# In reverse, the brake pedal drives backwards and the throttle pedal brakes.
		vehicle.throttle_input = raw_brake
		vehicle.brake_input = raw_throttle
	else:
		vehicle.throttle_input = raw_throttle
		vehicle.brake_input = raw_brake
	vehicle.steering_input = raw_steer
	vehicle.handbrake_input = hand
	vehicle.clutch_input = clampf(hand, 0.0, 1.0)

	# Safety net: recover if the car falls out of the world.
	if vehicle.global_position.y < spawn_point.y - 45.0:
		reset_car()

func _process(delta: float) -> void:
	if not is_active or vehicle == null:
		return
	# 相机自己每帧算机位（CameraRig._process），这里只管镜头抖动。
	if _shake_cd > 0.0:
		_shake_cd = maxf(0.0, _shake_cd - delta)

func reset_car() -> void:
	if vehicle == null:
		return
	# Teleport through the physics server. Assigning global_transform on the RigidBody3D
	# from input handling (outside the physics step) is reverted by the body's stale
	# server state on the next physics frame, which yanks the car back to its old spot
	# and launches it. Writing the body state directly keeps node and server in sync.
	var rid := vehicle.get_rid()
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM, spawn_transform)
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
	vehicle.global_transform = spawn_transform
	vehicle.linear_velocity = Vector3.ZERO
	vehicle.angular_velocity = Vector3.ZERO
	vehicle.throttle_input = 0.0
	vehicle.brake_input = 0.0
	vehicle.steering_input = 0.0
	vehicle.handbrake_input = 0.0
	vehicle.clutch_input = 0.0
	# Reset the drivetrain too: leaving it in reverse with a spinning motor would dump
	# clutch torque into the freshly zeroed wheels and launch the car after a reset.
	vehicle.current_gear = 0
	vehicle.requested_gear = 0
	vehicle.motor_rpm = vehicle.idle_rpm
	vehicle.throttle_amount = 0.0
	vehicle.brake_amount = 0.0
	vehicle.clutch_amount = 0.0
	vehicle.clutch_torque = 0.0
	vehicle.torque_output = 0.0
	vehicle.is_shifting = false
	vehicle.is_up_shifting = false
	for w in vehicle.wheel_array:
		if w != null:
			w.spin = 0.0
	# Teleporting a rigid body leaves GEVP's per-wheel history at the old position.
	# Re-seed every tracker (same as at spawn) so the first frame after the reset
	# does not compute a huge wheel velocity and launch the car.
	vehicle.previous_global_position = vehicle.global_position
	vehicle.local_velocity = Vector3.ZERO
	for w in vehicle.wheel_array:
		if w != null:
			w.previous_global_position = w.global_position
			w.previous_velocity = Vector3.ZERO
			w.local_velocity = Vector3.ZERO
			w.previous_compression = 0.0
			w.force_vector = Vector2.ZERO
			w.slip_vector = Vector2.ZERO
	vehicle.reset_physics_interpolation()
	snap_camera()
	toast.emit("已重置到出发点")

func gear_text() -> String:
	if vehicle == null:
		return "N"
	var g := vehicle.current_gear
	if g < 0:
		return "R"
	if g == 0:
		return "N"
	return str(g)

func hud_state() -> Dictionary:
	var kmh := 0.0
	var rpm := 0.0
	var rpm_ratio := 0.0
	var gear := "N"
	var car_x := 0.0
	var car_z := 0.0
	var car_yaw := 0.0
	if vehicle != null:
		kmh = vehicle.speed * 3.6
		rpm = vehicle.motor_rpm
		rpm_ratio = clampf(rpm / maxf(1.0, vehicle.max_rpm), 0.0, 1.0)
		gear = gear_text()
		var pos := vehicle.global_position
		car_x = pos.x
		car_z = pos.z
		car_yaw = Minimap.yaw_of(vehicle.global_transform.basis)
	return {
		"speed_kmh": kmh,
		"rpm": rpm,
		"rpm_ratio": rpm_ratio,
		"gear": gear,
		"car_x": car_x,
		"car_z": car_z,
		"car_yaw": car_yaw,
	}
