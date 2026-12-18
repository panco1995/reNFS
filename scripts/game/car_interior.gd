class_name CarInterior
extends RefCounted
## 车内动态件：方向盘随转向转动、仪表指针随车速 / 转速摆动，并给出驾驶位眼点。
##
## 五辆车的 GLB 都带完整内饰零件树（Interior_SteeringWheel_* / Interior_Gauge_*_Needle /
## Interior_Seat_*），所以车内视角用的是**真模型**：方向盘绕转向柱轴转，仪表指针绕
## 表盘中心摆。没有实体仪表的车型（Model Y）自动跳过指针，车内视角照样能看内饰。
##
## 坐标约定：内部一律在**车辆局部坐标**里算（x = 右，y = 上，z = 后，车头 -Z）。
## GLB 是 +Z 车头，节点坐标要过一次 CarModel.FACING（Y 轴 180°）才对得上车辆坐标系。
##
## **驾驶位不写死**：资产里的前排座椅叫 Interior_Seat_L_* / Interior_Seat_R_*，
## 但 L / R 只是标签 —— 资产把五辆车从右舵改成左舵（reNFS-assets 2026-12-18）时，
## 方向盘连同座椅整体搬到了另一边，名字却没变。写死 Seat_L 就会哪天突然坐到副驾。
## 所以左右一律**从方向盘位置推**：轮心在哪一侧，驾驶位就在哪一侧。
##
## **眼点用资产作者量好的**：assets/vehicles/interior_camera.json 里逐车给了
## 驾驶位眼点（由 `make vehicles` 从 ../reNFS-assets 复制过来），
## 那是对着各车参考渲染校过的，比「按座椅靠背推」准。
## JSON 里没有的车才退回推算值。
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
## 前排座椅零件：Interior_Seat_<L|R>_<Cushion|Backrest>。
## L / R 只是标签，驾驶位按方向盘那一侧挑（见 _seat_part）。
const SEAT_PREFIX := "Interior_Seat_"
const SEAT_TAGS := ["L", "R"]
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
## GLB 场景根（找表盘中心等参照物用）
var _root: Node3D
## 驾驶位在车辆的哪一侧（方向盘轮心 x 的符号：-1 = 车辆左侧 = 左舵，+1 = 右侧 = 右舵）
var _driver_side := -1.0
## 驾驶位座椅的横向位置（车辆局部 x），门禁拿它核对「眼点跟方向盘同侧」
var _driver_seat_x := 0.0
## 车 id：用来查 interior_camera.json 里资产作者量好的机位
var _car_id := ""


## 从车模里把车内动态件找出来。
##
## body：session 的 body_mi（BodyModel 节点，它的子节点才是 GLB 场景根）。
## rpm_full：转速表满量程（车的 max_rpm）。
## speed_full：速度表满量程（car_specs 的 gauge_speed_full，按各车实测极速）。
## car_id：车 id（gt1 / 996 / …）。给了就用 interior_camera.json 里
##         资产作者量好的眼点，没给才退回按座椅靠背推算。
static func build(body: Node3D, rpm_full: float = 8000.0, speed_full: float = SPEEDO_FULL,
		car_id: String = "") -> CarInterior:
	var ci := CarInterior.new()
	ci._rpm_full = maxf(rpm_full, 1.0)
	ci._speed_full = maxf(speed_full, 1.0)
	ci._car_id = car_id
	if body == null:
		return ci
	var root := _glb_root(body)
	if root == null:
		return ci
	ci._root = root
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


## 第 i 个指针当前指的钟表角（驾驶员视角：0° = 12 点，顺时针为正）。
##
## 门禁用它核对「表针指到哪」—— 996 / F40 / GT1 的仪表被仪表罩实体挡住，
## 眼睛看不清，只能靠数字验。
func needle_clock(index: int) -> float:
	if index < 0 or index >= _needles.size():
		return -1.0
	var e: Dictionary = _needles[index]
	var n := e["node"] as Node3D
	if n == null:
		return -1.0
	return _clock_of(e["center"], e["normal"], e["tip"], n.transform)


