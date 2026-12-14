extends Control
## Segmented RPM bar drawn with rects.

var ratio := 0.0
var segments := 30
var redline := 0.84

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(300, 14)

func set_ratio(v: float) -> void:
	var r := clampf(v, 0.0, 1.0)
	if absf(r - ratio) < 0.002:
		return
	ratio = r
	queue_redraw()

func _draw() -> void:
	var w := size.x
	var h := size.y
	var gap := 3.0
	var seg_w := (w - gap * float(segments - 1)) / float(segments)
	if seg_w <= 0.0:
		return
	for i in segments:
		var t := float(i) / float(segments - 1)
		var lit := t <= ratio
		var col: Color
		if t >= redline:
			col = Color("ff5c38") if lit else Color(0.24, 0.15, 0.13, 1.0)
		else:
			col = Color("d4ff3f") if lit else Color(0.15, 0.19, 0.23, 1.0)
		var x := float(i) * (seg_w + gap)
		draw_rect(Rect2(x, 0.0, seg_w, h), col)
