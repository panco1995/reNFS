class_name TrackScenery
extends RefCounted
## 把赛道的布景装成 3D 节点 —— 道具（路灯、标牌、隔离墩、围挡）、建筑群的
## 房子、群系的植物。
##
## 一个模型用 **MultiMesh** 画：模型有几个网格部件就有几个 MultiMesh，几百盏
## 路灯只占几个 draw call。
##
## 碰撞是可选的。比赛要（车得撞得到路灯），地图编辑器不要（那儿没有车跑），
## 所以编辑器只要看得见的那部分。
##
## 编辑器和比赛走的是**同一套**代码 —— 编辑器里看到的布景就是比赛里跑出来的
## 那一份，不会两处各写一遍然后慢慢长歪。
##
## 模型是导入进来的场景：每个模型按路径打开一次，把它的网格部件和各自的
## 局部变换收进来，然后把场景关掉。部件是**缓存**的：编辑器每次重编译都要
## 重搭一遍布景，每次重新打开一百个模型太慢。

## 布景碰撞体所在的组。和 RaceSession.SCENERY_GROUP 是同一个组。
const SCENERY_GROUP := "Grass"


## path -> [{ mesh, xform }] —— 模型场景的网格部件和它们的局部变换
static var _parts_cache: Dictionary = {}
## path -> Mesh —— 模型场景的第一个网格（植物只画这一个部件）
static var _first_cache: Dictionary = {}


## 模型场景的网格部件，每个带上相对于根节点的局部变换。按路径缓存。
static func parts(path: String) -> Array:
	if _parts_cache.has(path):
		return _parts_cache[path]
	var out: Array = []
	var packed := load(path) as PackedScene
	if packed == null:
		push_warning("布景模型 \"%s\" 加载不了" % path)
		_parts_cache[path] = out
		return out
	var node := packed.instantiate()
	_mesh_parts(node, Transform3D.IDENTITY, out)
	node.queue_free()
	_parts_cache[path] = out
	return out


## 模型场景的第一个网格 —— 植物只用这一个部件。按路径缓存。
static func first_mesh(path: String) -> Mesh:
	if _first_cache.has(path):
		return _first_cache[path]
	var mesh: Mesh = null
	var packed := load(path) as PackedScene
	if packed == null:
		push_warning("植被模型 \"%s\" 加载不了" % path)
		_first_cache[path] = null
		return null
	var node := packed.instantiate()
	var mi := _find_mesh(node)
	if mi != null:
		mesh = mi.mesh
	node.queue_free()
	_first_cache[path] = mesh
	return mesh


## 把道具 / 建筑的实例装成节点：模型的一个部件一个 MultiMesh。
##
## with_collision = true 时还给每个实例配一个盒子碰撞（模型自己的包围盒，
## 转过 yaw 之后）—— 车撞得到。编辑器只要画面，不建碰撞。
static func build(instances: Dictionary, label: String, parent: Node,
		with_collision: bool = true) -> void:
	var body: StaticBody3D = null
	for path in instances.keys():
		var list: Array = instances[path]
		if list.is_empty():
			continue
		var model_parts := parts(str(path))
		if model_parts.is_empty():
			continue
		var base_name := str(path).get_file().get_basename()
		# 模型整体的包围盒 —— 碰撞盒按它来。
		var bounds := AABB()
		for pi in model_parts.size():
			var part: Dictionary = model_parts[pi]
			var a := _bounds_in(part.xform, (part.mesh as Mesh).get_aabb())
			bounds = a if pi == 0 else bounds.merge(a)
		for pi in model_parts.size():
			var part: Dictionary = model_parts[pi]
			var multimesh := MultiMesh.new()
			multimesh.transform_format = MultiMesh.TRANSFORM_3D
			multimesh.mesh = part.mesh
			multimesh.instance_count = list.size()
			for i in list.size():
				var inst: Dictionary = list[i]
				multimesh.set_instance_transform(i, prop_xform(inst) * part.xform)
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "%s_%s_d%d" % [label, base_name, pi]
			mmi.multimesh = multimesh
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			parent.add_child(mmi)
		if not with_collision:
			continue
		for inst2 in list:
			var d: Dictionary = inst2
			# 龙门架跨在路上：给它套个盒子就是路中间的一堵墙。
			if bool(d.get("no_collision", false)):
				continue
			# body 是第一个形状进来时才建的：一整组跨在路上的道具不需要 body。
			if body == null:
				body = StaticBody3D.new()
				body.name = "%sBody" % label
				body.collision_layer = 1
				body.collision_mask = 0
				body.add_to_group(SCENERY_GROUP)
				parent.add_child(body)
			var sc := float(d.scale)
			var rot := Basis(Vector3.UP, float(d.yaw))
			var box := BoxShape3D.new()
			box.size = Vector3(
				maxf(bounds.size.x, 0.2),
				maxf(bounds.size.y, 0.2),
				maxf(bounds.size.z, 0.2)) * sc
			var col := CollisionShape3D.new()
			col.shape = box
			col.transform = Transform3D(rot, Vector3(d.pos) + rot * (bounds.get_center() * sc))
			body.add_child(col)


