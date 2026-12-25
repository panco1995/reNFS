class_name ExhaustFx
extends Node3D
## 尾气 + 回火（排气管冒烟 / 高转收油放炮）：0 几何、0 物理改动。
##
## 排气尾管位置来自车模：CarModel 在合并车身之前按节点名 `Exhaust*Tip*` 量好每个
## 尾管的几何中心并换算到车辆局部坐标（车头 -Z、+Z 是车尾；Model Y 电车没有排气
## → 空数组 → 整套不建）。
##
## 每根尾管两个 GPUParticles3D（挂在 vehicle 下，跟着车身走；`local_coords = false`
## 所以烟留在车后）：
##   - 尾气烟（持续）：怠速小缕 → 油门 / 高转加浓，换挡时 `puff()` 喷一团
##   - 回火（one_shot）：高转（> 62% 转速区间）收油 + 车在动时 `restart()`，0.45 s 冷却
##
## 用法（session.gd）：
##   setup(vehicle, exhaust_tips, env_cfg)
##   update_exhaust(vehicle, delta)   # 每物理帧
##   puff()                           # 换挡时（_check_gear_shift）
##   reset_state()                    # place_car 重置后

const TIP_AMOUNT := 22
const FLAME_AMOUNT := 6
const IDLE_RATIO := 0.26
const PUFF_TIME := 0.22
## 回火条件：转速越过怠速→红线的 62%、车速 > 5 m/s、油门正在从 > 0.55 往下掉
## （`throttle_amount` 是渐变的，所以看「上一帧 → 这一帧明显下降」的边沿，而不是等它掉到 0）
const BACKFIRE_RPM := 0.62
const BACKFIRE_SPEED := 5.0

var _tips: Array = []
var _ratio := IDLE_RATIO
var _puff_t := 0.0
var _flame_cd := 0.0
var _prev_throttle := 0.0
var _has_exhaust := false


func setup(vehicle: Vehicle, tips: Array, env_cfg: Dictionary) -> void:
	_tips.clear()
	_has_exhaust = false
	if vehicle == null or tips.is_empty():
		return
	var light := FxAssets.light_tint(env_cfg)
	for i in tips.size():
		var tip: Vector3 = tips[i]
		var smoke := _make_smoke(i, light)
		smoke.position = tip + Vector3(0.0, 0.01, 0.04)
		vehicle.add_child(smoke)
		var flame := _make_flame(i)
		flame.position = tip + Vector3(0.0, 0.0, 0.10)
		vehicle.add_child(flame)
		_tips.append({"smoke": smoke, "flame": flame})
	_has_exhaust = not _tips.is_empty()


func _make_smoke(i: int, light: Color) -> GPUParticles3D:
	var mat := FxAssets.puff_material(Color(0.83, 0.85, 0.87), light, 0.36, 0.04, 1.25)
	var p := FxAssets.new_emitter("ExhaustSmoke%d" % i, TIP_AMOUNT, 0.95, mat)
	var pm := p.process_material as ParticleProcessMaterial
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.03
	pm.direction = Vector3(0.0, 0.14, 1.0).normalized()
	pm.spread = 14.0
	pm.initial_velocity_min = 0.7
	pm.initial_velocity_max = 1.75
	pm.gravity = Vector3(0.0, 0.28, 0.0)
	pm.damping_min = 0.8
	pm.damping_max = 1.7
	pm.scale_min = 0.16
	pm.scale_max = 0.30
	pm.scale_curve = FxAssets.scale_curve(0.55, 2.6)
	pm.angular_velocity_min = -25.0
	pm.angular_velocity_max = 25.0
	pm.color_ramp = FxAssets.alpha_ramp(Color.WHITE, 0.08, 0.35, 0.9)
	return p


func _make_flame(i: int) -> GPUParticles3D:
	var p := FxAssets.new_emitter("ExhaustFlame%d" % i, FLAME_AMOUNT, 0.22,
		FxAssets.spark_material(0.95, 0.9), true)
	# 回火是"按需 restart()"的一次性发射器：amount_ratio 常驻 1（关掉靠 emitting=false）
	p.amount_ratio = 1.0
	var pm := p.process_material as ParticleProcessMaterial
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.03
	pm.direction = Vector3(0.0, 0.06, 1.0).normalized()
	pm.spread = 14.0
	pm.initial_velocity_min = 1.4
	pm.initial_velocity_max = 3.0
	pm.gravity = Vector3(0.0, 0.6, 0.0)
	pm.damping_min = 2.2
	pm.damping_max = 3.2
	pm.scale_min = 0.20
	pm.scale_max = 0.40
	pm.scale_curve = FxAssets.scale_curve(1.0, 0.35)
	pm.angular_velocity_min = -30.0
	pm.angular_velocity_max = 30.0
	pm.color_ramp = FxAssets.alpha_ramp(Color.WHITE, 0.04, 0.3, 1.0)
	return p


## 换挡瞬间喷一团烟（session._check_gear_shift 调）。
func puff() -> void:
	if _has_exhaust:
		_puff_t = PUFF_TIME


func update_exhaust(vehicle: Vehicle, delta: float) -> void:
	if vehicle == null or not _has_exhaust:
		return
	if _puff_t > 0.0:
		_puff_t = maxf(0.0, _puff_t - delta)
	if _flame_cd > 0.0:
		_flame_cd = maxf(0.0, _flame_cd - delta)
	var max_rpm := maxf(float(vehicle.max_rpm), 1.0)
	var idle := float(vehicle.idle_rpm)
	var rpm := clampf((float(vehicle.motor_rpm) - idle) / maxf(max_rpm - idle, 1.0), 0.0, 1.0)
	var thr := clampf(float(vehicle.throttle_amount), 0.0, 1.0)
	var speed := absf(float(vehicle.speed))
	# 怠速小缕 → 油门 / 高转加浓；换挡瞬间喷到最浓
	var want := clampf(IDLE_RATIO + thr * 0.45 + rpm * 0.25, IDLE_RATIO, 1.0)
	if _puff_t > 0.0:
		want = 1.0
	_ratio = lerpf(_ratio, want, clampf(delta * 7.0, 0.0, 1.0))
	for d in _tips:
		var smoke := (d as Dictionary)["smoke"] as GPUParticles3D
		if smoke != null:
			if not smoke.emitting:
				smoke.emitting = true
			smoke.amount_ratio = clampf(_ratio, 0.05, 1.0)
	# 回火：高转收油（油门从 > 0.55 明显回落）且车在动
	if _prev_throttle > 0.55 and thr < _prev_throttle - 0.02 and rpm > BACKFIRE_RPM \
			and speed > BACKFIRE_SPEED and _flame_cd <= 0.0:
		_flame_cd = 0.45
		for d in _tips:
			var flame := (d as Dictionary)["flame"] as GPUParticles3D
			if flame != null:
				flame.restart()
	_prev_throttle = thr


func reset_state() -> void:
	_puff_t = 0.0
	_flame_cd = 0.0
	_prev_throttle = 0.0
	_ratio = IDLE_RATIO
