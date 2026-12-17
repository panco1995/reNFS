extends Control
## 主菜单（第一屏）：按设计稿做的 NFS 风格界面。
##
## 版面：背景大图 + 左侧压暗渐变 + 文字 LOGO + 一列斜切菜单条 + 底部按键提示。
##
## 层级关系：选赛道 / 选车是**二级页面**（scripts/ui/menu.gd），从 Quick Race 或
## Car Select 进去；Career / Multiplayer 还没做，置灰标 SOON；Options 是本页上的
## 覆盖层（scripts/ui/options_panel.gd）。
##
## 文案全英文：这一屏是照着 NFS 原版菜单复刻的，字面的味道也一起复刻。
## （游戏内的 HUD、暂停菜单仍是中文，不在这一屏的范围内。）

signal quick_race_requested
signal car_select_requested
signal options_requested
signal quit_requested
## 设置面板改了视角 / 画面设置（透传给 main.gd，让改动立刻生效）
signal look_changed
signal render_changed

const TEX_BG := "res://assets/image/main_bg.png"

const C_DEEP := Color("050a12")
const C_BLUE := Color("3d8bff")
const C_BLUE_SOFT := Color("8fb6ff")
const C_YELLOW := Color("ffd83d")
const C_TEXT := Color("e8eef5")

## 菜单条的几何。左边 11% 的斜切 + 右边 20% 的方格旗，文字只占中间那段。
const ITEM_W := 470.0
const ITEM_H := 46.0
const ITEM_GAP := 10.0
const MENU_X := 58.0
const MENU_TOP := 250.0

var _items: Array[MenuItem] = []
var _hint: Label
var _options: OptionsPanel
var _first_enabled: MenuItem


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()


# ---------------------------------------------------------------- build

func _build() -> void:
	_add_background()
	_add_logo()
	_add_menu()
	_add_footer()


## 背景大图 + 左侧压暗 + 底部压暗 + 蓝色边框。
func _add_background() -> void:
	var bg := TextureRect.new()
	bg.texture = load(TEX_BG)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	# 左边压一层暗的：菜单和 LOGO 都压在这半边上，不压暗就看不清字。
	add_child(_gradient(Color(0.01, 0.03, 0.07, 0.93), Color(0.01, 0.03, 0.07, 0.0), Vector2(0, 0), Vector2(0.62, 1)))
	# 底部也压一层：按键提示那行压在亮路面上会看不清。
	add_child(_gradient(Color(0.01, 0.03, 0.07, 0.0), Color(0.01, 0.02, 0.05, 0.9), Vector2(0, 0.74), Vector2(1, 1)))

	var frame := Frame.new()
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)


## 左右（or 上下）线性渐变的遮罩贴图。
func _gradient(from: Color, to: Color, from_uv: Vector2, to_uv: Vector2) -> TextureRect:
	var g := Gradient.new()
	g.set_color(0, from)
	g.set_color(1, to)
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 256
	gt.height = 256
	gt.fill_from = from_uv
	gt.fill_to = to_uv
	var tr := TextureRect.new()
	tr.texture = gt
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


## 文字 LOGO：「reNFS」用字体画出来（没有 LOGO 素材，先用文字顶着）。
func _add_logo() -> void:
	var logo := Logo.new()
	logo.position = Vector2(MENU_X - 4, 30)
	logo.custom_minimum_size = Vector2(560, 104)
	logo.size = Vector2(560, 104)
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(logo)

	var banner := Banner.new()
	banner.position = Vector2(MENU_X + 6, 138)
	banner.custom_minimum_size = Vector2(330, 32)
	banner.size = Vector2(330, 32)
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(banner)


func _add_menu() -> void:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", int(ITEM_GAP))
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.position = Vector2(MENU_X, MENU_TOP)
	col.size = Vector2(ITEM_W, 0)
	add_child(col)

	# 顺序跟设计稿一致。Career / Multiplayer 还没做 —— 置灰标 SOON，
	# 键鼠都跳过它们，避免玩家按了半天没反应。
	_add_item(col, "Quick Race", "Pick a track and a car, then race.", true)
	_add_item(col, "Career", "Career mode is still being built.", false, "SOON")
	_add_item(col, "Multiplayer", "Multiplayer is still being built.", false, "SOON")
	_add_item(col, "Car Select", "Browse the track and car roster.", true)
	_add_item(col, "Options", "Camera, sensitivity and graphics.", true)
	_add_item(col, "Quit", "Exit reNFS.", true)

	_hint = Label.new()
	_hint.add_theme_font_override("font", RenfsUI.font(600))
	_hint.add_theme_font_size_override("font_size", 14)
	_hint.add_theme_color_override("font_color", Color(0.75, 0.83, 0.92, 0.75))
	_hint.position = Vector2(MENU_X + 4, MENU_TOP + ITEM_H * 6 + ITEM_GAP * 5 + 12)
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hint)


func _add_item(col: VBoxContainer, text: String, hint: String, enabled: bool, tag: String = "") -> void:
	var item := MenuItem.new()
	item.name = text.replace(" ", "")
	# disabled 要在 setup 之前设：setup 结尾会按 disabled 重画一次外观。
	item.disabled = not enabled
	item.setup(text, Vector2(ITEM_W, ITEM_H), 22)
	item.set_tag(tag)
	item.focus_entered.connect(func(): _set_hint(hint))
	if enabled:
		if _first_enabled == null:
			_first_enabled = item
		match text:
			"Quick Race":
				item.pressed.connect(func(): quick_race_requested.emit())
			"Car Select":
				item.pressed.connect(func(): car_select_requested.emit())
			"Options":
				item.pressed.connect(func(): options_requested.emit())
			"Quit":
				item.pressed.connect(func(): quit_requested.emit())
	col.add_child(item)
	_items.append(item)


