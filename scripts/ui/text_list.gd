class_name TextList
extends VBoxContainer
## 左侧那一列文字选项 —— 选地图 / 选车页共用（原来是一列图片缩略图，改成纯文字）。
##
## 每项是「主文案 + 可选副文案」：车名下面一行小字放品牌（PORSCHE / FERRARI…），
## 地图只放地图名。选中项深蓝底 + 电光蓝描边（跟菜单条同一套视觉），普通态是
## 暗底细银边。
##
## 上下箭头只在放不下时出现：塞得下就不给没用的按钮。箭头按一格一格滚，
## 不是按页滚 —— 一格一格才跟「看第几辆 / 第几条赛道」对得上。

signal item_selected(id: String)

const ARROW_SIZE := 26.0
const ITEM_GAP := 6.0
const ITEM_H := 54.0
const ITEM_W := 190.0

var _scroll: ScrollContainer
var _inner: VBoxContainer
var _up: Button
var _down: Button
var _items: Dictionary = {}
var _order: Array[String] = []
var _selected := ""


func _init() -> void:
	add_theme_constant_override("separation", 2)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## items：[{ "id": String, "text": String, "sub": String, "tooltip": String }]
func setup(items: Array) -> void:
	_up = _make_arrow(true)
	_up.pressed.connect(func(): _scroll_by(-1))
	add_child(_up)

	_scroll = ScrollContainer.new()
	_scroll.name = "Scroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_scroll)

	_inner = VBoxContainer.new()
	_inner.add_theme_constant_override("separation", int(ITEM_GAP))
	_inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scroll.add_child(_inner)

	_down = _make_arrow(false)
	_down.pressed.connect(func(): _scroll_by(1))
	add_child(_down)

	# 放得下就把箭头藏掉（容器重排后才知道真实高度）
	_scroll.resized.connect(_update_arrows)
	_inner.minimum_size_changed.connect(_update_arrows)
	_update_arrows.call_deferred()

	for item in items:
		var id := str(item.get("id", ""))
		var row := TextItem.new()
		row.setup(str(item.get("text", id)), str(item.get("sub", "")),
			float(item.get("w", ITEM_W)), float(item.get("h", ITEM_H)))
		row.tooltip_text = str(item.get("tooltip", ""))
		row.pressed.connect(func(): _select(id))
		# 键盘走到哪一项就选哪一项（上下键在竖列里天然能用）
		row.focus_entered.connect(func(): _select(id))
		_inner.add_child(row)
		_items[id] = row
		_order.append(id)


## 内容放得下就隐藏上下箭头（箭头只在真的溢出时才出现，不占版面）。
## 判定用整个控件的 size.y：箭头显示中但内容其实 <= size.y 时也收回，
## 这样不会出现「藏了才放得下、放了又放不下」的抖动。
func _update_arrows() -> void:
	if _up == null or _down == null or _inner == null:
		return
	var content_h := _inner.get_combined_minimum_size().y
	var overflow := content_h > size.y + 0.5
	_up.visible = overflow
	_down.visible = overflow


func _make_arrow(up: bool) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(ARROW_SIZE, ARROW_SIZE)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.text = "▲" if up else "▼"
	b.add_theme_font_override("font", RenfsUI.display_font(700, false))
	b.add_theme_font_size_override("font_size", 15)
	b.add_theme_color_override("font_color", Color(0.78, 0.85, 0.95, 0.85))
	b.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	for sb in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(sb, StyleBoxEmpty.new())
	return b


## 选中一项（不触发信号 —— 外部同步状态时用）。
func select(id: String) -> void:
	if _selected == id:
		return
	_selected = id
	for key in _items:
		(_items[key] as TextItem).set_selected(key == id)


func selected() -> String:
	return _selected


## 按 id 取条目控件（门禁脚本要按 id 点某一项）。
func item_of(id: String) -> Control:
	return _items.get(id, null) as Control


## 把键盘焦点落在当前选中的那一项上（页面打开时用）。
func focus_selected() -> void:
	if _items.has(_selected):
		(_items[_selected] as TextItem).grab_focus.call_deferred()


func _select(id: String) -> void:
	select(id)
	item_selected.emit(id)


