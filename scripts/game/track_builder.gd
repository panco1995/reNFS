class_name TrackBuilder
extends RefCounted
## Builds the road surface of a track out of its track model.
##
## The road is rebuilt by **tiling the cross-section**. The material bands of
## two neighbouring samples are cut at the union of their boundaries, and every
## slice of that cut becomes a quad that spans the same lateral range on both
## sides. The slices tile the whole road, so the surface stays closed whatever
## the materials do: a lane marking that ends, a side road that joins, a band
## that changes material between two samples — all of them still leave a
## continuous road behind.
##
## Pairing the bands by material instead (the older way) leaves a hole
## wherever a band has no counterpart in the next sample. The car drops
## through the road there and the track is unplayable.
##
## Two neighbouring samples whose material changes inside a slice are
## stitched as two triangles, so both material edges stay where they were.

const MAX_SURFACES_PER_MESH := 256

## How many samples of the route one chunk of road covers.  The chunk is the
## unit the runtime drops: a piece of road far from the player is not drawn
## (M6).  On a long track the road is far too big to submit in one go, and a
## chunk that is behind the camera should not cost anything.
const CHUNK_SAMPLES := 25

## How far the rebuilt road reaches beyond the scanned edge, so it covers the
## triangles of the imported model that it replaces.
const EDGE_OVERLAP := 1.5
## The rebuilt road sits a hair below the original surface. The triangles of
## the imported model that reach over the edge then win the depth test, so the
## seam between the rebuilt road and the rest of the model does not flicker.
const RIBBON_DROP := 0.03
## How far a triangle of the imported model may be off the rebuilt road's
## surface and still count as "covered by it". The rebuilt road follows the
## source geometry, so the tolerance only has to absorb the difference
## between a flat source quad and the interpolated cross-section.
const LEVEL_TOLERANCE := 0.6


## Builds the road of a track.
## Returns { meshes: Array[ArrayMesh], faces: PackedVector3Array,
##           chunk_faces: Array[PackedVector3Array], surfaces: int }
##
## The road is built **chunk by chunk** — one mesh per stretch of the route —
## so that a piece of road far away from the player can be left out of the
## frame instead of being drawn every frame (M6).  The collision follows the
## chunks: `chunk_faces` holds the triangles of every chunk, so the physics
## server works on the piece of road around the car and not on the whole track.
static func build_road(track: TrackData) -> Dictionary:
	if track == null or track.sample_count() < 2:
		return {}
	var chunks := _tile(track)
	if chunks.is_empty():
		return {}

	var meshes: Array = []
	var chunk_faces: Array = []
	var faces := PackedVector3Array()
	var surfaces := 0
	var mat_cache := {}
	var keys: Array = chunks.keys()
	keys.sort()
	for chunk_id in keys:
		var buckets: Dictionary = chunks[chunk_id]
		var mesh := ArrayMesh.new()
		var mesh_faces := PackedVector3Array()
		var count := 0
		for mat_id in buckets.keys():
			var bucket: Dictionary = buckets[mat_id]
			var indices: Array = bucket["indices"]
			if indices.is_empty():
				continue
			var sd := _build_surface(track, int(mat_id), bucket)
			if sd.is_empty():
				continue
			if count >= MAX_SURFACES_PER_MESH:
				# A chunk holds one surface per material, so this never happens
				# on a real track — but the limit is a hard one.
				break
			var arrays: Array = sd["arrays"]
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var mat := RenfsMesh.make_map_material(sd["rec"], mat_cache)
			mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
			count += 1
			surfaces += 1
			for f in bucket["faces"]:
				mesh_faces.append(f)
				faces.append(f)
		if count == 0:
			continue
		meshes.append(mesh)
		chunk_faces.append(mesh_faces)

	return {"meshes": meshes, "faces": faces, "chunk_faces": chunk_faces, "surfaces": surfaces}


# ---------------------------------------------------------------- the tiling

## Cuts the road of a track into slices and buckets them per chunk and per
## material.
##
## Every bucket holds the vertices of one material: positions, normals, uvs,
## indices, the collision triangles and the map that welds the vertices that
## sit at the same place.
static func _tile(track: TrackData) -> Dictionary:
	var chunks := {}
	for i in range(1, track.sample_count()):
		var chunk := int(i / CHUNK_SAMPLES)
		if not chunks.has(chunk):
			chunks[chunk] = {}
		var buckets: Dictionary = chunks[chunk]
		for slice in _slices(track, i - 1, i):
			_emit(buckets, slice)
	return chunks


