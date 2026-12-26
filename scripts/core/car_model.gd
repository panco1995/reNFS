class_name CarModel
extends RefCounted
## 车模加载：直接把 source/vehicles 建模导出的 GLB 场景装进游戏。
##
## GLB 里保留了完整的零件树（车身 / 玻璃 / 灯组 / 内饰 / 轮组×4 …，每个零件
## 都是带语义名字的 MeshInstance3D）。后续做转向灯、刹车灯、卡钳、车门这些
## 细节时，直接按节点名 get_node 即可。
##
## 加载时做这几件事，不改模型文件本身：
## 1. 朝向：glTF 是 +Z 车头、+Y 向上；Godot 车辆前进方向是 -Z，给模型套一层
##    Y 轴 180° 的 wrapper（车体几何、零件名、层级都不动）。
## 2. 轮组：把 4 个 `Wheel_xx_Root` 子树从车身里拆出来，各自包一层居中节点交给
##    物理轮 / 预览摆位；`Wheel_xx_BrakeCaliper` 移到车身下，跟着轮子转的时候
##    卡钳不动（模型文档里的「卡钳陷阱」）。
## 3. 车漆：名字以 `Paint_` 开头的材质给每个实例复制一份并记下来，换色只改这份
##    副本的 albedo_color —— 材质资源在实例之间是共享的，直接改会把别的车也染了。
##    同时记下每份副本复制时的原始 albedo_color（"paint_originals"），供「原厂配色」
##    方案还原 GLB 车模自带的车漆色（apply_paint 的 {"factory": true}）。
##    复制时顺手补漆面细节（_apply_paint_finish）：所有车漆都带 flake 颗粒 +
##    清漆橙皮纹，纯色漆的金属度抬到 SOLID_PAINT_METALLIC 接住环境反射。
## 4. 清漆层：Godot 的 glTF 导入器不带 KHR_materials_clearcoat，这里读 GLB 的
##    JSON 块把原值补回材质（玻璃 / 镀铬 / 碳纤维 / 灯罩 / 卡钳）。
## 5. 背面剔除：只有 Blender 侧验过是「封闭流形 + 绕序一致 + 法线朝外」的材质
##    （generated/car_solid_materials.json，make solids）才关背面剔除；薄片 /
##    透明件保持双面。见 _apply_cull。
## 6. 材质细节（_apply_material_look）：Blender 侧的程序化噪声在导出时被压平，
##    这里按材质名在运行时补——碳纤维织纹、车窗 / 灯罩折射 shader、非车漆材质的
##    表面噪声（SURFACE_NOISE：轮胎 / 刹车盘 / 塑料 / 皮革 / 绒面 / 拉丝金属）。
## 7. 合并：按材质把零件并成少量 MeshInstance3D（灯组按灯光通道 × 左右、
##    轮组每轮一份、内饰单独一份），上屏节点 286 → ~89、draw call 降 5 倍多。
##    粒度约束见 _merge_scene（很多功能按节点名取件）。
## 8. 渲染层：车模（含轮组）放独占的 CAR_RENDER_LAYER（2），跟车的 ReflectionProbe
##    用 cull_mask 排除这一层 —— 探针不会把车自己拍进反射里（见 RaceSession
##    _build_car_probe）。地图 / 场景仍在 layer 1。

const WHEEL_TAGS := ["FL", "FR", "RL", "RR"]
## 车头 +Z（glTF / Godot 导入后）→ 车头 -Z（Godot 车辆前进方向）
const FACING := Basis(Vector3.UP, PI)
const PAINT_PREFIX := "Paint_"
## 车模独占的渲染层（第 2 层，位值 2）。跟车的 ReflectionProbe 用 cull_mask
## 把这一层排掉：探针在车中间拍 6 面立方体图，不排掉的话会把车自己拍进去，
## 车漆 / 镀铬反过来映出车身内壳（脏）。地图与场景保持默认的 layer 1。
const CAR_RENDER_LAYER := 2


## 把一棵子树里的所有渲染实例挪到车模独占层（CarModel 建完车 / RaceSession
## 挂上驾驶员之后各调一次）。灯光、阴影、相机裁剪都不受影响（它们的 mask 默认全开）。
static func set_render_layer(node: Node) -> void:
	if node is VisualInstance3D:
		(node as VisualInstance3D).layers = 1 << (CAR_RENDER_LAYER - 1)
	for c in node.get_children():
		set_render_layer(c)


## 读一份车模。返回：
## {
##   "body": Node3D,                 # 车身根节点（已套 180° 朝向，原点在地面中心，不含轮组）
##   "wheels": Array[{ name, axle, center, radius, width, node }],
##   "bounds": AABB,                 # 车体（不含轮组）包围盒，车身根节点局部坐标
##   "paint_materials": Array[StandardMaterial3D],
##   "paint_originals": Array[Color],   # 与 paint_materials 一一对应的 GLB 原厂车漆色
##   "interior_meshes": Array[Node3D],  # 内饰网格（合并后的内饰节点 + 保持独立的那些），
##                                      # 座舱视角外可以整组处理（阴影已关）
##   "doors": Dictionary,               # 车门铰链空物体 { "L": Node3D, "R": Node3D }，
##                                      # 只有带独立车门零件的车才有（F40）；开门动画见 car_doors.gd
##   "path": String,
## }
##
## car_id：灯光通道映射（CarLights.CAR_MAP）按车不同，灯组合并要用它分通道；
## 传空串时灯组不合并（其余照常合并）—— 只是少省一点 draw call，功能不变。
## 失败返回空字典。
static func build(glb_path: String, car_id: String = "") -> Dictionary:
	if not ResourceLoader.exists(glb_path):
		push_error("CarModel: missing %s" % glb_path)
		return {}
	var packed := load(glb_path) as PackedScene
	return build_from_packed(glb_path, packed, car_id)


