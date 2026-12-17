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

const TEX_NORMAL := "res://assets/image/Menu_Bar_Normal.png"
const TEX_SELECTED := "res://assets/image/Menu_Bar_Selected.png"
## 确认键（NEXT / START）专用：绿底，跟取消键一眼分得开。
const TEX_CONFIRM := "res://assets/image/Menu_Bar_Confirm.png"
const TEX_CONFIRM_SELECTED := "res://assets/image/Menu_Bar_Confirm_Selected.png"
## 取消键（BACK）专用：红底。
const TEX_CANCEL := "res://assets/image/Menu_Bar_Cancel.png"
const TEX_CANCEL_SELECTED := "res://assets/image/Menu_Bar_Cancel_Selected.png"

const TEXT_IDLE := Color("a9b7c3")
const TEXT_SELECTED := Color("ffd83d")
const TEXT_DISABLED := Color("3d4a55")
const VALUE_IDLE := Color("8fb6ff")
const VALUE_SELECTED := Color("ffffff")

## 确认键白字绿底、取消键白字红底。两个都不走通用的「选中变黄字」——
## 免得主操作和普通菜单项糊在一起。
const CONFIRM_TEXT := Color("e6f7ec")
const CONFIRM_TEXT_ACTIVE := Color("ffffff")
const CANCEL_TEXT := Color("f6e2e3")
const CANCEL_TEXT_ACTIVE := Color("ffffff")

## 普通态不再压暗：新贴图（tools/make_menu_bars.gd 画的）本身就是近黑的底 +
## 细银边，跟设计稿一致。只有禁用项再压一档。
const MOD_IDLE := Color(1, 1, 1)
const MOD_SELECTED := Color(1, 1, 1)
const MOD_DISABLED := Color(0.42, 0.46, 0.52)

## 贴图左斜切占的宽度比例。
##
## 新贴图的斜切量是 42 px（940 px 宽的贴图），也就是 470 px 宽的菜单条里 21 px。
## 文字所在高度那段的有效左边框在 14 px 左右，起点取 33 px（7%）留出余量 ——
## 新贴图左边是干净的（设计稿里本来就没有装饰斜条纹），文字紧挨着斜边起排，
## 跟设计稿一致。
const SLANT_RATIO := 0.07
## 右侧方格旗占的宽度比例（贴图里方格旗从 78% 处开始）
const FLAG_RATIO := 0.22
## 文字整体往上提的像素数。
##
## 显示字体的 ascent/descent 撑出的行盒比字形本身高，Label 按行盒居中时
## 字形就偏下 —— 这里把标签矩形往上平移找平。数值是量出来的：新贴图下条身
## 中线在 272.5 px，文字中线 269.5 px，还差 3 px（之前那张贴图的条身更矮，
## 同样的字要提 5 px）。
const TEXT_LIFT := 2.0
## 变体：确认 / 取消两种按钮样式。
##
## 取消键（BACK）走红底白字，确认键（NEXT / START）走绿底白字 —— 这是游戏里
## 最常见的一套确认 / 取消配色区分，并排时不用读字也知道谁是谁。
enum Variant {
	NORMAL,   ## 普通菜单项：暗底，选中变蓝边黄字
	CONFIRM,  ## 确认键：绿底白字
	CANCEL,   ## 取消键：红底白字
}

var _bg: TextureRect
var _label: Label
var _value: Label
var _tag: Label
var _selected := false
var _hovered := false
var _font_size := 28
## 选中时的文字颜色。
##
## 普通菜单项默认黄字（NFS 菜单的经典信号）；设计稿里的暂停菜单选中项是
## 白字，暂停菜单自己改成白的。
var selected_text_color := Color("ffd83d")
## 当前样式变体（普通 / 确认 / 取消），set_variant() 改。
var variant := Variant.NORMAL
## 一直保持选中外观（主按钮用：START 那种「默认就该被看见」的条）。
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
	# 贴图是 2 倍分辨率（940×92 显示成 470×46），缩小时走 mipmap，
	# 否则那根 1 px 的描边会闪。
	_bg.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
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

## 切成另一种按钮样式（确认 / 取消）。要在 setup() 之后调。
func set_variant(v: int) -> void:
	variant = v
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
	if variant == Variant.NORMAL:
		# 普通菜单项：文字紧挨斜边起排，右边给方格旗让位。
		_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_label.offset_left = slant
		_label.offset_right = -w * FLAG_RATIO
		_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	else:
		# 确认 / 取消键：文字在条子正中。条子是平行四边形（左边被斜切挖掉），
		# 所以居中要对齐到 (slant + w) / 2，不是 w / 2 —— 差 slant / 2 才是
		# 看着真正在中间。
		_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_label.offset_left = slant
		_label.offset_right = 0
		_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.offset_top = -TEXT_LIFT
	_label.offset_bottom = -TEXT_LIFT
	if _value != null:
		_value.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_value.offset_left = slant
		_value.offset_right = -w * FLAG_RATIO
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
		_tag.offset_right = -w * FLAG_RATIO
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
	var tex := TEX_SELECTED if on else TEX_NORMAL
	match variant:
		Variant.CONFIRM:
			tex = TEX_CONFIRM_SELECTED if on else TEX_CONFIRM
		Variant.CANCEL:
			tex = TEX_CANCEL_SELECTED if on else TEX_CANCEL
	_bg.texture = load(tex)
	_bg.modulate = MOD_SELECTED if on else (MOD_DISABLED if disabled else MOD_IDLE)
	if _label != null:
		var col := selected_text_color if on else (TEXT_DISABLED if disabled else TEXT_IDLE)
		if variant == Variant.CONFIRM:
			col = CONFIRM_TEXT_ACTIVE if on else CONFIRM_TEXT
		elif variant == Variant.CANCEL:
			col = CANCEL_TEXT_ACTIVE if on else CANCEL_TEXT
		if disabled:
			col = TEXT_DISABLED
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
