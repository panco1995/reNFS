extends SelectPage
## MAP SELECT 页 —— 按 design/map_select.png 重做。
##
## 版面：左边一列地图缩略图（CarSpecs.TRACK_ORDER，滚动），右边大预览（地图的
## 实机大截图 `<id>_shot.png`）+ 地图名 / 一句话介绍 + 赛道长度 / 圈数 / 最好单圈，
## 右下角是路线图卡片（白色路线轮廓 + 红色起点箭头），底部是 BACK 和 NEXT。

signal back_requested
## 地图选好了，点下一步去选车
signal next_requested
## 换了赛道就往外报一声 —— 主流程要随时知道当前选中的是哪条，
## 不能等到点开赛了才知道。
signal track_changed(track_id: String)

const LIST_X := 36.0
const LIST_TOP := 150.0
const LIST_W := 212.0
const ART_POS := Vector2(330, 150)
const ART_SIZE := Vector2(616, 296)
const NAME_POS := Vector2(330, 450)
const TAG_POS := Vector2(332, 496)
const STAT_POS := Vector2(330, 520)
const STAT_ROW_GAP := 28.0
const CAR_POS := Vector2(330, 604)
const ROUTE_POS := Vector2(930, 452)
const ROUTE_SIZE := Vector2(326, 148)
const ROUTE_LABEL_POS := Vector2(946, 460)

var selected_track := "atoll_race"
## 开赛用哪台车（由 main.gd 同步过来）
var selected_car := "gt1"

var _list: ThumbList
var _art: SlantedThumb
var _name: Label
var _tagline: Label
var _route_label: Label
var _length: Label
var _laps: Label
var _best: Label
var _route: RouteOutline
var _next_btn: Button
var _back_btn: Button
var _car_label: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_chrome(I18n.t("map.title"))
	_build()


## 语言切换：整页重建（标题牌 / 统计标签 / 按钮文字都跟着换）。
func retranslate() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_build_chrome(I18n.t("map.title"))
	_build()


# ---------------------------------------------------------------- build

func _build() -> void:
	_build_list()
	_build_art()
	_build_stats()
	_build_route()
	_build_buttons()
	refresh()


func _build_list() -> void:
	var items: Array = []
	for tid in CarSpecs.TRACK_ORDER:
		var t: Dictionary = CarSpecs.TRACKS[tid]
		var use_shot := _has_shot(t)
		items.append({
			"id": tid,
			"tex": _load_tex(str(t.get("shot", "")) if use_shot else str(t.get("thumb", ""))),
			"cover": use_shot,
			"tooltip": _map_text("name", t, tid, "display"),
			"w": 190.0,
			"h": 64.0,
		})
	_list = ThumbList.new()
	_list.setup(items)
	_list.position = Vector2(LIST_X, LIST_TOP)
	_list.size = Vector2(LIST_W, 470)
	_list.item_selected.connect(func(id): _pick_track(id))
	add_child(_list)


func _build_art() -> void:
	_art = SlantedThumb.new()
	_art.interactive = false
	_art.slant_ratio = 0.10
	_art.position = ART_POS
	add_child(_art)


func _build_stats() -> void:
	_name = Label.new()
	# 赛道名是大写拉丁专名（AUTOBAHN…），不随界面语言翻译 → 固定拉丁展示字
	_name.add_theme_font_override("font", RenfsUI.display_font(900, -0.2, 0.0, true))
	_name.add_theme_font_size_override("font_size", 38)
	_name.add_theme_color_override("font_color", Color("dfe7f0"))
	_name.add_theme_color_override("font_outline_color", Color("0a1424"))
	_name.add_theme_constant_override("outline_size", 9)
	_name.position = NAME_POS
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_name)

	# 一句话介绍：名字下面那小行灰蓝字（4.6 km 环岛 · 16 弯 · 跨海木栈桥）
	_tagline = RenfsUI.make_label("", 14, Color("9fb0c4"), 600)
	_tagline.position = TAG_POS
	_tagline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tagline)

	_length = _stat_row(I18n.t("map.length"), STAT_POS)
	_laps = _stat_row(I18n.t("map.laps"), STAT_POS + Vector2(0, STAT_ROW_GAP))
	_best = _stat_row(I18n.t("map.best"), STAT_POS + Vector2(0, STAT_ROW_GAP * 2.0))


