class_name Minimap
extends Control
## Race-style circular minimap: the road around the car, always heading up.
##
## The road network comes from `generated/minimap/<track>.json` — the centerline
## of the track, extracted offline by `tools/extract_minimap.mjs` (rasterise
## the road sheets, thin them down to their medial axis, measure the width).
## It is drawn as a vector ribbon, so it stays sharp at any zoom and costs a
## few kilobytes per track instead of a texture.
##
## The circle is cut out with a shader (scripts/ui/minimap_mask.gdshader):
## it masks on the item's own pixel position (VERTEX), not on UV — UV means
## different things for different draw calls, VERTEX is always the position
## inside the control.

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

const MASK_SHADER := preload("res://scripts/ui/minimap_mask.gdshader")

## One chain of the road network. Every point is (x, z, half width in metres).
var chains: Array[PackedVector3Array] = []
## Bounding box of every chain (xmin, zmin, xmax, zmax), for a cheap cull.
var _bounds: Array[Rect2] = []
var track_id := ""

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
## shows the car on an empty map (the skidpad has no road layout to speak of).
func setup(p_track_id: String) -> void:
	track_id = p_track_id
	chains.clear()
	_bounds.clear()
	_has_car = false
	var path := "res://generated/minimap/%s.json" % p_track_id
	if not FileAccess.file_exists(path):
		push_warning("Minimap: no road data for %s" % p_track_id)
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	for chain in parsed.get("chains", []):
		var raw: Array = chain.get("pts", [])
		if raw.size() < 2:
			continue
		var pts := PackedVector3Array()
		for p in raw:
			pts.append(Vector3(float(p[0]), float(p[1]), float(p[2])))
		chains.append(pts)
		var b := Rect2(pts[0].x, pts[0].y, 0.0, 0.0)
		for i in range(1, pts.size()):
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

# ---------------------------------------------------------------- draw

func _draw() -> void:
	var c := size * 0.5
	draw_circle(c, MAP_RADIUS, MAP_BG)
	if _has_car:
		_draw_roads(c)
		_draw_player(c)
		_draw_north(c)
	draw_arc(c, MAP_RADIUS - 1.5, 0.0, TAU, 72, MAP_RING, 3.0, true)

## The road: a light ribbon on a darker shoulder.
##
## Both passes go over the whole network before the next one starts: a shoulder
## drawn after a road surface would cut a dark line across the surface at every
## junction, and that reads as "something blocks the road".
func _draw_roads(c: Vector2) -> void:
	var cull := MAP_RANGE * 0.5 + MAP_CULL_MARGIN
	for pass_index in 2:
		var col := MAP_ROAD_EDGE if pass_index == 0 else MAP_ROAD
		var extra := MAP_SHOULDER if pass_index == 0 else 0.0
		for i in chains.size():
			var chain := chains[i]
			if i < _bounds.size() and not _bounds[i].grow(cull).has_point(_center):
				continue
			_draw_chain(c, chain, col, extra)

func _draw_chain(c: Vector2, chain: PackedVector3Array, col: Color, extra: float) -> void:
	var n := chain.size()
	if n < 2:
		return
	var cull := MAP_RANGE * 0.5 + MAP_CULL_MARGIN
	var proj := PackedVector2Array()
	var half := PackedFloat32Array()
	for i in n:
		var p := chain[i]
		proj.append(c + map_project(Vector2(p.x, p.y), _center, _yaw, _scale))
		# real width -> pixels, but clamped: see MAP_ROAD_MAX_HALF
		half.append(clampf(p.z * _scale, MAP_ROAD_MIN_HALF, MAP_ROAD_MAX_HALF))
	for i in range(1, n):
		# skip the pieces that are out of sight: the network is the whole
		# track, only the part around the car is worth drawing
		var a := chain[i - 1]
		var b := chain[i]
		if Vector2(a.x, a.y).distance_to(_center) > cull and Vector2(b.x, b.y).distance_to(_center) > cull:
			continue
		var hw := (half[i - 1] + half[i]) * 0.5
		if hw < 0.6:
			hw = 0.6
		_draw_ribbon(proj[i - 1], proj[i], hw + extra, col)

## One segment of the road ribbon.
##
## The corners are pushed half a pixel past the segment ends so that two
## neighbouring segments overlap: otherwise the antialiased edges leave a
## hairline seam between them.
func _draw_ribbon(a: Vector2, b: Vector2, hw: float, col: Color) -> void:
	var dir := b - a
	var l := dir.length()
	if l < 0.001:
		return
	dir /= l
	var nrm := Vector2(-dir.y, dir.x)
	var ext := dir * 0.5
	var quad := PackedVector2Array([
		a - ext - nrm * hw,
		a - ext + nrm * hw,
		b + ext + nrm * hw,
		b + ext - nrm * hw,
	])
	draw_colored_polygon(quad, col)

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