## The material bands of a sample, with the outermost ones reaching past the
## scanned edge.
static func _bands(track: TrackData, index: int) -> Array:
	var out: Array = []
	var segs := track.segments(index)
	var ext := track.road_extent(index)
	for sg in segs:
		var dL := float(sg.dL)
		var dR := float(sg.dR)
		var uL := float(sg.uL)
		var uR := float(sg.uR)
		var u_scale := 0.1667
		var mat_id := int(sg.mat)
		if mat_id >= 0 and mat_id < track.materials.size():
			u_scale = float(track.materials[mat_id].get("u_scale", 0.1667))
		# The outermost segments reach past the scanned edge, so the rebuilt
		# road covers the triangles of the imported model it replaces.
		if is_equal_approx(dL, ext.x):
			dL -= EDGE_OVERLAP
			uL -= EDGE_OVERLAP * u_scale
		if is_equal_approx(dR, ext.y):
			dR += EDGE_OVERLAP
			uR += EDGE_OVERLAP * u_scale
		out.append({
			"mat": mat_id,
			"dL": dL,
			"dR": dR,
			"yL": float(sg.yL),
			"yR": float(sg.yR),
			"uL": uL,
			"uR": uR,
			"vL": float(sg.vL),
		})
	return out


## The band that covers the lateral offset c, or the nearest one when the
## offset lies outside the cross-section.
static func _band_at(bands: Array, c: float) -> Dictionary:
	var best: Dictionary = {}
	var best_d := INF
	for band in bands:
		var b: Dictionary = band
		if c >= float(b.dL) and c <= float(b.dR):
			return b
		var d: float = maxf(float(b.dL) - c, c - float(b.dR))
		if d < best_d:
			best_d = d
			best = b
	return best


## A point of the road at the lateral offset c of a band: its position and its
## texture coordinate. The offset is clamped to the band, so a slice that
## reaches past the edge of the road collapses to the edge.
static func _point(track: TrackData, index: int, band: Dictionary, c: float) -> Dictionary:
	var sm := track.sample(index)
	# The lateral axis: perpendicular to the driving direction, pointing to
	# the right of it.
	var nx := -float(sm.tz)
	var nz := float(sm.tx)
	var dL := float(band.dL)
	var dR := float(band.dR)
	var cc := clampf(c, dL, dR)
	var t := 0.0
	var span := dR - dL
	if absf(span) > 1e-9:
		t = (cc - dL) / span
	var y := lerpf(float(band.yL), float(band.yR), t) - RIBBON_DROP
	var u := lerpf(float(band.uL), float(band.uR), t)
	return {
		"pos": Vector3(float(sm.x) + nx * cc, y, float(sm.z) + nz * cc),
		"uv": Vector2(u, float(band.vL)),
	}


## The slices of the transition between two neighbouring samples.
##
## The cuts are the union of the band boundaries of both cross-sections.
## Every slice spans the same lateral range on both sides, so the slices tile
## the road without leaving a gap.
static func _slices(track: TrackData, ia: int, ib: int) -> Array:
	var a_bands := _bands(track, ia)
	var b_bands := _bands(track, ib)
	if a_bands.is_empty() or b_bands.is_empty():
		return []
	var cut_set := {}
	for band in a_bands:
		var b: Dictionary = band
		cut_set[float(b.dL)] = true
		cut_set[float(b.dR)] = true
	for band in b_bands:
		var b2: Dictionary = band
		cut_set[float(b2.dL)] = true
		cut_set[float(b2.dR)] = true
	var cuts: Array = cut_set.keys()
	cuts.sort()

	var out: Array = []
	for i in range(cuts.size() - 1):
		var c0 := float(cuts[i])
		var c1 := float(cuts[i + 1])
		if c1 - c0 < 1e-6:
			continue
		var mid := (c0 + c1) * 0.5
		var a := _band_at(a_bands, mid)
		var b := _band_at(b_bands, mid)
		if a.is_empty() or b.is_empty():
			continue
		out.append({
			"a": a,
			"b": b,
			"a0": _point(track, ia, a, c0),
			"a1": _point(track, ia, a, c1),
			"b0": _point(track, ib, b, c0),
			"b1": _point(track, ib, b, c1),
		})
	return out


