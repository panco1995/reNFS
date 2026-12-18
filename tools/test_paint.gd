extends SceneTree
## 门禁：车身配色（GLB 车模的 Paint_ 材质换色）
##
## 查四件事：
## 1) 每辆车都能从 GLB 建出完整模型：4 个轮组、车身有 Paint_ 车漆材质；
## 2) 每个配色方案都把车漆材质（Paint_*）的 albedo_color 设成方案色，轮组里没有
##    任何车漆材质（别把轮毂 / 轮胎染色）；
## 3) 其它材质（玻璃 / 尾灯 / 轮胎等）半点不受影响；
## 4) 选色语义（PaintSettings）：全局一份、只改内存不落盘 —— 设得进读得回、
##    非法方案 id 拒绝、不写 settings.cfg。
##
## 跑法：
## godot --headless --fixed-fps 60 --path . -s res://tools/test_paint.gd

var _fails := 0


func _initialize() -> void:
	_run()


func _ok(msg: String) -> void:
	print("[PAINT] ok: %s" % msg)


func _fail(msg: String) -> void:
	_fails += 1
	print("[PAINT] FAIL: %s" % msg)


func _free_model(model: Dictionary) -> void:
	for wi in model.get("wheels", []):
		var n = wi.get("node")
		if n != null and is_instance_valid(n):
			n.free()
	var body = model.get("body")
	if body != null and is_instance_valid(body):
		body.free()


func _collect_material_colors(node: Node, out: Dictionary) -> void:
	if node is MeshInstance3D and node.mesh != null:
		for s in node.mesh.get_surface_count():
			var mat = node.get_active_material(s)
			if mat is StandardMaterial3D:
				var name := (mat as StandardMaterial3D).resource_name
				if name != "" and not name.begins_with(CarModel.PAINT_PREFIX):
					out[name] = (mat as StandardMaterial3D).albedo_color
	for c in node.get_children():
		_collect_material_colors(c, out)


func _run() -> void:
	PaintSettings.clear_all()
	for cid in CarSpecs.CAR_ORDER:
		_test_car(cid)
	_test_selection()
	PaintSettings.clear_all()
	print("[PAINT] RESULT: %s" % ("ALL PASSED" if _fails == 0 else "%d FAILURES" % _fails))
	quit(0 if _fails == 0 else 1)


func _test_car(cid: String) -> void:
	var spec: Dictionary = CarSpecs.CARS[cid]
	var schemes: Array = PaintSettings.schemes_for(cid)
	if schemes.is_empty():
		_fail("%s: no paint schemes" % cid)
		return

	var base := CarModel.build(str(spec.glb))
	if base.is_empty():
		_fail("%s: CarModel.build failed" % cid)
		return
	var base_paint: Array = base.paint_materials
	if base_paint.is_empty():
		_fail("%s: GLB has no Paint_ material — 换色没有落点" % cid)
		_free_model(base)
		return
	if base.wheels.size() != 4:
		_fail("%s: expected 4 wheels, got %d" % [cid, base.wheels.size()])
		_free_model(base)
		return
	for w in base.wheels:
		var wheel: Node3D = w.node
		var caliper := wheel.find_child("*_BrakeCaliper", true, false)
		if caliper != null:
			_fail("%s: brake caliper should stay on the body, found under %s" % [cid, wheel.name])
		# 轮组里不该有 Paint_ 材质
		for c in wheel.get_children():
			var bad := _find_paint_material(c)
			if bad != "":
				_fail("%s: wheel %s contains paint material %s" % [cid, wheel.name, bad])
	var base_nonpaint := {}
	_collect_material_colors(base.body, base_nonpaint)
	_free_model(base)

	for sid in schemes:
		PaintSettings.set_current(cid, str(sid))
		var car := CarModel.build(str(spec.glb))
		if car.is_empty():
			_fail("%s/%s: CarModel.build failed" % [cid, sid])
			continue
		CarModel.apply_paint(car, PaintSettings.build_params(cid))
		var want: Color = PaintSettings.tint_for(cid)
		var mats: Array = car.paint_materials
		if mats.size() != base_paint.size():
			_fail("%s/%s: paint material count changed %d -> %d" % [cid, sid, base_paint.size(), mats.size()])
			_free_model(car)
			continue
		var ok := true
		for m in mats:
			var mat := m as StandardMaterial3D
			if mat == null or not mat.albedo_color.is_equal_approx(want):
				_fail("%s/%s: paint material %s colour %s != %s" % [cid, sid, mat.resource_name if mat else "?", mat.albedo_color if mat else "null", want])
				ok = false
		# Body_Shell 必须真的用到车漆材质（材质改了，渲染面也得用上）
		var shell := car.body.find_child("Body_Shell", true, false) as MeshInstance3D
		if shell == null:
			_fail("%s/%s: Body_Shell node missing" % [cid, sid])
			ok = false
		else:
			var shell_mat := shell.get_active_material(0) as StandardMaterial3D
			if shell_mat == null or not shell_mat.albedo_color.is_equal_approx(want):
				_fail("%s/%s: Body_Shell not using the painted material (%s)" % [cid, sid, shell_mat.albedo_color if shell_mat else "null"])
				ok = false
		# 非车漆材质保持原色
		var cur_nonpaint := {}
		_collect_material_colors(car.body, cur_nonpaint)
		for name in base_nonpaint:
			if not cur_nonpaint.has(name) or not (cur_nonpaint[name] as Color).is_equal_approx(base_nonpaint[name] as Color):
				_fail("%s/%s: non-paint material %s changed (%s -> %s)" % [cid, sid, name, str(base_nonpaint[name]), str(cur_nonpaint.get(name))])
				ok = false
		if ok:
			_ok("%s/%s: %d paint materials -> %s" % [cid, sid, mats.size(), want])
		_free_model(car)


