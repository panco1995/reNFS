extends SceneTree
## 门禁：车身配色
##
## 查四件事（配色这块最容易「菜单上能选、车上没变」，全是静默失效）：
##
## 1) 每辆车每个方案都能建出车，车身/轮子 surface 数量与不选色时一致
##    （选色只该改材质参数，不该改几何）。
## 2) NFS5：涂装面（资产里 paint: true）的材质 albedo_color 等于方案色；
##    非涂装面（尾翼、裙边、贴花）和轮子保持白色 —— 副涂装件被染了就说明
##    surface 拆错了。
## 3) NFS6：车身 surface 的 albedo_texture 换成对应的 skin 贴图，
##    轮子贴图不变。
## 4) 选色语义（PaintSettings）：全局一份、只改内存不落盘 —— 设得进读得回、
##    非法方案 id 拒绝、不在某车色板里的方案回落该车第一个、不写 settings.cfg。
##
## 跑法：
## godot --headless --fixed-fps 60 --path . -s res://tools/test_paint.gd

const CAR_ORDER := ["gt1", "356_1", "914", "996", "m5"]

var _fails := 0


func _initialize() -> void:
	_run()


func _ok(msg: String) -> void:
	print("[PAINT] ok: %s" % msg)


func _fail(msg: String) -> void:
	_fails += 1
	print("[PAINT] FAIL: %s" % msg)


func _run() -> void:
	# 选色只活在内存里（不落盘，见 PaintSettings）—— 开头结尾各清一次，
	# 免得上一个测试留下的选择串进来。
	PaintSettings.clear_all()
	for cid in CAR_ORDER:
		_test_car(cid)

	_test_selection()

	PaintSettings.clear_all()
	print("[PAINT] RESULT: %s" % ("ALL PASSED" if _fails == 0 else "%d FAILURES" % _fails))
	quit(0 if _fails == 0 else 1)


## 一辆车：每个方案都建一次，逐面检查材质。
func _test_car(cid: String) -> void:
	var spec: Dictionary = CarSpecs.CARS[cid]
	var schemes: Array = PaintSettings.schemes_for(cid)
	if schemes.is_empty():
		_fail("%s: no paint schemes" % cid)
		return
	var is_nfs6: bool = bool(spec.get("nfs6", false))

	# 基准：不选色（白）时的 surface 数量
	var base := RenfsMesh.build_car(str(spec.bin))
	if base.is_empty():
		_fail("%s: build_car failed" % cid)
		return
	var base_count := (base.body_materials as Array).size()
	var base_wheel_tex := _wheel_texture(base)

	for sid in schemes:
		PaintSettings.set_current(cid, str(sid))
		var params := PaintSettings.build_params(cid)
		var car := RenfsMesh.build_car(str(spec.bin), params)
		if car.is_empty():
			_fail("%s/%s: build_car failed" % [cid, sid])
			continue

		var mats: Array = car.body_materials
		if mats.size() != base_count:
			_fail("%s/%s: surface count changed %d -> %d" % [cid, sid, base_count, mats.size()])
			continue

		var surfaces: Array = car.header.surfaces
		var body_ids: Array = car.header.body.surfaces
		var paint_seen := false
		var ok := true
		for i in mats.size():
			var sid_idx := int(body_ids[i])
			var rec: Dictionary = surfaces[sid_idx]
			var mat: StandardMaterial3D = mats[i]
			if mat == null:
				_fail("%s/%s: surface %d has no material" % [cid, sid, i])
				ok = false
				continue
			if is_nfs6:
				if bool(rec.get("skin", false)):
					paint_seen = true
					var want := str(params.get("skin_texture", ""))
					var got := ""
					if mat.albedo_texture != null:
						got = mat.albedo_texture.resource_path
					if got != want:
						_fail("%s/%s: skin texture %s != %s" % [cid, sid, got, want])
						ok = false
				elif mat.albedo_color != Color(1, 1, 1, 1):
					_fail("%s/%s: non-skin surface %s got tinted %s" % [cid, sid, rec.get("name", "?"), mat.albedo_color])
					ok = false
			else:
				if bool(rec.get("paint", false)):
					paint_seen = true
					var want: Color = params.get("tint", Color(1, 1, 1, 1))
					if not mat.albedo_color.is_equal_approx(want):
						_fail("%s/%s: paint surface %s colour %s != %s" % [cid, sid, rec.get("name", "?"), mat.albedo_color, want])
						ok = false
				elif not mat.albedo_color.is_equal_approx(Color(1, 1, 1, 1)):
					# 副涂装件（尾翼 / 裙边 / 贴花）不该被染
					_fail("%s/%s: secondary surface %s got tinted %s" % [cid, sid, rec.get("name", "?"), mat.albedo_color])
					ok = false

		# 轮子永远不该被染：NFS5 轮子贴图里是黑胎 + 轮毂，不属于涂装面
		var wheel_tex := _wheel_texture(car)
		if wheel_tex != base_wheel_tex:
			_fail("%s/%s: wheel texture changed %s -> %s" % [cid, sid, base_wheel_tex, wheel_tex])
			ok = false

		if not paint_seen:
			_fail("%s/%s: no paint surface found — 选色没有落点" % [cid, sid])
			ok = false

		if ok:
			_ok("%s/%s: %d surfaces, paint applied" % [cid, sid, mats.size()])

	# 不在这里还原：_run 结束统一还原（每辆车各存一份）


