class_name StartLights
extends RefCounted
## 起步倒计时灯：起点门架上 5 盏灯（模型里的 `Sign_StartLight_01..05`）。
##
## 契约（见 docs/blender-godot.md / source/maps/lib/README.md）：起点门架
## `Sign_Gantry_START_FINISH` 桁架横梁正面（横幅上方）贴着灯盘 —— 每盏灯一个独立 MeshInstance3D，
## 名字 `Sign_StartLight_01..05`，材质 `Sign_StartLight`（GLB 里是扁平静态暗红，
## 没有 emission）。Godot 侧按节点名逐盏控制：每盏挂自己的 surface override
## 发光材质（跟 CarLights / 门架横幅风摆同一套做法），不改 GLB 的共享材质。
##
## 找不到灯（旧地图 / 没做灯的地图）时 `lamp_count()` 是 0：倒计时逻辑照常按时间
## 解锁，只是没灯可亮 —— 不会因为缺节点报错或拿不到开场。

const LAMP_PREFIX := "Sign_StartLight_"
const COL_OFF := Color(0.14, 0.02, 0.02)
## 亮灯颜色：纯红 / 纯绿 + 低能量。能量开太高（≥6）会被环境色调映射冲成米白 / 黄 ——
## emission 只加到刚好看得出在发光，别指望辉光（项目默认关闭辉光）。
const COL_RED := Color(1.0, 0.02, 0.0)
const COL_GREEN := Color(0.02, 1.0, 0.10)
const E_RED := 1.5
const E_GREEN := 1.6
const ROUGHNESS := 0.28

var _lamps: Array[MeshInstance3D] = []
## "off" / "red" / "green" -> 共享 StandardMaterial3D（同一状态所有灯共用一份）
var _mats: Dictionary = {}
var _lit := 0
var _green := false


## 在 map root 下按节点名找起步灯并挂上「熄灭」状态。
static func build(model: Node) -> StartLights:
	var sl := StartLights.new()
	sl._setup(model)
	return sl


func _setup(model: Node) -> void:
	_mats = {
		"off": _make_material(_dim(COL_OFF, 1.0), Color.BLACK, 0.0),
		"red": _make_material(_dim(COL_RED, 0.35), COL_RED, E_RED),
		"green": _make_material(_dim(COL_GREEN, 0.35), COL_GREEN, E_GREEN),
	}
	var found: Array = []
	_collect(model, found)
	found.sort_custom(func(a: MeshInstance3D, b: MeshInstance3D) -> bool:
		return String(a.name) < String(b.name))
	for mi in found:
		_lamps.append(mi)
		_apply(mi, "off")


static func _collect(node: Node, out: Array) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var nm := String(mi.name)
			if nm.begins_with(LAMP_PREFIX) and nm.substr(LAMP_PREFIX.length()).is_valid_int():
				out.append(mi)
	for c in node.get_children():
		_collect(c, out)


static func _dim(c: Color, k: float) -> Color:
	return Color(c.r * k, c.g * k, c.b * k, 1.0)


static func _make_material(albedo: Color, emission: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.resource_name = "Sign_StartLight"
	m.albedo_color = albedo
	m.roughness = ROUGHNESS
	m.metallic = 0.0
	m.emission_enabled = energy > 0.0
	m.emission = emission
	m.emission_energy_multiplier = energy
	return m


func _apply(mi: MeshInstance3D, key: String) -> void:
	var mat: StandardMaterial3D = _mats.get(key)
	if mat == null or mi.mesh == null:
		return
	for s in mi.mesh.get_surface_count():
		mi.set_surface_override_material(s, mat)


## 模型里找到了几盏灯（atoll 是 5；没做灯的地图是 0）。
func lamp_count() -> int:
	return _lamps.size()


## 前 `lit` 盏亮红灯，其余熄灭；`green` = 全部绿灯（GO）。
func show_state(lit: int, green: bool = false) -> void:
	lit = clampi(lit, 0, _lamps.size())
	if lit == _lit and green == _green:
		return
	_lit = lit
	_green = green
	for i in _lamps.size():
		var key := "off"
		if green:
			key = "green"
		elif i < lit:
			key = "red"
		_apply(_lamps[i], key)


## 全部熄灭（正常状态 / 截图工具用）。
func all_off() -> void:
	show_state(0, false)


## 全部绿灯（GO）。
func flash_green() -> void:
	show_state(_lamps.size(), true)
