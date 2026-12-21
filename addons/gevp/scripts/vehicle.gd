# Portions are Copyright (c) 2021 Dechode
# https://github.com/Dechode/Godot-Advanced-Vehicle

class_name Vehicle
extends RigidBody3D

@export_group("Wheel Nodes")
## Assign this to the Wheel [RayCast3D] that is this vehicle's front left wheel.
@export var front_left_wheel : Wheel
## Assign this to the Wheel [RayCast3D] that is this vehicle's front right wheel.
@export var front_right_wheel : Wheel
## Assign this to the Wheel [RayCast3D] that is this vehicle's rear left wheel.
@export var rear_left_wheel : Wheel
## Assign this to the Wheel [RayCast3D] that is this vehicle's rear right wheel.
@export var rear_right_wheel : Wheel

@export_group("Steering")
## The rate that the steering input changes in order to smooth
## out direction changes to the wheel.
## Steering input is between -1 and 1. Speed is in units per second.
@export var steering_speed := 4.25
## The rate that the steering input changes when steering back to center.
## Speed is in units per second.
@export var countersteer_speed := 11.0
## Reduces steering input based on the vehicle's speed.
## Steering speed is divided by the velocity at this magnitude.
## The larger the number, the slower the steering at speed.
@export var steering_speed_decay := 0.20
## 转向速率随车速衰减到哪个车速为止（m/s）。超过这个车速不再继续变慢。
## [br][br]
## reNFS patch：原来 steering_speed / (speed * steering_speed_decay) 一路按 1/v
## 衰减 —— 实测满舵到 90% 转角：40 km/h 要 0.16 s，240 km/h 要 1.81 s。
## 高速上方向打不动，手感就是「转向不灵敏」。超过这个车速后按这个车速算。
@export var steer_decay_speed_cap := 14.0
## 速度敏感锁转角（reNFS patch）。
## [br][br]
## 前轮转角超过轮胎的峰值侧偏角（Wheel.TIRE_PEAK_LAT_SLIP = 0.12 rad，约 7°）
## 之后，横向力进入峰后回落 —— 方向盘打得越多车反而转得越少。固定 31° 的锁转角
## 在 160 km/h 时是峰值侧偏角的 4 倍，键盘满舵永远只能拿到最差的那个工况
## （实测 160 km/h 满舵 11.7 m/s²，30% 输入 21.0 m/s²）。这里随车速把锁转角
## 压回峰值附近。
@export var speed_steer_lock := true
## 参考车速（km/h）与它对应的锁转角（度）；其他车速按 v^-exponent 收紧。
@export var steer_lock_ref_kmh := 80.0
@export var steer_lock_ref_deg := 7.7
@export var steer_lock_exponent := 1.31
## 转向防滑介入的触发倍数：车实际横摆角速度超过「抓地极限允许的最大横摆角速度」
## 多少倍才算甩尾。
## [br][br]
## reNFS patch：原来这里比的是**前轮侧偏角**，但侧偏角在转弯初期基本就等于
## 转向角本身（轮子已经转过去、车还没跟上），于是只要打方向超过 8.6° 就会
## 触发介入，方向盘跟玩家抢方向 —— 实测满舵两秒只能转到最大转角的 21%~64%，
## 而且一半的帧上转向量被反向推回去，手感是「拖沓 + 抖」。
## 现在改成横摆角速度误差（ESP 的判据）：正常过弯不介入，车真的甩尾才介入。
## [br][br]
## 试过用「轮胎抓地利用率」做判据，不行：旧刷子胎 0.4° 侧偏就贴满、利用率
## 长期贴着 1.0，介入一触发就再也解不开；换成 Pacejka 胎后峰值过后利用率
## 同样停在 1.0，而且它描述的是轮胎状态而不是车身旋转趋势，慢速与高速不能
## 共用一条曲线。转向防滑介入仍用横摆角速度误差。
@export var steering_spin_assist := 1.15
## 横摆角速度回落到这个比例以下才解除介入（回差，避免在阈值上反复开关）。
@export var steering_spin_assist_release := 1.0
## 后轴侧偏角 ÷ 前轴侧偏角的上限：超过它才算后轴真的甩出去（转向过度）。
## [br][br]
## reNFS patch：光看横摆角速度超过抓地极限会误判 —— 转向响应有惯性，满舵后
## 横摆角速度本来就会瞬间冲过极限再回落，那是前轴在转向不足，不是甩尾。
## 实测 gt1 满舵：160 km/h 峰值横摆 0.57 / 0.59、200 km/h 0.50 / 0.46、
## 239 km/h 0.44 / 0.39 —— 都在阈值附近来回，但后轴侧偏始终只有前轴的
## 0.85~0.91 倍（后轴还有余量）。加这一条判据后这些工况不再介入。
@export var steering_spin_balance := 1.0
## The magnitude to adjust steering toward the direction of travel based on the vehicle's lateral velocity.
@export var countersteer_assist := 0.9
## Steering input is raised to the power of this number.
## This has the effect of slowing steering input near the limits.
@export var steering_exponent := 1.5
## The maximum steering angle in radians.
## [br][br]
## [b]Note:[/b] This property is edited in the inspector in degrees. If you want to use degrees in a script, use [code]deg_to_rad[/code].
@export_range(0, 360, 0.1, "radians_as_degrees") var max_steering_angle := deg_to_rad(40.0)

@export_subgroup("Front Axle", "front_")
## The ratio that the wheels turn based on steering input.
## [br]The higher this value, the more the wheels will turn due to steering input.
@export var front_steering_ratio := 1.0
## Ackermann wheel steering angle correction
#@export var front_ackermann := 0.15
@export_subgroup("Rear Axle", "rear_")
## The ratio the wheels turn based on steering input.
## [br]The higher this value, the more the wheels will turn due to steering input.
@export var rear_steering_ratio := 0.0


@export_group("Throttle and Braking")
## The rate the throttle input changes to smooth input.
## Throttle input is between 0 and 1. Speed is in units per second.
@export var throttle_speed := 20.0
## Multiply the throttle speed by this based on steering input.
@export var throttle_steering_adjust := 0.1
## The rate braking input changes to smooth input.
## Braking input is between 0 and 1. Speed is in units per second.
@export var braking_speed := 10.0
## Multiplies the automatically calculated brake force.
## [br][br]
## reNFS patch：刹车扭矩上限现在由 brake_decel 决定，这个系数只管「轮胎已经
## 抱死时能提供多大摩擦力」这一项（见 wheel.gd 的 braking_help）。
@export var brake_force_multiplier := 1.0
## 刹车系统的能力上限（m/s²，目标减速度）。
## [br][br]
## reNFS patch：原来刹车扭矩是拿**轮胎的摩擦系数**推出来的
## （calculate_brake_force → calculate_average_tire_friction），
## 于是改胎摩擦系数会连刹车一起改 —— μ 从 3.0 降到 1.35，刹车减速度
## 直接掉一半。刹车系统和轮胎的路面摩擦系数是两回事：轮胎决定「最多能
## 刹住多少」，刹车系统决定「想刹多狠」。现在刹车扭矩按这个上限给，
## 实际减速度取刹车系统能力与轮胎摩擦力的较小值。
@export var brake_decel := 13.0
## Ratio of total brake force applied as front wheels : back wheels. If this value is
## below 0.0, this value will be automatically calculated instead.
@export var front_brake_bias := -1.0
## Prevents engine power from causing the tires to slip beyond this value.
## Values below 0 disable the effect.
@export var traction_control_max_slip := 8.0

@export_subgroup("Front Axle", "front_")
## How long the ABS releases the brake, in seconds, when the
## spin threshold is crossed.
@export var front_abs_pulse_time := 0.03
## The difference in speed required between the wheel and the
## driving surface for ABS to engage.
@export var front_abs_spin_difference_threshold := 12.0

@export_subgroup("Rear Axle", "rear_")
## How long the ABS releases the brake, in seconds, when the
## spin threshold is crossed.
@export var rear_abs_pulse_time := 0.03
## The difference in speed required between the wheel and the
## driving surface for ABS to engage.
@export var rear_abs_spin_difference_threshold := 12.0

