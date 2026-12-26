extends SceneTree
## 门禁：车模加载后的几何合并（CarModel._merge_scene / _merge_wheel）
##
## 合并是为了把 draw call 从 ~865 压到 ~150（286 个零件节点 → ~37 个车身节点）。
## 合并不改观感，但**合错粒度是静默故障**：灯不亮 / 左右灯不分开 / 方向盘不转 /
## 仪表指针不动，都不会报错。所以这里逐车核对：
## 1) 上屏网格节点数确实降下来了（合并真的发生了）；
## 2) 车身包围盒、车漆材质数、Body_Shell 节点（车漆门禁按名找）都与不合并时一致；
## 3) 灯光通道（CarLights）左右 / 各通道都在、SpotLight 数量不变；
## 4) 内饰：方向盘能转、指针能读、眼点与不合并时一致；
## 5) 材质细节：所有车漆带 flake + 橙皮纹贴图（纯色漆金属度抬到 SOLID_PAINT_METALLIC）、
##    碳纤带织纹、轮胎 / 刹车盘 / 塑料 / 皮革 / 绒面等非车漆材质带表面噪声、
##    灯罩 specular 拉满；车窗（风挡 / 侧窗）换 car_glass.gdshader、灯罩保持
##    StandardMaterial3D。
## 6) 车牌：前后两块 Plate_Front / Plate_Rear 都在、材质名 Plate_Base、带 0..1 平面 UV；
##    合并后车身里只剩 1 份车牌材质且就是 CarPlate.material_for(cid)（号码贴图来自
##    CarSpecs.CARS[cid].plate）—— 丢 UV / 号码串错 / 漏车都是静默故障。
## 7) 驾驶员：CarSpecs 给了 driver 路径、资源在、节点名 / 19 根骨 / 蒙皮完整、
##    挂上车身后变换是单位（坐姿已烘成 rest pose，不能再转 / 挪）、头盔能单独藏
##    （车内视角要藏头留身）、整个人在车身包围盒里、并且坐在方向盘那一侧 ——
##    挂错父节点 / 忘了朝向会让角色飞到车外或坐到副驾，全是静默故障。
##    `driver` 路径为空的车（F40 驾驶员兼容暂缓）跳过 §7 / §8，不算失败。
## 8) 手跟方向盘：满舵扫一遍，两只手始终钉在轮缘上（不被拉离）、骨长不变、
##    回正后逐位回到原始坐姿（不累积误差）。
##
## 跑法：
## godot --headless --fixed-fps 60 --path . -s res://tools/test_carmodel.gd

const ROLES := ["headlight", "headlight_soft", "drl", "red", "reverse", "ind_left", "ind_right"]
## 合并后整车上屏网格节点数的上限（实测 28~40，合并前 220~308）。
const MAX_NODES := 60

var _fails := 0


func _ok(msg: String) -> void:
	print("[CARMODEL] ok: %s" % msg)


func _fail(msg: String) -> void:
	_fails += 1
	print("[CARMODEL] FAIL: %s" % msg)


func _initialize() -> void:
	_run()
	print("[CARMODEL] RESULT: %s" % ("ALL PASSED" if _fails == 0 else "%d FAILURES" % _fails))
	quit(0 if _fails == 0 else 1)


func _run() -> void:
	for cid in CarSpecs.CAR_ORDER:
		_test_car(cid)


func _count_meshes(node: Node) -> int:
	var n := 0
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		n += 1
	for c in node.get_children():
		n += _count_meshes(c)
	return n


func _free_model(model: Dictionary) -> void:
	for w in model.get("wheels", []):
		var wn = w.get("node")
		if wn != null and is_instance_valid(wn):
			(wn as Node).free()
	var body = model.get("body")
	if body != null and is_instance_valid(body):
		(body as Node).free()


