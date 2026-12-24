extends CanvasLayer
## 载入画面：随机一张地图实机景色照做底（压一层左深右浅的暗罩保证文字清楚），
## 左边是赛道 × 车辆标题 + 载入提示 + 滑动进度条，右边一张路线图卡片
## （路线轮廓 + 红色起点箭头，跟选图页的路线图同一份 route.json 中心线）。
##
## 背景图从 CarSpecs.TRACKS[map_id] 的 `shots`（3 张实机景色照）里随机抽，
## 连续两次不会抽到同一张；没有图就退回纯深色底。

const MASK_LEFT := Color(0.01, 0.03, 0.07, 0.82)
const MASK_RIGHT := Color(0.01, 0.03, 0.07, 0.40)

class SlidingBar extends Control:
	var t := 0.0
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(320, 4)
	func _draw() -> void:
		var w := size.x
		draw_rect(Rect2(0, 0, w, size.y), Color(1, 1, 1, 0.10))
		var seg := w * 0.28
		var x := (w + seg) * t - seg
		var x0 := clampf(x, 0.0, w)
		var x1 := clampf(x + seg, 0.0, w)
		if x1 > x0:
			draw_rect(Rect2(x0, 0, x1 - x0, size.y), RenfsUI.C_ACCENT)


## 右侧路线图卡片：深色板 + 白色路线轮廓 + 红色起点箭头。
class RouteMap extends Control:
	const HEADER_H := 42.0
	const PAD := 22.0
	const PANEL_BG := Color(0.02, 0.045, 0.085, 0.84)
	const PANEL_BORDER := Color(0.38, 0.62, 0.95, 0.55)
	const ROUTE_UNDER := Color(0.02, 0.05, 0.09, 0.92)
	const ROUTE_LINE := Color(0.92, 0.95, 0.99, 0.96)
	const ROUTE_ARROW := Color(0.95, 0.18, 0.12)
	const HEADER_TEXT := Color("cfe0f5")
	const HEADER_ACCENT := Color("d4ff3f")

	var _chains: Array[PackedVector3Array] = []
	var _min := Vector2.ZERO
	var _max := Vector2.ZERO
	var _length_km := 0.0
	var _spawn := Vector2.ZERO
	var _heading := Vector2(0, -1)
	var _has_spawn := false
	var _title := ""

	func setup(map_id: String) -> void:
		_title = I18n.t("map.route")
		_chains = MapAsset.chains(map_id)
		var st := MapAsset.start(map_id)
		var p0: Vector3 = st.get("point", Vector3.ZERO)
		var yaw := float(st.get("yaw", 0.0))
		_spawn = Vector2(p0.x, p0.z)
		_heading = Vector2(-sin(yaw), -cos(yaw))
		_has_spawn = true
		_compute_bounds()
		queue_redraw()

	func _compute_bounds() -> void:
		var total := 0.0
		var first := true
		for raw in _chains:
			var chain: PackedVector3Array = raw
			var prev := Vector2.ZERO
			for i in chain.size():
				var v := Vector2(chain[i].x, chain[i].y)
				if first:
					_min = v
					_max = v
					first = false
				else:
					_min.x = minf(_min.x, v.x)
					_min.y = minf(_min.y, v.y)
					_max.x = maxf(_max.x, v.x)
					_max.y = maxf(_max.y, v.y)
				if i > 0:
					total += v.distance_to(prev)
				prev = v
		_length_km = total / 1000.0

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 0.0 or h <= 0.0:
			return
		draw_rect(Rect2(0, 0, w, h), PANEL_BG)
		draw_rect(Rect2(0, 0, w, h), PANEL_BORDER, false, 1.5)

		# 卡片头：左边「路线 / ROUTE / コース」，右边赛道长度
		var font := RenfsUI.font(700)
		var fs := 14
		var asc := font.get_ascent(fs)
		var hdr_base := (HEADER_H - font.get_descent(fs)) * 0.5 + asc * 0.55
		draw_string(font, Vector2(PAD, hdr_base), _title,
			HORIZONTAL_ALIGNMENT_LEFT, -1, fs, HEADER_ACCENT)
		var len_txt := "%.1f km" % _length_km
		var tw := font.get_string_size(len_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(font, Vector2(w - PAD - tw, hdr_base), len_txt,
			HORIZONTAL_ALIGNMENT_LEFT, -1, fs, HEADER_TEXT)

		var inner := Rect2(PAD, HEADER_H + 6.0, w - PAD * 2.0, h - HEADER_H - PAD - 6.0)
		if _chains.is_empty() or inner.size.x <= 0.0 or inner.size.y <= 0.0:
			return
		var span := _max - _min
		if span.x <= 0.0 or span.y <= 0.0:
			return
		var k := minf(inner.size.x / span.x, inner.size.y / span.y)
		var off := inner.position + Vector2(
			(inner.size.x - span.x * k) * 0.5,
			(inner.size.y - span.y * k) * 0.5) - _min * k
		for raw in _chains:
			var pts := PackedVector2Array()
			var chain: PackedVector3Array = raw
			for p in chain:
				pts.append(Vector2(p.x, p.y) * k + off)
			if pts.size() >= 2:
				draw_polyline(pts, ROUTE_UNDER, 5.0, true)
				draw_polyline(pts, ROUTE_LINE, 2.6, true)
		if _has_spawn:
			var p := _spawn * k + off
			var dir := _heading.normalized()
			var side := Vector2(-dir.y, dir.x)
			draw_colored_polygon(PackedVector2Array([
				p + dir * 11.0,
				p - dir * 6.0 + side * 6.0,
				p - dir * 6.0 - side * 6.0,
			]), ROUTE_ARROW)


var _bg: TextureRect
var _route: RouteMap
var _tag: Label
var _title: Label
var _sub: Label
var _bar: SlidingBar
var _map_id := ""
var _title_text := ""
var _shot_tex: Texture2D
var _last_shot := -1

func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	visible = false
	set_process(false)

func _build() -> void:
	# 底色（没图时就是纯深色）
	var base := ColorRect.new()
	base.color = RenfsUI.C_BG
	base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	base.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(base)

	# 实机景色照：铺满整屏（cover）
	_bg = TextureRect.new()
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)

	# 遮罩：左深右浅的渐变 —— 左边文字区压得够暗，右边照片露出来但不能盖住卡片文字
	var g := Gradient.new()
	g.set_color(0, MASK_LEFT)
	g.set_color(1, MASK_RIGHT)
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 256
	gt.height = 8
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(1, 0)
	var scrim := TextureRect.new()
	scrim.texture = gt
	scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scrim.stretch_mode = TextureRect.STRETCH_SCALE
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(scrim)

	# top accent line
	var top_line := ColorRect.new()
	top_line.color = RenfsUI.C_ACCENT
	top_line.anchor_right = 1.0
	top_line.offset_bottom = 4.0
	top_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top_line)

	# 左半区：垂直居中的文字列（留出右边路线图卡的位置）
	var left := RenfsUI.vbox(10)
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(left)
	left.anchor_left = 0.0
	left.anchor_top = 0.0
	left.anchor_right = 0.58
	left.anchor_bottom = 1.0
	left.offset_left = 92.0
	left.offset_right = -20.0
	left.offset_top = 0.0
	left.offset_bottom = 0.0

	_tag = RenfsUI.make_label(I18n.t("loading.tag"), 14, RenfsUI.C_ACCENT, 800)
	left.add_child(_tag)

	_title = Label.new()
	_title.add_theme_font_override("font", RenfsUI.display_font(900, 0.0))
	_title.add_theme_font_size_override("font_size", 52)
	_title.add_theme_color_override("font_color", RenfsUI.C_TEXT)
	_title.add_theme_color_override("font_outline_color", Color(0.02, 0.04, 0.08, 0.88))
	_title.add_theme_constant_override("outline_size", 9)
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(_title)

	_sub = RenfsUI.make_label(I18n.t("loading.detail"), 15, Color(0.84, 0.89, 0.95), 500)
	left.add_child(_sub)

	left.add_child(RenfsUI.spacer(false, false, Vector2(0, 12)))
	_bar = SlidingBar.new()
	_bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	left.add_child(_bar)

	# 右侧路线图卡片（贴右、垂直居中）
	_route = RouteMap.new()
	_route.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_route)
	_route.anchor_left = 1.0
	_route.anchor_right = 1.0
	_route.anchor_top = 0.5
	_route.anchor_bottom = 0.5
	_route.offset_left = -476.0
	_route.offset_right = -72.0
	_route.offset_top = -140.0
	_route.offset_bottom = 140.0

	_apply_contents()