@export_group("Stability")
## Stability applies torque forces to the vehicle body when the body angle
## relative to the direction of travel exceeds a threshold.
@export var enable_stability := true
## The yaw angle the vehicle must reach before stability is applied.
## Based on the dot product, 0 being straight, 1 being 90 degrees
@export var stability_yaw_engage_angle := 0.0
## Strength multiplier for the applied yaw correction.
@export var stability_yaw_strength := 6.0
## Additional strength multiplier for a grounded vehicle to overcome traction.
@export var stability_yaw_ground_multiplier := 2.0
## A multiplier for the torque used to keep the vehicle upright while airborne.
@export var stability_upright_spring := 1.0
## A multiplier for the torque used to dampen rotation while airborne.
@export var stability_upright_damping := 1000.0


@export_group("Motor")
## Maximum motor torque in NM.
@export var max_torque := 300.0
## Maximum motor RPM.
@export var max_rpm := 7000.0
## Idle motor RPM.
@export var idle_rpm := 1000.0
## Percentage of torque produced across the RPM range.
@export var torque_curve : Curve
## Variable motor drag based on RPM.
@export var motor_drag := 0.005
## Constant motor drag.
@export var motor_brake := 10.0
## Moment of inertia for the motor.
@export var motor_moment := 0.5
## The motor will use this rpm when launching from a stop.
@export var clutch_out_rpm := 3000.0
## Max clutch torque as a ratio of max motor torque.
@export var max_clutch_torque_ratio := 1.6


@export_group("Gearbox")
## Transmission gear ratios, the size of the array determines the number of gears
@export var gear_ratios : Array[float] = [ 3.8, 2.3, 1.7, 1.3, 1.0, 0.8 ] 
## Final drive ratio
@export var final_drive := 3.2
## Reverse gear ratio
@export var reverse_ratio := 3.3
## Time it takes to change gears on up shifts in seconds
@export var shift_time := 0.3
## Enables automatic gear changes
@export var automatic_transmission := true
## Timer to prevent the automatic gear shifts changing gears too quickly 
## in milliseconds
@export var automatic_time_between_shifts := 1000.0
## Drivetrain inertia
@export var gear_inertia := 0.02


@export_group("Drivetrain")
## Torque delivered to the front wheels vs the rear wheels.
## Value of 1 is FWD, a value of 0 is RWD, anything in between is AWD.
@export var front_torque_split := 0.0
## When enabled, the torque split will change based on wheel slip.
@export var variable_torque_split := false
## Torque split to interpolate toward when there is wheel slip. Variable Torque
## Split must be enabled.
@export var front_variable_split := 0.0
## How quickly to interpolate between torque splits in seconds.
@export var variable_split_speed := 1.0
@export_subgroup("Front Axle", "front_")
## The wheels of the axle will be forced to spin the same speed if there
## is at least this much torque applied. Keeps vehicle from spinning one wheel.
## Torque is measured after multiplied by the current gear ratio.
## Negative values will disable.
@export var front_locking_differential_engage_torque := 200.0
## The amount of torque vectoring to apply to the axle based on steering input.
## Only functions if the differential is locked.
## A value of 1.0 would apply all torque to the outside wheel.
@export var front_torque_vectoring := 0.0
@export_subgroup("Rear Axle", "rear_")
## The wheels of the axle will be forced to spin the same speed if there
## is at least this much torque applied. Keeps vehicle from spinning one wheel.
## Torque is measured after multiplied by the current gear ratio.
## Negative values will disable.
@export var rear_locking_differential_engage_torque := 200.0
## The amount of torque vectoring to apply to the axle based on steering input.
## Only functions if the differential is locked.
## A value of 1.0 would apply all torque to the outside wheel.
@export var rear_torque_vectoring := 0.0


@export_group("Suspension")
## Vehicle mass in kilograms.
@export var vehicle_mass := 1500.0
## The percentage of the vehicle mass over the front axle.
@export var front_weight_distribution := 0.5
## The center of gravity is calculated from the front weight distribution
## with the height centered on the wheel raycast positions. This will offset
## the height from that calculated position.
@export var center_of_gravity_height_offset := -0.2
## Multiplies the calculated inertia by this value.
## Greater inertia values will cause more force to be
## required to rotate the car.
@export var inertia_multiplier := 1.2

@export_subgroup("Front Axle", "front_")
## The amount of suspension travel in meters.
@export var front_spring_length := 0.15
## How much the spring is compressed when the vehicle is at rest.
## This is used to calculate the approriate spring rate for the wheel.
## A value of 0 would be a fully compressed spring.
@export var front_resting_ratio := 0.5
## Damping ratio is used to calculate the damping forces on the spring.
## A value of 1 would be critically damped. Passenger cars typically have a
## ratio around 0.3, while a race car could be as high as 0.9.
@export var front_damping_ratio := 0.4
## Bump damping multiplier applied to the damping force calculated from the
## damping ratio. A typical ratio for a passenger car is 2/3 bump damping to
## 3/2 rebound damping. Race cars typically run 3/2 bump to 2/3 rebound.
@export var front_bump_damp_multiplier := 0.6667
## Rebound damping multiplier applied to the damping force calculated from the
## damping ratio. A typical ratio for a passenger car is 2/3 bump damping to
## 3/2 rebound damping. Race cars typically run 3/2 bump to 2/3 rebound.
@export var front_rebound_damp_multiplier := 1.5
## Antiroll bar stiffness as a ratio to spring stiffness.
@export var front_arb_ratio := 0.25
## Wheel camber isn't simulated, but giving the raycast a slight angle helps
## with simulation stability. Measured in radians.
@export var front_camber := 0.01745329
## Toe of the tires measured in radians.
@export var front_toe := 0.01
## Multiplier for the force applied when the suspension is fully compressed.
## If the vehicle bounces off large bumps, reducing this will help.
@export var front_bump_stop_multiplier := 1.0
## If true the wheels of this axle will be aligned as if they were attached to
## a beam axle. This setting does not affect vehicle handling.
@export var front_beam_axle := false

@export_subgroup("Rear Axle", "rear_")
## The amount of suspension travel in meters. Rear suspension typically has
## more travel than the front.
@export var rear_spring_length := 0.2
## How much the spring is compressed when the vehicle is at rest.
## This is used to calculate the approriate spring rate for the wheel.
## A value of 1 would be a fully compressed spring. With a value of 0.5 the
## suspension will rest at the center of it's length.
@export var rear_resting_ratio := 0.5
## Damping ratio is used to calculate the damping forces on the spring.
## A value of 1 would be critically damped. Passenger cars typically have a
## ratio around 0.3, while a race car could be as high as 0.9.
@export var rear_damping_ratio := 0.4
## Bump damping multiplier applied to the damping force calulated from the
## damping ratio. A typical ratio for a passenger car is 2/3 bump damping to
## 3/2 rebound damping. Race cars typically run 3/2 bump to 2/3 rebound.
@export var rear_bump_damp_multiplier := 0.6667
## Rebound damping multiplier applied to the damping force calulated from the
## damping ratio. A typical ratio for a passenger car is 2/3 bump damping to
## 3/2 rebound damping. Race cars typically run 3/2 bump to 2/3 rebound.
@export var rear_rebound_damp_multiplier := 1.5
## Antiroll bar stiffness as a ratio to spring stiffness.
@export var rear_arb_ratio := 0.25
## Wheel camber isn't simulated, but giving the raycast a slight angle helps
## with simulation stability.
@export var rear_camber := 0.01745329
## Toe of the tires measured in radians.
@export var rear_toe := 0.01
## Multiplier for the force applied when the suspension is fully compressed.
## If the vehicle bounces off large bumps, reducing this will help.
@export var rear_bump_stop_multiplier := 1.0
## If true the wheels of this axle will be aligned as if they were attached to
## a beam axle. This setting does not affect vehicle handling.
@export var rear_beam_axle := false

