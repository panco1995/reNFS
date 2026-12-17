extends Control
## 二级页面：选赛道 + 选车。从主菜单的 Quick Race / Car Select 进来。
##
## 文案全英文，跟主菜单同一口味道。赛道名 / 车名 / 标语来自 CarSpecs，
## 那些是内容不是菜单文案，保持原样（卡片上本来就是英文名 + 中文副标题）。
##
## 配色也跟着主菜单走：深蓝底 + 电光蓝结构色 + 黄色高亮（NFS 原版的味道）。

signal start_requested(map_id: String, car_id: String)
signal back_requested

const TEX_BG := "res://assets/image/main_bg.png"

const ACCENT := Color("3d8bff")
const HILITE := Color("ffd83d")
const PANEL_BG := Color("0a1322")
const PANEL_BG_HI := Color("101d33")
const LINE := Color("1d3358")
const LINE_HI := Color("2f6fd0")
const TEXT := Color("e8eef5")
const MUTED := Color("9fb0c4")
const DIM := Color("6b7c8f")
const ON_HILITE := Color("1a1200")

class Backdrop extends Control:
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var s := size
		draw_rect(Rect2(Vector2.ZERO, s), Color("050a12"))
		var step := 64.0
		var gx := 0.0
		while gx < s.x:
			draw_line(Vector2(gx, 0), Vector2(gx, s.y), Color(0.25, 0.5, 1.0, 0.03), 1.0)
			gx += step
		var gy := 0.0
		while gy < s.y:
			draw_line(Vector2(0, gy), Vector2(s.x, gy), Color(0.25, 0.5, 1.0, 0.03), 1.0)
			gy += step

class StatBar extends Control:
	var value := 0.5
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(132, 6)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
	func _draw() -> void:
		draw_rect(Rect2(0, 0, size.x, size.y), Color(0.09, 0.14, 0.22, 1.0))
		draw_rect(Rect2(0, 0, size.x * clampf(value, 0.0, 1.0), size.y), Color("3d8bff"))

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

	# 背景大图压在最底下，再盖一层重的暗 —— 卡片是实心的，压暗不够。
	var bg := TextureRect.new()
	bg.texture = load(TEX_BG)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	add_child(_scrim())

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 46)
	margin.add_theme_constant_override("margin_right", 46)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 16)
	add_child(margin)

	var col := RenfsUI.vbox(0)
	margin.add_child(col)

	# ----- header
	var header := RenfsUI.hbox(14)
	header.custom_minimum_size = Vector2(0, 54)
	col.add_child(header)
	var brand := Label.new()
	brand.text = "reNFS"
	brand.add_theme_font_override("font", RenfsUI.display_font(900, -0.22))
	brand.add_theme_font_size_override("font_size", 36)
	brand.add_theme_color_override("font_color", TEXT)
	brand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(brand)
	var brand_side := RenfsUI.vbox(0)
	brand_side.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(brand_side)
	brand_side.add_child(RenfsUI.make_label("TRACK & CAR SELECT", 15, ACCENT, 800))
	brand_side.add_child(RenfsUI.make_label("PICK YOUR LINE, THEN GET ON TRACK", 11, DIM, 500))
	header.add_child(RenfsUI.spacer(true, false))
	var head_right := RenfsUI.vbox(2)
	head_right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(head_right)
	var hr1 := RenfsUI.make_label("%d TRACKS · %d CARS" % [CarSpecs.TRACK_ORDER.size(), CarSpecs.CAR_ORDER.size()], 13, MUTED, 500)
	hr1.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	head_right.add_child(hr1)
	var hr2 := RenfsUI.make_label("PROTOTYPE v0.1", 12, DIM, 700)
	hr2.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	head_right.add_child(hr2)

	var back := MenuItem.new()
	back.setup("BACK", Vector2(190, 36), 16)
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(func(): back_requested.emit())
	header.add_child(back)

	col.add_child(RenfsUI.thick_line(Color(0.24, 0.55, 1.0, 0.35), 2))
	col.add_child(RenfsUI.spacer(false, false, Vector2(0, 10)))

	# ----- section 01 : track
	col.add_child(_section_header("01", "SELECT TRACK"))
	col.add_child(RenfsUI.spacer(false, false, Vector2(0, 6)))
	# 15 tracks do not fit on one screen, so the cards live in a scrollable grid.
	var track_scroll := ScrollContainer.new()
	track_scroll.name = "TrackScroll"
	track_scroll.custom_minimum_size = Vector2(0, 212)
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
	var track_hint := RenfsUI.make_label("SCROLL TO SEE ALL %d TRACKS" % CarSpecs.TRACK_ORDER.size(), 11, DIM, 500)
	col.add_child(RenfsUI.spacer(false, false, Vector2(0, 4)))
	col.add_child(track_hint)

	col.add_child(RenfsUI.spacer(false, false, Vector2(0, 10)))

	# ----- section 02 : car
	col.add_child(_section_header("02", "SELECT CAR"))
	col.add_child(RenfsUI.spacer(false, false, Vector2(0, 6)))
	var car_row := RenfsUI.hbox(12)
	col.add_child(car_row)
	for cid in CarSpecs.CAR_ORDER:
		car_row.add_child(_make_car_card(cid))

	# ----- 车身配色
	# 每辆车能选的方案不一样（NFS5 是白底染色，NFS6 是原生 skin 贴图），
	# 所以色板跟着当前选中的车走，换车就重建。
	col.add_child(RenfsUI.spacer(false, false, Vector2(0, 8)))
	_paint_row = RenfsUI.hbox(8)
	col.add_child(_paint_row)
	_rebuild_paint_row()

	col.add_child(RenfsUI.spacer(true, true))

	# ----- footer
	col.add_child(RenfsUI.thick_line(Color(0.24, 0.55, 1.0, 0.22), 1))
	col.add_child(RenfsUI.spacer(false, false, Vector2(0, 8)))
	var footer := RenfsUI.hbox(18)
	footer.custom_minimum_size = Vector2(0, 50)
	col.add_child(footer)
	var foot_text := RenfsUI.vbox(2)
	foot_text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	footer.add_child(foot_text)
	foot_text.add_child(RenfsUI.make_label("W / S  THROTTLE · BRAKE     A / D  STEER     SPACE  HANDBRAKE     R  RESET     ESC  PAUSE", 13, Color(0.8, 0.86, 0.88, 0.92), 500))
	foot_text.add_child(RenfsUI.make_label("Click a card to change track / car · Press ENTER or click START RACE to race · Mouse turns the camera while driving", 12, DIM, 500))
	footer.add_child(RenfsUI.spacer(true, false))

	_start_btn = MenuItem.new()
	_start_btn.setup("START RACE", Vector2(230, 48), 20)
	_start_btn.always_selected = true
	_start_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_start_btn.pressed.connect(_on_start_pressed)
	footer.add_child(_start_btn)


