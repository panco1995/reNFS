# Portions are Copyright (c) 2021 Dechode
# https://github.com/Dechode/Godot-Advanced-Vehicle

# Portions are Copyright (c) 2024 Baron Wittman
# https://lupine-vidya.itch.io/gdsim/devlog/677572/series-driving-simulator-workshop-mirror

class_name Wheel
extends RayCast3D

## The [Node3D] correlating to this Wheel, which will have its
## rotation manipulated to make it spin and rotate.
## [br][br]
## [b]Tip:[/b] Make sure that your wheel is facing in the [b]+Z[/b] axis
## as this is considered the forward direction by both Godot and this script.
## [br][br]
## [b]Tip:[/b] If you're having issues with positioning your wheel,
## try parenting it to a [Node3D] and using that as the wheel node instead.
@export var wheel_node : Node3D

var wheel_mass := 15.0
var tire_radius := 0.3
var tire_width := 205.0
var ackermann := 0.15
var contact_patch := 0.2
var braking_grip_multiplier := 1.4
var surface_type := ""
var tire_stiffnesses := { "Road" : 5.0, "Dirt" : 0.5, "Grass" : 0.5 }
var coefficient_of_friction := { "Road" : 2.0, "Dirt" : 1.4, "Grass" : 1.0 }
var rolling_resistance := { "Road" : 1.0, "Dirt" : 2.0, "Grass" : 4.0 }
var lateral_grip_assist := { "Road" : 0.05, "Dirt" : 0.0, "Grass" : 0.0}
var longitudinal_grip_ratio := { "Road" : 0.5, "Dirt": 0.5, "Grass" : 0.5}

var spring_length := 0.15
var spring_rate := 0.0
var slow_bump := 0.0
var fast_bump := 0.0
var slow_rebound := 0.0
var fast_rebound := 0.0
var fast_damp_threshold := 127.0
var antiroll := 0.0
var toe := 0.0
var bump_stop_multiplier := 1.0
var wheel_to_body_torque_multiplier := 0.0
var mass_over_wheel := 0.0

var wheel_moment := 0.0
var spin := 0.0
var spin_velocity_diff := 0.0
var spring_force := 0.0
var applied_torque := 0.0
var local_velocity := Vector3.ZERO
var previous_velocity := Vector3.ZERO
var previous_global_position := Vector3.ZERO
var force_vector := Vector2.ZERO
var slip_vector := Vector2.ZERO
## 抓地利用率：轮胎合力占可用摩擦力（μ_eff·Fz）的比例。
## 1.0 = 轮胎正贴在摩擦圆上；峰值过后曲线回落，轮胎力也不会超过 1.0。
## 诊断用（probe 里的「抓地利用率」）；它描述的是轮胎状态而不是车身旋转
## 趋势，不当打滑阈值用（详见 vehicle.gd 里转向防滑介入的说明）。
var grip_utilization := 0.0
var previous_compression := 0.0
## Compression of the suspension right now (mm).
var current_compression := 0.0
var spring_current_length := 0.0
## The unclamped spring length. Negative once the body has sunk past the fully
## compressed suspension, which is the amount the bump stop is overrun by.
var raw_spring_length := 0.0
var max_spring_length := 0.0
## Compression (mm) the suspension sits at when the car is at rest. Used to
## work out how far the tyre has risen into the wheel arch.
var rest_compression := 0.0
## How far the tyre top may rise into the wheel arch before it would poke
## through the fender (meters). 0 disables the limit.
var max_visual_rise := 0.0
## How far the tyre sidewall may squash to keep the tyre top inside the arch.
## 50 mm on a ~330 mm radius tyre is already a very hard landing; anything
## beyond that is left to poke into the arch rather than turn the tyre into a
## pancake.
var max_tire_deflection := 0.05
## Sidewall squash currently applied to the visual tyre (meters).
var tire_deflection := 0.0
## Extra force per millimeter the body sinks past the fully compressed
## suspension (N/mm). Keeps the body from sinking through the road once the
## bump stop is overrun.
var bump_stop_rate := 0.0
var antiroll_force := 0.0
var damping_force := 0.0
var steering_ratio := 0.0
var last_collider
var last_collision_point := Vector3.ZERO
var last_collision_normal := Vector3.ZERO
var current_cof := 0.0
var current_rolling_resistance := 0.0
var current_lateral_grip_assist := 0.0
var current_longitudinal_grip_ratio := 0.0
var current_tire_stiffness := 0.0
var abs_enable_time := 0.0
var abs_pulse_time := 0.3
var abs_spin_difference_threshold := -12.0
var limit_spin := false
var is_driven := false
var opposite_wheel : Wheel
var beam_axle := 0.0

