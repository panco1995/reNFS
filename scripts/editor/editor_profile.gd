class_name EditorProfile
extends Control
## 地形剖面的 2D 编辑器：横轴是离路缘的横向距离 out（米），纵轴是相对路面的
## 高度 dz（米，向下为负）。
##
## 每个坡折点是一个可拖的点；**右键**空白处加点；选中后按 Delete 删点。
## 坡折点是「这一段地面到那里为止有多远、多低」——所以点的顺序就是从路边到远处。

signal break_moved(index: int, out: float, dz: float)
## 加点时把坐标一起发出去 —— 只发序号的话，文档那边只能自己编一个
## 「相邻条目 + 1 m」的值，跟鼠标点的位置对不上。
signal break_added(index: int, out: float, dz: float)
signal break_removed(index: int)
signal break_selected(index: int)

const PAD := Vector2(38.0, 14.0)

## [{ out, dz, mat }]
var breaks: Array = []
var selected := -1
var profile_name := ""
var side := "left"

## 视口范围（out / dz）
var out_max := 220.0
var dz_min := -50.0
var dz_max := 20.0

var _dragging := -1


func _ready() -> void:
	custom_minimum_size = Vector2(0, 150)
	mouse_filter = Control.MOUSE_FILTER_STOP


func set_profile(name: String, p_side: String, list: Array, new_out_max: float, new_dz_min: float, new_dz_max: float) -> void:
	profile_name = name
	side = p_side
	breaks = list
	out_max = maxf(new_out_max, 10.0)
	dz_min = new_dz_min
	dz_max = new_dz_max
	# 刷新时保住选中项 —— 改了材质再刷新表格，不能把选中的坡折点丢了。
	if selected >= breaks.size():
		selected = -1
	queue_redraw()


func _out_to_x(out: float) -> float:
	return PAD.x + clampf(out / out_max, 0.0, 1.0) * (size.x - PAD.x - 10.0)


func _x_to_out(x: float) -> float:
	return clampf((x - PAD.x) / maxf(size.x - PAD.x - 10.0, 1.0), 0.0, 1.0) * out_max


func _dz_to_y(dz: float) -> float:
	var t := (dz - dz_min) / maxf(dz_max - dz_min, 0.001)
	return PAD.y + (1.0 - clampf(t, 0.0, 1.0)) * (size.y - PAD.y - 22.0)


