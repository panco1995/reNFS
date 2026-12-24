class_name CarModel
extends RefCounted
## 车模加载：直接把 source/vehicles 建模导出的 GLB 场景装进游戏。
##
## GLB 里保留了完整的零件树（车身 / 玻璃 / 灯组 / 内饰 / 轮组×4 …，每个零件
## 都是带语义名字的 MeshInstance3D）。后续做转向灯、刹车灯、卡钳、车门这些
## 细节时，直接按节点名 get_node 即可。
##
## 加载时只做四件事，不改模型本身：
## 1. 朝向：glTF 是 +Z 车头、+Y 向上；Godot 车辆前进方向是 -Z，给模型套一层
##    Y 轴 180° 的 wrapper（车体几何、零件名、层级都不动）。
## 2. 轮组：把 4 个 `Wheel_xx_Root` 子树从车身里拆出来，各自包一层居中节点交给
##    物理轮 / 预览摆位；`Wheel_xx_BrakeCaliper` 移到车身下，跟着轮子转的时候
##    卡钳不动（模型文档里的「卡钳陷阱」）。
## 3. 车漆：名字以 `Paint_` 开头的材质给每个实例复制一份并记下来，换色只改这份
##    副本的 albedo_color —— 材质资源在实例之间是共享的，直接改会把别的车也染了。
##    同时记下每份副本复制时的原始 albedo_color（"paint_originals"），供「原厂配色」
##    方案还原 GLB 车模自带的车漆色（apply_paint 的 {"factory": true}）。
## 4. 清漆层：Godot 的 glTF 导入器不带 KHR_materials_clearcoat，这里读 GLB 的
##    JSON 块把原值补回材质（玻璃 / 镀铬 / 碳纤维 / 灯罩 / 卡钳）。

const WHEEL_TAGS := ["FL", "FR", "RL", "RR"]
## 车头 +Z（glTF / Godot 导入后）→ 车头 -Z（Godot 车辆前进方向）
const FACING := Basis(Vector3.UP, PI)
const PAINT_PREFIX := "Paint_"


## 读一份车模。返回：
## {
##   "body": Node3D,                 # 车身根节点（已套 180° 朝向，原点在地面中心，不含轮组）
##   "wheels": Array[{ name, axle, center, radius, width, node }],
##   "bounds": AABB,                 # 车体（不含轮组）包围盒，车身根节点局部坐标
##   "paint_materials": Array[StandardMaterial3D],
##   "paint_originals": Array[Color],   # 与 paint_materials 一一对应的 GLB 原厂车漆色
##   "path": String,
## }
## 失败返回空字典。
static func build(glb_path: String) -> Dictionary:
	if not ResourceLoader.exists(glb_path):
		push_error("CarModel: missing %s" % glb_path)
		return {}
	var packed := load(glb_path) as PackedScene
	return build_from_packed(glb_path, packed)


## 用已经加载好的 PackedScene 建车模（预览异步加载用：线程里先 load 好
## PackedScene，主线程只做 instantiate / 拆轮 / 上漆，不阻塞界面）。
static func build_from_packed(glb_path: String, packed: PackedScene) -> Dictionary:
	if packed == null:
		push_error("CarModel: cannot load %s" % glb_path)
		return {}
	var scene_root := packed.instantiate() as Node3D
	if scene_root == null:
		push_error("CarModel: %s root is not Node3D" % glb_path)
		return {}

	var body := Node3D.new()
	body.name = "BodyModel"
	body.rotation.y = PI
	body.add_child(scene_root)

	var wheels: Array = []
	for tag in WHEEL_TAGS:
		var wroot := scene_root.get_node_or_null("Wheel_%s_Root" % tag) as Node3D
		if wroot == null:
			push_error("CarModel: %s missing Wheel_%s_Root" % [glb_path, tag])
			body.free()
			return {}
		var info := _extract_wheel(scene_root, wroot, tag)
		wheels.append(info)

	var bounds := _body_bounds(scene_root)
	var paint_materials: Array = []
	var paint_originals: Array = []
	_collect_paint_materials(body, paint_materials, paint_originals)
	_restore_clearcoat(body, glb_path)

	return {
		"body": body,
		"wheels": wheels,
		"bounds": bounds,
		"paint_materials": paint_materials,
		"paint_originals": paint_originals,
		"path": glb_path,
	}


static func _clear_owner(node: Node) -> void:
	node.owner = null
	for c in node.get_children():
		_clear_owner(c)


