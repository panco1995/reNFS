class_name CarLights
extends RefCounted
## 车灯系统：把五辆车 GLB 零件树里的灯组节点接进游戏的光照 / 状态联动。
##
## 五辆车的灯组命名不统一（GT1 是 `Taillight_*` 小写 l，其余 `TailLight_*`；
## Model Y 没有任何琥珀 / 转向灯节点，F40 没有前转向灯……），所以这里按车写
## 一张显式映射表，用节点名通配（String.match）去找灯组 MeshInstance3D：
##
##   通道        语义                              随什么亮
##   headlight   前照灯灯芯 / 反光碗 / 灯泡          headlights_on
##   headlight_soft 前照灯外罩（只做轻微泛光）       同 headlight（亮度更低）
##   drl         日行灯（只有 Model Y 有独立零件）   session 进行中且前照灯关
##   red         尾灯 / 刹车灯（红罩 + LED 灯带）    brake_input → 刹车亮，否则大灯开 → 示宽暗
##   reverse     倒车灯                             current_gear == -1
##   indicator   转向灯（含侧标 / 后琥珀灯）        左右转向或双闪，1.5 Hz 闪烁
##
## **转向灯的左右不按节点名分**：资产里的 `*_L` 只是标签，标签跟车辆坐标的左右
## 曾经反着来（车模 2026-12-18 之前 +X 标成车右、五车按右舵建的内饰；
## 之后统一成 L=车左）。所以左右一律按节点几何中心的车辆局部 x 判
## （车头 -Z 时司机左侧是 -X），标签改了也不会串。
##
## 材质：灯组材质在 GLB 实例间共享（同一份 Indicator_Amber 左右灯罩都用），
## 直接改会把左右 / 其它车一起改掉。这里对每个受控 surface 复制一份材质
## （StandardMaterial3D，或 CarModel 已换上的灯罩 ShaderMaterial —— 走 override
## 读，不然会把 shader 覆盖掉），用 set_surface_override_material 挂上去，
## 和 CarModel 换车漆是同一套做法。ShaderMaterial 的 emission 通过
## emission_color / emission_energy 两个 uniform 控制。
##
## 状态优先级（高 → 低）：刹车 > 转向灯（亮相位） > 倒车灯 > 前照灯 > 日行灯 > 示宽灯。
## 没任何状态命中时 emission_energy_multiplier 置 0 —— GLB 里灯组自带
## emission（尾灯 energy 1、Model Y 日行灯 2.4），不归零的话关灯后还是亮的。

## 闪烁频率（Hz）：1.5 Hz = 周期 0.667 s，前半个周期亮。
const BLINK_HZ := 1.5

const COL_HEADLIGHT := Color(0.86, 0.93, 1.0)
const COL_DRL := Color(0.92, 0.96, 1.0)
const COL_RED := Color(1.0, 0.06, 0.02)
const COL_REVERSE := Color(1.0, 0.98, 0.94)
const COL_AMBER := Color(1.0, 0.40, 0.03)

const E_HEADLIGHT := 5.0
const E_HEADLIGHT_SOFT := 1.8
const E_DRL := 3.0
const E_TAIL := 1.6
const E_BRAKE := 5.5
const E_REVERSE := 4.5
const E_INDICATOR := 6.0

## 前照灯光源（SpotLight3D）参数。挂 2 盏（左右各一，不投阴影）：白昼下
## 车灯贴图靠 emission 就能看出来，光源是为了暗处 / 隧道里照路面。
## `SPOT_ENERGY` 是白天的基准值，实际能量 = SPOT_ENERGY × beam_scale —— 倍率由
## 天气档的 `headlight` 给（session.gd 建灯时传进来，缺省 1.0；night 6.0，
## 深色沥青 albedo 很低，4.0 在夜景里几乎照不出东西）。
## 光锥（range 60 / angle 32 / attenuation 0.65 / 俯角 3.5°）按「夜间照到
## 30–50 m 外的路面」调：range 45 + attenuation 0.8 在 40 m 处只剩 ~4% 能量。
const SPOT_ENERGY := 4.0
const SPOT_RANGE := 60.0
const SPOT_ANGLE := 32.0
const SPOT_COLOR := Color(0.95, 0.97, 1.0)
const SPOT_TILT_DEG := -3.5
const SPOT_YAW_DEG := 2.5
const SPOT_ATTENUATION := 0.65

