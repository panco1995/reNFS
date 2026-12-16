extends CanvasLayer
## Pause overlay. Runs with PROCESS_MODE_ALWAYS so it works while the tree is paused.

signal resume_requested
signal reset_requested
signal exit_requested
## 视角设置改了（开关 / 灵敏度 / 回中 / 镜头视角）。
signal look_changed
## 画面设置改了（辉光开关）。
signal render_changed

var _dim: ColorRect
var _panel: PanelContainer
var _sub: Label
var _btn_resume: Button
var _btn_reset: Button
var _btn_exit: Button
var _look_value_labels: Dictionary = {}
var _render_value_labels: Dictionary = {}
## 当前赛道是不是夜里的（决定车灯那一行显示什么）。
var _night := false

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
	col.add_child(RenfsUI.thick_line(Color(1, 1, 1, 0.07), 1))
	col.add_child(RenfsUI.spacer(false, false, Vector2(0, 2)))
	col.add_child(RenfsUI.make_label("设置", 13, RenfsUI.C_ACCENT, 800))
	# 两列排布：竖排会把面板撑出 720 px（1280×720 下顶满屏幕、按钮全挤在屏幕
	# 边上）。六项两列 = 三行。
	var settings_grid := GridContainer.new()
	settings_grid.columns = 2
	settings_grid.add_theme_constant_override("h_separation", 8)
	settings_grid.add_theme_constant_override("v_separation", 6)
	settings_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(settings_grid)
	for opt in [LookSettings.Opt.ENABLED, LookSettings.Opt.RECENTER,
			LookSettings.Opt.SENSITIVITY, LookSettings.Opt.VIEW]:
		settings_grid.add_child(_make_look_row(int(opt)))
	settings_grid.add_child(_make_render_row(int(RenderSettings.Opt.GLOW)))
	settings_grid.add_child(_make_render_row(int(RenderSettings.Opt.HEADLIGHTS)))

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

## 视角设置的一行：左边是名字，右边是当前值，点一下切到下一个值。
##
## 数值只有一格一格循环（开/关、很慢…很快），所以做成按钮而不是下拉框 ——
## 暂停时鼠标是放开的，点一下就切，不用在列表里挑。
##
## ⚠️ 最小宽度必须写死：按钮的文字不是它的 text（内容是自己塞进去的 HBox），
## 所以按钮的最小宽度就是 0 —— 放进两列网格里列宽会被压成 0，文字直接叠在一起。
## 186 是「名字 + 值 + 内边距」刚好放得下的宽度（面板内宽 388 = 186×2 + 8）。
func _make_look_row(opt: int) -> Button:
	var value := RenfsUI.make_label("", 14, RenfsUI.C_ACCENT, 700)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_look_value_labels[opt] = value
	var b := _make_setting_row(LookSettings.label(opt), value)
	b.pressed.connect(func(): _cycle_look(opt))
	return b

## 画面设置的一行（辉光 / 车灯）。跟视角设置共用同一个行控件 —— 两边长得
## 一样，区别只是数据来源和切换后通知谁。
##
## width：默认 186（两列网格里的宽度）。
func _make_render_row(opt: int, width: float = 186.0) -> Button:
	var value := RenfsUI.make_label("", 14, RenfsUI.C_ACCENT, 700)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_render_value_labels[opt] = value
	var b := _make_setting_row(RenderSettings.label(opt), value, width)
	b.pressed.connect(func(): _cycle_render(opt))
	return b

## 一行设置：左边名字，右边当前值。值那一格是外面塞进来的 Label，
## 因为切换后要原地更新它。
func _make_setting_row(name_text: String, value: Label, width: float = 186.0) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(width, 38)
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	RenfsUI.apply_button_style(
		b,
		RenfsUI.flat_box(RenfsUI.C_PANEL, RenfsUI.C_LINE, 1, 8),
		RenfsUI.flat_box(RenfsUI.C_PANEL_HI, RenfsUI.C_LINE_HI, 1, 8),
		RenfsUI.flat_box(RenfsUI.C_PANEL, RenfsUI.C_ACCENT, 1, 8),
		RenfsUI.flat_box(Color(0, 0, 0, 0), RenfsUI.C_ACCENT, 1, 8)
	)
	var content := RenfsUI.hbox(10)
	b.add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 10
	content.offset_right = -10
	content.add_child(RenfsUI.make_label(name_text, 14, RenfsUI.C_MUTED, 600))
	content.add_child(RenfsUI.spacer(true, false))
	content.add_child(value)
	return b

func _cycle_look(opt: int) -> void:
	LookSettings.cycle(opt)
	_refresh_look_rows()
	look_changed.emit()

func _cycle_render(opt: int) -> void:
	RenderSettings.cycle(opt)
	_refresh_render_rows()
	render_changed.emit()

## 刷新每一行右边显示的值（菜单打开时读一次盘，之后跟着设置走）。
func _refresh_look_rows() -> void:
	for opt in _look_value_labels:
		var l: Label = _look_value_labels[opt]
		l.text = LookSettings.value_label(int(opt))

func _refresh_render_rows() -> void:
	for opt in _render_value_labels:
		var l: Label = _render_value_labels[opt]
		if int(opt) == RenderSettings.Opt.HEADLIGHTS:
			l.text = RenderSettings.headlight_label(_night)
		else:
			l.text = RenderSettings.value_label(int(opt))

func show_for(session) -> void:
	if session != null:
		_sub.text = "%s · %s" % [str(session.track.display), str(session.spec.display)]
		_night = session.is_night
	_refresh_look_rows()
	_refresh_render_rows()
	visible = true
	if _btn_resume != null:
		_btn_resume.grab_focus.call_deferred()

func hide_menu() -> void:
	visible = false