## 从车身上拆一个轮组：卡钳留在车身，其余挂到居中的轮组节点。
static func _extract_wheel(scene_root: Node3D, wroot: Node3D, tag: String) -> Dictionary:
	# 轮组轴心在 glTF 坐标系里的位置 → 车体朝向修正后在车辆局部坐标里的位置。
	var center: Vector3 = FACING * wroot.position

	# 卡钳不随轮子转：把它按原世界位姿挪到车身（scene_root）下。
	var caliper := wroot.get_node_or_null("Wheel_%s_BrakeCaliper" % tag) as Node3D
	if caliper != null:
		var keep_xf: Transform3D = wroot.transform * caliper.transform
		wroot.remove_child(caliper)
		_clear_owner(caliper)
		caliper.transform = keep_xf
		scene_root.add_child(caliper)

	# 半径 / 胎宽取轮胎网格（轮组局部坐标：轴 = X，上 = Y）。
	var radius := 0.33
	var width := 0.25
	var tire := wroot.get_node_or_null("Wheel_%s_Tire" % tag) as MeshInstance3D
	if tire != null and tire.mesh != null:
		var tb: AABB = tire.transform * tire.mesh.get_aabb()
		radius = maxf(tb.size.y, tb.size.z) * 0.5
		width = tb.size.x
	else:
		var merged := _subtree_aabb(wroot, Transform3D.IDENTITY)
		radius = maxf(merged.size.y, merged.size.z) * 0.5
		width = merged.size.x

	# 轮组名的 L/R 按 Godot 车辆坐标系重排（车头 -Z 时司机左侧是 -X）：
	# 资产里的标签是给建模人看的，跟车辆坐标的左右未必对得上
	# （车模 2026-12-18 之前五车是右舵，FL 标签落在司机右侧），
	# 直接拿标签喂给 GEVP 会让 front_track_width 变成负数、阿克曼符号反掉。
	# 所以左右按轮心的实际 x 判，资产改成左舵也不用改这里。
	var is_front := tag.begins_with("F")
	var side := "L" if center.x < 0.0 else "R"

	scene_root.remove_child(wroot)
	_clear_owner(wroot)
	# 轮组子件的局部变换里带着 -center 的平移（网格顶点是整车绝对坐标），
	# 把轮组套上 Y 轴 180°、位置归零后，轮子正好以轮心为原点、朝向与车身一致。
	wroot.transform = Transform3D(FACING, Vector3.ZERO)
	var holder := Node3D.new()
	holder.name = "Wheel_" + ("F" if is_front else "R") + side
	holder.add_child(wroot)

	return {
		"name": ("F" if is_front else "R") + side,
		"axle": "front" if is_front else "rear",
		"center": center,
		"radius": radius,
		"width": width,
		"node": holder,
	}


## 子树的包围盒（相对 parent 坐标系）。
static func _subtree_aabb(node: Node, xf: Transform3D) -> AABB:
	var out := AABB()
	var first := true
	for c in node.get_children():
		if not (c is Node3D):
			continue
		var child_xf: Transform3D = xf * (c as Node3D).transform
		if c is MeshInstance3D and (c as MeshInstance3D).mesh != null:
			var bb: AABB = child_xf * (c as MeshInstance3D).mesh.get_aabb()
			if first:
				out = bb
				first = false
			else:
				out = out.merge(bb)
		var sub := _subtree_aabb(c, child_xf)
		if sub.size != Vector3.ZERO:
			if first:
				out = sub
				first = false
			else:
				out = out.merge(sub)
	return out


static func _body_bounds(scene_root: Node3D) -> AABB:
	return _subtree_aabb(scene_root, Transform3D.IDENTITY)


## 把 GLB 里的清漆层（KHR_materials_clearcoat）补回导入后的材质。
##
## Godot 的 glTF 导入器**不带**这个扩展：实测五辆车共 50 多个材质在 GLB 里
## 写了清漆（碳纤维尾翼 1/0.25、车窗玻璃 1/0.01、灯罩 0.6、卡钳 0.9、
## 内饰皮 0.1 …），导进来全是 clearcoat_enabled = false —— 除了车漆
## （Paint_ 前缀，CarModel 另外补了 Coat 1.0 / 0.02）。少了这层清漆，
## 玻璃、镀铬、碳纤维就没有那层「漆面上再刷一层透明胶」的高光。
##
## 直接读 GLB 的 JSON 块拿原值，不手抄表 —— 资产改了这里自动跟上。
static func _restore_clearcoat(node: Node, glb_path: String) -> void:
	var coats := _glb_clearcoat(glb_path)
	if coats.is_empty():
		return
	_restore_clearcoat_walk(node, coats, {})


## 递归把清漆层写到材质上。
##
## GLB 的 JSON 只读一次（以前每个节点都重新读 / 重新解析整份 GLB，一台车
## 要 1 秒多，选车换车时整个界面都卡住）；`seen` 再按材质实例去重 —— 同一
## 份材质被几十个 MeshInstance3D 共用，重复设 clearcoat 会反复触发材质重建。
static func _restore_clearcoat_walk(node: Node, coats: Dictionary, seen: Dictionary) -> void:
	for c in node.get_children():
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			if mi.mesh != null:
				for s in mi.mesh.get_surface_count():
					var mat := mi.mesh.surface_get_material(s)
					if not (mat is StandardMaterial3D):
						continue
					var std := mat as StandardMaterial3D
					var id := std.get_instance_id()
					if seen.has(id):
						continue
					seen[id] = true
					var v: Vector2 = coats.get(std.resource_name, Vector2.ZERO)
					if v == Vector2.ZERO:
						continue
					std.clearcoat_enabled = true
					std.clearcoat = v.x
					std.clearcoat_roughness = v.y
		_restore_clearcoat_walk(c, coats, seen)


