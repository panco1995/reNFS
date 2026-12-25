extends Node
## Application shell: menu -> loading -> driving session, plus pause flow.

enum State { MENU, LOADING, DRIVING, PAUSED }

const MainMenuScript := preload("res://scripts/ui/main_menu.gd")
const CarSelectScript := preload("res://scripts/ui/car_select.gd")
const MapSelectScript := preload("res://scripts/ui/map_select.gd")
const HudScript := preload("res://scripts/ui/hud.gd")
const PauseScript := preload("res://scripts/ui/pause_menu.gd")
const LoadingScript := preload("res://scripts/ui/loading.gd")
const SessionScript := preload("res://scripts/game/session.gd")

var state: int = State.MENU
## 主菜单（第一屏）：NFS 风格的选项式菜单
var main_menu: Control
## 选车页（二级）：选车 + 配色
var car_select: Control
## 选赛道页（二级）：选地图 + 开赛
var map_select: Control
## 当前选中的车与赛道 —— 两个页面共用，开赛时用
var selected_car := "gt1"
var selected_track := "atoll"
## 选中的天气 id（空 / 未知 = 跟随地图默认天气）。不落盘，只在内存里传给下一局。
var selected_weather := ""
var hud: CanvasLayer
var pause_ui: CanvasLayer
var loading: CanvasLayer
var session: RaceSession

## 设置页（Options）：主菜单和暂停菜单共用**同一个实例**。
##
## 挂在独立的一层 CanvasLayer（40）上，不在主菜单里 ——
## 主菜单开着的时候它能盖住主菜单，暂停的时候也能盖住暂停菜单；
## 要是塞在主菜单底下，主菜单一隐藏设置页也跟着没了。
var _options_layer: CanvasLayer
var _options: OptionsPanel
## 设置页是从哪儿打开的：关掉时才知道该回哪一边、焦点还给谁。
var _options_origin := ""

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# 启动时把存着的全屏 / 分辨率设置应用到窗口（门禁脚本会跳过，见 DisplaySettings）
	DisplaySettings.apply()
	# 音频管理器要赶在界面建出来之前初始化：它靠 node_added 给按钮自动挂 UI 音效，
	# 晚一步的话主菜单那批按钮就漏掉了（init 里也会扫一遍已有节点兜底）。
	AudioManager.init()
	# 输入动作的注册与改键都在 KeyBindings 里（默认键位 + 盘上的自定义覆盖）。
	KeyBindings.register_all()
	_build_ui()
	AudioManager.play_menu_music()

func _build_ui() -> void:
	main_menu = MainMenuScript.new()
	main_menu.name = "MainMenu"
	add_child(main_menu)
	main_menu.quick_race_requested.connect(_open_map_select)
	main_menu.options_requested.connect(func(): _open_options("menu"))
	main_menu.quit_requested.connect(_quit_game)

	car_select = CarSelectScript.new()
	car_select.name = "CarSelect"
	car_select.visible = false
	add_child(car_select)
	car_select.back_requested.connect(_back_to_map_select)
	car_select.car_changed.connect(_on_car_changed)
	car_select.race_requested.connect(_on_car_race_requested)

	map_select = MapSelectScript.new()
	map_select.name = "MapSelect"
	map_select.visible = false
	add_child(map_select)
	map_select.back_requested.connect(_back_to_main_menu)
	map_select.next_requested.connect(_open_car_select)
	map_select.track_changed.connect(_on_track_changed)
	map_select.weather_changed.connect(_on_weather_changed)

	hud = HudScript.new()
	hud.name = "Hud"
	add_child(hud)

	pause_ui = PauseScript.new()
	pause_ui.name = "PauseMenu"
	add_child(pause_ui)
	pause_ui.resume_requested.connect(_resume)
	pause_ui.restart_requested.connect(_restart_race)
	pause_ui.options_requested.connect(func(): _open_options("pause"))
	pause_ui.exit_requested.connect(_exit_to_menu)

	# 设置页：独立一层（40 在暂停菜单 20、加载画面 30 之上），主菜单和暂停菜单共用。
	_options_layer = CanvasLayer.new()
	_options_layer.name = "OptionsLayer"
	_options_layer.layer = 40
	add_child(_options_layer)
	_options = OptionsPanel.new()
	_options.name = "Options"
	_options.visible = false
	_options_layer.add_child(_options)
	_options.closed.connect(_on_options_closed)
	_options.look_changed.connect(_on_look_changed)
	_options.render_changed.connect(_on_render_changed)
	_options.language_changed.connect(_on_language_changed)
	_options.audio_changed.connect(_on_audio_changed)

	loading = LoadingScript.new()
	loading.name = "Loading"
	add_child(loading)

	main_menu.focus_first.call_deferred()

