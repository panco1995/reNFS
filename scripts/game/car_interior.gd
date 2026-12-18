class_name CarInterior
extends RefCounted
## 车内动态件：方向盘随转向转动、仪表指针随车速 / 转速摆动，并给出驾驶位眼点。
##
## 五辆车的 GLB 都带完整内饰零件树（Interior_SteeringWheel_* / Interior_Gauge_*_Needle /
## Interior_Seat_L_*），所以车内视角用的是**真模型**：方向盘绕转向柱轴转，仪表指针绕
## 表盘中心摆。没有实体仪表的车型（Model Y）自动跳过指针，车内视角照样能看内饰。
##
## 坐标约定：内部一律在**车辆局部坐标**里算（x = 右，y = 上，z = 后，车头 -Z）。
## GLB 是 +Z 车头，节点坐标要过一次 CarModel.FACING（Y 轴 180°）才对得上车辆坐标系。
##
## 方向盘转向（正 = 左转）：
##   前轮转角取 GEVP 实际转角 `front_left_wheel.rotation.y`（含阿克曼修正），
##   方向盘按 STEERING_RATIO 倍放大 —— 跑车方向盘比前轮转得多（2.5~3.5 倍）。
##   转向柱轴向 = 轮心 - 转向柱根部，这个轴是斜的（赛车柱子上仰），
##   绕它转才是真方向盘的转法，绕竖直轴转会像在拧一张饼。

## 方向盘零件前缀（轮圈 / 轮辐 / 徽标 / 按钮都归它管；转向柱不在内）
const WHEEL_PREFIX := "Interior_SteeringWheel"
const RIM_NAME := "Interior_SteeringWheel_Rim"
const COLUMN_NAME := "Interior_Steering_Column"
## 座椅（驾驶位在资产里是 L 侧，与方向盘同侧）
const SEAT_CUSHION_NAME := "Interior_Seat_L_Cushion"
const SEAT_BACKREST_NAME := "Interior_Seat_L_Backrest"
## 方向盘转角 / 前轮转角的比例
const STEERING_RATIO := 3.0
## 表盘扫过的角度（常见表盘是 3/4 圈）
const NEEDLE_SWEEP := 270.0
## 表盘零点的钟表角（度，0° = 12 点，顺时针为正）。
## 真实仪表的指针从左下（7:30）起，顺时针扫到右下（4:30）——
## 所有表盘都按这个规范摆，模型里指针的原始朝向就不重要了。
const DIAL_ZERO_CLOCK := 225.0
## 速度表满量程的兜底值（km/h）：各车按实测极速给（car_specs 的 gauge_speed_full），
## 没有这个字段的车用这个值（跟 HUD 的表盘一致）。
const SPEEDO_FULL := 320.0
## 眼点高出座椅靠背多少（米）
const EYE_ABOVE_BACKREST := 0.05
## 眼点在靠背中心前方多少（米）
const EYE_FORWARD_OF_BACKREST := 0.10
## 没有座椅数据时的兜底：眼点相对轮心的抬高 / 后移
const FALLBACK_EYE_UP := 0.29
const FALLBACK_EYE_BACK := 0.30

## 方向盘零件：[{ node: Node3D, basis: Basis, origin: Vector3 }]（原始姿态）
var _wheel_parts: Array = []
var _rim: Node3D
var _column: Node3D
## 轮圈的原始朝向（算方向盘转角时的基准）
var _rim_basis := Basis()
## 指针：[{ node: Node3D, kind: "speed" | "rpm", basis: Basis, origin: Vector3, zero: float }]
var _needles: Array = []
## 名字里没写 Speedo / Tach 的指针（GT1 的 Gauge_1 / Gauge_2）
var _generic_needles: Array = []
var _eye := Vector3.ZERO
var _rpm_full := 8000.0
var _speed_full := SPEEDO_FULL


