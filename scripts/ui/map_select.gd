extends SelectPage
## MAP SELECT 页 —— 按设计稿改版。
##
## 版面：左边一列地图文字选项（CarSpecs.TRACK_ORDER，滚动）；右边上方是 2×2
## 四宫格：3 张实机景色照（`<id>_shot_1..3.png`，三个不同路段）+ 1 张路线图
## （白色路线轮廓 + 红色起点箭头，用同一条 route.json 中心线画）；右列是天气
## 选项（第一项「随机」默认）；四宫格下面依次是地图名 + 赛道长度 / 圈数 /
## 最好单圈 + 当前车辆，底部是 BACK 和 NEXT。

signal back_requested
## 地图选好了，点下一步去选车
signal next_requested
## 换了赛道就往外报一声 —— 主流程要随时知道当前选中的是哪条，
## 不能等到点开赛了才知道。
signal track_changed(track_id: String)
## 换了天气（或换地图时天气被收束成新地图的某一档）就往外报一声。
signal weather_changed(weather_id: String)

const LIST_X := 36.0
const LIST_TOP := 150.0
const LIST_W := 212.0
const LIST_H := 470.0
## 天气列表在右列，右边缘跟底部 NEXT 按钮对齐（988 + 240 = 1228）
const WEATHER_X := 1016.0
const WEATHER_LIST_W := 212.0
## 天气标题跟文字项的内边距（TextItem.PAD_X = 14）对齐
const WEATHER_LABEL_POS := Vector2(1030, 142)
const WEATHER_TOP := 170.0
## 6 项（随机 + 5 档）× 40 + 5 × 6 间距 = 270：一屏放得下，不出现滚动箭头
const WEATHER_LIST_H := 280.0
const WEATHER_ITEM_H := 40.0
const ART_POS := Vector2(330, 150)
const ART_SIZE := Vector2(616, 296)
const NAME_POS := Vector2(330, 450)
const STAT_POS := Vector2(330, 506)
const STAT_ROW_GAP := 28.0
const CAR_POS := Vector2(330, 604)

var selected_track := "atoll"
## 当前选中的天气选项：CarSpecs.WEATHER_RANDOM（随机，默认）或 WEATHERS 里的具体 id。
## refresh() 会收束成这张地图真有的选项。
var selected_weather := CarSpecs.WEATHER_RANDOM
## 开赛用哪台车（由 main.gd 同步过来）
var selected_car := "gt1"

var _list: TextList
var _weather_list: TextList
var _weather_list_for := ""
var _art: ArtStack
var _name: Label
var _length: Label
var _laps: Label
var _best: Label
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
	_weather_list = null
	_weather_list_for = ""
	_build_list()
	_build_weather()
	_build_art()
	_build_stats()
	_build_buttons()
	refresh()


func _build_list() -> void:
	var items: Array = []
	for tid in CarSpecs.TRACK_ORDER:
		var t: Dictionary = CarSpecs.TRACKS[tid]
		items.append({
			"id": tid,
			"text": _map_text("name", t, tid, "display"),
			"tooltip": _map_text("name", t, tid, "display"),
		})
	_list = TextList.new()
	_list.setup(items)
	_list.position = Vector2(LIST_X, LIST_TOP)
	_list.size = Vector2(LIST_W, LIST_H)
	_list.item_selected.connect(func(id): _pick_track(id))
	add_child(_list)


## 右列：天气标题 + 当前地图可选天气的列表（第一项「随机」+ CarSpecs.TRACKS[<id>]["weathers"]）。
func _build_weather() -> void:
	var lbl := RenfsUI.make_label(I18n.t("map.weather"), 15, Color("8fa3bd"), 700)
	lbl.position = WEATHER_LABEL_POS
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(lbl)
	_rebuild_weather_list()


## 按当前地图重建天气列表（换地图时天气档位可能不同）；同一张图只换选中项。
func _rebuild_weather_list() -> void:
	if _weather_list != null and _weather_list_for == selected_track:
		_weather_list.select(selected_weather)
		return
	if _weather_list != null:
		remove_child(_weather_list)
		_weather_list.queue_free()
	var items: Array = []
	var choices: Array = [CarSpecs.WEATHER_RANDOM]
	choices.append_array(CarSpecs.weathers_of(selected_track))
	for wid in choices:
		var label := _weather_text(wid)
		items.append({
			"id": wid,
			"text": label,
			"tooltip": label,
			"w": WEATHER_LIST_W,
			"h": WEATHER_ITEM_H,
		})
	_weather_list = TextList.new()
	_weather_list.setup(items)
	_weather_list.position = Vector2(WEATHER_X, WEATHER_TOP)
	_weather_list.size = Vector2(WEATHER_LIST_W, WEATHER_LIST_H)
	_weather_list.item_selected.connect(func(id): _pick_weather(id))
	add_child(_weather_list)
	_weather_list_for = selected_track
	_weather_list.select(selected_weather)


