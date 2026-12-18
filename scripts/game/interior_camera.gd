class_name InteriorCamera
extends RefCounted
## 车内相机机位表 —— 数据源是资产仓库的 assets/vehicles/interior_camera.json。
##
## 这份 JSON 是**资产作者在 Blender 里量出来的**：逐车给出眼点、俯角、偏航、
## FOV，还附了对应的参考渲染（各车 renders/05_interior_driver_view.png）。
## 游戏侧不把它抄成 GDScript 常量，而是**直接读同一份文件** ——
## `make vehicles` 会把它复制进 assets/vehicles/，资产改了机位这边跟着变，
## 不会像抄过去的常量那样悄悄过期。
##
## 坐标系（**两套，别搞混**）：
##   JSON 里是 **Blender 车体系**：+X = 车左、−Y = 车头、+Z = 上，
##   原点在车长中点的地面上。
##   游戏里是**车辆局部坐标**：x = 右、y = 上、z = 后（车头 −Z）。
##   换算：vehicle = (−x_b, z_b, y_b)。
##
## 偏航的符号也换算过了：JSON 的 yaw_deg_about_z 是「绕 +Z 转 −Y 前进轴，
## 正 = 往车左（+X）看」；换到游戏里正好是 Basis(Vector3.UP, yaw) ——
## 正角把视线从 −Z 转向 −X（车左），符号**不用取反**。
##
## 车的对应关系也不写死：JSON 里的键是**资产目录名**（911_gt1 / 996_turbo /
## tesla_model_y …），游戏里的车 id 是短的（gt1 / 996 / model_y …），
## 两边按 **asset_dir** 对上（见 _asset_dir）。

## 机位表文件（由 `make vehicles` 从 ../reNFS-assets 复制过来）
const FILE := "res://assets/vehicles/interior_camera.json"
## JSON 的 schema 名：认这个才用，防止读到别的文件
const SCHEMA := "renfs.interior_camera"

## 车内视角的**俯角 / 偏航 / FOV** 要不要照搬 JSON？
##
## 默认 false。JSON 里这三个值是**给资产参考渲染用的取景**
## （垂直 FOV 43.78°、俯角 16~21°，算下来地平线压在画面最上沿、
## 整屏几乎全是仪表台）—— 照搬进游戏，驾驶视野会窄到看不见路。
##
## **眼点（eye）不受这个开关影响**：那个是纯机位数据（眼睛在哪儿），
## 逐车对着参考渲染校过的，本来就该照搬。
##
## 想改成照搬角度：把这个常量翻成 true 即可（俯角、偏航、FOV 一起生效）。
const USE_JSON_ANGLES := false

## 整张表（车 id → 机位），带缓存。
static var _table: Dictionary = {}
static var _loaded := false