## Puts one slice into the buckets of its materials.
static func _emit(buckets: Dictionary, slice: Dictionary) -> void:
	var a: Dictionary = slice["a"]
	var b: Dictionary = slice["b"]
	var a0: Dictionary = slice["a0"]
	var a1: Dictionary = slice["a1"]
	var b0: Dictionary = slice["b0"]
	var b1: Dictionary = slice["b1"]
	var p_a0: Vector3 = a0["pos"]
	var p_a1: Vector3 = a1["pos"]
	var p_b0: Vector3 = b0["pos"]
	var p_b1: Vector3 = b1["pos"]
	# The slice collapses when the road has no width on either side.
	if p_a0.distance_squared_to(p_a1) < 1e-12 and p_b0.distance_squared_to(p_b1) < 1e-12:
		return
	# The diagonal of the slice keeps both material edges where they were.
	_add_triangle(buckets, int(a.mat), p_a0, p_a1, p_b1, a0["uv"], a1["uv"], b1["uv"])
	_add_triangle(buckets, int(b.mat), p_a0, p_b1, p_b0, a0["uv"], b1["uv"], b0["uv"])


## Adds one triangle to the bucket of its material.
static func _add_triangle(buckets: Dictionary, mat_id: int, p0: Vector3, p1: Vector3, p2: Vector3,
		uv0: Vector2, uv1: Vector2, uv2: Vector2) -> void:
	var n := (p1 - p0).cross(p2 - p0)
	if n.length_squared() < 1e-12:
		return
	if n.y < 0.0:
		# The slice collapsed on one side (the road got wider or narrower),
		# which turns the quad into a triangle. The winding has to follow, or
		# the surface would be lit from below.
		var p_swap := p1
		p1 = p2
		p2 = p_swap
		var uv_swap := uv1
		uv1 = uv2
		uv2 = uv_swap
		n = (p1 - p0).cross(p2 - p0)
	var bucket: Dictionary = buckets.get(mat_id, {})
	if bucket.is_empty():
		bucket = {
			"positions": [],
			"normals": [],
			"uvs": [],
			"indices": [],
			"faces": [],
			"weld": {},
		}
		buckets[mat_id] = bucket
	var positions: Array = bucket["positions"]
	var normals: Array = bucket["normals"]
	var uvs: Array = bucket["uvs"]
	var indices: Array = bucket["indices"]
	var faces: Array = bucket["faces"]
	var weld: Dictionary = bucket["weld"]
	var i0 := _vertex(bucket, p0, uv0)
	var i1 := _vertex(bucket, p1, uv1)
	var i2 := _vertex(bucket, p2, uv2)
	# Godot's front faces wind clockwise as seen from the front, so the
	# triangle (p0, p1, p2) — whose cross product points along the normal —
	# would be front-facing on the opposite side.  The indices are emitted in
	# the reversed order (i0, i2, i1): the front face then points the way the
	# normal does, and the surface is lit from above rather than from below.
	indices.append(i0)
	indices.append(i2)
	indices.append(i1)
	# Smooth normals: every vertex takes the average of the triangles it is in.
	var fn := n.normalized()
	normals[i0] = Vector3(normals[i0]) + fn
	normals[i1] = Vector3(normals[i1]) + fn
	normals[i2] = Vector3(normals[i2]) + fn
	faces.append(p0)
	faces.append(p2)
	faces.append(p1)


## The index of a vertex, welded with the ones that sit at the same place.
static func _vertex(bucket: Dictionary, pos: Vector3, uv: Vector2) -> int:
	var weld: Dictionary = bucket["weld"]
	var key := Vector3i(int(round(pos.x * 100.0)), int(round(pos.y * 100.0)), int(round(pos.z * 100.0)))
	if weld.has(key):
		return int(weld[key])
	var positions: Array = bucket["positions"]
	var normals: Array = bucket["normals"]
	var uvs: Array = bucket["uvs"]
	var index := positions.size()
	positions.append(pos)
	normals.append(Vector3.UP)
	uvs.append(uv)
	weld[key] = index
	return index


## Turns one bucket into a surface: positions, normals, uvs and indices.
static func _build_surface(track: TrackData, mat_id: int, bucket: Dictionary) -> Dictionary:
	var indices: Array = bucket["indices"]
	if indices.is_empty():
		return {}
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array(bucket["positions"])
	var normals: Array = bucket["normals"]
	var smooth := PackedVector3Array()
	for n in normals:
		var v: Vector3 = n
		if v.length_squared() > 1e-9:
			v = v.normalized()
		smooth.append(v)
	arrays[Mesh.ARRAY_NORMAL] = smooth
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array(bucket["uvs"])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array(indices)

	var mi: Dictionary = {}
	if mat_id >= 0 and mat_id < track.materials.size():
		mi = track.materials[mat_id]
	return {
		"arrays": arrays,
		"rec": {
			"name": str(mi.get("mat", "road")),
			"texture": str(mi.get("tex", "")),
			"normal": str(mi.get("normal", "")),
			"orm": str(mi.get("orm", "")),
			"alpha": str(mi.get("alpha", "opaque")),
			"missing": bool(mi.get("missing", true)),
		},
	}