## 把群系的植物装成节点：一个模型一个 MultiMesh。
##
## 比赛那边还要按赛道分段（远处的整段关掉），所以它自己装 —— 见
## RaceSession._build_vegetation。编辑器不分段：相机在哪儿都得看得见，
## 一个模型一个 MultiMesh 就够了。
static func build_vegetation(instances: Dictionary, parent: Node) -> void:
	for path in instances.keys():
		var list: Array = instances[path]
		if list.is_empty():
			continue
		var mesh := first_mesh(str(path))
		if mesh == null:
			continue
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = mesh
		multimesh.instance_count = list.size()
		for i in list.size():
			var inst: Dictionary = list[i]
			var basis := Basis(Vector3.UP, float(inst.rot)).scaled(Vector3.ONE * float(inst.scale))
			multimesh.set_instance_transform(i, Transform3D(basis, Vector3(inst.pos)))
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Vegetation_%s" % str(path).get_file().get_basename()
		mmi.multimesh = multimesh
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		parent.add_child(mmi)


## 把道具分成「站在地上的」和「跨在路上的」（龙门架）。
static func split_by_mount(instances: Dictionary) -> Dictionary:
	var out := {"ground": {}, "gantry": {}}
	for path in instances.keys():
		for raw in instances[path]:
			var inst: Dictionary = raw
			var key := "gantry" if str(inst.get("mount", "ground")) == "gantry" else "ground"
			var group: Dictionary = out[key]
			if not group.has(path):
				group[path] = []
			(group[path] as Array).append(inst)
			out[key] = group
	return out


## 一个道具的变换：在它的位置上，转过 yaw，再缩放。
static func prop_xform(inst: Dictionary) -> Transform3D:
	var basis := Basis(Vector3.UP, float(inst.yaw)).scaled(Vector3.ONE * float(inst.scale))
	return Transform3D(basis, Vector3(inst.pos))


## 收集模型场景里的网格部件，每个带上相对于根节点的局部变换。
static func _mesh_parts(node: Node, xform: Transform3D, out: Array) -> void:
	var next := xform
	if node is Node3D:
		next = xform * (node as Node3D).transform
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			out.append({"mesh": mi.mesh, "xform": next})
	for child in node.get_children():
		_mesh_parts(child, next, out)


## 场景里的第一个 MeshInstance3D（往深处找）。
static func _find_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		return node as MeshInstance3D
	for child in node.get_children():
		var found := _find_mesh(child)
		if found != null:
			return found
	return null


## 网格的包围盒，被变换搬过之后 —— 八个角搬一遍再装一次。
static func _bounds_in(xform: Transform3D, aabb: AABB) -> AABB:
	var out := AABB()
	for i in 8:
		var corner := aabb.position + Vector3(
			aabb.size.x * float(i & 1),
			aabb.size.y * float((i >> 1) & 1),
			aabb.size.z * float((i >> 2) & 1))
		var p := xform * corner
		out = AABB(p, Vector3.ZERO) if i == 0 else out.expand(p)
	return out
