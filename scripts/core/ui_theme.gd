class_name RenfsUI
extends RefCounted
## Shared palette, fonts and style helpers for the racing UI.

const C_BG := Color("090c0f")
const C_BG2 := Color("0e1318")
const C_PANEL := Color("12181e")
const C_PANEL_HI := Color("18222a")
const C_LINE := Color("26323c")
const C_LINE_HI := Color("3b4a56")
const C_TEXT := Color("f2f5f4")
const C_MUTED := Color("8d9ca6")
const C_DIM := Color("5a6a75")
const C_ACCENT := Color("d4ff3f")
const C_ACCENT_SOFT := Color("a9cc33")
const C_ON_ACCENT := Color("0d1105")
const C_WARN := Color("ff5c38")

static var _font_cache: Dictionary = {}
static var _display_cache: Dictionary = {}

## NFS 风格的展示字体：粗体 + 人为斜体。
##
## 不用「找一个斜体字库」的思路 —— 系统不一定装（Impact 在 macOS 上就没有斜体版，
## Windows 上又缺 Helvetica），换台机器菜单字就变样了。FontVariation 可以对任意
## 基础字库做仿斜体和加粗，所以跨平台能保证同一口味道。
##
## slant：负值是往右倾（正体字往右倒 = 斜体），-0.22 接近 NFS 菜单的那种斜切感。
static func display_font(weight: int = 900, slant: float = -0.22, embolden: float = 0.0) -> Font:
	var key := "%d_%.2f_%.2f" % [weight, slant, embolden]
	if _display_cache.has(key):
		return _display_cache[key]
	var base := SystemFont.new()
	base.font_names = PackedStringArray([
		"Impact", "Arial Black", "Helvetica Neue", "Arial", "Segoe UI",
		"DejaVu Sans", "Noto Sans", "sans-serif",
	])
	base.font_weight = weight
	base.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	base.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	base.allow_system_fallback = true
	var fv := FontVariation.new()
	fv.base_font = base
	# 斜切：字形空间的 y 轴（屏幕上是「向下」）往左偏，字的上半部分就往右倒。
	fv.variation_transform = Transform2D(Vector2(1, 0), Vector2(slant, 1), Vector2.ZERO)
	fv.variation_embolden = embolden
	_display_cache[key] = fv
	return fv

static func font(weight: int = 500, italic: bool = false) -> Font:
	var key := "%d_%s" % [weight, str(italic)]
	if _font_cache.has(key):
		return _font_cache[key]
	var f := SystemFont.new()
	f.font_names = PackedStringArray([
		"Microsoft YaHei UI", "Microsoft YaHei", "PingFang SC", "Noto Sans CJK SC",
		"Source Han Sans SC", "SimHei", "Segoe UI", "Arial", "sans-serif",
	])
	f.font_weight = weight
	f.font_italic = italic
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	f.allow_system_fallback = true
	_font_cache[key] = f
	return f

static func flat_box(bg: Color, border: Color, border_w: int = 1, radius: int = 10, pad: Vector4 = Vector4(16, 12, 16, 12)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad.x
	sb.content_margin_top = pad.y
	sb.content_margin_right = pad.z
	sb.content_margin_bottom = pad.w
	sb.anti_aliasing = true
	return sb

static func make_label(text: String, size: int, color: Color = C_TEXT, weight: int = 500, italic: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(weight, italic))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

static func thick_line(color: Color, height: int = 2) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.custom_minimum_size = Vector2(0, height)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

static func vline(color: Color, width: int = 2) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.custom_minimum_size = Vector2(width, 0)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

static func hbox(sep: int = 8) -> HBoxContainer:
	var b := HBoxContainer.new()
	b.add_theme_constant_override("separation", sep)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b

static func vbox(sep: int = 8) -> VBoxContainer:
	var b := VBoxContainer.new()
	b.add_theme_constant_override("separation", sep)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b

static func spacer(expand_h: bool = true, expand_v: bool = false, min_size: Vector2 = Vector2.ZERO) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.custom_minimum_size = min_size
	if expand_h:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if expand_v:
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return c

static func apply_button_style(b: Button, normal: StyleBoxFlat, hover: StyleBoxFlat, pressed: StyleBoxFlat, focus: StyleBoxFlat = null) -> void:
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("disabled", normal)
	b.add_theme_stylebox_override("focus", focus if focus != null else pressed)
	# Kill default button text padding noise; we usually place custom content.
	b.add_theme_color_override("font_color", C_TEXT)
	b.add_theme_color_override("font_hover_color", C_TEXT)
	b.add_theme_color_override("font_pressed_color", C_ON_ACCENT)
	b.add_theme_color_override("font_focus_color", C_TEXT)
