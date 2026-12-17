class_name SelectPage
extends Control
## 选车页 / 选赛道页的共同外壳：背景大图、压暗渐变、标题牌、屏幕蓝框。
##
## 两个页面是同一套骨架 —— 左边一列斜切缩略图，右边一个大预览 —— 所以外壳
## 抽在这里，页面本身只管内容。

const TEX_BG := "res://assets/image/main_bg.png"

const C_TEXT := Color("e8eef5")
const C_MUTED := Color("9fb0c4")
const C_BLUE := Color("3d8bff")

## 标题牌与背景。
##
## bg_region 用来裁背景图的某一块（选车页要避开背景里那辆静态红车，见
## CarSelect 的调用处）；留空就是整张图铺满。
func _build_chrome(title_text: String, subtitle_text: String = "", bg_region := Rect2()) -> void:
	var bg := TextureRect.new()
	bg.texture = load(TEX_BG)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	if bg_region.size.x > 0.0:
		# 裁一块出来：TextureRect 没有 region_rect，得用 AtlasTexture 包一层。
		# region 宽高比要跟屏幕一致，不然 STRETCH_SCALE 会把图拉变形。
		var atlas := AtlasTexture.new()
		atlas.atlas = load(TEX_BG)
		atlas.region = bg_region
		bg.texture = atlas
		bg.stretch_mode = TextureRect.STRETCH_SCALE
	else:
		bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	add_child(_scrim())

	var head := TitleBlock.new()
	head.setup(title_text, subtitle_text)
	head.position = Vector2(40, 22)
	head.size = Vector2(700, 96)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(head)


## 压暗：左右各压一层，页面内容压在上面才看得清。
func _scrim() -> TextureRect:
	var g := Gradient.new()
	g.set_color(0, Color(0.02, 0.05, 0.11, 0.94))
	g.set_color(1, Color(0.02, 0.05, 0.11, 0.62))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 256
	gt.height = 256
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(1, 0)
	var tr := TextureRect.new()
	tr.texture = gt
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


## 标题牌：深蓝板 + 右侧方格旗 + 斜体标题。
class TitleBlock extends Control:
	## 标题牌的斜切量。0 = 直角矩形（菜单系统统一改成直角了）。
	const PANEL_SKEW := 0.0
	const CHECKER_COLS := 6
	const CHECKER_ROWS := 2

	var title_text := ""
	var subtitle_text := ""

	func setup(t: String, sub: String = "") -> void:
		title_text = t
		subtitle_text = sub
		_build()

	func _build() -> void:
		var title := Label.new()
		title.text = title_text
		title.add_theme_font_override("font", RenfsUI.display_font(900, -0.2))
		title.add_theme_font_size_override("font_size", 52)
		title.add_theme_color_override("font_color", Color("dfe7f0"))
		title.add_theme_color_override("font_outline_color", Color("0a1424"))
		title.add_theme_constant_override("outline_size", 10)
		title.position = Vector2(PANEL_SKEW + 14, 2)
		title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(title)

		if subtitle_text != "":
			var sub := Label.new()
			sub.text = subtitle_text
			sub.add_theme_font_override("font", RenfsUI.display_font(700, -0.16))
			sub.add_theme_font_size_override("font_size", 22)
			sub.add_theme_color_override("font_color", Color("9fb0c4"))
			sub.add_theme_color_override("font_outline_color", Color("0a1424"))
			sub.add_theme_constant_override("outline_size", 6)
			sub.position = Vector2(PANEL_SKEW + 18, 56)
			sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(sub)

	## 斜切的深蓝板 + 蓝边 + 方格旗。
	func _draw() -> void:
		var w := size.x
		var h := size.y
		# 板子：上边比下边往右偏
		var pts := PackedVector2Array([
			Vector2(PANEL_SKEW, 0), Vector2(w, 0), Vector2(w - PANEL_SKEW, h), Vector2(0, h),
		])
		draw_colored_polygon(pts, Color(0.03, 0.08, 0.18, 0.86))
		# 蓝边（外描一圈淡蓝做辉光）
		var closed := PackedVector2Array(pts)
		closed.append(pts[0])
		for i in 3:
			var g := Color(0.24, 0.55, 1.0, 0.10 + 0.04 * float(i))
			draw_polyline(closed, g, 6.0 + float(i) * 3.0, true)
		draw_polyline(closed, Color(0.35, 0.68, 1.0, 0.75), 2.0, true)

		# 右侧方格旗：2 行棋盘，跟着板子的斜度歪，右端渐隐
		var cols := 8
		var rows := 2
		var cell := 34.0
		var ch := h * 0.58
		var row_h := ch / float(rows)
		var ox := w - float(cols) * cell - 26.0
		var oy := h * 0.16
		for r in rows:
			for c in cols:
				var x := ox + float(c) * cell
				var y := oy + float(r) * row_h
				# 板子的斜边：越靠下越往左偏（直角时偏移为 0）
				var sk_top := PANEL_SKEW * (1.0 - y / h)
				var sk_bot := PANEL_SKEW * (1.0 - (y + row_h) / h)
				var q := PackedVector2Array([
					Vector2(x + sk_top, y), Vector2(x + cell + sk_top, y),
					Vector2(x + cell + sk_bot, y + row_h), Vector2(x + sk_bot, y + row_h),
				])
				var fade := 1.0 - float(c) / float(cols) * 0.9
				var col := Color(0.82, 0.86, 0.92, 0.9 * fade) if (c + r) % 2 == 0 \
					else Color(0.04, 0.08, 0.16, 0.85 * fade)
				draw_colored_polygon(q, col)
