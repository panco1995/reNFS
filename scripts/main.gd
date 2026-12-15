extends Node
## Application shell: menu -> loading -> driving session, plus pause flow.

enum State { MENU, LOADING, DRIVING, PAUSED }

const MenuScript := preload("res://scripts/ui/menu.gd")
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
	menu = MenuScript.new()
	menu.name = "Menu"
	add_child(menu)
	menu.start_requested.connect(_on_start_requested)

	hud = HudScript.new()
	hud.name = "Hud"
	add_child(hud)

	pause_ui = PauseScript.new()
	pause_ui.name = "PauseMenu"
	add_child(pause_ui)
	pause_ui.resume_requested.connect(_resume)
	pause_ui.reset_requested.connect(_reset_from_pause)
	pause_ui.exit_requested.connect(_exit_to_menu)

	loading = LoadingScript.new()
	loading.name = "Loading"
	add_child(loading)

	menu.focus_start.call_deferred()

# ---------------------------------------------------------------- flow

func _on_start_requested(map_id: String, car_id: String) -> void:
	if state != State.MENU:
		return
	_start_session(map_id, car_id)

func _start_session(map_id: String, car_id: String) -> void:
	state = State.LOADING
	menu.visible = false
	hud.visible = false
	pause_ui.visible = false
	loading.show_for(map_id, car_id)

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
		menu.visible = true
		state = State.MENU
		menu.focus_start()
		return

	session.toast.connect(hud.show_toast)
	hud.reset_for_session()
	loading.hide_loading()
	hud.visible = true
	state = State.DRIVING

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

func _resume() -> void:
	if state != State.PAUSED:
		return
	get_tree().paused = false
	pause_ui.hide_menu()
	hud.visible = true
	state = State.DRIVING

func _reset_from_pause() -> void:
	if session != null:
		session.reset_car()
	_resume()

func _exit_to_menu() -> void:
	get_tree().paused = false
	pause_ui.hide_menu()
	if session != null:
		session.queue_free()
		session = null
	await get_tree().process_frame
	hud.visible = false
	loading.hide_loading()
	menu.visible = true
	state = State.MENU
	menu.focus_start()