## 把当前标题 / 背景图 / 路线图重新填进（重建后的）控件里。
func _apply_contents() -> void:
	if _title != null:
		_title.text = _title_text
	if _bg != null:
		_bg.texture = _shot_tex
	if _route != null and _map_id != "":
		_route.setup(_map_id)

## 语言切换：整页重建（载入提示走 I18n）。
func retranslate() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_build()


func show_for(map_id: String, car_id: String) -> void:
	var t: Dictionary = CarSpecs.TRACKS.get(map_id, {})
	var c: Dictionary = CarSpecs.CARS.get(car_id, {})
	_map_id = map_id
	# 赛道 × 车辆：拉丁专名（数据里的 display），不翻译
	_title_text = "%s × %s" % [str(t.get("display", map_id)), str(c.get("display", car_id))]
	_shot_tex = _pick_shot(map_id)
	_apply_contents()
	if _sub != null:
		_sub.text = I18n.t("loading.detail")
	if _bar != null:
		_bar.t = 0.0
		_bar.queue_redraw()
	visible = true
	set_process(true)

## 从地图的实机景色照里随机抽一张（连续两次不重复）。
func _pick_shot(map_id: String) -> Texture2D:
	var t: Dictionary = CarSpecs.TRACKS.get(map_id, {})
	var paths: Array = []
	for raw in t.get("shots", []):
		var path := str(raw)
		if ResourceLoader.exists(path):
			paths.append(path)
	if paths.is_empty():
		return null
	var idx := randi() % paths.size()
	if paths.size() > 1 and idx == _last_shot:
		idx = (idx + 1) % paths.size()
	_last_shot = idx
	return load(paths[idx]) as Texture2D

func hide_loading() -> void:
	visible = false
	set_process(false)

func _process(delta: float) -> void:
	if _bar == null:
		return
	_bar.t += delta * 0.9
	if _bar.t > 1.0:
		_bar.t -= 1.0
	_bar.queue_redraw()