func _build_art() -> void:
	_art = ArtStack.new()
	_art.position = ART_POS
	_art.size = ART_SIZE
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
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


func _pick_weather(id: String) -> void:
	if selected_weather == id:
		return
	selected_weather = id
	refresh()
	weather_changed.emit(id)


## 把页面刷新成当前选中赛道的状态。
## 把键盘焦点落在当前选中的那一项上。
func focus_selected() -> void:
	if _list != null:
		_list.focus_selected.call_deferred()


func refresh() -> void:
	var t: Dictionary = CarSpecs.TRACKS.get(selected_track, {})
	if t.is_empty():
		return
	# 天气收束：选了新地图后原来那档可能不在这张图的可选列表里 → 退回地图默认天气
	# （「随机」是合法选项，保持不变）
	selected_weather = CarSpecs.resolve_weather_choice(selected_track, selected_weather)
	if _list != null:
		_list.select(selected_track)
	if _weather_list != null:
		_rebuild_weather_list()
	if _art != null:
		var photos: Array = []
		var paths := _shot_paths_of(t)
		for i in 3:
			photos.append(_load_tex(paths[i]) if i < paths.size() else null)
		_art.setup(selected_track, photos)
	if _name != null:
		_name.text = _map_text("name", t, selected_track, "display")
	# 长度：路网总长（真数据，不是估的）；圈数与最好单圈这套原型还没有，
	# 写清楚比编个数字强。
	if _length != null and _art != null:
		_length.text = "%.1f km" % _art.length_km()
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


