class_name TrackStructures
extends RefCounted
## Builds the things that stand on the edge of the road.
##
## Now that is the guardrail: a W-beam swept along the edge of the road, with
## a post every few metres.  It is swept, not modelled — the cross-section is
## a polyline in the (lateral, height) plane, and it is dragged along the
## route.  That way it follows the road wherever the road goes, and a track
## does not need an artist to draw a guardrail for every corner.

## The cross-section of a W-beam: the corrugated face, in metres from the edge
## of the road (lateral) and above the road surface (height).
const BEAM := [
	Vector2(0.0, 0.42),
	Vector2(0.07, 0.53),
	Vector2(0.0, 0.66),
	Vector2(0.07, 0.78),
	Vector2(0.0, 0.88),
]

## How far apart the posts stand.
const POST_SPACING := 4.0

## The size of a post: thin, and tall enough to hold the beam.
const POST_SIZE := Vector3(0.09, 1.05, 0.09)

## How many samples of the route one chunk of guardrail covers.  The chunk is
## the unit the runtime drops: a piece of rail far from the player is not
## drawn (M6).
const CHUNK_SAMPLES := 25

## The collision of a guardrail: a box every few metres, instead of the
## triangles of the beam.
##
## A box is an **analytic** shape: the physics server answers a query about it
## without walking a triangle mesh, and a rail of triangles is a mesh of a few
## thousand thin quads that every ray of the car has to be tested against.  The
## box is as wide as the rail and as tall as the posts, so the car still stops
## where it used to.
const BOX_SPACING := 4.0
const BOX_THICKNESS := 0.14
const BOX_HEIGHT := 0.95


## Builds the structures of a track.
## Returns { meshes: Array[ArrayMesh], faces: PackedVector3Array,
##           boxes: Array } — `meshes` holds one mesh per chunk of the route,
## `faces` the triangles of all of them, and `boxes` the collision boxes
## ({ center, size, yaw }) that stand in for the rail.
##
## with_collision = false skips the collision boxes and the triangle list: the
## map editor only wants to *see* the rail, and the rail of a long track is a
## lot of triangles to gather up for nothing.
static func build(track: TrackData, with_collision: bool = true) -> Dictionary:
	if track == null:
		return {}
	var chunks := {}
	var boxes: Array = []
	for st in track.structures:
		var type := str(st.get("type", ""))
		if type == "guardrail":
			_guardrail(track, st, chunks, boxes, with_collision)
		elif type != "":
			push_warning("TrackStructures: 不认识的结构类型 \"%s\"" % type)
	var meshes: Array = []
	var faces := PackedVector3Array()
	var keys: Array = chunks.keys()
	keys.sort()
	for chunk_id in keys:
		var bucket: Dictionary = chunks[chunk_id]
		if bucket["indices"].is_empty():
			continue
		var built := _finish(bucket)
		meshes.append(built.mesh)
		if with_collision:
			for f in built.faces:
				faces.append(f)
	if meshes.is_empty() and boxes.is_empty():
		return {}
	return {"meshes": meshes, "faces": faces, "boxes": boxes}


static func _bucket() -> Dictionary:
	return {"positions": [], "normals": [], "uvs": [], "indices": [], "faces": []}


## The guardrail along one stretch of the road.
static func _guardrail(track: TrackData, spec: Dictionary, chunks: Dictionary,
		boxes: Array, with_collision: bool = true) -> void:
	var from_s := float(spec.get("from_s", 0.0))
	var to_s := float(spec.get("to_s", 0.0))
	var side := str(spec.get("side", "left"))
	var first := -1
	var last := -1
	for i in track.sample_count():
		var sm := track.sample(i)
		var s := float(sm.s)
		if s < from_s - 1e-6:
			continue
		if s > to_s + 1e-6:
			break
		if first < 0:
			first = i
		last = i
	if first < 0 or last <= first:
		return
	var sides: Array = ["left", "right"] if side == "both" else [side]
	for s in sides:
		_beam(track, first, last, s, chunks)
		_posts(track, first, last, s, chunks)
		if with_collision:
			_boxes(track, first, last, s, boxes)


