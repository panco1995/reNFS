extends SceneTree
## 音频门禁：总线 / BGM 切换与随机 / 音量设置 / UI 音效 / 车辆音效。
##
## 为什么要有这道门禁：音频配错了不会报任何错 —— 采样路径写错、总线没建、
## MP3 还开着 loop 导致三首竞速曲永远只放一首、音量设置没接到总线上……
## 全是「静悄悄没声音 / 行为不对」，只能靠断言钉住。
##
## 用法：godot --headless --fixed-fps 60 --path . -s res://tools/test_audio.gd

var failed := 0
var main: Node

func _initialize() -> void:
	WindowHelper.prepare_for_test()
	I18n.force("en")
	_run()


func _log(msg: String) -> void:
	print("[AUDIO] ", msg)


func _check(cond: bool, msg: String) -> void:
	if cond:
		_log("ok: " + msg)
	else:
		failed += 1
		_log("FAIL: " + msg)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _wait_driving(max_frames: int = 2000) -> bool:
	var waited := 0
	while waited < max_frames:
		if main.state == 2 and main.session != null and main.session.is_active:
			return true
		await process_frame
		waited += 1
	return false


func _run() -> void:
	await process_frame
	_log("engine=" + str(Engine.get_version_info().string))

	# 门禁不该改玩家的音频设置 —— 先存下来，结束前还回去；
	# 测试过程从默认值起步（玩家可能自己关了引擎声 / 改了音量）。
	var saved := AudioSettings.values()
	for i in AudioSettings.count():
		AudioSettings.set_value(i, int(AudioSettings.OPTIONS[i]["default"]))

	# ---------- 启动主场景：菜单 BGM + 总线 + UI 按钮挂音效
	var scene: PackedScene = load("res://scenes/main.tscn")
	main = scene.instantiate()
	get_root().add_child(main)
	await _frames(20)

	var music_bus := AudioServer.get_bus_index(AudioManager.MUSIC_BUS)
	var sfx_bus := AudioServer.get_bus_index(AudioManager.SFX_BUS)
	_check(music_bus >= 0, "存在 Music 总线")
	_check(sfx_bus >= 0, "存在 SFX 总线")
	_check(AudioManager.music_mode() == "menu", "启动后进入菜单 BGM 模式（%s）" % AudioManager.music_mode())
	_check(AudioManager.is_music_playing(), "菜单 BGM 正在播放")
	var menu_stream := AudioManager._menu_stream as AudioStreamMP3
	_check(menu_stream != null and menu_stream.loop, "菜单 BGM 是循环的 MP3")
	_check(AudioManager._music_players[AudioManager._music_active].stream == menu_stream,
		"当前播放的正是菜单曲")
	_check(AudioManager.engine_stream() != null, "引擎循环采样加载成功")
	_check(AudioManager.skid_stream() != null, "轮胎打滑循环采样加载成功")
	_check(AudioManager.race_track_count() == 3, "竞速 BGM 列表共 3 首")
	var race_loops_ok := true
	for st in AudioManager._race_streams:
		if st is AudioStreamMP3 and (st as AudioStreamMP3).loop:
			race_loops_ok = false
	_check(race_loops_ok, "三首竞速曲都关掉了 loop（播完才能随机换下一首）")

	# 主菜单的 MenuItem 按钮自动挂上了 UI 音效
	var quick := main.main_menu.find_child("QuickRace", true, false) as BaseButton
	_check(quick != null and quick.has_meta("_sfx_hooked"), "菜单按钮自动挂上 UI 音效")

	# ---------- 开赛：切竞速 BGM + 车辆音效播放器
	main._on_start_requested("atoll", "gt1")
	var ok := await _wait_driving()
	_check(ok, "赛道 atoll 进入驾驶状态")
	if not ok:
		_finish(saved)
		return
	await _frames(10)

	_check(AudioManager.music_mode() == "race", "开赛后切到竞速 BGM 模式")
	_check(AudioManager.is_music_playing(), "竞速 BGM 正在播放")
	var race_idx := AudioManager.current_race_index()
	_check(race_idx >= 0 and race_idx < AudioManager.race_track_count(),
		"竞速曲下标合法（%d）" % race_idx)
	var active_player := AudioManager._music_players[AudioManager._music_active]
	_check(active_player.stream == AudioManager._race_streams[race_idx],
		"当前播放的是选中的那首竞速曲")

	# 竞速曲播完 → 自动随机换下一首，且不连着放同一首
	var seen := {}
	seen[race_idx] = true
	var prev := race_idx
	var repeat_bug := false
	var changed_count := 0
	for i in 20:
		AudioManager._on_music_finished(active_player)
		var cur := AudioManager.current_race_index()
		seen[cur] = true
		if cur == prev:
			repeat_bug = true
		else:
			changed_count += 1
		prev = cur
	_check(not repeat_bug, "竞速 BGM 播完自动换下一首，且不会连着放同一首")
	_check(changed_count == 20, "每次播完都确实换了歌")
	_check(seen.size() == 3, "多次随机后三首竞速曲都出现过（%d/3）" % seen.size())
	_check(active_player.stream == AudioManager._race_streams[AudioManager.current_race_index()],
		"换歌后播放器的 stream 跟着更新")
	_check(active_player.playing, "换歌后仍在播放")

	# ---------- 车辆音效
	var session: RaceSession = main.session
	_check(session._engine_player != null and session._engine_player.playing,
		"车辆引擎循环播放器已创建并在播放")
	_check(session._skid_player != null and session._skid_player.playing,
		"轮胎打滑循环播放器已创建并在播放")
	_check(session._engine_player.stream == AudioManager.engine_stream(),
		"引擎播放器用的是引擎循环采样")
	_check(session._skid_player.stream == AudioManager.skid_stream(),
		"打滑播放器用的是轮胎滑移采样")

	await _frames(20)
	var idle_db: float = session._engine_player.volume_db
	_check(idle_db > -80.0 and idle_db < 0.0, "怠速时引擎声有音量（%.1f dB）" % idle_db)

	# 踩油门：引擎声变大、音高上升
	# 起步倒计时结束（GO）后油门才会给到车上（倒计时期间驱动输入被锁）
	var go_guard := 0
	while not session.racing and go_guard < 600:
		await process_frame
		go_guard += 1
	var pitch_before: float = session._engine_player.pitch_scale
	Input.action_press("throttle")
	await _frames(50)
	Input.action_release("throttle")
	var throttle_db: float = session._engine_player.volume_db
	var pitch_after: float = session._engine_player.pitch_scale
	_check(throttle_db > idle_db + 2.0,
		"踩油门后引擎声变大（%.1f → %.1f dB）" % [idle_db, throttle_db])
	_check(pitch_after > pitch_before,
		"踩油门后引擎音高上升（%.2f → %.2f）" % [pitch_before, pitch_after])

	# 引擎声开关：关掉后立刻压到 -80 dB
	AudioSettings.set_value(AudioSettings.Opt.ENGINE, 1)
	main._on_audio_changed()
	await _frames(4)
	_check(session._engine_player.volume_db <= -79.0, "关闭引擎声后播放器静音")
	AudioSettings.set_value(AudioSettings.Opt.ENGINE, 0)
	main._on_audio_changed()
	await _frames(10)
	_check(session._engine_player.volume_db > -80.0, "重新打开引擎声后恢复音量")

	# 撞车音：池子里响起一声，音量随强度变化
	AudioManager.play_crash(1.0)
	var crash_found := false
	var crash_streams := [
		AudioManager._load_stream(str(AudioManager.SFX_DEFS["crash"]["files"][0])),
		AudioManager._load_stream(str(AudioManager.SFX_DEFS["crash"]["files"][1])),
	]
	for p in AudioManager._sfx_players:
		if p.playing and crash_streams.has(p.stream):
			crash_found = true
			_check(p.volume_db > -6.0, "重撞音效音量接近满档（%.1f dB）" % p.volume_db)
	_check(crash_found, "撞车音效进入播放池并开始播放")

	# UI 音效：池子里响起一声
	AudioManager.play_sfx("click")
	var ui_found := false
	var click_streams := [
		AudioManager._load_stream(str(AudioManager.SFX_DEFS["click"]["files"][0])),
		AudioManager._load_stream(str(AudioManager.SFX_DEFS["click"]["files"][1])),
	]
	for p in AudioManager._sfx_players:
		if p.playing and click_streams.has(p.stream):
			ui_found = true
	_check(ui_found, "UI 点击音效进入播放池并开始播放")

	# ---------- 音量设置 → 总线
	var master_bus := AudioServer.get_bus_index("Master")
	AudioSettings.set_value(AudioSettings.Opt.MASTER, 5)   # 50%
	main._on_audio_changed()
	var master_db := AudioServer.get_bus_volume_db(master_bus)
	_check(absf(master_db - linear_to_db(0.5)) < 0.01,
		"主音量 50%% 写到 Master 总线（%.2f dB）" % master_db)
	AudioSettings.set_value(AudioSettings.Opt.MASTER, 0)
	main._on_audio_changed()
	_check(AudioServer.is_bus_mute(master_bus), "主音量 0% 时 Master 总线静音")
	AudioSettings.set_value(AudioSettings.Opt.MASTER, 10)   # 恢复 100%
	main._on_audio_changed()
	_check(not AudioServer.is_bus_mute(master_bus), "主音量 100% 时 Master 总线取消静音")

	AudioSettings.set_value(AudioSettings.Opt.MUSIC, 5)   # 50%
	AudioSettings.set_value(AudioSettings.Opt.SFX, 3)     # 30%
	main._on_audio_changed()
	var mdb := AudioServer.get_bus_volume_db(music_bus)
	var sdb := AudioServer.get_bus_volume_db(sfx_bus)
	_check(absf(mdb - linear_to_db(0.5)) < 0.01, "音乐音量 50%% 写到 Music 总线（%.2f dB）" % mdb)
	_check(absf(sdb - linear_to_db(0.3)) < 0.01, "音效音量 30%% 写到 SFX 总线（%.2f dB）" % sdb)
	_check(not AudioServer.is_bus_mute(music_bus), "非零音量不静音总线")

	AudioSettings.set_value(AudioSettings.Opt.MUSIC, 0)
	AudioSettings.set_value(AudioSettings.Opt.SFX, 0)
	main._on_audio_changed()
	_check(AudioServer.is_bus_mute(music_bus), "音乐音量 0% 时 Music 总线静音")
	_check(AudioServer.is_bus_mute(sfx_bus), "音效音量 0% 时 SFX 总线静音")

	# ---------- 界面音效开关
	AudioSettings.set_value(AudioSettings.Opt.UI, 1)   # 关
	main._on_audio_changed()
	for p in AudioManager._sfx_players:
		p.stop()
	AudioManager.play_sfx("click")
	var ui_blocked := true
	for p in AudioManager._sfx_players:
		if p.playing:
			ui_blocked = false
	_check(ui_blocked, "关闭界面音效后，UI 音效不再播放")
	AudioSettings.set_value(AudioSettings.Opt.UI, 0)   # 开
	main._on_audio_changed()
	AudioManager.play_sfx("click")
	ui_found = false
	for p in AudioManager._sfx_players:
		if p.playing and click_streams.has(p.stream):
			ui_found = true
	_check(ui_found, "重新打开界面音效后，UI 音效恢复播放")

	# ---------- 轮胎与碰撞音效开关
	AudioSettings.set_value(AudioSettings.Opt.VEHICLE, 1)   # 关
	main._on_audio_changed()
	await _frames(4)
	_check(session._skid_player.volume_db <= -79.0, "关闭轮胎与碰撞音效后，打滑声静音")
	for p in AudioManager._sfx_players:
		p.stop()
	AudioManager.play_crash(1.0)
	AudioManager.play_gear_shift()
	var vehicle_blocked := true
	for p in AudioManager._sfx_players:
		if p.playing:
			vehicle_blocked = false
	_check(vehicle_blocked, "关闭轮胎与碰撞音效后，碰撞声和换挡声不再播放")
	AudioSettings.set_value(AudioSettings.Opt.VEHICLE, 0)   # 开
	main._on_audio_changed()
	for p in AudioManager._sfx_players:
		p.stop()
	AudioManager.play_crash(1.0)
	var crash_back := false
	for p in AudioManager._sfx_players:
		if p.playing and crash_streams.has(p.stream):
			crash_back = true
	_check(crash_back, "重新打开轮胎与碰撞音效后，碰撞声恢复播放")

	# ---------- Audio 页「恢复默认」按钮
	main._options.show_panel()
	main._options._on_tab_pressed("audio")
	_check(main._options._rows.size() == 7,
		"Audio 页有 6 行设置 + 1 行恢复默认（%d）" % main._options._rows.size())
	AudioSettings.set_value(AudioSettings.Opt.MASTER, 3)
	AudioSettings.set_value(AudioSettings.Opt.MUSIC, 2)
	AudioSettings.set_value(AudioSettings.Opt.ENGINE, 1)
	AudioSettings.set_value(AudioSettings.Opt.UI, 1)
	main._on_audio_changed()
	main._options._on_reset_audio()
	var defaults: Array = []
	for o: Dictionary in AudioSettings.OPTIONS:
		defaults.append(int(o["default"]))
	_check(AudioSettings.values() == defaults,
		"恢复默认后所有音频设置回到默认值（%s）" % str(AudioSettings.values()))
	_check(absf(AudioServer.get_bus_volume_db(master_bus)) < 0.01 and not AudioServer.is_bus_mute(master_bus),
		"恢复默认后主音量立刻回到 100%")
	_check(str(main._options._rows[0].value) == "100%",
		"恢复默认后行上的数值文字跟着刷新（%s）" % str(main._options._rows[0].value))

	# 设置页 Audio 页的选项都接上了
	var audio_page: Dictionary = OptionsPanel.PAGES["audio"]
	var binds: Array = []
	for entry: Dictionary in audio_page["rows"]:
		binds.append(str(entry.get("bind", "")))
	_check(binds == ["audio:master", "audio:music", "audio:sfx", "audio:ui", "audio:engine", "audio:vehicle"],
		"Audio 页：主音量 / 音乐 / 音效 / 界面 / 引擎 / 轮胎与碰撞全部接通（%s）" % str(binds))

	_finish(saved)


func _finish(saved: Array) -> void:
	# 还原玩家的音频设置与总线音量
	for i in saved.size():
		AudioSettings.set_value(i, int(saved[i]))
	AudioManager.apply_volumes()
	print("[AUDIO] %d failures" % failed)
	quit(1 if failed > 0 else 0)
