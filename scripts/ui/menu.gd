extends Control
## Title screen: pick a track and a car, then start driving.

signal start_requested(map_id: String, car_id: String)

class Backdrop extends Control:
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var s := size
		draw_rect(Rect2(Vector2.ZERO, s), RenfsUI.C_BG)
		# subtle technical grid
		var step := 64.0
		var gx := 0.0
		while gx < s.x:
			draw_line(Vector2(gx, 0), Vector2(gx, s.y), Color(1, 1, 1, 0.018), 1.0)
			gx += step
		var gy := 0.0
		while gy < s.y:
			draw_line(Vector2(0, gy), Vector2(s.x, gy), Color(1, 1, 1, 0.018), 1.0)
			gy += step
		# diagonal speed bands on the right
		var a := Color(RenfsUI.C_ACCENT.r, RenfsUI.C_ACCENT.g, RenfsUI.C_ACCENT.b, 0.05)
		draw_colored_polygon(PackedVector2Array([
			Vector2(s.x - 470, 0), Vector2(s.x - 380, 0), Vector2(s.x - 610, s.y), Vector2(s.x - 700, s.y),
		]), a)
		draw_colored_polygon(PackedVector2Array([
			Vector2(s.x - 330, 0), Vector2(s.x - 310, 0), Vector2(s.x - 540, s.y), Vector2(s.x - 560, s.y),
		]), Color(1, 1, 1, 0.035))
		draw_colored_polygon(PackedVector2Array([
			Vector2(s.x - 250, 0), Vector2(s.x - 230, 0), Vector2(s.x - 460, s.y), Vector2(s.x - 480, s.y),
		]), Color(1, 1, 1, 0.025))
		# oversized watermark
		var f := RenfsUI.font(900, true)
		draw_string(f, Vector2(s.x - 640, s.y - 34), "OPEN ROAD", HORIZONTAL_ALIGNMENT_LEFT, -1, 128, Color(1, 1, 1, 0.03))
		# top accent line
		draw_rect(Rect2(0, 0, s.x, 4), RenfsUI.C_ACCENT)

class StatBar extends Control:
	var value := 0.5
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(132, 6)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
	func _draw() -> void:
		draw_rect(Rect2(0, 0, size.x, size.y), Color(0.15, 0.19, 0.23, 1.0))
		draw_rect(Rect2(0, 0, size.x * clampf(value, 0.0, 1.0), size.y), RenfsUI.C_ACCENT)

## 车辆卡片的固定宽度：5 张并排刚好占满 1280 宽的菜单内容区。
const CAR_CARD_W := 224

var selected_track := "autobahn"
var selected_car := "gt1"

var _track_group := ButtonGroup.new()
var _car_group := ButtonGroup.new()
var _track_chips: Dictionary = {}
var _car_chips: Dictionary = {}
var _start_btn: Button
## 车身配色色板（每辆车能选的方案不一样，所以换车要重建）
var _paint_row: HBoxContainer
var _paint_swatch: Dictionary = {}
var _paint_name: Label

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	_refresh_cards()

# ---------------------------------------------------------------- build