## 箭头滚一格。
func _scroll_by(dir: int) -> void:
	if _scroll == null:
		return
	var bar := _scroll.get_v_scroll_bar()
	if bar == null:
		return
	var step := 0.0
	if _inner != null and _inner.get_child_count() > 0:
		var c := _inner.get_child(0) as Control
		step = c.size.y + ITEM_GAP
	if step <= 0.0:
		step = 40.0
	bar.value = clampf(bar.value + float(dir) * step, bar.min_value, bar.max_value)
	# 滚到头就自动选中最上面那项？不用 —— 选择和滚动是两件事，滚动只是挪视野。


## 一项文字：选中态蓝框发光，普通态暗底细边。
class TextItem extends Button:
	const BG_IDLE := Color(0.03, 0.055, 0.095, 0.66)
	const BG_SELECTED := Color(0.055, 0.12, 0.235, 0.94)
	const BORDER_IDLE := Color(0.42, 0.52, 0.64, 0.5)
	const BORDER_HOVER := Color(0.6, 0.72, 0.86, 0.85)
	const BORDER_SELECTED := Color("63a8ff")
	const GLOW := Color("2f7dff")
	const TEXT_IDLE := Color("c6d2de")
	const TEXT_SELECTED := Color("ffffff")
	const SUB_IDLE := Color("8497aa")
	const SUB_SELECTED := Color("a4c6f2")
	const PAD_X := 14.0
	const MAIN_SIZE := 20
	const SUB_SIZE := 11

	var _text := ""
	var _sub := ""
	var _selected := false
	var _hovered := false
	var _font: Font
	var _sub_font: Font

	func setup(text: String, sub: String, w: float, h: float) -> void:
		_text = text
		_sub = sub
		custom_minimum_size = Vector2(w, h)
		size = custom_minimum_size
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		for sb in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(sb, StyleBoxEmpty.new())
		_font = RenfsUI.display_font(800, -0.1, 0.0, true)
		_sub_font = RenfsUI.font(600)
		mouse_entered.connect(func(): _hovered = true; queue_redraw())
		mouse_exited.connect(func(): _hovered = false; queue_redraw())

	func set_selected(on: bool) -> void:
		if _selected == on:
			return
		_selected = on
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, BG_SELECTED if _selected else BG_IDLE)
		if _selected:
			for i in 3:
				var g := GLOW
				g.a = 0.10 + 0.04 * float(i)
				draw_polyline(_frame(r.grow(2.0 + 2.0 * float(i))), g, 4.0 + 2.0 * float(i), true)
			draw_polyline(_frame(r), BORDER_SELECTED, 2.0, true)
			draw_rect(Rect2(0.0, 0.0, 3.0, size.y), BORDER_SELECTED)
		else:
			draw_polyline(_frame(r), BORDER_HOVER if _hovered else BORDER_IDLE, 1.5, true)

		var w := size.x - PAD_X * 2.0
		var main_col := TEXT_SELECTED if _selected else TEXT_IDLE
		var asc := _font.get_ascent(MAIN_SIZE)
		var main_h := asc + _font.get_descent(MAIN_SIZE)
		if _sub == "":
			var top := (size.y - main_h) * 0.5
			draw_string(_font, Vector2(PAD_X, top + asc), _text,
				HORIZONTAL_ALIGNMENT_LEFT, w, MAIN_SIZE, main_col)
			return
		var s_asc := _sub_font.get_ascent(SUB_SIZE)
		var sub_h := s_asc + _sub_font.get_descent(SUB_SIZE)
		var gap := 2.0
		var total := main_h + gap + sub_h
		var top2 := (size.y - total) * 0.5
		draw_string(_font, Vector2(PAD_X, top2 + asc), _text,
			HORIZONTAL_ALIGNMENT_LEFT, w, MAIN_SIZE, main_col)
		draw_string(_sub_font, Vector2(PAD_X, top2 + main_h + gap + s_asc), _sub,
			HORIZONTAL_ALIGNMENT_LEFT, w, SUB_SIZE, SUB_SELECTED if _selected else SUB_IDLE)

	func _frame(r: Rect2) -> PackedVector2Array:
		return PackedVector2Array([
			r.position,
			Vector2(r.end.x, r.position.y),
			r.end,
			Vector2(r.position.x, r.end.y),
			r.position,
		])