## 第 i 个指针是速度表还是转速表（"speed" / "rpm"），没有就返回空串。
func needle_kind(index: int) -> String:
	if index < 0 or index >= _needles.size():
		return ""
	return str(_needles[index]["kind"])


## 驾驶位座椅的横向位置（车辆局部 x）。
## 门禁拿它跟方向盘轮心比，核对「眼点和方向盘在同一侧」——
## 资产把车从右舵改成左舵时，这条断言才会发现眼点坐反了。
func driver_seat_x() -> float:
	return _driver_seat_x


## 驾驶侧（-1 = 车辆左侧 = 左舵，+1 = 右侧 = 右舵）。
func driver_side() -> float:
	return _driver_side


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
		_add_needle(root, _generic_needles[0], "speed")
		_add_needle(root, _generic_needles[1], "rpm")


## 回调：名字里带 _Needle 的就是仪表指针。
func _on_needle_node(n: Node3D) -> void:
	var name := str(n.name)
	if not name.contains("_Needle"):
		return
	if name.contains("Speedo"):
		_add_needle(_root, n, "speed")
	elif name.contains("Tach"):
		_add_needle(_root, n, "rpm")
	else:
		# 没名字的（GT1 的 Interior_Gauge_1 / 2）先攒着，按表盘直径分。
		_generic_needles.append(n)


## 记下一个指针：连同它的原始姿态和**原始指向**一起存。
##
## zero 是指针在模型里摆放的钟表角（驾驶员视角，0° = 12 点，顺时针为正）：
## 之后每帧按「规范零点 + 扫过量」反算要转多少，不受模型原始摆法影响。
##
## 方向取**针尖**（离表盘中心最远的顶点）—— 见 _needle_clock。
## center 是表盘中心（根坐标），normal 是表盘法线（根坐标），
## 指针要**绕中心、沿法线**转，见 _rotate_needle。
func _add_needle(root: Node3D, n: Node3D, kind: String) -> void:
	var center := _dial_center(root, str(n.name).rsplit("_", true, 1)[0])
	var tip := _needle_tip(n, center)
	_needles.append({
		"node": n,
		"kind": kind,
		"basis": n.transform.basis,
		"origin": n.transform.origin,
		"center": center,
		"normal": _dial_normal(n, tip, n.transform.basis),
		"tip": tip,
		"zero": _needle_clock(center, n, n.transform.basis, tip),
	})


## 针尖顶点（指针网格里离表盘中心最远的那个）的**节点局部坐标**。
##
## 指针是一根长条，节点原点落在长条中间 —— 针尖针尾到原点一样远，
## 按「离原点最远」挑会挑到针尾还是针尖全看顶点顺序（实测 996 / F40 挑到针尾，
## 速度表整个反 180°）。按**表盘中心**挑就没有歧义。
static func _needle_tip(node: Node3D, center_root: Vector3) -> Vector3:
	var mi := node as MeshInstance3D
	if mi == null or mi.mesh == null:
		return Vector3.ZERO
	var center := CarModel.FACING * center_root
	var veh := Transform3D(CarModel.FACING * node.transform.basis, CarModel.FACING * node.transform.origin)
	var best := Vector3.ZERO
	var best_d := -1.0
	for si in mi.mesh.get_surface_count():
		var arrays := mi.mesh.surface_get_arrays(si)
		var verts = arrays[Mesh.ARRAY_VERTEX]
		if verts == null:
			continue
		for v in (verts as PackedVector3Array):
			var d := (veh * v - center).length()
			if d > best_d:
				best_d = d
				best = v
	return best


## 表盘直径大的排前面（用来把没名字的指针认成速度表 / 转速表）。
func _compare_gauge_size(a: Node3D, b: Node3D) -> bool:
	return _gauge_diameter(a) > _gauge_diameter(b)