@export_group("Suspension Limits")
## Multiplier for the hard-stop stiffness: the extra force (as a multiple of
## the spring rate, per millimeter) applied for every millimeter the body sinks
## past the fully compressed suspension.
##
## The GEVP bump stop alone is not enough: once the spring is fully compressed
## its force is pinned at a maximum, so a hard landing keeps driving the body
## down and the car ends up buried in the road. This term grows with the
## penetration depth and stops it.
@export var bump_stop_stiffness_multiplier := 30.0

@export_group("Tires")
## Represents the length of the tire contact patch in the brush tire model.
@export var contact_patch := 0.2
## Provides additional longitudinal grip when braking.
@export var braking_grip_multiplier := 1.5
## Tire force applied to the ground is also applied to the vehicle body as a
## torque centered on the wheel. 
@export var wheel_to_body_torque_multiplier := 1.0
## Represents tire stiffness in the brush tire model. Higher values increase
## the responsiveness of the tire.
## Surface detection uses node groups to identify the surface, so make sure
## your staticbodies and rigidbodies belong to one of these groups.
@export var tire_stiffnesses := { "Road" : 10.0, "Dirt" : 0.5, "Grass" : 0.5 }
## A multiplier for the amount of force a tire can apply based on the surface.
## Surface detection uses node groups to identify the surface, so make sure
## your staticbodies and rigidbodies belong to one of these groups.
@export var coefficient_of_friction := { "Road" : 3.0, "Dirt" : 2.4, "Grass" : 2.0 }
## A multiplier for the amount of rolling resistance force based on the surface.
## Surface detection uses node groups to identify the surface, so make sure
## your staticbodies and rigidbodies belong to one of these groups.
@export var rolling_resistance := { "Road" : 1.0, "Dirt" : 2.0, "Grass" : 4.0 }
## A multiplier to provide more grip based on the amount of lateral wheel slip.
## This can be used to keep vehicles from sliding a long distance, but may provide
## unrealistically high amounts of grip.
## Surface detection uses node groups to identify the surface, so make sure
## your staticbodies and rigidbodies belong to one of these groups.
@export var lateral_grip_assist := { "Road" : 0.05, "Dirt" : 0.0, "Grass" : 0.0}
## A multiplier to adjust longitudinal grip to differ from lateral grip.
## Useful for allowing vehicles to have wheel spin and maintain high lateral grip.
## Surface detection uses node groups to identify the surface, so make sure
## your staticbodies and rigidbodies belong to one of these groups.
@export var longitudinal_grip_ratio := { "Road" : 0.5, "Dirt": 0.5, "Grass" : 0.5}
@export_subgroup("Front Axle", "front_")
## Tire radius in meters
@export var front_tire_radius := 0.3
## Tire width in millimeters. The width doesn't directly affect tire friction,
## but reduces the effects of tire load sensitivity.
@export var front_tire_width := 245.0
## Wheel mass in kilograms.
@export var front_wheel_mass := 15.0
@export_subgroup("Rear Axle", "rear_")
## Tire radius in meters
@export var rear_tire_radius := 0.3
## Tire width in millimeters. The width doesn't directly affect tire friction,
## but reduces the effects of tire load sensitivity.
@export var rear_tire_width := 245.0
## Wheel mass in kilograms.
@export var rear_wheel_mass := 15.0


@export_group("Aerodynamics")
## The drag coefficient quantifies how much [b]drag[/b] (force against thrust)
## the vehicle receives when moving through air. In the drag equation,
## a lower drag coefficient means the vehicle will experience less drag
## force, allowing it to move faster.
## [br]Typically, the drag coefficient is assumed from the shape of the
## body, where more teardrop-shaped bodies experience a lower drag coefficient.
## Un-streamlined cylindrical bodies have a drag coefficient of
## around [code]0.80[/code], while more streamlined teardrop-shaped bodies 
## can have a drag coefficient as low as [code]0.05[/code], or even lower.
## [br]As a more relevant example, most cars have drag coefficients
## around [code]0.40[/code].
@export var coefficient_of_drag := 0.3
## From [url=https://www.grc.nasa.gov/www/k-12/VirtualAero/BottleRocket/airplane/density.html#:~:text=Halving%20the%20density%20halves%20the,above%20which%20it%20cannot%20fly.]NASA[/url]:
## [i]"Halving the density halves the lift, halving the density halves the drag. The [lb]air[rb] density depends on the type of [lb]air[rb] and the depth of the [lb]air[rb]. In the atmosphere, air density decreases as altitude increases. This explains why airplanes have a flight ceiling, an altitude above which it cannot fly."[/i]
@export var air_density := 1.225
## The amount of surface area the front-facing part of the vehicle has,
## in meters squared ([code]m^2[/code]).
## [br][br]
## [b]Note:[/b] You do not have to calculate this value to be exact,
## a rough estimate - or even something completely different, depending
## on the result you want - will do.
@export var frontal_area := 2.0

const ANGULAR_VELOCITY_TO_RPM := 60.0 / TAU

## 上换挡点（占红断油转速的比例）。
##
## 上游是「理想转速超过红断油才升挡」，也就是把每台车都推到断油极限才换挡。
## 真车的自动挡在 ~90~95% 红线就升挡了；而在游戏里，上游这条规则有个致命的
## 副作用：**扭矩稍弱的车会永远卡在低挡上** —— 会卡在 2 挡 5712 rpm
## （红断油 5800）上不去，升挡条件差 88 rpm 永远不满足，车就钉在那儿了。
##
## 提前到 93% 红线升挡后，扭矩余量小一点的车也能顺利换上挡。
## 降挡判据用的是**低一挡**的转速（见 process_transmission），所以不会来回打齿。
const UPSHIFT_RPM_RATIO := 0.93

var wheel_array : Array[Wheel] = []
var axles : Array[Axle] = []
var front_axle : Axle
var rear_axle : Axle
var drive_wheels : Array[Wheel] = []

## Controller Inputs: An external script should set these values
var throttle_input := 0.0
var steering_input := 0.0
var brake_input := 0.0
var handbrake_input := 0.0
var clutch_input := 0.0
################################################################

var is_ready := false
var local_velocity := Vector3.ZERO
var previous_global_position := Vector3.ZERO
var speed := 0.0
var motor_rpm := 0.0

var steering_amount := 0.0
var steering_exponent_amount := 0.0
var true_steering_amount := 0.0
var throttle_amount := 0.0
var brake_amount := 0.0
var clutch_amount := 0.0
var current_gear := 0
var requested_gear := 0
var torque_output := 0.0
var clutch_torque := 0.0
var max_clutch_torque := 0.0
var drive_axles_inertia := 0.0
var complete_shift_delta_time := 0.0
var last_shift_delta_time := 0.0
var average_drive_wheel_radius := 0.0
var current_torque_split := 0.0
var true_torque_split := 0.0
var brake_force := 0.0
var max_brake_force := 0.0
var handbrake_force := 0.0
var max_handbrake_force := 0.0
var is_braking := false
var motor_is_redline := false
var is_shifting := false
var is_up_shifting := false
var need_clutch := false
var tcs_active := false
var stability_active := false
var stability_yaw_torque := 0.0
var stability_torque_vector := Vector3.ZERO
var front_axle_position := Vector3.ZERO
var rear_axle_position := Vector3.ZERO
## 轴距（米），给自行车模型的横摆角速度参考值用。
var wheel_base := 2.5
## 转向防滑介入的当前状态（跨帧保持，回差用）。
var _spin_assist_active := false

var delta_time := 0.0

var vehicle_inertia : Vector3
var current_gravity : Vector3

class Axle:
	var wheels : Array[Wheel] = []
	var is_drive_axle := false
	var inertia := 0.0
	var handbrake := false
	var brake_bias := 0.5
	var rotation_split := 0.5
	var applied_split := 0.5
	var torque_vectoring := 0.0
	var suspension_compression_left := 0.0
	var suspension_compression_right := 0.0
	var tire_size_correction := 0.0
	var differential_lock_torque := 0.0
	
	func get_spin() -> float:
		var spin := 0.0
		for wheel in wheels:
			spin = maxf(spin, wheel.spin)
		return spin * tire_size_correction
	
	func get_average_spin() -> float:
		var spin := 0.0
		for wheel in wheels:
			spin += wheel.spin
		return spin / wheels.size()
	
	func get_max_wheel_slip_y() -> float:
		var slip := 0.0
		for wheel in wheels:
			slip = maxf(slip, wheel.slip_vector.y)
		return slip

