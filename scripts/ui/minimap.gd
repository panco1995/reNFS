class_name Minimap
extends Control
## Race-style circular minimap: the road around the car, always heading up.
##
## The road network comes from MapAsset.chains(): the centreline of the model
## map's `<id>.route.json`.  It is drawn as a vector ribbon, so it stays sharp
## at any zoom and costs a few kilobytes per map instead of a texture.
##
## The circle is cut out with a shader (scripts/ui/minimap_mask.gdshader):
## it masks on the item's own pixel position (VERTEX), not on UV — UV means
## different things for different draw calls, VERTEX is always the position
## inside the control.
##
## The road is one continuous polygon per visible run (not one quad per
## segment) with miter joins, and its two long edges are feathered with an
## antialiased polyline: at 2 m sampling the ribbon reads as a single smooth
## curve even when the screenshot is zoomed in.  The closed lap from
## MapAsset.chains now repeats the start point at the tail, so the band wraps
## across the start/finish line without a notch.

const MAP_PANEL := 208.0           ## circular panel diameter (px)
const MAP_RADIUS := MAP_PANEL * 0.5
const MAP_RANGE := 150.0           ## metres the panel spans
const MAP_LOOK_AHEAD := 25.0       ## metres the view centre sits ahead of the car
const MAP_SHOULDER := 2.0          ## px of darker shoulder drawn around the road
const MAP_CULL_MARGIN := 34.0      ## metres of margin around the visible circle (cull only)
## The road is drawn at a fixed pixel size, not at its real width: a 44 m
## motorway would swallow a third of the panel and hide the bends. The real
## width only decides how wide the road is *relative* to the other roads.
const MAP_ROAD_MAX_HALF := 6.0     ## px
const MAP_ROAD_MIN_HALF := 2.0     ## px

const MAP_BG := Color(0.035, 0.04, 0.05, 0.82)
const MAP_RING := Color(0.55, 0.56, 0.60)
const MAP_ROAD_EDGE := Color(0.16, 0.17, 0.19)
const MAP_ROAD := Color(0.82, 0.84, 0.87)

## 下一个检查点：蓝色菱形（跟门架的蓝色细边同色系）；终点：黑白方格旗 +
## 红色细边（跟起终点门架一致）。
const GATE_CP_COLOR := Color(0.34, 0.60, 1.0)
const GATE_FINISH_RED := Color(0.82, 0.20, 0.16)
const GATE_FINISH_WHITE := Color(0.95, 0.96, 0.98)
const GATE_FINISH_BLACK := Color(0.07, 0.08, 0.10)
const GATE_BACKDROP := Color(0.05, 0.07, 0.10, 0.92)
## 越出小地图范围的标记贴在圈内这个半径上（px，留出圆环和箭头的位置）。
const GATE_RIM_RADIUS := MAP_RADIUS - 17.0

const MASK_SHADER := preload("res://scripts/ui/minimap_mask.gdshader")

## One chain of the road network. Every point is (x, z, half width in metres).
var chains: Array[PackedVector3Array] = []
## Bounding box of every chain (xmin, zmin, xmax, zmax), for a cheap cull.
var _bounds: Array[Rect2] = []
## Cumulative chord length per point of each chain (m), same layout as `chains`.
var _chain_s: Array[PackedFloat32Array] = []
## Whether each chain repeats its first point at the tail (closed lap).
var _chain_closed: Array[bool] = []
var track_id := ""

## 通用标记门（起终点 index 0 + 检查点 1..N），来自 MapAsset.gate_specs。
var _gates: Array = []
var _total_s := 0.0
var _route_length := 0.0
var _car_s := 0.0

var _yaw := 0.0
var _center := Vector2.ZERO
var _scale := 1.0
var _car_xz := Vector2.ZERO
var _has_car := false
var _font: Font

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = RenfsUI.font(700, false)
	var mat := ShaderMaterial.new()
	mat.shader = MASK_SHADER
	material = mat
	resized.connect(_sync_mask)
	_sync_mask()

## The circular mask works on the control's own pixels, so it has to follow
## the panel's size.
func _sync_mask() -> void:
	if material == null:
		return
	material.set_shader_parameter("radius", MAP_RADIUS + 2.0)
	material.set_shader_parameter("center_px", size * 0.5)

# ---------------------------------------------------------------- data