## 背景图上面盖的暗色渐变（左上深、右下浅，卡片区才看得清，右侧还能透出车）。
func _scrim() -> TextureRect:
	var g := Gradient.new()
	g.set_color(0, Color(0.02, 0.05, 0.11, 0.97))
	g.set_color(1, Color(0.02, 0.05, 0.11, 0.74))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 256
	gt.height = 256
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(1, 1)
	var tr := TextureRect.new()
	tr.texture = gt
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr

func _section_header(num: String, title: String) -> HBoxContainer:
	var row := RenfsUI.hbox(10)
	row.add_child(RenfsUI.make_label(num, 15, HILITE, 800))
	row.add_child(RenfsUI.make_label(title, 17, TEXT, 700))
	var line := RenfsUI.thick_line(Color(0.24, 0.55, 1.0, 0.22), 1)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.custom_minimum_size = Vector2(0, 1)
	row.add_child(line)
	return row

func _style_card(b: Button) -> void:
	RenfsUI.apply_button_style(
		b,
		RenfsUI.flat_box(PANEL_BG, LINE, 1, 8, Vector4.ZERO),
		RenfsUI.flat_box(PANEL_BG_HI, LINE_HI, 1, 8, Vector4.ZERO),
		RenfsUI.flat_box(Color("07101d"), HILITE, 2, 8, Vector4.ZERO),
		RenfsUI.flat_box(Color(0, 0, 0, 0), HILITE, 2, 8, Vector4.ZERO)
	)
	b.add_theme_stylebox_override("hover_pressed", RenfsUI.flat_box(Color("07101d"), HILITE, 2, 8, Vector4.ZERO))