## 从车模里把车内动态件找出来。
##
## body：session 的 body_mi（BodyModel 节点，它的子节点才是 GLB 场景根）。
## rpm_full：转速表满量程（车的 max_rpm）。
## speed_full：速度表满量程（car_specs 的 gauge_speed_full，按各车实测极速）。
static func build(body: Node3D, rpm_full: float = 8000.0, speed_full: float = SPEEDO_FULL) -> CarInterior:
	var ci := CarInterior.new()
	ci._rpm_full = maxf(rpm_full, 1.0)
	ci._speed_full = maxf(speed_full, 1.0)
	if body == null:
		return ci
	var root := _glb_root(body)
	if root == null:
		return ci
	ci._rim = _find(root, RIM_NAME)
	ci._column = _find(root, COLUMN_NAME)
	if ci._rim != null:
		ci._rim_basis = ci._rim.transform.basis
	ci._collect_wheel_parts(root)
	ci._collect_needles(root)
	ci._compute_eye(root)
	return ci


## 每帧更新：方向盘转角（弧度，正 = 左转）、车速（km/h）、发动机转速（rpm）。
func update(steer_angle: float, speed_kmh: float, rpm: float) -> void:
	_update_wheel(steer_angle)
	_update_needles(speed_kmh, rpm)


## 驾驶位眼点（车辆局部坐标）。
func driver_eye() -> Vector3:
	return _eye


## 方向盘当前的转角（弧度，正 = 左转）。
##
## 门禁 / 工具用它判断「方向盘有没有跟着前轮转」：
## 转角是绕转向柱轴量的，所以赛车那种斜柱子也算得对。
func steering_angle() -> float:
	if _rim == null or _column == null or _wheel_parts.is_empty():
		return 0.0
	var parent := _rim.get_parent() as Node3D
	if parent == null:
		return 0.0
	var axis := (_rim.position - _column.position)
	if axis.length_squared() < 1e-8:
		return 0.0
	axis = axis.normalized()
	var delta := _rim.transform.basis * _rim_basis.inverse()
	var q := delta.get_rotation_quaternion()
	if absf(q.w) > 0.99999:
		return 0.0
	var ang := 2.0 * acos(clampf(q.w, -1.0, 1.0))
	if q.get_axis().dot(axis) < 0.0:
		ang = -ang
	return ang


## 方向盘轮心（车辆局部坐标）。
func wheel_center() -> Vector3:
	if _rim == null:
		return Vector3.ZERO
	return _vehicle_point(_rim)


# ---------------------------------------------------------------- 方向盘

func _collect_wheel_parts(root: Node3D) -> void:
	_walk(root, _on_wheel_node)


## 回调：零件名带前缀的就是方向盘的一部分（轮圈 / 轮辐 / 徽标 / 按钮）。
##
## 记下**原始姿态**：每帧按「原始姿态 + 当前转角」重算，而不是在当前姿态上再叠一次 ——
## 后者是累积旋转，方向盘会自己越转越多（静止时前轮 toe 一点点角度都能攒出整圈）。
func _on_wheel_node(n: Node3D) -> void:
	if n.name.begins_with(WHEEL_PREFIX):
		_wheel_parts.append({
			"node": n,
			"basis": n.transform.basis,
			"origin": n.transform.origin,
		})


func _update_wheel(steer_angle: float) -> void:
	if _rim == null or _column == null or _wheel_parts.is_empty():
		return
	var parent := _rim.get_parent() as Node3D
	if parent == null:
		return
	# 轴向与轮心都在轮子父节点（GLB 场景根）的坐标系里算 —— 不碰 global_transform，
	# 车模建出来时还没挂到树上，那会儿的全局坐标没有意义。
	var center := _rim.position
	var axis := (center - _column.position)
	if axis.length_squared() < 1e-8:
		return
	axis = axis.normalized()
	var rot := Basis(axis, STEERING_RATIO * steer_angle)
	for e: Dictionary in _wheel_parts:
		var n: Node3D = e["node"]
		if n.get_parent() != parent:
			# 不在同一个父节点下就跳过：跨父节点旋转要把矩阵搬到父空间，收益不大。
			continue
		var b: Basis = e["basis"]
		var o: Vector3 = e["origin"]
		n.transform = Transform3D(rot * b, center + rot * (o - center))


# ---------------------------------------------------------------- 仪表指针

