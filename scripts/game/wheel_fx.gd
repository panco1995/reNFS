class_name WheelFx
extends Node3D
## 轮胎粒子：打滑胎烟、离地扬尘、雨天水雾（0 物理改动、0 贴图）。
##
## 每个轮子 3 套 GPUParticles3D（都挂在本节点下、每帧移到轮胎接触点上方一点）：
##   - smoke 胎烟：路面（`surface_type == "Road"`）上横向 / 纵向打滑，量来自
##     `Wheel.slip_vector`（跟 SkidMarks 的 `slip_strength()` 同一组阈值）
##   - dust  扬尘：离地（草地 / 沙地 / 路肩，GEVP 把非路面都归到 "Grass" 组）
##     车速 > 3 m/s 就起尘，车速越高 / 滑得越狠越浓
##   - spray 水雾：本局下雨（`rain` = session.rain > 0）时在路面上高速行驶，轮后甩起的水雾
## 平时 `emitting = false`（不模拟、不画），只有对应条件成立才打开并写 `amount_ratio`。
##
## 用法（session.gd）：
##   setup(vehicle, widths, env_cfg, rain)
##   update_wheel_fx(vehicle, delta)   # 每物理帧
##   reset_state()                     # place_car 重置后停掉残留发射

const SMOKE_AMOUNT := 60
const DUST_AMOUNT := 56
const SPRAY_AMOUNT := 56

var _rain := 0.0
var _emitters: Array = []


func setup(vehicle: Vehicle, widths: Array, env_cfg: Dictionary, rain: float) -> void:
	_rain = clampf(rain, 0.0, 1.0)
	var light := FxAssets.light_tint(env_cfg)
	_emitters.clear()
	if vehicle == null:
		return
	for i in mini(vehicle.wheel_array.size(), 4):
		var w := vehicle.wheel_array[i] as Wheel
		var width := float(widths[i]) if i < widths.size() else 0.22
		var smoke := _make_smoke(i, light)
		var dust := _make_dust(i, light)
		var spray := _make_spray(i, light)
		_emitters.append({"wheel": w, "width": width, "smoke": smoke, "dust": dust, "spray": spray})


func _make_smoke(i: int, light: Color) -> GPUParticles3D:
	var mat := FxAssets.puff_material(Color(0.88, 0.89, 0.91), light, 0.55, 0.03, 1.45)
	var p := FxAssets.new_emitter("WheelSmoke%d" % i, SMOKE_AMOUNT, 1.9, mat)
	var pm := p.process_material as ParticleProcessMaterial
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.22
	pm.direction = Vector3(0.0, 0.85, 0.0)
	pm.spread = 62.0
	pm.initial_velocity_min = 0.7
	pm.initial_velocity_max = 2.4
	pm.gravity = Vector3(0.0, 0.55, 0.0)
	pm.damping_min = 0.5
	pm.damping_max = 1.1
	pm.scale_min = 1.60
	pm.scale_max = 2.60
	pm.scale_curve = FxAssets.scale_curve(0.55, 2.2)
	pm.angular_velocity_min = -45.0
	pm.angular_velocity_max = 45.0
	pm.color_ramp = FxAssets.alpha_ramp(Color.WHITE, 0.05, 0.45, 1.0)
	pm.inherit_velocity_ratio = 0.35
	add_child(p)
	return p


func _make_dust(i: int, light: Color) -> GPUParticles3D:
	var mat := FxAssets.puff_material(Color(0.90, 0.84, 0.72), light, 0.58, 0.03, 1.45)
	var p := FxAssets.new_emitter("WheelDust%d" % i, DUST_AMOUNT, 2.0, mat)
	var pm := p.process_material as ParticleProcessMaterial
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.24
	pm.direction = Vector3(0.0, 0.9, 0.25)
	pm.spread = 70.0
	pm.initial_velocity_min = 0.9
	pm.initial_velocity_max = 2.6
	pm.gravity = Vector3(0.0, 0.12, 0.0)
	pm.damping_min = 0.7
	pm.damping_max = 1.7
	pm.scale_min = 1.40
	pm.scale_max = 2.20
	pm.scale_curve = FxAssets.scale_curve(0.55, 2.4)
	pm.angular_velocity_min = -50.0
	pm.angular_velocity_max = 50.0
	pm.color_ramp = FxAssets.alpha_ramp(Color.WHITE, 0.05, 0.32, 1.0)
	pm.inherit_velocity_ratio = 0.45
	add_child(p)
	return p


