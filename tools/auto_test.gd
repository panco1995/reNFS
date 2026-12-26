extends SceneTree
## End-to-end smoke test: boots the real main scene, clicks through the menu,
## drives with simulated input, checks reset / pause / exit flow and saves screenshots.
## Usage: godot --path . --resolution 1280x720 --fixed-fps 60 --script res://tools/auto_test.gd

const SHOT_DIR := "res://tools/shots/"

var main: Node
var failed := false

func _initialize() -> void:
	# 门禁的窗口挪到所有屏幕之外：别在用户面前弹窗（见 window_helper.gd）
	WindowHelper.prepare_for_test()
	# 界面语言固定英文：本机系统地区是 zh_Hans_CN，不固定的话启动就是中文界面，
	# 下面按英文文案写的断言会全红。force() 只改内存，不碰玩家的 settings.cfg。
	I18n.force("en")
	_run()

func _shot(name: String) -> void:
	# 无头模式没有渲染帧，frame_post_draw 永远不会触发；窗口被遮挡时也可能等不到。
	# 跳过截图便于快速跑逻辑回归（RENFS_TEST_NO_SHOTS=1 同理）。
	if DisplayServer.get_name() == "headless" or OS.has_environment("RENFS_TEST_NO_SHOTS"):
		return
	## 窗口被别的窗口盖住时 frame_post_draw 可能永远不触发，别死等。
	for i in 4:
		await process_frame
	var img := get_root().get_texture().get_image()
	var path := ProjectSettings.globalize_path(SHOT_DIR + name)
	img.save_png(path)
	print("[TEST] shot ", name)

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _log(msg: String) -> void:
	print("[TEST] ", msg)

func _check(cond: bool, msg: String) -> void:
	if not cond:
		failed = true
		_log("FAIL: " + msg)
	else:
		_log("ok: " + msg)

func _click_at(global_pos: Vector2) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = global_pos
	press.global_position = global_pos
	get_root().push_input(press)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = global_pos
	release.global_position = global_pos
	get_root().push_input(release)

func _tap_key(code: int) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = true
	Input.parse_input_event(ev)
	await process_frame
	var up := InputEventKey.new()
	up.physical_keycode = code
	up.keycode = code
	up.pressed = false
	Input.parse_input_event(up)
	await process_frame

func _wait_driving(max_frames: int = 1500) -> bool:
	var waited := 0
	while waited < max_frames:
		if main.state == 2 and main.session != null and main.session.is_active:
			return true
		await process_frame
		waited += 1
	return false

## 等起步倒计时结束（起点灯亮完 → GO，驾驶输入解锁）。按油门前必须先等它。
func _wait_go(session: RaceSession, max_frames: int = 900) -> bool:
	var waited := 0
	while session != null and not session.racing and waited < max_frames:
		await process_frame
		waited += 1
	return session != null and session.racing

## 选车页 3D 预览是异步加载的（线程读 GLB + 加载动画）：等到车模建好再断言 / 截图。
##
## 上限按**墙钟**算，不能按帧数：NO_SHOTS 快速模式（--disable-render-loop）下
## 600 帧只要 ~25 ms，而线程加载 GLB 要 300~500 ms —— 按帧数等会一帧帧瞬间烧完
## 提前退出，车模还没建好，换漆断言就拿到空材质（实测偶发红 3 条）。
func _wait_preview_ready(preview: Car3DPreview, max_ms: int = 15000) -> void:
	if preview == null:
		return
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < max_ms \
			and (preview.is_loading() or not preview.has_model()):
		await process_frame
	await process_frame