func _build() -> void:
	var backdrop := Backdrop.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 54)
	margin.add_theme_constant_override("margin_right", 54)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 20)
	add_child(margin)

	var col := RenfsUI.vbox(0)
	margin.add_child(col)

	# ----- header
	var header := RenfsUI.hbox(16)
	header.custom_minimum_size = Vector2(0, 64)
	col.add_child(header)
	var brand := RenfsUI.make_label("reNFS", 48, RenfsUI.C_TEXT, 900, true)
	header.add_child(brand)
	var brand_side := RenfsUI.vbox(0)
	brand_side.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(brand_side)
	brand_side.add_child(RenfsUI.make_label("OPEN ROAD", 20, RenfsUI.C_ACCENT, 800))
	brand_side.add_child(RenfsUI.make_label("经典极速重制 · 首版驾驶 Demo", 12, RenfsUI.C_MUTED, 500))
	header.add_child(RenfsUI.spacer(true, false))
	var head_right := RenfsUI.vbox(2)
	head_right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(head_right)
	var hr1 := RenfsUI.make_label("%d 张地图 · %d 辆车 · 真实车辆物理" % [CarSpecs.TRACK_ORDER.size(), CarSpecs.CAR_ORDER.size()], 13, RenfsUI.C_MUTED, 500)
	hr1.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	head_right.add_child(hr1)
	var hr2 := RenfsUI.make_label("PROTOTYPE v0.1", 12, RenfsUI.C_DIM, 700)
	hr2.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	head_right.add_child(hr2)

	col.add_child(RenfsUI.spacer(false, false, Vector2(0, 14)))

	# ----- section 01 : track
	col.add_child(_section_header("01", "选择赛道"))
	col.add_child(RenfsUI.spacer(false, false, Vector2(0, 8)))
	# 15 tracks do not fit on one screen, so the cards live in a scrollable grid.
	var track_scroll := ScrollContainer.new()
	track_scroll.name = "TrackScroll"
	track_scroll.custom_minimum_size = Vector2(0, 218)
	track_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	track_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	track_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(track_scroll)
	var track_grid := GridContainer.new()
	track_grid.columns = 4
	track_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	track_grid.add_theme_constant_override("h_separation", 12)
	track_grid.add_theme_constant_override("v_separation", 10)
	track_scroll.add_child(track_grid)
	for tid in CarSpecs.TRACK_ORDER:
		track_grid.add_child(_make_track_card(tid))
	var track_hint := RenfsUI.make_label("滚轮上下滚动查看全部 %d 条赛道" % CarSpecs.TRACK_ORDER.size(), 11, RenfsUI.C_DIM, 500)
	col.add_child(RenfsUI.spacer(false, false, Vector2(0, 4)))
	col.add_child(track_hint)

	col.add_child(RenfsUI.spacer(false, false, Vector2(0, 14)))

	# ----- section 02 : car
	col.add_child(_section_header("02", "选择车辆"))
	col.add_child(RenfsUI.spacer(false, false, Vector2(0, 8)))
	var car_row := RenfsUI.hbox(12)
	col.add_child(car_row)
	for cid in CarSpecs.CAR_ORDER:
		car_row.add_child(_make_car_card(cid))

	# ----- 车身配色
	# 每辆车能选的方案不一样（NFS5 是白底染色，NFS6 是原生 skin 贴图），
	# 所以色板跟着当前选中的车走，换车就重建。
	col.add_child(RenfsUI.spacer(false, false, Vector2(0, 10)))
	_paint_row = RenfsUI.hbox(8)
	col.add_child(_paint_row)
	_rebuild_paint_row()

	col.add_child(RenfsUI.spacer(true, true))

	# ----- footer
	col.add_child(RenfsUI.thick_line(Color(1, 1, 1, 0.06), 1))
	col.add_child(RenfsUI.spacer(false, false, Vector2(0, 12)))
	var footer := RenfsUI.hbox(18)
	footer.custom_minimum_size = Vector2(0, 58)
	col.add_child(footer)
	var foot_text := RenfsUI.vbox(2)
	foot_text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	footer.add_child(foot_text)
	foot_text.add_child(RenfsUI.make_label("W / S  油门 · 刹车/倒车     A / D  转向     空格  手刹     R  重置     Esc  暂停", 13, Color(0.8, 0.86, 0.88, 0.92), 500))
	foot_text.add_child(RenfsUI.make_label("点击卡片切换赛道与车辆 · 按 Enter 或点击右侧按钮开始 · 驾驶中鼠标左右可转动镜头", 12, RenfsUI.C_DIM, 500))
	footer.add_child(RenfsUI.spacer(true, false))

	_start_btn = Button.new()
	_start_btn.text = "开始驾驶   →"
	_start_btn.custom_minimum_size = Vector2(280, 58)
	_start_btn.focus_mode = Control.FOCUS_ALL
	_start_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_start_btn.add_theme_font_override("font", RenfsUI.font(900, true))
	_start_btn.add_theme_font_size_override("font_size", 24)
	var accent := RenfsUI.C_ACCENT
	RenfsUI.apply_button_style(
		_start_btn,
		RenfsUI.flat_box(accent, accent, 0, 8, Vector4(18, 8, 18, 8)),
		RenfsUI.flat_box(Color("e3ff72"), Color("ffffff"), 0, 8, Vector4(18, 8, 18, 8)),
		RenfsUI.flat_box(Color("b3dd2c"), Color("b3dd2c"), 0, 8, Vector4(18, 8, 18, 8)),
		RenfsUI.flat_box(Color(0, 0, 0, 0), Color("ffffff"), 2, 8, Vector4(18, 8, 18, 8))
	)
	for cname in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		_start_btn.add_theme_color_override(cname, RenfsUI.C_ON_ACCENT)
	_start_btn.pressed.connect(_on_start_pressed)
	footer.add_child(_start_btn)

