class_name RaceSession
extends Node3D
## One playable driving session: environment, map collision, GEVP vehicle,
## chase camera, input handling and reset logic.

signal toast(text: String)

const ROAD_GROUP := "Road"
const GROUND_RAY_UP := 60.0
const GROUND_RAY_DOWN := 180.0

var map_id := ""
var car_id := ""
var track: Dictionary = {}
var spec: Dictionary = {}

var vehicle: Vehicle
var camera: Camera3D
var map_body: StaticBody3D
var spawn_point := Vector3.ZERO
var spawn_normal := Vector3.UP
var spawn_yaw := 0.0
var spawn_transform := Transform3D.IDENTITY
var is_active := false

var max_steer_rad := 0.6
var elapsed := 0.0
var top_speed_kmh := 0.0
var started := false

# camera state
var cam_views: Array = []
var cam_index := 0
var cam_yaw := 0.0
var cam_y := 0.0
var cam_fov := 62.0
var body_mi: MeshInstance3D
var wheel_meshes: Array[MeshInstance3D] = []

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
	elapsed = 0.0
	top_speed_kmh = 0.0
	started = false
	is_active = true
	return true

# ---------------------------------------------------------------- environment

func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.background_energy_multiplier = 1.0

	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = track.sky_top
	sky_mat.sky_horizon_color = track.sky_horizon
	sky_mat.sky_curve = 0.12
	sky_mat.ground_horizon_color = track.ground_horizon
	sky_mat.ground_bottom_color = track.ground_bottom
	sky_mat.ground_curve = 0.06
	sky_mat.sun_angle_max = 10.0
	sky_mat.sun_curve = 0.1
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.sky = sky

	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = float(track.ambient)
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = float(track.exposure)
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.1
	var fog_density: float = float(track.fog_density)
	if fog_density > 0.0:
		env.fog_enabled = true
		env.fog_light_color = track.fog_color
		env.fog_density = fog_density
		env.fog_sky_affect = 0.1

	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = track.sun_rot
	sun.light_color = track.sun_color
	sun.light_energy = float(track.sun_energy)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 140.0
	sun.directional_shadow_split_1 = 0.22
	sun.directional_shadow_blend_splits = true
	sun.shadow_bias = 0.08
	sun.shadow_normal_bias = 1.6
	add_child(sun)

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

# ---------------------------------------------------------------- vehicle

func _build_vehicle() -> bool:
	var car: Dictionary = RenfsMesh.build_car(str(spec.bin))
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

	var box := BoxShape3D.new()
	box.size = spec.collision_size
	var col := CollisionShape3D.new()
	col.name = "BodyShape"
	col.shape = box
	col.position = spec.collision_pos
	vehicle.add_child(col)

	# --- Wheels
	var wheels: Array = car.wheels
	var wheel_by_name: Dictionary = {}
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
		wheel.position = Vector3(center.x, radius + spring * (1.0 - rest), center.z)
		wheel.enabled = true
		wheel.collide_with_bodies = true
		wheel.collide_with_areas = false
		wheel.collision_mask = 1
		wheel.exclude_parent = true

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

func _build_camera() -> void:
	cam_views = spec.cams
	cam_index = 0
	camera = Camera3D.new()
	camera.name = "ChaseCamera"
	camera.near = 0.12
	camera.far = 9000.0
	camera.current = true
	# 相机挂在场景上而不是车身上：车身侧倾/俯仰/悬挂抖动不会 1:1 传给镜头，
	# 也不会跟着车身一起滚转导致画面歪掉。
	add_child(camera)
	apply_camera_view()
	snap_camera()

func apply_camera_view() -> void:
	if camera == null or cam_views.is_empty():
		return
	var v: Dictionary = cam_views[cam_index]
	camera.fov = float(v.fov)
	cam_fov = camera.fov
	# 第一人称会看到自己车壳的内侧，隐藏整车网格
	var hide_car := v.has("eye")
	if body_mi != null:
		body_mi.visible = not hide_car
	for wm in wheel_meshes:
		wm.visible = not hide_car

func cycle_camera() -> void:
	if cam_views.is_empty():
		return
	cam_index = (cam_index + 1) % cam_views.size()
	apply_camera_view()
	snap_camera()
	toast.emit("视角：" + str(cam_views[cam_index].name))

## Instantly place the camera at its target pose (used on spawn / reset / view switch).
func snap_camera() -> void:
	if camera == null or vehicle == null:
		return
	if cam_views.is_empty():
		return
	var v: Dictionary = cam_views[cam_index]
	if v.has("eye"):
		# 第一人称：刚性贴在驾驶员眼位
		camera.global_position = vehicle.global_transform * (v.eye as Vector3)
		camera.global_basis = vehicle.global_transform.basis
		return
	cam_yaw = _target_yaw()
	cam_y = vehicle.global_position.y
	_update_camera(0.0)

## The car's own heading yaw. This is what the camera would follow if the car
## drove exactly where it points; _drift_yaw blends it with the travel heading.
func _target_yaw() -> float:
	var fwd := -vehicle.global_transform.basis.z
	var flat := Vector3(fwd.x, 0.0, fwd.z)
	if flat.length() > 0.12:
		return atan2(-flat.x, -flat.z)
	return cam_yaw

