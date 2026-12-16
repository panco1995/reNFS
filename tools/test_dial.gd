extends SceneTree
## 速度表盘门禁：指针角度与刻度数值的映射。
##
## 表盘画反了不会报错 —— 程序照跑，物理照跑，只是「指针指的位置跟数字对不上」，
## 只有看图才发现。所以用断言钉死映射关系（无头可跑）。
##
## 用法：godot --headless --fixed-fps 60 --path . -s res://tools/test_dial.gd

var failed := 0

func _initialize() -> void:
	_run()

func _check(cond: bool, msg: String) -> void:
	if cond:
		print("[DIAL] ok: ", msg)
	else:
		failed += 1
		print("[DIAL] FAIL: ", msg)

func _run() -> void:
	var start_a := deg_to_rad(Speedometer.START_DEG)
	var end_a := start_a + deg_to_rad(Speedometer.SWEEP_DEG)

	# --- 起点与终点：0 速在左下，满程在右下，扇形跨过顶部
	_check(is_equal_approx(Speedometer.needle_angle(0.0), start_a),
		"0 km/h 的指针在弧的起点（左下 %.0f°）" % Speedometer.START_DEG)
	_check(is_equal_approx(Speedometer.needle_angle(1.0), end_a),
		"满程的指针在弧的终点（右下 %.0f°）" % (Speedometer.START_DEG + Speedometer.SWEEP_DEG))

	# --- 方向：速度越大，指针顺时针往上走（角度单调递增）
	var mono := true
	var prev := Speedometer.needle_angle(0.0)
	for i in range(1, 101):
		var a := Speedometer.needle_angle(float(i) / 100.0)
		if a <= prev:
			mono = false
			break
		prev = a
	_check(mono, "速度从 0 到满程，指针角度单调递增（顺时针）")

	# --- 半程指针在正上方（弧的中点）
	var half := Speedometer.needle_angle(0.5)
	_check(absf(half - deg_to_rad(270.0)) < 0.001,
		"半速时指针在正上方（270°）")

	# --- 刻度数值：0 到满程共 9 个刻度位，数字要是整十（表盘上才排得齐）
	var values_ok := true
	var round_ok := true
	for i in 9:
		var v := Speedometer.tick_value(i)
		if not is_equal_approx(v, Speedometer.MAX_KMH * float(i) / 8.0):
			values_ok = false
		if absf(v - roundf(v)) > 0.001:
			round_ok = false
	_check(values_ok, "9 个刻度的速度值线性铺满 0..%d" % int(Speedometer.MAX_KMH))
	_check(round_ok, "刻度数字都是整数（表盘上排得齐）")
	_check(is_equal_approx(Speedometer.tick_value(8), Speedometer.MAX_KMH),
		"最后一个刻度正好是满程")

	# --- 指针和刻度必须是同一套角度：速度落在某个刻度上时，指针正好压住它
	var aligned := true
	for i in 9:
		var v := Speedometer.tick_value(i)
		var by_ratio := Speedometer.needle_angle(v / Speedometer.MAX_KMH)
		var by_tick := start_a + deg_to_rad(Speedometer.SWEEP_DEG) * (float(i) / 8.0)
		if absf(by_ratio - by_tick) > 0.0001:
			aligned = false
	_check(aligned, "指针角度与刻度角度用的是同一套换算（速度落在刻度上时指针压住刻度）")

	print("[DIAL] %d failures" % failed)
	quit(1 if failed > 0 else 0)
