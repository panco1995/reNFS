class_name FxAssets
extends RefCounted
## 车辆粒子特效共用的小工具：环境色调、生命周期透明度 / 缩放曲线、材质工厂。
##
## 所有车辆特效（胎烟 / 扬尘 / 水雾 / 尾气 / 回火 / 火花）都不带贴图：
##   - 烟雾类：puff.gdshader（软广告牌 + 程序化噪声蚀边）
##   - 发光类：spark.gdshader（叠加混合，暖色亮核 → 暗边）
## 粒子与迹线不参与物理，全部由 session 每帧喂车辆状态（详见 wheel_fx / exhaust_fx /
## impact_fx / skid_marks）。

const PUFF_SHADER := "res://scripts/game/puff.gdshader"
const SPARK_SHADER := "res://scripts/game/spark.gdshader"
const SKID_SHADER := "res://scripts/game/skid.gdshader"

static var _shaders: Dictionary = {}


## 按路径取 shader（缓存一份，多个发射器共用）。
static func shader(path: String) -> Shader:
	if not _shaders.has(path):
		_shaders[path] = load(path) as Shader
	return _shaders[path] as Shader


## 当前天气下粒子受光后的底色：正午晴天 ≈ (0.8, 0.82, 0.82)，阴天偏冷压暗，
## 夜晚跟着月光（游戏里夜晚环境光照得亮，烟不会黑成一片）走。
static func light_tint(env_cfg: Dictionary) -> Color:
	var sun := env_cfg.get("sun_color", Color(1.0, 0.97, 0.9)) as Color
	var sun_e := clampf(float(env_cfg.get("sun_energy", 1.2)), 0.0, 1.8)
	var amb := clampf(float(env_cfg.get("ambient", 0.45)), 0.0, 1.6)
	var sky := Color(0.60, 0.66, 0.74)
	var c := Color(
		sky.r * (0.30 + amb * 0.45) + sun.r * sun_e * 0.42,
		sky.g * (0.30 + amb * 0.45) + sun.g * sun_e * 0.42,
		sky.b * (0.30 + amb * 0.45) + sun.b * sun_e * 0.42)
	return Color(clampf(c.r, 0.17, 1.0), clampf(c.g, 0.17, 1.0), clampf(c.b, 0.17, 1.0))


## 软广告牌材质（胎烟 / 扬尘 / 水雾）：底色 `color` 再乘环境光 `light`。
static func puff_material(color: Color, light: Color, opacity: float,
		core: float = 0.28, wisp: float = 1.0) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = shader(PUFF_SHADER)
	sm.set_shader_parameter("tint", Color(color.r * light.r, color.g * light.g, color.b * light.b))
	sm.set_shader_parameter("opacity", opacity)
	sm.set_shader_parameter("core", core)
	sm.set_shader_parameter("wisp", wisp)
	return sm


## 叠加发光粒子材质（排气管回火 / 撞墙火花，不吃环境光）。
static func spark_material(opacity: float = 1.0, wisp: float = 0.8) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = shader(SPARK_SHADER)
	sm.set_shader_parameter("opacity", opacity)
	sm.set_shader_parameter("wisp", wisp)
	return sm


## 粒子绘制用四边形（1×1、挂材质）。每个发射器一份材质，各建一份 mesh。
static func quad_mesh(mat: Material) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	q.material = mat
	return q


## ParticleProcessMaterial 的 color_ramp（白 rgb + alpha 0 → peak → 淡出）。
## `fade_in` / `hold_end` 是寿命进度 0..1；`tint` 可给发射器不同的颜色。
static func alpha_ramp(tint: Color = Color(1, 1, 1), fade_in: float = 0.10,
		hold_end: float = 0.40, peak_alpha: float = 1.0) -> GradientTexture1D:
	var g := Gradient.new()
	g.set_color(0, Color(tint.r, tint.g, tint.b, 0.0))
	g.set_color(1, Color(tint.r, tint.g, tint.b, 0.0))
	g.add_point(clampf(fade_in, 0.01, 0.9), Color(tint.r, tint.g, tint.b, peak_alpha))
	g.add_point(clampf(hold_end, fade_in + 0.01, 0.95), Color(tint.r, tint.g, tint.b, peak_alpha * 0.85))
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


## ParticleProcessMaterial 的 scale_curve：寿命 0 时 a，寿命 1 时 b（中间线性）。
static func scale_curve(a: float = 0.5, b: float = 1.8) -> CurveTexture:
	var c := Curve.new()
	c.add_point(Vector2(0.0, a))
	c.add_point(Vector2(1.0, b))
	var t := CurveTexture.new()
	t.curve = c
	return t


## 建一个 GPUParticles3D 发射器（已挂 process material、关闭投影，默认不发射）。
static func new_emitter(nm: String, amount: int, lifetime: float, mat: ShaderMaterial,
		one_shot: bool = false) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = nm
	p.amount = amount
	p.lifetime = lifetime
	p.one_shot = one_shot
	p.explosiveness = 0.95 if one_shot else 0.0
	p.randomness = 0.5 if one_shot else 0.35
	p.local_coords = false
	p.emitting = false
	p.amount_ratio = 0.0
	p.interpolate = false
	p.draw_pass_1 = quad_mesh(mat)
	p.visibility_aabb = AABB(Vector3(-32.0, -14.0, -32.0), Vector3(64.0, 28.0, 64.0))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.process_material = ParticleProcessMaterial.new()
	return p