## 地图的实机截图路径（CarSpecs.TRACKS 的 `shots` 数组：3 张景色照，四宫格
## 前 3 格用）。
func _shot_paths_of(t: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var raw = t.get("shots", [])
	if raw is Array:
		for p in raw:
			out.append(str(p))
	return out


## 地图名：有翻译表的 key（`map.<id>.name`）就走 I18n，没有就退回 CarSpecs.TRACKS 里的字段。
func _map_text(kind: String, t: Dictionary, id: String, field: String) -> String:
	var key := "map.%s.%s" % [id, kind]
	if I18n.has(key):
		return I18n.t(key)
	return str(t.get(field, ""))


## 天气名：有翻译表的 key（`weather.<id>.name`）就走 I18n，没有就退回 WEATHERS 的 display
## （「随机」不是 WEATHERS 的键，兜底用 Random）。
func _weather_text(weather_id: String) -> String:
	var key := "weather.%s.name" % weather_id
	if I18n.has(key):
		return I18n.t(key)
	if weather_id == CarSpecs.WEATHER_RANDOM:
		return "Random"
	return str(CarSpecs.weather_def(weather_id).get("display", weather_id))


# ---------------------------------------------------------------- 内部控件

## 四宫格：3 张实机景色照 + 1 张路线图，正着摆（不歪、不重叠），每张都带
## 白边和轻微投影，路线图在右下格完整露出。
##
## 路线图不再单独占一个右下角卡片 —— 它作为第 4 格和景色照排在一起，
## 路线轮廓 / 起点箭头用的还是 MapAsset.chains + MapAsset.start（同一份 route.json）。
class ArtStack extends Control:
	const FRAME := 5.0
	const CARD_GAP := 8.0
	const CARD_FRAME := Color(0.93, 0.95, 0.97)
	const CARD_SHADOW := Color(0.0, 0.0, 0.0, 0.35)
	const SHADOW_OFFSET := Vector2(2.5, 3.5)
	const ROUTE_BG := Color(0.02, 0.045, 0.08, 0.97)
	const ROUTE_BOX := Color(0.35, 0.58, 0.88, 0.45)
	const ROUTE_UNDER := Color(0.02, 0.05, 0.09, 0.92)
	const ROUTE_LINE := Color(0.92, 0.95, 0.99, 0.96)
	const ROUTE_ARROW := Color(0.95, 0.18, 0.12)

	## 3 张景色照（可空：缺图时画占位底）。
	var _photos: Array = []
	var _chains: Array[PackedVector3Array] = []
	var _min := Vector2.ZERO
	var _max := Vector2.ZERO
	var _length_m := 0.0
	var _spawn := Vector2.ZERO
	var _heading := Vector2(0, -1)
	var _has_spawn := false

	func setup(track_id: String, photos: Array) -> void:
		_photos = photos
		_chains = MapAsset.chains(track_id)
		var st := MapAsset.start(track_id)
		var p0: Vector3 = st.get("point", Vector3.ZERO)
		var yaw := float(st.get("yaw", 0.0))
		_spawn = Vector2(p0.x, p0.z)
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
		var cell := Vector2((size.x - CARD_GAP) * 0.5, (size.y - CARD_GAP) * 0.5)
		var stride := cell + Vector2(CARD_GAP, CARD_GAP)
		var first_center := cell * 0.5
		_draw_photo_card(Rect2(first_center - cell * 0.5, cell), 0)
		_draw_photo_card(Rect2(first_center + Vector2(stride.x, 0.0) - cell * 0.5, cell), 1)
		_draw_photo_card(Rect2(first_center + Vector2(0.0, stride.y) - cell * 0.5, cell), 2)
		_draw_route_card(Rect2(first_center + stride - cell * 0.5, cell))

	func _draw_photo_card(frame_rect: Rect2, photo_index: int) -> void:
		var tex: Texture2D = null
		if photo_index >= 0 and photo_index < _photos.size():
			tex = _photos[photo_index] as Texture2D
		draw_rect(Rect2(frame_rect.position + SHADOW_OFFSET, frame_rect.size), CARD_SHADOW)
		draw_rect(frame_rect, CARD_FRAME)
		var inner := frame_rect.grow(-FRAME)
		if tex != null:
			draw_texture_rect_region(tex, inner, _cover_rect(tex, inner))
		else:
			draw_rect(inner, Color(0.05, 0.07, 0.10))
		draw_polyline(_rect_loop(frame_rect), CARD_FRAME, 1.0, true)

	func _draw_route_card(frame_rect: Rect2) -> void:
		draw_rect(Rect2(frame_rect.position + SHADOW_OFFSET, frame_rect.size), CARD_SHADOW)
		draw_rect(frame_rect, CARD_FRAME)
		var inner := frame_rect.grow(-FRAME)
		draw_rect(inner, ROUTE_BG)
		draw_rect(inner, ROUTE_BOX, false, 1.0)

		if not _chains.is_empty():
			var span := _max - _min
			if span.x > 0.0 and span.y > 0.0:
				var pad := Vector2(13.0, 11.0)
				var box := Vector2(inner.size.x - pad.x * 2.0, inner.size.y - pad.y * 2.0)
				var k := minf(box.x / span.x, box.y / span.y)
				var off := inner.position + pad + Vector2(
					(box.x - span.x * k) * 0.5, (box.y - span.y * k) * 0.5) - _min * k
				for raw in _chains:
					var pts := PackedVector2Array()
					var p_raw: PackedVector3Array = raw
					for p in p_raw:
						pts.append(Vector2(p.x, p.y) * k + off)
					if pts.size() >= 2:
						draw_polyline(pts, ROUTE_UNDER, 4.5, true)
						draw_polyline(pts, ROUTE_LINE, 2.4, true)
				if _has_spawn:
					var p := _spawn * k + off
					var dir := _heading.normalized()
					var side := Vector2(-dir.y, dir.x)
					draw_colored_polygon(PackedVector2Array([
						p + dir * 10.0,
						p - dir * 5.5 + side * 5.5,
						p - dir * 5.5 - side * 5.5,
					]), ROUTE_ARROW)

		draw_polyline(_rect_loop(frame_rect), CARD_FRAME, 1.0, true)

	## 把图按目标框的宽高比居中裁切（cover），截图是 16:9，卡片更扁一点。
	func _cover_rect(tex: Texture2D, dest: Rect2) -> Rect2:
		var ts := tex.get_size()
		if ts.x <= 0.0 or ts.y <= 0.0 or dest.size.x <= 0.0 or dest.size.y <= 0.0:
			return Rect2(Vector2.ZERO, ts)
		var box_aspect := dest.size.x / dest.size.y
		var src_aspect := ts.x / ts.y
		if absf(src_aspect - box_aspect) < 0.002:
			return Rect2(Vector2.ZERO, ts)
		if src_aspect > box_aspect:
			var nw := ts.y * box_aspect
			return Rect2((ts.x - nw) * 0.5, 0.0, nw, ts.y)
		var nh := ts.x / box_aspect
		return Rect2(0.0, (ts.y - nh) * 0.5, ts.x, nh)

	func _rect_loop(r: Rect2) -> PackedVector2Array:
		return PackedVector2Array([
			r.position,
			Vector2(r.end.x, r.position.y),
			r.end,
			Vector2(r.position.x, r.end.y),
			r.position,
		])
