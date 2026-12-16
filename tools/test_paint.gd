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
## 4) 持久化：写进去读得回来；不存在的方案 id 回落成第一个（不写坏数据）。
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
	# 配色是写进设置文件的，测完必须还原 —— 不然门禁把玩家的车漆改了。
	var saved: Dictionary = {}
	for cid in CAR_ORDER:
		saved[cid] = PaintSettings.current(cid)

	for cid in CAR_ORDER:
		_test_car(cid)

	_test_persistence()

	for cid in CAR_ORDER:
		PaintSettings.set_current(cid, str(saved[cid]))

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


func saved_scheme(cid: String, schemes: Array) -> String:
	return str(schemes[0])



## 持久化往返 + 非法值回落
func _test_persistence() -> void:
	var cid := "gt1"
	var schemes: Array = PaintSettings.schemes_for(cid)
	if schemes.size() < 2:
		_fail("gt1: need at least 2 schemes to test persistence")
		return
	var target := str(schemes[schemes.size() - 1])
	PaintSettings.set_current(cid, target)
	if PaintSettings.current(cid) != target:
		_fail("persistence: wrote %s but read %s" % [target, PaintSettings.current(cid)])
		return
	_ok("persistence: %s round-trips" % target)

	# 不存在的方案：不该写进盘，也不该读出来
	PaintSettings.set_current(cid, "no_such_scheme")
	if PaintSettings.current(cid) != target:
		_fail("persistence: illegal scheme id was written")
		return
	_ok("persistence: illegal scheme id rejected")

	# 换车：每辆车各存一份，不能串
	PaintSettings.set_current("356_1", str(schemes[0]))
	if PaintSettings.current("gt1") != target:
		_fail("persistence: setting 356_1 changed gt1")
		return
	_ok("persistence: per-car schemes stay separate")