func _make_spray(i: int, light: Color) -> GPUParticles3D:
	var mat := FxAssets.puff_material(Color(0.84, 0.90, 0.97), light, 0.42, 0.03, 1.4)
	var p := FxAssets.new_emitter("WheelSpray%d" % i, SPRAY_AMOUNT, 0.7, mat)
	var pm := p.process_material as ParticleProcessMaterial
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.16
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 36.0
	pm.initial_velocity_min = 1.6
	pm.initial_velocity_max = 3.9
	pm.gravity = Vector3(0.0, -7.0, 0.0)
	pm.damping_min = 0.15
	pm.damping_max = 0.5
	pm.scale_min = 0.60
	pm.scale_max = 1.00
	pm.scale_curve = FxAssets.scale_curve(0.55, 2.0)
	pm.angular_velocity_min = -20.0
	pm.angular_velocity_max = 20.0
	pm.color_ramp = FxAssets.alpha_ramp(Color.WHITE, 0.04, 0.28, 1.0)
	pm.inherit_velocity_ratio = 0.30
	add_child(p)
	return p


func update_wheel_fx(vehicle: Vehicle, _delta: float) -> void:
	if vehicle == null or _emitters.is_empty():
		return
	var speed := absf(vehicle.speed)
	for i in _emitters.size():
		var e: Dictionary = _emitters[i]
		var wheel := e["wheel"] as Wheel
		var smoke := e["smoke"] as GPUParticles3D
		var dust := e["dust"] as GPUParticles3D
		var spray := e["spray"] as GPUParticles3D
		var ok := wheel != null and is_instance_valid(wheel) and wheel.is_colliding() \
				and wheel.last_collider != null
		var surface := ""
		var strength := 0.0
		var pos := Vector3.ZERO
		if ok:
			surface = String(wheel.surface_type)
			var n := wheel.last_collision_normal
			if n.length_squared() < 0.01:
				n = Vector3.UP
			n = n.normalized()
			pos = wheel.last_collision_point + n * 0.07
			if absf(vehicle.speed) > 1.2:
				strength = SkidMarks.slip_strength(wheel)
		# --- 胎烟：干路面打滑
		var smoke_ratio := 0.0
		if ok and surface == "Road" and speed > 1.5:
			smoke_ratio = strength * lerpf(1.0, 0.55, clampf(_rain / 0.85, 0.0, 1.0))
		_set_emitter(smoke, smoke_ratio, pos)
		# --- 扬尘：离地（草地 / 沙地 / 路肩）
		var dust_ratio := 0.0
		if ok and surface != "Road" and speed > 3.0:
			dust_ratio = clampf((speed - 3.0) / 20.0, 0.06, 1.0)
			dust_ratio = maxf(dust_ratio, strength * 0.85)
		_set_emitter(dust, dust_ratio, pos)
		# --- 水雾：雨天湿路面高速
		var spray_ratio := 0.0
		if ok and _rain > 0.05 and surface == "Road" and speed > 6.5:
			spray_ratio = clampf((speed - 6.5) / 28.0, 0.0, 1.0) \
					* clampf(0.45 + _rain * 0.55, 0.0, 1.0)
		_set_emitter(spray, spray_ratio, pos)


func _set_emitter(p: GPUParticles3D, ratio: float, pos: Vector3) -> void:
	if p == null:
		return
	if ratio <= 0.02:
		if p.emitting:
			p.emitting = false
		p.amount_ratio = 0.0
		return
	p.global_position = pos
	p.amount_ratio = clampf(ratio, 0.02, 1.0)
	if not p.emitting:
		p.emitting = true


## 重置车的位置后调用：停掉残留发射（已经飘着的粒子自己活到寿命结束）。
func reset_state() -> void:
	for e in _emitters:
		for k in ["smoke", "dust", "spray"]:
			var p := (e as Dictionary).get(k) as GPUParticles3D
			if p != null:
				p.emitting = false
				p.amount_ratio = 0.0