var vehicle : Vehicle

## reNFS 轮胎模型参数（简化 Pacejka）。
##
## GEVP 原版的刷子胎删掉了过峰回落：侧偏 0.4° 就贴到摩擦极限，之后不再
## 增加也不再减少，前轴一旦饱和就只能靠堆侧偏角（33°~40°「犁地」）来维持
## 转弯。这里换成一条带峰值、带回落的曲线：横向在约 7° 侧偏达峰，纵向在
## 约 11% 滑移率达峰，再往上回落到峰值的约 71%（sin(1.5·π/2) ≈ 0.707）。
## 注意：新模型只用 `coefficient_of_friction` / `longitudinal_grip_ratio`，
## 上游的 `tire_stiffnesses`（刷子胎刚度）和 `lateral_grip_assist` 不再参与
## 胎力计算，字段和赋值保留只是为了接口不变。
const TIRE_CURVE_C := 1.5
## 峰值出现的侧偏角（弧度）≈ 6.9°
const TIRE_PEAK_LAT_SLIP := 0.12
## 峰值出现的纵向滑移率（11%）
const TIRE_PEAK_LONG_SLIP := 0.11
## 载荷敏感性：μ_eff = μ · (Fz_ref / Fz)^0.08，外侧胎载荷翻倍时 μ 降约 5%
const TIRE_LOAD_SENS_EXP := 0.08
## 滑移率分母的速度下限（m/s）：停车时避免除零，低速按同一条曲线算
const TIRE_MIN_SLIP_SPEED := 2.0

func _process(delta : float) -> void:
	if wheel_node:
		if not is_zero_approx(beam_axle):
			var wheel_lookat_vector := (opposite_wheel.transform * opposite_wheel.wheel_node.position) - (transform * wheel_node.position)
			wheel_node.rotation.z = wheel_lookat_vector.angle_to(Vector3.RIGHT * beam_axle) * signf(wheel_lookat_vector.y * beam_axle)
		wheel_node.rotation.x -= (wrapf(spin * delta, 0, TAU))

## Place the visual tyre and squash its sidewall so the tyre top never climbs
## past the wheel arch.
##
## GEVP has no tyre sidewall model, so the tyre is a rigid cylinder glued to
## the road. That makes "how far the tyre rose into the fender" identical to
## "how far the body sank" -- and the body has to sink to absorb a landing, so
## the two goals (tyre stays in the arch, body does not sink through the road)
## fight each other.
##
## Real tyres solve this by squashing: the sidewall collapses, the contact
## patch stays on the road and the tyre top stops climbing. This mirrors that.
## The wheel centre drops by the squash amount and the tyre is scaled down by
## the same amount, so the contact patch still touches the ground.
##
## Called from the physics step, not from _process: the squash has to match the
## compression it was derived from, otherwise the tyre top overshoots the
## arch by one frame's worth of compression.
func _update_visual_tyre() -> void:
	var rise: float = (current_compression - rest_compression) * 0.001
	var squash := 0.0
	if max_visual_rise > 0.0 and rise > max_visual_rise:
		## Squashing by half the excess lowers the tyre top by the same amount
		## the wheel centre dropped, so the top ends up exactly at the limit.
		squash = minf((rise - max_visual_rise) * 0.5, max_tire_deflection)
	tire_deflection = squash
	## raw_spring_length is unclamped, so the contact patch stays glued to the
	## road even while the body is sinking past the fully compressed spring.
	## The clamp is only there to stop the wheel from drooping past full travel.
	wheel_node.position.y = -minf(raw_spring_length, max_spring_length) - squash
	wheel_node.scale.y = (tire_radius - squash) / tire_radius
		
func initialize() -> void:
	wheel_node.rotation_order = EULER_ORDER_ZXY
	wheel_moment = 0.5 * wheel_mass * pow(tire_radius, 2)
	set_target_position(Vector3.DOWN * (spring_length + tire_radius))
	vehicle = get_parent()
	max_spring_length = spring_length
	current_cof = coefficient_of_friction[surface_type]
	current_rolling_resistance = rolling_resistance[surface_type]
	current_lateral_grip_assist = lateral_grip_assist[surface_type]
	current_longitudinal_grip_ratio = longitudinal_grip_ratio[surface_type]
	current_tire_stiffness = 1000000.0 + 8000000.0 * tire_stiffnesses[surface_type]

func steer(input : float, max_steering_angle : float):
	input *= steering_ratio
	rotation.y = (max_steering_angle * (input + (1 - cos(input * 0.5 * PI)) * ackermann)) + toe