## The beam itself: the cross-section dragged along the route.
static func _beam(track: TrackData, first: int, last: int, side: String,
		chunks: Dictionary) -> void:
	for i in range(first, last):
		var a := _section(track, i, side)
		var b := _section(track, i + 1, side)
		for k in range(BEAM.size() - 1):
			_quad(_chunk_bucket(chunks, i), a[k], a[k + 1], b[k + 1], b[k])


## A post every few metres.
static func _posts(track: TrackData, first: int, last: int, side: String,
		chunks: Dictionary) -> void:
	var next_s := -1.0
	for i in range(first, last + 1):
		var sm := track.sample(i)
		var s := float(sm.s)
		if next_s < 0.0:
			next_s = s
		if s < next_s - 1e-6:
			continue
		next_s += POST_SPACING
		var ext := track.road_extent(i)
		var edge := absf(ext.x) if side == "left" else ext.y
		var sign := -1.0 if side == "left" else 1.0
		var nx := -float(sm.tz)
		var nz := float(sm.tx)
		var lateral := sign * (edge + 0.05)
		var centre := Vector3(
			float(sm.x) + nx * lateral,
			float(sm.y) + POST_SIZE.y * 0.5,
			float(sm.z) + nz * lateral)
		_box(_chunk_bucket(chunks, i), centre, POST_SIZE, nx, nz)


## The bucket of the chunk a sample belongs to.
static func _chunk_bucket(chunks: Dictionary, index: int) -> Dictionary:
	var chunk := int(index / CHUNK_SAMPLES)
	if not chunks.has(chunk):
		chunks[chunk] = _bucket()
	return chunks[chunk]


## The collision of the rail: a box every few metres, standing where the beam
## and the posts stand.
##
## The boxes are laid out by arc length, not by sample, so the gap between two
## of them is the same everywhere — a rail that is built from the samples
## would leave a hole wherever the samples are far apart.
static func _boxes(track: TrackData, first: int, last: int, side: String,
		boxes: Array) -> void:
	var from_s := float(track.sample(first).s)
	var to_s := float(track.sample(last).s)
	var s := from_s
	while s <= to_s + 1e-6:
		var box := _box_at(track, s, side)
		if not box.is_empty():
			boxes.append(box)
		s += BOX_SPACING


## One collision box of the rail, at the arc length s.
static func _box_at(track: TrackData, s: float, side: String) -> Dictionary:
	var br := track.bracket_at(s)
	if br.is_empty():
		return {}
	var ia := int(br.ia)
	var ib := int(br.ib)
	var t := float(br.t)
	var a := track.sample(ia)
	var b := track.sample(ib)
	var tx := lerpf(float(a.tx), float(b.tx), t)
	var tz := lerpf(float(a.tz), float(b.tz), t)
	var length := Vector2(tx, tz).length()
	if length < 1e-6:
		return {}
	tx /= length
	tz /= length
	# The lateral axis points to the right of the driving direction.
	var nx := -tz
	var nz := tx
	# The edge of the road at that point, interpolated between the two samples.
	var ext_a := track.road_extent(ia)
	var ext_b := track.road_extent(ib)
	var edge := 0.0
	if side == "left":
		edge = lerpf(absf(ext_a.x), absf(ext_b.x), t)
	else:
		edge = lerpf(ext_a.y, ext_b.y, t)
	var sign := -1.0 if side == "left" else 1.0
	# The box sits on the edge of the road, its inner face flush with it.
	var lateral := sign * (edge + BOX_THICKNESS * 0.5)
	var centre := Vector3(
		lerpf(float(a.x), float(b.x), t) + nx * lateral,
		lerpf(float(a.y), float(b.y), t) + BOX_HEIGHT * 0.5,
		lerpf(float(a.z), float(b.z), t) + nz * lateral)
	return {
		"center": centre,
		"size": Vector3(BOX_THICKNESS, BOX_HEIGHT, BOX_SPACING),
		"yaw": atan2(tx, tz),
	}