## car_id → 各通道的节点名通配列表。
## indicator 列表不区分左右：匹配到的节点按几何 x 分到 ind_left / ind_right。
const CAR_MAP := {
	"gt1": {
		"headlight": ["Headlight_*_ProjectorCore_*"],
		"headlight_soft": ["Headlight_*_Lens"],
		"drl": [],
		"red": ["Taillight_*_RedLens", "Taillight_*_LED_*", "Rear_RainLight_Lens"],
		"reverse": [],
		"indicator": ["Headlight_*_Indicator", "Taillight_*_AmberLens"],
	},
	"996": {
		"headlight": ["Headlight_*_Low_Emitter", "Headlight_*_High_Emitter"],
		"headlight_soft": ["Headlight_*_Lens"],
		"drl": [],
		"red": ["TailLight_*_Red", "TailLight_*_SideLens"],
		"reverse": ["TailLight_*_Reverse"],
		"indicator": ["Headlight_*_Indicator", "SideMarker_*_Lens", "TailLight_*_Amber"],
	},
	"f40": {
		"headlight": ["Headlight_*_Low_Emitter", "Headlight_*_High_Emitter"],
		"headlight_soft": ["Headlight_*_Lens"],
		"drl": [],
		## Outer_Lens 也是尾灯红罩，同时兼职后转向（车模没有独立的琥珀后灯）
		"red": ["TailLight_*_Inner_Lens", "TailLight_*_Outer_Lens"],
		"reverse": ["TailLight_*_Reverse_Lens"],
		"indicator": ["SideMarker_*_Lens", "TailLight_*_Outer_Lens"],
	},
	"model_y": {
		"headlight": ["Headlight_*_In_Projector", "Headlight_*_Out_Projector"],
		"headlight_soft": ["Headlight_*_Lens"],
		"drl": ["Headlight_*_DRL"],
		"red": ["TailLight_Bar_Lens", "TailLight_*_WrapLens"],
		"reverse": ["TailLight_*_Reverse"],
		## 全车没有任何琥珀零件：前转向用 DRL 灯带、后转向用 Wrap 灯罩，
		## 靠本系统把 emission 覆盖成琥珀色。
		"indicator": ["Headlight_*_DRL", "TailLight_*_WrapLens"],
	},
	"santana": {
		"headlight": ["Headlight_*_Bulb_Low", "Headlight_*_Bulb_High"],
		"headlight_soft": ["Headlight_*_Lens"],
		"drl": [],
		"red": ["TailLight_*_Lens", "TailLight_*_WrapLens"],
		"reverse": ["TailLight_*_Reverse"],
		"indicator": ["Indicator_Front_*", "SideIndicator_*", "TailLight_*_Indicator"],
	},
}

## 前照灯开关（L 键切换）。默认关：白天开车不开灯，车灯由 DRL / 刹车 / 转向
## 各自按状态点亮；开了大灯才会亮前照灯 + 示宽尾灯，并打开 SpotLight 光源。
var headlights_on := false
## 前照灯 SpotLight 能量倍率（天气档 `headlight`；1.0 = 白天基准）。
var beam_scale := 1.0
## 当前打着的转向灯：-1 左 / 1 右 / 0 无。
var indicator := 0
## 双闪。
var hazard := false

var _blink_t := 0.0
## 受控灯组：{ mats: Array[StandardMaterial3D], roles: Dictionary, state: String }
var _lamps: Array[Dictionary] = []
var _spots: Array[SpotLight3D] = []


## 按车模建一套灯光控制。body 必须是 vehicle 的直接子节点（CarModel.build 的
## 车身根节点，带 Y 轴 180° 朝向）；灯位按节点 → body 的局部变换链换算，
## 不依赖全局变换传播时机。
static func build(car_id: String, body: Node3D, vehicle: Node3D,
		p_beam_scale: float = 1.0) -> CarLights:
	var lights := CarLights.new()
	lights.beam_scale = maxf(p_beam_scale, 0.0)
	lights._setup(car_id, body, vehicle)
	return lights


