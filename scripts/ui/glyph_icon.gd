class_name GlyphIcon
extends Control
## 自绘的剪影图标（齿轮 / 喇叭 / 显示器 / 手柄 / 键盘）。
##
## 不用 emoji 字符：emoji 会渲染成彩色，跟 NFS 风格打架。
## 也不用字符本身：字体不一定有这些字形，缺了出豆腐块。
##
## 设置页的分类标签和暂停菜单的按键提示都用它，所以抽成共用类。

## 画哪种图标：gear / speaker / monitor / pad / keyboard / globe / factory。
var kind := "gear"
var color := Color("8fa6bd")


func _draw() -> void:
	var s := size
	var w := s.x
	var h := s.y
	if w <= 0.0 or h <= 0.0:
		return
	match kind:
		"gear":
			_draw_gear(w, h)
		"speaker":
			_draw_speaker(w, h)
		"monitor":
			_draw_monitor(w, h)
		"pad":
			_draw_pad(w, h)
		"keyboard":
			_draw_keyboard(w, h)
		"globe":
			_draw_globe(w, h)
		"factory":
			_draw_factory(w, h)


## 齿轮：外圈圆环 + 八个齿。
func _draw_gear(w: float, h: float) -> void:
	var c := Vector2(w * 0.5, h * 0.5)
	var r := minf(w, h) * 0.28
	draw_arc(c, r, 0.0, TAU, 24, color, maxf(2.0, w * 0.11), true)
	for i in 8:
		var a := TAU * float(i) / 8.0
		var dir := Vector2(cos(a), sin(a))
		var p0 := c + dir * (r * 0.92)
		var p1 := c + dir * (r * 1.42)
		draw_line(p0, p1, color, maxf(2.0, w * 0.13), true)


## 喇叭：梯形喇叭身 + 两道音波。
func _draw_speaker(w: float, h: float) -> void:
	var body := PackedVector2Array([
		Vector2(w * 0.12, h * 0.38), Vector2(w * 0.38, h * 0.38),
		Vector2(w * 0.62, h * 0.12), Vector2(w * 0.62, h * 0.88),
		Vector2(w * 0.38, h * 0.62), Vector2(w * 0.12, h * 0.62),
	])
	draw_colored_polygon(body, color)
	for i in 2:
		var r := w * (0.22 + 0.16 * float(i))
		draw_arc(Vector2(w * 0.64, h * 0.5), r, -0.9, 0.9, 10, color, maxf(1.5, w * 0.07), true)


## 显示器：屏幕 + 底座。
func _draw_monitor(w: float, h: float) -> void:
	draw_rect(Rect2(w * 0.10, h * 0.14, w * 0.80, h * 0.54), color)
	draw_rect(Rect2(w * 0.42, h * 0.68, w * 0.16, h * 0.14), color)
	draw_rect(Rect2(w * 0.24, h * 0.82, w * 0.52, h * 0.10), color)


## 手柄：圆角机身 + 十字键 + 两个按钮。
func _draw_pad(w: float, h: float) -> void:
	var body := PackedVector2Array([
		Vector2(w * 0.18, h * 0.30), Vector2(w * 0.82, h * 0.30),
		Vector2(w * 0.92, h * 0.58), Vector2(w * 0.74, h * 0.80),
		Vector2(w * 0.26, h * 0.80), Vector2(w * 0.08, h * 0.58),
	])
	draw_colored_polygon(body, color)
	draw_rect(Rect2(w * 0.22, h * 0.42, w * 0.18, h * 0.12), Color(0, 0, 0, 0.75))
	draw_rect(Rect2(w * 0.27, h * 0.37, w * 0.08, h * 0.22), Color(0, 0, 0, 0.75))
	draw_circle(Vector2(w * 0.70, h * 0.48), w * 0.07, Color(0, 0, 0, 0.75))
	draw_circle(Vector2(w * 0.60, h * 0.60), w * 0.07, Color(0, 0, 0, 0.75))


## 键盘：机身 + 两排键 + 空格键。
func _draw_keyboard(w: float, h: float) -> void:
	draw_rect(Rect2(w * 0.08, h * 0.26, w * 0.84, h * 0.48), color)
	var k := Color(0, 0, 0, 0.75)
	for r in 2:
		for c in 5:
			draw_rect(Rect2(w * (0.15 + float(c) * 0.145), h * (0.34 + float(r) * 0.15),
				w * 0.095, h * 0.10), k)
	draw_rect(Rect2(w * 0.30, h * 0.62, w * 0.40, h * 0.065), k)


## 地球：外圈 + 赤道 + 两条经线。
func _draw_globe(w: float, h: float) -> void:
	var c := Vector2(w * 0.5, h * 0.5)
	var r := minf(w, h) * 0.38
	var lw := maxf(1.8, w * 0.09)
	draw_arc(c, r, 0.0, TAU, 28, color, lw, true)
	draw_line(Vector2(c.x - r, c.y), Vector2(c.x + r, c.y), color, lw, true)
	# 经线：两条椭圆弧（用缩放矩阵画圆再压缩 x）。
	for k in 2:
		var rx := r * (0.5 if k == 0 else 0.95)
		var pts := PackedVector2Array()
		for i in 17:
			var a := TAU * float(i) / 16.0
			pts.append(Vector2(c.x + cos(a) * rx, c.y + sin(a) * r))
		draw_polyline(pts, color, lw, true)


## 工厂：锯齿形屋顶厂房 + 烟囱（「原厂配色」色块用的通用图标）。
func _draw_factory(w: float, h: float) -> void:
	var body := PackedVector2Array([
		Vector2(w * 0.08, h * 0.86), Vector2(w * 0.08, h * 0.54),
		Vector2(w * 0.24, h * 0.38), Vector2(w * 0.24, h * 0.54),
		Vector2(w * 0.40, h * 0.38), Vector2(w * 0.40, h * 0.54),
		Vector2(w * 0.56, h * 0.38), Vector2(w * 0.56, h * 0.86),
	])
	draw_colored_polygon(body, color)
	# 烟囱（略偏右，顶上加一圈烟囱帽）
	draw_rect(Rect2(w * 0.68, h * 0.26, w * 0.14, h * 0.60), color)
	draw_rect(Rect2(w * 0.65, h * 0.19, w * 0.20, h * 0.08), color)