# ---------------------------------------------------------------- 菜单流转

## 进选地图页（主菜单 → 快速游戏）：先挑赛道。
func _open_map_select() -> void:
	AudioManager.play_menu_open()
	main_menu.visible = false
	car_select.visible = false
	map_select.visible = true
	map_select.selected_track = selected_track
	map_select.selected_weather = selected_weather
	map_select.selected_car = selected_car
	map_select.refresh()
	# 进选图页时若没选过天气（空）或旧天气不在当前地图里，上面 refresh 会收束成
	# 地图默认天气 —— 同步回来，点下一步开赛用的就是画面上显示的那一档。
	selected_weather = map_select.selected_weather
	map_select.focus_selected.call_deferred()


## 进选车页（选地图页 → 下一步）：再挑车。
func _open_car_select() -> void:
	AudioManager.play_menu_open()
	main_menu.visible = false
	map_select.visible = false
	car_select.visible = true
	car_select.selected_car = selected_car
	# 车色不保存：每次进选车页都从原厂配色开始，不接着上次选的来。
	car_select.reset_paint()
	car_select.refresh()
	car_select.focus_selected.call_deferred()


## 选车页退回选地图页（下一步的反方向）。
func _back_to_map_select() -> void:
	AudioManager.play_sfx("menu_close")
	car_select.visible = false
	map_select.visible = true
	map_select.refresh()
	map_select.focus_selected.call_deferred()


## 选地图页退回主菜单。
func _back_to_main_menu() -> void:
	AudioManager.play_sfx("menu_close")
	car_select.visible = false
	map_select.visible = false
	main_menu.visible = true
	main_menu.focus_default.call_deferred()


## 选车页换了车：记下来，下一局就用它。
func _on_car_changed(car_id: String) -> void:
	selected_car = car_id
	# 选车页改了车，选赛道页上显示的那行也跟着改
	if map_select != null:
		map_select.selected_car = car_id
		map_select.refresh()


## 选赛道页换了赛道：主流程这边同步一份（天气可能被收束成新地图的默认档）。
func _on_track_changed(track_id: String) -> void:
	selected_track = track_id
	if map_select != null:
		selected_weather = map_select.selected_weather


## 选赛道页换了天气：主流程这边同步一份。
func _on_weather_changed(weather_id: String) -> void:
	selected_weather = weather_id


## 选车页点了开始游戏：赛道 / 天气用当前选中的，车用刚点的那台。
func _on_car_race_requested(car_id: String) -> void:
	selected_car = car_id
	_on_start_requested(selected_track, selected_car, selected_weather)


func _quit_game() -> void:
	get_tree().quit()


## 重新开始这一局：同一条赛道、同一台车，重新载入。
##
## 走的是 _start_session（不是 _on_start_requested）—— 后者只在主菜单状态
## 下认，而重开是从暂停状态发起的。
func _restart_race() -> void:
	if session == null:
		return
	var map_id := session.map_id
	var car_id := session.car_id
	var weather := session.weather_id
	get_tree().paused = false
	pause_ui.hide_menu()
	_start_session(map_id, car_id, weather)


# ---------------------------------------------------------------- 设置页

## 打开设置页。origin = "menu"（主菜单点的）/ "pause"（暂停菜单点的）。
##
## 两边共用同一个设置页实例，所以视角 / 画面设置只在一处改。
func _open_options(origin: String) -> void:
	AudioManager.play_menu_open()
	_options_origin = origin
	if origin == "pause":
		pause_ui.set_focusable(false)
	else:
		main_menu.set_items_focusable(false)
	_options.show_panel()