## Load the road network of a track. Missing data is not fatal: the panel then
## shows the car on an empty map.
func setup(p_track_id: String) -> void:
	track_id = p_track_id
	chains.clear()
	_bounds.clear()
	_chain_s.clear()
	_chain_closed.clear()
	_gates = []
	_has_car = false
	_total_s = 0.0
	_route_length = 0.0
	_car_s = 0.0
	chains = MapAsset.chains(p_track_id)
	_gates = MapAsset.gate_specs(p_track_id)
	_route_length = MapAsset.length(p_track_id)
	if chains.is_empty():
		push_warning("Minimap: no road data for %s" % p_track_id)
		return
	var track_closed := MapAsset.is_closed(p_track_id)
	for ci in chains.size():
		var pts: PackedVector3Array = chains[ci]
		var n := pts.size()
		if n < 2:
			continue
		var cum := PackedFloat32Array()
		cum.resize(n)
		cum[0] = 0.0
		for i in range(1, n):
			cum[i] = cum[i - 1] + Vector2(pts[i].x - pts[i - 1].x,
				pts[i].y - pts[i - 1].y).length()
		_chain_s.append(cum)
		var closed := track_closed and Vector2(pts[n - 1].x - pts[0].x,
			pts[n - 1].y - pts[0].y).length() < 0.05
		_chain_closed.append(closed)
		if ci == 0:
			_total_s = cum[n - 1]
		var b := Rect2(pts[0].x, pts[0].y, 0.0, 0.0)
		for i in range(1, n):
			b = b.expand(Vector2(pts[i].x, pts[i].y))
		_bounds.append(b)

# ---------------------------------------------------------------- view

## Point the map at the car. `yaw` is the Godot yaw of the car body.
func set_car(x: float, z: float, yaw: float) -> void:
	_car_xz = Vector2(x, z)
	_yaw = yaw
	_has_car = true
	_center = _car_xz + Vector2(-sin(yaw), -cos(yaw)) * MAP_LOOK_AHEAD
	_scale = MAP_PANEL / MAP_RANGE
	_car_s = progress_at(x, z)

## World (x, z) -> map pixels relative to the panel centre, car heading up.
##
## The map turns with the car: the world is rotated by the car's yaw so that
## the driving direction lands on the top of the panel.
##   heading = (-sin yaw, -cos yaw)  (the car's nose, -Z rotated by yaw)
##   rotated by yaw it becomes (0, -1) = straight up the screen.
static func map_project(p: Vector2, center: Vector2, yaw: float, k: float) -> Vector2:
	var d := p - center
	var c := cos(yaw)
	var s := sin(yaw)
	return Vector2((d.x * c - d.y * s) * k, (d.x * s + d.y * c) * k)

## Heading of the car body in radians (the nose points along -Z).
static func yaw_of(basis: Basis) -> float:
	return atan2(basis.z.x, basis.z.z)

# ---------------------------------------------------------------- route queries

## 车在 route.json 中心线上的里程（m，0..一圈长度）。没有路网时返回 0。
##
## 先找最近的采样点，再在它前后几段上做精确投影；采样步长 2 m，最近段不会
## 离最近采样点太远。这里只用来判断「下一个检查点」和终点，不参与过线判定
## （过线归 session 的 Area3D 门）。
func progress_at(x: float, z: float) -> float:
	if chains.is_empty():
		return 0.0
	var p := Vector2(x, z)
	var best_d2 := INF
	var best_s := 0.0
	for ci in chains.size():
		var pts: PackedVector3Array = chains[ci]
		var n := pts.size()
		if n < 2 or ci >= _chain_s.size():
			continue
		var cum: PackedFloat32Array = _chain_s[ci]
		var near := 0
		var near_d2 := INF
		for i in n:
			var d2 := Vector2(pts[i].x - p.x, pts[i].y - p.y).length_squared()
			if d2 < near_d2:
				near_d2 = d2
				near = i
		# 在最近点前后几段上精确投影到线段
		var lo := maxi(near - 3, 0)
		var hi := mini(near + 3, n - 2)
		for i in range(lo, hi + 1):
			var a := Vector2(pts[i].x, pts[i].y)
			var b := Vector2(pts[i + 1].x, pts[i + 1].y)
			var ab := b - a
			var l2 := ab.length_squared()
			var t := 0.0
			if l2 > 1e-9:
				t = clampf((p - a).dot(ab) / l2, 0.0, 1.0)
			var q := a + ab * t
			var d2 := p.distance_squared_to(q)
			if d2 < best_d2:
				best_d2 = d2
				best_s = cum[i] + (cum[i + 1] - cum[i]) * t
	if _total_s > 0.0 and _route_length > 0.0:
		return best_s * (_route_length / _total_s)
	return best_s