func _collect_materials(node: Node, out: Dictionary) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var mi := node as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(s)   # 含 surface override（车窗换成 shader 了）
			if mat != null:
				out[mat.get_instance_id()] = mat
	for c in node.get_children():
		_collect_materials(c, out)


func _collect_plate_nodes(node: Node, out: Array) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null and str(node.name).begins_with("Plate_"):
		out.append(node)
	for c in node.get_children():
		_collect_plate_nodes(c, out)


## node 子树里所有网格的包围盒，换算到 space_root 的局部坐标（不含 space_root 自身的变换）。
func _aabb_in_space(space_root: Node3D, node: Node) -> AABB:
	var xf := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != space_root:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	var acc: Array = []
	_collect_aabb(node, xf, acc)
	if acc.is_empty():
		return AABB()
	var out: AABB = acc[0]
	for i in range(1, acc.size()):
		out = out.merge(acc[i])
	return out


## xf = node 的父空间 → space_root。node 自己的网格按 xf 计入，子节点逐层累乘。
func _collect_aabb(node: Node, xf: Transform3D, acc: Array) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		acc.append(xf * (node as MeshInstance3D).get_aabb())
	for c in node.get_children():
		var cx := xf
		if c is Node3D:
			cx = xf * (c as Node3D).transform
		_collect_aabb(c, cx, acc)


func _lamp_channels(cid: String, body: Node3D) -> Dictionary:
	var vehicle := Node3D.new()
	var lights := CarLights.build(cid, body, vehicle)
	var out := {"lamp_count": lights.lamp_count(), "spot_count": lights.spot_count()}
	for r in ROLES:
		out[r] = lights.channel_count(r)
	vehicle.free()
	return out


func _interior_summary(body: Node3D, spec: Dictionary) -> Dictionary:
	var interior := CarInterior.build(body,
		float(spec.get("max_rpm", 8000.0)),
		float(spec.get("gauge_speed_full", 320.0)),
		spec.get("cockpit_eye", Vector3.ZERO))
	var needles := 0
	for i in 64:
		if interior.needle_kind(i) == "":
			break
		needles += 1
	interior.update(0.5, 100.0, 3000.0)
	return {
		"eye": interior.driver_eye(),
		"needles": needles,
		"steer": absf(interior.steering_angle()),
		"wheel": interior.wheel_center(),
	}


## 车门：GLB 里 Door_xx_Hinge 下挂门板 / 把手 / 门缝曲线，合并车身时整棵子树
## 必须保持独立（并进静态车身就转不动），CarDoors 转开 / 关回要真的动。
## 没有独立门零件的车（其余四辆）直接跳过。
func _test_doors(cid: String, merged_body: Node3D, raw_body: Node3D) -> void:
	if merged_body.find_child("Door_L_Hinge", true, false) == null:
		return
	var hinges := {"L": null, "R": null}
	for tag in ["L", "R"]:
		var h := merged_body.find_child("Door_%s_Hinge" % tag, true, false) as Node3D
		if h == null:
			_fail("%s: Door_%s_Hinge missing after merge" % [cid, tag])
			continue
		hinges[tag] = h
		if h.find_child("Door_%s" % tag, true, false) == null:
			_fail("%s: Door_%s panel is not under Door_%s_Hinge (merged away?)" % [cid, tag, tag])
		if h.find_child("DoorHandle_%s" % tag, true, false) == null:
			_fail("%s: DoorHandle_%s is not under the hinge" % [cid, tag])
		if h.find_child("DoorSeam_%s_Rear" % tag, true, false) == null:
			_fail("%s: DoorSeam_%s_Rear is not under the hinge" % [cid, tag])
		if raw_body.find_child("Door_%s_Hinge" % tag, true, false) == null:
			_fail("%s: Door_%s_Hinge missing from the raw GLB tree" % [cid, tag])
	var doors := CarDoors.build(hinges)
	if not doors.available():
		_fail("%s: CarDoors sees no hinges" % cid)
		return
	var panel := merged_body.find_child("Door_L", true, false) as Node3D
	if panel == null:
		return
	var closed_box := _aabb_in_space(merged_body, panel)
	doors.set_open(true)
	doors.update(1.0)
	if absf(doors.open_fraction() - 1.0) > 0.001:
		_fail("%s: door did not reach full open (%.3f)" % [cid, doors.open_fraction()])
	var open_box := _aabb_in_space(merged_body, panel)
	if open_box.position.distance_to(closed_box.position) < 0.05:
		_fail("%s: opening the door did not move the panel (%s -> %s)" % [cid, str(closed_box), str(open_box)])
	doors.set_open(false)
	doors.update(1.0)
	if absf(doors.open_fraction()) > 0.001:
		_fail("%s: door did not close (%.3f)" % [cid, doors.open_fraction()])
	var reclosed_box := _aabb_in_space(merged_body, panel)
	if reclosed_box.position.distance_to(closed_box.position) > 1e-4:
		_fail("%s: closing the door did not return it (%s vs %s)" % [cid, str(reclosed_box), str(closed_box)])
	_ok("%s: doors (%d hinges) open %.2f and close again" % [cid, hinges.size(), doors.open_fraction()])


