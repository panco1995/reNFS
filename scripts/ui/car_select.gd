extends SelectPage
## CAR SELECT 页 —— 按 design/car_select.png 重做。
##
## 版面：左边一列车辆缩略图（选中的框发蓝光），中间大预览 + 品牌/车型名，
## 右上角四条属性条（Top Speed / Acceleration / Handling / Braking），
## 底部一行配色色板。页面只留设计稿上有的文字，不加解释性文案。

signal back_requested
signal car_changed(car_id: String)
## 车选好了，点开始游戏就开赛
signal race_requested(car_id: String)

const LIST_X := 36.0
const LIST_TOP := 152.0
const LIST_W := 212.0
## 3D 预览（展台）的位置和大小。
##
## 右缘到 1060 是有讲究的：背景图 main_bg.png 里那辆静态红车正好在
## 990~1060，展台右缘压到 1060 才盖得住它，窄一点它就会从展台边上露出
## 一截被切掉的车头。
const PREVIEW_RECT := Rect2(268, 236, 792, 380)
## 属性条：贴着屏幕右上角（design/car_select.png 里就是这位置）。
const STAT_POS := Vector2(1010, 28)
const STAT_SIZE := Vector2(258, 130)
const COLOR_Y := 632.0

var selected_car := "gt1"

var _list: ThumbList
var _preview: Car3DPreview
var _brand: Label
var _model: Label
var _stat_bars: Array[Control] = []
var _chips: Dictionary = {}
var _chip_row: HBoxContainer
var _back_btn: Button
var _start_btn: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	# 背景只取 main_bg.png 左侧「隧道口 + 崖壁」那一块（宽高比 16:9，铺满
	# 不变形）。整张图右侧那辆静态红车正好压在展台后面 —— 展台是半透明的，
	# 它会透出来跟 3D 车叠在一起，看着像两辆车重叠。
	# region 右缘 1100 要留在红车车头起点（约 1188）之前，不然还是切到半个车头。
	_build_chrome(I18n.t("car.title"), "", Rect2(0, 430, 1100, 619))
	_build()


## 语言切换：整页重建（标题牌 / 属性条名字 / 按钮 / 色板提示都跟着换）。
func retranslate() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_stat_bars.clear()
	_chips.clear()
	_build_chrome(I18n.t("car.title"), "", Rect2(0, 430, 1100, 619))
	_build()


# ---------------------------------------------------------------- build

func _build() -> void:
	_build_list()
	_build_preview()
	_build_stats()
	_build_colors()
	_build_buttons()
	refresh()


func _build_list() -> void:
	var items: Array = []
	for cid in CarSpecs.CAR_ORDER:
		var c: Dictionary = CarSpecs.CARS[cid]
		items.append({
			"id": cid,
			"tex": _load_tex(str(c.get("thumb", ""))),
			"tooltip": str(c.get("display", cid)),
			"w": 190.0,
			"h": 64.0,
		})
	_list = ThumbList.new()
	_list.setup(items)
	_list.position = Vector2(LIST_X, LIST_TOP)
	_list.size = Vector2(LIST_W, 470)
	_list.item_selected.connect(func(id): _pick_car(id))
	add_child(_list)


func _build_preview() -> void:
	# 展台底板：3D 车模是透明背景浮上来的，后面还压着页面背景图里那辆静态
	# 红车 —— 垫一层半透明深色板把背景车压住，车才像是单独摆在展台上。
	# 不画边框：边框把展台框成一个「窗口」，反而像贴图接缝。
	var stage := Panel.new()
	stage.add_theme_stylebox_override("panel", RenfsUI.flat_box(
		Color(0.035, 0.055, 0.095, 0.5), Color(0, 0, 0, 0), 0, 0,
		Vector4(12, 10, 12, 10)))
	stage.position = PREVIEW_RECT.position
	stage.size = PREVIEW_RECT.size
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stage)

	# 右边是活的 3D 车模：车模在页面里慢慢自转，点色板当场换漆。
	# （原来是一张静态渲染图 generated/ui/car_*.png，换色得等下一张图。）
	_preview = Car3DPreview.new()
	_preview.position = PREVIEW_RECT.position
	_preview.size = PREVIEW_RECT.size
	add_child(_preview)

	_brand = Label.new()
	# 品牌 / 车型名是拉丁专名（PORSCHE / 911 GT1），不翻译 → 固定拉丁展示字
	_brand.add_theme_font_override("font", RenfsUI.display_font(800, -0.16, 0.0, true))
	_brand.add_theme_font_size_override("font_size", 22)
	_brand.add_theme_color_override("font_color", Color("3d8bff"))
	_brand.add_theme_color_override("font_outline_color", Color("0a1424"))
	_brand.add_theme_constant_override("outline_size", 6)
	_brand.position = Vector2(320, 150)
	_brand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_brand)

	_model = Label.new()
	_model.add_theme_font_override("font", RenfsUI.display_font(900, -0.2, 0.0, true))
	_model.add_theme_font_size_override("font_size", 46)
	_model.add_theme_color_override("font_color", Color("dfe7f0"))
	_model.add_theme_color_override("font_outline_color", Color("0a1424"))
	_model.add_theme_constant_override("outline_size", 10)
	_model.position = Vector2(318, 172)
	_model.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_model)