## 下一个检查点的通用标记门：按当前里程找后面最近的 checkpoint；跑过本圈
## 最后一个检查点后回到第一个检查点（下一圈的）。没有检查点数据返回空字典。
func next_checkpoint(route_s: float) -> Dictionary:
	var first := {}
	var next := {}
	var next_s := INF
	for g in _gates:
		if str(g.get("kind", "")) != "checkpoint":
			continue
		var s := float(g.get("s", 0.0))
		if first.is_empty() or s < float(first.get("s", 0.0)):
			first = g
		if s > route_s + 1.0 and s < next_s:
			next = g
			next_s = s
	return next if not next.is_empty() else first

## 起终点门（index 0，kind="start"）；没有数据返回空字典。
func finish_gate() -> Dictionary:
	for g in _gates:
		if str(g.get("kind", "")) == "start":
			return g
	return {}

# ---------------------------------------------------------------- draw

func _draw() -> void:
	var c := size * 0.5
	draw_circle(c, MAP_RADIUS, MAP_BG)
	if _has_car:
		_draw_roads(c)
		_draw_north(c)
		_draw_gates(c)
		_draw_player(c)
	draw_arc(c, MAP_RADIUS - 1.5, 0.0, TAU, 72, MAP_RING, 3.0, true)

## The road: one continuous light ribbon on a darker shoulder.
##
## Both passes go over the whole network before the next one starts: a shoulder
## drawn after a road surface would cut a dark line across the surface at every
## junction, and that reads as "something blocks the road".
func _draw_roads(c: Vector2) -> void:
	if chains.is_empty():
		return
	var cull_m := MAP_RANGE * 0.5 + MAP_CULL_MARGIN
	var cull_px := cull_m * _scale
	var cull2 := cull_px * cull_px
	for ci in chains.size():
		var chain: PackedVector3Array = chains[ci]
		var n := chain.size()
		if n < 2:
			continue
		if ci < _bounds.size() and not _bounds[ci].grow(cull_m).has_point(_center):
			continue
		var closed := ci < _chain_closed.size() and _chain_closed[ci]
		var m := n - 1 if closed else n
		if m < 2:
			continue
		var proj := PackedVector2Array()
		proj.resize(n)
		var half := PackedFloat32Array()
		half.resize(n)
		var near := PackedByteArray()
		near.resize(n)
		for i in n:
			var p := chain[i]
			var sp := map_project(Vector2(p.x, p.y), _center, _yaw, _scale)
			proj[i] = c + sp
			# real width -> pixels, but clamped: see MAP_ROAD_MAX_HALF
			half[i] = clampf(p.z * _scale, MAP_ROAD_MIN_HALF, MAP_ROAD_MAX_HALF)
			near[i] = 1 if sp.length_squared() <= cull2 else 0
		var runs := _visible_runs(near, m, closed)
		if runs.is_empty():
			continue
		for pass_index in 2:
			var col := MAP_ROAD_EDGE if pass_index == 0 else MAP_ROAD
			var extra := MAP_SHOULDER if pass_index == 0 else 0.0
			for run in runs:
				_draw_ribbon_run(proj, half, run, extra, col)

## 可见的连续段（点索引列表）。
##
## 闭环且一段都藏不住时整圈算一段；否则从一段藏着的地方切开，绕一圈收集，
## 这样跨起跑线（链首尾相接处）的可见路段仍是一整段，不会在那里断成两截。
func _visible_runs(near: PackedByteArray, m: int, closed: bool) -> Array:
	var runs: Array = []
	if m < 1:
		return runs
	if closed:
		var hidden := -1
		for i in m:
			var j := (i + 1) % m
			if near[i] == 0 and near[j] == 0:
				hidden = i
				break
		if hidden < 0:
			var all_run := PackedInt32Array()
			all_run.resize(m)
			for i in m:
				all_run[i] = i
			runs.append(all_run)
			return runs
		var cur := PackedInt32Array()
		for k in range(1, m):
			var i := (hidden + k) % m
			var j := (i + 1) % m
			if near[i] == 1 or near[j] == 1:
				if cur.is_empty():
					cur.append(i)
				cur.append(j)
			else:
				if cur.size() >= 2:
					runs.append(cur)
				cur = PackedInt32Array()
		if cur.size() >= 2:
			runs.append(cur)
		return runs
	var cur2 := PackedInt32Array()
	for i in range(near.size() - 1):
		if near[i] == 1 or near[i + 1] == 1:
			if cur2.is_empty():
				cur2.append(i)
			cur2.append(i + 1)
		else:
			if cur2.size() >= 2:
				runs.append(cur2)
			cur2 = PackedInt32Array()
	if cur2.size() >= 2:
		runs.append(cur2)
	return runs