## 读 GLB 里的 JSON 块，返回 { 材质名: Vector2(清漆强度, 清漆粗糙度) }。
##
## GLB 容器：12 字节头，第 0 个 chunk 是 JSON（长度在 12~16，类型在 16~20）。
static func _glb_clearcoat(glb_path: String) -> Dictionary:
	var out := {}
	var f := FileAccess.open(glb_path, FileAccess.READ)
	if f == null:
		return out
	var head := f.get_buffer(20)
	if head.size() < 20:
		f.close()
		return out
	var json_len := head.decode_u32(12)
	var chunk_type := head.slice(16, 20).get_string_from_ascii()
	if chunk_type != "JSON":
		f.close()
		return out
	var text := f.get_buffer(json_len).get_string_from_utf8()
	f.close()
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return out
	var mats: Array = (parsed as Dictionary).get("materials", [])
	for m in mats:
		if typeof(m) != TYPE_DICTIONARY:
			continue
		var mat := m as Dictionary
		var exts: Dictionary = mat.get("extensions", {})
		var cc: Dictionary = exts.get("KHR_materials_clearcoat", {})
		if cc.is_empty():
			continue
		var name := str(mat.get("name", ""))
		if name == "":
			continue
		out[name] = Vector2(float(cc.get("clearcoatFactor", 1.0)),
			float(cc.get("clearcoatRoughnessFactor", 0.0)))
	return out


## 车身里名字以 Paint_ 开头的材质：每个实例复制一份并收进 out，
## 同时把复制时的原始 albedo_color 按相同顺序收进 originals（GLB 原厂车漆色）。
## 只覆盖车身里的 mesh（轮组里没有车漆）。
static func _collect_paint_materials(node: Node, out: Array, originals: Array) -> void:
	for c in node.get_children():
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			if mi.mesh == null:
				continue
			for s in mi.mesh.get_surface_count():
				var mat := mi.mesh.surface_get_material(s)
				if mat == null or not mat.resource_name.begins_with(PAINT_PREFIX):
					continue
				# 同名车漆可能被多个零件共用（车身 / 车顶 / 后视镜 / 尾翼），
				# 用 resource_name 去重，整辆车共用一份副本。
				var dup: StandardMaterial3D = null
				for m in out:
					if (m as StandardMaterial3D).resource_name == mat.resource_name:
						dup = m as StandardMaterial3D
						break
				if dup == null:
					dup = _duplicate_paint_material(mat as StandardMaterial3D)
					if dup == null:
						continue
					out.append(dup)
					originals.append(dup.albedo_color)
				mi.set_surface_override_material(s, dup)
		_collect_paint_materials(c, out, originals)


static func _duplicate_paint_material(src: StandardMaterial3D) -> StandardMaterial3D:
	if src == null:
		return null
	var dup := src.duplicate() as StandardMaterial3D
	if dup == null:
		return null
	# glTF 导入时清漆层没带进来；按资产文档给车漆补上清漆（Coat 1.0 / 0.02）。
	if not dup.clearcoat_enabled:
		dup.clearcoat_enabled = true
		dup.clearcoat = 1.0
		dup.clearcoat_roughness = 0.02
	return dup


## 换车漆：改所有涂装材质副本的 albedo_color，其它材质（尾灯、玻璃、轮毂）不动。
##
## params 两种写法：
##   {"color": Color}     —— 套一个固定配色方案
##   {"factory": true}    —— 还原 GLB 车模自带的原厂车漆色（每车不同，来自 paint_originals）
static func apply_paint(model: Dictionary, params: Dictionary) -> void:
	if model.is_empty():
		return
	var mats: Array = model.get("paint_materials", [])
	if bool(params.get("factory", false)):
		var originals: Array = model.get("paint_originals", [])
		for i in mats.size():
			var mat := mats[i] as StandardMaterial3D
			if mat == null or i >= originals.size():
				continue
			var oc: Color = originals[i]
			mat.albedo_color = Color(oc.r, oc.g, oc.b, 1.0)
		return
	var color: Color = params.get("color", Color(1, 1, 1, 1))
	for m in mats:
		var mat := m as StandardMaterial3D
		if mat != null:
			mat.albedo_color = Color(color.r, color.g, color.b, 1.0)


static func paint_material(model: Dictionary) -> StandardMaterial3D:
	for m in model.get("paint_materials", []):
		var mat := m as StandardMaterial3D
		if mat != null:
			return mat
	return null


## 原厂车漆色（取第一份 Paint_ 材质复制时记下的颜色）—— 选车页「原厂配色」色块用。
static func paint_original_color(model: Dictionary) -> Color:
	var originals: Array = model.get("paint_originals", [])
	if not originals.is_empty():
		var c: Color = originals[0]
		return Color(c.r, c.g, c.b, 1.0)
	var mat := paint_material(model)
	if mat != null:
		return mat.albedo_color
	return Color(1.0, 1.0, 1.0, 1.0)
