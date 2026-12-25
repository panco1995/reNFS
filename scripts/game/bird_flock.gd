class_name BirdFlock
extends Node3D
## 海鸥环境生物群：**按地图配置**（`CarSpecs.TRACKS[<id>]["birds"]`）建，没配就没有。
##
## 海鸥只适合海岛 / 海岸图：atoll 的路侧 55..70 m 外就是海和沙地上空；内陆图不写
## 这一节就不会建节点（`session._build_birds` 先看配置，空就跳过）。
##
## 程序化低模（约 16 个三角形，0 贴图）：
##   - 机身：白灰（顶点色 0.95）
##   - 翅膀：两段各一个四边形，翼根浅灰 → 翼尖深灰（远处看就是白鸟 + 深色翼尖）
## 飞行（每帧脚本写实例变换）：
##   - 每只绕自己的群中心在水平面画圆：半径 13..34 m、角速度 ±0.13..0.24 rad/s
##     （相邻两群方向相反，一群顺一群逆，遇到也不撞）
##   - 朝向 = 切线方向；压翼 = 向圆心侧倾（转弯感）
##   - 高度：群基准高度 ±4 m + 慢速上下起伏
## 拍翅在 bird.gdshader 里按局部翼展坐标做（翼根不动、翼尖摆幅最大）。
##
## 群中心（配置见 CarSpecs.TRACKS 的 `birds`）：
##   groups   群数；每群中心取 route.json 中心线上一个采样点（`sample`，不写就
##            按 0.08..0.90 均匀撒），再横向偏移 `lateral[g]`（米，行进方向右为正）
##            并抬高 `altitude[g]` 米。
##
## 用法（session.gd）：
##   setup(map_id, env_cfg, birds_cfg)   # 配置空 / 找不到路线 / 采样点不够 → false

## 每群只数（固定）
const PER_GROUP := 9
const SAMPLE_START := 0.08
const SAMPLE_END := 0.90
const RADIUS_MIN := 13.0
const RADIUS_MAX := 34.0
const OMEGA_MIN := 0.13
const OMEGA_MAX := 0.24
const ALT_JITTER := 4.0
const BOB_HEIGHT := 1.4
const BANK_ANGLE := 0.30
const RNG_SEED := 20261225

var _mm: MultiMesh
var _mat: ShaderMaterial
var _birds: Array = []
var _t := 0.0


func setup(map_id: String, env_cfg: Dictionary, birds_cfg: Dictionary) -> bool:
	# --- 地图配置（CarSpecs.TRACKS[<id>]["birds"]）：缺项 / 长度不对 → 不建（门禁会先挡下）
	var groups := int(birds_cfg.get("groups", 0))
	var lateral: Array = birds_cfg.get("lateral", []) as Array
	var altitude: Array = birds_cfg.get("altitude", []) as Array
	if groups <= 0 or lateral.size() != groups or altitude.size() != groups:
		return false
	var sample: Array = birds_cfg.get("sample", []) as Array
	if not sample.is_empty() and sample.size() != groups:
		return false
	var cl: Array = (MapAsset.route(map_id) as Dictionary).get("centerline", []) as Array
	if cl.size() < 8:
		return false
	var sh := load("res://scripts/game/bird.gdshader") as Shader
	if sh == null:
		return false
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_mat.set_shader_parameter("tint", FxAssets.light_tint(env_cfg))

	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = false
	_mm.use_custom_data = true
	_mm.mesh = _build_mesh()
	_mm.instance_count = groups * PER_GROUP

	var rng := RandomNumberGenerator.new()
	rng.seed = RNG_SEED
	_birds.clear()
	var idx := 0
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	for g in groups:
		# 采样位置：配置给了 sample 就用它，否则 0.08..0.90 均匀撒（单群落 0.5）
		var f := 0.5
		if not sample.is_empty():
			f = clampf(float(sample[g]), 0.0, 1.0)
		elif groups > 1:
			f = lerpf(SAMPLE_START, SAMPLE_END, float(g) / float(groups - 1))
		var ci := clampi(int(round(f * float(cl.size() - 1))), 1, cl.size() - 2)
		var p := _pt(cl[ci])
		var tan := _pt(cl[ci + 1]) - _pt(cl[ci - 1])
		tan.y = 0.0
		if tan.length_squared() < 1e-4:
			tan = Vector3.FORWARD
		tan = tan.normalized()
		var side := Vector3(-tan.z, 0.0, tan.x)
		var center := p + side * float(lateral[g]) + Vector3(0.0, float(altitude[g]), 0.0)
		var dir_sign := 1.0 if g % 2 == 0 else -1.0
		for k in PER_GROUP:
			var radius := rng.randf_range(RADIUS_MIN, RADIUS_MAX)
			var omega := rng.randf_range(OMEGA_MIN, OMEGA_MAX) * dir_sign
			var phase := rng.randf() * TAU
			var alt := rng.randf_range(-ALT_JITTER, ALT_JITTER)
			_birds.append({
				"center": center,
				"radius": radius,
				"omega": omega,
				"phase": phase,
				"alt": alt,
				"bob": rng.randf() * TAU,
				"bank": -BANK_ANGLE * dir_sign,
				"wing_phase": rng.randf() * TAU,
			})
			var reach := radius + 3.0
			lo = Vector3(minf(lo.x, center.x - reach), minf(lo.y, center.y - ALT_JITTER - 6.0),
				minf(lo.z, center.z - reach))
			hi = Vector3(maxf(hi.x, center.x + reach), maxf(hi.y, center.y + ALT_JITTER + 6.0),
				maxf(hi.z, center.z + reach))
			idx += 1
	if _birds.is_empty():
		return false

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "BirdFlock"
	mmi.multimesh = _mm
	mmi.material_override = _mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(lo, hi - lo)
	add_child(mmi)

	for i in _birds.size():
		var b: Dictionary = _birds[i]
		_mm.set_instance_custom_data(i, Color(float(b["wing_phase"]), 0.0, 0.0, 0.0))
	_place_birds()
	return true