func _ready():
	initialize()

func _integrate_forces(state : PhysicsDirectBodyState3D):
	current_gravity = state.total_gravity

func initialize():
	# Check to verify that surface types are provided
	if tire_stiffnesses.size() == 0:
		push_error("No surface types provided for tire stiffness")
		return
	
	if coefficient_of_friction.size() == 0:
		push_error("No surface types provided for coefficient of friction")
		return
	
	if rolling_resistance.size() == 0:
		push_error("No surface types provided in rolling resistance")
		return
	
	if lateral_grip_assist.size() == 0:
		push_error("No surface types provided in lateral grip assist")
		return
	
	if longitudinal_grip_ratio.size() == 0:
		push_error("No surface types provided in longitudinal grip ratio")
		return
	
	var default_surface : String = tire_stiffnesses.keys()[0]
	
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	mass = vehicle_mass
	var center_of_gravity := calculate_center_of_gravity(front_weight_distribution)
	center_of_gravity.y += center_of_gravity_height_offset
	center_of_mass = center_of_gravity
	max_clutch_torque = max_torque * max_clutch_torque_ratio
	
	front_axle = Axle.new()
	front_axle.wheels.append(front_left_wheel)
	front_axle.wheels.append(front_right_wheel)
	front_axle.torque_vectoring = front_torque_vectoring
	front_left_wheel.opposite_wheel = front_right_wheel
	front_left_wheel.beam_axle = 1.0 if front_beam_axle else 0.0
	front_right_wheel.opposite_wheel = front_left_wheel
	front_right_wheel.beam_axle = -1.0 if front_beam_axle else 0.0
	rear_axle = Axle.new()
	rear_axle.wheels.append(rear_left_wheel)
	rear_axle.wheels.append(rear_right_wheel)
	rear_axle.torque_vectoring = rear_torque_vectoring
	rear_left_wheel.opposite_wheel = rear_right_wheel
	rear_left_wheel.beam_axle = 1.0 if rear_beam_axle else 0.0
	rear_right_wheel.opposite_wheel = rear_left_wheel
	rear_right_wheel.beam_axle = -1.0 if rear_beam_axle else 0.0
	rear_axle.handbrake = true
	
	axles.append(front_axle)
	axles.append(rear_axle)
	
	wheel_array.append(front_left_wheel)
	wheel_array.append(front_right_wheel)
	wheel_array.append(rear_left_wheel)
	wheel_array.append(rear_right_wheel)
	
	var max_tire_radius := maxf(front_tire_radius, rear_tire_radius)
	front_axle.tire_size_correction = max_tire_radius / front_tire_radius
	rear_axle.tire_size_correction = max_tire_radius / rear_tire_radius
	
	front_axle.differential_lock_torque = front_locking_differential_engage_torque
	rear_axle.differential_lock_torque = rear_locking_differential_engage_torque
	
	for wheel in wheel_array:
		wheel.surface_type = default_surface
		wheel.tire_stiffnesses = tire_stiffnesses
		wheel.contact_patch = contact_patch
		wheel.braking_grip_multiplier = braking_grip_multiplier
		wheel.coefficient_of_friction = coefficient_of_friction
		wheel.rolling_resistance = rolling_resistance
		wheel.lateral_grip_assist = lateral_grip_assist
		wheel.longitudinal_grip_ratio = longitudinal_grip_ratio
		wheel.wheel_to_body_torque_multiplier = wheel_to_body_torque_multiplier
	
	var front_weight_per_wheel := vehicle_mass * front_weight_distribution * 4.9
	var front_spring_rate := calculate_spring_rate(front_weight_per_wheel, front_spring_length, front_resting_ratio)
	var front_damping_rate := calculate_damping(front_weight_per_wheel, front_spring_rate, front_damping_ratio)
	
	for wheel in front_axle.wheels:
		wheel.wheel_mass = front_wheel_mass
		wheel.tire_radius = front_tire_radius
		wheel.tire_width = front_tire_width
		wheel.steering_ratio = front_steering_ratio
		wheel.spring_length = front_spring_length
		wheel.spring_rate = front_spring_rate
		wheel.bump_stop_rate = front_spring_rate * bump_stop_stiffness_multiplier
		wheel.antiroll = front_spring_rate * front_arb_ratio
		wheel.slow_bump = front_damping_rate * front_bump_damp_multiplier
		wheel.slow_rebound = front_damping_rate * front_rebound_damp_multiplier
		wheel.fast_bump = front_damping_rate * front_bump_damp_multiplier * 0.5
		wheel.fast_rebound = front_damping_rate * front_rebound_damp_multiplier * 0.5
		wheel.bump_stop_multiplier = front_bump_stop_multiplier
		wheel.mass_over_wheel = vehicle_mass * front_weight_distribution * 0.5
		wheel.abs_pulse_time = front_abs_pulse_time
		wheel.abs_spin_difference_threshold = -absf(front_abs_spin_difference_threshold)
	
	var rear_weight_per_wheel := vehicle_mass * (1.0 - front_weight_distribution) * 4.9
	var rear_spring_rate := calculate_spring_rate(rear_weight_per_wheel, rear_spring_length, rear_resting_ratio)
	var rear_damping_rate := calculate_damping(rear_weight_per_wheel, rear_spring_rate, rear_damping_ratio)
	
	for wheel in rear_axle.wheels:
		wheel.wheel_mass = rear_wheel_mass
		wheel.tire_radius = rear_tire_radius
		wheel.tire_width = rear_tire_width
		wheel.steering_ratio = rear_steering_ratio
		wheel.spring_length = rear_spring_length
		wheel.spring_rate = rear_spring_rate
		wheel.bump_stop_rate = rear_spring_rate * bump_stop_stiffness_multiplier
		wheel.antiroll = rear_spring_rate * rear_arb_ratio
		wheel.slow_bump = rear_damping_rate * rear_bump_damp_multiplier
		wheel.slow_rebound = rear_damping_rate * rear_rebound_damp_multiplier
		wheel.fast_bump = rear_damping_rate * rear_bump_damp_multiplier * 0.5
		wheel.fast_rebound = rear_damping_rate * rear_rebound_damp_multiplier * 0.5
		wheel.bump_stop_multiplier = rear_bump_stop_multiplier
		wheel.mass_over_wheel = vehicle_mass * (1.0 - front_weight_distribution) * 0.5
		wheel.abs_pulse_time = rear_abs_pulse_time
		wheel.abs_spin_difference_threshold = -absf(rear_abs_spin_difference_threshold)
	
	var wheel_base := rear_left_wheel.position.z - front_left_wheel.position.z
	## reNFS patch：轴距要留着给自行车模型的横摆角速度参考值用
	## （转向防滑介入的判据，见 get_reference_yaw_rate）。
	self.wheel_base = absf(wheel_base)
	var front_track_width := front_right_wheel.position.x - front_left_wheel.position.x
	var front_ackermann := (atan((wheel_base * tan(max_steering_angle)) / (wheel_base - (front_track_width * 0.5 * tan(max_steering_angle)))) / max_steering_angle) - 1.0
	var rear_track_width := rear_right_wheel.position.x - rear_left_wheel.position.x
	var rear_ackermann := (atan((wheel_base * tan(max_steering_angle)) / (wheel_base - (rear_track_width * 0.5 * tan(max_steering_angle)))) / max_steering_angle) - 1.0
	
	front_left_wheel.ackermann = front_ackermann
	front_left_wheel.rotation.z = -front_camber
	front_left_wheel.toe = -front_toe
	front_right_wheel.ackermann = -front_ackermann
	front_right_wheel.rotation.z = front_camber
	front_right_wheel.toe = front_toe
	rear_left_wheel.ackermann = rear_ackermann
	rear_left_wheel.rotation.z = -rear_camber
	rear_left_wheel.toe = -rear_toe
	rear_right_wheel.ackermann = -rear_ackermann
	rear_right_wheel.rotation.z = rear_camber
	rear_right_wheel.toe = rear_toe
	
	if front_brake_bias < 0.0:
		var front_axle_spring_force := calculate_axle_spring_force(0.6, front_spring_length, front_spring_rate)
		var total_spring_froce := front_axle_spring_force + calculate_axle_spring_force(0.4, rear_spring_length, rear_spring_rate)
		front_brake_bias = front_axle_spring_force / total_spring_froce
	
	front_axle.brake_bias = front_brake_bias
	rear_axle.brake_bias = 1.0 - front_brake_bias
	
	for wheel in wheel_array:
		wheel.initialize()
	
	if front_torque_split > 0.0 or variable_torque_split:
		front_axle.is_drive_axle = true
	if front_torque_split < 1.0 or variable_torque_split:
		rear_axle.is_drive_axle = true
	
	for wheel in front_axle.wheels:
		front_axle.inertia += wheel.wheel_moment
		if front_axle.is_drive_axle:
			drive_axles_inertia += wheel.wheel_moment
			drive_wheels.append(wheel)
			wheel.is_driven = true
			average_drive_wheel_radius += wheel.tire_radius
	
	for wheel in rear_axle.wheels:
		rear_axle.inertia += wheel.wheel_moment
		if rear_axle.is_drive_axle:
			drive_axles_inertia += wheel.wheel_moment
			drive_wheels.append(wheel)
			wheel.is_driven = true
			average_drive_wheel_radius += wheel.tire_radius
	
	average_drive_wheel_radius /= drive_wheels.size()
	previous_global_position = global_position
	
	calculate_brake_force()
	
	is_ready = true