func _setup(car_id: String, body: Node3D, vehicle: Node3D) -> void:
	var spec: Dictionary = CAR_MAP.get(car_id, {})
	if spec.is_empty():
		push_warning("CarLights: no light map for car %s" % car_id)
		return
	var meshes: Array = []
	_collect_meshes(body, meshes)
	## 前照灯节点的车辆局部中心，按左右分两组用来摆 SpotLight。
	var head_pts: Array = [[], []]  # [左(x<0), 右(x>0)]

	for m in meshes:
		var mi := m as MeshInstance3D
		var n := mi.name
		var roles: Dictionary = {}
		for ch in ["headlight", "headlight_soft", "drl", "red", "reverse"]:
			if _matches_any(n, spec.get(ch, [])):
				roles[ch] = true
		if roles.is_empty() and not _matches_any(n, spec.get("indicator", [])):
			continue
		var center := _vehicle_local_center(mi, body)
		if _matches_any(n, spec.get("indicator", [])):
			roles["ind_left" if center.x < 0.0 else "ind_right"] = true

		if roles.has("headlight"):
			(head_pts[0] if center.x < 0.0 else head_pts[1]).append(center)

		var mats: Array = []
		for s in mi.mesh.get_surface_count():
			# 灯罩可能已经被 CarModel 换成折射 shader（Override），不能读网格原始材质
			# 再覆盖回去 —— 那会把 shader 冲掉。有 override 就复制 override。
			var mat: Material = mi.get_surface_override_material(s)
			if mat == null:
				mat = mi.mesh.surface_get_material(s)
			var dup: Material = null
			if mat is ShaderMaterial:
				dup = (mat as ShaderMaterial).duplicate() as ShaderMaterial
			elif mat is StandardMaterial3D:
				dup = (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			if dup == null:
				continue
			# 初始状态是「关」：先把 GLB 自带的 emission 压到 0，等 update 点亮
			_zero_emission(dup)
			mi.set_surface_override_material(s, dup)
			mats.append(dup)
		if mats.is_empty():
			continue
		_lamps.append({"mats": mats, "roles": roles, "state": "", "center": center})

	_add_spots(vehicle, head_pts)


func _collect_meshes(node: Node, out: Array) -> void:
	for c in node.get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).mesh != null:
			out.append(c)
		_collect_meshes(c, out)


## 网格几何中心换算到车辆局部坐标（车头 -Z、司机左侧 -X）。
## 节点到 body 的局部变换相乘后取 AABB 中心 —— 有的灯组把位移写在节点上，
## 有的节点原地不动、顶点直接是整车绝对坐标，乘上 AABB 中心两种情况都对。
func _vehicle_local_center(mi: MeshInstance3D, body: Node3D) -> Vector3:
	var t := Transform3D.IDENTITY
	var cur: Node = mi
	while cur != null and cur != body:
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	var p_body := t * mi.mesh.get_aabb().get_center()
	return body.transform * p_body


static func _matches_any(node_name: String, patterns: Array) -> bool:
	for p in patterns:
		if node_name.match(str(p)):
			return true
	return false


## 一个节点名命中哪些灯组通道（不含左右）——给 CarModel 合并灯组用。
##
## 返回逗号串（"headlight"、"red,indicator" …），空串 = 不受灯光系统控制。
## `_setup` 的通道判定逻辑就是这一个函数：合并后的节点只要保留组里任意一个
## 源名字，重新匹配出来的通道集合与合并前一致（同一组按这个返回值分组）。
## 左右**不在这里判**（要看几何中心，见 _setup / CarModel._merge_scene）。
static func control_roles(car_id: String, node_name: String) -> String:
	var spec: Dictionary = CAR_MAP.get(car_id, {})
	if spec.is_empty():
		return ""
	var roles: Array = []
	for ch in ["headlight", "headlight_soft", "drl", "red", "reverse"]:
		if _matches_any(node_name, spec.get(ch, [])):
			roles.append(ch)
	if _matches_any(node_name, spec.get("indicator", [])):
		roles.append("indicator")
	return ",".join(roles)


## 这个名字是不是五辆车里任何一辆的灯组零件。
## CarModel 合并时 car_id 为空（不知道是哪辆车）也要靠它把灯组留在外面 ——
## 把灯组并进静态车身的话灯光系统就找不到灯了（名字没了）。
static func is_lamp_node(node_name: String) -> bool:
	for car in CAR_MAP:
		if control_roles(str(car), node_name) != "":
			return true
	return false


func _add_spots(vehicle: Node3D, head_pts: Array) -> void:
	for side in 2:
		var pts: Array = head_pts[side]
		if pts.is_empty():
			continue
		var c := Vector3.ZERO
		for p: Vector3 in pts:
			c += p
		c /= float(pts.size())
		var spot := SpotLight3D.new()
		spot.name = "HeadlightSpotL" if side == 0 else "HeadlightSpotR"
		spot.position = c
		# 左灯在 -X：绕 Y 正角把 -Z 往左掰；右灯反过来。俯角统一压低一点照路面。
		var yaw := SPOT_YAW_DEG if side == 0 else -SPOT_YAW_DEG
		spot.rotation_degrees = Vector3(SPOT_TILT_DEG, yaw, 0.0)
		spot.light_color = SPOT_COLOR
		spot.light_energy = SPOT_ENERGY * beam_scale
		spot.spot_range = SPOT_RANGE
		spot.spot_angle = SPOT_ANGLE
		spot.spot_attenuation = SPOT_ATTENUATION
		spot.shadow_enabled = false
		spot.visible = headlights_on
		vehicle.add_child(spot)
		_spots.append(spot)


# ---------------------------------------------------------------- 按键状态

func toggle_headlights() -> void:
	headlights_on = not headlights_on
	for s in _spots:
		if is_instance_valid(s):
			s.visible = headlights_on