## 用已经加载好的 PackedScene 建车模（预览异步加载用：线程里先 load 好
## PackedScene，主线程只做 instantiate / 拆轮 / 上漆，不阻塞界面）。
static func build_from_packed(glb_path: String, packed: PackedScene, car_id: String = "") -> Dictionary:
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
	var wroots: Array = []
	for tag in WHEEL_TAGS:
		var wroot := scene_root.get_node_or_null("Wheel_%s_Root" % tag) as Node3D
		if wroot == null:
			push_error("CarModel: %s missing Wheel_%s_Root" % [glb_path, tag])
			body.free()
			return {}
		var info := _extract_wheel(scene_root, wroot, tag)
		wheels.append(info)
		wroots.append(wroot)

	var bounds := _body_bounds(scene_root)
	## 清漆与背面剔除都在合并**之前**做：它们改的是材质资源，合并后的网格
	## 用的是同一批材质对象，顺序改到后面也行但这里改一次覆盖所有源节点。
	_restore_clearcoat(body, glb_path)
	_apply_material_look(scene_root, car_id)
	_apply_surface_noise_look(scene_root, wheels)
	_apply_cull(scene_root)
	## 排气尾管位置要在合并车身**之前**量：合并后所有静态零件并成一个节点，名字就没了
	var exhaust_tips := _collect_exhaust_tips(scene_root, body)
	var interior_meshes := _merge_scene(scene_root, car_id)
	for wroot in wroots:
		_merge_wheel(wroot as Node3D)

	var paint_materials: Array = []
	var paint_originals: Array = []
	_collect_paint_materials(body, paint_materials, paint_originals)

	## 渲染层：车身 + 四个轮组都挪到车模独占层（跟车的反射探针按层排除车自己）。
	set_render_layer(body)
	for w in wheels:
		set_render_layer((w as Dictionary)["node"] as Node)

	return {
		"body": body,
		"wheels": wheels,
		"bounds": bounds,
		"paint_materials": paint_materials,
		"paint_originals": paint_originals,
		"interior_meshes": interior_meshes,
		"exhaust_tips": exhaust_tips,
		"doors": _collect_doors(scene_root),
		"path": glb_path,
	}


static func _clear_owner(node: Node) -> void:
	node.owner = null
	for c in node.get_children():
		_clear_owner(c)


## 排气尾管中心（车辆局部坐标，车头 -Z）：名字以 `Exhaust` 开头且带 `Tip` 的零件
## （GT1 是 `Exhaust_Tip_L/R`，996 / F40 是 `Exhaust_L/R_Tip`，Santana 的 `Exhaust_Tip` 和
## `Exhaust_Tip_Bore` 是同一根尾管的内外两截，按 0.15 m 去重）。
## Model Y 是电车、没有排气节点 → 空数组。
## 合并车身前收，给 ExhaustFx 挂尾气 / 回火发射器用。
static func _collect_exhaust_tips(scene_root: Node3D, body: Node3D) -> Array:
	var out: Array = []
	var stack: Array = [scene_root]
	while not stack.is_empty():
		var node := stack.pop_back() as Node
		for c in node.get_children():
			stack.append(c)
			if not (c is MeshInstance3D):
				continue
			var mi := c as MeshInstance3D
			var nm := String(mi.name)
			if mi.mesh == null or not nm.begins_with("Exhaust") or not nm.contains("Tip"):
				continue
			var xf := Transform3D.IDENTITY
			var cur: Node = mi
			while cur != null and cur != scene_root:
				if cur is Node3D:
					xf = (cur as Node3D).transform * xf
				cur = cur.get_parent()
			var center: Vector3 = body.transform * (xf * mi.mesh.get_aabb().get_center())
			var dup := false
			for p in out:
				if (p as Vector3).distance_to(center) < 0.15:
					dup = true
					break
			if not dup:
				out.append(center)
	return out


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


## 车门铰链空物体（Door_L_Hinge / Door_R_Hinge，挂在场景根下）。只有带独立
## 车门零件的车（F40）才有；其余车返回空字典，CarDoors.build 得到空壳。
static func _collect_doors(scene_root: Node3D) -> Dictionary:
	var out := {}
	for tag in ["L", "R"]:
		var hinge := scene_root.get_node_or_null("Door_%s_Hinge" % tag) as Node3D
		if hinge != null:
			out[tag] = hinge
	return out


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


# ---------------------------------------------------------------- 背面剔除

## 封闭实体材质名单（tools/measure_vehicle_solidity.py 在 Blender 里用 bmesh 逐个
## 网格验过：焊接 UV 接缝后仍是封闭流形、绕序一致、有向体积为正）。名单是生成的，
## 不手抄 —— 资产改了重跑 `make solids` 即可。
const SOLID_MATERIALS_FILE := "res://generated/car_solid_materials.json"
static var _solid_materials := PackedStringArray()
static var _solid_loaded := false


static func _load_solid_materials() -> void:
	if _solid_loaded:
		return
	_solid_loaded = true
	if not FileAccess.file_exists(SOLID_MATERIALS_FILE):
		push_warning("CarModel: %s missing, backface culling stays off (run: make solids)" % SOLID_MATERIALS_FILE)
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(SOLID_MATERIALS_FILE))
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	for m in (parsed as Dictionary).get("solid_materials", []):
		_solid_materials.append(str(m))


## 只有「封闭实体 + 不透明」的材质才关背面剔除（CULL_BACK）。
##
## 五辆车的 GLB 里**所有**材质都是 doubleSided → 导入后 cull_mode 全是
## CULL_DISABLED（实测 GT1 35/35、ModelY 28/28）。车身铁皮、轮毂、轮胎、镀铬、
## 刹车这些闭合实体本来只需要正面，双面白白多画一倍填充（阴影 pass 也一样）。
## 薄片 / 单面件（玻璃、灯罩、格栅网、表盘贴片、后视镜片…）反过来的话背面一
## 看不见就是破洞，所以默认双面，只给名单里的材质关。
static func _apply_cull(root: Node) -> void:
	_load_solid_materials()
	_apply_cull_walk(root, {})


