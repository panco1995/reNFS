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
## 5) 材质细节：P1 金属漆带 flake 贴图、纯色漆不带、碳纤带织纹、灯罩 specular 拉满；
##    P2 车窗（风挡 / 侧窗）换 car_glass.gdshader、灯罩保持 StandardMaterial3D。
## 6) 车牌：前后两块 Plate_Front / Plate_Rear 都在、材质名 Plate_Base、带 0..1 平面 UV；
##    合并后车身里只剩 1 份车牌材质且就是 CarPlate.material_for(cid)（号码贴图来自
##    CarSpecs.CARS[cid].plate）—— 丢 UV / 号码串错 / 漏车都是静默故障。
##
## 跑法：
## godot --headless --fixed-fps 60 --path . -s res://tools/test_carmodel.gd

const ROLES := ["headlight", "headlight_soft", "drl", "red", "reverse", "ind_left", "ind_right"]
## 合并后整车上屏网格节点数的上限（实测 28~40，合并前 220~297）。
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
	var glass_count := 0     # 车窗 ShaderMaterial 数
	var lens_count := 0      # 灯罩透明材质数（仍是 StandardMaterial3D，CarLights 要改 emission）
	var carbon_count := 0
	for id in mats:
		var m := mats[id] as Material
		if m is ShaderMaterial:
			var sm := m as ShaderMaterial
			if sm.shader == null or not sm.shader.resource_path.ends_with("car_glass.gdshader"):
				_fail("%s: unexpected ShaderMaterial '%s' (%s)" % [cid, sm.resource_name, str(sm.shader)])
				continue
			if sm.resource_name != "Glass_Windscreen" and sm.resource_name != "Glass_Tinted_Auto":
				_fail("%s: glass shader applied to '%s'" % [cid, sm.resource_name])
			var op = sm.get_shader_parameter("opacity")
			if op == null or float(op) <= 0.0 or float(op) >= 1.0:
				_fail("%s: glass shader '%s' opacity param = %s (want 0..1)" % [cid, sm.resource_name, str(op)])
			if sm.get_shader_parameter("tint") == null:
				_fail("%s: glass shader '%s' missing tint param" % [cid, sm.resource_name])
			glass_count += 1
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
	var paint_list: Array = merged["paint_materials"]
	if paint_list.size() == 1:
		var paint := paint_list[0] as StandardMaterial3D
		var flake_ok: bool = paint.normal_texture != null and paint.roughness_texture != null
		if paint.metallic >= 0.3 and not flake_ok:
			_fail("%s: metallic paint (metallic %.2f) missing flake textures" % [cid, paint.metallic])
		if paint.metallic < 0.3 and flake_ok:
			_fail("%s: solid paint (metallic %.2f) should stay clean, got flake textures" % [cid, paint.metallic])
		if flake_ok and (not paint.uv1_triplanar or paint.uv1_world_triplanar):
			_fail("%s: paint flake not object-space triplanar" % cid)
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

	if _fails == 0:
		_ok("%s: %d -> %d nodes, spots=%d, lamps %d -> %d, needles=%d, steer=%.2f, glass=%d, lens=%d, carbon=%d" % [
			cid, raw_nodes, merged_nodes, int(ch["spot_count"]),
			int(raw_ch["lamp_count"]), int(ch["lamp_count"]),
			int(in_["needles"]), float(in_["steer"]), glass_count, lens_count, carbon_count])

	_free_model(merged)
	_free_model(raw)