## 打转向灯：side = -1 左 / 1 右。再按同一侧 = 关掉；双闪中按一侧 = 退双闪打侧灯。
func press_indicator(side: int) -> void:
	if side == 0:
		return
	if hazard:
		hazard = false
		indicator = side
	elif indicator == side:
		indicator = 0
	else:
		indicator = side
	# 新打起的灯从亮相位开始闪（不然按下的瞬间可能先黑半个周期，像没反应）
	_blink_t = 0.0


func toggle_hazard() -> void:
	hazard = not hazard
	indicator = 0
	_blink_t = 0.0


## 复位车辆时只清转向 / 双闪，大灯开关保留（玩家开着的灯不会被惩罚性关掉）。
func reset_indicators() -> void:
	indicator = 0
	hazard = false
	_blink_t = 0.0


# ---------------------------------------------------------------- 每帧状态

func _is_blinking() -> bool:
	return hazard or indicator != 0


## 每帧按车辆状态刷新灯组材质。braking / reversing 由 session 从车辆状态取。
func update(delta: float, braking: bool, reversing: bool) -> void:
	if _is_blinking():
		_blink_t += delta
	else:
		_blink_t = 0.0
	var blink_on := fmod(_blink_t * BLINK_HZ, 1.0) < 0.5
	var left_on := hazard or indicator == -1
	var right_on := hazard or indicator == 1

	for i in _lamps.size():
		var lamp: Dictionary = _lamps[i]
		var st := _lamp_state(lamp.roles, braking, reversing, blink_on, left_on, right_on)
		if st == str(lamp.state):
			continue
		lamp.state = st
		_apply_state(lamp.mats, st)


func _lamp_state(roles: Dictionary, braking: bool, reversing: bool, blink_on: bool,
		left_on: bool, right_on: bool) -> String:
	if roles.has("red") and braking:
		return "brake"
	if blink_on and ((roles.has("ind_left") and left_on) or (roles.has("ind_right") and right_on)):
		return "indicator"
	if roles.has("reverse") and reversing:
		return "reverse"
	if roles.has("headlight") and headlights_on:
		return "headlight"
	if roles.has("headlight_soft") and headlights_on:
		return "headlight_soft"
	if roles.has("drl") and not headlights_on:
		return "drl"
	if roles.has("red") and headlights_on:
		return "tail"
	return "off"


func _apply_state(mats: Array, state: String) -> void:
	var col := COL_HEADLIGHT
	var energy := 0.0
	match state:
		"headlight":
			col = COL_HEADLIGHT
			energy = E_HEADLIGHT
		"headlight_soft":
			col = COL_HEADLIGHT
			energy = E_HEADLIGHT_SOFT
		"drl":
			col = COL_DRL
			energy = E_DRL
		"brake":
			col = COL_RED
			energy = E_BRAKE
		"tail":
			col = COL_RED
			energy = E_TAIL
		"reverse":
			col = COL_REVERSE
			energy = E_REVERSE
		"indicator":
			col = COL_AMBER
			energy = E_INDICATOR
		_:
			energy = 0.0
	for m in mats:
		if m is ShaderMaterial:
			# 灯罩（CarModel 的 car_lens.gdshader）：emission 是 uniform
			var sm := m as ShaderMaterial
			if energy <= 0.0:
				sm.set_shader_parameter("emission_energy", 0.0)
			else:
				sm.set_shader_parameter("emission_color", Vector3(col.r, col.g, col.b))
				sm.set_shader_parameter("emission_energy", energy)
			continue
		var mat := m as StandardMaterial3D
		if mat == null:
			continue
		if energy <= 0.0:
			mat.emission_energy_multiplier = 0.0
		else:
			mat.emission_enabled = true
			mat.emission = col
			mat.emission_energy_multiplier = energy


## 把一份灯组材质的 emission 归零（初始「关」状态）。
## ShaderMaterial（灯罩 shader）归零 emission_energy uniform，PBR 材质清 multiplier。
func _zero_emission(m: Material) -> void:
	if m is ShaderMaterial:
		(m as ShaderMaterial).set_shader_parameter("emission_energy", 0.0)
	elif m is StandardMaterial3D:
		(m as StandardMaterial3D).emission_energy_multiplier = 0.0


# ---------------------------------------------------------------- 调试 / 测试用

## 受控灯组数量（headless 验证用）。
func lamp_count() -> int:
	return _lamps.size()


## 某个通道受控的灯组数量。
func channel_count(role: String) -> int:
	var n := 0
	for lamp: Dictionary in _lamps:
		if (lamp.roles as Dictionary).has(role):
			n += 1
	return n


## 前照灯光源数量。
func spot_count() -> int:
	return _spots.size()