static func _apply_cull_walk(node: Node, seen: Dictionary) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var mi := node as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if mat == null:
				continue
			var id := mat.get_instance_id()
			if seen.has(id):
				continue
			seen[id] = true
			var solid: bool = mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED \
					and _solid_materials.has(mat.resource_name)
			mat.cull_mode = BaseMaterial3D.CULL_BACK if solid else BaseMaterial3D.CULL_DISABLED
	for c in node.get_children():
		_apply_cull_walk(c, seen)


# ---------------------------------------------------------------- 合并

## 合并时**保持独立**的零件：有代码按名字取件 / 每帧要动。
## - Body_Shell：车漆门禁按名找它，验表面 0 是 Paint_ 材质（tools/test_paint.gd）
## - Interior_SteeringWheel* / Interior_Steering_Column：方向盘绕转向柱转（car_interior.gd）
## - Interior_Gauge*_Face / _Needle：表盘中心 / 直径 / 针尖（car_interior.gd）
## - Interior_Seat_[LR]_Cushion / _Backrest：驾驶位眼点（car_interior.gd）
static func _keep_separate(node_name: String) -> bool:
	if node_name == "Body_Shell":
		return true
	if node_name.begins_with("Interior_SteeringWheel") or node_name.begins_with("Interior_Steering_Column"):
		return true
	if node_name.begins_with("Interior_Seat_"):
		var rest := node_name.substr("Interior_Seat_".length())
		for tag in ["L", "R"]:
			if rest == tag + "_Cushion" or rest == tag + "_Backrest":
				return true
	if node_name.contains("Gauge") and (node_name.ends_with("_Face") or node_name.ends_with("_Needle")):
		return true
	return false


## 把车身里共用同一材质的零件合并成少量 MeshInstance3D（每个节点按材质分 surface）。
##
## 为什么：GLB 保留的是建模零件树 —— 五辆车 220~308 个 MeshInstance3D，每个
## 只有 1 个 surface、全部投阴影。实机（atoll + GT1 静止）量到车本身占 **~865
## 个 draw call**（全帧 1372 的 63%），三角形却只有 20 万：瓶颈是节点数不是面数。
##
## 合并粒度（**不能随便合** —— 灯组 / 方向盘 / 指针 / 座椅 / 车轮都有代码按
## 名字取件，见 _keep_separate 与 car_lights.gd / car_interior.gd）：
##   - 静态车身（"static"）、内饰（"interior"）各整成 1 个节点，按材质分 surface
##   - 灯组按 (灯光通道集合 + 左右) 各 1 个节点（"lamp|roles|side"），节点名沿用
##     组里最短的源名字：灯光系统按名字通配认通道（CarLights.control_roles），
##     同组名字等价；左右必须在组里分开 —— 合了左边就不闪，前照灯也摆不出
##     左右两盏 SpotLight（CarLights 按节点几何中心判左右、摆灯）
##   - 轮组在每个 Wheel_xx_Root 下各自合并（四个轮独立旋转），见 _merge_wheel
##   - cast_shadow：内饰和灯组关阴影（座舱里的阴影看不见，灯组是小件），
##     静态车身与轮组照旧投阴影
##
## 返回内饰节点数组（合并后的内饰节点 + 保持独立的那些）。
static func _merge_scene(scene_root: Node3D, car_id: String) -> Array:
	var groups := {}
	var interior_out: Array = []
	_collect_merge_groups(scene_root, Transform3D.IDENTITY, car_id, groups, interior_out)
	for key: String in groups:
		var g: Dictionary = groups[key]
		var merged := _build_merged_node(g)
		if merged == null:
			continue
		var kind := key.split("|")[0]
		merged.name = _merged_node_name(key, g)
		merged.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if kind == "static" \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		## 先删源节点再挂合并节点：灯组合并节点的名字沿用源名字，源还在树上时
		## 同名 add_child 会被 Godot 改成 @MeshInstance3D@N，灯光系统就认不出来了。
		for e in g["entries"]:
			var mi := e["mi"] as MeshInstance3D
			mi.get_parent().remove_child(mi)
			mi.free()
		scene_root.add_child(merged)
		if kind == "interior":
			interior_out.append(merged)
	return interior_out


static func _collect_merge_groups(node: Node, xf: Transform3D, car_id: String,
		groups: Dictionary, interior_out: Array, keep: bool = false) -> void:
	for c in node.get_children():
		if not (c is Node3D):
			_collect_merge_groups(c, xf, car_id, groups, interior_out, keep)
			continue
		var n3 := c as Node3D
		var nm := str(n3.name)
		## 轮组子树在 _merge_wheel 里各自合并（四个轮独立旋转）
		if nm.begins_with("Wheel_") and nm.ends_with("_Root"):
			continue
		## 车门子树（Door_xx_Hinge 下的门板 / 把手 / 门缝曲线）整棵保持独立：
		## 开门动画是绕铰链空物体转，并进静态车身就转不动了（见 car_doors.gd）
		var child_keep := keep or (nm.begins_with("Door_") and nm.ends_with("_Hinge"))
		var cxf := xf * n3.transform
		if c is MeshInstance3D and (c as MeshInstance3D).mesh != null:
			var mi := c as MeshInstance3D
			if child_keep or _keep_separate(nm):
				if nm.begins_with("Interior_"):
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					interior_out.append(mi)
				continue
			## 不知道是哪辆车（car_id 为空）时分不清灯光通道，但灯组绝不能并进
			## 静态车身 —— 名字没了灯光系统就找不到灯。留在外面，各是一节点。
			if car_id == "" and CarLights.is_lamp_node(nm):
				continue
			var center: Vector3 = cxf * mi.mesh.get_aabb().get_center()
			var key := _merge_group_key(car_id, nm, center)
			var g: Dictionary = groups.get(key, {"entries": [], "names": []})
			(g["entries"] as Array).append({"mi": mi, "xf": cxf})
			(g["names"] as Array).append(nm)
			groups[key] = g
		_collect_merge_groups(c, cxf, car_id, groups, interior_out, child_keep)