func _section_header(num: String, title: String) -> HBoxContainer:
	var row := RenfsUI.hbox(10)
	row.add_child(RenfsUI.make_label(num, 15, RenfsUI.C_ACCENT, 800))
	row.add_child(RenfsUI.make_label(title, 17, RenfsUI.C_TEXT, 700))
	var line := RenfsUI.thick_line(Color(1, 1, 1, 0.08), 1)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.custom_minimum_size = Vector2(0, 1)
	row.add_child(line)
	return row

func _style_card(b: Button) -> void:
	RenfsUI.apply_button_style(
		b,
		RenfsUI.flat_box(RenfsUI.C_PANEL, RenfsUI.C_LINE, 1, 12, Vector4.ZERO),
		RenfsUI.flat_box(RenfsUI.C_PANEL_HI, RenfsUI.C_LINE_HI, 1, 12, Vector4.ZERO),
		RenfsUI.flat_box(Color("121a13"), RenfsUI.C_ACCENT, 2, 12, Vector4.ZERO),
		RenfsUI.flat_box(Color(0, 0, 0, 0), Color(1, 1, 1, 0.35), 1, 12, Vector4.ZERO)
	)
	b.add_theme_stylebox_override("hover_pressed", RenfsUI.flat_box(Color("121a13"), RenfsUI.C_ACCENT, 2, 12, Vector4.ZERO))

func _selection_chip() -> PanelContainer:
	var chip := PanelContainer.new()
	chip.add_theme_stylebox_override("panel", RenfsUI.flat_box(RenfsUI.C_ACCENT, RenfsUI.C_ACCENT, 0, 10, Vector4(9, 2, 9, 3)))
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var l := RenfsUI.make_label("已选", 11, RenfsUI.C_ON_ACCENT, 800)
	chip.add_child(l)
	return chip

func _make_thumb(res_path: String, min_size: Vector2, mode: int, fallback_text: String) -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", RenfsUI.flat_box(RenfsUI.C_BG2, Color(1, 1, 1, 0.06), 1, 8, Vector4.ZERO))
	panel.custom_minimum_size = min_size
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.clip_contents = true
	if ResourceLoader.exists(res_path):
		var tr := TextureRect.new()
		tr.texture = load(res_path)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = mode
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(tr)
	else:
		var l := RenfsUI.make_label(fallback_text, 20, RenfsUI.C_DIM, 800, true)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		panel.add_child(l)
	return panel