func _build_stats() -> void:
	# 配色走中性银灰：页面主色是电光蓝，BACK / START 又占了红绿，属性条
	# 再用蓝就全糊成一片。中性银白不抢戏，但比深蓝底清楚。
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", RenfsUI.flat_box(
		Color(0.04, 0.05, 0.07, 0.88), Color(0.42, 0.48, 0.56, 0.5), 1, 6, Vector4(14, 10, 14, 10)))
	panel.position = STAT_POS
	panel.size = STAT_SIZE
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)

	var col := RenfsUI.vbox(6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(col)
	for key in ["car.speed", "car.accel", "car.handling", "car.braking"]:
		var row := RenfsUI.hbox(10)
		col.add_child(row)
		var l := RenfsUI.make_label(I18n.t(key), 14, Color("dfe7f0"), 700)
		l.custom_minimum_size = Vector2(96, 0)
		row.add_child(l)
		var bar := StatBar.new()
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(bar)
		_stat_bars.append(bar)


func _build_colors() -> void:
	# 色板底条：色块本身是深色车漆（黑车、银车），直接摆在页面背景上分不清
	# 边界 —— 垫一条深色条，色块和页面背景就分开了。
	var bar := Panel.new()
	bar.add_theme_stylebox_override("panel", RenfsUI.flat_box(
		Color(0.02, 0.035, 0.065, 0.78), Color(0.30, 0.44, 0.62, 0.35), 1, 4,
		Vector4(12, 6, 12, 6)))
	# 色块变多（原厂配色 + 12 个可换方案 = 13 块）后底条加宽、色块收窄，
	# 仍然一行摆满在 BACK / START 两个按钮之间。
	bar.position = Vector2(244, COLOR_Y - 15)
	bar.size = Vector2(800, 60)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)

	_chip_row = RenfsUI.hbox(6)
	_chip_row.position = Vector2(256, COLOR_Y)
	_chip_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_chip_row)


## 底部两个按钮：位置跟选地图页对齐 —— BACK 在整屏左下角，主操作键在右下。
## （BACK 固定在 (36, 634)，主操作键右边缘对齐到 1228，两页底部基线都是 680。）
func _build_buttons() -> void:
	_back_btn = MenuItem.new()
	_back_btn.setup(I18n.t("common.back"), Vector2(180, 46), 19)
	_back_btn.set_variant(MenuItem.Variant.CANCEL)
	_back_btn.position = Vector2(36, 634)
	_back_btn.pressed.connect(func(): back_requested.emit())
	add_child(_back_btn)

	# 开始游戏：车和地图都定下来了，这才开赛。
	_start_btn = MenuItem.new()
	_start_btn.setup(I18n.t("common.start"), Vector2(150, 50), 20)
	_start_btn.set_variant(MenuItem.Variant.CONFIRM)
	_start_btn.always_selected = true
	_start_btn.position = Vector2(1078, 630)
	_start_btn.pressed.connect(func(): race_requested.emit(selected_car))
	add_child(_start_btn)


# ---------------------------------------------------------------- 选中

func _pick_car(id: String) -> void:
	if selected_car == id:
		return
	selected_car = id
	refresh()
	car_changed.emit(id)


## 把车色重置回默认（色板第一个，原厂配色）。
##
## 车色不落盘 —— 每次进选车页都从原厂配色开始，不接着上次选的来。
func reset_paint() -> void:
	PaintSettings.clear_all()
	if _preview != null:
		_preview.set_paint(PaintSettings.current(selected_car))
	_rebuild_chips()


## 把页面刷新成当前选中车的状态。
## 把键盘焦点落在当前选中的那一项上。
func focus_selected() -> void:
	if _list != null:
		_list.focus_selected.call_deferred()


