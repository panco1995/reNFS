class_name SkidMarks
extends Node3D
## 胎痕：打滑 / 抱死在路面上留下的深色痕迹（0 几何文件、0 物理改动）。
##
## 数据全部来自 GEVP 已经算好的东西（见 addons/gevp/scripts/wheel.gd）：
##   - `slip_vector`：x = 横向滑角（弧度），y = 纵向滑移率
##   - `surface_type == "Road"` + `last_collision_point / last_collision_normal`
## 每个轮子各自「起笔」：打滑量超过阈值时记住上一个接触点，车往前走够 `MIN_STEP`
## 就把两点连成一条薄四边形写进 MultiMesh 环形缓冲（2048 段，1 次 draw call）；
## 打滑停止 / 离地 / 上草就断笔（不画跨空连线）。最早的段被覆盖，没覆盖的按 `MARK_LIFE`
## 秒在 skid.gdshader 里淡出。
##
## 用法（session.gd）：
##   setup(widths)                 # widths 按 vehicle.wheel_array 顺序（FL/FR/RL/RR，米）
##   update_marks(vehicle, delta)  # 每物理帧
##   break_chains()                # place_car 重置后断开上一段

const MAX_QUADS := 2048
## 痕迹寿命（秒）：没被环形缓冲覆盖的段在 shader 里淡出
const MARK_LIFE := 40.0
## 每段最短长度（m）：太密浪费缓冲
const MIN_STEP := 0.30
## 超过这个距离视为瞬移（重置 / 弹飞），断开重新起笔
const MAX_STEP := 2.6
## 离路面高度（m）：避开 z-fighting
const LIFT := 0.022
## 打滑阈值：跟 session 的胎响阈值同量级（横向滑角 / 纵向滑移率）
const SLIP_LAT_MIN := 0.15
const SLIP_LAT_FULL := 0.45
const SLIP_LON_MIN := 0.22
const SLIP_LON_FULL := 0.72
const MARK_STRENGTH_MIN := 0.06

var _mm: MultiMesh
var _mmi: MultiMeshInstance3D
var _mat: ShaderMaterial
var _widths: Array = [0.2, 0.2, 0.24, 0.24]
var _chains: Array = []
var _head := 0
var _now := 0.0
## 累计写进缓冲的段数（调试 / 截图脚本看有没有真的落痕）
var emitted := 0


func setup(widths: Array) -> void:
	_widths = widths.duplicate()
	_chains = []
	for i in 4:
		_chains.append({"valid": false, "center": Vector3.ZERO, "normal": Vector3.UP,
			"half": 0.1, "strength": 0.0})
	_mat = ShaderMaterial.new()
	_mat.resource_name = "SkidMarks"
	_mat.shader = FxAssets.shader(FxAssets.SKID_SHADER)
	_mat.set_shader_parameter("now", 0.0)
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_custom_data = true
	_mm.mesh = quad
	_mm.instance_count = MAX_QUADS
	var zero := Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO)
	for i in MAX_QUADS:
		_mm.set_instance_transform(i, zero)
		_mm.set_instance_custom_data(i, Color(0, 0, 0, 0))
	_mmi = MultiMeshInstance3D.new()
	_mmi.name = "SkidQuads"
	_mmi.multimesh = _mm
	_mmi.material_override = _mat
	_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 环形缓冲里的实例铺满整张地图：AABB 写死一个够大的，免得视锥剔除把痕迹剪掉
	_mmi.custom_aabb = AABB(Vector3(-1500.0, -100.0, -1500.0), Vector3(3000.0, 300.0, 3000.0))
	add_child(_mmi)


## 重置 / 换位置后调用：所有轮子断开上一段，不画跨越瞬移的连线。
func break_chains() -> void:
	for c in _chains:
		(c as Dictionary)["valid"] = false


## 清空全部痕迹（换局不需要，节点跟着 session 一起释放；这里给调试 / 截图用）。
func clear() -> void:
	break_chains()
	var zero := Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO)
	for i in MAX_QUADS:
		_mm.set_instance_transform(i, zero)
		_mm.set_instance_custom_data(i, Color(0, 0, 0, 0))
	_head = 0
	emitted = 0


## 每物理帧：按 4 个轮子的打滑量把痕迹段写进环形缓冲。
func update_marks(vehicle: Vehicle, delta: float) -> void:
	if vehicle == null or _mm == null:
		return
	_now += delta
	for i in _chains.size():
		if i >= vehicle.wheel_array.size():
			break
		var wheel := vehicle.wheel_array[i] as Wheel
		var chain: Dictionary = _chains[i]
		var ok := wheel != null and wheel.is_colliding() and wheel.last_collider != null \
				and String(wheel.surface_type) == "Road"
		var strength := 0.0
		if ok and absf(vehicle.speed) > 1.2:
			strength = slip_strength(wheel)
		if not ok or strength < MARK_STRENGTH_MIN:
			chain["valid"] = false
			continue
		var n: Vector3 = wheel.last_collision_normal
		if n.length_squared() < 0.01:
			n = Vector3.UP
		n = n.normalized()
		var p: Vector3 = wheel.last_collision_point + n * LIFT
		var half: float = float(_widths[i]) * 0.5 * 0.80
		if not bool(chain.get("valid", false)):
			chain["valid"] = true
			chain["center"] = p
			chain["normal"] = n
			chain["half"] = half
			chain["strength"] = strength
			continue
		var prev_c: Vector3 = chain["center"]
		var prev_half: float = chain["half"]
		var d := p - prev_c
		var dist := d.length()
		if dist < MIN_STEP:
			# 还没走够一段：把当前强度留着（本段落笔时取两次的较大值）
			chain["strength"] = maxf(float(chain["strength"]), strength)
			continue
		if dist > MAX_STEP:
			chain["valid"] = false
			continue
		var dir := d / dist
		var lat := dir.cross(n)
		if lat.length_squared() < 0.0001:
			chain["valid"] = false
			continue
		lat = lat.normalized()
		var wide := lat * (prev_half + half)
		var seg_strength := clampf(maxf(float(chain["strength"]), strength), 0.0, 1.0)
		var seg_seed := fposmod(float(_head) * 0.6180339, 1.0)
		_mm.set_instance_transform(_head,
			Transform3D(Basis(wide, dir * dist, n), (prev_c + p) * 0.5))
		_mm.set_instance_custom_data(_head, Color(seg_strength, _now, MARK_LIFE, seg_seed))
		_head = (_head + 1) % MAX_QUADS
		emitted += 1
		chain["center"] = p
		chain["normal"] = n
		chain["half"] = half
		chain["strength"] = strength
	_mat.set_shader_parameter("now", _now)


## 一个轮子当前该留多深的痕（0..1）：横向滑角 / 纵向滑移率取较大者。
## 跟 session 的胎响音频用同一组状态量，阈值略低一点（印子比声音耐看）。
static func slip_strength(wheel: Wheel) -> float:
	var lat := absf(wheel.slip_vector.x)
	var lon := absf(wheel.slip_vector.y)
	var s_lat := clampf((lat - SLIP_LAT_MIN) / (SLIP_LAT_FULL - SLIP_LAT_MIN), 0.0, 1.0)
	var s_lon := clampf((lon - SLIP_LON_MIN) / (SLIP_LON_FULL - SLIP_LON_MIN), 0.0, 1.0)
	return maxf(s_lat, s_lon)
