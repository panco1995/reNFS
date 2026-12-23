class_name EditorTimeline
extends Control
## 编辑器底部的时间轴：横轴是沿路线的弧长 s（米），上面是规则的区间。
##
## 区间可以拖两端改长度（from_s / to_s），点一下选中。
## 规则本身由外面的控制器解释（群系段 / 结构件 / 道具 / 特征各有各的字段）。

signal interval_selected(index: int)
signal interval_resized(index: int, s0: float, s1: float)
## 拖两端把手的那一刻发一次 —— 外面靠它判断「一次拖动」的开始，
## 好把整段拖动算成一步撤销（每帧都压快照的话，拖 1 秒就把撤销栈冲光）。
signal interval_drag_started(index: int)

const BAR_H := 22.0
const TOP := 26.0

var track_length := 100.0
## [{ s0, s1, color, label }]
var intervals: Array = []
var selected := -1

var _dragging := -1        ## 0 = 拖左端，1 = 拖右端，-1 = 不拖
var _drag_index := -1


func _ready() -> void:
	custom_minimum_size = Vector2(0, 74)
	mouse_filter = Control.MOUSE_FILTER_STOP


func set_track(length: float) -> void:
	track_length = maxf(length, 1.0)
	queue_redraw()


func set_intervals(list: Array) -> void:
	intervals = list
	queue_redraw()


func select(index: int) -> void:
	selected = index
	queue_redraw()


func _s_to_x(s: float) -> float:
	var w := size.x
	return clampf(s / track_length, 0.0, 1.0) * w


func _x_to_s(x: float) -> float:
	var w := maxf(size.x, 1.0)
	return clampf(x / w, 0.0, 1.0) * track_length


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("0b0f13"), true)
	# 底线 + 每 100 m 一根刻度
	draw_line(Vector2(0, size.y - 1), Vector2(size.x, size.y - 1), Color("26323c"), 1.0)
	var step := 100.0
	if track_length < 400.0:
		step = 50.0
	var s := 0.0
	while s <= track_length:
		var x := _s_to_x(s)
		draw_line(Vector2(x, size.y - 8), Vector2(x, size.y - 1), Color("3b4a56"), 1.0)
		if int(s) % int(step * 2) == 0:
			draw_string(ThemeDB.fallback_font, Vector2(x + 3, size.y - 10),
				"%d m" % int(s), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("5a6a75"))
		s += step
	# 区间条
	for i in intervals.size():
		var iv: Dictionary = intervals[i]
		var x0 := _s_to_x(float(iv.get("s0", 0.0)))
		var x1 := _s_to_x(float(iv.get("s1", 0.0)))
		var col: Color = iv.get("color", Color("d4ff3f"))
		var rect := Rect2(Vector2(x0, TOP), Vector2(maxf(x1 - x0, 2.0), BAR_H))
		draw_rect(rect, col, true)
		if i == selected:
			draw_rect(rect, Color("f2f5f4"), false, 2.0)
			# 两端的把手
			draw_rect(Rect2(rect.position - Vector2(3, 3), Vector2(6, BAR_H + 6)), Color("f2f5f4"), true)
			draw_rect(Rect2(rect.position + Vector2(rect.size.x - 3, -3), Vector2(6, BAR_H + 6)), Color("f2f5f4"), true)
		var label := str(iv.get("label", ""))
		if label != "" and rect.size.x > 30.0:
			draw_string(ThemeDB.fallback_font, rect.position + Vector2(4, 15), label,
				HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 6, 12, Color("0d1105"))


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_pick(mb.position)
			else:
				_dragging = -1
				_drag_index = -1
	elif event is InputEventMouseMotion and _dragging >= 0:
		var mm := event as InputEventMouseMotion
		var iv: Dictionary = intervals[_drag_index]
		var s := _x_to_s(mm.position.x)
		if _dragging == 0:
			s = minf(s, float(iv["s1"]) - 1.0)
			interval_resized.emit(_drag_index, maxf(s, 0.0), float(iv["s1"]))
		else:
			s = maxf(s, float(iv["s0"]) + 1.0)
			interval_resized.emit(_drag_index, float(iv["s0"]), minf(s, track_length))


func _pick(pos: Vector2) -> void:
	for i in intervals.size():
		var iv: Dictionary = intervals[i]
		var x0 := _s_to_x(float(iv.get("s0", 0.0)))
		var x1 := _s_to_x(float(iv.get("s1", 0.0)))
		if pos.x >= x0 - 3.0 and pos.x <= x1 + 3.0 and pos.y >= TOP - 4.0 and pos.y <= TOP + BAR_H + 4.0:
			selected = i
			interval_selected.emit(i)
			# 靠近两端 → 拖那一端
			if absf(pos.x - x0) < 6.0:
				_dragging = 0
				_drag_index = i
				interval_drag_started.emit(i)
			elif absf(pos.x - x1) < 6.0:
				_dragging = 1
				_drag_index = i
				interval_drag_started.emit(i)
			else:
				_dragging = -1
			queue_redraw()
			return