## 一个零件该进哪个合并组（见 _merge_scene 的粒度说明）。
## center 是节点几何中心在场景根坐标系里的位置（判左右用）。
static func _merge_group_key(car_id: String, node_name: String, center: Vector3) -> String:
	var roles := ""
	if car_id != "":
		roles = CarLights.control_roles(car_id, node_name)
	if roles != "":
		var toks := roles.split(",")
		var side := ""
		if toks.has("headlight") or toks.has("indicator"):
			## 车体在场景根里只做了 Y 轴 180° 旋转，车辆局部 x = -场景 x
			side = "L" if -center.x < 0.0 else "R"
		return "lamp|%s|%s" % [roles, side]
	if node_name.begins_with("Interior_"):
		return "interior"
	return "static"


## 合并节点的名字：灯组沿用组里最短的源名字（要能被 CAR_MAP 的通配模式命中，
## 同一组里所有名字命中的通道集合相同，所以取哪个都行）；其余用固定名字。
static func _merged_node_name(key: String, g: Dictionary) -> String:
	var kind := key.split("|")[0]
	if kind == "interior":
		return "Interior_Merged"
	if kind == "static":
		return "Body_Static_Merged"
	var best := ""
	for n in g["names"]:
		var s := str(n)
		if best == "" or s.length() < best.length() or (s.length() == best.length() and s < best):
			best = s
	return best


## 把一个合并组的源网格并成一个 ArrayMesh（每个材质一个 surface）。
## SurfaceTool.append_from 是 C++ 实现（带节点变换），比自己遍历顶点快得多。
static func _build_merged_node(g: Dictionary) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	var tools := {}   # 材质 instance_id -> SurfaceTool
	var mats: Array = []
	for e in g["entries"]:
		var mi := e["mi"] as MeshInstance3D
		var xf := e["xf"] as Transform3D
		var src := mi.mesh
		for s in src.get_surface_count():
			var mat := mi.get_active_material(s)
			if mat == null:
				continue
			var id := mat.get_instance_id()
			var st: SurfaceTool = tools.get(id)
			if st == null:
				st = SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				tools[id] = st
				mats.append(mat)
			st.append_from(src, s, xf)
	if mats.is_empty():
		return null
	for mat in mats:
		var st: SurfaceTool = tools[(mat as Material).get_instance_id()]
		st.set_material(mat)
		st.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	var merged := MeshInstance3D.new()
	merged.mesh = mesh
	return merged


## 轮组：`Wheel_xx_Root` 下的零件按材质合成一个节点（挂在原来的 Root 下，
## 四个轮各自独立旋转 / 上下跳动；轮子要转，所以四个轮不能并成一个）。
static func _merge_wheel(wroot: Node3D) -> void:
	var entries: Array = []
	_collect_wheel_entries(wroot, Transform3D.IDENTITY, entries)
	if entries.size() <= 1:
		return
	var merged := _build_merged_node({"entries": entries, "names": [wroot.name]})
	if merged == null:
		return
	merged.name = str(wroot.name) + "_Merged"
	wroot.add_child(merged)
	for e in entries:
		var mi := e["mi"] as MeshInstance3D
		mi.get_parent().remove_child(mi)
		mi.free()


static func _collect_wheel_entries(node: Node, xf: Transform3D, entries: Array) -> void:
	for c in node.get_children():
		if not (c is Node3D):
			continue
		var n3 := c as Node3D
		var cxf := xf * n3.transform
		if c is MeshInstance3D and (c as MeshInstance3D).mesh != null:
			entries.append({"mi": c as MeshInstance3D, "xf": cxf})
		_collect_wheel_entries(c, cxf, entries)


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
## 结果按路径缓存：一份 GLB 的 JSON 块 ~250 KB，解析一次实测 5.3 ms（主线程
## build 路径，换车 / 开赛都会走到），而解析结果只跟文件内容有关。
static var _clearcoat_cache := {}

static func _glb_clearcoat(glb_path: String) -> Dictionary:
	if _clearcoat_cache.has(glb_path):
		return _clearcoat_cache[glb_path]
	var out := _parse_glb_clearcoat(glb_path)
	_clearcoat_cache[glb_path] = out
	return out


static func _parse_glb_clearcoat(glb_path: String) -> Dictionary:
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
	_apply_paint_finish(dup)
	return dup


# ---------------------------------------------------------------- 材质细节
#
# GLB 里没有贴图，材质只有纯标量：金属漆（996 metallic 0.80 / ModelY 0.72 /
# Santana 0.45）没有 flake、碳纤维只有一坨深色、玻璃的 KHR_materials_specular
# 1.6~1.7 在 StandardMaterial3D 里没有对应项（引擎没有 ior）。这里按材质名 /
# 材质参数在运行时补程序化贴图与近似 —— 车模 GLB 保持无贴图（跟地图的
# 「写实化留到 Godot 侧」同一约定）。
#
# 贴图全部用**物体空间三平面**（uv1_triplanar，uv1_world_triplanar = false）：
# 世界空间三平面会让花纹在车开动时「在车身上游过去」，物体空间才贴在车上。