func _physics_process(delta : float) -> void:
	if not is_ready:
		return
	
	## For stability calculations, we need the vehicle body inertia which isn't
	## available immediately
	if not vehicle_inertia:
		var rigidbody_inertia := PhysicsServer3D.body_get_direct_state(get_rid()).inverse_inertia.inverse()
		if rigidbody_inertia.is_finite():
			vehicle_inertia = rigidbody_inertia * inertia_multiplier
			inertia = vehicle_inertia
	
	delta_time += delta
	local_velocity = lerp(((global_transform.origin - previous_global_position) / delta) * global_transform.basis, local_velocity, 0.5)
	previous_global_position = global_position
	speed = local_velocity.length()
	
	process_drag()
	process_braking(delta)
	process_steering(delta)
	process_throttle(delta)
	process_motor(delta)
	process_clutch(delta)
	process_transmission()
	process_drive(delta)
	process_forces(delta)
	process_stability()

func process_drag() -> void:
	var drag := 0.5 * air_density * pow(speed, 2.0) * frontal_area * coefficient_of_drag
	if drag > 0.0:
		apply_central_force(-linear_velocity.normalized() * drag)

func process_braking(delta : float) -> void:
	if (brake_input < brake_amount):
		brake_amount -= braking_speed * delta
		if (brake_input > brake_amount):
			brake_amount = brake_input
	
	elif (brake_input > brake_amount):
		brake_amount += braking_speed * delta
		if (brake_input < brake_amount):
			brake_amount = brake_input
	
	if brake_amount > 0.0:
		is_braking = true
	else:
		is_braking = false
	
	brake_force = brake_amount * max_brake_force
	handbrake_force = handbrake_input * max_handbrake_force

func process_steering(delta : float) -> void:
	## reNFS patch：速度敏感锁转角。前轮转角超过轮胎的峰值侧偏角之后横向力
	## 进入峰后回落，固定 31° 的锁转角把满舵推到峰值的 4 倍 —— 越打越推头。
	## 这里按车速把锁转角压到峰值附近（见 steer_lock_ref_* 的说明）。
	var steer_lock := get_steer_lock()

	## Adjust steering speed based on vehicle speed and max steering angle.
	## reNFS patch：车速衰减在 steer_decay_speed_cap 处封顶 —— 原来一路按
	## 1/v 衰减，240 km/h 满舵要 1.8 s。
	var decay_speed := minf(maxf(speed, 0.5), steer_decay_speed_cap)
	var steer_speed_correction := steering_speed / (decay_speed * steering_speed_decay) / max_steering_angle

	## If the steering input is opposite the current steering, apply countersteering speed instead
	if signf(steering_input) != signf(steering_amount):
		steer_speed_correction = countersteer_speed / (decay_speed * steering_speed_decay)

	## 转向防滑介入的判据（reNFS patch）
	## [br][br]
	## 原来是「前轮侧偏角 > 0.15 rad」，可侧偏角在转弯初期基本等于转向角本身，
	## 于是每次打方向都会触发，方向盘跟玩家抢方向。现在用横摆角速度误差：
	## 车实际转得比轮胎能给的还快 = 真的在甩尾，才介入。
	## [br][br]
	## 基准必须是**不依赖方向盘**的抓地极限 —— 早先一版拿自行车模型的参考
	## 横摆角速度（v·tan(δ)/L）当基准，介入把方向盘拉回 0 之后参考值也跟着
	## 塌成 0，于是解除条件永远不成立，介入一旦触发就再也解不开（方向盘被钉死）。
	var yaw_limit := get_grip_yaw_limit()
	var oversteer := false
	## reNFS patch：踩刹车时不判甩尾。重刹会把载荷转到前轴，车转得比「平均
	## 摩擦系数 × g ÷ 车速」快是正常的循迹刹车旋转，不是甩尾。之前这里一样
	## 判成甩尾，介入把方向盘从 0.7 拉到 0、再等解除后慢慢爬回来 —— 重刹
	## 带方向入弯就是「先能转一下 → 方向被夺走 → 等一下才能转」，手感像
	## 转弯有延迟。实测 150 km/h 重刹 + 舵 0.7：介入 53 帧、steering_amount
	## 掉到 0、到 90% 输入要 0.82~1.59 s（不介入时 0.4~0.5 s）。
	var braking_now := brake_amount > 0.05
	if not braking_now and absf(steering_input) > 0.05 and signf(angular_velocity.y) == signf(steering_input):
		## reNFS patch：横摆超限 **且** 后轴比前轴滑得凶，才算甩尾。
		## 只看横摆会在转向响应过冲时误判（前轴转向不足，后轴还有余量）。
		oversteer = absf(angular_velocity.y) > yaw_limit * steering_spin_assist and get_axle_slip_balance() > steering_spin_balance
	if oversteer:
		_spin_assist_active = true
	elif braking_now or absf(angular_velocity.y) < yaw_limit * steering_spin_assist_release:
		_spin_assist_active = false
	var steer_assist_engaged := _spin_assist_active

	if (steering_input < steering_amount):
		## reNFS patch：玩家反打（steering_input 已反号）时走正常分支 —— 原来
		## 介入会把 steering_amount 钳在 0.0，反打永远打不进去，甩尾时无法救车。
		if steer_assist_engaged and steering_input >= 0.0:
			## 车在甩：把方向盘往回拉（对玩家当前的反打方向）。
			steering_amount += steer_speed_correction * delta
			if (steering_amount > 0.0):
				steering_amount = 0.0
		else:
			steering_amount -= steer_speed_correction * delta
			if (steering_input > steering_amount):
				steering_amount = steering_input

	elif (steering_input > steering_amount):
		if steer_assist_engaged and steering_input <= 0.0:
			steering_amount -= steer_speed_correction * delta
			if (steering_amount < 0.0):
				steering_amount = 0.0
		else:
			steering_amount += steer_speed_correction * delta
			if (steering_input < steering_amount):
				steering_amount = steering_input

	## Steering exponent adjustment
	var steering_adjust := pow(absf(steering_amount), steering_exponent) * signf(steering_amount)
	
	## Correct steering toward the direction of travel for countersteer assist
	var steer_correction := (1.0 - absf(steering_adjust)) * clampf(asin(local_velocity.normalized().x), -max_steering_angle, max_steering_angle) * countersteer_assist
	
	## Don't apply corrections at low velocity or reversing
	if local_velocity.z > -0.5:
		steer_correction = 0
	else:
		steer_correction = steer_correction / -max_steering_angle
	
	## Keeps steering corrections from getting stuck under certain circumstances
	var steer_correction_amount := 1.0
	if signf(steering_adjust + steer_correction) != signf(steering_input) and 1.0 - absf(steering_input) < steer_correction_amount:
		steer_correction_amount = clampf(steer_correction_amount - (steering_speed * delta), 0.0, 1.0)
	else:
		steer_correction_amount = clampf(steer_correction_amount + (steering_speed * delta), 0.0, 1.0)
	
	steer_correction *= steer_correction_amount
	
	true_steering_amount = clampf(steering_adjust + steer_correction, -max_steering_angle, max_steering_angle)
	
	for wheel in wheel_array:
		wheel.steer(steering_adjust + steer_correction, steer_lock)