func _stat_row(label: String, pos: Vector2) -> Label:
	var row := RenfsUI.hbox(10)
	row.position = pos
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	var l := RenfsUI.make_label(label, 15, Color("8fa3bd"), 700)
	l.custom_minimum_size = Vector2(104, 0)
	row.add_child(l)
	var v := RenfsUI.make_label("", 17, Color("e8eef5"), 800)
	row.add_child(v)
	return v


func _build_route() -> void:
	_route = RouteOutline.new()
	_route.position = ROUTE_POS
	_route.size = ROUTE_SIZE
	_route.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_route)

	_route_label = RenfsUI.make_label(I18n.t("map.route"), 12, Color("8fa3bd"), 700)
	_route_label.position = ROUTE_LABEL_POS
	_route_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_route_label)


## 底部两个按钮：位置跟选车页对齐 —— BACK 在整屏左下角，主操作键在右下。
## （BACK 固定在 (36, 634)，NEXT 右边缘对齐到 1228，两页底部基线都是 680。）
func _build_buttons() -> void:
	_back_btn = MenuItem.new()
	_back_btn.setup(I18n.t("common.back"), Vector2(180, 46), 19)
	_back_btn.set_variant(MenuItem.Variant.CANCEL)
	_back_btn.position = Vector2(36, 634)
	_back_btn.pressed.connect(func(): back_requested.emit())
	add_child(_back_btn)

	_next_btn = MenuItem.new()
	_next_btn.setup(I18n.t("common.next"), Vector2(240, 50), 21)
	_next_btn.set_variant(MenuItem.Variant.CONFIRM)
	_next_btn.always_selected = true
	_next_btn.position = Vector2(988, 630)
	_next_btn.pressed.connect(func(): next_requested.emit())
	add_child(_next_btn)

	# 开赛用哪台车 —— 不写的话玩家切了车再回来根本不知道。
	_car_label = RenfsUI.make_label("", 14, Color("9fb0c4"), 700)
	_car_label.position = CAR_POS
	_car_label.size = Vector2(328, 22)
	_car_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_car_label)


# ---------------------------------------------------------------- 选中

func _pick_track(id: String) -> void:
	if selected_track == id:
		return
	selected_track = id
	refresh()
	track_changed.emit(id)


## 把页面刷新成当前选中赛道的状态。
## 把键盘焦点落在当前选中的那一项上。
func focus_selected() -> void:
	if _list != null:
		_list.focus_selected.call_deferred()


func refresh() -> void:
	var t: Dictionary = CarSpecs.TRACKS.get(selected_track, {})
	if t.is_empty():
		return
	if _list != null:
		_list.select(selected_track)
	if _art != null:
		var use_shot := _has_shot(t)
		_art.cover = use_shot
		_art.setup(_load_tex(str(t.get("shot", "")) if use_shot
			else str(t.get("thumb", ""))), ART_SIZE.x, ART_SIZE.y)
	if _name != null:
		_name.text = _map_text("name", t, selected_track, "display")
	if _tagline != null:
		_tagline.text = _map_text("tagline", t, selected_track, "tagline")
	if _route != null:
		_route.setup(selected_track)
	# 长度：路网总长（真数据，不是估的）；圈数与最好单圈这套原型还没有，
	# 写清楚比编个数字强。
	if _length != null:
		_length.text = "%.1f km" % _route.length_km()
	if _laps != null:
		_laps.text = "∞"
	if _best != null:
		_best.text = "--:--:--"
	if _car_label != null:
		var car: Dictionary = CarSpecs.CARS.get(selected_car, {})
		_car_label.text = I18n.t("map.car_label", {"car": str(car.get("display", selected_car))})


func _load_tex(path: String) -> Texture2D:
	if path == "" or not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


## 这张地图有没有实机大截图（`shot` 字段指向的 `<id>_shot.png`）。
func _has_shot(t: Dictionary) -> bool:
	var p := str(t.get("shot", ""))
	return p != "" and ResourceLoader.exists(p)


## 地图显示文案：有翻译表的 key（`map.<id>.name` / `map.<id>.tagline`）就走 I18n，
## 没有就退回 CarSpecs.TRACKS 里的字段。
func _map_text(kind: String, t: Dictionary, id: String, field: String) -> String:
	var key := "map.%s.%s" % [id, kind]
	if I18n.has(key):
		return I18n.t(key)
	return str(t.get(field, ""))