## The surface of the road along an arc range, as the quads it is built from.
##
## The cells are the same ones the road is built from — the material
## boundaries of the two samples — so a caller that paints on them paints
## exactly on the road and not next to it. The cells of the whole range
## share one set of cuts, so the surface does not crack where one pair of
## samples ends and the next one begins.
##
## Every cell carries the four corners of the surface ("a0" / "a1" at the
## first sample, "b0" / "b1" at the second one, "a0" / "b0" on the left side
## of the road) and the lateral offsets of the two of them that face across
## the road ("c0" / "c1").
static func surface(track: TrackData, s0: float, s1: float) -> Dictionary:
	if track == null or track.sample_count() < 2:
		return {}
	var ia := int(track.bracket_at(s0).get("ia", 0))
	var ib := int(track.bracket_at(s1).get("ib", 0))
	ib = maxi(ib, ia + 1)
	ib = mini(ib, track.sample_count() - 1)

	# One set of lateral cuts for the whole range: every material boundary
	# of every sample it covers — the same ones the road is built from, so
	# the cells here are the road's cells.
	var cut_set := {}
	for i in range(ia, ib + 1):
		for band in _bands(track, i):
			cut_set[float(band.dL)] = true
			cut_set[float(band.dR)] = true
	var cuts: Array = cut_set.keys()
	cuts.sort()

	var cells: Array = []
	for i in range(ia, ib):
		var a_bands := _bands(track, i)
		var b_bands := _bands(track, i + 1)
		var sa := float(track.sample(i).s)
		var sb := float(track.sample(i + 1).s)
		for j in range(cuts.size() - 1):
			var c0 := float(cuts[j])
			var c1 := float(cuts[j + 1])
			var mid := (c0 + c1) * 0.5
			var a := _band_at(a_bands, mid)
			var b := _band_at(b_bands, mid)
			if a.is_empty() or b.is_empty():
				continue
			cells.append({
				"c0": c0,
				"c1": c1,
				"sa": sa,
				"sb": sb,
				"a0": _point(track, i, a, c0),
				"a1": _point(track, i, a, c1),
				"b0": _point(track, i + 1, b, c0),
				"b1": _point(track, i + 1, b, c1),
			})
	return {"cells": cells, "s0": s0, "s1": s1}


## The checkpoint nodes of a track, ready to be added to the scene.
## Each one is an Area3D-ish dictionary; the session turns them into nodes.
static func checkpoint_specs(track: TrackData) -> Array:
	return track.checkpoint_nodes()


## The filter for the imported model: keeps the road that the rebuild does
## **not** replace.
##
## A triangle of the imported road is replaced when the rebuilt road covers
## it, which means all three of:
##   * it is on the race route (the arc length is inside the route),
##   * it is inside the width of the road there,
##   * it is on the same level — a level can have several roads stacked on
##     top of each other (a road under an overpass), and the rebuild only
##     replaces the one the route runs on.
##
## The road **past the ends of the route** has to stay as well: the rebuild
## only covers the route, and the imported road is the only thing left to
## drive on there — without it the car falls off the end of the track as soon
## as it drives backwards off the start line.
static func road_filter(track: TrackData) -> Callable:
	return func(surface_name: String, centroid: Vector3) -> bool:
		if not surface_name.begins_with("rd"):
			return false
		var p := track.project(centroid)
		if p.is_empty():
			return true
		var s_along := float(p.get("s_along", 0.0))
		if s_along < -EDGE_OVERLAP or s_along > track.length + EDGE_OVERLAP:
			return true
		var index := int(p.index)
		var ext := track.road_extent(index)
		var lat := float(p.lateral)
		if lat < ext.x - EDGE_OVERLAP or lat > ext.y + EDGE_OVERLAP:
			return true
		# Another level: the road under an overpass, or the deck above it.
		var h := track.road_height_at(index, lat)
		if absf(centroid.y - h) > LEVEL_TOLERANCE:
			return true
		return false


## The filter for the imported model: keeps everything that is not road.
## The terrain, the trees and the buildings get their own body (and their own
## surface parameters), so the tyres feel the difference between asphalt and
## grass.
static func scenery_filter(track: TrackData) -> Callable:
	return func(surface_name: String, centroid: Vector3) -> bool:
		return not surface_name.begins_with("rd")
