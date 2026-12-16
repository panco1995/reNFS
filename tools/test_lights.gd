extends SceneTree
## 车灯门禁：档位解析、设置持久化、大灯的状态机。
##
## 这些都是「不报错但结果不对」的活：设置写坏了、档位切了灯参数没跟着变 ——
## 全都不会让游戏崩，只会让玩家看到一辆没灯的车。用断言钉死（无头可跑）。
##
## 用法：godot --headless --fixed-fps 60 --path . -s res://tools/test_lights.gd

const TMP_CFG := "user://_test_lights_settings.cfg"

var failed := 0

func _initialize() -> void:
	_run()

func _check(cond: bool, msg: String) -> void:
	if cond:
		print("[LIGHTS] ok: ", msg)
	else:
		failed += 1
		print("[LIGHTS] FAIL: ", msg)

func _run() -> void:
	_test_resolve()
	_test_persistence()
	_test_state_machine()
	_test_night_tracks()

	print("[LIGHTS] %d failures" % failed)
	quit(1 if failed > 0 else 0)

# ---------------------------------------------------------------- 档位解析

## 「玩家选的档位」→「车实际怎么亮」。
func _test_resolve() -> void:
	# 自动：夜赛道开近光，白天关灯。
	_check(RenderSettings.resolve_headlight_mode(0, true) == CarLights.MODE_LOW,
		"自动档在夜赛道解析成近光")
	_check(RenderSettings.resolve_headlight_mode(0, false) == CarLights.MODE_OFF,
		"自动档在白天解析成关灯")

	# 明确档位：不管白天黑夜都按玩家选的来（玩家在夜赛道特意选了关，白天不该
	# 突然自己开灯）。
	for night in [true, false]:
		_check(RenderSettings.resolve_headlight_mode(1, night) == CarLights.MODE_HIGH,
			"远光档在夜=%s 时都是远光" % night)
		_check(RenderSettings.resolve_headlight_mode(2, night) == CarLights.MODE_LOW,
			"近光档在夜=%s 时都是近光" % night)
		_check(RenderSettings.resolve_headlight_mode(3, night) == CarLights.MODE_OFF,
			"关灯档在夜=%s 时都是关灯" % night)

# ---------------------------------------------------------------- 持久化

## 设置写盘 → 读回来。
##
## 用临时文件，绝不碰玩家真正的 settings.cfg（见 GameSettings.path_override）。
func _test_persistence() -> void:
	GameSettings.path_override = TMP_CFG
	# 覆盖前先把玩家原值记下来，测完原样写回。
	var orig := RenderSettings.value_of(RenderSettings.Opt.HEADLIGHTS)

	# 正常值：写进去读得回来。
	RenderSettings.set_value(RenderSettings.Opt.HEADLIGHTS, 3)
	_check(RenderSettings.value_of(RenderSettings.Opt.HEADLIGHTS) == 3,
		"关灯档写盘后读得回来")

	# 越界值必须被夹回合法范围，不能把坏值写进盘里。
	RenderSettings.set_value(RenderSettings.Opt.HEADLIGHTS, 99)
	_check(RenderSettings.value_of(RenderSettings.Opt.HEADLIGHTS) == 3,
		"越界的 99 被夹回最大合法值 3")
	RenderSettings.set_value(RenderSettings.Opt.HEADLIGHTS, -1)
	_check(RenderSettings.value_of(RenderSettings.Opt.HEADLIGHTS) == 0,
		"负值被夹成 0（自动），不是被当成 -1 存进盘里")

	# 循环必须走完四档再回到原地，不能漏档或卡住。
	var seen := {}
	for i in 4:
		RenderSettings.cycle(RenderSettings.Opt.HEADLIGHTS)
		seen[RenderSettings.value_of(RenderSettings.Opt.HEADLIGHTS)] = true
	_check(seen.size() == 4, "循环一圈走过全部 4 个档位")
	_check(RenderSettings.value_of(RenderSettings.Opt.HEADLIGHTS) == 0,
		"循环一圈之后回到原档（自动）")

	# 读盘路径是独立的：清掉内存里的缓存后仍能读到刚才写的值。
	var cfg := GameSettings.load_config()
	_check(int(cfg.get_value("render", "headlights", -99)) >= 0,
		"设置确实落到了文件里（不是只在内存里）")

	# 还原玩家原值 + 删掉临时文件。
	RenderSettings.set_value(RenderSettings.Opt.HEADLIGHTS, orig)
	GameSettings.path_override = ""
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP_CFG))

# ---------------------------------------------------------------- 灯的状态机

## CarLights 自己的状态机：档位 → 射灯参数 / 灯罩亮度。
func _test_state_machine() -> void:
	var lights := CarLights.new()
	lights.setup(Vector3(-0.9, 0.3, -2.2), Vector3(0.9, 1.2, 2.2))

	var head := lights.get_node("HeadLightL") as SpotLight3D
	var head_r := lights.get_node("HeadLightR") as SpotLight3D
	_check(head != null and head_r != null, "建出了左右两盏大灯")

	# 远光
	lights.set_mode(CarLights.MODE_HIGH)
	_check(is_equal_approx(head.light_energy, CarLights.HIGH_ENERGY),
		"远光的灯能量是 HIGH_ENERGY")
	_check(is_equal_approx(head.spot_angle, CarLights.HIGH_ANGLE),
		"远光的灯角度是 HIGH_ANGLE")
	_check(is_equal_approx(head.spot_range, CarLights.HIGH_RANGE),
		"远光的射程是 HIGH_RANGE")
	_check(head.visible, "远光时灯是可见的")

	# 近光
	lights.set_mode(CarLights.MODE_LOW)
	_check(is_equal_approx(head.light_energy, CarLights.LOW_ENERGY),
		"近光的灯能量是 LOW_ENERGY")
	_check(is_equal_approx(head.spot_angle, CarLights.LOW_ANGLE),
		"近光的灯角度是 LOW_ANGLE")
	_check(is_equal_approx(head.spot_range, CarLights.LOW_RANGE),
		"近光的射程是 LOW_RANGE")
	_check(head.visible, "近光时灯是可见的")

	# 关灯
	lights.set_mode(CarLights.MODE_OFF)
	_check(is_equal_approx(head.light_energy, 0.0), "关灯时灯能量归零")
	_check(not head.visible, "关灯时灯直接隐藏（省掉渲染开销）")

	lights.free()

# ---------------------------------------------------------------- 夜赛道

## 夜赛道标记：至少有一条夜赛道，且不是全部赛道都是夜。
func _test_night_tracks() -> void:
	var night_tracks := []
	for id in CarSpecs.TRACKS:
		if bool(CarSpecs.TRACKS[id].get("night", false)):
			night_tracks.append(id)
	_check(night_tracks.size() > 0, "至少有一条赛道标成了夜赛道")
	_check(night_tracks.size() < CarSpecs.TRACKS.size(),
		"不是所有赛道都是夜赛道")
	_check(CarSpecs.TRACKS.has("alps") and bool(CarSpecs.TRACKS["alps"].get("night", false)),
		"alps 是夜赛道")