## 关掉设置页：回到开它的那一边，焦点也还回去。
func _on_options_closed() -> void:
	_options.visible = false
	if _options_origin == "pause":
		pause_ui.set_focusable(true)
		pause_ui.focus_first.call_deferred()
	else:
		main_menu.set_items_focusable(true)
		main_menu.focus_first.call_deferred()

# ---------------------------------------------------------------- 语言

## 设置页里切了界面语言：把所有页面的文案重挂一遍。
##
## 延迟一帧 —— 信号是从设置页里某一行的点击 / 按键回调里发出来的，
## 当场把整个设置页（连同正在执行回调的那一行）拆了重建会踩到自己的脚。
func _on_language_changed() -> void:
	_apply_language.call_deferred()

## 所有页面走 retranslate()：字库对象跟 I18n.lang() 绑定，换语言连字体一起换，
## 所以每个页面都是整页重建（节点的名字 / 信号连接不变，状态在页面自己手里）。
func _apply_language() -> void:
	main_menu.retranslate()
	map_select.retranslate()
	car_select.retranslate()
	pause_ui.retranslate()
	loading.retranslate()
	_options.retranslate()
	if hud != null:
		hud.retranslate()
	# 设置页开着时底下那层是锁住焦点的（见 _open_options）；重建会造出新的
	# 按钮，锁状态不会自动继承 —— 这里重申一遍，不然 Tab 能跳到面板背后去。
	if _options != null and _options.visible:
		if _options_origin == "pause":
			pause_ui.set_focusable(false)
		else:
			main_menu.set_items_focusable(false)


# ---------------------------------------------------------------- 音频设置

## 设置页里改了音频选项（音量 / 引擎声开关）：立刻应用到总线和当前这局。
func _on_audio_changed() -> void:
	AudioManager.apply_volumes()
	if session != null:
		session.apply_audio_settings()

# ---------------------------------------------------------------- flow

func _on_start_requested(map_id: String, car_id: String, weather_id: String = "") -> void:
	if state != State.MENU:
		return
	_start_session(map_id, car_id, weather_id)

func _start_session(map_id: String, car_id: String, weather_id: String = "") -> void:
	state = State.LOADING
	main_menu.visible = false
	car_select.visible = false
	map_select.visible = false
	hud.visible = false
	pause_ui.visible = false
	loading.show_for(map_id, car_id)
	# 加载期间鼠标要能看见（加载层上的提示可能要读）。
	_release_mouse()

	# Give the loading screen a couple of frames to appear before the blocking load.
	await get_tree().process_frame
	await get_tree().process_frame

	if session != null:
		session.queue_free()
		session = null
		await get_tree().process_frame

	var s := SessionScript.new()
	s.name = "RaceSession"
	s.process_mode = Node.PROCESS_MODE_PAUSABLE
	session = s
	add_child(session)

	var ok: bool = await session.build(map_id, car_id, weather_id)
	if not ok or session == null:
		if session != null:
			session.queue_free()
			session = null
		loading.hide_loading()
		# 加载失败：退回刚才那个选赛道页（用户是从那儿点的开赛），别把人丢回主菜单。
		map_select.visible = true
		main_menu.visible = false
		state = State.MENU
		AudioManager.play_menu_music()
		map_select.focus_selected.call_deferred()
		return

	session.toast.connect(hud.show_toast)
	session.photo_mode_changed.connect(_on_photo_mode_changed)
	session.hud_visibility_changed.connect(_on_hud_visibility_changed)
	hud.reset_for_session(session.map_id)
	loading.hide_loading()
	hud.visible = true
	state = State.DRIVING
	# 开赛了：切到竞速 BGM（三首随机），锁住鼠标。
	AudioManager.play_race_music()
	_capture_mouse()

func _process(_delta: float) -> void:
	if session != null and (state == State.DRIVING or state == State.PAUSED):
		if session.is_active:
			hud.refresh(session.hud_state())

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		# 设置页开着的时候 Esc 归设置页管（关设置页，不是退出暂停）。
		# 不在这里挡一道的话，设置页的 Esc 处理跟这里的「Esc 恢复游戏」
		# 会撞在一起 —— 谁先收到事件全看节点顺序，不可靠。
		if _options != null and _options.visible:
			_on_options_closed()
			get_viewport().set_input_as_handled()
			return
		if state == State.DRIVING:
			_pause()
			get_viewport().set_input_as_handled()
		elif state == State.PAUSED:
			_resume()
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("reset") and state == State.PAUSED:
		if session != null:
			session.reset_car()
		get_viewport().set_input_as_handled()