func _y_to_dz(y: float) -> float:
	var t := 1.0 - clampf((y - PAD.y) / maxf(size.y - PAD.y - 22.0, 1.0), 0.0, 1.0)
	return dz_min + t * (dz_max - dz_min)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("0b0f13"), true)
	# 纵向刻度（高度 dz）和横向刻度（离路缘的距离 out）
	for i in range(1, 4):
		var t := float(i) / 4.0
		var y := _dz_to_y(dz_min + (dz_max - dz_min) * t)
		draw_line(Vector2(PAD.x, y), Vector2(size.x - 10.0, y), Color("141c22"), 1.0)
		draw_string(ThemeDB.fallback_font, Vector2(4, y + 3),
			"%.0f" % (dz_min + (dz_max - dz_min) * t),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("44525c"))
	for i in range(1, 5):
		var x := _out_to_x(out_max * float(i) / 4.0)
		draw_line(Vector2(x, PAD.y), Vector2(x, size.y - 22.0), Color("18222a"), 1.0)
		draw_string(ThemeDB.fallback_font, Vector2(x - 12, size.y - 8), "%d" % int(out_max * i / 4.0),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("5a6a75"))
	# 路面高度线（dz = 0）
	var y0 := _dz_to_y(0.0)
	draw_line(Vector2(PAD.x, y0), Vector2(size.x - 10.0, y0), Color("3b4a56"), 1.0)
	# 「路面」标在线的**下面** —— 上面是第一个坡折点的标签，
	# 第一个坡折点贴着路缘（out ≈ 2 m），两个标签会叠在一起。
	draw_string(ThemeDB.fallback_font, Vector2(4, y0 + 13), "路面", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("8d9ca6"))
	# 标题
	draw_string(ThemeDB.fallback_font, Vector2(6, 14),
		"地形剖面 %s · %s" % [profile_name, "左" if side == "left" else "右"],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("d4ff3f"))
	if breaks.is_empty():
		return
	# 折线
	var pts := PackedVector2Array()
	for b in breaks:
		var bd: Dictionary = b
		pts.append(Vector2(_out_to_x(float(bd["out"])), _dz_to_y(float(bd["dz"]))))
	draw_polyline(pts, Color("d4ff3f"), 2.0)
	# 点
	var last_label := Vector2(-999.0, -999.0)
	for i in pts.size():
		var p := pts[i]
		var r := 5.0 if i == selected else 4.0
		var col := Color("f2f5f4") if i == selected else Color("d4ff3f")
		draw_circle(p, r, col)
		var bd: Dictionary = breaks[i]
		# 标签挨太近就往下挪一行 —— 剖面的头两个坡折点常常只差一两米
		# （贴着路缘的 gravel 和 grass），叠在一起就认不出哪个是哪个。
		var lp := p + Vector2(7, -6)
		if lp.distance_to(last_label) < 34.0:
			lp = p + Vector2(7, 15)
		draw_string(ThemeDB.fallback_font, lp,
			"%s %d" % [str(bd.get("mat", "")), int(bd["out"])],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("8d9ca6"))
		last_label = lp


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				var hit := _pick(mb.position)
				if hit >= 0:
					selected = hit
					_dragging = hit
					break_selected.emit(hit)
					queue_redraw()
			else:
				_dragging = -1
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.double_click:
			pass
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			# 双击加点：右键在没有点的地方 → 插入一个坡折点
			if _pick(mb.position) < 0:
				var out := _x_to_out(mb.position.x)
				var dz := _y_to_dz(mb.position.y)
				var idx := _insert_at(out, dz)
				if idx >= 0:
					selected = idx
					break_added.emit(idx, out, dz)
					queue_redraw()
	elif event is InputEventMouseMotion and _dragging >= 0:
		var mm := event as InputEventMouseMotion
		var out := _x_to_out(mm.position.x)
		var dz := _y_to_dz(mm.position.y)
		if _dragging == 0:
			out = minf(out, float(breaks[1]["out"]) if breaks.size() > 1 else out)
		elif _dragging == breaks.size() - 1:
			out = maxf(out, float(breaks[_dragging - 1]["out"]) if _dragging > 0 else 0.0)
		break_moved.emit(_dragging, out, dz)


func _pick(pos: Vector2) -> int:
	for i in breaks.size():
		var bd: Dictionary = breaks[i]
		var p := Vector2(_out_to_x(float(bd["out"])), _dz_to_y(float(bd["dz"])))
		if p.distance_to(pos) < 10.0:
			return i
	return -1


## 插到最接近的位置（保持 out 递增）
func _insert_at(out: float, dz: float) -> int:
	var idx := breaks.size()
	for i in breaks.size():
		if out < float((breaks[i] as Dictionary)["out"]):
			idx = i
			break
	# 材质沿用参考点那条 —— 文档那边也是取参考点的材质，两边得一样，
	# 不然面板显示 grass、文件里写的是 gravel。
	var mat := "grass"
	if not breaks.is_empty():
		var ref: Dictionary = breaks[mini(idx, breaks.size() - 1)]
		mat = str(ref.get("mat", "grass"))
	breaks.insert(idx, {"out": out, "dz": dz, "mat": mat})
	return idx


## 删掉选中的点（第一个和最后一个不能删：剖面要从路边一直到远处）
func remove_selected() -> bool:
	if selected <= 0 or selected >= breaks.size() - 1:
		return false
	breaks.remove_at(selected)
	var idx := selected
	selected = -1
	break_removed.emit(idx)
	queue_redraw()
	return true
