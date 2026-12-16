extends CanvasLayer
## In-drive HUD: the minimap and the dial.
##
## No instructional text on the driving screen: the controls live in the main
## menu and the pause menu, so the view stays clean. The minimap takes the
## bottom-left corner, the circular dial the bottom-right.
##
## The old top-left (track + car) and top-right (timer + top speed) readouts
## are gone — they duplicated what the loading screen and the menu already
## said, and they sat right where the eye goes when reading the road ahead.

var root: Control
var minimap: Minimap
var speedometer: Speedometer
var toast_panel: PanelContainer
var toast_label: Label
var _toast_tween: Tween

func _ready() -> void:
	layer = 10
	_build()
	visible = false

func _build() -> void:
	root = Control.new()
	root.name = "HudRoot"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# --- bottom-left: minimap (circular, road + car, heading up)
	minimap = Minimap.new()
	minimap.name = "Minimap"
	minimap.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	minimap.offset_left = 18.0
	minimap.offset_top = -18.0 - Minimap.MAP_PANEL
	minimap.offset_right = 18.0 + Minimap.MAP_PANEL
	minimap.offset_bottom = -18.0
	root.add_child(minimap)

	# --- bottom-right: dial (speed + gear + rpm)
	speedometer = Speedometer.new()
	speedometer.name = "Speedometer"
	speedometer.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	speedometer.offset_left = -18.0 - Speedometer.DIAL_SIZE
	speedometer.offset_top = -18.0 - Speedometer.DIAL_SIZE
	speedometer.offset_right = -18.0
	speedometer.offset_bottom = -18.0
	root.add_child(speedometer)

	# --- toast (top center)
	var toast_wrap := CenterContainer.new()
	toast_wrap.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast_wrap.anchor_left = 0.0
	toast_wrap.anchor_right = 1.0
	toast_wrap.offset_top = 104.0
	toast_wrap.offset_bottom = 150.0
	toast_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(toast_wrap)
	toast_panel = PanelContainer.new()
	toast_panel.add_theme_stylebox_override("panel", RenfsUI.flat_box(Color(0.05, 0.07, 0.09, 0.88), RenfsUI.C_ACCENT, 1, 8, Vector4(20, 8, 20, 8)))
	toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_panel.modulate.a = 0.0
	toast_wrap.add_child(toast_panel)
	toast_label = RenfsUI.make_label("", 16, RenfsUI.C_ACCENT, 700)
	toast_panel.add_child(toast_label)

func show_toast(text: String) -> void:
	if toast_label == null:
		return
	toast_label.text = text
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	toast_panel.modulate.a = 1.0
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.4)
	_toast_tween.tween_property(toast_panel, "modulate:a", 0.0, 0.5)

func reset_for_session(track_id: String = "") -> void:
	if minimap != null:
		minimap.setup(track_id)
	if toast_panel != null:
		toast_panel.modulate.a = 0.0

func refresh(state: Dictionary) -> void:
	if root == null or state.is_empty():
		return
	# --- dial: speed, gear, rpm
	if speedometer != null:
		speedometer.set_state(
			float(state.get("speed_kmh", 0.0)),
			float(state.get("rpm", 0.0)),
			float(state.get("rpm_ratio", 0.0)),
			str(state.get("gear", "N")))

	# --- minimap: the car, heading up
	if minimap != null:
		minimap.set_car(
			float(state.get("car_x", 0.0)),
			float(state.get("car_z", 0.0)),
			float(state.get("car_yaw", 0.0)))
		minimap.queue_redraw()
