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


## Builds the structures of a track.
## Returns { meshes: Array[ArrayMesh], faces: PackedVector3Array }
static func build(track: TrackData) -> Dictionary:
	if track == null:
		return {}
	var bucket := _bucket()
	for st in track.structures:
		var type := str(st.get("type", ""))
		if type == "guardrail":
			_guardrail(track, st, bucket)
		elif type != "":
			push_warning("TrackStructures: 不认识的结构类型 \"%s\"" % type)
	if bucket["indices"].is_empty():
		return {}
	return _finish(bucket)


static func _bucket() -> Dictionary:
	return {"positions": [], "normals": [], "uvs": [], "indices": [], "faces": []}


## The guardrail along one stretch of the road.
static func _guardrail(track: TrackData, spec: Dictionary, bucket: Dictionary) -> void:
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
		_beam(track, first, last, s, bucket)
		_posts(track, first, last, s, bucket)


## The beam itself: the cross-section dragged along the route.
static func _beam(track: TrackData, first: int, last: int, side: String, bucket: Dictionary) -> void:
	for i in range(first, last):
		var a := _section(track, i, side)
		var b := _section(track, i + 1, side)
		for k in range(BEAM.size() - 1):
			_quad(bucket, a[k], a[k + 1], b[k + 1], b[k])


## A post every few metres.
static func _posts(track: TrackData, first: int, last: int, side: String, bucket: Dictionary) -> void:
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
		_box(bucket, centre, POST_SIZE, nx, nz)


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


## Turns the bucket into a mesh and collision triangles.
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
	return {"meshes": [mesh], "faces": faces}
