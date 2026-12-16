extends CanvasLayer
## In-drive HUD: speed, gear, RPM, timing and the minimap.
##
## No instructional text on the driving screen: the controls live in the main
## menu and the pause menu, so the view stays clean (the minimap takes the
## bottom-left corner, the speed cluster the bottom-right).

const RpmBar := preload("res://scripts/ui/rpm_bar.gd")

var root: Control
var track_label: Label
var sub_label: Label
var time_label: Label
var top_label: Label
var speed_label: Label
var gear_label: Label
var rpm_bar: Control
var rpm_label: Label
var minimap: Minimap
var toast_panel: PanelContainer
var toast_label: Label
var _toast_tween: Tween
var _last_speed_text := ""
var _last_gear_text := ""
var _last_rpm_text := ""
var _last_time_text := ""
var _last_top_text := ""

func _ready() -> void:
	layer = 10
	_build()
	visible = false

func _shadow(l: Label, alpha: float = 0.6, offset: int = 2) -> void:
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, alpha))
	l.add_theme_constant_override("shadow_offset_x", offset)
	l.add_theme_constant_override("shadow_offset_y", offset)

func _build() -> void:
	root = Control.new()
	root.name = "HudRoot"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# --- top-left: track + car
	var tl := MarginContainer.new()
	tl.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	tl.add_theme_constant_override("margin_left", 38)
	tl.add_theme_constant_override("margin_top", 28)
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(tl)
	var tl_box := RenfsUI.hbox(12)
	tl.add_child(tl_box)
	var accent_bar := ColorRect.new()
	accent_bar.color = RenfsUI.C_ACCENT
	accent_bar.custom_minimum_size = Vector2(6, 48)
	accent_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tl_box.add_child(accent_bar)
	var tl_text := RenfsUI.vbox(0)
	tl_box.add_child(tl_text)
	track_label = RenfsUI.make_label("AUTOBAHN", 28, RenfsUI.C_TEXT, 900, true)
	_shadow(track_label, 0.65, 2)
	tl_text.add_child(track_label)
	sub_label = RenfsUI.make_label("德国高速公路 · 911 GT1", 14, Color(0.95, 0.97, 0.98, 0.96), 600)
	_shadow(sub_label, 0.8, 2)
	tl_text.add_child(sub_label)

	# --- top-right: timer + top speed
	var tr := MarginContainer.new()
	tr.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tr.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	tr.add_theme_constant_override("margin_right", 38)
	tr.add_theme_constant_override("margin_top", 26)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(tr)
	var tr_box := RenfsUI.vbox(2)
	tr.add_child(tr_box)
	var time_row := RenfsUI.hbox(8)
	time_row.alignment = BoxContainer.ALIGNMENT_END
	tr_box.add_child(time_row)
	var time_cap := RenfsUI.make_label("用时", 13, Color(0.95, 0.97, 0.98, 0.9), 600)
	_shadow(time_cap, 0.8, 2)
	time_row.add_child(time_cap)
	time_label = RenfsUI.make_label("00:00.0", 24, RenfsUI.C_TEXT, 700)
	_shadow(time_label, 0.7, 2)
	time_row.add_child(time_label)
	top_label = RenfsUI.make_label("最高 0 km/h", 13, Color(0.95, 0.97, 0.98, 0.88), 600)
	_shadow(top_label, 0.8, 2)
	top_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tr_box.add_child(top_label)

	# --- bottom-right: speed cluster
	var br := MarginContainer.new()
	br.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	br.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	br.grow_vertical = Control.GROW_DIRECTION_BEGIN
	br.add_theme_constant_override("margin_right", 38)
	br.add_theme_constant_override("margin_bottom", 26)
	br.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(br)
	var br_box := RenfsUI.hbox(16)
	br_box.alignment = BoxContainer.ALIGNMENT_END
	br.add_child(br_box)

	# gear badge
	var gear_panel := PanelContainer.new()
	gear_panel.add_theme_stylebox_override("panel", RenfsUI.flat_box(Color(0.05, 0.07, 0.09, 0.8), RenfsUI.C_LINE_HI, 1, 8, Vector4(10, 6, 10, 8)))
	gear_panel.custom_minimum_size = Vector2(62, 82)
	gear_panel.size_flags_vertical = Control.SIZE_SHRINK_END
	gear_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	br_box.add_child(gear_panel)
	var gear_box := RenfsUI.vbox(0)
	gear_box.alignment = BoxContainer.ALIGNMENT_CENTER
	gear_panel.add_child(gear_box)
	gear_label = RenfsUI.make_label("N", 40, RenfsUI.C_ACCENT, 900, true)
	gear_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gear_box.add_child(gear_label)
	var gear_cap := RenfsUI.make_label("档位", 11, Color(0.8, 0.87, 0.9, 0.95), 500)
	gear_cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gear_box.add_child(gear_cap)

	# speed + rpm
	var speed_col := RenfsUI.vbox(2)
	speed_col.alignment = BoxContainer.ALIGNMENT_END
	br_box.add_child(speed_col)
	var speed_row := RenfsUI.hbox(10)
	speed_row.alignment = BoxContainer.ALIGNMENT_END
	speed_col.add_child(speed_row)
	speed_label = RenfsUI.make_label("0", 104, RenfsUI.C_TEXT, 900, true)
	speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	speed_label.custom_minimum_size = Vector2(215, 0)
	speed_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	speed_label.add_theme_constant_override("shadow_offset_x", 2)
	speed_label.add_theme_constant_override("shadow_offset_y", 3)
	speed_row.add_child(speed_label)
	var unit_col := RenfsUI.vbox(0)
	unit_col.alignment = BoxContainer.ALIGNMENT_END
	speed_row.add_child(unit_col)
	unit_col.add_child(RenfsUI.spacer(false, true))
	var kmh := RenfsUI.make_label("KM/H", 16, RenfsUI.C_ACCENT, 800)
	_shadow(kmh, 0.85, 2)
	unit_col.add_child(kmh)
	var speed_cap := RenfsUI.make_label("SPEED", 10, Color(0.93, 0.96, 0.97, 0.85), 600)
	_shadow(speed_cap, 0.8, 1)
	unit_col.add_child(speed_cap)

	rpm_bar = RpmBar.new()
	rpm_bar.size_flags_horizontal = Control.SIZE_SHRINK_END
	rpm_bar.custom_minimum_size = Vector2(320, 14)
	speed_col.add_child(rpm_bar)
	rpm_label = RenfsUI.make_label("1000 RPM", 13, Color(0.96, 0.98, 0.98, 0.96), 700)
	_shadow(rpm_label, 0.85, 2)
	rpm_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	speed_col.add_child(rpm_label)

	# --- bottom-left: minimap (circular, road + car, heading up)
	minimap = Minimap.new()
	minimap.name = "Minimap"
	minimap.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	minimap.offset_left = 18.0
	minimap.offset_top = -18.0 - Minimap.MAP_PANEL
	minimap.offset_right = 18.0 + Minimap.MAP_PANEL
	minimap.offset_bottom = -18.0
	root.add_child(minimap)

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
	_last_speed_text = ""
	_last_gear_text = ""
	_last_rpm_text = ""
	_last_time_text = ""
	_last_top_text = ""