## The cross-section of the beam at one sample of the route.
static func _section(track: TrackData, index: int, side: String) -> Array:
	var sm := track.sample(index)
	var ext := track.road_extent(index)
	var edge := absf(ext.x) if side == "left" else ext.y
	var sign := -1.0 if side == "left" else 1.0
	var nx := -float(sm.tz)
	var nz := float(sm.tx)
	var out: Array = []
	for p: Vector2 in BEAM:
		var lateral := sign * (edge + p.x)
		out.append(Vector3(
			float(sm.x) + nx * lateral,
			float(sm.y) + p.y,
			float(sm.z) + nz * lateral))
	return out


## One quad of the beam.
static func _quad(bucket: Dictionary, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3) -> void:
	var n := (p1 - p0).cross(p3 - p0)
	if n.length_squared() < 1e-12:
		return
	if n.y < 0.0:
		var t := p1
		p1 = p3
		p3 = t
		n = (p1 - p0).cross(p3 - p0)
	_triangle(bucket, p0, p1, p3)
	_triangle(bucket, p1, p2, p3)


## A box around a centre, with the given size and orientation.
static func _box(bucket: Dictionary, centre: Vector3, size: Vector3, nx: float, nz: float) -> void:
	var lateral := Vector3(nx, 0.0, nz) * (size.x * 0.5)
	var along := Vector3(-nz, 0.0, nx) * (size.z * 0.5)
	var up := Vector3(0.0, size.y * 0.5, 0.0)
	var corners := [
		centre - lateral - along - up,
		centre + lateral - along - up,
		centre + lateral + along - up,
		centre - lateral + along - up,
		centre - lateral - along + up,
		centre + lateral - along + up,
		centre + lateral + along + up,
		centre - lateral + along + up,
	]
	var quads := [
		[0, 1, 2, 3], [4, 7, 6, 5], [0, 4, 5, 1],
		[1, 5, 6, 2], [2, 6, 7, 3], [3, 7, 4, 0],
	]
	for q in quads:
		_quad(bucket, corners[q[0]], corners[q[1]], corners[q[2]], corners[q[3]])


static func _triangle(bucket: Dictionary, p0: Vector3, p1: Vector3, p2: Vector3) -> void:
	var n := (p1 - p0).cross(p2 - p0)
	if n.length_squared() < 1e-12:
		return
	var positions: Array = bucket["positions"]
	var normals: Array = bucket["normals"]
	var uvs: Array = bucket["uvs"]
	var indices: Array = bucket["indices"]
	var faces: Array = bucket["faces"]
	var base := positions.size()
	var fn := n.normalized()
	# The vertices are emitted the other way round so the front face points
	# the way the normal does (Godot's front faces are clockwise as seen from
	# the front).
	for p in [p0, p2, p1]:
		positions.append(p)
		normals.append(fn)
		uvs.append(Vector2(p.x, p.y))
	indices.append(base)
	indices.append(base + 1)
	indices.append(base + 2)
	faces.append(p0)
	faces.append(p2)
	faces.append(p1)


## Turns the bucket into a mesh and its triangles.
static func _finish(bucket: Dictionary) -> Dictionary:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array(bucket["positions"])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array(bucket["normals"])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array(bucket["uvs"])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array(bucket["indices"])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	# Galvanised steel: no texture, just the metal.
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.60, 0.62, 0.65)
	mat.metallic = 0.75
	mat.metallic_specular = 0.4
	mat.roughness = 0.38
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, mat)
	var faces := PackedVector3Array()
	for f in bucket["faces"]:
		faces.append(f)
	return {"mesh": mesh, "faces": faces}