func _collect_needles(root: Node3D) -> void:
	var generic: Array = []
	_walk(root, _on_needle_node)
	# 没有 Speedo / Tach 名字的（GT1 的 Interior_Gauge_1 / 2）：按表盘直径分，
	# 大的那个当速度表，小的当转速表 —— 五车表盘直径差得开。
	#
	# ⚠️ 只有在**一个带名字的指针都没有**时才这么猜：
	# F40 / 996 有油压 / 水温 / 燃油这些辅助表，它们的名字里既没有 Speedo 也没有
	# Tach，混进来按直径猜会把辅助表当成速度表 —— 速度表和油压表一起乱跳。
	if _needles.is_empty() and _generic_needles.size() >= 2:
		_generic_needles.sort_custom(_compare_gauge_size)
		_add_needle(_generic_needles[0], "speed")
		_add_needle(_generic_needles[1], "rpm")


## 回调：名字里带 _Needle 的就是仪表指针。
func _on_needle_node(n: Node3D) -> void:
	var name := str(n.name)
	if not name.contains("_Needle"):
		return
	if name.contains("Speedo"):
		_add_needle(n, "speed")
	elif name.contains("Tach"):
		_add_needle(n, "rpm")
	else:
		# 没名字的（GT1 的 Interior_Gauge_1 / 2）先攒着，按表盘直径分。
		_generic_needles.append(n)


## 记下一个指针：连同它的原始姿态和**原始指向**一起存。
##
## zero 是指针在模型里摆放的钟表角（驾驶员视角，0° = 12 点，顺时针为正）：
## 之后每帧按「规范零点 + 扫过量」反算要转多少，不受模型原始摆法影响。
func _add_needle(n: Node3D, kind: String) -> void:
	_needles.append({
		"node": n,
		"kind": kind,
		"basis": n.transform.basis,
		"origin": n.transform.origin,
		"zero": _needle_clock(n, n.transform.basis),
	})


## 表盘直径大的排前面（用来把没名字的指针认成速度表 / 转速表）。
func _compare_gauge_size(a: Node3D, b: Node3D) -> bool:
	return _gauge_diameter(a) > _gauge_diameter(b)


## 指针所属表盘的直径（米）：同前缀的 _Face 网格的最大边长。
func _gauge_diameter(needle: Node3D) -> float:
	var parent := needle.get_parent()
	if parent == null:
		return 0.0
	var prefix := str(needle.name).rsplit("_", true, 1)[0]
	var face := parent.get_node_or_null(prefix + "_Face") as MeshInstance3D
	if face == null or face.mesh == null:
		return 0.0
	var s := face.mesh.get_aabb().size
	return maxf(s.x, maxf(s.y, s.z))


func _update_needles(speed_kmh: float, rpm: float) -> void:
	for entry: Dictionary in _needles:
		var kind := str(entry["kind"])
		var ratio := 0.0
		if kind == "speed":
			ratio = clampf(speed_kmh / _speed_full, 0.0, 1.0)
		else:
			ratio = clampf(rpm / _rpm_full, 0.0, 1.0)
		# 目标钟表角 = 规范零点 + 顺时针扫过量（驾驶员视角）
		var target := DIAL_ZERO_CLOCK + NEEDLE_SWEEP * ratio
		_rotate_needle(entry, target)


## 把指针摆到指定的钟表角（驾驶员视角：0° = 12 点，顺时针为正）。
##
## 姿态 = **原始姿态 + 当前角度**，不是「当前姿态再转一次」——
## 后者是累积旋转，指针会越转越多（怠速转速也有值，几十帧就转出去好几圈）。
func _rotate_needle(entry: Dictionary, target_clock: float) -> void:
	var needle: Node3D = entry["node"]
	var b: Basis = entry["basis"]
	var o: Vector3 = entry["origin"]
	# 局部 Z 是表盘法线；绕它转 φ 时，钟表角正好 +φ（模型坐标 X 是驾驶员左侧，
	# 但钟表角是按驾驶员视角量的，方向仍然一致）。
	var phi := deg_to_rad(target_clock - float(entry["zero"]))
	needle.transform = Transform3D(b * Basis(Vector3(0.0, 0.0, 1.0), phi), o)