func _find_paint_material(node: Node) -> String:
	if node is MeshInstance3D and node.mesh != null:
		for s in node.mesh.get_surface_count():
			var mat = node.get_active_material(s)
			if mat is StandardMaterial3D and (mat as StandardMaterial3D).resource_name.begins_with(CarModel.PAINT_PREFIX):
				return (mat as StandardMaterial3D).resource_name
	for c in node.get_children():
		var found := _find_paint_material(c)
		if found != "":
			return found
	return ""


func _test_selection() -> void:
	var gt1_schemes: Array = PaintSettings.schemes_for("gt1")
	if gt1_schemes.size() < 2:
		_fail("selection: gt1 needs at least 2 schemes")
		return
	var target := str(gt1_schemes[gt1_schemes.size() - 1])
	var cfg_before := FileAccess.get_file_as_string(GameSettings.PATH)

	PaintSettings.clear_all()
	for cid in CarSpecs.CAR_ORDER:
		var want := str(PaintSettings.schemes_for(cid)[0])
		if PaintSettings.current(cid) != want:
			_fail("selection: %s should default to %s, got %s" % [cid, want, PaintSettings.current(cid)])
			return
	_ok("selection: clear_all() puts every car back on its first scheme")

	PaintSettings.set_current("gt1", target)
	if PaintSettings.current("gt1") != target:
		_fail("selection: wrote %s but read %s" % [target, PaintSettings.current("gt1")])
		return
	_ok("selection: %s round-trips" % target)

	PaintSettings.set_current("gt1", "no_such_scheme")
	if PaintSettings.current("gt1") != target:
		_fail("selection: illegal scheme id overwrote the selection")
		return
	_ok("selection: illegal scheme id rejected")

	# 全局一份：选色不按车分，另一辆车读到同一个方案
	for cid in CarSpecs.CAR_ORDER:
		if cid != "gt1" and gt1_schemes.has(target):
			if PaintSettings.current(cid) != target:
				_fail("selection: one selection should be shared by every car (%s reads %s)" % [cid, PaintSettings.current(cid)])
				return
	_ok("selection: one selection is shared by every car")

	if FileAccess.get_file_as_string(GameSettings.PATH) != cfg_before:
		_fail("selection: paint selection must not write settings.cfg")
		return
	_ok("selection: selection never touches settings.cfg")
