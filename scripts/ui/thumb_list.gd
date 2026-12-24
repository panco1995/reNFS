class_name ThumbList
extends VBoxContainer
## 一列斜切缩略图 —— 设计稿里左边那列（车辆 / 地图都这么排）。
##
## 上下箭头只在放不下时出现：塞得下就不给没用的按钮。箭头按一格一格滚，
## 不是按页滚 —— 一格一格才跟「看第几辆 / 第几条赛道」对得上。
##
## 选中项的框会变成电光蓝并发光（SlantedThumb 负责画）。

signal item_selected(id: String)

const ARROW_SIZE := 26.0
const ITEM_GAP := 6.0

var _scroll: ScrollContainer
var _inner: VBoxContainer
var _up: Button
var _down: Button
var _thumbs: Dictionary = {}
var _order: Array[String] = []
var _selected := ""


func _init() -> void:
	add_theme_constant_override("separation", 2)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## items：[{ "id": String, "tex": Texture2D, "tooltip": String }]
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

	for item in items:
		var id := str(item.get("id", ""))
		var thumb := SlantedThumb.new()
		thumb.cover = bool(item.get("cover", false))
		thumb.setup(item.get("tex", null), float(item.get("w", 190.0)), float(item.get("h", 66.0)))
		thumb.tooltip_text = str(item.get("tooltip", ""))
		thumb.pressed.connect(func(): _select(id))
		# 键盘走到哪一项就选哪一项（上下键在竖列里天然能用）
		thumb.focus_entered.connect(func(): _select(id))
		_inner.add_child(thumb)
		_thumbs[id] = thumb
		_order.append(id)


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
	for key in _thumbs:
		(_thumbs[key] as SlantedThumb).set_selected(key == id)


func selected() -> String:
	return _selected


## 按 id 取缩略图控件（门禁脚本要按 id 点某一项）。
func thumb_of(id: String) -> SlantedThumb:
	return _thumbs.get(id, null) as SlantedThumb


## 把键盘焦点落在当前选中的那一项上（页面打开时用）。
func focus_selected() -> void:
	if _thumbs.has(_selected):
		(_thumbs[_selected] as SlantedThumb).grab_focus.call_deferred()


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