func _process(delta: float) -> void:
	if _mm == null or _birds.is_empty():
		return
	_t += delta
	if _mat != null:
		_mat.set_shader_parameter("now", _t)
	_place_birds()


func _place_birds() -> void:
	for i in _birds.size():
		var b: Dictionary = _birds[i]
		var ang := float(b["phase"]) + float(b["omega"]) * _t
		var rad := float(b["radius"])
		var c: Vector3 = b["center"] as Vector3
		var height := float(b["alt"]) + sin(_t * 0.55 + float(b["bob"])) * BOB_HEIGHT
		var pos := c + Vector3(cos(ang) * rad, height, sin(ang) * rad)
		var dir_sign := 1.0 if float(b["omega"]) > 0.0 else -1.0
		var tangent := Vector3(-sin(ang), 0.0, cos(ang)) * dir_sign
		var basis := Basis(Vector3.UP, atan2(-tangent.x, -tangent.z))
		# 向圆心侧倾（转弯的感觉）；绕机身前进轴滚转
		basis = basis.rotated(basis.z, float(b["bank"]))
		_mm.set_instance_transform(i, Transform3D(basis, pos))


static func _pt(raw: Variant) -> Vector3:
	var a: Array = raw
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


## 程序化海鸥网格：机身 8 个三角面 + 每翼两段四边形（各 2 个三角面）＝ 16 面。
## 局部坐标：车头同向（-Z 是前），翼展 ±0.56（shader 用 |x|/0.56 算拍翅权重）。
func _build_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var white := Color(0.95, 0.95, 0.94)
	var grey := Color(0.80, 0.82, 0.86)
	var dark := Color(0.32, 0.34, 0.39)

	var nose := Vector3(0.0, 0.02, -0.40)
	var tail := Vector3(0.0, 0.05, 0.34)
	var side_l := Vector3(0.10, 0.0, 0.0)
	var side_r := Vector3(-0.10, 0.0, 0.0)
	var top := Vector3(0.0, 0.085, -0.02)
	var bot := Vector3(0.0, -0.055, 0.0)

	# 机身（前锥 4 面 + 后锥 4 面）
	_tri(st, nose, side_l, top, white)
	_tri(st, nose, top, side_r, white)
	_tri(st, nose, side_r, bot, white)
	_tri(st, nose, bot, side_l, white)
	_tri(st, tail, top, side_l, white)
	_tri(st, tail, side_r, top, white)
	_tri(st, tail, bot, side_r, white)
	_tri(st, tail, side_l, bot, white)

	# 双翼：翼根 → 翼中 → 翼尖，各一段四边形
	for s in [1.0, -1.0]:
		var rl := Vector3(s * 0.08, 0.01, -0.20)
		var rt := Vector3(s * 0.08, 0.01, 0.18)
		var ml := Vector3(s * 0.32, 0.03, -0.16)
		var mt := Vector3(s * 0.32, 0.02, 0.10)
		var tl := Vector3(s * 0.56, 0.02, -0.05)
		var tt := Vector3(s * 0.56, 0.02, 0.02)
		# 内段：翼根浅灰 → 翼中浅灰
		_tri(st, rl, ml, mt, grey)
		_tri(st, rl, mt, rt, grey)
		# 外段：翼中浅灰 → 翼尖深灰
		_tri(st, ml, tl, tt, grey)
		_tri(st, ml, tt, mt, grey)
		# 翼尖深色带（把外段前缘那条小三角改成深色，远看是黑翼尖）
		_tri(st, tl, Vector3(s * 0.50, 0.02, -0.075), tt, dark)
	return st.commit()


func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	st.set_color(col)
	st.add_vertex(a)
	st.set_color(col)
	st.add_vertex(b)
	st.set_color(col)
	st.add_vertex(c)