## Yaw the camera follows while driving: blended between travel direction and
## heading so a sideways slide is visible without the camera spinning wildly.
func _drift_yaw() -> float:
	var heading := _target_yaw()
	var vel := vehicle.linear_velocity
	var flat_v := Vector3(vel.x, 0.0, vel.z)
	if flat_v.length() < 2.0:
		return heading
	var travel := atan2(-flat_v.x, -flat_v.z)
	var fwd := -vehicle.global_transform.basis.z
	# align == 1 means the car travels where it points (no slide); smaller
	# values mean the rear is out and the car is sliding sideways.
	var align := Vector3(fwd.x, 0.0, fwd.z).normalized().dot(flat_v.normalized())
	if align < 0.0:
		# Reversing or spinning on the spot: the travel heading is meaningless.
		return heading
	# The more the car slides, the more the camera should follow where it is
	# actually going - that is what exposes the slip angle to the player.
	var slip := 1.0 - clampf(align, 0.0, 1.0)
	return lerp_angle(heading, travel, lerpf(0.30, 0.85, slip))

func _update_camera(delta: float) -> void:
	if camera == null or vehicle == null or cam_views.is_empty():
		return
	var v: Dictionary = cam_views[cam_index]

	if v.has("eye"):
		_update_first_person(v, delta)
		return

	# --- Chase cams: damped yaw + fixed distance, decoupled from body roll/pitch.
	var yaw_rate := float(v.get("yaw_rate", 5.0))
	if delta > 0.0:
		cam_yaw = lerp_angle(cam_yaw, _drift_yaw(), 1.0 - exp(-yaw_rate * delta))
	else:
		cam_yaw = _drift_yaw()

	var car_pos := vehicle.global_position
	var basis := Basis(Vector3.UP, cam_yaw)
	# Fixed distance behind the car. The position is derived straight from the
	# car's position instead of being lerped toward it: smoothing the world
	# position would trail by (speed / rate) metres, so the perceived distance
	# would grow with speed. Damping the *yaw* instead makes the camera swing
	# around the car during a drift, which is the effect we actually want.
	var dist := float(v.dist)
	var height := float(v.height)
	var desired := Vector3(car_pos.x, car_pos.y + height, car_pos.z) + basis * Vector3(0.0, 0.0, dist)

	# Hold a constant height above the road rather than above the car: the body
	# pitches and rolls on its suspension, and the lens should not inherit that.
	var ground := _ground_height(desired)
	if ground > -9000.0:
		cam_y = ground + height
		desired.y = cam_y
	camera.global_position = desired

	# Look ahead down the road: the target sits further ahead the faster we go,
	# so corners open up before the car reaches them. The target is placed on
	# the road plane ahead of the car, so the camera pitches with the terrain.
	var speed := vehicle.speed
	var look_ahead := float(v.get("look_ahead", 14.0)) + speed * 0.35
	var look_height := float(v.get("look_height", 0.6))
	var aim_point := Vector3(car_pos.x, 0.0, car_pos.z) + basis * Vector3(0.0, 0.0, -look_ahead)
	var aim_ground := _ground_height(aim_point)
	var aim_y := car_pos.y + look_height
	if aim_ground > -9000.0:
		aim_y = aim_ground + look_height
	var target := Vector3(aim_point.x, aim_y, aim_point.z)
	camera.look_at(target, Vector3.UP)

## Height of the road surface below a point, or -9999 when there is no ground.
func _ground_height(at: Vector3) -> float:
	var space := get_world_3d().direct_space_state
	if space == null:
		return -9999.0
	var from := at + Vector3.UP * 3.0
	var to := at - Vector3.UP * 60.0
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.collision_mask = 1
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return -9999.0
	return (hit.position as Vector3).y

## First person: rigidly bolted to the driver's eye, but the view yaws into the
## corner the way a driver turns their head.
func _update_first_person(v: Dictionary, delta: float) -> void:
	var eye: Vector3 = v.eye
	var basis := vehicle.global_transform.basis
	# Turn the view toward the inside of the corner. Steering input is positive
	# to the left, so the head yaw is negated to look left when steering left.
	var steer := vehicle.steering_input
	var head_yaw := -steer * float(v.get("steer_gain", 0.15))
	camera.global_position = vehicle.global_transform * eye
	var look_basis := Basis(Vector3.UP, head_yaw) * basis
	camera.global_basis = look_basis
	if delta > 0.0:
		cam_fov = lerpf(cam_fov, float(v.fov), 1.0 - exp(-8.0 * delta))
	else:
		cam_fov = float(v.fov)
	camera.fov = cam_fov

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

	if raw_throttle > 0.1 or raw_brake > 0.1:
		started = true

	# Safety net: recover if the car falls out of the world.
	if vehicle.global_position.y < spawn_point.y - 45.0:
		reset_car()

func _process(delta: float) -> void:
	if not is_active or vehicle == null:
		return
	_update_camera(delta)
	elapsed += delta
	var kmh := vehicle.speed * 3.6
	if kmh > top_speed_kmh:
		top_speed_kmh = kmh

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
	if vehicle != null:
		kmh = vehicle.speed * 3.6
		rpm = vehicle.motor_rpm
		rpm_ratio = clampf(rpm / maxf(1.0, vehicle.max_rpm), 0.0, 1.0)
		gear = gear_text()
	return {
		"speed_kmh": kmh,
		"rpm": rpm,
		"rpm_ratio": rpm_ratio,
		"gear": gear,
		"elapsed": elapsed,
		"top_speed": top_speed_kmh,
		"started": started,
		"track_display": str(track.display),
		"track_cn": str(track.cn),
		"car_display": str(spec.display),
	}
