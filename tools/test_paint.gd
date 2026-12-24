extends SceneTree
## 门禁：车身配色（GLB 车模的 Paint_ 材质换色）
##
## 查五件事：
## 1) 每辆车都能从 GLB 建出完整模型：4 个轮组、车身有 Paint_ 车漆材质；
## 2) 色板第一项固定是原厂配色（factory），它把 Paint_ 材质还原成 GLB 原始颜色，
##    其它方案把 albedo_color 设成方案色；轮组里没有任何车漆材质（别把轮毂 /
##    轮胎染色）；
## 3) 其它材质（玻璃 / 尾灯 / 轮胎等）半点不受影响；
## 4) 先套别的配色再切回原厂配色，颜色能完全还原；
## 5) 选色语义（PaintSettings）：默认是原厂配色、全局一份、只改内存不落盘 ——
##    设得进读得回、非法方案 id 拒绝、不写 settings.cfg。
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
	if str(schemes[0]) != PaintSettings.FACTORY:
		_fail("%s: first paint scheme should be %s, got %s" % [cid, PaintSettings.FACTORY, str(schemes[0])])
	if schemes.size() < 2:
		_fail("%s: needs factory + at least one colour scheme" % cid)

	var base := CarModel.build(str(spec.glb), cid)
	if base.is_empty():
		_fail("%s: CarModel.build failed" % cid)
		return
	var base_paint: Array = base.paint_materials
	if base_paint.is_empty():
		_fail("%s: GLB has no Paint_ material — 换色没有落点" % cid)
		_free_model(base)
		return
	# GLB 原厂车漆色（按材质名记下来，后面校验 factory 方案还原得一模一样）
	var base_originals: Dictionary = {}
	for m in base_paint:
		var bm := m as StandardMaterial3D
		if bm != null:
			base_originals[bm.resource_name] = bm.albedo_color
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
		var is_factory := str(sid) == PaintSettings.FACTORY
		var car := CarModel.build(str(spec.glb), cid)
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
			if mat == null:
				_fail("%s/%s: null paint material" % [cid, sid])
				ok = false
				continue
			var expect: Color = base_originals.get(mat.resource_name, Color.WHITE) if is_factory else want
			if not mat.albedo_color.is_equal_approx(expect):
				_fail("%s/%s: paint material %s colour %s != %s" % [cid, sid, mat.resource_name, mat.albedo_color, expect])
				ok = false
		# Body_Shell 必须真的用到车漆材质（材质改了，渲染面也得用上）
		var shell := car.body.find_child("Body_Shell", true, false) as MeshInstance3D
		if shell == null:
			_fail("%s/%s: Body_Shell node missing" % [cid, sid])
			ok = false
		else:
			var shell_mat := shell.get_active_material(0) as StandardMaterial3D
			var expect_shell: Color = base_originals.get(shell_mat.resource_name, Color.WHITE) if (is_factory and shell_mat != null) else want
			if shell_mat == null or not shell_mat.albedo_color.is_equal_approx(expect_shell):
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
			_ok("%s/%s: %d paint materials -> %s" % [cid, sid, mats.size(),
				str(base_originals) if is_factory else str(want)])
		_free_model(car)

	# 先套别的颜色再切回原厂配色：颜色必须能完全还原
	if schemes.size() >= 2:
		var restore := CarModel.build(str(spec.glb), cid)
		if not restore.is_empty():
			PaintSettings.set_current(cid, str(schemes[1]))
			CarModel.apply_paint(restore, PaintSettings.build_params(cid))
			PaintSettings.set_current(cid, PaintSettings.FACTORY)
			CarModel.apply_paint(restore, PaintSettings.build_params(cid))
			var restored_ok := true
			for m in restore.paint_materials:
				var rm := m as StandardMaterial3D
				var orig: Color = base_originals.get(rm.resource_name, Color.WHITE)
				if rm == null or not rm.albedo_color.is_equal_approx(orig):
					_fail("%s: factory restore failed for %s" % [cid, rm.resource_name if rm else "?"])
					restored_ok = false
			if restored_ok:
				_ok("%s: switching back to factory restores the GLB paint colour" % cid)
			_free_model(restore)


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
		if want != PaintSettings.FACTORY:
			_fail("selection: %s first scheme should be %s, got %s" % [cid, PaintSettings.FACTORY, want])
			return
		if PaintSettings.build_params(cid).get("factory", false) != true:
			_fail("selection: %s default build_params should select factory paint" % cid)
			return
		if PaintSettings.current(cid) != want:
			_fail("selection: %s should default to %s, got %s" % [cid, want, PaintSettings.current(cid)])
			return
	_ok("selection: clear_all() puts every car back on its first scheme (factory paint)")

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
