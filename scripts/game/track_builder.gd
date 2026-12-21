class_name TrackBuilder
extends RefCounted
## Builds the road surface of a track out of its track model.
##
## The track model stores, for every centerline sample, the material segments
## that cover the road from its left edge to its right edge. Two neighbouring
## samples are stitched by pairing their segments per material (and per
## occurrence of that material), so every material edge stays exactly where
## the original model had it — the lane markings of the highway and the
## paving mosaic of the castle both survive the rebuild.
##
## The segments that have no counterpart in the neighbouring sample (a lane
## that ends, a side road that joins) collapse to zero width, which keeps the
## surface closed without leaving holes.

const MAX_SURFACES_PER_MESH := 256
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
## How far a band of the road may move sideways between two samples and still
## be the same band. Beyond that it is a different band that happens to carry
## the same material, and stitching them would draw a quad across the road.
const MAX_PAIR_DISTANCE := 15.0


## Builds the road of a track.
## Returns { meshes: Array[ArrayMesh], faces: PackedVector3Array, surfaces: int }
static func build_road(track: TrackData) -> Dictionary:
	if track == null or track.sample_count() < 2:
		return {}
	var runs := _collect_runs(track)
	if runs.is_empty():
		return {}

	var surfaces: Array = []
	var faces := PackedVector3Array()
	var mat_cache := {}
	for run in runs:
		var mesh_data := _build_surface(run)
		if mesh_data.is_empty():
			continue
		var mat_id := int(run["mat"])
		var mi: Dictionary = {}
		if mat_id >= 0 and mat_id < track.materials.size():
			mi = track.materials[mat_id]
		mesh_data["rec"] = {
			"name": str(mi.get("mat", "road")),
			"texture": str(mi.get("tex", "")),
			"alpha": str(mi.get("alpha", "opaque")),
			"missing": bool(mi.get("missing", true)),
		}
		surfaces.append(mesh_data)
		faces.append_array(mesh_data["faces"])

	# Godot allows 256 surfaces per mesh; a long track has far more.
	var meshes: Array = []
	var mesh := ArrayMesh.new()
	var count := 0
	for sd in surfaces:
		if count >= MAX_SURFACES_PER_MESH:
			meshes.append(mesh)
			mesh = ArrayMesh.new()
			count = 0
		var arrays: Array = sd["arrays"]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mat := RenfsMesh.make_map_material(sd["rec"], mat_cache)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
		count += 1
	if count > 0:
		meshes.append(mesh)

	return {"meshes": meshes, "faces": faces, "surfaces": surfaces.size()}


## Groups the segments of the track into continuous runs, one per material.
## A run is a list of rings: every ring holds the two edges of one segment on
## one centerline sample.
##
## The segments of two neighbouring samples are paired **by lateral position**,
## not by the order they appear in: the same material can show up twice in one
## cross-section and once in the next (a side road merging in), and pairing by
## order would then stitch the left band to the right one — a quad stretched
## across the whole road.
static func _collect_runs(track: TrackData) -> Array:
	var runs: Array = []
	var active: Dictionary = {}
	var prev: Array = []
	var next_key := 0
	var count := track.sample_count()

	for i in count:
		var segs := track.segments(i)
		var ext := track.road_extent(i)
		# Pair the segments of this sample with the ones of the previous sample
		# that carry the same material, closest pair first. Sorting by distance
		# matters: a band that shows up on the other side of the road must not
		# steal the band it happens to share the material with.
		var cands: Array = []
		for k in segs.size():
			var sg: Dictionary = segs[k]
			for j in prev.size():
				var p: Dictionary = prev[j]
				if int(p.seg.mat) != int(sg.mat):
					continue
				cands.append({"j": j, "k": k, "cost": _lateral_cost(p.seg, sg),
					"dist": _lateral_dist(p.seg, sg)})
		cands.sort_custom(func(x, y): return float(x.cost) < float(y.cost))
		var used_prev := {}
		var used_cur := {}
		var keys: Array = []
		for k in segs.size():
			keys.append(-1)
		for c in cands:
			var j := int(c.j)
			var k := int(c.k)
			if used_prev.has(j) or used_cur.has(k):
				continue
			if float(c.dist) > MAX_PAIR_DISTANCE:
				break
			used_prev[j] = true
			used_cur[k] = true
			keys[k] = int(prev[j].key)
		for k in segs.size():
			if int(keys[k]) < 0:
				keys[k] = next_key
				next_key += 1
		# The segments of the previous sample that were not continued end
		# their run here.
		for j in prev.size():
			if not used_prev.has(j):
				var key := int(prev[j].key)
				if active.has(key):
					runs.append(active[key])
					active.erase(key)
		for k in segs.size():
			var key: int = keys[k]
			if not active.has(key):
				active[key] = {"mat": int((segs[k] as Dictionary).mat), "rings": []}
			active[key].rings.append(_ring(track, i, segs[k], ext))
		prev = []
		for k in segs.size():
			prev.append({"seg": segs[k], "key": keys[k]})

	for key in active.keys():
		runs.append(active[key])
	return runs