func process_torque(drive : float, drive_inertia : float, brake_torque : float, allow_abs : bool, delta : float) -> float:
	## Add the torque the wheel produced last frame from surface friction
	var net_torque := force_vector.y * tire_radius
	var previous_spin := spin
	net_torque += drive
	
	## If antilock brakes are still active, don't apply brake torque
	if abs_enable_time > vehicle.delta_time:
		brake_torque = 0.0
		allow_abs = false
	
	## If the wheel slip from braking is too great, enable the antilock brakes
	if absf(spin) > 5.0 and spin_velocity_diff < abs_spin_difference_threshold:
		if allow_abs and brake_torque > 0.0:
			brake_torque = 0.0
			abs_enable_time = vehicle.delta_time + abs_pulse_time
	
	## Applied torque is used to ensure the wheels don't apply more force
	## than the motor or brakes applied to the wheel
	if is_zero_approx(spin):
		applied_torque = absf(drive - brake_torque)
	else:
		applied_torque = absf(drive - (brake_torque * signf(spin)))
	
	## If braking and nearly stopped, just stop the wheel completely.
	if absf(spin) < 5.0 and brake_torque > absf(net_torque):
		if allow_abs and absf(local_velocity.z) > 2.0:
			abs_enable_time = vehicle.delta_time + abs_pulse_time
		else:
			spin = 0.0
	else:
		## Spin the wheel based on the provided torque. The tire forces will handle
		## applying that force to the vehicle.
		net_torque -= brake_torque * signf(spin)
		var new_spin : float = spin + ((net_torque / (wheel_moment + drive_inertia)) * delta)
		if signf(spin) != signf(new_spin) and brake_torque > absf(drive):
			new_spin = 0.0
		spin = new_spin
	
	## The returned value is used to track wheel speed difference
	if is_zero_approx(drive * delta):
		return 0.5
	else:
		return (spin - previous_spin) * (wheel_moment + drive_inertia) / (drive * delta)

func process_forces(opposite_compression : float, braking : bool, delta : float) -> float:
	force_raycast_update()
	previous_velocity = local_velocity
	local_velocity = (global_position - previous_global_position) / delta * global_transform.basis
	previous_global_position = global_position
	
	## Determine the surface the tire is on. Uses node groups
	if is_colliding():
		last_collider = get_collider()
		last_collision_point = get_collision_point()
		last_collision_normal = get_collision_normal()
		var surface_groups : Array[StringName] = last_collider.get_groups()
		if surface_groups.size() > 0:
			if surface_type != surface_groups[0]:
				surface_type = surface_groups[0]
				current_cof = coefficient_of_friction[surface_type]
				current_rolling_resistance = rolling_resistance[surface_type]
				current_lateral_grip_assist = lateral_grip_assist[surface_type]
				current_longitudinal_grip_ratio = longitudinal_grip_ratio[surface_type]
				current_tire_stiffness = 1000000.0 + 8000000.0 * tire_stiffnesses[surface_type]
	else:
		last_collider = null
	
	var compression := process_suspension(opposite_compression, delta)
	
	if is_colliding() and last_collider:
		process_tires(braking, delta)
		var contact := last_collision_point - vehicle.global_position
		if spring_force > 0.0:
			vehicle.apply_force(last_collision_normal * spring_force, contact)
		else:
			## Apply a small amount of downward force if there is no spring force
			vehicle.apply_force(-global_transform.basis.y * vehicle.mass, global_position - vehicle.global_position)
		
		vehicle.apply_force(global_transform.basis.x * force_vector.x, contact)
		vehicle.apply_force(global_transform.basis.z * force_vector.y, contact)
		
		## Applies a torque on the vehicle body centered on the wheel. Gives the vehicle 
		## more weight transfer when the center of gravity is really low.
		if braking:
			wheel_to_body_torque_multiplier = 1.0 / (braking_grip_multiplier + 1.0)
		vehicle.apply_force(-global_transform.basis.y * force_vector.y * 0.5 * wheel_to_body_torque_multiplier, to_global(Vector3.FORWARD * tire_radius))
		vehicle.apply_force(global_transform.basis.y * force_vector.y * 0.5 * wheel_to_body_torque_multiplier, to_global(Vector3.BACK * tire_radius))
		
		return compression
	
	else:
		force_vector = Vector2.ZERO
		slip_vector = Vector2.ZERO
		grip_utilization = 0.0
		spin -= signf(spin) * delta * 2.0 / wheel_moment
		return 0.0