## 碳纤维织纹：每张贴图 8×8 格（2×2 斜纹周期 4 格，8 格正好两个周期、可无缝平铺）
const WEAVE_CELLS := 8
## 一张织纹贴图覆盖多少米（8 格 ~14 cm，每格 ~1.8 cm —— 真碳纤纱宽是 5~8 mm，
## 但那个尺寸在 5 m 外的追尾视角会被 mipmap 吃掉，放大到 1.8 cm 才看得出纹路）
const WEAVE_TILE := 0.14
## 金属漆 / 纯色漆的分界（GLB 里 metallic 低于它按纯色漆处理）
const METALLIC_PAINT_MIN := 0.3
## 纯色漆运行时抬到的金属度：漫反射收一点（亮色漆不再一片死平）、又能接住
## 清漆层的环境反射。不改 albedo_color（换色门禁按颜色比对）。
const SOLID_PAINT_METALLIC := 0.20
## 车漆贴图（flake + 橙皮纹）一张覆盖多少米
const PAINT_TILE := 0.16
const PAINT_TEX_SIZE := 256

static var _paint_tex := {}
static var _weave_tex := {}
## 非车漆材质的表面噪声贴图缓存：类别 → { rough, normal }
static var _surface_tex := {}


## 材质细节入口：车窗折射 shader + 玻璃镜面近似 + 碳纤维织纹 + 车牌号码贴图
## （车漆在 _duplicate_paint_material；表面噪声在 _apply_surface_noise_look，
## 要连轮组子树一起走）。在合并之前改（合并后的网格引用同一批材质 / 覆盖材质）。
static func _apply_material_look(root: Node, car_id: String = "") -> void:
	_apply_glass_shader(root)
	_apply_lens_shader(root)
	_apply_glass_specular(root)
	_apply_carbon_weave_walk(root, {})
	_apply_plate_texture(root, car_id)


## 非车漆表面噪声（轮胎 / 刹车盘 / 塑料 / 皮革 / 绒面 / 拉丝金属）。
##
## 轮组在 build_from_packed 里已经被 _extract_wheel 从 scene_root 摘走了，所以
## 这里要把 scene_root 和四个轮组各走一遍（共用一份 seen，避免同一份材质被
## 重复设贴图触发多次材质重建）。
static func _apply_surface_noise_look(root: Node, wheels: Array) -> void:
	var seen := {}
	_apply_surface_noise_walk(root, seen)
	for w in wheels:
		_apply_surface_noise_walk((w as Dictionary)["node"] as Node, seen)


## 车牌：GLB 里 `Plate_Base` 只是 440×140 mm 白板（UV 由导出脚本铺满 0..1），
## 这里换成 CarPlate 生成的车牌号贴图材质（`CarSpecs.CARS[car].plate`）。
static func _apply_plate_texture(root: Node, car_id: String) -> void:
	var plate_mat := CarPlate.material_for(car_id)
	_apply_plate_texture_walk(root, plate_mat)


static func _apply_plate_texture_walk(node: Node, plate_mat: StandardMaterial3D) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var mi := node as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if mat == null or mat.resource_name != CarPlate.PLATE_MATERIAL:
				continue
			mi.set_surface_override_material(s, plate_mat)
	for c in node.get_children():
		_apply_plate_texture_walk(c, plate_mat)


# ---------------------------------------------------------------- 车窗折射
#
# 车窗（Glass_Windscreen / Glass_Tinted_Auto）换成 scripts/game/car_glass.gdshader：
# GLB 的 KHR_materials_transmission / ior 在 StandardMaterial3D 上没有对应项，原来
# 只能 alpha BLEND —— 没有折射，反射还被 alpha 削掉。灯罩（Headlight_ClearLens /
# Indicator_Amber）走下面的 car_lens.gdshader：CarLights 对 ShaderMaterial 读 /
# 写 emission_color / emission_energy 两个 uniform（不再硬性要求 StandardMaterial3D）。

const GLASS_SHADER_FILE := "res://scripts/game/car_glass.gdshader"
const GLASS_MATERIALS := ["Glass_Windscreen", "Glass_Tinted_Auto"]
static var _glass_shader: Shader
static var _glass_mats := {}   # 源材质 instance_id → ShaderMaterial（五车共用同一份 shader）


static func _apply_glass_shader(root: Node) -> void:
	if _glass_shader == null:
		_glass_shader = load(GLASS_SHADER_FILE) as Shader
		if _glass_shader == null:
			push_warning("CarModel: %s missing, car glass stays alpha-blended" % GLASS_SHADER_FILE)
			return
	_apply_glass_shader_walk(root)


static func _apply_glass_shader_walk(node: Node) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var mi := node as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s) as StandardMaterial3D
			if mat == null or not GLASS_MATERIALS.has(mat.resource_name):
				continue
			var id := mat.get_instance_id()
			var sm: ShaderMaterial = _glass_mats.get(id)
			if sm == null:
				sm = _make_glass_material(mat)
				_glass_mats[id] = sm
			mi.set_surface_override_material(s, sm)
	for c in node.get_children():
		_apply_glass_shader_walk(c)


## 从 GLB 原材质（alpha / 颜色 / 粗糙度 / specular）造车窗 ShaderMaterial。
## 参数照搬原值：透射率 = 1 - alpha，粗糙度与 specular 维持原样（仍是引擎 PBR 反射）。
static func _make_glass_material(src: StandardMaterial3D) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = _glass_shader
	sm.resource_name = src.resource_name
	sm.set_shader_parameter("tint", src.albedo_color)
	sm.set_shader_parameter("opacity", src.albedo_color.a)
	sm.set_shader_parameter("roughness", maxf(src.roughness, 0.02))
	sm.set_shader_parameter("specular", src.metallic_specular)
	return sm


