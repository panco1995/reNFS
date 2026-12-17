class_name MenuItem
extends Button
## 斜切风格的菜单条（设计稿里那种一条一条的斜按钮）。
##
## 底图用现成的两张 PNG（assets/image/Menu_Button_*.png）：普通态是灰黑渐变条，
## 右侧带方格旗；选中态是蓝色发光条。文字**不画进贴图**，单独摆在控件上 ——
## 一来要能换文案，二来选中时文字要变黄。
##
## 左右留白按贴图实测算（见下面的 SLANT_RATIO / FLAG_RATIO）：左边让开斜切和
## 装饰斜条纹，右边让开方格旗，文字摆在中间那段平的地方。

const TEX_NORMAL := "res://assets/image/Menu_Button_Normal_Gray.png"
const TEX_SELECTED := "res://assets/image/Menu_Button_Selected_Blue.png"

const TEXT_IDLE := Color("a9b7c3")
const TEXT_SELECTED := Color("ffd83d")
const TEXT_DISABLED := Color("3d4a55")
const VALUE_IDLE := Color("8fb6ff")
const VALUE_SELECTED := Color("ffffff")

## 普通态的贴图压暗。原图是亮银色的，直接铺上去整个菜单会白成一片 ——
## 设计稿里没选中的项是暗灰的，只有选中的那条才亮。
const MOD_IDLE := Color(0.62, 0.66, 0.73)
const MOD_SELECTED := Color(1, 1, 1)
const MOD_DISABLED := Color(0.34, 0.38, 0.44)

## 贴图左斜切 + 装饰条纹占的宽度比例。
##
## 不是拍脑袋的数，是量贴图量出来的：贴图 2151 px 宽，左侧三条装饰斜条纹在
## 470 px 宽的菜单条里分别落在 37~41 / 51~66 / 78~94（条纹在条子越靠上
## 越靠右）。所以文字起点必须落在 94 px 之后才不会压住条纹 —— 取 24%
## （113 px），离条纹留出 19 px 余量，视觉上文字和条纹也彻底分开。
## 右边方格旗从 315 px 开始，最长的 Multiplayer 也就 233 px 收尾，两头都不碰。
const SLANT_RATIO := 0.24
## 右侧方格旗占的宽度比例（贴图里方格旗从 315 px 处开始）
const FLAG_RATIO := 0.22
## 文字整体往上提的像素数。
##
## 显示字体的 ascent/descent 撑出的行盒比字形本身高，Label 按行盒居中时
## 字形就偏下 —— 实测文字中线比条身中线低 5 px，底边几乎贴着条子的下沿。
## 这里直接把标签矩形往上平移 5 px 找平。
const TEXT_LIFT := 5.0

var _bg: TextureRect
var _label: Label
var _value: Label
var _tag: Label
var _selected := false
var _hovered := false
var _font_size := 28
## 一直保持选中外观（主按钮用：START RACE 那种「默认就该被看见」的条）。
var always_selected := false

func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	# 贴图自己就是全部外观，按钮本体别再画一层底色。
	for sb in ["normal", "hover", "pressed", "focus", "disabled"]:
		add_theme_stylebox_override(sb, StyleBoxEmpty.new())

func _ready() -> void:
	focus_entered.connect(_on_focus_entered)
	focus_exited.connect(_on_focus_exited)
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	resized.connect(_layout_text)
	_layout_text()

## 建好一个菜单条：文字、尺寸、字号。
func setup(text: String, item_size: Vector2, font_size: int = 28) -> void:
	custom_minimum_size = item_size
	size = item_size
	_font_size = font_size

	_bg = TextureRect.new()
	_bg.texture = load(TEX_NORMAL)
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_SCALE
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)

	_label = Label.new()
	_label.text = text
	_label.add_theme_font_override("font", RenfsUI.display_font(900, -0.22))
	_label.add_theme_font_size_override("font_size", font_size)
	_label.add_theme_color_override("font_color", TEXT_IDLE)
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)

	_value = Label.new()
	_value.add_theme_font_override("font", RenfsUI.display_font(700, -0.1))
	_value.add_theme_font_size_override("font_size", int(font_size * 0.62))
	_value.add_theme_color_override("font_color", VALUE_IDLE)
	_value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_value.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_value)

	_tag = Label.new()
	_tag.add_theme_font_override("font", RenfsUI.display_font(800, -0.12))
	_tag.add_theme_font_size_override("font_size", int(font_size * 0.45))
	_tag.add_theme_color_override("font_color", Color(1, 1, 1, 0.35))
	_tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tag)

	_layout_text()
	_refresh_style()

## 右边显示一个值（设置项用）。空串就藏起来。
func set_value(text: String) -> void:
	if _value == null:
		return
	_value.text = text
	_value.visible = text != ""
	_layout_text()

## 右边挂一个小标签（比如 SOON）。
func set_tag(text: String) -> void:
	if _tag == null:
		return
	_tag.text = text
	_tag.visible = text != ""
	_layout_text()

func _layout_text() -> void:
	if _label == null:
		return
	var w := size.x
	var slant := w * SLANT_RATIO
	var flag := w * FLAG_RATIO
	_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_label.offset_left = slant
	_label.offset_right = -flag
	_label.offset_top = -TEXT_LIFT
	_label.offset_bottom = -TEXT_LIFT
	if _value != null:
		_value.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_value.offset_left = slant
		_value.offset_right = -flag
		_value.offset_top = -TEXT_LIFT
		_value.offset_bottom = -TEXT_LIFT
	if _tag != null:
		# 标签紧跟在文字后面（不是贴右边）：右边是方格旗，标签压上去就看不清了。
		var tw := 0.0
		var font := _label.get_theme_font("font")
		if font != null:
			tw = font.get_string_size(_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size).x
		_tag.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_tag.offset_left = slant + tw + 14.0
		_tag.offset_right = -flag
		_tag.offset_top = -TEXT_LIFT
		_tag.offset_bottom = -TEXT_LIFT
		_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT

## 当前是不是「选中」（聚焦 / 鼠标悬停 / 手动置位）。
func is_selected() -> bool:
	return _selected

func set_selected(on: bool) -> void:
	_selected = on
	_refresh_style()

func _refresh_style() -> void:
	if _bg == null:
		return
	var on := _selected or _hovered or always_selected
	_bg.texture = load(TEX_SELECTED if on else TEX_NORMAL)
	_bg.modulate = MOD_SELECTED if on else (MOD_DISABLED if disabled else MOD_IDLE)
	if _label != null:
		var col := TEXT_SELECTED if on else (TEXT_DISABLED if disabled else TEXT_IDLE)
		_label.add_theme_color_override("font_color", col)
	if _value != null:
		_value.add_theme_color_override("font_color", VALUE_SELECTED if on else VALUE_IDLE)

func _on_focus_entered() -> void:
	set_selected(true)

func _on_focus_exited() -> void:
	if not _hovered and not always_selected:
		set_selected(false)

func _on_mouse_entered() -> void:
	if disabled:
		return
	_hovered = true
	set_selected(true)
	# 鼠标指哪就选哪，键盘跟着走 —— 否则鼠标停在 A 上、键盘焦点在 B 上，
	# 高亮和实际会激活的那一项对不上。
	grab_focus()

func _on_mouse_exited() -> void:
	_hovered = false
	if not has_focus():
		set_selected(false)