## 一段路带：按斜接（miter）把相邻线段接成**一个**多边形，再给两条长边描一条
## 同色抗锯齿线羽化边缘。旧写法每段画一个四边形、无抗锯齿，放大后既有一格一
## 格的台阶，接缝处也会漏出细缝。
func _draw_ribbon_run(proj: PackedVector2Array, half: PackedFloat32Array,
		run: PackedInt32Array, extra: float, col: Color) -> void:
	var k := run.size()
	if k < 2:
		return
	var pts := PackedVector2Array()
	pts.resize(k)
	var widths := PackedFloat32Array()
	widths.resize(k)
	for j in k:
		var idx := run[j]
		pts[j] = proj[idx]
		widths[j] = maxf(half[idx] + extra, 0.6)
	var left := PackedVector2Array()
	left.resize(k)
	var right := PackedVector2Array()
	right.resize(k)
	for j in k:
		var p := pts[j]
		var hw := widths[j]
		if j == 0:
			var d := pts[1] - p
			if d.length_squared() < 1e-10:
				d = Vector2(1.0, 0.0)
			var n := Vector2(-d.y, d.x).normalized()
			left[j] = p + n * hw
			right[j] = p - n * hw
		elif j == k - 1:
			var d := p - pts[j - 1]
			if d.length_squared() < 1e-10:
				d = Vector2(1.0, 0.0)
			var n := Vector2(-d.y, d.x).normalized()
			left[j] = p + n * hw
			right[j] = p - n * hw
		else:
			var d1 := pts[j] - pts[j - 1]
			var d2 := pts[j + 1] - pts[j]
			if d1.length_squared() < 1e-10:
				d1 = d2
			if d2.length_squared() < 1e-10:
				d2 = d1
			if d1.length_squared() < 1e-10:
				left[j] = left[j - 1]
				right[j] = right[j - 1]
				continue
			d1 = d1.normalized()
			d2 = d2.normalized()
			var n1 := Vector2(-d1.y, d1.x)
			var n2 := Vector2(-d2.y, d2.x)
			var sum := n1 + n2
			var nrm := n1
			var scale := 1.0
			if sum.length_squared() > 1e-8:
				nrm = sum.normalized()
				# 斜接拉长限制：急弯处不出现长尖刺
				scale = 1.0 / maxf(nrm.dot(n1), 0.4)
			var off := nrm * (hw * scale)
			left[j] = p + off
			right[j] = p - off
	var poly := PackedVector2Array()
	poly.resize(k * 2)
	for j in k:
		poly[j] = left[j]
		poly[k * 2 - 1 - j] = right[j]
	draw_colored_polygon(poly, col)
	# 抗锯齿羽化：两条长边各描一条同色细线（多边形本身没有抗锯齿）
	draw_polyline(left, col, 1.1, true)
	draw_polyline(right, col, 1.1, true)

## 下一个检查点 + 终点标记。
##
## 两个标记都画：下一个检查点（蓝色菱形）和终点（黑白方格旗）。目标不在小地图
## 范围里时贴到圈内边缘、并带一个向外的小箭头指方向 —— 否则跑长直道时标记
## 会整段消失，根本不知道下一个点在左还是右。
func _draw_gates(c: Vector2) -> void:
	if _gates.is_empty():
		return
	var car_p := c + map_project(_car_xz, _center, _yaw, _scale)
	var fin := finish_gate()
	if not fin.is_empty():
		_draw_gate_marker(c, car_p, fin, false)
	var cp := next_checkpoint(_car_s)
	if not cp.is_empty():
		_draw_gate_marker(c, car_p, cp, true)