# ---------------------------------------------------------------- 灯罩透光
#
# 灯罩（Headlight_ClearLens / Indicator_Amber）在 GLB 里是 alpha BLEND 的乳白罩
# + KHR_materials_transmission —— Godot 只剩半透明罩，后面的镀铬反光碗 / 投影灯芯
# 被糊成白雾（GT1 前灯在选车页就是两个蓝白气球）。换成 car_lens.gdshader：屏幕
# 纹理折射看穿罩子 + 菲涅尔反光，emission 由 CarLights 通过 uniform 控制。

const LENS_SHADER_FILE := "res://scripts/game/car_lens.gdshader"
## 走灯罩 shader 的材质名。车窗不在此列（走 car_glass.gdshader）。
const LENS_MATERIALS := ["Headlight_ClearLens", "Indicator_Amber"]
## 罩子「不透明度」：透明灯罩 0.15（背后反光碗 / 灯芯要看得清），
## 琥珀罩 0.45（染色更重，灯泡只有一点透出来）。
const LENS_OPACITY := {"Headlight_ClearLens": 0.15, "Indicator_Amber": 0.45}
## 透镜折射偏移（屏幕 UV）：罩子比车玻璃厚、鼓得多，比车窗的 0.008 给大一倍多。
const LENS_REFRACT := 0.020
## 罩子本体漫反射权重：透明罩几乎为 0（透过去看反光碗）；琥珀罩留 0.35，熄灯时
## 仍然是一块琥珀色灯罩而不是黑块。
const LENS_ALBEDO := {"Headlight_ClearLens": 0.03, "Indicator_Amber": 0.35}
static var _lens_shader: Shader
static var _lens_mats := {}   # 源材质 instance_id → ShaderMaterial（五车共用同一份 shader）


static func _apply_lens_shader(root: Node) -> void:
	if _lens_shader == null:
		_lens_shader = load(LENS_SHADER_FILE) as Shader
		if _lens_shader == null:
			push_warning("CarModel: %s missing, lamp lenses stay alpha-blended" % LENS_SHADER_FILE)
			return
	_apply_lens_shader_walk(root)


static func _apply_lens_shader_walk(node: Node) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var mi := node as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s) as StandardMaterial3D
			if mat == null or not LENS_MATERIALS.has(mat.resource_name):
				continue
			var id := mat.get_instance_id()
			var sm: ShaderMaterial = _lens_mats.get(id)
			if sm == null:
				sm = _make_lens_material(mat)
				_lens_mats[id] = sm
			mi.set_surface_override_material(s, sm)
	for c in node.get_children():
		_apply_lens_shader_walk(c)


## 从 GLB 灯罩原材质造 ShaderMaterial：本色 / 粗糙度照搬 GLB，不透明度按材质名给
## （LENS_OPACITY），emission 初始 0（灭）—— 等 CarLights 按灯组状态点亮。
static func _make_lens_material(src: StandardMaterial3D) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = _lens_shader
	sm.resource_name = src.resource_name
	sm.set_shader_parameter("tint", src.albedo_color)
	sm.set_shader_parameter("opacity", float(LENS_OPACITY.get(src.resource_name, 0.15)))
	sm.set_shader_parameter("roughness", maxf(src.roughness, 0.01))
	sm.set_shader_parameter("specular", 1.0)
	sm.set_shader_parameter("refract", LENS_REFRACT)
	sm.set_shader_parameter("albedo_scale", float(LENS_ALBEDO.get(src.resource_name, 0.03)))
	sm.set_shader_parameter("emission_color", Vector3(1.0, 1.0, 1.0))
	sm.set_shader_parameter("emission_energy", 0.0)
	sm.set_shader_parameter("emission_scale", src.albedo_color.a)
	return sm


static func _apply_carbon_weave_walk(node: Node, seen: Dictionary) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var mi := node as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s) as StandardMaterial3D
			if mat == null:
				continue
			if mat.resource_name != "Carbon_Weave" and mat.resource_name != "Carbon_Matte":
				continue
			var id := mat.get_instance_id()
			if seen.has(id):
				continue
			seen[id] = true
			_apply_carbon_weave(mat)
	for c in node.get_children():
		_apply_carbon_weave_walk(c, seen)


## 透明材质的镜面近似（兜底：车窗与灯罩都已换成上面的两个折射 shader，五车
## GLB 里剩下的透明 StandardMaterial3D 已经没有；将来若加新的透明件还会走这里）：
## GLB 的 specularColorFactor 1.6~1.7 在 Godot 里没有 ior 可设，能调的是
## metallic_specular（0..1，默认 0.5）—— 拉到 1 让天空反射更亮一点。
static func _apply_glass_specular(root: Node) -> void:
	var seen := {}
	_apply_glass_specular_walk(root, seen)


static func _apply_glass_specular_walk(node: Node, seen: Dictionary) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var mi := node as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if mat == null or mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
				continue
			var id := mat.get_instance_id()
			if seen.has(id):
				continue
			seen[id] = true
			mat.metallic_specular = 1.0
	for c in node.get_children():
		_apply_glass_specular_walk(c, seen)


## 碳纤维织纹（`Carbon_Weave` 亮面 / `Carbon_Matte` 哑光）：albedo 明暗 +
## roughness + 法线都带织纹；基色比 GLB 原值稍微提亮一点（原来 0.01 左右，
## 黑到看不出花纹），哑光的那份法线弱一点。
static func _apply_carbon_weave(mat: StandardMaterial3D) -> void:
	if _weave_tex.is_empty():
		_weave_tex = _make_weave_textures()
	var matte: bool = mat.resource_name == "Carbon_Matte"
	var base := 0.040 if matte else 0.055
	mat.albedo_color = Color(base, base * 1.05, base * 1.12, mat.albedo_color.a)
	mat.albedo_texture = _weave_tex.albedo
	mat.roughness_texture = _weave_tex.rough
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GRAYSCALE
	mat.normal_enabled = true
	mat.normal_texture = _weave_tex.normal
	mat.normal_scale = 0.6 if matte else 0.9
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = false
	mat.uv1_scale = Vector3.ONE / WEAVE_TILE
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC


