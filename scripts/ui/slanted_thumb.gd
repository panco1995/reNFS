class_name SlantedThumb
extends Button
## 斜切缩略图框 —— 设计稿里左侧那列缩略图的画法。
##
## 图片本身是斜着画进平行四边形里的（不是「正图 + 斜边框」），所以选中时
## 框和图是一块整体。选中态的框是电光蓝并发光，普通态是细银边。
##
## 斜切量按高度给（SLANT_RATIO × 高）。菜单系统统一改成直角了，这里是 0 ——
## 斜切量归零后整套绘制逻辑自动退化成矩形（skew 变换变成单位矩阵）。
const SLANT_RATIO := 0.0

const BORDER_IDLE := Color("9aa4b2")
const BORDER_SELECTED := Color("63a8ff")
const GLOW := Color("2f7dff")
const BACKDROP := Color("070b12")

var _tex: Texture2D
var _selected := false
var _tex_size := Vector2.ZERO
var _slant := 0.0
## 斜切比例（按高度）。列表里的小图斜得多一点好看，大预览要收着点。
var slant_ratio := SLANT_RATIO
## 大图预览用：只画不点（别让鼠标在预览图上变成手型）。
var interactive := true
## 按图片的实际内容裁剪（渲染图四周有一圈透明边，裁掉才填满框）。
var fit_content := true
## 按目标框的宽高比**居中裁切**（cover）而不是拉伸填满。实机截图是 16:9，
## 列表框和大预览框都比它扁——不裁的话图会被横向拉胖。
var cover := false
## 内容裁剪框（fit_content 时有效）
var _src_rect := Rect2()


func _init() -> void:
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	clip_contents = false
	for sb in ["normal", "hover", "pressed", "focus", "disabled"]:
		add_theme_stylebox_override(sb, StyleBoxEmpty.new())


## 设好图和尺寸。w/h 是**图**的尺寸，控件本身还要多出一个斜切的宽度。
func setup(tex: Texture2D, w: float, h: float) -> void:
	_tex = tex
	_tex_size = Vector2(w, h)
	_slant = h * slant_ratio
	_src_rect = _content_rect(tex)
	custom_minimum_size = Vector2(w + _slant, h)
	size = custom_minimum_size
	if interactive:
		focus_mode = Control.FOCUS_ALL
	else:
		focus_mode = Control.FOCUS_NONE
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()


## 图片里真正有内容的矩形（渲染图四周有一圈透明边）。
##
## 不裁的话，900×520 的车模渲染图缩到小框里，车只占中间一小块 —— 框看着空，
## 车却小得看不清。裁到内容再填满框才像设计稿那样「图撑满框」。
func _content_rect(tex: Texture2D) -> Rect2:
	if not fit_content or tex == null:
		return Rect2(Vector2.ZERO, _tex_size)
	var img := tex.get_image()
	if img == null:
		return Rect2(Vector2.ZERO, _tex_size)
	if img.is_compressed():
		if img.decompress() != OK:
			return Rect2(Vector2.ZERO, _tex_size)
	var used := img.get_used_rect()
	if used.size.x <= 0 or used.size.y <= 0:
		return Rect2(Vector2.ZERO, _tex_size)
	return Rect2(used)


func set_selected(on: bool) -> void:
	if _selected == on:
		return
	_selected = on
	queue_redraw()


func _draw() -> void:
	var w := _tex_size.x
	var h := _tex_size.y
	if _tex == null or w <= 0.0 or h <= 0.0:
		return
	var slant := _slant

	# 平行四边形：上边比下边往右偏 slant。
	#   贴图空间 (0,0) → (slant,0)，(w,0) → (w+slant,0)，(0,h) → (0,h)
	# 所以线性部分是 x' = x - (slant/h)·y，平移是 (slant, 0)。
	var skew := Transform2D(Vector2(1, 0), Vector2(-slant / h, 1), Vector2(slant, 0))

	# 底：先铺一块深色，图片是透明背景的渲染图，不铺底会露出后面的背景
	draw_set_transform_matrix(skew)
	draw_rect(Rect2(Vector2.ZERO, _tex_size), BACKDROP)
	draw_texture_rect_region(_tex, Rect2(Vector2.ZERO, _tex_size), _draw_src_rect(), Color(1, 1, 1, 1))
	draw_set_transform_matrix(Transform2D.IDENTITY)

	# 框：上、右斜、下、左斜
	var border := BORDER_SELECTED if _selected else BORDER_IDLE
	var pts := PackedVector2Array([
		Vector2(slant, 0), Vector2(w + slant, 0), Vector2(w, h), Vector2(0, h),
	])
	# 选中态：先在框外描一圈淡蓝做辉光
	if _selected:
		for i in 4:
			var g := GLOW
			g.a = 0.10 + 0.05 * float(i)
			draw_polyline(_closed(pts), g, 5.0 + float(i) * 2.0, true)
	draw_polyline(_closed(pts), border, 2.0, true)


## 实际画出来的贴图区域：cover 打开时按框的宽高比从源矩形中间裁一块。
func _draw_src_rect() -> Rect2:
	if not cover or _tex == null:
		return _src_rect
	var src := _src_rect
	if src.size.x <= 0.0 or src.size.y <= 0.0 or _tex_size.x <= 0.0 or _tex_size.y <= 0.0:
		return src
	var box_aspect := _tex_size.x / _tex_size.y
	var src_aspect := src.size.x / src.size.y
	if absf(src_aspect - box_aspect) < 0.002:
		return src
	if src_aspect > box_aspect:
		var nw := src.size.y * box_aspect
		return Rect2(src.position.x + (src.size.x - nw) * 0.5, src.position.y, nw, src.size.y)
	var nh := src.size.x / box_aspect
	return Rect2(src.position.x, src.position.y + (src.size.y - nh) * 0.5, src.size.x, nh)


## 把折线首尾接上（draw_polyline 不自动闭合）。
func _closed(pts: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array(pts)
	out.append(pts[0])
	return out