func refresh() -> void:
	var c: Dictionary = CarSpecs.CARS.get(selected_car, {})
	if c.is_empty():
		return
	if _list != null:
		_list.select(selected_car)
	if _preview != null:
		# 3D 车模：换车重建车模（自带当前配色），同一辆车重复刷新不动它。
		_preview.set_car(selected_car)
	if _brand != null:
		_brand.text = str(c.get("brand", ""))
	if _model != null:
		_model.text = str(c.get("display", selected_car))

	# 属性条：三项来自车表里的 stats，刹车一项由 brake_decel 换算
	var stats: Array = c.get("stats", [0.5, 0.5, 0.5])
	var brake := float(c.get("brake_decel", 10.0))
	var values := [
		float(stats[2]), float(stats[0]), float(stats[1]),
		clampf((brake - 10.0) / 5.0, 0.0, 1.0),
	]
	for i in _stat_bars.size():
		if i < values.size():
			(_stat_bars[i] as StatBar).value = float(values[i])

	_rebuild_chips()


## 配色色板：第一项固定是原厂配色（用 GLB 原始车漆色），后面是 car_specs.gd 的
## paint 字段里的可换方案，跟车走。
func _rebuild_chips() -> void:
	for c in _chip_row.get_children():
		_chip_row.remove_child(c)
		c.queue_free()
	_chips.clear()

	var label := RenfsUI.make_label(I18n.t("car.color"), 16, Color("dfe7f0"), 700)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_chip_row.add_child(label)

	var cur := PaintSettings.current(selected_car)
	for sid in PaintSettings.schemes_for(selected_car):
		var s: Dictionary = CarSpecs.PAINT_SCHEMES.get(sid, {})
		var chip := ColorChip.new()
		if sid == PaintSettings.FACTORY:
			# 原厂配色用通用工厂图标，不用车模本身的车漆色块（避免和各车相近配色撞脸）
			chip.setup_icon("factory", sid == cur)
		else:
			var col: Color = s.get("color", Color.WHITE)
			chip.setup(col, sid == cur)
		# 颜色名走翻译表（"paint.<方案 id>"）；表里没有就退回车表里的中文名
		var paint_name := I18n.t("paint." + str(sid))
		if paint_name == "paint." + str(sid):
			paint_name = str(s.get("label", sid))
		chip.tooltip_text = paint_name
		chip.pressed.connect(func(): _pick_paint(sid))
		_chip_row.add_child(chip)
		_chips[sid] = chip


func _pick_paint(scheme_id: String) -> void:
	PaintSettings.set_current(selected_car, scheme_id)
	_rebuild_chips()
	# 实时换漆：直接改 3D 车模的材质，不重建车模。
	if _preview != null:
		_preview.set_paint(scheme_id)


func _load_tex(path: String) -> Texture2D:
	if path == "" or not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


# ---------------------------------------------------------------- 内部控件

## 属性条：深色轨道 + 银白填充（跟属性面板一个配色）。
class StatBar extends Control:
	var value := 0.5

	func _ready() -> void:
		custom_minimum_size = Vector2(80, 9)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.10, 0.12, 0.15, 0.95))
		draw_rect(Rect2(Vector2.ZERO, Vector2(size.x * clampf(value, 0.0, 1.0), size.y)), Color("d8e2ee"))


## 配色色块：斜切的小方块，选中的加蓝框。
## icon_kind 非空时（原厂配色）不填纯色，改成深底 + 通用图标。
class ColorChip extends Button:
	var color := Color.WHITE
	var picked := false
	var icon_kind := ""

	func setup(c: Color, on: bool) -> void:
		color = c
		picked = on
		_init_chip()

	func setup_icon(kind: String, on: bool) -> void:
		icon_kind = kind
		picked = on
		_init_chip()
		var icon := GlyphIcon.new()
		icon.kind = kind
		icon.color = Color("d8e6f5")
		icon.position = Vector2(13, 6)
		icon.size = Vector2(20, 18)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(icon)

	func _init_chip() -> void:
		custom_minimum_size = Vector2(46, 30)
		size = custom_minimum_size
		focus_mode = Control.FOCUS_NONE
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		for sb in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(sb, StyleBoxEmpty.new())
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var slant := h * 0.36
		var pts := PackedVector2Array([
			Vector2(slant, 0), Vector2(w, 0), Vector2(w - slant, h), Vector2(0, h),
		])
		if icon_kind != "":
			draw_colored_polygon(pts, Color(0.10, 0.16, 0.26, 0.95))
		else:
			draw_colored_polygon(pts, color)
		var closed := PackedVector2Array(pts)
		closed.append(pts[0])
		if picked:
			for i in 3:
				var g := Color(0.24, 0.55, 1.0, 0.12 + 0.05 * float(i))
				draw_polyline(closed, g, 5.0 + float(i) * 2.0, true)
			draw_polyline(closed, Color(0.45, 0.75, 1.0, 0.95), 2.0, true)
		else:
			draw_polyline(closed,
				Color(0.34, 0.48, 0.66, 0.85) if icon_kind != "" else Color(0, 0, 0, 0.55),
				1.5, true)