func process_throttle(delta : float) -> void:
	var throttle_delta := throttle_speed * delta
	
	if (throttle_input < throttle_amount):
		throttle_amount -= throttle_delta
		if (throttle_input > throttle_amount):
			throttle_amount = throttle_input
	
	elif (throttle_input >= throttle_amount):
		throttle_amount += throttle_delta
		if (throttle_input < throttle_amount):
			throttle_amount = throttle_input
	
	## Cut throttle at redline and when shifting
	if motor_is_redline or is_shifting:
		throttle_amount = 0.0
	
	## Disengage clutch when shifting or below motor idle
	if is_shifting:
		clutch_amount = 1.0
	elif need_clutch and current_gear != 0 and throttle_amount > 0.02:
		# Launching from a stop: slip the clutch in progressively as the engine
		# revs instead of holding it fully disengaged until clutch_out_rpm.
		# The clutch transmits torque from the first throttle input and is fully
		# engaged by the time the engine reaches clutch_out_rpm.
		var launch_span := maxf(clutch_out_rpm, idle_rpm) - idle_rpm + 1.0
		var engagement := clampf((motor_rpm - idle_rpm) / launch_span, 0.0, 1.0)
		clutch_amount = clampf(1.0 - engagement, clutch_input, 1.0)
	elif need_clutch:
		clutch_amount = 1.0
	else:
		clutch_amount = clutch_input

func process_motor(delta : float) -> void:
	var drag_torque := motor_rpm * motor_drag
	torque_output = get_torque_at_rpm(motor_rpm) * throttle_amount
	## Adjust torque based on throttle input, clutch input, and motor drag
	torque_output -= drag_torque * (1.0 + (clutch_amount * (1.0 - throttle_amount)))
	
	## Prevent motor from outputting torque below idle or far beyond redline
	var new_rpm := motor_rpm
	new_rpm += ANGULAR_VELOCITY_TO_RPM * delta * torque_output / motor_moment
	motor_is_redline = false
	if new_rpm > max_rpm * 1.1 or new_rpm <= idle_rpm:
		torque_output = 0.0
		if new_rpm > max_rpm * 1.1:
			motor_is_redline = true
	
	## reNFS patch: the original subtracts the motor drag a second time here
	## (`torque_output - drag_torque`), even though torque_output above has
	## already had it removed. The engine therefore lost its drag twice, and
	## only the remainder reached the clutch: a 107 Nm engine idling at
	## 5700 rpm delivered 18 Nm instead of 46 Nm and capped the car at
	## 83 km/h. The drag is an internal loss of the engine, so it belongs
	## in torque_output exactly once; the clutch reaction is handled by
	## process_clutch() below.
	motor_rpm += ANGULAR_VELOCITY_TO_RPM * delta * torque_output / motor_moment
	
	## Disengage clutch when near idle
	if motor_rpm < idle_rpm + 100:
		need_clutch = true
	elif new_rpm > maxf(clutch_out_rpm, idle_rpm):
		need_clutch = false
	
	motor_rpm = maxf(motor_rpm, idle_rpm)

func process_clutch(delta : float):
	if current_gear == 0:
		return
	
	## Formula to calculate the forces needed to keep the drivetrain and motor closely coupled
	var current_gear_ratio := get_gear_ratio(current_gear)
	var drive_inertia := motor_moment + (pow(absf(current_gear_ratio), 2.0) * gear_inertia) + drive_axles_inertia
	var drive_inertia_R := drive_inertia / (current_gear_ratio * current_gear_ratio)
	var reaction_torque := get_drive_wheels_reaction_torque() / current_gear_ratio
	var speed_difference := (motor_rpm / ANGULAR_VELOCITY_TO_RPM) - (get_drivetrain_spin() * current_gear_ratio)
	if speed_difference < 0.0:
		speed_difference = -sqrt(-speed_difference)
	var a := (motor_moment * drive_inertia_R * speed_difference) / delta
	var b := motor_moment * reaction_torque
	var c := drive_inertia_R * torque_output
	var clutch_factor := (1.0 - clutch_amount)
	var tcs_torque_reduction := 0.0
	clutch_torque = ((a - b + c)/(motor_moment + drive_inertia_R)) * clutch_factor
	clutch_torque = clampf(clutch_torque, -max_clutch_torque * clutch_factor, max_clutch_torque * clutch_factor)
	
	## Check if traction control is needed and adjust motor speed and clutch torque if needed
	if traction_control_max_slip > 0.0:
		var slip_y := 0.0
		for axle in axles:
			slip_y = maxf(slip_y, axle.get_max_wheel_slip_y())
		if slip_y > traction_control_max_slip:
			tcs_torque_reduction = torque_output
			clutch_torque = 0.0
			tcs_active = true
		else:
			tcs_active = false
	
	var clutch_reaction_torque := clutch_torque + tcs_torque_reduction
	var new_rpm := motor_rpm - ((ANGULAR_VELOCITY_TO_RPM * delta * clutch_reaction_torque) / motor_moment)
	if new_rpm < idle_rpm:
		new_rpm = idle_rpm
	if new_rpm < idle_rpm + 100:
		need_clutch = true
	elif new_rpm > maxf(clutch_out_rpm, idle_rpm):
		need_clutch = false
	if new_rpm > max_rpm * 1.1:
		new_rpm = max_rpm * 1.1
	
	motor_rpm = new_rpm

func process_transmission() -> void:
	if is_shifting:
		if delta_time > complete_shift_delta_time:
			complete_shift()
		return
	
	## For automatic transmissions to determine when to shift the current wheel speed and 
	## what the wheel speed would be without slip are used. This allows vehicles to spin the
	## tires without immediately shifting to the next gear.
	
	if automatic_transmission:
		var reversing := false
		var ideal_wheel_spin := speed / average_drive_wheel_radius
		var drivetrain_spin := get_drivetrain_spin()
		var real_wheel_spin := drivetrain_spin * get_gear_ratio(current_gear)
		## 单速变速箱（纯电，gears 只有一项）在倒挡（current_gear = -1）时
		## gear_ratios[-2] 会越界，且倒挡本来也用不到「理想挡位转速」。
		var current_ideal_gear_rpm := 0.0
		if current_gear > 0:
			current_ideal_gear_rpm = gear_ratios[current_gear - 1] * final_drive * ideal_wheel_spin * ANGULAR_VELOCITY_TO_RPM
		var current_real_gear_rpm := real_wheel_spin * ANGULAR_VELOCITY_TO_RPM
		
		if current_gear == -1:
			reversing = true
		
		if not reversing:
			var previous_gear_rpm := 0.0
			if current_gear - 1 > 0:
				previous_gear_rpm = get_gear_ratio(current_gear - 1) * maxf(drivetrain_spin, ideal_wheel_spin) * ANGULAR_VELOCITY_TO_RPM
			
			
			if current_gear < gear_ratios.size():
				if current_gear > 0:
					if current_ideal_gear_rpm > max_rpm * UPSHIFT_RPM_RATIO:
						if delta_time - last_shift_delta_time > shift_time:
							shift(1)
					if current_ideal_gear_rpm > max_rpm * 0.8 and current_real_gear_rpm > max_rpm * UPSHIFT_RPM_RATIO:
						if delta_time - last_shift_delta_time > shift_time:
							shift(1)
				elif current_gear == 0 and (throttle_input > 0.05 or motor_rpm > maxf(clutch_out_rpm, idle_rpm)):
					# Engage first gear as soon as the throttle is pressed from a
					# standstill; the slipping clutch handles the launch.
					shift(1)
			if current_gear - 1 > 0:
				if current_gear > 1 and previous_gear_rpm < 0.75 * max_rpm:
					if delta_time - last_shift_delta_time > shift_time:
						shift(-1)
		
		if absf(current_gear) <= 1 and brake_input > 0.75:
			if not reversing:
				if speed < 1.0 or local_velocity.z > 0.0:
					if delta_time - last_shift_delta_time > shift_time:
						shift(-1)
			else:
				if speed < 1.0 or local_velocity.z < 0.0:
					if delta_time - last_shift_delta_time > shift_time:
						shift(1)

