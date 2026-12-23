class_name TrackTerrain
extends RefCounted
## Builds the ground around the road of a track.
##
## The ground is a **corridor** swept along the route: at every sample of the
## route the cross-section of the ground is read (how far out the slope breaks
## are, how high they are), and the breaks of two neighbouring samples are
## stitched into a strip of quads.
##
## Only the corridor exists — there is no ground beyond the last break.  The
## far breaks are metres wide, so the horizon is a strip of very big quads:
## cheap, and good enough behind the fog.
##
## The left and the right of the road have their own profile, so a road can
## have a cliff on one side and a hillside on the other.
##
## The normals are flat, one per strip: the strips of a cliff meet at a sharp
## edge, and smoothing them over would round the edge off.

## How many samples of the route one chunk of ground covers.  The chunk is
## the unit the runtime drops: a piece of ground far from the player is not
## drawn (M6).
const CHUNK_SAMPLES := 25

## Builds the ground of a track.
## Returns { meshes: Array[ArrayMesh], faces: PackedVector3Array, surfaces: int }
##
## The ground is built **chunk by chunk** — one mesh per chunk of the route —
## so that a piece of ground far away can be left out of the frame instead of
## being drawn every frame.  The collision is one shape for the whole ground:
## physics does not care where the triangles are.
static func build(track: TrackData) -> Dictionary:
	if track == null or not track.has_terrain():
		return {}
	var chunks := {}
	for i in range(track.sample_count() - 1):
		var a := track.sample(i)
		var b := track.sample(i + 1)
		var ta := track.terrain_at(float(a.s))
		var tb := track.terrain_at(float(b.s))
		var chunk := int(i / CHUNK_SAMPLES)
		if not chunks.has(chunk):
			chunks[chunk] = {}
		var buckets: Dictionary = chunks[chunk]
		for side in ["left", "right"]:
			var ba: Array = ta.get(side, [])
			var bb: Array = tb.get(side, [])
			if ba.size() < 2 or bb.size() < 2:
				continue
			for k in range(ba.size() - 1):
				var p0 := _point(track, i, ba[k], side)
				var p1 := _point(track, i, ba[k + 1], side)
				var p2 := _point(track, i + 1, bb[k + 1], side)
				var p3 := _point(track, i + 1, bb[k], side)
				_strip(buckets, int(ba[k].mat), p0, p1, p2, p3)
		_across(track, i, ta, tb, buckets)
	return _finish(chunks, track)


## Closes the gap the corridor leaves under a bridge deck: the valley floor.
##
## The corridor is two strips beside the road — there is no ground inside the
## road's own span.  Over a bridge that span is open air above a valley, and
## without a floor under it the valley would be a hole through the world (and
## the piers would have nothing to stand on).  The floor runs from the first
## slope break of the left profile to the first one of the right profile, so
## it meets the ground on both sides without a seam.
static func _across(track: TrackData, i: int, ta: Dictionary, tb: Dictionary,
		buckets: Dictionary) -> void:
	var a := track.sample(i)
	var b := track.sample(i + 1)
	var fa := track.feature_at(float(a.s))
	var fb := track.feature_at(float(b.s))
	if str(fa.get("type", "")) != "bridge" and str(fb.get("type", "")) != "bridge":
		return
	var la: Array = ta.get("left", [])
	var ra: Array = ta.get("right", [])
	var lb: Array = tb.get("left", [])
	var rb: Array = tb.get("right", [])
	if la.is_empty() or ra.is_empty() or lb.is_empty() or rb.is_empty():
		return
	var p0 := _point(track, i, la[0], "left")
	var p1 := _point(track, i, ra[0], "right")
	var p2 := _point(track, i + 1, rb[0], "right")
	var p3 := _point(track, i + 1, lb[0], "left")
	_strip(buckets, int(la[0].mat), p0, p1, p2, p3)


## A point of the ground: out metres from the edge of the road, dz relative to
## the road surface.
static func _point(track: TrackData, index: int, band: Dictionary, side: String) -> Vector3:
	var sm := track.sample(index)
	var ext := track.road_extent(index)
	var edge := absf(ext.x) if side == "left" else ext.y
	var lateral := (edge + float(band.out)) * (-1.0 if side == "left" else 1.0)
	# The lateral axis points to the right of the driving direction.
	var nx := -float(sm.tz)
	var nz := float(sm.tx)
	return Vector3(
		float(sm.x) + nx * lateral,
		float(sm.y) + float(band.dz),
		float(sm.z) + nz * lateral)