func _run() -> void:
	await process_frame
	_log("engine=" + str(Engine.get_version_info().string))
	var scene: PackedScene = load("res://scenes/main.tscn")
	if scene == null:
		_log("FAIL: cannot load main scene")
		quit(1)
		return
	main = scene.instantiate()
	get_root().add_child(main)
	await _frames(40)
	_check(main.state == 0, "boots into menu state")
	await _shot("test_menu.png")

	# ---------- Options 覆盖层：分类能切、选项能改值、标签文字跟着变
	var opt_btn := main.main_menu.find_child("Options", true, false) as Button
	_check(opt_btn != null, "main menu has an Options entry")
	if opt_btn != null:
		_click_at(opt_btn.get_global_rect().get_center())
	await _frames(10)
	var opt_panel = main._options
	_check(opt_panel != null and opt_panel.visible, "Options opens the options page")
	if opt_panel != null and opt_panel.visible:
		# 切到 Video 页（第三张分类标签）
		var opt_tabs: Array = opt_panel._tabs
		if opt_tabs.size() >= 3:
			_click_at((opt_tabs[2] as Control).get_global_rect().get_center())
		await _frames(8)
		_check(str(opt_panel._subtitle.text) == "Video Settings",
			"clicking a category tab switches the settings page (%s)" % opt_panel._subtitle.text)
		# 点第一行（Video 页第一行是 Glow）：值要变，行里的文字也要跟着变
		var glow_before: int = RenderSettings.value_of(RenderSettings.Opt.GLOW)
		var opt_rows: Array = opt_panel._rows
		if opt_rows.size() > 0:
			var row = opt_rows[0]
			_click_at(row.get_global_rect().get_center())
			await _frames(8)
			_check(RenderSettings.value_of(RenderSettings.Opt.GLOW) != glow_before,
				"clicking a setting row changes the value")
			var want := "On" if RenderSettings.value_of(RenderSettings.Opt.GLOW) == 0 else "Off"
			_check(str(row._value.text) == want,
				"the setting row label follows the value (%s)" % str(row._value.text))
			# 还原：门禁不该把用户的画质设置改了
			RenderSettings.set_value(RenderSettings.Opt.GLOW, glow_before)
			opt_panel._refresh_values()
		# ---- Keys 页：点格子收键 → 改键 → 落盘 → 重启还原 → 清空 → 取消 → 恢复默认
		# 门禁验完要把玩家原来的键位还回去，先存一份；
		# 验的时候从出厂键位起步（玩家自己改过键也不该让门禁变红）。
		var saved_bindings: Dictionary = GameSettings.load_bindings()
		KeyBindings.reset_all()
		if opt_tabs.size() >= 5:
			_click_at((opt_tabs[4] as Control).get_global_rect().get_center())
		await _frames(8)
		_check(str(opt_panel._subtitle.text) == "Key Bindings",
			"the Keys tab shows the Key Bindings page (%s)" % opt_panel._subtitle.text)
		if opt_panel._rows.size() >= 8:
			var krow = opt_panel._rows[0]   # 第一行是 Throttle
			# 键位格在行内 (346..486)，点格子中心
			var cell0: Vector2 = (krow as Control).get_global_rect().position + Vector2(416, 18)
			_check(KeyBindings.current("throttle").size() == 2,
				"throttle starts with two keys bound (%s)" % str(KeyBindings.current("throttle")))
			# 点第一格进收键，按 Y → 槽位 0 换成 Y
			_click_at(cell0)
			await _frames(6)
			_check(not str(opt_panel._capturing_action).is_empty(),
				"clicking a key cell starts capturing a key")
			await _tap_key(KEY_Y)
			await _frames(6)
			var after_codes: Array = KeyBindings.current("throttle")
			_check(after_codes.size() == 2 and int(after_codes[0]) == KEY_Y,
				"pressing Y rebinds throttle key 1 to Y (%s)" % str(after_codes))
			_check(str(krow._cells[0].text) == "Y",
				"the key cell label follows the new key (%s)" % str(krow._cells[0].text))
			# 落盘 + 重启还原：抹掉 InputMap 再 register_all()，要能读回 Y
			var persisted: Array = GameSettings.load_bindings().get("throttle", [])
			_check(persisted.size() == 2 and int(persisted[0]) == KEY_Y,
				"the new binding is written to settings.cfg (%s)" % str(persisted))
			InputMap.action_erase_events("throttle")
			KeyBindings.register_all()
			var reloaded: Array = KeyBindings.current("throttle")
			_check(reloaded.size() == 2 and int(reloaded[0]) == KEY_Y,
				"the saved binding is applied again after a reload (%s)" % str(reloaded))
			# 同一格再按同一个键 = 清空这一格
			_click_at(cell0)
			await _frames(6)
			await _tap_key(KEY_Y)
			await _frames(6)
			_check(KeyBindings.current("throttle").size() == 1,
				"pressing the same key again clears that slot (%s)" % str(KeyBindings.current("throttle")))
			# 收键期间按 Esc = 取消：绑定不动，面板也不关
			_click_at(cell0)
			await _frames(6)
			var before_esc: Array = KeyBindings.current("throttle")
			await _tap_key(KEY_ESCAPE)
			await _frames(6)
			_check(opt_panel.visible and KeyBindings.current("throttle") == before_esc,
				"Esc cancels the capture without closing the panel")
			# RESET TO DEFAULTS 行（末尾那行）：键位回到出厂
			var reset_row = opt_panel._rows[opt_panel._rows.size() - 1]
			_click_at((reset_row as Control).get_global_rect().get_center())
			await _frames(8)
			var reset_codes: Array = KeyBindings.current("throttle")
			_check(reset_codes.size() == 2 and int(reset_codes[0]) == KEY_W,
				"RESET TO DEFAULTS puts the default keys back (%s)" % str(reset_codes))
		# 还原玩家原本的自定义键位
		GameSettings.save_bindings(saved_bindings)
		KeyBindings.register_all()
		# 点左下角的 BACK 按钮关掉设置页（走真实按钮，不直接 emit 信号）
		_click_at(opt_panel._back_btn.get_global_rect().get_center())
	await _frames(8)
	_check(main.state == 0 and not main._options.visible,
		"the BACK button closes Options and returns to the main menu")

	# ---------- 再开一次，点右下角的 APPLY 按钮
	_click_at(opt_btn.get_global_rect().get_center())
	await _frames(10)
	var opt_panel2 = main._options
	if opt_panel2 != null and opt_panel2.visible:
		_click_at(opt_panel2._apply_btn.get_global_rect().get_center())
	await _frames(8)
	_check(main.state == 0 and not main._options.visible,
		"the APPLY button closes Options and returns to the main menu")

	# ---------- i18n：翻译表完整性 / 系统地区映射 / 设置页切语言
	# 三张表的 key 必须一一对齐、值不能空白（漏翻或空串在界面上要么空白要么露 key）
	var en_tab: Dictionary = I18n.table("en")
	_check(en_tab.size() > 0, "the English locale table loads (%d keys)" % en_tab.size())
	for code in I18n.SUPPORTED:
		var tab: Dictionary = I18n.table(code)
		var missing: Array = []
		var extra: Array = []
		var blank: Array = []
		for k in en_tab.keys():
			if not tab.has(k):
				missing.append(k)
			elif str(tab[k]).strip_edges() == "":
				blank.append(k)
		for k in tab.keys():
			if not en_tab.has(k):
				extra.append(k)
		_check(tab.size() > 0 and missing.is_empty() and extra.is_empty() and blank.is_empty(),
			"locale %s matches en.json (missing=%s extra=%s blank=%s)" % [code, str(missing), str(extra), str(blank)])
	_check(I18n.t("no.such.key.at.all") == "no.such.key.at.all",
		"an unknown key falls back to the key name")
	# 系统地区 → 语言（纯函数）：zh* → 简体中文，ja* → 日文，其余 → 英文
	_check(I18n.detect("zh_Hans_CN") == "zh_CN" and I18n.detect("zh_TW") == "zh_CN",
		"zh locales detect as Simplified Chinese")
	_check(I18n.detect("ja_JP") == "ja" and I18n.detect("ja") == "ja",
		"ja locales detect as Japanese")
	_check(I18n.detect("en_US") == "en" and I18n.detect("de_DE") == "en",
		"other locales detect as English")

	# 设置页的 Language 分类：点行循环切语言 → 整页重挂 → 写盘
	var saved_cfg: ConfigFile = GameSettings.load_config()
	var saved_has_lang: bool = saved_cfg.has_section_key("language", "code")
	var saved_lang: String = str(saved_cfg.get_value("language", "code", ""))
	_click_at(opt_btn.get_global_rect().get_center())
	await _frames(10)
	var lp = main._options
	_check(lp != null and lp.visible, "Options reopens for the language test")
	if lp != null and lp.visible:
		var lang_tabs: Array = lp._tabs
		_check(lang_tabs.size() >= 6, "Options has a Language tab (%d tabs)" % lang_tabs.size())
		if lang_tabs.size() >= 6:
			_click_at((lang_tabs[5] as Control).get_global_rect().get_center())
		await _frames(8)
		_check(str(lp._subtitle.text) == "Language Settings",
			"the Language tab shows the language page (%s)" % str(lp._subtitle.text))
		_check(lp._rows.size() == 1 and str(lp._rows[0]._value.text) == "English",
			"the language row starts on English")
		# 点行（右半边）= 下一档：English → 简体中文
		_click_at((lp._rows[0] as Control).get_global_rect().get_center())
		await _frames(10)
		_check(I18n.lang() == "zh_CN", "stepping the language row switches to zh_CN (%s)" % I18n.lang())
		_check(str(lp._subtitle.text) == "语言设置" and str(lp._rows[0]._value.text) == "简体中文",
			"the options page is rebuilt in Chinese (%s / %s)" % [str(lp._subtitle.text), str(lp._rows[0]._value.text)])
		_check(GameSettings.get_language() == "zh_CN",
			"the chosen language is written to settings.cfg (%s)" % GameSettings.get_language())
		var zh_opt := main.main_menu.find_child("Options", true, false) as MenuItem
		_check(zh_opt != null and str(zh_opt._label.text) == "选项",
			"the main menu behind the panel follows the language (%s)" % (str(zh_opt._label.text) if zh_opt != null else "missing"))
		_check(KeyBindings.key_name(KEY_SPACE) == "空格",
			"key names are translated too (%s)" % KeyBindings.key_name(KEY_SPACE))
		# 再点一下：简体中文 → 日本語
		_click_at((lp._rows[0] as Control).get_global_rect().get_center())
		await _frames(10)
		_check(I18n.lang() == "ja" and str(lp._subtitle.text) == "言語設定",
			"stepping again switches to Japanese (%s / %s)" % [I18n.lang(), str(lp._subtitle.text)])
		# 再点一下：日本語 → 绕回 English
		_click_at((lp._rows[0] as Control).get_global_rect().get_center())
		await _frames(10)
		_check(I18n.lang() == "en" and str(lp._subtitle.text) == "Language Settings",
			"stepping once more wraps back to English (%s / %s)" % [I18n.lang(), str(lp._subtitle.text)])
		_click_at(lp._back_btn.get_global_rect().get_center())
	await _frames(8)
	_check(main.state == 0 and not main._options.visible,
		"the BACK button closes Options after the language test")
	# 还原玩家的语言设置（门禁不该改用户选过的语言）
	var restore_cfg: ConfigFile = GameSettings.load_config()
	if saved_has_lang:
		restore_cfg.set_value("language", "code", saved_lang)
	elif restore_cfg.has_section("language"):
		restore_cfg.erase_section("language")
	GameSettings.save_config(restore_cfg)
	I18n.force("en")

	# ---------- session 1: atoll + gt1
	main._on_start_requested("atoll", "gt1")
	var ok := await _wait_driving()
	_check(ok, "atoll/gt1 session loaded")
	if not ok:
		quit(1)
		return
	var s = main.session
	var v: Vehicle = s.vehicle
	await _frames(150)  # let suspension settle (2.5s)
	_log("settle: pos=%s speed=%.2f contact=%d gear=%d" % [str(v.global_position), v.speed, v.get_wheel_contact_count(), v.current_gear])
	_check(v.get_wheel_contact_count() >= 3, "all wheels rest on the road (contacts=%d)" % v.get_wheel_contact_count())
	_check(v.global_position.distance_to(s.spawn_point) < 3.0, "car stays near spawn while idle (dist=%.2f)" % v.global_position.distance_to(s.spawn_point))
	await _shot("test_auto_idle.png")

	# --- 画质设置真的落到环境里
	#
	# 菜单上写着「开」、画面里没有 —— 这是最容易被忽略的一类坏：设置项接上了，
	# 但环境没跟着变（或者环境被别的 WorldEnvironment 抢了）。这里逐项核对。
	var we := s.get_node_or_null("WorldEnvironment") as WorldEnvironment
	_check(we != null and we.environment != null, "the session has an environment")
	if we != null and we.environment != null:
		_check(we.environment.ssr_enabled == RenderSettings.ssr_enabled(),
			"the screen-space reflections follow the setting (%s)" % str(we.environment.ssr_enabled))
		_check(we.environment.ssao_enabled == RenderSettings.ssao_enabled(),
			"the ambient occlusion follows the setting (%s)" % str(we.environment.ssao_enabled))
		_check(we.environment.glow_enabled == RenderSettings.glow_enabled(),
			"the glow follows the setting (%s)" % str(we.environment.glow_enabled))
		_check(we.environment.volumetric_fog_enabled == RenderSettings.volumetric_fog_enabled(),
			"the volumetric fog follows the setting (%s)" % str(we.environment.volumetric_fog_enabled))
		_check(we.environment.background_mode == Environment.BG_SKY,
			"the sky is the background (%d)" % int(we.environment.background_mode))
	_check(get_root().msaa_3d == RenderSettings.msaa_level(),
		"the anti-aliasing follows the setting (%d)" % int(get_root().msaa_3d))

	# 起步倒计时：倒计时结束（灯全灭 = GO）才给驱动输入
	_check(await _wait_go(s), "atoll/gt1: the start countdown ends before the car drives")
	Input.action_press("throttle")
	var peak_speed := 0.0
	for i in 6:
		await _frames(60)
		_log("t+%ds speed=%.1f km/h gear=%d rpm=%.0f pos=%s" % [i + 1, v.speed * 3.6, v.current_gear, v.motor_rpm, str(v.global_position.snapped(Vector3(0.1, 0.1, 0.1)))])
		peak_speed = maxf(peak_speed, v.speed * 3.6)
		if i == 3:
			await _shot("test_auto_drive.png")
	# 取整段里的峰值而不是末速：车一路直行（测试不转向）在弯道里冲出路肩、
	# 撞上护栏时末速会掉下来，但那不是"加速失败"。
	_check(peak_speed > 60.0, "car accelerates under throttle (peak %.1f km/h)" % peak_speed)

	# steer test (short input while moving fast)
	var yaw_before: float = v.global_transform.basis.get_euler().y
	Input.action_press("steer_left")
	await _frames(22)
	Input.action_release("steer_left")
	await _frames(10)
	var yaw_after: float = v.global_transform.basis.get_euler().y
	_log("steer: yaw %.3f -> %.3f speed=%.1f" % [yaw_before, yaw_after, v.speed * 3.6])
	_check(absf(angle_difference(yaw_before, yaw_after)) > 0.02, "steering changes heading")
	Input.action_press("steer_right")
	await _frames(20)
	Input.action_release("steer_right")
	await _shot("test_auto_turn.png")

	# brake to stop: release as soon as the car is nearly stopped, since GEVP's
	# automatic gearbox engages reverse if the brake pedal stays held at a standstill.
	Input.action_release("throttle")
	Input.action_press("brake")
	var brake_speed := 999.0
	var speed_before_brake: float = v.speed * 3.6
	for i in 45:
		await _frames(6)
		brake_speed = v.speed * 3.6
		if brake_speed < 4.0 and i > 4:
			break
	Input.action_release("brake")
	await _frames(20)
	_log("after brake: speed=%.1f km/h at release=%.1f gear=%d pos=%s" % [v.speed * 3.6, brake_speed, v.current_gear, str(v.global_position.snapped(Vector3(0.1, 0.1, 0.1)))])
	# 除了"基本停住"也接受"速度至少腰斩"（撞过护栏的车不一定能平稳刹停）
	_check(brake_speed < 12.0 or brake_speed < speed_before_brake * 0.5, "brakes slow the car (%.1f -> %.1f km/h)" % [speed_before_brake, brake_speed])
	var moved_dist: float = v.global_position.distance_to(s.spawn_point)
	_check(moved_dist > 30.0, "car travelled away from spawn before reset tests (%.1f m)" % moved_dist)

	# pause via real Esc key, then walk the three-button pause menu
	await _tap_key(KEY_ESCAPE)
	await _frames(8)
	_check(main.state == 3 and paused, "Esc key pauses the game")
	await _shot("test_auto_pause.png")

	# 「设置」→ 进设置页（跟主菜单点 OPTIONS 是同一个页面实例）；
	# 设置页的 BACK 关掉后要回到暂停菜单，不是回主菜单。
	_click_at(main.pause_ui._btn_options.get_global_rect().get_center())
	await _frames(10)
	_check(main._options != null and main._options.visible,
		"the pause menu OPTIONS button opens the settings page")
	await _shot("test_auto_pause_options.png")
	_click_at(main._options._back_btn.get_global_rect().get_center())
	await _frames(10)
	_check(not main._options.visible and main.pause_ui.visible,
		"closing the settings page returns to the pause menu")

	# 「继续游戏」→ 回到驾驶
	_click_at(main.pause_ui._btn_resume.get_global_rect().get_center())
	await _frames(10)
	_check(main.state == 2 and not paused, "the pause menu RESUME button resumes the drive")

	# drive a bit, then press the physical R key to reset
	Input.action_press("throttle")
	await _frames(150)
	Input.action_release("throttle")
	var before_r: float = v.global_position.distance_to(s.spawn_point)
	_check(before_r > 8.0, "car moved before R-key reset (%.1f m)" % before_r)
	await _tap_key(KEY_R)
	await _frames(40)
	_log("after R key: pos=%s dist=%.2f" % [str(v.global_position), v.global_position.distance_to(s.spawn_point)])
	_check(v.global_position.distance_to(s.spawn_point) < 3.0, "R key resets the car to spawn")
	await _shot("test_auto_reset.png")

	# out-of-world: the car must NOT be teleported back to spawn on its own.
	# Dropping below spawn - 45 m used to trigger an automatic reset, which
	# also fired by mistake whenever the track dipped far below the spawn point.
	var rid := v.get_rid()
	var oow := v.global_transform
	oow.origin.y = s.spawn_point.y - 60.0
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM, oow)
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
	v.global_transform = oow
	await _frames(45)
	_log("after out-of-world drop: pos=%s dist=%.2f" % [str(v.global_position), v.global_position.distance_to(s.spawn_point)])
	_check(v.global_position.y < s.spawn_point.y - 40.0, "falling out of the world does not auto-reset (y=%.1f)" % v.global_position.y)
	await _tap_key(KEY_R)
	await _frames(40)
	_check(v.global_position.distance_to(s.spawn_point) < 3.0, "R key still recovers the car from out of the world")

	# reverse test from a standstill
	#
	# Put the car in the middle of the circuit first: the route starts at the
	# spawn point, so reversing there drives off the end of the road.
	var route := MapAsset.route(s.map_id)
	var cl: Array = route.get("centerline", [])
	if cl.size() > 10:
		var mid := int(cl.size() * 0.4)
		var p_mid: Array = cl[mid]
		var p_prev: Array = cl[maxi(mid - 1, 0)]
		var p_next: Array = cl[mini(mid + 1, cl.size() - 1)]
		var fwd := Vector3(float(p_next[0]) - float(p_prev[0]), 0.0,
			float(p_next[2]) - float(p_prev[2])).normalized()
		var xf := Transform3D(Basis(Vector3.UP, atan2(-fwd.x, -fwd.z)),
			Vector3(float(p_mid[0]), float(p_mid[1]), float(p_mid[2])) + Vector3(0.0, 0.25, 0.0))
		s.place_car(xf)
		await _frames(45)
	Input.action_press("brake")
	await _frames(330)
	_log("reverse: speed=%.1f km/h gear=%d" % [v.speed * 3.6, v.current_gear])
	await _shot("test_auto_reverse.png")
	Input.action_release("brake")
	_check(v.current_gear == -1, "holding brake at a stop engages reverse (gear=%d)" % v.current_gear)
	# throttle while reversing brakes first, then selects a forward gear
	Input.action_press("throttle")
	await _frames(320)
	Input.action_release("throttle")
	await _frames(30)
	_log("after forward again: gear=%d speed=%.1f" % [v.current_gear, v.speed * 3.6])
	_check(v.current_gear >= 1, "throttle from reverse selects a forward gear (gear=%d)" % v.current_gear)

	# Esc toggles pause on/off
	await _tap_key(KEY_ESCAPE)
	await _frames(6)
	_check(main.state == 3 and paused, "Esc pauses again")
	await _tap_key(KEY_ESCAPE)
	await _frames(6)
	_check(main.state == 2 and not paused, "Esc resumes the drive")

	# Restart Race：暂停菜单里重开同一局 —— 同赛道 + 同车，车回出发点
	await _tap_key(KEY_ESCAPE)
	await _frames(6)
	var old_session = main.session
	_click_at(main.pause_ui._btn_restart.get_global_rect().get_center())
	await _frames(20)
	var ok_restart := await _wait_driving()
	_check(ok_restart, "Restart Race reloads the race")
	_check(main.session != null and main.session != old_session,
		"Restart Race builds a new session")
	_check(main.session != null and main.session.map_id == "atoll"
			and main.session.car_id == "gt1",
		"Restart Race keeps the same track and car")

	# exit to menu via pause menu button
	await _tap_key(KEY_ESCAPE)
	await _frames(6)
	_click_at(main.pause_ui._btn_exit.get_global_rect().get_center())
	await _frames(30)
	_check(main.state == 0 and main.session == null, "pause menu exit returns to menu and frees session")

	# ---------- 主菜单 → 选地图页 → 下一步 → 选车页 → 开赛：真实鼠标点全程
	var quick := main.main_menu.find_child("QuickRace", true, false) as Button
	_check(quick != null, "main menu has a Quick Race entry")
	if quick != null:
		_click_at(quick.get_global_rect().get_center())
	await _frames(8)
	_check(main.map_select.visible and not main.main_menu.visible, "Quick Race opens the map select screen")
	_check(main.map_select._weather_tiles.size() == CarSpecs.weathers_of("atoll").size()
		and main.map_select.selected_weather == CarSpecs.default_weather("atoll"),
		"the weather tiles start on the map default (%s)" % main.map_select.selected_weather)
	await _shot("test_map_select.png")
	var atoll_btn: Control = main.map_select._list.item_of("atoll")
	_check(atoll_btn != null, "map select has an atoll entry")
	if atoll_btn != null:
		_click_at(atoll_btn.get_global_rect().get_center())
	await _frames(4)
	_check(main.selected_track == "atoll", "clicking the atoll entry selects it (selected=%s)" % main.selected_track)
	await _shot("test_map_atoll.png")
	# 天气：点“日落”图标卡，主流程同步天气并开赛用这档
	var sunset_btn: Control = main.map_select._weather_tiles.get("sunset", null) as Control
	_check(sunset_btn != null, "map select has a sunset weather tile")
	if sunset_btn != null:
		_click_at(sunset_btn.get_global_rect().get_center())
	await _frames(4)
	_check(main.selected_weather == "sunset",
		"clicking the sunset weather selects it (selected=%s)" % main.selected_weather)
	await _shot("test_map_atoll_sunset.png")
	# 地图选完点下一步 → 选车页
	_click_at(main.map_select._next_btn.get_global_rect().get_center())
	await _frames(8)
	_check(main.car_select.visible and not main.map_select.visible, "NEXT opens the car select screen")
	var preview: Car3DPreview = main.car_select._preview
	await _wait_preview_ready(preview)
	await _shot("test_car_select.png")
	var c996_btn: Control = main.car_select._list.item_of("996")
	_check(c996_btn != null, "car select has a 996 entry")
	if c996_btn != null:
		_click_at(c996_btn.get_global_rect().get_center())
	await _frames(4)
	_check(main.selected_car == "996", "clicking the 996 entry selects it (selected=%s)" % main.selected_car)
	# 换车是异步加载的（加载动画在展台上转圈），等 996 车模建好再验换漆
	await _wait_preview_ready(main.car_select._preview)
	# 点色板：3D 车模要当场换漆。车色不落盘，选完只存在内存里 ——
	# 门禁验完把它清回默认色，别把后面开赛那段的颜色改了。
	# 色板第一项固定是原厂配色（GLB 原始车漆色），后面才是可换方案。
	var chip_row: HBoxContainer = main.car_select._chip_row
	var factory_mat := preview.paint_material()
	var factory_col: Color = factory_mat.albedo_color if factory_mat != null else Color.WHITE
	_check(PaintSettings.current("996") == PaintSettings.FACTORY,
		"a freshly selected car starts on the factory paint")
	_check(factory_mat != null and factory_mat.albedo_color.is_equal_approx(preview.factory_color()),
		"factory paint shows the GLB original colour")
	var target_paint := str(PaintSettings.schemes_for("996")[1])
	if chip_row.get_child_count() >= 3:
		_click_at(chip_row.get_child(2).get_global_rect().get_center())
	await _frames(8)
	_check(PaintSettings.current("996") == target_paint,
		"clicking a colour chip switches the paint scheme (%s)" % target_paint)
	var paint_mat := preview.paint_material()
	var want_col: Color = CarSpecs.PAINT_SCHEMES[target_paint].color
	_check(paint_mat != null and paint_mat.albedo_color.is_equal_approx(want_col),
		"the 3D preview repaints when a colour chip is clicked")
	# 点第一块（原厂配色）：还原 GLB 原始车漆色
	if chip_row.get_child_count() >= 2:
		_click_at(chip_row.get_child(1).get_global_rect().get_center())
	await _frames(8)
	_check(PaintSettings.current("996") == PaintSettings.FACTORY,
		"clicking the first chip switches back to the factory paint")
	paint_mat = preview.paint_material()
	_check(paint_mat != null and paint_mat.albedo_color.is_equal_approx(factory_col),
		"the factory chip restores the original paint colour")
	PaintSettings.clear_all()
	preview.set_paint(PaintSettings.current("996"))
	_check(PaintSettings.current("996") == str(PaintSettings.schemes_for("996")[0]),
		"clearing the paint selection falls back to the default colour")
	# 车选完点开始游戏 → 开赛
	_click_at(main.car_select._start_btn.get_global_rect().get_center())

	ok = await _wait_driving()
	_check(ok, "clicking start loads the clicked selection")
	if ok:
		s = main.session
		v = s.vehicle
		_check(s.map_id == "atoll" and s.car_id == "996", "session uses atoll + 996 Turbo (%s/%s)" % [s.map_id, s.car_id])
		_check(s.weather_id == "sunset", "session uses the chosen sunset weather (%s)" % s.weather_id)
		await _frames(150)
		_log("atoll settle: pos=%s contact=%d spawn=%s" % [str(v.global_position), v.get_wheel_contact_count(), str(s.spawn_point)])
		_check(v.get_wheel_contact_count() >= 3, "atoll: wheels rest on the road (contacts=%d)" % v.get_wheel_contact_count())
		await _shot("test_atoll_idle.png")
		_check(await _wait_go(s), "atoll: the start countdown ends before the car drives")
		Input.action_press("throttle")
		for i in 4:
			await _frames(60)
			_log("atoll t+%ds speed=%.1f km/h gear=%d rpm=%.0f pos=%s" % [i + 1, v.speed * 3.6, v.current_gear, v.motor_rpm, str(v.global_position.snapped(Vector3(0.1, 0.1, 0.1)))])
			if i == 2:
				await _shot("test_atoll_drive.png")
		Input.action_release("throttle")
		# 出生点在主直道上（12 m 宽、笔直），全油门 4 s 应该已经跑出去很远；
		# 用"确实驶离出生点"判定加速，而不是某一瞬间的速度。
		var atoll_travelled: float = v.global_position.distance_to(s.spawn_point)
		_check(atoll_travelled > 15.0, "atoll: car drives away from spawn under throttle (%.1f m, %.1f km/h)" % [atoll_travelled, v.speed * 3.6])

	# ---------- per-car sweep: every car loads, rests on its wheels and drives
	# 3 s 全油门后的最低速度门槛（km/h）：按各车动力水平给（双涡轮 / 纯电都远超
	# 门槛，1.8L 自吸普桑 ~30 km/h，门槛只是兜底）。
	const MIN_SPEED := {"gt1": 45.0, "996": 40.0, "f40": 45.0, "model_y": 40.0, "santana": 18.0}
	await _tap_key(KEY_ESCAPE)
	await _frames(8)
	_click_at(main.pause_ui._btn_exit.get_global_rect().get_center())
	await _frames(30)
	_check(main.state == 0 and main.session == null, "back in the menu before the per-car sweep")

	for cid in CarSpecs.CAR_ORDER:
		main._on_start_requested("atoll", cid)
		var ok_car := await _wait_driving()
		_check(ok_car, "%s: session loads on atoll" % cid)
		if not ok_car:
			continue
		var sc = main.session
		var vc: Vehicle = sc.vehicle
		await _frames(120)
		var contacts: int = vc.get_wheel_contact_count()
		var idle_dist: float = vc.global_position.distance_to(sc.spawn_point)
		_log("%s: contact=%d idle_dist=%.2f mass=%.0f" % [cid, contacts, idle_dist, vc.mass])
		_check(contacts >= 3, "%s: wheels rest on the road (contacts=%d)" % [cid, contacts])
		_check(idle_dist < 3.0, "%s: car stays near spawn while idle (dist=%.2f)" % [cid, idle_dist])
		_check(await _wait_go(sc), "%s: the start countdown ends before the car drives" % cid)
		Input.action_press("throttle")
		var launch_frames := -1
		for i in 180:
			await process_frame
			if launch_frames < 0 and vc.speed * 3.6 > 0.5:
				launch_frames = i + 1
		Input.action_release("throttle")
		await _frames(10)
		var floor_speed: float = MIN_SPEED.get(cid, 20.0)
		var travelled: float = vc.global_position.distance_to(sc.spawn_point)
		_log("%s: launch %.2fs, after 3s throttle speed=%.1f km/h gear=%d rpm=%.0f travelled=%.1f m" % [cid, launch_frames / 60.0, vc.speed * 3.6, vc.current_gear, vc.motor_rpm, travelled])
		# 起步响应：离合器从怠速渐进接合，踩下油门后 0.7s 内车必须已经动起来
		# （旧逻辑要等发动机空转到 clutch_out_rpm 才接合）。
		_check(launch_frames > 0 and launch_frames <= 42, "%s: starts moving within 0.7s of throttle (%.2fs)" % [cid, launch_frames / 60.0])
		_check(travelled > 5.0, "%s: drives away from spawn under throttle (%.1f m)" % [cid, travelled])
		_check(vc.speed * 3.6 > floor_speed, "%s: accelerates under throttle (%.1f km/h, floor %.0f)" % [cid, vc.speed * 3.6, floor_speed])
		await _shot("test_car_%s.png" % cid)
		await _tap_key(KEY_ESCAPE)
		await _frames(8)
		_click_at(main.pause_ui._btn_exit.get_global_rect().get_center())
		await _frames(30)
		_check(main.state == 0 and main.session == null, "%s: returns to the menu" % cid)

	_log("RESULT: " + ("FAILED" if failed else "ALL PASSED"))
	quit(1 if failed else 0)
