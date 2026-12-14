extends CanvasLayer
## Pause overlay. Runs with PROCESS_MODE_ALWAYS so it works while the tree is paused.

signal resume_requested
signal reset_requested
signal exit_requested

var _dim: ColorRect
var _panel: PanelContainer
var _sub: Label
var _btn_resume: Button
var _btn_reset: Button
var _btn_exit: Button

func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	visible = false

func _build() -> void:
	_dim = ColorRect.new()
	_dim.color = Color(0.015, 0.022, 0.03, 0.72)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", RenfsUI.flat_box(Color("0f151a"), RenfsUI.C_LINE_HI, 1, 14, Vector4(30, 26, 30, 26)))
	_panel.custom_minimum_size = Vector2(440, 0)
	center.add_child(_panel)

	var col := RenfsUI.vbox(10)
	_panel.add_child(col)

	var tag := RenfsUI.hbox(8)
	col.add_child(tag)
	var bar := ColorRect.new()
	bar.color = RenfsUI.C_ACCENT
	bar.custom_minimum_size = Vector2(26, 4)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.add_child(bar)
	tag.add_child(RenfsUI.make_label("PAUSED", 13, RenfsUI.C_ACCENT, 800))
	col.add_child(RenfsUI.spacer(false, false, Vector2(0, 2)))
	col.add_child(RenfsUI.make_label("已暂停", 38, RenfsUI.C_TEXT, 900, true))
	_sub = RenfsUI.make_label("", 14, RenfsUI.C_MUTED, 500)
	col.add_child(_sub)
	col.add_child(RenfsUI.spacer(false, false, Vector2(0, 6)))
	col.add_child(RenfsUI.thick_line(Color(1, 1, 1, 0.07), 1))
	col.add_child(RenfsUI.spacer(false, false, Vector2(0, 6)))

	_btn_resume = _make_button("继续驾驶", "Esc", true)
	_btn_resume.pressed.connect(func(): resume_requested.emit())
	col.add_child(_btn_resume)

	_btn_reset = _make_button("重置车辆", "R", false)
	_btn_reset.pressed.connect(func(): reset_requested.emit())
	col.add_child(_btn_reset)

	_btn_exit = _make_button("返回主菜单", "", false)
	_btn_exit.pressed.connect(func(): exit_requested.emit())
	col.add_child(_btn_exit)

	col.add_child(RenfsUI.spacer(false, false, Vector2(0, 4)))
	var credit := RenfsUI.make_label("车辆物理 · Godot Easy Vehicle Physics（MIT）", 11, RenfsUI.C_DIM, 500)
	credit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(credit)

func _make_button(text: String, key_hint: String, primary: bool) -> Button:
	var b := Button.new()
	b.text = text if key_hint == "" else "%s    %s" % [text, key_hint]
	b.custom_minimum_size = Vector2(0, 52)
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font", RenfsUI.font(800, true if primary else false))
	b.add_theme_font_size_override("font_size", 21 if primary else 18)
	if primary:
		RenfsUI.apply_button_style(
			b,
			RenfsUI.flat_box(RenfsUI.C_ACCENT, RenfsUI.C_ACCENT, 0, 8),
			RenfsUI.flat_box(Color("e3ff72"), Color("ffffff"), 0, 8),
			RenfsUI.flat_box(Color("b3dd2c"), Color("b3dd2c"), 0, 8),
			RenfsUI.flat_box(Color(0, 0, 0, 0), Color("ffffff"), 2, 8)
		)
		for cname in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(cname, RenfsUI.C_ON_ACCENT)
	else:
		RenfsUI.apply_button_style(
			b,
			RenfsUI.flat_box(RenfsUI.C_PANEL, RenfsUI.C_LINE, 1, 8),
			RenfsUI.flat_box(RenfsUI.C_PANEL_HI, RenfsUI.C_LINE_HI, 1, 8),
			RenfsUI.flat_box(RenfsUI.C_PANEL, RenfsUI.C_ACCENT, 1, 8),
			RenfsUI.flat_box(Color(0, 0, 0, 0), RenfsUI.C_ACCENT, 1, 8)
		)
	return b

func show_for(session) -> void:
	if session != null:
		_sub.text = "%s · %s" % [str(session.track.display), str(session.spec.display)]
	visible = true
	if _btn_resume != null:
		_btn_resume.grab_focus.call_deferred()

func hide_menu() -> void:
	visible = false