func process_suspension(opposite_compression : float, delta : float) -> float:
	## Measured spring length: how far the wheel would have to stretch for the
	## tyre to touch the road. Negative once the body has sunk past the fully
	## compressed suspension.
	var measured := spring_length
	if is_colliding() and last_collider:
		measured = last_collision_point.distance_to(global_position) - tire_radius
	raw_spring_length = measured
	
	var no_contact := false
	var length := measured
	if length > max_spring_length:
		length = max_spring_length
		no_contact = true
	
	## How far the body has sunk past the fully compressed suspension. The old
	## code clamped this away, which threw away the information the bump stop
	## needs: the spring force stayed pinned at its maximum, the body kept
	## sinking and the car ended up buried in the road.
	var bottom_out := false
	var over_travel := 0.0
	if length < 0.0:
		over_travel = -length
		length = 0.0
		bottom_out = true
	spring_current_length = length
	
	## Compression is measured against the unclamped length so the damping and
	## the bump stop keep seeing how fast the body is still sinking once the
	## spring is fully compressed.
	var compression_raw := (spring_length - measured) * 1000.0
	var compression := minf(compression_raw, spring_length * 1000.0)
	current_compression = compression
	
	var spring_speed_mm_per_seconds := (compression_raw - previous_compression) / delta
	previous_compression = compression_raw
	
	spring_force = compression * spring_rate
	antiroll_force = antiroll * (compression - opposite_compression)
	spring_force += antiroll_force
	
	## If the suspension is bottomed out, apply some additional forces to help keep the vehicle body
	## from colliding with the surface.
	var bottom_out_damping := 0.0
	var bottom_out_damping_fast := 0.0
	var bottom_out_force := 0.0
	if bottom_out:
		var gravity := vehicle.current_gravity
		if gravity.length_squared() < 0.01:
			gravity = Vector3.DOWN * 9.8
		## The support direction is the road normal, not the car's up axis: the
		## body pitches and rolls on impact, and using basis.y made the static
		## part of the bump stop collapse to a fraction of its value exactly
		## when the car needed it most.
		var gravity_on_spring := clampf(last_collision_normal.dot(-gravity.normalized()), 0.0, 1.0)
		bottom_out_force = (((mass_over_wheel * clampf(spring_speed_mm_per_seconds * 0.001, 0.0, 5.0)) / delta) + (mass_over_wheel * gravity.length() * gravity_on_spring)) * bump_stop_multiplier
		## Hard stop: the force keeps growing with how deep the body has sunk
		## past the fully compressed suspension, so the body cannot sink
		## arbitrarily far into the road.
		bottom_out_force += over_travel * 1000.0 * bump_stop_rate
		bottom_out_damping = -slow_bump
		bottom_out_damping_fast = -fast_bump
	
	if spring_speed_mm_per_seconds >= 0:
		if spring_speed_mm_per_seconds > fast_damp_threshold:
			damping_force = ((spring_speed_mm_per_seconds - fast_damp_threshold) * (fast_bump + bottom_out_damping_fast)) + (fast_damp_threshold * (slow_bump + bottom_out_damping))
		else:
			damping_force = spring_speed_mm_per_seconds * (slow_bump + bottom_out_damping)
	else :
		if spring_speed_mm_per_seconds < -fast_damp_threshold:
			damping_force = ((spring_speed_mm_per_seconds + fast_damp_threshold) * fast_rebound) + (-fast_damp_threshold * slow_rebound)
		else:
			damping_force = spring_speed_mm_per_seconds * slow_rebound
	
	spring_force += damping_force
	
	spring_force = maxf(0, spring_force + bottom_out_force)
	
	# reNFS patch: the original limiter mixes m/s^2 (spring_force / wheel_mass) with mm/s
	# (spring_speed_mm_per_seconds), so fast compression collapses max_spring_length to 0
	# and zeroes the spring force, letting the car sink through the ground. Keep the full
	# travel available instead; droop and bump-stop limits are enforced by the clamps above.
	max_spring_length = spring_length
	if no_contact:
		spring_force = 0.0
	
	## Keep the visual tyre in sync with the compression it was derived from.
	if wheel_node:
		_update_visual_tyre()
	
	return compression