## 车漆漆面（_duplicate_paint_material 里调）：所有车漆都有 flake 细颗粒 +
## 清漆橙皮纹（见 _make_paint_textures）；纯色漆（metallic < METALLIC_PAINT_MIN）
## 另外把金属度抬到 SOLID_PAINT_METALLIC、粗糙度收进 0.22~0.30 —— 原来纯色漆
## （GT1 0.06 / F40 0.15）没有任何纹理、漫反射又吃满，在游戏里就是一片平色。
static func _apply_paint_finish(mat: StandardMaterial3D) -> void:
	var metal: bool = mat.metallic >= METALLIC_PAINT_MIN
	if not metal:
		mat.metallic = maxf(mat.metallic, SOLID_PAINT_METALLIC)
		mat.roughness = clampf(mat.roughness, 0.22, 0.30)
	var key := "metal" if metal else "solid"
	if not _paint_tex.has(key):
		_paint_tex[key] = _make_paint_textures(metal)
	var tex: Dictionary = _paint_tex[key]
	mat.roughness_texture = tex.rough
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GRAYSCALE
	mat.normal_enabled = true
	mat.normal_texture = tex.normal
	mat.normal_scale = 0.28 if metal else 0.20
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = false
	mat.uv1_scale = Vector3.ONE / PAINT_TILE
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC


## 车漆的两张程序化贴图（全车 / 五车共享，金属 / 纯色各一份）：
##   - normal：橙皮纹（低频，波长 ~PAINT_TILE/2.4）+ 颗粒（高频，~PAINT_TILE/5）
##     叠在同一个高度场里转成法线 —— 清漆 1.0 / 0.02 反射的是这层微微起伏的
##     面，反射边缘不再像没贴膜的 CG 球那么完美；
##   - roughness：颗粒噪声 → roughness 乘 1±amp（金属漆 ±0.10，纯色漆 ±0.04）。
## 纯色漆颗粒弱（flake_amp 0.20）、橙皮纹占比大；金属漆反过来（flake_amp 0.55）。
## 颗粒波长别做太小（<2 cm）：追尾视角 4~6 m 时一像素 ~4 mm，高频法线会
## aliasing 成网格状花纹（实测 11 次/tile 在车尾翼子板上就是一片蚂蚁纹）。
static func _make_paint_textures(metal: bool) -> Dictionary:
	const S := PAINT_TEX_SIZE
	var peel := FastNoiseLite.new()
	peel.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	peel.seed = 8321 if metal else 8322
	peel.frequency = 1.0
	peel.fractal_type = FastNoiseLite.FRACTAL_FBM
	peel.fractal_octaves = 2
	peel.fractal_gain = 0.4
	var flake := FastNoiseLite.new()
	flake.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	flake.seed = 8311 if metal else 8312
	flake.frequency = 1.0
	flake.fractal_type = FastNoiseLite.FRACTAL_FBM
	flake.fractal_octaves = 3
	flake.fractal_gain = 0.55
	var peel_amp := 0.70 if metal else 0.95
	var flake_amp := 0.55 if metal else 0.20
	var rough_amp := 0.10 if metal else 0.04
	var heights := PackedFloat32Array()
	heights.resize(S * S)
	var rough := Image.create(S, S, false, Image.FORMAT_RGB8)
	for y in S:
		var v := float(y) / float(S)
		for x in S:
			var u := float(x) / float(S)
			var pe := peel.get_noise_2d(u * 2.4, v * 2.4) * 0.5 + 0.5
			var fl := flake.get_noise_2d(u * 5.0, v * 5.0) * 0.5 + 0.5
			heights[y * S + x] = pe * peel_amp + fl * flake_amp
			var r := clampf(1.0 + (fl - 0.5) * 2.0 * rough_amp, 0.0, 2.0)
			rough.set_pixel(x, y, Color(r, r, r))
	rough.generate_mipmaps()
	return {
		"rough": ImageTexture.create_from_image(rough),
		"normal": _height_to_normal(heights, S, 1.0 if metal else 0.85),
	}


# ---------------------------------------------------------------- 非车漆表面噪声
#
# materials.py 里给轮胎 / 刹车盘 / 塑料 / 皮革 / Alcantara 都配了 noise→roughness
# 和 bump 节点，但 tools/export_vehicles.py 导出前要把程序化连线压平成标量
# （第 5 步），进 Godot 后这些材质只剩纯色 + 一个标量粗糙度：轮胎像光滑塑料、
# 刹车盘像平铁片、内饰黑成一块。这里按材质名补回来（跟地图 MapMaterials 的
# NOISE 表一个路子：程序化贴图 + 物体空间三平面）。

## 表面噪声类别：tile 平铺米数 / freq 噪声频率 / rough [lo, hi] roughness 乘倍率 /
## normal 法线强度（StandardMaterial3D.normal_scale）。法线贴图统一 bump 2.0。
const SURFACE_NOISE := {
	"rubber":  {"tile": 0.09, "freq": 5.0, "rough": [0.80, 1.22], "normal": 0.45, "seed": 9101},
	"disc":    {"tile": 0.14, "freq": 6.0, "rough": [0.80, 1.22], "normal": 0.20, "seed": 9102},
	"plastic": {"tile": 0.07, "freq": 7.0, "rough": [0.86, 1.14], "normal": 0.16, "seed": 9103},
	"leather": {"tile": 0.24, "freq": 6.0, "rough": [0.86, 1.12], "normal": 0.32, "seed": 9104},
	"fabric":  {"tile": 0.28, "freq": 8.0, "rough": [0.88, 1.14], "normal": 0.36, "seed": 9105},
	"brushed": {"tile": 0.20, "freq": 4.0, "rough": [0.88, 1.12], "normal": 0.10, "seed": 9106},
}