func process_drive(delta : float) -> void:
	var current_gear_ratio := get_gear_ratio(current_gear)
	var drive_torque := 0.0
	var drive_inertia := motor_moment + pow(current_gear_ratio, 2) * gear_inertia
	var is_slipping := get_is_a_wheel_slipping()
	
	if current_gear != 0:
		drive_torque = clutch_torque * current_gear_ratio
	
	## Check for slip and adjust variable torque split
	if variable_torque_split:
		if is_slipping and throttle_amount > 0.1:
			current_torque_split = clampf(current_torque_split + (delta / variable_split_speed), 0.0, 1.0)
		else:
			current_torque_split = clampf(current_torque_split - (delta / variable_split_speed), 0.0, 1.0)
	
	## Same formula to keep the motor and drivetrain couple, but to keep the front and rear axles
	## coupled. Modified to allow for a torque split.
	true_torque_split = lerpf(front_torque_split, front_variable_split, current_torque_split)
	var axle_a := front_axle
	var axle_b := rear_axle
	if true_torque_split <= 0.5:
		axle_a = rear_axle
		axle_b = front_axle
	var axle_difference := axle_a.get_spin() - axle_b.get_spin()
	var a : float = (axle_a.inertia * axle_b.inertia * axle_difference) / delta
	var b : float = axle_a.inertia
	var c : float = axle_b.inertia * drive_torque
	var transfer_torque := (a - b + c)/(axle_a.inertia + axle_b.inertia)
	transfer_torque = clampf(transfer_torque, -absf(drive_torque), absf(drive_torque)) * (1.0 - absf((0.5 - true_torque_split) * 2.0))
	var transfer_torque_2 := drive_torque - transfer_torque
	
	process_axle_drive(axle_b, transfer_torque, drive_inertia, delta)
	process_axle_drive(axle_a, transfer_torque_2, drive_inertia, delta)

func process_axle_drive(axle : Axle, torque : float, drive_inertia : float, delta : float) -> void:
	if not axle.is_drive_axle:
		torque = 0.0
		drive_inertia = 0.0
	
	var allow_abs := true
	
	## If the handbrake in engaged, disable the antilock brakes
	if axle.handbrake:
		brake_force += handbrake_force
		allow_abs = false
	
	## If enough torque is applied to the axle, lock to wheel speeds and add
	## torque vectoring
	if axle.is_drive_axle and axle.differential_lock_torque >= 0.0:
		if absf(torque) > axle.differential_lock_torque:
			axle.rotation_split = 0.5 + (axle.torque_vectoring * -steering_input)
			var couple_spin := axle.get_average_spin()
			axle.wheels[0].spin = couple_spin * axle.rotation_split * 2.0
			axle.wheels[1].spin = couple_spin * (1.0 - axle.rotation_split) * 2.0
			axle.rotation_split = (axle.rotation_split * 2.0) - 1.0
		elif torque != 0.0:
			var left_reaction_torque_ratio := -absf((axle.wheels[0].get_reaction_torque()) / torque)
			var right_reaction_torque_ratio := absf((axle.wheels[1].get_reaction_torque()) / torque)
			axle.rotation_split = maxf(axle.rotation_split, left_reaction_torque_ratio)
			axle.rotation_split = minf(axle.rotation_split, right_reaction_torque_ratio)
	
	var rotation_sum := 0.0
	var split := (axle.rotation_split + 1.0) * 0.5
	axle.applied_split = axle.rotation_split
	rotation_sum += axle.wheels[0].process_torque(torque * split, drive_inertia, brake_force * 0.5 * axle.brake_bias, allow_abs, delta)
	rotation_sum += axle.wheels[1].process_torque(torque * (1.0 - split), drive_inertia, brake_force * 0.5 * axle.brake_bias, allow_abs, delta)
	axle.rotation_split = clampf(rotation_sum, -1.0, 1.0)

func process_forces(delta : float) -> void:
	## Spring compression values are kept for antiroll bar calculations
	for axle in axles:
		var previous_compression_left : float = axle.suspension_compression_left
		axle.suspension_compression_left = axle.wheels[0].process_forces(axle.suspension_compression_right, is_braking, delta)
		axle.suspension_compression_right = axle.wheels[1].process_forces(previous_compression_left, is_braking, delta)

func process_stability() -> void:
	var is_stability_on := false
	## Calculates the angle of the vehicle in relation to the direction of travel
	## and applies necessary stabilizing forces.
	if enable_stability:
		stability_yaw_torque = 0.0
		var plane_xz := Vector2(local_velocity.x, local_velocity.z)
		if plane_xz.y < 0 and plane_xz.length() > 1.0:
			plane_xz = plane_xz.normalized()
			var yaw_angle := 1.0 - absf(plane_xz.dot(Vector2.UP))
			if yaw_angle > stability_yaw_engage_angle and signf(angular_velocity.y) == signf(plane_xz.x):
				stability_yaw_torque = (yaw_angle - stability_yaw_engage_angle) * stability_yaw_strength
				stability_yaw_torque *= vehicle_inertia.y * clampf(absf(angular_velocity.y) - 0.5, 0.0, 1.0)
		
		stability_torque_vector = Vector3.ZERO
		if get_wheel_contact_count() < 3:
			stability_torque_vector = (global_transform.basis.y.cross(Vector3.UP) * vehicle_inertia * stability_upright_spring) + (-angular_velocity * stability_upright_damping)
			apply_torque(stability_torque_vector)
		else:
			stability_yaw_torque *= stability_yaw_ground_multiplier
		
		if stability_yaw_torque:
			is_stability_on = true
			stability_yaw_torque *= signf(-local_velocity.x)
			apply_torque(global_transform.basis.y * stability_yaw_torque)
	
	stability_active = is_stability_on

func manual_shift(count : int) -> void:
	if not automatic_transmission:
		shift(count)

func shift(count : int) -> void:
	if is_shifting:
		return
	
	## Handles gear change requests and timings
	requested_gear = current_gear + count
	
	if requested_gear <= gear_ratios.size() and requested_gear >= -1:
		if current_gear == 0:
			complete_shift()
		else:
			complete_shift_delta_time = delta_time + shift_time
			clutch_amount = 1.0
			is_shifting = true
			if count > 0:
				is_up_shifting = true

func complete_shift() -> void:
	## Called when it is time to complete a shift in progress
	if current_gear == -1:
		brake_amount = 0.0
	## requested_gear >= 1：降到倒挡（-1）时没有 gear_ratios[-2]，且倒挡不需要
	## 同步转速（单速变速箱只有一项，越界会直接报错）。
	if requested_gear < current_gear and requested_gear >= 1:
		var wheel_spin := speed / average_drive_wheel_radius
		var requested_gear_rpm := gear_ratios[requested_gear - 1] * final_drive * wheel_spin * ANGULAR_VELOCITY_TO_RPM
		motor_rpm = lerpf(motor_rpm, requested_gear_rpm, 0.5)
	current_gear = requested_gear
	last_shift_delta_time = delta_time
	is_shifting = false
	is_up_shifting = false

func get_wheel_contact_count() -> int:
	var contact_count := 0
	for wheel in wheel_array:
		if wheel.is_colliding():
			contact_count += 1
	return contact_count

func get_is_a_wheel_slipping() -> bool:
	var is_slipping := false
	for wheel in drive_wheels:
		if not wheel.limit_spin:
			is_slipping = true
	return is_slipping