## 表盘中心（**根坐标**，即 GLB 场景根的坐标系）：取表盘面
## （Interior_Gauge_*_Face）的**网格包围盒中心**。
##
## 不能直接用 Face 节点的位置 —— 桑塔纳把圆柱体的位置烘进了网格里，
## 节点位置是 (0,0,0)；996 / F40 / GT1 又是用节点矩阵摆的。
## 包围盒中心两种都对：它就是那个圆盘的中心。
## 表盘面比针尖针尾离中心远得多（996：针尖 30 mm、针尾 5 mm），
## 拿它当基准挑针尖没有歧义。
static func _dial_center(root: Node3D, prefix: String) -> Vector3:
	var face := _find(root, prefix + "_Face") as MeshInstance3D
	if face == null or face.mesh == null:
		return Vector3.ZERO
	return face.transform.basis * face.mesh.get_aabb().get_center() + face.transform.origin


## 表盘法线（**根坐标**）。
##
## 五车的表盘都是 frame_matrix(origin, n, x_hint=(1,0,0)) 建的 ——
## 表盘平面里**一定含车身的左右轴**（x_hint 就是它），法线既 ⟂ 车身左右轴
## 也 ⟂ 指针轴线。所以 法线 = 车身左右轴 × 指针轴线，精确、不用估。
##
## 顺带说明为什么不能绕「车身前进轴」转：表盘是斜着装的（996 / F40 的表盘
## 法线比正后方高 16°），绕前进轴转针尖会飘出表盘平面，读数能偏 60°。
static func _dial_normal(node: Node3D, tip_local: Vector3, basis: Basis) -> Vector3:
	var veh := CarModel.FACING * basis
	var axis := (veh * tip_local)
	if axis.length_squared() < 1e-8:
		return Vector3(0.0, 0.0, 1.0)
	axis = axis.normalized()
	# 车身左右轴（车辆坐标）+X = 右
	var n := Vector3(1.0, 0.0, 0.0).cross(axis)
	if n.length_squared() < 1e-8:
		return Vector3(0.0, 0.0, 1.0)
	n = n.normalized()
	# 表盘朝着驾驶员：法线跟车尾方向（+Z）同号
	if n.z < 0.0:
		n = -n
	return CarModel.FACING * n  # 根坐标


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
##
## **绕表盘中心、沿表盘法线转**：
##   绕节点原点转 —— 节点原点落在指针长条中间，离表盘中心差半根针长
##   （996 的针尖在中心外 30 mm、节点原点只在外 13 mm），针尖画出来的圆心
##   不在表盘中心上：从模型原始摆法转到规范零点这一下（要转 170°）正好把
##   针尖从表盘中心扫过去，针尖落到反面，速度表整个反过来指。
##   绕车身前进轴转 —— 表盘是斜着装的（法线比正后方高 16°），针尖会飘出
##   表盘平面，读数能偏 60°。
##
## 转 −φ（不是 +φ）：表盘法线指向驾驶员，绕它顺时针转在驾驶员视角里
## 是**逆时针**，所以要让钟表角（顺时针为正）变大得往反方向转。
func _rotate_needle(entry: Dictionary, target_clock: float) -> void:
	var needle: Node3D = entry["node"]
	var b: Basis = entry["basis"]
	var o: Vector3 = entry["origin"]
	var c: Vector3 = entry["center"]
	var n: Vector3 = entry["normal"]
	if c == Vector3.ZERO:
		c = o  # 没有表盘面就退回节点原点
	if n.length_squared() < 1e-8:
		n = Vector3(0.0, 0.0, 1.0)
	var phi := deg_to_rad(target_clock - float(entry["zero"]))
	var about := Transform3D(Basis.IDENTITY, c) \
		* Transform3D(Basis(n, -phi), Vector3.ZERO) \
		* Transform3D(Basis.IDENTITY, -c)
	needle.transform = about * Transform3D(b, o)


## 指针在表盘平面里的钟表角（驾驶员视角：0° = 12 点，顺时针为正）。
##
## 量角在**表盘平面**里量，不是在车身 XY 平面里量：表盘是斜着装的
## （996 / F40 的表盘法线比正后方高 16°），量错平面读数会差十几度。
## 表盘平面的两个基准轴：
##   e12 = 表盘 12 点方向 = 车身「上」在表盘平面里的投影；
##   e3  = 表盘 3 点方向 = 车身「右」在表盘平面里的投影。
static func _needle_clock(center_root: Vector3, node: Node3D, basis: Basis,
		tip_local: Vector3) -> float:
	return _clock_of(center_root, _dial_normal(node, tip_local, basis), tip_local,
		Transform3D(basis, node.transform.origin))