## 读整张表（带缓存）。键是**游戏里的车 id**：gt1 / 996 / f40 / model_y / santana。
## 返回的是**内部字典，别改** —— 要改用 spec() 拿副本。
static func table() -> Dictionary:
	if _loaded:
		return _table
	_loaded = true
	_table = {}
	if not FileAccess.file_exists(FILE):
		push_warning("InteriorCamera: 找不到 %s，车内机位退回按座椅推算（跑一次 make vehicles）" % FILE)
		return _table
	var f := FileAccess.open(FILE, FileAccess.READ)
	if f == null:
		return _table
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("InteriorCamera: %s 不是 JSON 对象" % FILE)
		return _table
	if str(parsed.get("schema", "")) != SCHEMA:
		push_warning("InteriorCamera: %s 的 schema 是 %s，不是 %s" % [
			FILE, str(parsed.get("schema", "")), SCHEMA])
		return _table
	var vehicles = parsed.get("vehicles", {})
	if typeof(vehicles) != TYPE_DICTIONARY:
		return _table
	# JSON 里的键是**资产目录名**（911_gt1 / 996_turbo / tesla_model_y …），
	# 游戏里的车 id 是短的（gt1 / 996 / model_y …），两套名字对不上。
	# 所以先按 asset_dir 建索引，再用 CarSpecs 里的 GLB 路径反查目录名对上 ——
	# 资产挪目录时两边一起变，不用维护第二张映射表。
	var by_dir := {}
	for k: String in (vehicles as Dictionary).keys():
		var v = (vehicles as Dictionary)[k]
		if typeof(v) != TYPE_DICTIONARY:
			continue
		by_dir[_last_segment(str((v as Dictionary).get("asset_dir", "")))] = v
	for cid: String in CarSpecs.CAR_ORDER:
		var v = by_dir.get(_asset_dir(cid), null)
		if typeof(v) != TYPE_DICTIONARY:
			continue
		var cam = (v as Dictionary).get("camera", {})
		if typeof(cam) != TYPE_DICTIONARY:
			continue
		var raw = (cam as Dictionary).get("eye", [])
		if typeof(raw) != TYPE_ARRAY:
			continue
		var arr := raw as Array
		if arr.size() < 3:
			continue
		_table[cid] = {
			# 车辆局部坐标（换算后），相机直接用这个
			"eye": to_vehicle(arr),
			# 原始的 Blender 车体系坐标：门禁拿它独立验一遍换算方向
			"eye_blender": Vector3(float(arr[0]), float(arr[1]), float(arr[2])),
			# 视线俯角（度，向下为正）
			"pitch": float((cam as Dictionary).get("pitch_down_deg", 0.0)),
			# 视线偏航（度，向车左为正）
			"yaw": float((cam as Dictionary).get("yaw_deg_about_z", 0.0)),
			# 垂直 FOV（度）
			"fov": float((cam as Dictionary).get("vertical_fov_deg", 0.0)),
			# 车名（调试用）
			"name": str((v as Dictionary).get("display_name", cid)),
		}
	return _table


## 这台车在资产仓库里的目录名（911_gt1 / 996_turbo / …）。
##
## 从 CarSpecs 的 GLB 路径反查：res://assets/vehicles/<目录>/exports/<file>.glb
## → <目录>。JSON 里每辆车都写了同一个 asset_dir（assets/vehicles/<目录>），
## 取最后一段就两边对上了。
static func _asset_dir(car_id: String) -> String:
	var spec = CarSpecs.CARS.get(car_id, {})
	if typeof(spec) != TYPE_DICTIONARY:
		return ""
	var parts := str((spec as Dictionary).get("glb", "")).split("/")
	for i in range(parts.size()):
		if parts[i] == "vehicles" and i + 1 < parts.size():
			return parts[i + 1]
	return ""


## 路径的最后一段（assets/vehicles/911_gt1 → 911_gt1）。
static func _last_segment(path: String) -> String:
	var parts := path.split("/")
	if parts.is_empty():
		return ""
	return parts[parts.size() - 1]


## 某辆车的车内机位；JSON 里没有就返回空字典。
##
## 返回的字典可能有的键：
##   eye          眼点（车辆局部坐标）
##   eye_blender  原始的 Blender 坐标（门禁验换算用）
##   pitch / yaw / fov   取景角度
static func spec(car_id: String) -> Dictionary:
	var t := table()
	if not t.has(car_id):
		return {}
	return (t[car_id] as Dictionary).duplicate()


## JSON 里有没有这台车。门禁用：五车都得有，缺一辆就报。
static func has(car_id: String) -> bool:
	return table().has(car_id)


## Blender 车体系 → 车辆局部坐标。
##
##   车体系：+X = 车左、−Y = 车头、+Z = 上
##   车辆系：x = 右、y = 上、z = 后（车头 −Z）
##
## 所以 vehicle = (−x_b, z_b, y_b)。
##
## 拿 GT1 验：眼点 (0.31, −0.058, 0.95) → (−0.31, 0.95, −0.058)，
## 也就是「车左侧 0.31 m、离地 0.95 m、在车长中点略靠前」—— 跟左舵对得上。
## 数组不够三个数就返回零向量（调用方要先检查长度）。
static func to_vehicle(p: Array) -> Vector3:
	if p.size() < 3:
		return Vector3.ZERO
	return Vector3(-float(p[0]), float(p[2]), float(p[1]))