## 材质名 → 噪声类别（只列五车 GLB 里真实存在的材质名；没列的保持原样）。
const SURFACE_NOISE_MATERIALS := {
	"Tire_Rubber": "rubber",
	"Brake_Disc_Steel": "disc",
	"Brake_Hat": "brushed",
	"Trim_Black_Plastic": "plastic",
	"Underbody_Plastic_Dark": "plastic",
	"Intake_Dark": "plastic",
	"Interior_Plastic_Dark": "plastic",
	"Interior_Leather_Black": "leather",
	"Interior_Vinyl_Dark": "leather",
	"Interior_Alcantara_Charcoal": "fabric",
	"Interior_Fabric_Grey": "fabric",
	"Interior_Carpet": "fabric",
	"Aluminum_Satin": "brushed",
	"Metal_Dark": "brushed",
	"Rim_Silver": "brushed",
	"Rim_Steel_Painted": "brushed",
}


static func _apply_surface_noise_walk(node: Node, seen: Dictionary) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var mi := node as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s) as StandardMaterial3D
			if mat == null:
				continue
			var cls := str(SURFACE_NOISE_MATERIALS.get(mat.resource_name, ""))
			if cls == "":
				continue
			var id := mat.get_instance_id()
			if seen.has(id):
				continue
			seen[id] = true
			_apply_surface_noise(mat, cls)
	for c in node.get_children():
		_apply_surface_noise_walk(c, seen)


static func _apply_surface_noise(mat: StandardMaterial3D, cls: String) -> void:
	var cfg: Dictionary = SURFACE_NOISE[cls]
	if not _surface_tex.has(cls):
		var seed_value := int(cfg.seed)
		_surface_tex[cls] = {
			"rough": _ramp_noise_tex(seed_value, float(cfg.freq), 256, 3,
				float(cfg.rough[0]), float(cfg.rough[1])),
			"normal": _noise_tex(seed_value + 100, float(cfg.freq), 256, true, 2.0, 3),
		}
	var tex: Dictionary = _surface_tex[cls]
	mat.roughness_texture = tex.rough
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GRAYSCALE
	mat.normal_enabled = true
	mat.normal_texture = tex.normal
	mat.normal_scale = float(cfg.normal)
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = false
	mat.uv1_scale = Vector3.ONE / float(cfg.tile)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC


## 织纹贴图（albedo / roughness / normal）：2×2 斜纹 —— 经纬纱按 ((i+j) % 4) < 2
## 交替压在上面，每根纱在自己跨向的截面上是圆棱。三张图共用同一份高度场。
static func _make_weave_textures() -> Dictionary:
	const SIZE := 128
	var heights := PackedFloat32Array()
	heights.resize(SIZE * SIZE)
	var cell_px := float(SIZE) / float(WEAVE_CELLS)
	for y in SIZE:
		for x in SIZE:
			## 格子坐标 + 格内 0..1 坐标
			var gx := float(x) / cell_px
			var gy := float(y) / cell_px
			var ix := int(floor(gx))
			var iy := int(floor(gy))
			var u := gx - float(ix)
			var v := gy - float(iy)
			var warp := ((ix + iy) % 4) < 2   # 经纱压在上面
			## 圆棱：跨向 sin 弧，纵向微微倾斜（斜纹的走向感）
			var h := sin(PI * u) if warp else sin(PI * v)
			var lift := 0.15 if warp else 0.0
			heights[y * SIZE + x] = clampf(h * 0.85 + lift, 0.0, 1.0)
	var albedo := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	var rough := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	var normal := _height_to_normal(heights, SIZE, 2.2)
	for y in SIZE:
		for x in SIZE:
			var h := heights[y * SIZE + x]
			## albedo 0.62..1.45（乘在深色基色上）；roughness 0.55..1.30
			var a := lerpf(0.62, 1.45, h)
			albedo.set_pixel(x, y, Color(a, a, a))
			var r := lerpf(0.55, 1.30, 1.0 - h)
			rough.set_pixel(x, y, Color(r, r, r))
	albedo.generate_mipmaps()
	rough.generate_mipmaps()
	return {
		"albedo": ImageTexture.create_from_image(albedo),
		"rough": ImageTexture.create_from_image(rough),
		"normal": normal,
	}


## 高度场 → 法线贴图（切向空间，GL 约定：R 沿 +U、G 沿 +V）。
static func _height_to_normal(heights: PackedFloat32Array, size: int, strength: float) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			var hl := heights[y * size + ((x - 1 + size) % size)]
			var hr := heights[y * size + ((x + 1) % size)]
			var hu := heights[((y - 1 + size) % size) * size + x]
			var hd := heights[((y + 1) % size) * size + x]
			var n := Vector3((hl - hr) * strength, (hu - hd) * strength, 1.0).normalized()
			img.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## 灰度噪声贴图（建图方式跟 map_materials.gd 的噪声材质一致）。
static func _ramp_noise_tex(seed_value: int, frequency: float, size: int, octaves: int,
		lo: float, hi: float) -> NoiseTexture2D:
	var tex := _noise_tex(seed_value, frequency, size, false, 0.0, octaves)
	var g := Gradient.new()
	g.set_color(0, Color(lo, lo, lo))
	g.set_color(1, Color(hi, hi, hi))
	tex.color_ramp = g
	return tex


static func _noise_tex(seed_value: int, frequency: float, size: int, as_normal: bool,
		bump: float, octaves: int) -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = seed_value
	noise.frequency = frequency
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = octaves
	noise.fractal_gain = 0.5
	var tex := NoiseTexture2D.new()
	tex.width = size
	tex.height = size
	tex.seamless = true
	tex.generate_mipmaps = true
	tex.as_normal_map = as_normal
	tex.bump_strength = bump
	tex.noise = noise
	return tex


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
