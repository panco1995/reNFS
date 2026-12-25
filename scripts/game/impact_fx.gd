class_name ImpactFx
extends Node3D
## 撞墙 / 蹭护栏的瞬时火花 + 尘土 + 一次橙色闪光（0 物理改动）。
##
## 由 session 的 `_on_body_entered`（已有 contact_monitor）按接触冲量触发：
## 接触点把两个 one_shot 粒子与一盏 OmniLight 摆到墙面上（局部 +Y 对齐接触法线），
## 火花沿法线喷出、尘土慢慢散开、灯光在 0.13 s 内衰减灭掉（夜里撞护栏看得见一闪）。
## 软表面（草地 / 沙地组，比如冲出路面撞地形）火花减半、尘土加浓。

const SPARK_AMOUNT := 26
const DUST_AMOUNT := 14
const FLASH_TIME := 0.13

var _sparks: GPUParticles3D
var _dust: GPUParticles3D
var _light: OmniLight3D
var _flash := 0.0
var _flash_peak := 0.0


func setup(env_cfg: Dictionary) -> void:
	var light := FxAssets.light_tint(env_cfg)
	_sparks = _make_sparks()
	add_child(_sparks)
	_dust = _make_dust(light)
	add_child(_dust)
	_light = OmniLight3D.new()
	_light.name = "ImpactFlash"
	_light.light_color = Color(1.0, 0.62, 0.28)
	_light.omni_range = 5.5
	_light.light_energy = 0.0
	_light.visible = false
	add_child(_light)


func _make_sparks() -> GPUParticles3D:
	var p := FxAssets.new_emitter("ImpactSparks", SPARK_AMOUNT, 0.42,
		FxAssets.spark_material(1.0, 0.9), true)
	var pm := p.process_material as ParticleProcessMaterial
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.10
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 58.0
	pm.initial_velocity_min = 3.0
	pm.initial_velocity_max = 8.5
	pm.gravity = Vector3(0.0, -6.0, 0.0)
	pm.damping_min = 0.2
	pm.damping_max = 0.8
	pm.scale_min = 0.07
	pm.scale_max = 0.16
	pm.scale_curve = FxAssets.scale_curve(1.0, 0.4)
	pm.angular_velocity_min = -90.0
	pm.angular_velocity_max = 90.0
	pm.color_ramp = FxAssets.alpha_ramp(Color.WHITE, 0.02, 0.20, 1.0)
	return p


func _make_dust(light: Color) -> GPUParticles3D:
	var mat := FxAssets.puff_material(Color(0.66, 0.60, 0.52), light, 0.38, 0.04, 1.35)
	var p := FxAssets.new_emitter("ImpactDust", DUST_AMOUNT, 0.98, mat, true)
	var pm := p.process_material as ParticleProcessMaterial
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.12
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 70.0
	pm.initial_velocity_min = 0.4
	pm.initial_velocity_max = 1.6
	pm.gravity = Vector3(0.0, 0.15, 0.0)
	pm.damping_min = 1.2
	pm.damping_max = 2.4
	pm.scale_min = 0.55
	pm.scale_max = 1.00
	pm.scale_curve = FxAssets.scale_curve(0.55, 2.6)
	pm.color_ramp = FxAssets.alpha_ramp(Color.WHITE, 0.06, 0.30, 1.0)
	return p


## 撞到东西了：`pos` 接触点、`normal` 接触法线、`strength` 0..1（冲量换算，同镜头抖动）、
## `soft_surface` 是否草地 / 沙地组（火花少一点、尘土多一点）。
func burst(pos: Vector3, normal: Vector3, strength: float, soft_surface: bool = false) -> void:
	var s := clampf(strength, 0.0, 1.0)
	if s <= 0.0:
		return
	var n := normal
	if n.length_squared() < 0.01:
		n = Vector3.UP
	n = n.normalized()
	var basis := Basis.IDENTITY
	if absf(n.dot(Vector3.UP)) < 0.999:
		basis = Basis(Quaternion(Vector3.UP, n))
	var spark_scale := 0.5 if soft_surface else 1.0
	var dust_scale := 1.0 if soft_surface else 0.65
	if _sparks != null:
		_sparks.global_transform = Transform3D(basis, pos + n * 0.12)
		_sparks.amount_ratio = clampf(0.25 + s * spark_scale * 0.75, 0.15, 1.0)
		_sparks.restart()
	if _dust != null:
		_dust.global_transform = Transform3D(basis, pos + n * 0.10)
		_dust.amount_ratio = clampf(0.20 + s * dust_scale * 0.80, 0.15, 1.0)
		_dust.restart()
	if _light != null:
		_flash_peak = 0.5 + s * 2.4
		_flash = _flash_peak
		_light.global_position = pos + n * 0.35
		_light.visible = true
		_light.light_energy = _flash


func _process(delta: float) -> void:
	if _flash <= 0.0:
		if _light != null and _light.visible:
			_light.visible = false
		return
	_flash = maxf(0.0, _flash - delta * (_flash_peak / FLASH_TIME))
	if _light != null:
		_light.light_energy = _flash
		if _flash <= 0.0:
			_light.visible = false