# ---------------------------------------------------------------- 内部控件

## 路线轮廓：把路网（MapAsset.chains：模型地图的 route.json 中心线）缩放到框里
## 画成白线，再在起点画一个红色箭头。
class RouteOutline extends Control:
	var _chains: Array[PackedVector3Array] = []
	var _min := Vector2.ZERO
	var _max := Vector2.ZERO
	var _length_m := 0.0
	var _spawn := Vector2.ZERO
	var _heading := Vector2(0, -1)
	var _has_spawn := false

	func setup(track_id: String) -> void:
		_chains = MapAsset.chains(track_id)
		# The arrow marks the start line of the *route* — the same numbers the
		# car spawns on. The fallback is the original game coordinate, which
		# sits next to the route centreline and was off by kilometres on two
		# tracks (see CarSpecs.game_spawn).
		var st := MapAsset.start(track_id)
		var p0: Vector3 = st.get("point", Vector3.ZERO)
		var yaw := float(st.get("yaw", 0.0))
		_spawn = Vector2(p0.x, p0.z)
		# 车头方向：Godot 的 yaw 下车头指向 (-sin yaw, -cos yaw)
		_heading = Vector2(-sin(yaw), -cos(yaw))
		_has_spawn = true
		_recompute()
		queue_redraw()

	func length_km() -> float:
		return _length_m / 1000.0

	func _recompute() -> void:
		_length_m = 0.0
		if _chains.is_empty():
			return
		var first := true
		for raw in _chains:
			var pts := PackedVector2Array()
			var p_raw: PackedVector3Array = raw
			for p in p_raw:
				var v := Vector2(p.x, p.y)
				pts.append(v)
				if first:
					_min = v
					_max = v
					first = false
				else:
					_min.x = minf(_min.x, v.x)
					_min.y = minf(_min.y, v.y)
					_max.x = maxf(_max.x, v.x)
					_max.y = maxf(_max.y, v.y)
			for i in range(1, pts.size()):
				_length_m += pts[i].distance_to(pts[i - 1])

	func _draw() -> void:
		# 深色卡片底：路线画在页面的暗背景上会跟车模背景糊在一起
		var card := StyleBoxFlat.new()
		card.bg_color = Color(0.02, 0.045, 0.075, 0.78)
		card.border_color = Color(0.42, 0.58, 0.80, 0.42)
		card.set_border_width_all(1)
		card.set_corner_radius_all(4)
		draw_style_box(card, Rect2(Vector2.ZERO, size))
		if _chains.is_empty():
			return
		var span := _max - _min
		if span.x <= 0.0 or span.y <= 0.0:
			return
		# 内边距：上面留给「路线」标题
		var pad_l := 18.0
		var pad_r := 18.0
		var pad_t := 26.0
		var pad_b := 14.0
		var box := Vector2(size.x - pad_l - pad_r, size.y - pad_t - pad_b)
		if box.x <= 0.0 or box.y <= 0.0:
			return
		var k := minf(box.x / span.x, box.y / span.y)
		var off := Vector2(pad_l + (box.x - span.x * k) * 0.5, pad_t + (box.y - span.y * k) * 0.5)

		for raw in _chains:
			var pts := PackedVector2Array()
			var p_raw2: PackedVector3Array = raw
			for p in p_raw2:
				pts.append(Vector2(p.x, p.y) * k + off - _min * k)
			if pts.size() >= 2:
				# 先描一圈深色垫底再画白线：路线跨在背景图上时也看得清
				draw_polyline(pts, Color(0.02, 0.05, 0.09, 0.9), 5.5, true)
				draw_polyline(pts, Color(0.92, 0.95, 0.99, 0.96), 3.0, true)

		# 起点：红色箭头，指向赛道朝向
		if _has_spawn:
			var p := _spawn * k + off - _min * k
			var dir := _heading.normalized()
			var side := Vector2(-dir.y, dir.x)
			draw_colored_polygon(PackedVector2Array([
				p + dir * 12.0,
				p - dir * 6.5 + side * 6.5,
				p - dir * 6.5 - side * 6.5,
			]), Color(0.95, 0.18, 0.12))