## 按表盘平面量某个针尖当前指的钟表角。
static func _clock_of(center_root: Vector3, normal_root: Vector3, tip_local: Vector3,
		xf: Transform3D) -> float:
	var center := CarModel.FACING * center_root
	var veh := Transform3D(CarModel.FACING * xf.basis, CarModel.FACING * xf.origin)
	var dir := veh * tip_local - center
	if dir.length_squared() < 1e-8:
		return -1.0
	var n := CarModel.FACING * normal_root
	var e12 := Vector3.UP - n * Vector3.UP.dot(n)
	var e3 := Vector3.RIGHT - n * Vector3.RIGHT.dot(n)
	if e12.length_squared() < 1e-8 or e3.length_squared() < 1e-8:
		return -1.0
	e12 = e12.normalized()
	e3 = e3.normalized()
	return fmod(rad_to_deg(atan2(dir.dot(e3), dir.dot(e12))) + 360.0, 360.0)


# ---------------------------------------------------------------- 眼点

func _compute_eye(root: Node3D) -> void:
	var wheel := _vehicle_point(_rim) if _rim != null else Vector3.ZERO
	# 驾驶侧 = 方向盘那一侧。资产从右舵改左舵时，座椅跟着搬了家、名字没变，
	# 所以左右只能从方向盘推。
	_driver_side = signf(wheel.x)
	if is_zero_approx(_driver_side):
		_driver_side = -1.0
	var cushion := _seat_part(root, "Cushion")
	var backrest := _seat_part(root, "Backrest")
	var eye_x := wheel.x
	if cushion != null:
		eye_x = _vehicle_point(cushion).x
	_driver_seat_x = eye_x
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
	# 资产作者量好的机位**优先**：interior_camera.json 里的眼点是逐车对着
	# 参考渲染（各车 renders/05_interior_driver_view.png）校过的，
	# 比「按座椅靠背推」准得多。JSON 里没这台车才用推算值。
	var spec := InteriorCamera.spec(_car_id)
	if not spec.is_empty():
		_eye = spec["eye"]


## 车内机位（车辆局部坐标 + 取景角度），给相机用。
##
## eye 是**资产作者量好的**眼点（interior_camera.json），没有就退回按座椅推算的。
## 俯角 / 偏航 / FOV 只在 InteriorCamera.USE_JSON_ANGLES 打开时才带上，
## 否则相机沿用视角表里写死的值（look_down 5°、FOV 74°）——
## JSON 那组角度是给资产参考渲染用的，照搬进来驾驶视野会窄到看不见路。
func cockpit_spec() -> Dictionary:
	var out := {"eye": _eye}
	var spec := InteriorCamera.spec(_car_id)
	if InteriorCamera.USE_JSON_ANGLES and not spec.is_empty():
		out["pitch"] = spec["pitch"]
		out["yaw"] = spec["yaw"]
		out["fov"] = spec["fov"]
	return out


## 驾驶位那一侧的座椅零件（按零件名后缀取 Cushion / Backrest）。
##
## 车模里前排座椅叫 Interior_Seat_L_* / Interior_Seat_R_*，但 L / R 只是**标签**：
## 资产改成左舵时，方向盘连同座椅搬到了另一边，名字没变。
## 所以这里按**方向盘那一侧**（车辆局部 x 的符号相同）挑座椅，
## 同侧有多个就取横向最靠近中线（|x| 最小）的那个。
func _seat_part(root: Node3D, suffix: String) -> Node3D:
	var best: Node3D = null
	var best_d := INF
	for tag: String in SEAT_TAGS:
		var n := _find(root, "%s%s_%s" % [SEAT_PREFIX, tag, suffix])
		if n == null:
			continue
		var x := _vehicle_point(n).x
		if not is_zero_approx(x) and signf(x) != _driver_side:
			continue
		var d := absf(x)
		if d < best_d:
			best_d = d
			best = n
	return best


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