func _test_car(cid: String) -> void:
	var spec: Dictionary = CarSpecs.CARS[cid]
	var glb := str(spec.glb)
	var merged: Dictionary = CarModel.build(glb, cid)
	if merged.is_empty():
		_fail("%s: merged build failed" % cid)
		return
	var raw: Dictionary = CarModel.build(glb)   # car_id 空 = 灯组也不合并的参照
	if raw.is_empty():
		_fail("%s: unmerged build failed" % cid)
		_free_model(merged)
		return

	var merged_nodes := _count_meshes(merged["body"])
	for w in merged["wheels"]:
		merged_nodes += _count_meshes((w as Dictionary)["node"])
	var raw_nodes := _count_meshes(raw["body"])
	for w in raw["wheels"]:
		raw_nodes += _count_meshes((w as Dictionary)["node"])

	# 1) 合并确实发生（raw = car_id 空、灯组不合并的参照；merged 还要更少）
	if merged_nodes > MAX_NODES:
		_fail("%s: merge too weak — %d nodes after merge (want <= %d)" % [cid, merged_nodes, MAX_NODES])
	if merged_nodes >= raw_nodes:
		_fail("%s: lamp merge did nothing — %d nodes (raw %d)" % [cid, merged_nodes, raw_nodes])
	# 2) 几何 / 车漆不变
	var bb: AABB = merged["bounds"]
	var rb: AABB = raw["bounds"]
	if bb.position.distance_to(rb.position) > 1e-4 or bb.end.distance_to(rb.end) > 1e-4:
		_fail("%s: merged bounds differ (%s vs %s)" % [cid, str(bb), str(rb)])
	if (merged["paint_materials"] as Array).size() != 1:
		_fail("%s: expected exactly 1 paint material, got %d" % [cid, (merged["paint_materials"] as Array).size()])
	if (merged["interior_meshes"] as Array).is_empty():
		_fail("%s: interior_meshes is empty" % cid)
	if (merged["body"] as Node).find_child("Body_Shell", true, false) == null:
		_fail("%s: Body_Shell node missing after merge" % cid)

	# 2b) 车门（只有带独立门零件的车，目前是 F40）：铰链 / 门板 / 把手 / 门缝合并后
	#     都还在铰链下，CarDoors 能把门转开再关回去（门没门零件时直接跳过）
	_test_doors(cid, merged["body"] as Node3D, raw["body"] as Node3D)

	# 3) 灯光通道：合并前有的通道合并后必须还在，左右都不能丢
	var raw_ch := _lamp_channels(cid, raw["body"] as Node3D)
	var ch := _lamp_channels(cid, merged["body"] as Node3D)
	for r in ROLES:
		if int(raw_ch.get(r, 0)) > 0 and int(ch.get(r, 0)) <= 0:
			_fail("%s: light channel '%s' lost after merge (%d -> 0)" % [cid, r, int(raw_ch.get(r, 0))])
	if int(ch.get("ind_left", 0)) < 1 or int(ch.get("ind_right", 0)) < 1:
		_fail("%s: indicator sides missing after merge (L=%d R=%d)" % [cid, int(ch.get("ind_left", 0)), int(ch.get("ind_right", 0))])
	if int(ch["spot_count"]) != int(raw_ch["spot_count"]):
		_fail("%s: headlight SpotLight count changed (%d -> %d)" % [cid, int(raw_ch["spot_count"]), int(ch["spot_count"])])
	if int(ch["spot_count"]) < 2:
		_fail("%s: expected 2 headlight SpotLights, got %d" % [cid, int(ch["spot_count"])])
	if int(ch["lamp_count"]) <= 0:
		_fail("%s: no lamps found after merge" % cid)

	# 4) 内饰：方向盘 / 指针 / 眼点
	var raw_in := _interior_summary(raw["body"] as Node3D, spec)
	var in_: Dictionary = _interior_summary(merged["body"] as Node3D, spec)
	if (in_["eye"] as Vector3).distance_to(raw_in["eye"] as Vector3) > 1e-4:
		_fail("%s: driver eye moved after merge (%s -> %s)" % [cid, str(raw_in["eye"]), str(in_["eye"])])
	if int(in_["needles"]) != int(raw_in["needles"]):
		_fail("%s: gauge needles lost after merge (%d -> %d)" % [cid, int(raw_in["needles"]), int(in_["needles"])])
	if float(in_["steer"]) < 0.1:
		_fail("%s: steering wheel does not turn after merge (angle %.3f)" % [cid, float(in_["steer"])])
	if (in_["eye"] as Vector3) == Vector3.ZERO:
		_fail("%s: driver eye is zero after merge" % cid)

	# 5) 材质细节（P1：金属漆 flake / 碳纤织纹 / 灯罩 specular；P2：车窗换折射 shader）
	var mats := {}
	_collect_materials(merged["body"] as Node, mats)
	for w in merged["wheels"]:
		_collect_materials((w as Dictionary)["node"] as Node, mats)
	var glass_count := 0     # 车窗 ShaderMaterial 数（car_glass.gdshader）
	var lens_count := 0      # 灯罩 ShaderMaterial 数（car_lens.gdshader）
	var carbon_count := 0
	var noise_names := {}    # 带表面噪声的非车漆材质名
	for id in mats:
		var m := mats[id] as Material
		if m is ShaderMaterial:
			var sm := m as ShaderMaterial
			if sm.shader == null:
				_fail("%s: ShaderMaterial '%s' has no shader" % [cid, sm.resource_name])
				continue
			var spath := sm.shader.resource_path
			if spath.ends_with("car_glass.gdshader"):
				if sm.resource_name != "Glass_Windscreen" and sm.resource_name != "Glass_Tinted_Auto":
					_fail("%s: glass shader applied to '%s'" % [cid, sm.resource_name])
				var op = sm.get_shader_parameter("opacity")
				if op == null or float(op) <= 0.0 or float(op) >= 1.0:
					_fail("%s: glass shader '%s' opacity param = %s (want 0..1)" % [cid, sm.resource_name, str(op)])
				if sm.get_shader_parameter("tint") == null:
					_fail("%s: glass shader '%s' missing tint param" % [cid, sm.resource_name])
				glass_count += 1
				continue
			if spath.ends_with("car_lens.gdshader"):
				if not CarModel.LENS_MATERIALS.has(sm.resource_name):
					_fail("%s: lens shader applied to '%s'" % [cid, sm.resource_name])
				var lop = sm.get_shader_parameter("opacity")
				if lop == null or float(lop) <= 0.0 or float(lop) >= 1.0:
					_fail("%s: lens shader '%s' opacity param = %s (want 0..1)" % [cid, sm.resource_name, str(lop)])
				if sm.get_shader_parameter("tint") == null:
					_fail("%s: lens shader '%s' missing tint param" % [cid, sm.resource_name])
				if sm.get_shader_parameter("albedo_scale") == null:
					_fail("%s: lens shader '%s' missing albedo_scale param" % [cid, sm.resource_name])
				var ee = sm.get_shader_parameter("emission_energy")
				if ee == null:
					_fail("%s: lens shader '%s' missing emission_energy param (CarLights cannot toggle it)" % [cid, sm.resource_name])
				elif float(ee) > 0.0001:
					_fail("%s: lens shader '%s' emission_energy = %.2f at build (want 0, CarLights turns it on)" % [cid, sm.resource_name, float(ee)])
				lens_count += 1
				continue
			_fail("%s: unexpected ShaderMaterial '%s' (%s)" % [cid, sm.resource_name, spath])
			continue
		var mat := m as BaseMaterial3D
		if mat == null:
			_fail("%s: surface material neither PBR nor glass shader ('%s')" % [cid, m.resource_name])
			continue
		if mat.resource_name == "Glass_Windscreen" or mat.resource_name == "Glass_Tinted_Auto":
			_fail("%s: '%s' still on StandardMaterial3D (glass shader not applied)" % [cid, mat.resource_name])
		if mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			lens_count += 1
			if not is_equal_approx(mat.metallic_specular, 1.0):
				_fail("%s: transparent material '%s' specular %.2f (want 1.0)" % [cid, mat.resource_name, mat.metallic_specular])
		if mat.resource_name == "Carbon_Weave" or mat.resource_name == "Carbon_Matte":
			carbon_count += 1
			if mat.albedo_texture == null or mat.normal_texture == null:
				_fail("%s: carbon material '%s' has no weave textures" % [cid, mat.resource_name])
			if not mat.uv1_triplanar or mat.uv1_world_triplanar:
				_fail("%s: carbon material '%s' not object-space triplanar" % [cid, mat.resource_name])
		if CarModel.SURFACE_NOISE_MATERIALS.has(mat.resource_name):
			noise_names[mat.resource_name] = true
			if mat.roughness_texture == null or mat.normal_texture == null:
				_fail("%s: surface-noise material '%s' missing rough/normal textures" % [cid, mat.resource_name])
			if not mat.uv1_triplanar or mat.uv1_world_triplanar:
				_fail("%s: surface-noise material '%s' not object-space triplanar" % [cid, mat.resource_name])
	var paint_list: Array = merged["paint_materials"]
	if paint_list.size() == 1:
		var paint := paint_list[0] as StandardMaterial3D
		if paint.normal_texture == null or paint.roughness_texture == null:
			_fail("%s: paint '%s' missing flake / orange-peel textures" % [cid, paint.resource_name])
		if not paint.uv1_triplanar or paint.uv1_world_triplanar:
			_fail("%s: paint '%s' not object-space triplanar" % [cid, paint.resource_name])
		if not paint.clearcoat_enabled or paint.clearcoat <= 0.0:
			_fail("%s: paint '%s' lost its clearcoat layer" % [cid, paint.resource_name])
		if paint.metallic < CarModel.SOLID_PAINT_METALLIC - 0.0001:
			_fail("%s: paint '%s' metallic %.2f (want >= %.2f — solid paint must catch reflections)" % [
				cid, paint.resource_name, paint.metallic, CarModel.SOLID_PAINT_METALLIC])
	if not noise_names.has("Tire_Rubber"):
		_fail("%s: Tire_Rubber material not found for surface-noise check" % cid)
	if glass_count < 2:
		_fail("%s: expected windscreen + tinted glass on glass shader, got %d" % [cid, glass_count])
	if lens_count == 0:
		_fail("%s: no transparent lamp lens material found" % cid)
	if cid == "gt1" and carbon_count < 2:
		_fail("%s: expected Carbon_Weave + Carbon_Matte, got %d" % [cid, carbon_count])

	# 6) 车牌：前后两块几何 + Plate_Base 材质 + UV；合并后共用车牌号贴图材质
	# 几何要在 GLB 原始零件树里看（合并后节点名没了）—— 直接实例化一份 GLB。
	var raw_scene := (load(glb) as PackedScene).instantiate()
	var raw_plates: Array = []
	_collect_plate_nodes(raw_scene, raw_plates)
	var raw_plate_names: Array = []
	for p in raw_plates:
		var pmi := p as MeshInstance3D
		raw_plate_names.append(str(pmi.name))
		var pmat := pmi.mesh.surface_get_material(0) as BaseMaterial3D
		if pmat == null or pmat.resource_name != CarPlate.PLATE_MATERIAL:
			_fail("%s: plate node %s material is '%s' (want Plate_Base)" % [cid, pmi.name, str(pmat.resource_name) if pmat != null else "null"])
		if pmi.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV] == null:
			_fail("%s: plate node %s has no UV (export_vehicles.py 4b missing)" % [cid, pmi.name])
	if raw_plates.size() != 2 or not raw_plate_names.has("Plate_Front") or not raw_plate_names.has("Plate_Rear"):
		_fail("%s: expected Plate_Front + Plate_Rear, got %s" % [cid, str(raw_plate_names)])
	raw_scene.free()
	var plate_spec := str(spec.get("plate", ""))
	if plate_spec == "" or CarPlate.number_for(cid) != plate_spec:
		_fail("%s: CarSpecs plate '%s' vs CarPlate.number_for '%s'" % [cid, plate_spec, CarPlate.number_for(cid)])
	var plate_count := 0
	var want_plate := CarPlate.material_for(cid)
	for id in mats:
		var pm := mats[id] as Material
		if pm.resource_name != CarPlate.PLATE_MATERIAL:
			continue
		plate_count += 1
		if pm != want_plate:
			_fail("%s: merged plate material is not CarPlate.material_for(%s)" % [cid, cid])
		elif (pm as BaseMaterial3D).albedo_texture == null:
			_fail("%s: merged plate material lost its albedo texture" % cid)
	if plate_count != 1:
		_fail("%s: expected 1 plate material after merge (front + rear share it), got %d" % [cid, plate_count])

	# 7) 驾驶员：挂得上、节点 / 骨架 / 蒙皮完整、变换单位、头盔能单独藏、位置对
	var driver_path := str(spec.get("driver", ""))
	var drv: Node3D = null
	var drv_bones := 0
	var hands_summary := ""
	if driver_path == "":
		## 暂缓驾驶员兼容的车（F40）：没有角色资产可验，跳过 §7 / §8。
		hands_summary = "driver skipped (deferred)"
	elif not ResourceLoader.exists(driver_path):
		_fail("%s: 驾驶员资源不存在（%s）" % [cid, driver_path])
	else:
		drv = CarDriver.build(driver_path)
		if drv == null:
			_fail("%s: 驾驶员加载失败（%s）" % [cid, driver_path])
	if drv != null:
		var body3d := merged["body"] as Node3D
		body3d.add_child(drv)
		if not drv.transform.is_equal_approx(Transform3D.IDENTITY):
			_fail("%s: 驾驶员变换不是单位（%s）—— 坐姿已烘成 rest pose，不能再转 / 挪" % [cid, str(drv.transform)])
		## 挂 BodyModel 与挂 scene_root 等价的前提：scene_root 自己的变换是单位。
		var scene_root: Node3D = null
		for c in body3d.get_children():
			if (c as Node).find_child("Body_Shell", true, false) != null:
				scene_root = c as Node3D
				break
		if scene_root == null:
			_fail("%s: BodyModel 下找不到带 Body_Shell 的 scene_root" % cid)
		elif not scene_root.transform.is_equal_approx(Transform3D.IDENTITY):
			_fail("%s: scene_root 变换不是单位 —— 驾驶员挂 BodyModel 与挂 scene_root 不等价，session 的挂法要改" % cid)

		var skel := CarDriver.skeleton(drv)
		var dbody := CarDriver.body_node(drv)
		var dhead := CarDriver.head_node(drv)
		if skel == null:
			_fail("%s: 驾驶员缺骨架节点 %s" % [cid, CarDriver.RIG_NODE])
		else:
			drv_bones = skel.get_bone_count()
			if drv_bones != CarDriver.BONE_COUNT:
				_fail("%s: 驾驶员骨架 %d 根骨，应为 %d" % [cid, drv_bones, CarDriver.BONE_COUNT])
		for part: Node3D in [dbody, dhead]:
			if part == null:
				_fail("%s: 驾驶员缺网格节点（%s / %s 至少一个不在）" % [cid, CarDriver.BODY_NODE, CarDriver.HEAD_NODE])
				continue
			var mi := part as MeshInstance3D
			if mi == null or mi.mesh == null:
				_fail("%s: 驾驶员网格 %s 没有网格数据" % [cid, str(part.name)])
			elif mi.skin == null:
				_fail("%s: 驾驶员网格 %s 没有蒙皮" % [cid, str(part.name)])
			elif skel != null and mi.get_node_or_null(mi.skeleton) != skel:
				_fail("%s: 驾驶员网格 %s 没绑在 %s 上" % [cid, str(part.name), CarDriver.RIG_NODE])

		## 头盔能单独藏（车内视角藏头留身）
		CarDriver.set_head_visible(drv, false)
		if dhead != null and dhead.visible:
			_fail("%s: 藏头盔没生效" % cid)
		if dbody != null and not dbody.visible:
			_fail("%s: 藏头盔把身体也藏了" % cid)
		CarDriver.set_head_visible(drv, true)
		if dhead != null and not dhead.visible:
			_fail("%s: 露头盔没生效" % cid)

		## 位置：整个人在车身包围盒里，且在方向盘那一侧（两边都在资产坐标里比）
		var dbox := _aabb_in_space(drv, drv)
		var cbox: AABB = merged["bounds"]
		if not cbox.grow(0.02).encloses(dbox):
			_fail("%s: 驾驶员不在车身包围盒里（角色 %s，车身 %s）" % [cid, str(dbox), str(cbox)])
		var car_scene := (load(glb) as PackedScene).instantiate() as Node3D
		var rim := car_scene.find_child("Interior_SteeringWheel_Rim", true, false) as Node3D
		if rim == null:
			_fail("%s: 原始零件树里找不到 Interior_SteeringWheel_Rim" % cid)
		else:
			var rim_x := _aabb_in_space(car_scene, rim).get_center().x
			var drv_x := dbox.get_center().x
			if absf(rim_x) < 0.05:
				_fail("%s: 方向盘轮心在车辆中轴上（x=%.3f），左右没法判" % [cid, rim_x])
			elif signf(drv_x) != signf(rim_x):
				_fail("%s: 驾驶员和方向盘不在同一侧（角色 x=%.3f，方向盘 x=%.3f）" % [cid, drv_x, rim_x])
			elif absf(drv_x - rim_x) > 0.25:
				_fail("%s: 驾驶员离方向盘太远（%.3f m）" % [cid, absf(drv_x - rim_x)])
		car_scene.free()

	# 8) 手跟方向盘：满舵扫一遍，手不离轮缘、骨长不变、回正后逐位复位
	if drv != null:
		var fit_in := CarInterior.build(merged["body"] as Node3D,
			float(spec.get("max_rpm", 8000.0)), float(spec.get("gauge_speed_full", 320.0)))
		## §4 的摘要把方向盘转过（steer 0.5），建表前先回正 —— 基准必须是转角 0。
		fit_in.update(0.0, 0.0, 0.0)
		var hands := CarDriverHands.build(drv, fit_in.steering_rim())
		if not hands.is_active() or hands.arm_count() != 2:
			_fail("%s: 手跟方向盘没建起来（active=%s arms=%d）" % [cid, str(hands.is_active()), hands.arm_count()])
		else:
			var rest_l := hands.hand_pose("L")
			var rest_r := hands.hand_pose("R")
			var rest_el := hands.elbow_position("L")
			var rest_sh := hands.shoulder_position("L")
			var len1 := rest_sh.distance_to(rest_el)
			var len2 := rest_el.distance_to(rest_l.origin)
			var max_deg := float(spec.get("max_steer_deg", 35.0))
			var worst_stretch := 0.0
			var worst_len := 0.0
			var worst_prot := 0.0
			var moved := 0.0
			for i in range(-10, 11):
				var deg := max_deg * float(i) / 10.0
				fit_in.update(deg_to_rad(deg), 0.0, 1000.0)
				hands.update()
				for s: String in ["L", "R"]:
					worst_stretch = maxf(worst_stretch, hands.stretch(s))
					worst_prot = maxf(worst_prot, hands.protraction(s))
					var sh := hands.shoulder_position(s)
					var el := hands.elbow_position(s)
					var wr := hands.hand_pose(s).origin
					worst_len = maxf(worst_len, absf(sh.distance_to(el) - len1))
					worst_len = maxf(worst_len, absf(el.distance_to(wr) - len2))
				moved = maxf(moved, hands.hand_pose("L").origin.distance_to(rest_l.origin))
			## 回正：姿态必须逐位回到建表时的坐姿（锁骨前伸过也要退回去）
			fit_in.update(0.0, 0.0, 0.0)
			hands.update()
			var back := maxf(
				hands.hand_pose("L").origin.distance_to(rest_l.origin),
				hands.hand_pose("R").origin.distance_to(rest_r.origin))
			back = maxf(back, hands.elbow_position("L").distance_to(rest_el))
			back = maxf(back, hands.shoulder_position("L").distance_to(rest_sh))
			if worst_stretch > 1e-4:
				_fail("%s: 手被拉离轮缘 %.1f mm（满舵扫 %d°）" % [cid, worst_stretch * 1000.0, int(max_deg)])
			if worst_len > 1e-4:
				_fail("%s: 手臂骨长变了 %.2f mm" % [cid, worst_len * 1000.0])
			if moved < 0.10:
				_fail("%s: 方向盘转到底手却没动（位移 %.3f m）" % [cid, moved])
			if back > 1e-5:
				_fail("%s: 回正后手臂没回到原始坐姿（偏差 %.3f mm）" % [cid, back * 1000.0])
			if worst_prot > CarDriverHands.MAX_PROTRACT + 1e-6:
				_fail("%s: 锁骨前伸 %.1f mm 超过上限 %.1f mm" % [
					cid, worst_prot * 1000.0, CarDriverHands.MAX_PROTRACT * 1000.0])
			hands_summary = "hands ok (前伸≤%.0fmm)" % (worst_prot * 1000.0)

	if _fails == 0:
		_ok("%s: %d -> %d nodes, spots=%d, lamps %d -> %d, needles=%d, steer=%.2f, glass=%d, lens=%d, carbon=%d, driver bones=%d, %s" % [
			cid, raw_nodes, merged_nodes, int(ch["spot_count"]),
			int(raw_ch["lamp_count"]), int(ch["lamp_count"]),
			int(in_["needles"]), float(in_["steer"]), glass_count, lens_count, carbon_count, drv_bones, hands_summary])

	_free_model(merged)
	_free_model(raw)