func _make_track_card(id: String) -> Button:
	var t: Dictionary = CarSpecs.TRACKS[id]
	var b := Button.new()
	b.toggle_mode = true
	b.button_group = _track_group
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.custom_minimum_size = Vector2(0, 104)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_contents = true
	b.tooltip_text = "%s · %s\n%s" % [t.display, t.cn, t.tagline]
	_style_card(b)
	b.toggled.connect(func(on: bool):
		if on:
			_select_track(id)
	)

	var content := RenfsUI.hbox(12)
	b.add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 10
	content.offset_top = 11
	content.offset_right = -12
	content.offset_bottom = -11

	content.add_child(_make_thumb(str(t.thumb), Vector2(124, 78), TextureRect.STRETCH_KEEP_ASPECT_COVERED, str(t.display)))

	var text_col := RenfsUI.vbox(1)
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text_col.custom_minimum_size = Vector2(120, 0)
	content.add_child(text_col)

	var name_row := RenfsUI.hbox(6)
	text_col.add_child(name_row)
	name_row.add_child(RenfsUI.make_label(str(t.display), 21, RenfsUI.C_TEXT, 900, true))
	name_row.add_child(RenfsUI.spacer(true, false))
	var chip := _selection_chip()
	name_row.add_child(chip)
	_track_chips[id] = chip

	text_col.add_child(RenfsUI.make_label(str(t.cn), 13, RenfsUI.C_TEXT, 700))
	var tag := RenfsUI.make_label(str(t.tagline), 11, RenfsUI.C_MUTED, 500)
	tag.clip_text = true
	tag.custom_minimum_size = Vector2(118, 0)
	text_col.add_child(tag)
	var meta := RenfsUI.hbox(6)
	text_col.add_child(RenfsUI.spacer(false, false, Vector2(0, 2)))
	meta.add_child(RenfsUI.make_label("路面", 11, RenfsUI.C_DIM, 500))
	meta.add_child(RenfsUI.make_label(str(t.surface), 11, RenfsUI.C_ACCENT, 700))
	text_col.add_child(meta)

	return b

func _make_car_card(id: String) -> Button:
	var c: Dictionary = CarSpecs.CARS[id]
	var b := Button.new()
	b.toggle_mode = true
	b.button_group = _car_group
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.custom_minimum_size = Vector2(CAR_CARD_W, 206)
	b.size_flags_horizontal = Control.SIZE_FILL
	b.clip_contents = true
	b.tooltip_text = "%s · %s\n%s" % [c.display, c.cn, c.tagline]
	_style_card(b)
	b.toggled.connect(func(on: bool):
		if on:
			_select_car(id)
	)

	# 竖版卡片：缩略图在上、文字在下，五辆车一屏放得下。
	var content := RenfsUI.vbox(2)
	b.add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 9
	content.offset_top = 6
	content.offset_right = -9
	content.offset_bottom = -6

	content.add_child(_make_thumb(str(c.thumb), Vector2(CAR_CARD_W - 20, 78), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, str(c.display)))

	var name_row := RenfsUI.hbox(6)
	content.add_child(name_row)
	name_row.add_child(RenfsUI.make_label(str(c.display), 18, RenfsUI.C_TEXT, 900, true))
	name_row.add_child(RenfsUI.spacer(true, false))
	var chip := _selection_chip()
	name_row.add_child(chip)
	_car_chips[id] = chip

	content.add_child(RenfsUI.make_label(str(c.cn), 12, RenfsUI.C_TEXT, 700))
	var tag := RenfsUI.make_label(str(c.tagline), 10, RenfsUI.C_MUTED, 500)
	tag.clip_text = true
	content.add_child(tag)

	var stats: Array = c.stats
	for i in CarSpecs.STAT_NAMES.size():
		var row := RenfsUI.hbox(8)
		content.add_child(row)
		var stat_name := RenfsUI.make_label(str(CarSpecs.STAT_NAMES[i]), 10, RenfsUI.C_DIM, 500)
		stat_name.custom_minimum_size = Vector2(28, 0)
		row.add_child(stat_name)
		var bar := StatBar.new()
		bar.value = float(stats[i])
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(bar)

	return b

# ---------------------------------------------------------------- selection

func _select_track(id: String) -> void:
	if selected_track == id:
		return
	selected_track = id
	_refresh_cards()

func _select_car(id: String) -> void:
	if selected_car == id:
		return
	selected_car = id
	_refresh_cards()
	_rebuild_paint_row()

# ---------------------------------------------------------------- 车身配色