func _set_hint(text: String) -> void:
	if _hint != null:
		_hint.text = text


# ---------------------------------------------------------------- footer

func _add_footer() -> void:
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 26)
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot.position = Vector2(MENU_X, 648)
	foot.size = Vector2(700, 34)
	add_child(foot)

	var sel := Glyph.new()
	sel.glyph = Glyph.Kind.X
	sel.custom_minimum_size = Vector2(26, 26)
	sel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(sel)
	foot.add_child(_foot_label("Select"))

	var back := Glyph.new()
	back.glyph = Glyph.Kind.TRIANGLE
	back.custom_minimum_size = Vector2(26, 26)
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(back)
	foot.add_child(_foot_label("Back"))

	var ver := Label.new()
	ver.text = "PROTOTYPE v0.1"
	ver.add_theme_font_override("font", RenfsUI.display_font(700, -0.1))
	ver.add_theme_font_size_override("font_size", 13)
	ver.add_theme_color_override("font_color", Color(1, 1, 1, 0.35))
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ver.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ver.position = Vector2(1080, 654)
	ver.size = Vector2(150, 24)
	add_child(ver)


func _foot_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", RenfsUI.display_font(700, -0.12))
	l.add_theme_font_size_override("font_size", 18)
	l.add_theme_color_override("font_color", Color(0.88, 0.93, 0.98, 0.9))
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


# ---------------------------------------------------------------- options

## 打开设置覆盖层（Options 页）。
func show_options() -> void:
	if _options == null:
		_options = OptionsPanel.new()
		_options.closed.connect(hide_options)
		_options.look_changed.connect(func(): look_changed.emit())
		_options.render_changed.connect(func(): render_changed.emit())
		add_child(_options)
	# 设置面板开着的时候，主菜单那一列不许再抢焦点 ——
	# 不然 Tab 几下就跑到面板背后的菜单项上，看着像面板自己关了。
	_set_items_focusable(false)
	_options.show_panel()


func hide_options() -> void:
	if _options != null:
		_options.visible = false
	_set_items_focusable(true)
	# 设置面板盖住了整屏，关掉之后要把焦点还给主菜单，
	# 否则键盘还按在已经看不见的那一项上。
	focus_first.call_deferred()


func _set_items_focusable(on: bool) -> void:
	for item in _items:
		if item.disabled:
			continue
		item.focus_mode = Control.FOCUS_ALL if on else Control.FOCUS_NONE


func options_visible() -> bool:
	return _options != null and _options.visible


# ---------------------------------------------------------------- focus

## 键盘第一下落在哪个菜单项上。
func focus_first() -> void:
	if _first_enabled != null:
		_first_enabled.grab_focus.call_deferred()


## 从二级页面回主菜单时，把焦点还回第一项。
func focus_default() -> void:
	focus_first()


# ---------------------------------------------------------------- 内部控件

## 「reNFS」文字 LOGO：投影 + 深蓝勾边 + 金属面 + 一点高光。
class Logo extends Control:
	var text := "reNFS"
	var font_size := 112

	func _draw() -> void:
		var f := RenfsUI.display_font(900, -0.30, 0.04)
		var base := Vector2(0, font_size * 0.84)
		# 落在车身上的投影
		draw_string(f, base + Vector2(5, 7), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0, 0, 0, 0.5))
		# 深蓝勾边：NFS 的 LOGO 全靠这圈厚边撑住立体感
		draw_string_outline(f, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 14, Color("061020"))
		# 金属面
		draw_string(f, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color("e6edf4"))
		# 一点顶部高光，整块字就有反光的感觉了
		draw_string(f, base + Vector2(-2, -3), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(1, 1, 1, 0.2))


## LOGO 下面那条红色斜条（对应设计稿的 HOT PURSUIT 横幅）。
class Banner extends Control:
	var text := "HOT PURSUIT"

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var skew := h * 0.9
		draw_colored_polygon(PackedVector2Array([
			Vector2(skew, 0), Vector2(w, 0), Vector2(w - skew, h), Vector2(0, h),
		]), Color("e01b24"))
		draw_colored_polygon(PackedVector2Array([
			Vector2(skew, 0), Vector2(w, 0), Vector2(w, 3), Vector2(skew + 3, 3),
		]), Color(1, 0.45, 0.45, 0.55))
		var f := RenfsUI.display_font(800, -0.18)
		draw_string(f, Vector2(skew * 0.8, h * 0.74), text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(h * 0.5), Color("ffffff"))


## 屏幕边框：设计稿四周有一圈蓝线。
class Frame extends Control:
	func _draw() -> void:
		var s := size
		draw_rect(Rect2(7, 7, s.x - 14, s.y - 14), Color(0.24, 0.55, 1.0, 0.5), false, 2.0)
		draw_rect(Rect2(0, 0, s.x, 3), Color(0.55, 0.75, 1.0, 0.8), false, 3.0)


## 底部按键提示的小图标（手柄的 ✕ / △）。
class Glyph extends Control:
	enum Kind { X, TRIANGLE }

	var glyph: int = Kind.X

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5 - 1.5
		var col := Color(0.86, 0.92, 0.98, 0.85)
		draw_arc(c, r, 0, TAU, 28, col, 2.0, true)
		if glyph == Kind.X:
			var d := r * 0.45
			draw_line(c + Vector2(-d, -d), c + Vector2(d, d), col, 2.0, true)
			draw_line(c + Vector2(-d, d), c + Vector2(d, -d), col, 2.0, true)
		else:
			draw_colored_polygon(PackedVector2Array([
				c + Vector2(0, -r * 0.6), c + Vector2(r * 0.58, r * 0.45), c + Vector2(-r * 0.58, r * 0.45),
			]), col)