## Adds one quad of ground to the bucket of its material.
static func _strip(buckets: Dictionary, mat_id: int, p0: Vector3, p1: Vector3,
		p2: Vector3, p3: Vector3) -> void:
	var n := (p1 - p0).cross(p3 - p0)
	if n.length_squared() < 1e-12:
		return
	# The winding follows the side: the ground has to face up on both sides of
	# the road, and the two sides are mirrored.
	if n.y < 0.0:
		var t := p1
		p1 = p3
		p3 = t
		n = (p1 - p0).cross(p3 - p0)
	var bucket: Dictionary = buckets.get(mat_id, {})
	if bucket.is_empty():
		bucket = {"positions": [], "normals": [], "uvs": [], "indices": [], "faces": []}
		buckets[mat_id] = bucket
	var positions: Array = bucket["positions"]
	var normals: Array = bucket["normals"]
	var uvs: Array = bucket["uvs"]
	var indices: Array = bucket["indices"]
	var faces: Array = bucket["faces"]
	var fn := n.normalized()
	# The texture is projected on the ground: a strip of ground is metres wide
	# and the texture has to keep its size across it.
	var base := positions.size()
	for p in [p0, p1, p2, p3]:
		positions.append(p)
		normals.append(fn)
		uvs.append(Vector2(p.x, p.z))
	# Two triangles: the quad is (p0, p1, p2, p3) in order.  They are wound
	# the other way round so the front faces point the way the normal does
	# (Godot's front faces are clockwise as seen from the front).
	_triangle(bucket, base + 0, base + 3, base + 1)
	_triangle(bucket, base + 1, base + 3, base + 2)


static func _triangle(bucket: Dictionary, i0: int, i1: int, i2: int) -> void:
	var indices: Array = bucket["indices"]
	var faces: Array = bucket["faces"]
	var positions: Array = bucket["positions"]
	indices.append(i0)
	indices.append(i1)
	indices.append(i2)
	faces.append(positions[i0])
	faces.append(positions[i1])
	faces.append(positions[i2])


## Turns the chunks into meshes and collision triangles.
##
## Every chunk becomes a mesh of its own (a few surfaces, one per material),
## so the runtime can drop the chunks that are far away.  The faces of all
## chunks make one collision shape.
static func _finish(chunks: Dictionary, track: TrackData) -> Dictionary:
	var meshes: Array = []
	var faces := PackedVector3Array()
	var surface_total := 0
	var keys: Array = chunks.keys()
	keys.sort()
	for chunk in keys:
		var buckets: Dictionary = chunks[chunk]
		var surfaces: Array = []
		for mat_id in buckets.keys():
			var bucket: Dictionary = buckets[mat_id]
			if bucket["indices"].is_empty():
				continue
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array(bucket["positions"])
			arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array(bucket["normals"])
			arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array(bucket["uvs"])
			arrays[Mesh.ARRAY_INDEX] = PackedInt32Array(bucket["indices"])
			var mi: Dictionary = {}
			if mat_id >= 0 and mat_id < track.materials.size():
				mi = track.materials[mat_id]
			surfaces.append({
				"arrays": arrays,
				"rec": {
					"name": str(mi.get("mat", "ground")),
					"texture": str(mi.get("tex", "")),
					"normal": str(mi.get("normal", "")),
					"orm": str(mi.get("orm", "")),
					"alpha": str(mi.get("alpha", "opaque")),
					"missing": bool(mi.get("missing", true)),
					"u_scale": float(mi.get("u_scale", 0.05)),
				},
			})
			for f in bucket["faces"]:
				faces.append(f)
		if surfaces.is_empty():
			continue
		var mesh := ArrayMesh.new()
		for sd in surfaces:
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sd["arrays"])
			# A cache of its own: the material carries the texture scale, and
			# two materials of the same texture want different scales.  The
			# ground is drawn triplanar (world space): a cliff face keeps the
			# texture the same size as the flat ground instead of stretching
			# the flat x/z UVs.
			var mat := RenfsMesh.make_map_material(sd["rec"], {}, true)
			if mat is StandardMaterial3D:
				(mat as StandardMaterial3D).uv1_scale = Vector3.ONE * float(sd["rec"].get("u_scale", 0.05))
			mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
		meshes.append(mesh)
		surface_total += surfaces.size()

	return {"meshes": meshes, "faces": faces, "surfaces": surface_total}