## How far apart two segments of the same material sit, in metres.
static func _lateral_dist(a: Dictionary, b: Dictionary) -> float:
	var ca := (float(a.dL) + float(a.dR)) * 0.5
	var cb := (float(b.dL) + float(b.dR)) * 0.5
	return absf(ca - cb)


## The cost of pairing two segments: bands that overlap sideways cost nothing,
## bands that do not cost their gap. The distance breaks the tie, so the
## closest pair wins.
static func _lateral_cost(a: Dictionary, b: Dictionary) -> float:
	var lo := maxf(float(a.dL), float(b.dL))
	var hi := minf(float(a.dR), float(b.dR))
	var gap := 0.0
	if lo > hi:
		gap = lo - hi
	return gap * 1000.0 + _lateral_dist(a, b)





## The two edges of one segment on one sample.
static func _ring(track: TrackData, index: int, sg: Dictionary, ext: Vector2) -> Dictionary:
	var sm := track.sample(index)
	# The lateral axis: perpendicular to the driving direction, pointing to the
	# right of it.
	var nx: float = -float(sm.tz)
	var nz: float = float(sm.tx)
	var base := Vector3(sm.x, 0.0, sm.z)
	var dl := float(sg.dL)
	var dr := float(sg.dR)
	var ul := float(sg.uL)
	var ur := float(sg.uR)
	# The outermost segments reach past the scanned edge, so the rebuilt road
	# covers the triangles of the imported model it replaces.
	var u_scale := 0.1667
	var mat_id := int(sg.mat)
	if mat_id >= 0 and mat_id < track.materials.size():
		u_scale = float(track.materials[mat_id].get("u_scale", 0.1667))
	if is_equal_approx(dl, ext.x):
		dl -= EDGE_OVERLAP
		ul -= EDGE_OVERLAP * u_scale
	if is_equal_approx(dr, ext.y):
		dr += EDGE_OVERLAP
		ur += EDGE_OVERLAP * u_scale
	return {
		"pL": base + Vector3(nx * dl, float(sg.yL) - RIBBON_DROP, nz * dl),
		"pR": base + Vector3(nx * dr, float(sg.yR) - RIBBON_DROP, nz * dr),
		"uvL": Vector2(ul, float(sg.vL)),
		"uvR": Vector2(ur, float(sg.vL)),
		"dL": dl,
		"dR": dr,
		"sample": index,
	}


## Turns one run into a surface: positions, normals, uvs and indices.
static func _build_surface(run: Dictionary) -> Dictionary:
	var rings: Array = run["rings"]
	if rings.size() < 2:
		return {}

	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var faces := PackedVector3Array()

	for ring in rings:
		positions.append(ring.pL)
		positions.append(ring.pR)
		normals.append(Vector3.UP)
		normals.append(Vector3.UP)
		uvs.append(ring.uvL)
		uvs.append(ring.uvR)

	for i in range(rings.size() - 1):
		var a := i * 2
		var b := i * 2 + 1
		var c := (i + 1) * 2 + 1
		var d := (i + 1) * 2
		# Skip degenerate quads (a segment that ends collapses here).
		var pa := positions[a]
		var pb := positions[b]
		var pc := positions[c]
		var pd := positions[d]
		if pa.distance_squared_to(pb) < 1e-6 or pa.distance_squared_to(pd) < 1e-6:
			continue
		indices.append(a)
		indices.append(b)
		indices.append(c)
		indices.append(a)
		indices.append(c)
		indices.append(d)
		faces.append(pa)
		faces.append(pb)
		faces.append(pc)
		faces.append(pa)
		faces.append(pc)
		faces.append(pd)
		# Smooth normals: every vertex takes the average of the quads it is in.
		var n := (pb - pa).cross(pc - pa)
		if n.length_squared() > 1e-12:
			n = n.normalized()
			normals[a] += n
			normals[b] += n
			normals[c] += n
			normals[d] += n

	for i in normals.size():
		if normals[i].length_squared() > 1e-9:
			normals[i] = normals[i].normalized()

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	if indices.is_empty():
		# Every quad of this run collapsed (a segment that ends right here).
		return {}

	var mat_id := int(run["mat"])
	return {
		"arrays": arrays,
		"faces": faces,
		"rec": {"name": "road_%d" % mat_id, "texture": "", "alpha": "opaque", "missing": true},
	}


## The checkpoint nodes of a track, ready to be added to the scene.
## Each one is an Area3D-ish dictionary; the session turns them into nodes.
static func checkpoint_specs(track: TrackData) -> Array:
	return track.checkpoint_nodes()


## The material runs of a track, one per continuous band. The gate inspects
## them to make sure the bands are stitched to their neighbours and not to
## some other band of the same material further down the road.
static func runs(track: TrackData) -> Array:
	return _collect_runs(track)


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