## 指针在表盘平面里的钟表角（驾驶员视角：0° = 12 点，顺时针为正）。
##
## 针尖 = 离**表盘中心**（节点原点）最远的顶点；要在表盘平面里量 ——
## 直接用三维距离会被指针网格的厚度带歪。
static func _needle_clock(node: Node3D, basis: Basis) -> float:
	var mi := node as MeshInstance3D
	if mi == null or mi.mesh == null:
		return 0.0
	var veh := Transform3D(CarModel.FACING * basis, Vector3.ZERO)
	var best := Vector2.ZERO
	var best_d := -1.0
	for si in mi.mesh.get_surface_count():
		var arrays := mi.mesh.surface_get_arrays(si)
		var verts = arrays[Mesh.ARRAY_VERTEX]
		if verts == null:
			continue
		for v in (verts as PackedVector3Array):
			var w: Vector3 = veh * v
			var p := Vector2(w.x, w.y)
			var d := p.length()
			if d > best_d:
				best_d = d
				best = p
	if best_d < 1e-6:
		return 0.0
	return fmod(rad_to_deg(atan2(best.x, best.y)) + 360.0, 360.0)


# ---------------------------------------------------------------- 眼点

func _compute_eye(root: Node3D) -> void:
	var wheel := _vehicle_point(_rim) if _rim != null else Vector3.ZERO
	var cushion := _find(root, SEAT_CUSHION_NAME)
	var backrest := _find(root, SEAT_BACKREST_NAME)
	var eye_x := wheel.x
	if cushion != null:
		eye_x = _vehicle_point(cushion).x
	var eye := Vector3(eye_x, 0.0, 0.0)
	var got := false
	if backrest != null:
		var box := _mesh_box_in_vehicle_space(backrest)
		if not box.size.is_zero_approx():
			eye.y = box.end.y + EYE_ABOVE_BACKREST
			eye.z = (box.position.z + box.end.z) * 0.5 - EYE_FORWARD_OF_BACKREST
			got = true
	if not got:
		# 没有座椅就退回轮心：眼点抬高一点、往后挪一点。
		eye.y = wheel.y + FALLBACK_EYE_UP
		eye.z = wheel.z + FALLBACK_EYE_BACK
	_eye = eye


# ---------------------------------------------------------------- 工具

## GLB 场景根：body_mi 的第一个子节点。
static func _glb_root(body: Node3D) -> Node3D:
	for c in body.get_children():
		if c is Node3D:
			return c
	return null


## 按名字找节点（GLB 里零件名唯一，直接递归找）。
static func _find(node: Node, name: String) -> Node3D:
	if node.name == name and node is Node3D:
		return node
	for c in node.get_children():
		var found := _find(c, name)
		if found != null:
			return found
	return null


static func _walk(node: Node, fn: Callable) -> void:
	if node is Node3D:
		fn.call(node)
	for c in node.get_children():
		_walk(c, fn)


## 节点坐标换算到车辆局部坐标（GLB +Z 车头 → 车辆 -Z 车头）。
static func _vehicle_xf(node: Node3D) -> Transform3D:
	return Transform3D(CarModel.FACING * node.transform.basis, CarModel.FACING * node.transform.origin)


static func _vehicle_point(node: Node3D) -> Vector3:
	return CarModel.FACING * node.position


## 网格包围盒换算到车辆局部坐标（变换 8 个角点再重新包起来）。
static func _mesh_box_in_vehicle_space(node: MeshInstance3D) -> AABB:
	if node.mesh == null:
		return AABB()
	return _transformed_aabb(node.mesh.get_aabb(), _vehicle_xf(node))


## 用变换后的 8 个角点重新包一个 AABB。
static func _transformed_aabb(box: AABB, xf: Transform3D) -> AABB:
	var out := AABB(xf * box.position, Vector3.ZERO)
	for i in range(8):
		var corner := box.position + Vector3(
			box.size.x if (i & 1) != 0 else 0.0,
			box.size.y if (i & 2) != 0 else 0.0,
			box.size.z if (i & 4) != 0 else 0.0)
		out = out.expand(xf * corner)
	return out