func process_tires(braking : bool, delta : float):
	## reNFS patch: 简化 Pacejka 轮胎模型（取代 GEVP 无峰值的刷子胎）。
	##
	## 横向力 = μ·Fz · sin(C·atan(B_lat·α))，纵向力 = μ·Fz · sin(C·atan(B_long·κ))：
	##   - 两条曲线都在目标滑移（约 7° / 11%）达到峰值，之后回落到峰值的 ~71%；
	##   - 两条力一起受摩擦圆 |F| ≤ μ·Fz 截断，刹车时横向抓地随之减少；
	##   - μ 随单轮法向载荷轻微变化（载荷敏感性），左右载荷转移会真实改变抓地。
	##
	## 约定沿用 GEVP：
	##   slip_vector.x = 侧偏角（rad），slip_vector.y = 纵向滑移率，正 = 轮子
	##   比地面慢（刹车抱死）、负 = 空转（驱动打滑）；force_vector.x 沿轮轴
	##   横向（basis.x），force_vector.y 沿 basis.z（车头反方向为正）。
	var local_planar := Vector2(local_velocity.x, local_velocity.z).normalized() * clampf(local_velocity.length(), 0.0, 1.0)
	slip_vector.x = asin(clampf(-local_planar.x, -1.0, 1.0))

	var wheel_velocity := spin * tire_radius
	spin_velocity_diff = wheel_velocity + local_velocity.z
	var needed_rolling_force := ((spin_velocity_diff * wheel_moment) / tire_radius) / delta
	var max_y_force := 0.0

	## 轮胎力不能超过这一帧发动机 / 刹车实际施加的扭矩能对应的力，
	## 否则轮子转动惯量会让滑移率一步跨过平衡点而振荡（沿用 GEVP 的稳定性约束）。
	if absf(applied_torque) > absf(needed_rolling_force):
		max_y_force = absf(applied_torque / tire_radius)
	else:
		max_y_force = absf(needed_rolling_force / tire_radius)

	var max_x_force := 0.0
	max_x_force = absf(mass_over_wheel * local_velocity.x) / delta

	var z_sign := signf(-local_velocity.z)
	if local_velocity.z == 0.0:
		z_sign = 1.0

	var ground_speed := absf(local_velocity.z)
	var wheel_ground_speed := wheel_velocity * z_sign
	slip_vector.y = clampf(
		(ground_speed - wheel_ground_speed) / maxf(ground_speed, TIRE_MIN_SLIP_SPEED),
		-2.5, 2.5)

	var fz := maxf(spring_force, 0.0)
	if fz <= 0.0:
		force_vector = Vector2.ZERO
		grip_utilization = 0.0
		limit_spin = true
		return

	var fz_ref := maxf(mass_over_wheel * 9.8, 1.0)
	var load_factor := clampf(pow(fz_ref / fz, TIRE_LOAD_SENS_EXP), 0.82, 1.20)
	var mu := current_cof * load_factor
	var peak_limit := mu * fz

	var alpha := slip_vector.x
	var kappa := slip_vector.y
	var b_lat := tan(PI / (2.0 * TIRE_CURVE_C)) / TIRE_PEAK_LAT_SLIP
	var b_long := tan(PI / (2.0 * TIRE_CURVE_C)) / TIRE_PEAK_LONG_SLIP
	var lat_curve := sin(TIRE_CURVE_C * atan(b_lat * absf(alpha)))
	var long_curve := sin(TIRE_CURVE_C * atan(b_long * absf(kappa)))

	var raw_x := signf(alpha) * peak_limit * lat_curve
	var raw_y := signf(kappa) * peak_limit * long_curve * current_longitudinal_grip_ratio

	## 摩擦圆（联合滑移）
	var total := sqrt(raw_x * raw_x + raw_y * raw_y)
	if total > peak_limit and total > 0.0:
		var scale := peak_limit / total
		raw_x *= scale
		raw_y *= scale
		total = peak_limit

	force_vector.x = raw_x
	force_vector.y = raw_y * z_sign

	if absf(force_vector.y) > absf(max_y_force):
		force_vector.y = max_y_force * signf(force_vector.y)
		limit_spin = true
	else:
		limit_spin = false

	if absf(force_vector.x) > max_x_force:
		force_vector.x = max_x_force * signf(force_vector.x)

	## 抓地利用率：轮胎合力占当前可用摩擦力（μ·Fz）的比例，1.0 = 正贴在摩擦圆上。
	grip_utilization = total / maxf(peak_limit, 1.0)

	force_vector.y -= process_rolling_resistance() * signf(local_velocity.z)

func process_rolling_resistance() -> float:
	var rolling_resistance_coefficient := 0.005 + (0.5 * (0.01 + (0.0095 * pow(local_velocity.z * 0.036, 2))))
	return rolling_resistance_coefficient * spring_force * current_rolling_resistance

func get_reaction_torque() -> float:
	return force_vector.y * tire_radius

func get_friction(normal_force : float, surface : String) -> float:
	var surface_cof := 1.0
	if coefficient_of_friction.has(surface):
		surface_cof = coefficient_of_friction[surface]
	return surface_cof * normal_force - (normal_force / (tire_width * contact_patch * 0.2))
