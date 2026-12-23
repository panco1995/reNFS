class_name EditorOverlay
extends Control
## 3D 视口上的 2D 标记层：控制点的圆点。
##
## 控制点本身是 3D 的东西，但「看得见、点得到」是 2D 的事。
## 用 3D 的球去表示有个死结：球要是世界恒定大小，远看整条赛道时
## 就小到一个像素都不到；要按屏幕恒定大小缩放，近看时球又会大到
## 把相邻的控制点连成一条带子（158 个点平均 25 m 一个，58 m 的球
## 直接糊成一条）。
##
## 所以圆点画在 2D 层上：位置每帧从 3D 投影过来，尺寸恒定 5 px，
## 远看近看都一样清楚，点哪就是哪。

var points: Array = []       ## 屏幕坐标（Vector2）
var selected := -1
var hovered := -1
var dot_color := Color("d4ff3f")
var show_dots := true


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _draw() -> void:
	if not show_dots:
		return
	for i in points.size():
		var p: Vector2 = points[i]
		# 在视口外面（相机转到背面去了）的点不画
		if p.x < -40.0 or p.y < -40.0:
			continue
		var r := 5.0
		var c := dot_color
		if i == selected:
			r = 7.5
			c = Color("ffffff")
		elif i == hovered:
			r = 6.0
		draw_circle(p, r + 1.5, Color(0.03, 0.05, 0.07, 0.7))
		draw_circle(p, r, c)