func _make_thumb(res_path: String, min_size: Vector2, mode: int, fallback_text: String) -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", RenfsUI.flat_box(Color("060d18"), Color(0.25, 0.55, 1.0, 0.16), 1, 6, Vector4.ZERO))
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
		var l := RenfsUI.make_label(fallback_text, 20, DIM, 800, true)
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
	b.custom_minimum_size = Vector2(0, 100)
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
	content.offset_top = 9
	content.offset_right = -12
	content.offset_bottom = -9

	content.add_child(_make_thumb(str(t.thumb), Vector2(124, 64), TextureRect.STRETCH_KEEP_ASPECT_COVERED, str(t.display)))

	var text_col := RenfsUI.vbox(1)
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text_col.custom_minimum_size = Vector2(120, 0)
	content.add_child(text_col)

	var name_row := RenfsUI.hbox(6)
	text_col.add_child(name_row)
	# 选中态是标题变黄 + 卡片描黄边。以前这里还挂过一个 SELECTED 标签，
	# 但标题最长（AUTOBAHN）加上标签就挤不下了，标签被卡片裁掉半截。
	var name_label := RenfsUI.make_label(str(t.display), 20, TEXT, 900, true)
	name_row.add_child(name_label)
	name_row.add_child(RenfsUI.spacer(true, false))
	_track_chips[id] = name_label

	text_col.add_child(RenfsUI.make_label(str(t.cn), 13, TEXT, 700))
	var tag := RenfsUI.make_label(str(t.tagline), 11, MUTED, 500)
	tag.clip_text = true
	tag.custom_minimum_size = Vector2(118, 0)
	text_col.add_child(tag)
	var meta := RenfsUI.hbox(6)
	text_col.add_child(RenfsUI.spacer(false, false, Vector2(0, 2)))
	meta.add_child(RenfsUI.make_label("SURFACE", 11, DIM, 500))
	meta.add_child(RenfsUI.make_label(str(t.surface), 11, ACCENT, 700))
	text_col.add_child(meta)

	return b

func _make_car_card(id: String) -> Button:
	var c: Dictionary = CarSpecs.CARS[id]
	var b := Button.new()
	b.toggle_mode = true
	b.button_group = _car_group
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.custom_minimum_size = Vector2(CAR_CARD_W, 210)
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

	content.add_child(_make_thumb(str(c.thumb), Vector2(CAR_CARD_W - 20, 64), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, str(c.display)))

	var name_row := RenfsUI.hbox(6)
	content.add_child(name_row)
	var name_label := RenfsUI.make_label(str(c.display), 18, TEXT, 900, true)
	name_row.add_child(name_label)
	name_row.add_child(RenfsUI.spacer(true, false))
	_car_chips[id] = name_label

	content.add_child(RenfsUI.make_label(str(c.cn), 12, TEXT, 700))
	var tag := RenfsUI.make_label(str(c.tagline), 10, MUTED, 500)
	tag.clip_text = true
	content.add_child(tag)

	var stats: Array = c.stats
	for i in CarSpecs.STAT_NAMES.size():
		var row := RenfsUI.hbox(8)
		content.add_child(row)
		var stat_name := RenfsUI.make_label(str(CarSpecs.STAT_NAMES[i]), 10, DIM, 500)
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
	_paint_row.add_child(RenfsUI.make_label("BODY COLOR", 12, MUTED, 700))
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
	_paint_name = RenfsUI.make_label("", 12, TEXT, 700)
	_paint_row.add_child(_paint_name)
	_paint_row.add_child(RenfsUI.spacer(true, false))
	_refresh_paint_row()


## 选中态是黄色描边。
## 不用白色描边：白色方案本身就是白色块，白描边叠上去等于没画。
func _refresh_paint_row() -> void:
	var cur := PaintSettings.current(selected_car)
	for sid in _paint_swatch:
		var b: Button = _paint_swatch[sid]
		var s: Dictionary = CarSpecs.PAINT_SCHEMES.get(sid, {})
		var col: Color = s.get("color", Color.WHITE)
		var on: bool = sid == cur
		var border := HILITE if on else Color(1, 1, 1, 0.22)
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
	# 选中的卡片：标题变黄 + 卡片描黄边（描边在 _style_card 的 pressed/focus 上）。
	for tid in _track_chips:
		var tl: Label = _track_chips[tid]
		tl.add_theme_color_override("font_color", HILITE if tid == selected_track else TEXT)
	for cid in _car_chips:
		var cl: Label = _car_chips[cid]
		cl.add_theme_color_override("font_color", HILITE if cid == selected_car else TEXT)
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