func get_drivetrain_spin() -> float:
	if drive_wheels.size() == 0:
		return 0.0
	
	var drive_spin := 0.0
	for wheel in drive_wheels:
		drive_spin += wheel.spin
	
	return drive_spin / drive_wheels.size()

func get_drive_wheels_reaction_torque() -> float:
	var reaction_torque := 0.0
	for wheel in drive_wheels:
		reaction_torque += wheel.force_vector.y * wheel.tire_radius
	return reaction_torque

func get_gear_ratio(gear : int) -> float:
	if gear > 0:
		return gear_ratios[gear - 1] * final_drive
	elif gear == -1:
		return -reverse_ratio * final_drive
	else:
		return 0.0

func get_torque_at_rpm(lookup_rpm : float) -> float:
	var rpm_factor = clamp(lookup_rpm / max_rpm, 0.0, 1.0)
	var torque_factor = torque_curve.sample_baked(rpm_factor)
	return torque_factor * max_torque

func get_max_steering_slip_angle() -> float:
	var steering_slip := 0.0
	for wheel in front_axle.wheels:
		if absf(steering_slip) < absf(wheel.slip_vector.x):
			steering_slip = wheel.slip_vector.x
	return steering_slip


## 前轮抓地利用率的最大值（轮胎合力 / 可用摩擦力 μ_eff·Fz）。
## 1.0 = 前轮正好压在摩擦圆上；峰值过后曲线回落，这个值也不会超过 1.0。
## [br][br]
## 注意：这个量**不能**当打滑阈值用 —— 轮胎到峰值后利用率停在 1.0，不会
## 继续涨；它描述的是轮胎状态而不是车身旋转趋势。转向防滑介入用的是
## get_grip_yaw_limit 的横摆角速度误差。
func get_max_front_grip_utilization() -> float:
	var worst := 0.0
	for wheel in front_axle.wheels:
		worst = maxf(worst, wheel.grip_utilization)
	return worst


## 当前车速下的最大转向角（rad）—— 速度敏感锁转角。
##
## 前轮转角超过轮胎的峰值侧偏角（约 7°）之后横向力进入峰后回落：满舵的
## 车反而比打三成方向转得少。实测 gt1：160 km/h 满舵 11.7 m/s²，30% 输入
## 21.0 m/s² —— 键盘只能给 0 或 1，所以玩家永远拿最差的那个数。
##
## lock(v) = min(静态锁转角, 7.7° × (80 km/h ÷ v)^1.31)
## 参考点取自特性曲线的峰值（80 km/h 的 7.7°、160 km/h 的 3.1°）；
## 低速时钳回静态锁转角（约 27 km/h 以下），停车掉头不受影响。
func get_steer_lock() -> float:
	if not speed_steer_lock:
		return max_steering_angle
	var kmh := maxf(speed * 3.6, 1.0)
	var lock := deg_to_rad(steer_lock_ref_deg) * pow(steer_lock_ref_kmh / kmh, steer_lock_exponent)
	## reNFS patch：滑移中放开锁角（只对反打方向）。
	## [br][br]
	## 漂移 / 甩尾时车身侧偏角 β 很大（十几到几十度），前轮侧偏角 = 前轮
	## 转角 − β：锁角还按「抓地驾驶」压到 3~8° 的话，满舵反打前轮侧偏角仍
	## 远超峰值（Wheel.TIRE_PEAK_LAT_SLIP ≈ 6.9°），横向力停在峰后平台上，
	## 再打方向力也不变 —— 手刹漂移时就是「打转向没反应，转不动」。
	## 反打要能把前轮侧偏角翻到峰值另一侧（产生恢复力），锁角要到 β + 峰值。
	## 从 β 超过基础锁角开始线性放开（β 涨到 基础锁角 + 峰值 时全开），
	## 避免一帧跳变。只对反打方向生效（输入与车身侧偏反向）—— 顺着漂移
	## 方向打时保持基础锁角，免得前轮越打越过峰、反而削弱入弯的横向力。
	## 正常驾驶 β 只有 1~2°，不会触发。
	if local_velocity.z < -0.5 and signf(steering_input) != signf(local_velocity.x):
		var planar := Vector2(local_velocity.x, local_velocity.z).length()
		if planar > 1.0:
			var slip := asin(clampf(absf(local_velocity.x) / planar, 0.0, 1.0))
			var peak := Wheel.TIRE_PEAK_LAT_SLIP
			if slip > lock:
				lock = slip + peak * clampf((slip - lock) / peak, 0.0, 1.0)
	return minf(max_steering_angle, lock)


## 抓地极限允许的最大横摆角速度（rad/s）。
## [br][br]
## 用**平均**摩擦系数而不是瞬时法向载荷：载荷转移会让瞬时载荷剧烈变化，
## 阈值跟着抖，介入就会反复开关。平均摩擦系数 × g = 最大横向加速度，
## 再除以车速就是最大横摆角速度（ω = a_lat / v）。
func get_grip_yaw_limit() -> float:
	var cof_sum := 0.0
	for wheel in wheel_array:
		cof_sum += wheel.current_cof
	var a_max := cof_sum / maxf(wheel_array.size(), 1) * 9.8
	return a_max / maxf(speed, 2.0)


## 后轴侧偏角 ÷ 前轴侧偏角。> 1 表示后轴比前轴滑得更凶 = 转向过度（真的要甩）。
## [br][br]
## 分母留了 0.02 rad 的下限：低速直行时两侧侧偏都接近 0，比值会被噪声放大。
func get_axle_slip_balance() -> float:
	var front_slip := 0.0
	for wheel in front_axle.wheels:
		front_slip = maxf(front_slip, absf(wheel.slip_vector.x))
	var rear_slip := 0.0
	for wheel in rear_axle.wheels:
		rear_slip = maxf(rear_slip, absf(wheel.slip_vector.x))
	return rear_slip / maxf(front_slip, 0.02)


## 方向盘要求的横摆角速度（rad/s）：自行车模型 ω = v·tan(δ)/L，
## 并按抓地极限截断 —— 超过极限的部分轮胎给不出来，拿它当参考会误判。
## 只用于诊断：介入判据不依赖它（见 process_steering 的说明）。
func get_reference_yaw_rate() -> float:
	var steer_angle := front_left_wheel.rotation.y
	var linear := speed * tan(steer_angle) / maxf(wheel_base, 0.1)
	return signf(linear) * minf(absf(linear), get_grip_yaw_limit())

func calculate_average_tire_friction(weight : float, surface : String) -> float:
	var friction := 0.0
	for wheel in wheel_array:
		friction += wheel.get_friction(weight / wheel_array.size(), surface)
	return friction

func calculate_brake_force() -> void:
	## 刹车扭矩上限 = 目标减速度 × 质量 × 轮半径。
	## 实际减速度由轮胎能提供的摩擦力（μ × 载荷）决定，取两者小的那个。
	## [br][br]
	## reNFS patch：原来这里用轮胎的摩擦系数推刹车扭矩，改 μ 就等于改刹车。
	max_brake_force = brake_decel * mass * average_drive_wheel_radius
	max_handbrake_force = max_brake_force

func calculate_center_of_gravity(front_distribution : float) -> Vector3:
	front_axle_position = front_left_wheel.position.lerp(front_right_wheel.position, 0.5)
	rear_axle_position = rear_left_wheel.position.lerp(rear_right_wheel.position, 0.5)
	return lerp(rear_axle_position, front_axle_position, front_distribution)

func calculate_spring_rate(weight : float, spring_length : float, resting_ratio : float) -> float:
	var corrected_resting_ratio := (spring_length * resting_ratio) / spring_length
	var target_compression := spring_length * corrected_resting_ratio * 1000.0
	return weight / target_compression

func calculate_damping(weight : float, spring_rate : float, damping_ratio : float) -> float:
	return damping_ratio * 2.0 * sqrt(spring_rate * weight) * 0.01

func calculate_axle_spring_force(compression : float, spring_length : float, spring_rate : float) -> float:
	return spring_length * compression * 1000.0 * spring_rate * 2.0
