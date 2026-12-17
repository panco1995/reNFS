extends Node
## Application shell: menu -> loading -> driving session, plus pause flow.

enum State { MENU, LOADING, DRIVING, PAUSED }

const MenuScript := preload("res://scripts/ui/menu.gd")
const MainMenuScript := preload("res://scripts/ui/main_menu.gd")
const HudScript := preload("res://scripts/ui/hud.gd")
const PauseScript := preload("res://scripts/ui/pause_menu.gd")
const LoadingScript := preload("res://scripts/ui/loading.gd")
const SessionScript := preload("res://scripts/game/session.gd")

const KEY_BINDINGS := {
	"throttle": [KEY_W, KEY_UP],
	"brake": [KEY_S, KEY_DOWN],
	"steer_left": [KEY_A, KEY_LEFT],
	"steer_right": [KEY_D, KEY_RIGHT],
	"handbrake": [KEY_SPACE],
	"reset": [KEY_R],
	"camera_cycle": [KEY_V],
	"pause": [KEY_ESCAPE],
}

var state: int = State.MENU
## 主菜单（第一屏）：NFS 风格的选项式菜单
var main_menu: Control
## 选赛道 + 选车（第二屏）：从主菜单的 Quick Race / Car Select 进来
var menu: Control
var hud: CanvasLayer
var pause_ui: CanvasLayer
var loading: CanvasLayer
var session: RaceSession

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_register_inputs()
	_build_ui()

func _register_inputs() -> void:
	for action in KEY_BINDINGS:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.2)
		if InputMap.action_get_events(action).is_empty():
			for key in KEY_BINDINGS[action]:
				var ev := InputEventKey.new()
				ev.physical_keycode = key
				InputMap.action_add_event(action, ev)

func _build_ui() -> void:
	main_menu = MainMenuScript.new()
	main_menu.name = "MainMenu"
	add_child(main_menu)
	main_menu.quick_race_requested.connect(_open_select_screen)
	main_menu.car_select_requested.connect(_open_select_screen)
	main_menu.options_requested.connect(func(): main_menu.show_options())
	main_menu.quit_requested.connect(_quit_game)
	main_menu.look_changed.connect(_on_look_changed)
	main_menu.render_changed.connect(_on_render_changed)

	menu = MenuScript.new()
	menu.name = "SelectScreen"
	menu.visible = false
	add_child(menu)
	menu.start_requested.connect(_on_start_requested)
	menu.back_requested.connect(_back_to_main_menu)

	hud = HudScript.new()
	hud.name = "Hud"
	add_child(hud)

	pause_ui = PauseScript.new()
	pause_ui.name = "PauseMenu"
	add_child(pause_ui)
	pause_ui.resume_requested.connect(_resume)
	pause_ui.reset_requested.connect(_reset_from_pause)
	pause_ui.exit_requested.connect(_exit_to_menu)
	pause_ui.look_changed.connect(_on_look_changed)
	pause_ui.render_changed.connect(_on_render_changed)

	loading = LoadingScript.new()
	loading.name = "Loading"
	add_child(loading)

	main_menu.focus_first.call_deferred()

# ---------------------------------------------------------------- 菜单流转

## 进选车页（二级页面）：Quick Race 和 Car Select 走同一条路。
func _open_select_screen() -> void:
	main_menu.visible = false
	menu.visible = true
	menu.focus_start.call_deferred()


## 从选车页退回主菜单。
func _back_to_main_menu() -> void:
	menu.visible = false
	main_menu.visible = true
	main_menu.focus_default.call_deferred()


func _quit_game() -> void:
	get_tree().quit()

# ---------------------------------------------------------------- flow

func _on_start_requested(map_id: String, car_id: String) -> void:
	if state != State.MENU:
		return
	_start_session(map_id, car_id)

func _start_session(map_id: String, car_id: String) -> void:
	state = State.LOADING
	main_menu.visible = false
	menu.visible = false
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

	var ok: bool = await session.build(map_id, car_id)
	if not ok or session == null:
		if session != null:
			session.queue_free()
			session = null
		loading.hide_loading()
		# 加载失败：退回刚才那个选车页（用户是从那儿点的开始），别把人丢回主菜单。
		menu.visible = true
		main_menu.visible = false
		state = State.MENU
		menu.focus_start()
		return

	session.toast.connect(hud.show_toast)
	hud.reset_for_session(session.map_id)
	loading.hide_loading()
	hud.visible = true
	state = State.DRIVING
	# 开赛了：锁住鼠标，鼠标左右移动就能转视角。
	_capture_mouse()

func _process(_delta: float) -> void:
	if session != null and (state == State.DRIVING or state == State.PAUSED):
		if session.is_active:
			hud.refresh(session.hud_state())

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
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
	state = State.PAUSED
	get_tree().paused = true
	pause_ui.show_for(session)
	# 菜单里的按钮要用鼠标点，鼠标得放出来。
	_release_mouse()

func _resume() -> void:
	if state != State.PAUSED:
		return
	get_tree().paused = false
	pause_ui.hide_menu()
	hud.visible = true
	state = State.DRIVING
	_capture_mouse()

func _reset_from_pause() -> void:
	if session != null:
		session.reset_car()
	_resume()

func _exit_to_menu() -> void:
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
	# 回主菜单了：显示的是第一屏（选项式主菜单），不是选车页。
	menu.visible = false
	main_menu.visible = true
	state = State.MENU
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

## 捕获鼠标：鼠标视角要用相对位移，鼠标得锁在屏幕中心。
##
## 关掉鼠标视角的时候不捕获 —— 那样鼠标还能在窗口里正常用。
func _capture_mouse() -> void:
	if DisplayServer.get_name() == "headless":
		return
	Input.mouse_mode = (Input.MOUSE_MODE_CAPTURED if LookSettings.enabled()
		else Input.MOUSE_MODE_VISIBLE)

## 放开鼠标（暂停菜单 / 加载 / 回主菜单）
func _release_mouse() -> void:
	if DisplayServer.get_name() == "headless":
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