func _pause() -> void:
	if session == null or state != State.DRIVING:
		return
	AudioManager.play_menu_open()
	state = State.PAUSED
	get_tree().paused = true
	pause_ui.show_for(session)
	# HUD 藏起来：小地图和速度表在暂停页上只会跟菜单抢注意力。
	hud.visible = false
	# 菜单里的按钮要用鼠标点，鼠标得放出来。
	_release_mouse()

func _resume() -> void:
	if state != State.PAUSED:
		return
	AudioManager.play_sfx("menu_close")
	get_tree().paused = false
	pause_ui.hide_menu()
	hud.visible = true
	state = State.DRIVING
	_capture_mouse()

func _exit_to_menu() -> void:
	AudioManager.play_sfx("menu_close")
	get_tree().paused = false
	pause_ui.hide_menu()
	# 回主菜单了：鼠标还给玩家（主菜单里有按钮要点）。
	_release_mouse()
	if session != null:
		session.queue_free()
		session = null
	await get_tree().process_frame
	hud.visible = false
	loading.hide_loading()
	# 回主菜单了：显示的是第一屏（选项式主菜单），不是二级页面。
	car_select.visible = false
	map_select.visible = false
	main_menu.visible = true
	state = State.MENU
	AudioManager.play_menu_music()
	main_menu.focus_default.call_deferred()

# ---------------------------------------------------------------- 视角设置

## 暂停菜单里改了视角设置：刷新缓存，并把改动立刻用上。
##
## 菜单开着的时候鼠标必须是可见的（菜单按钮要点），
## 所以这里**不**改鼠标捕获状态 —— 等菜单收起时 _capture_mouse() 会按新状态决定锁不锁。
func _on_look_changed() -> void:
	LookSettings.refresh()
	# 设置里换了「镜头视角」：游戏里的镜头立刻跟上，
	# 不然要退出菜单才看得出变化。
	if session != null and session.camera != null:
		session.camera.set_view(LookSettings.view_index())

## 画面设置改了（辉光开关）：立刻应用到当前环境。
##
## 不立刻生效的话，菜单上写着「关」、画面里辉光还在，玩家会以为这开关没用。
func _on_render_changed() -> void:
	if session != null:
		session.apply_render_settings()

## 进出拍照模式：HUD 收起小地图与速度表、换上操作提示条；鼠标强制捕获。
##
## 拍照模式里鼠标是**唯一**的转向手段（画面上就是相机本身），
## 所以这里无视设置里的「鼠标视角」开关一律锁住 ——
## 不锁的话拍照模式就没法转视角，等于半个功能。
func _on_photo_mode_changed(on: bool) -> void:
	if hud != null:
		hud.set_photo_mode(on)
	if on:
		if DisplayServer.get_name() != "headless":
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		_capture_mouse()

## 整个 HUD 藏起来 / 放出来。
##
## 拍照模式里要一张干净画面时用：藏的是 HUD 整层（小地图、速度表、
## 操作提示条、toast 全没），车还在开、相机还在飞。
func _on_hud_visibility_changed(hidden: bool) -> void:
	if hud != null:
		hud.set_hidden(hidden)

## 捕获鼠标：鼠标视角要用相对位移，鼠标得锁在屏幕中心。
##
## 关掉鼠标视角的时候不捕获 —— 那样鼠标还能在窗口里正常用。
## 拍照模式例外：相机在拍照模式里靠鼠标转视角，不管设置怎么写都得锁住。
func _capture_mouse() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var photo := session != null and session.photo_mode
	Input.mouse_mode = (Input.MOUSE_MODE_CAPTURED if (LookSettings.enabled() or photo)
		else Input.MOUSE_MODE_VISIBLE)

## 放开鼠标（暂停菜单 / 加载 / 回主菜单）
func _release_mouse() -> void:
	if DisplayServer.get_name() == "headless":
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