func _draw_gate_marker(c: Vector2, car_p: Vector2, gate: Dictionary, is_checkpoint: bool) -> void:
	var pos: Vector3 = gate.get("position", Vector3.ZERO)
	var p := c + map_project(Vector2(pos.x, pos.z), _center, _yaw, _scale)
	# 门就在车底下（起跑线上 / 刚过线）时不画：否则标记整个压在车标下面，
	# 起跑时只看得到一圈红边和黑白格，反而像车标破了。
	if p.distance_to(car_p) < 15.0:
		return
	var d := p - c
	var dist := d.length()
	var dir := Vector2.ZERO
	if dist > GATE_RIM_RADIUS and dist > 0.001:
		dir = d / dist
		p = c + dir * GATE_RIM_RADIUS
	if is_checkpoint:
		_draw_checkpoint_icon(p, dir)
	else:
		_draw_finish_icon(p, dir)

func _draw_checkpoint_icon(p: Vector2, dir: Vector2) -> void:
	if dir != Vector2.ZERO:
		_draw_edge_pointer(p, dir, GATE_CP_COLOR)
	var r := 7.4
	draw_circle(p, r + 2.4, GATE_BACKDROP)
	var diamond := PackedVector2Array([
		p + Vector2(0.0, -r),
		p + Vector2(r, 0.0),
		p + Vector2(0.0, r),
		p + Vector2(-r, 0.0),
	])
	draw_colored_polygon(diamond, GATE_CP_COLOR)
	draw_polyline(PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]]),
		Color(1, 1, 1, 0.95), 1.5, true)
	draw_circle(p, 2.1, Color(1, 1, 1, 0.92))

func _draw_finish_icon(p: Vector2, dir: Vector2) -> void:
	if dir != Vector2.ZERO:
		_draw_edge_pointer(p, dir, GATE_FINISH_RED)
	var s := 14.0
	var half := s * 0.5
	var box := Rect2(p - Vector2(half, half), Vector2(s, s))
	draw_rect(box.grow(2.0), GATE_BACKDROP)
	draw_rect(box, GATE_FINISH_WHITE)
	# 2×2 黑白方格（左上 / 右下为黑）
	draw_rect(Rect2(box.position, Vector2(half, half)), GATE_FINISH_BLACK)
	draw_rect(Rect2(p, Vector2(half, half)), GATE_FINISH_BLACK)
	draw_polyline(_rect_loop(box), GATE_FINISH_RED, 1.6, true)

## 标记贴边时，在它外侧画一个小三角指向目标方向（圈边以内）。
func _draw_edge_pointer(p: Vector2, dir: Vector2, col: Color) -> void:
	var base := p + dir * 5.0
	var tip := p + dir * 14.0
	var side := Vector2(-dir.y, dir.x) * 4.0
	draw_colored_polygon(PackedVector2Array([tip, base + side, base - side]), col)

func _rect_loop(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([
		r.position,
		Vector2(r.end.x, r.position.y),
		r.end,
		Vector2(r.position.x, r.end.y),
		r.position,
	])

## The car: an arrow pointing up, because the map is heading up.
func _draw_player(c: Vector2) -> void:
	var p := c + map_project(_car_xz, _center, _yaw, _scale)
	var tri := PackedVector2Array([
		p + Vector2(0.0, -12.0),
		p + Vector2(8.5, 6.0),
		p + Vector2(0.0, 2.0),
		p + Vector2(-8.5, 6.0),
	])
	draw_colored_polygon(tri, RenfsUI.C_ACCENT)
	draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[3], tri[0]]),
		Color(1, 1, 1, 0.92), 1.8, true)

## North badge: the map turns with the car, so "N" slides along the rim and
## shows how far the car has turned.
func _draw_north(c: Vector2) -> void:
	var d := Vector2(sin(_yaw), -cos(_yaw))
	var p := c + d * (MAP_RADIUS - 13.0)
	draw_circle(p, 11.0, Color(0.09, 0.09, 0.11, 0.92))
	draw_arc(p, 11.0, 0.0, TAU, 20, MAP_RING, 1.5, true)
	if _font != null:
		draw_string(_font, p - Vector2(8, 6), "N", HORIZONTAL_ALIGNMENT_CENTER, 16, 13,
			Color(1, 1, 1, 0.92))
