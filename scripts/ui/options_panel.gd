class_name OptionsPanel
extends Control
## 主菜单上的 OPTIONS 覆盖层：能真的改设置，不是摆设。
##
## 改的东西就两处 —— 视角（scripts/core/look_settings.gd）和画面
## （scripts/core/render_settings.gd）。设置本身存在 user://settings.cfg，
## 这里只负责显示和点一下切一档。
##
## 文案是英文的，但设置项的文案在核心文件里是中文（暂停菜单在用）。
## 所以这里**自己维护一份英文表**，不去改核心文件 —— 改了会把暂停菜单的中文
## 也一起改掉，那是另一块界面，不该被主菜单的重构带着走。

signal closed
signal look_changed
signal render_changed

const ITEM_W := 470.0
const ITEM_H := 40.0

const C_PANEL := Color("081020")
const C_LINE := Color("2f6fd0")
const C_SECTION := Color("8fb6ff")
const C_TEXT := Color("dbe6f2")

## 灵敏度档位的英文（顺序跟 LookSettings.SENSITIVITY_DEG 一致：最慢 → 最快）。
const EN_SENSITIVITY := ["Very Slow", "Slow", "Medium", "Fast", "Very Fast"]
## 视角的英文名（按 CameraRig.VIEWS 的顺序，键是视角 id）。
const EN_VIEWS := {"close": "Close Chase", "far": "Far Chase", "hood": "Hood"}

var _look_rows: Dictionary = {}
var _render_rows: Dictionary = {}
var _first_row: MenuItem


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.03, 0.07, 0.82)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_box())
	panel.custom_minimum_size = Vector2(540, 0)
	center.add_child(panel)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(col)

	var title := Label.new()
	title.text = "OPTIONS"
	title.add_theme_font_override("font", RenfsUI.display_font(900, -0.2))
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", C_TEXT)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(title)

	var rule := ColorRect.new()
	rule.color = C_LINE
	rule.custom_minimum_size = Vector2(0, 2)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(rule)

	col.add_child(_section("CAMERA"))
	for opt in [LookSettings.Opt.ENABLED, LookSettings.Opt.SENSITIVITY,
			LookSettings.Opt.RECENTER, LookSettings.Opt.VIEW]:
		col.add_child(_make_look_row(int(opt)))

	col.add_child(_section("GRAPHICS"))
	col.add_child(_make_render_row(int(RenderSettings.Opt.GLOW)))

	col.add_child(RenfsUI.spacer(false, false, Vector2(0, 4)))
	col.add_child(_make_back())


func _panel_box() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = C_PANEL
	sb.border_color = C_LINE
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(0)
	sb.content_margin_left = 34
	sb.content_margin_right = 34
	sb.content_margin_top = 24
	sb.content_margin_bottom = 24
	sb.anti_aliasing = true
	return sb


func _section(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", RenfsUI.display_font(800, -0.14))
	l.add_theme_font_size_override("font_size", 17)
	l.add_theme_color_override("font_color", C_SECTION)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## 一行设置：左边名字，右边当前值，点一下切到下一档。
func _make_look_row(opt: int) -> MenuItem:
	var row := MenuItem.new()
	row.setup(_look_label(opt), Vector2(ITEM_W, ITEM_H), 17)
	row.pressed.connect(func(): _cycle_look(opt))
	_look_rows[opt] = row
	if _first_row == null:
		_first_row = row
	return row


func _make_render_row(opt: int) -> MenuItem:
	var row := MenuItem.new()
	row.setup(_render_label(opt), Vector2(ITEM_W, ITEM_H), 17)
	row.pressed.connect(func(): _cycle_render(opt))
	_render_rows[opt] = row
	return row


func _make_back() -> MenuItem:
	var b := MenuItem.new()
	b.setup("Back", Vector2(ITEM_W, ITEM_H), 19)
	b.pressed.connect(func(): closed.emit())
	return b


# ---------------------------------------------------------------- 文案

func _look_label(opt: int) -> String:
	match opt:
		LookSettings.Opt.ENABLED:
			return "Mouse Look"
		LookSettings.Opt.SENSITIVITY:
			return "Sensitivity"
		LookSettings.Opt.RECENTER:
			return "Auto Recenter"
		LookSettings.Opt.VIEW:
			return "Camera View"
	return ""


func _render_label(opt: int) -> String:
	if opt == RenderSettings.Opt.GLOW:
		return "Glow"
	return ""


## 视角的英文名表（按 CameraRig.VIEWS 的顺序）。
func _view_names() -> Array:
	var out: Array = []
	for v: Dictionary in CameraRig.VIEWS:
		out.append(str(EN_VIEWS.get(str(v["id"]), str(v["id"]))))
	return out


func _look_value_text(opt: int) -> String:
	var v := LookSettings.value_of(opt)
	match opt:
		LookSettings.Opt.ENABLED, LookSettings.Opt.RECENTER:
			# 设置里 0 = 开、1 = 关
			return "On" if v == 0 else "Off"
		LookSettings.Opt.SENSITIVITY:
			return EN_SENSITIVITY[clampi(v, 0, EN_SENSITIVITY.size() - 1)]
		LookSettings.Opt.VIEW:
			var names := _view_names()
			return str(names[clampi(v, 0, names.size() - 1)])
	return str(v)


func _render_value_text(opt: int) -> String:
	return "On" if RenderSettings.value_of(opt) == 0 else "Off"


# ---------------------------------------------------------------- 切换

func _cycle_look(opt: int) -> void:
	LookSettings.cycle(opt)
	_refresh_look_rows()
	look_changed.emit()


func _cycle_render(opt: int) -> void:
	RenderSettings.cycle(opt)
	_refresh_render_rows()
	render_changed.emit()


func _refresh_look_rows() -> void:
	for opt in _look_rows:
		var row: MenuItem = _look_rows[opt]
		row.set_value(_look_value_text(int(opt)))


func _refresh_render_rows() -> void:
	for opt in _render_rows:
		var row: MenuItem = _render_rows[opt]
		row.set_value(_render_value_text(int(opt)))


# ---------------------------------------------------------------- 开关

## 打开面板并把焦点落在第一行上。
func show_panel() -> void:
	_refresh_look_rows()
	_refresh_render_rows()
	visible = true
	if _first_row != null:
		_first_row.grab_focus.call_deferred()


func focus_first() -> void:
	if _first_row != null:
		_first_row.grab_focus.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("pause"):
		closed.emit()
		get_viewport().set_input_as_handled()