## 轮子用的贴图（轮子材质不在 body_materials 里，从 header 的 wheel surface 取）
func _wheel_texture(car: Dictionary) -> String:
	var header: Dictionary = car.header
	var surfaces: Array = header.surfaces
	for wi in header.wheels:
		var wd: Dictionary = wi
		for sid in wd.surfaces:
			var rec: Dictionary = surfaces[int(sid)]
			return str(rec.get("texture", ""))
	return ""


## 选色语义：全局一份、只改内存、不落盘。
##
## 40c490c 把 PaintSettings 从「按车存盘」改成「全局一份 + clear_all」，
## 这里原来那段按车存盘的断言没跟着改，门禁从那时起就一直红 —— 现在按现行语义验。
func _test_selection() -> void:
	var gt1_schemes: Array = PaintSettings.schemes_for("gt1")
	if gt1_schemes.size() < 2:
		_fail("selection: gt1 needs at least 2 schemes")
		return
	var default_scheme := str(gt1_schemes[0])
	var target := str(gt1_schemes[gt1_schemes.size() - 1])
	var cfg_before := FileAccess.get_file_as_string(GameSettings.PATH)

	# 1) clear_all() 之后每辆车都是自己色板的第一个
	PaintSettings.clear_all()
	for cid in CAR_ORDER:
		var want := str(PaintSettings.schemes_for(cid)[0])
		if PaintSettings.current(cid) != want:
			_fail("selection: %s should default to %s, got %s" % [cid, want, PaintSettings.current(cid)])
			return
	_ok("selection: clear_all() puts every car back on its first scheme")

	# 2) 合法方案设得进、读得回
	PaintSettings.set_current("gt1", target)
	if PaintSettings.current("gt1") != target:
		_fail("selection: wrote %s but read %s" % [target, PaintSettings.current("gt1")])
		return
	_ok("selection: %s round-trips" % target)

	# 3) 非法方案 id（不存在 / 不在该车色板里）：不覆盖当前选择
	PaintSettings.set_current("gt1", "no_such_scheme")
	if PaintSettings.current("gt1") != target:
		_fail("selection: illegal scheme id overwrote the selection")
		return
	_ok("selection: illegal scheme id rejected")

	# 4) 全局一份：356_1 设成两车共有的方案 → gt1 也跟着变
	var shared := str(PaintSettings.schemes_for("356_1")[0])
	if not gt1_schemes.has(shared):
		_fail("selection: test assumes 356_1 first scheme %s is also in gt1's palette" % shared)
		return
	PaintSettings.set_current("356_1", shared)
	if PaintSettings.current("gt1") != shared:
		_fail("selection: one selection should be global (gt1 reads %s, set %s)" % [PaintSettings.current("gt1"), shared])
		return
	_ok("selection: one selection is shared by every car")

	# 5) cop 只有 M5 有：设给 M5 后，其它车色板里没有它 → 回落自己的第一个
	if PaintSettings.schemes_for("m5").has("cop"):
		PaintSettings.set_current("m5", "cop")
		if PaintSettings.current("m5") != "cop":
			_fail("selection: m5 cop did not stick (%s)" % PaintSettings.current("m5"))
			return
		if PaintSettings.current("gt1") != default_scheme:
			_fail("selection: gt1 should fall back to %s when the shared scheme is not in its palette (%s)" % [default_scheme, PaintSettings.current("gt1")])
			return
		_ok("selection: a scheme missing from a car's palette falls back to its default")

	# 6) 不落盘：settings.cfg 一个字节都不该动
	if FileAccess.get_file_as_string(GameSettings.PATH) != cfg_before:
		_fail("selection: paint selection must not write settings.cfg")
		return
	_ok("selection: selection never touches settings.cfg")