## 按当前选中的车重建配色色板。
##
## 每辆车能选的方案不一样：NFS5 的车只能从统一色板里染色，NFS6 的 m5 除了
## 色板还有原生的「警车涂装」（skincop）。所以色板跟着车走，换车就重建。
func _rebuild_paint_row() -> void:
	if _paint_row == null:
		return
	for c in _paint_row.get_children():
		_paint_row.remove_child(c)
		c.queue_free()
	_paint_swatch.clear()
	_paint_row.add_child(RenfsUI.make_label("车身配色", 12, RenfsUI.C_MUTED, 700))
	var cid := selected_car
	var car_def: Dictionary = CarSpecs.CARS.get(cid, {})
	var car_label := str(car_def.get("display", cid))
	for sid in PaintSettings.schemes_for(cid):
		var s: Dictionary = CarSpecs.PAINT_SCHEMES.get(sid, {})
		var b := Button.new()
		b.custom_minimum_size = Vector2(24, 24)
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.tooltip_text = "%s · %s" % [str(s.get("label", sid)), car_label]
		b.pressed.connect(func(): _select_paint(sid))
		_paint_row.add_child(b)
		_paint_swatch[sid] = b
	_paint_name = RenfsUI.make_label("", 12, RenfsUI.C_TEXT, 700)
	_paint_row.add_child(_paint_name)
	_paint_row.add_child(RenfsUI.spacer(true, false))
	_refresh_paint_row()


## 选中态是 accent 色描边。
## 不用白色描边：白色方案本身就是白色块，白描边叠上去等于没画。
func _refresh_paint_row() -> void:
	var cur := PaintSettings.current(selected_car)
	for sid in _paint_swatch:
		var b: Button = _paint_swatch[sid]
		var s: Dictionary = CarSpecs.PAINT_SCHEMES.get(sid, {})
		var col: Color = s.get("color", Color.WHITE)
		var on: bool = sid == cur
		var border := RenfsUI.C_ACCENT if on else Color(1, 1, 1, 0.22)
		RenfsUI.apply_button_style(b,
			RenfsUI.flat_box(col, border, 2 if on else 1, 12, Vector4(0, 0, 0, 0)),
			RenfsUI.flat_box(col.lightened(0.14), border, 2 if on else 1, 12, Vector4(0, 0, 0, 0)),
			RenfsUI.flat_box(col.darkened(0.14), border, 2 if on else 1, 12, Vector4(0, 0, 0, 0)),
			RenfsUI.flat_box(col, border, 2 if on else 1, 12, Vector4(0, 0, 0, 0)))
	if _paint_name != null:
		_paint_name.text = "· %s" % PaintSettings.label_for(selected_car)


## 选配色：每辆车各存一份到设置文件，然后刷新高亮。
func _select_paint(scheme_id: String) -> void:
	PaintSettings.set_current(selected_car, scheme_id)
	_refresh_paint_row()

func _refresh_cards() -> void:
	for tid in _track_chips:
		(_track_chips[tid] as Control).visible = tid == selected_track
	for cid in _car_chips:
		(_car_chips[cid] as Control).visible = cid == selected_car
	# Keep toggle state in sync with the logical selection.
	for child in get_children():
		_sync_toggles(child)

func _sync_toggles(node: Node) -> void:
	if node is Button:
		var b := node as Button
		if b.toggle_mode:
			if b.button_group == _track_group:
				var found := _which_card(b, _track_chips)
				if found != "":
					b.set_pressed_no_signal(found == selected_track)
			elif b.button_group == _car_group:
				var found2 := _which_card(b, _car_chips)
				if found2 != "":
					b.set_pressed_no_signal(found2 == selected_car)
	for c in node.get_children():
		_sync_toggles(c)

func _which_card(b: Button, chips: Dictionary) -> String:
	for key in chips:
		var chip: Control = chips[key]
		# card button is ancestor of the chip's row -> climb until a Button
		var p: Node = chip
		while p != null and not (p is Button):
			p = p.get_parent()
		if p == b:
			return str(key)
	return ""

func _on_start_pressed() -> void:
	start_requested.emit(selected_track, selected_car)

func focus_start() -> void:
	if _start_btn != null:
		_start_btn.grab_focus()