func _fmt_time(t: float) -> String:
	var total := maxf(0.0, t)
	var mins := int(total / 60.0)
	var secs := total - float(mins) * 60.0
	return "%02d:%04.1f" % [mins, secs]

func refresh(state: Dictionary) -> void:
	if root == null or state.is_empty():
		return
	var display := str(state.get("track_display", ""))
	if track_label.text != display:
		track_label.text = display
	var sub := "%s · %s" % [str(state.get("track_cn", "")), str(state.get("car_display", ""))]
	if sub_label.text != sub:
		sub_label.text = sub

	var speed_text := str(int(round(float(state.get("speed_kmh", 0.0)))))
	if speed_text != _last_speed_text:
		speed_label.text = speed_text
		_last_speed_text = speed_text

	var gear_text := str(state.get("gear", "N"))
	if gear_text != _last_gear_text:
		gear_label.text = gear_text
		gear_label.add_theme_color_override("font_color", RenfsUI.C_WARN if gear_text == "R" else RenfsUI.C_ACCENT)
		_last_gear_text = gear_text

	var rpm_val := int(round(float(state.get("rpm", 0.0)) / 10.0) * 10.0)
	var rpm_text := "%d RPM" % rpm_val
	if rpm_text != _last_rpm_text:
		rpm_label.text = rpm_text
		_last_rpm_text = rpm_text
	if rpm_bar != null:
		rpm_bar.set_ratio(float(state.get("rpm_ratio", 0.0)))

	var time_text := _fmt_time(float(state.get("elapsed", 0.0)))
	if time_text != _last_time_text:
		time_label.text = time_text
		_last_time_text = time_text
	var top_text := "最高 %d km/h" % int(round(float(state.get("top_speed", 0.0))))
	if top_text != _last_top_text:
		top_label.text = top_text
		_last_top_text = top_text

	# --- minimap: the car, heading up
	if minimap != null:
		minimap.set_car(
			float(state.get("car_x", 0.0)),
			float(state.get("car_z", 0.0)),
			float(state.get("car_yaw", 0.0)))
		minimap.queue_redraw()
