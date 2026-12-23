class_name TrackData
extends RefCounted
## The track model of a level: the race route, its centerline, the width of
## the road and the checkpoints along it.
##
## Compiled by tools/compile_tracks.mjs from source/tracks/<id>.yaml into
## generated/tracks/<id>.json. This is the single source of truth for
## everything gameplay related about a track: where the road runs, how wide it
## is, where the start line is, where the checkpoints are.
##
## The file stores the centerline as a flat number array (2 m apart) and, for
## every sample, the road cross-section: the material segments that cover the
## road from its left edge to its right edge, with their offsets, heights and
## UVs. TrackBuilder turns those back into a road surface.

const FILE_TEMPLATE := "res://generated/tracks/%s.json"

## The loaded track models, by track id.
##
## A track file is 0.6 to 1 MB of JSON, and parsing it takes a while. The
## map select screen only needs the start line of a track, but it asks for a
## track the player clicks on — and the session asks for the same track again
## when the race starts. The cache keeps the second request free.
##
## The track model is read-only once it is built (nothing writes to it after
## _from_dict), so sharing one instance is safe.
static var _cache: Dictionary = {}

## Metres per spatial-hash cell when projecting a world position onto the route.
const HASH_CELL := 16.0
## Numbers per centerline sample before the material segments: s, x, y, z,
## tx, tz, half_width, segment_count.
const SAMPLE_HEADER := 8

var id := ""
## Route length in metres (start line to finish line).
var length := 0.0
## True when the finish line sits on top of the start line (a circuit).
var closed := false
## The ground around the road: { blend, profiles, segments }.
## Empty when the track has no terrain.
var terrain: Dictionary = {}
## The structures on the edge of the road: [{ type, from_s, to_s, side }].
var structures: Array = []
## The biomes along the route: { blend, kinds, models, segments }.
## Empty when the track has no biomes.
var biomes: Dictionary = {}
## The features the road runs through: bridges and tunnels.
## Each one is { type, from_s, to_s, ... } — a bridge carries its piers,
## a tunnel its lights.  Empty when the track has none.
var features: Array = []
## The branches: roads that leave the route at from_s and join it again at
## to_s.  Each one is { id, from_s, to_s, length, samples } — `samples` is
## baked like the route's, so a branch is a small route of its own.
## Empty when the track has none.
var branches: Array = []
## The parallel highways: roads running beside the route at a level of their
## own.  Each one is { id, side, from_s, to_s, lateral, width, height,
## railings, pier_spacing, length, samples } — `samples` is baked like the
## route's, so a highway is a small route of its own.  Empty when the track
## has none.
var highways: Array = []
## The props standing along the road: lamps, signs, barriers, cones, fences.
## Each one is a rule { model, path, scale, side, from_s, to_s, spacing,
## offset, facing, yaw }.  Empty when the track has none.
var props: Array = []
## The settlements: the buildings along the road (houses, commercial blocks,
## factories).  Each one is a rule { models: [{ model, path, scale }], side,
## from_s, to_s, spacing, offset_min, offset_max, facing, yaw }.  Empty when
## the track has none.
var settlements: Array = []
## Distance between two centerline samples.
var sample_spacing := 2.0
## Numbers per road segment inside the sample array.
var stride := 8
## One entry per material: { mat, tex, alpha, missing, u_scale }.
var materials: Array = []
## One entry per checkpoint: { i, s, x, z, tx, tz }.
var checkpoints: Array = []
var start_point := Vector3.ZERO
var start_yaw := 0.0
var finish_point := Vector3.ZERO

var _samples := PackedFloat32Array()
var _offsets := PackedInt32Array()
## How far the centerline segment of a sample reaches from its centre. Used to
## prune the projection search: a sample whose centre is further away than
## that cannot produce a closer hit.
var _spans := PackedFloat32Array()
var _count := 0
## Spatial hash: cell key -> PackedInt32Array of sample indices.
var _hash: Dictionary = {}
## The distance of the last projection search.
var _last_distance := 0.0
## The ground profile of a sample (left / right), by sample index.
##
## The profile of a track is written once and never changes, but the code that
## asks about it asks a lot: scattering the plants of a biome asks "how steep
## is the ground here?" once per candidate, and every one of those questions
## used to rebuild the profile from scratch — a handful of dictionaries each.
## On alpine_pass that was 25 739 plants and 1.4 seconds of nothing but
## garbage.  Cached, the same question is a hash lookup.
var _terrain_cache: Dictionary = {}


static func exists(track_id: String) -> bool:
	return FileAccess.file_exists(FILE_TEMPLATE % track_id)


## Loads a track model, or returns null when the level has none.
##
## The same instance is returned for every call with the same track id.
static func load(track_id: String) -> TrackData:
	if _cache.has(track_id):
		return _cache[track_id] as TrackData
	var path := FILE_TEMPLATE % track_id
	if not FileAccess.file_exists(path):
		return null
	var t := load_file(path, track_id)
	if t != null:
		_cache[track_id] = t
	return t


## Loads a track model from an arbitrary file (the editor loads the temporary
## copy it just compiled).
static func load_file(path: String, track_id: String) -> TrackData:
	if not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("TrackData: cannot open %s" % path)
		return null
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("TrackData: bad track file %s" % path)
		return null
	return TrackData._from_dict(track_id, parsed)


static func _from_dict(track_id: String, d: Dictionary) -> TrackData:
	var t := TrackData.new()
	t.id = str(d.get("id", track_id))
	t.length = float(d.get("length", 0.0))
	t.closed = bool(d.get("closed", false))
	t.sample_spacing = float(d.get("sample_spacing", 2.0))
	t.stride = int(d.get("stride", 8))
	t.materials = d.get("materials", [])
	t.checkpoints = d.get("checkpoints", [])
	t.terrain = d.get("terrain", {})
	t.structures = d.get("structures", [])
	t.biomes = d.get("biomes", {})
	t.features = d.get("features", [])
	t.branches = d.get("branches", [])
	t.highways = d.get("highways", [])
	t.props = d.get("props", [])
	t.settlements = d.get("settlements", [])

	var st: Dictionary = d.get("start", {})
	t.start_point = Vector3(float(st.get("x", 0.0)), float(st.get("y", 0.0)), float(st.get("z", 0.0)))
	t.start_yaw = float(st.get("yaw", 0.0))
	var fi: Dictionary = d.get("finish", {})
	t.finish_point = Vector3(float(fi.get("x", 0.0)), float(fi.get("y", 0.0)), float(fi.get("z", 0.0)))

	var arr: Array = d.get("samples", [])
	t._samples.resize(arr.size())
	for i in arr.size():
		t._samples[i] = float(arr[i])
	t._index_samples()
	t._build_hash()
	return t


## Walks the flat array once and records where every sample starts.
func _index_samples() -> void:
	_offsets = PackedInt32Array()
	var p := 0
	while p + SAMPLE_HEADER <= _samples.size():
		_offsets.append(p)
		var segs := int(_samples[p + 7])
		p += SAMPLE_HEADER + segs * stride
	_count = _offsets.size()
	_index_spans()


## The reach of every sample's centerline segment, used to prune the
## projection search (see _distance_to_sample).
func _index_spans() -> void:
	_spans = PackedFloat32Array()
	_spans.resize(_count)
	for i in _count:
		var o := _offsets[i]
		var span := 0.0
		if i + 1 < _count:
			var o2 := _offsets[i + 1]
			var dx := _samples[o2 + 1] - _samples[o + 1]
			var dz := _samples[o2 + 3] - _samples[o + 3]
			span = sqrt(dx * dx + dz * dz)
		else:
			# The last sample has no successor: its segment reaches along the
			# tangent by the half width.
			span = _samples[o + 6]
		_spans[i] = maxf(span, 4.0)


func _build_hash() -> void:
	_hash.clear()
	for i in _count:
		var o := _offsets[i]
		var x := _samples[o + 1]
		var z := _samples[o + 3]
		# Every sample goes into the nine cells around it, so a single cell
		# lookup finds all the samples near a position.
		var cx := int(floor(x / HASH_CELL))
		var cz := int(floor(z / HASH_CELL))
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				var key := (cx + dx + 32768) * 65536 + (cz + dz + 32768)
				if not _hash.has(key):
					_hash[key] = PackedInt32Array()
				_hash[key].append(i)


func _cell_key(x: float, z: float) -> int:
	var cx := int(floor(x / HASH_CELL))
	var cz := int(floor(z / HASH_CELL))
	# Pack two 16 bit cell coordinates into one int.
	return (cx + 32768) * 65536 + (cz + 32768)


func sample_count() -> int:
	return _count


## The two samples that bracket an arc length, and where the arc length sits
## between them: { ia, ib, t }. `t` is 0 at sample ia and 1 at sample ib.
##
## The centerline samples are not evenly spaced (the route is sampled by
## curvature), so the arc length between two of them varies.
func bracket_at(s: float) -> Dictionary:
	if _count == 0:
		return {}
	# The last sample at or before s.
	var lo := 0
	var hi := _count - 1
	while lo < hi:
		var mid := (lo + hi + 1) >> 1
		if _samples[_offsets[mid]] <= s:
			lo = mid
		else:
			hi = mid - 1
	var ia := lo
	var ib := mini(ia + 1, _count - 1)
	var t := 0.0
	var sa := _samples[_offsets[ia]]
	var sb := _samples[_offsets[ib]]
	if sb - sa > 1e-9:
		t = clampf((s - sa) / (sb - sa), 0.0, 1.0)
	return {"ia": ia, "ib": ib, "t": t}


## The index of the centerline sample closest to a world position, or -1 when
## nothing is near it.
func nearest_sample(pos: Vector3) -> int:
	return _nearest_sample(pos)


## The index of the centerline sample whose **centre** is closest to a world
## position, or -1 when nothing is near it.
##
## Different from nearest_sample(), which measures the distance to the
## centerline *segment* of a sample: a point that sits exactly on a sample
## lies on the segment of that sample and on the segment of the one before
## it, and the earlier one wins.
func nearest_centre(pos: Vector3) -> int:
	if _count == 0:
		return -1
	var cx := int(floor(pos.x / HASH_CELL))
	var cz := int(floor(pos.z / HASH_CELL))
	var best := -1
	var best_d := INF
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var key := (cx + dx + 32768) * 65536 + (cz + dz + 32768)
			if not _hash.has(key):
				continue
			for i in _hash[key]:
				var o := _offsets[i]
				var ddx := pos.x - _samples[o + 1]
				var ddz := pos.z - _samples[o + 3]
				var d := ddx * ddx + ddz * ddz
				if d < best_d:
					best_d = d
					best = i
	return best


## The centerline sample i: { s, x, y, z, tx, tz, hw }.
func sample(i: int) -> Dictionary:
	if i < 0 or i >= _count:
		return {}
	var o := _offsets[i]
	return {
		"s": _samples[o],
		"x": _samples[o + 1],
		"y": _samples[o + 2],
		"z": _samples[o + 3],
		"tx": _samples[o + 4],
		"tz": _samples[o + 5],
		"hw": _samples[o + 6],
	}


## The centerline samples, flat: { s, x, y, z, tx, tz, hw } per sample, with
## the material segments behind them.
##
## The map editor uses it to tell whether the route moved: the plants of the
## biomes stand on the ground along it, so a route that moved means the
## forest has to be laid out again.
func route_samples() -> PackedFloat32Array:
	return _samples


## Number of material segments of sample i.
func segment_count(i: int) -> int:
	if i < 0 or i >= _count:
		return 0
	return int(_samples[_offsets[i] + 7])


## One road segment of sample i:
## { mat, dL, dR, yL, yR, uL, uR, vL, occ }
## dL / dR are the lateral offsets of the segment from the centerline (metres,
## positive to the right of the driving direction), yL / yR its heights and
## uL / uR / vL its texture coordinates.
func segment(i: int, k: int) -> Dictionary:
	if i < 0 or i >= _count:
		return {}
	var o := _offsets[i]
	var n := int(_samples[o + 7])
	if k < 0 or k >= n:
		return {}
	var b := o + 8 + k * stride
	var mat := int(_samples[b])
	# occ: how often this material already appeared in this cross-section, so
	# the runtime can pair the segments of two neighbouring samples.
	var occ := 0
	for j in range(k):
		if int(_samples[o + 8 + j * stride]) == mat:
			occ += 1
	return {
		"mat": mat,
		"occ": occ,
		"dL": _samples[b + 1],
		"dR": _samples[b + 2],
		"yL": _samples[b + 3],
		"yR": _samples[b + 4],
		"uL": _samples[b + 5],
		"uR": _samples[b + 6],
		"vL": _samples[b + 7],
	}


## All segments of sample i.
func segments(i: int) -> Array:
	var out: Array = []
	var n := segment_count(i)
	for k in n:
		out.append(segment(i, k))
	return out


## World position of the centerline at arc length s.
func point_at(s: float) -> Vector3:
	var i := _sample_at_arc(s)
	var sm := sample(i)
	return Vector3(sm.x, sm.y, sm.z)


## Unit tangent (direction of travel) at arc length s.
func tangent_at(s: float) -> Vector3:
	var i := _sample_at_arc(s)
	var sm := sample(i)
	return Vector3(sm.tx, 0.0, sm.tz).normalized()


## Index of the sample closest to arc length s.
func _sample_at_arc(s: float) -> int:
	if _count == 0:
		return 0
	var lo := 0
	var hi := _count - 1
	while lo < hi:
		var mid := (lo + hi) >> 1
		if _samples[_offsets[mid]] < s:
			lo = mid + 1
		else:
			hi = mid
	if lo > 0:
		var d0 := absf(_samples[_offsets[lo - 1]] - s)
		var d1 := absf(_samples[_offsets[lo]] - s)
		if d0 < d1:
			return lo - 1
	return lo


## Projects a world position onto the route.
## Returns { s, s_along, lateral, on_road, index, hw, distance } where `lateral`
## is the signed distance from the centerline (positive to the right),
## `s_along` is the arc length of the position along the route (extrapolated
## past the ends) and `on_road` tells whether the position is still on the
## road surface.
##
## This is the hot path of the scatter and placement checks (one call per
## candidate), so it reads the sample data straight out of the flat array
## instead of building a dictionary per candidate sample.
func project(pos: Vector3) -> Dictionary:
	if _count == 0:
		return {}
	var best := _nearest_sample(pos)
	if best < 0:
		return {}
	var o := _offsets[best]
	var sx := _samples[o + 1]
	var sz := _samples[o + 3]
	var tx := _samples[o + 4]
	var tz := _samples[o + 5]
	# The lateral axis is perpendicular to the driving direction, pointing to
	# the right of it.
	var lateral := (pos.x - sx) * -tz + (pos.z - sz) * tx
	# How far along the route the point is, extrapolated past the ends — a
	# point just past the start or the finish still gets an arc length
	# instead of clamping to the end sample.
	var along := (pos.x - sx) * tx + (pos.z - sz) * tz
	var hw := _samples[o + 6]
	var ext := _extent_at(o, int(_samples[o + 7]))
	return {
		"s": _samples[o],
		"s_along": _samples[o] + along,
		"lateral": lateral,
		# The road is not necessarily symmetric around the centerline, so the
		# half width is not enough to tell whether a point is on it.
		"on_road": lateral >= ext.x and lateral <= ext.y,
		"index": best,
		"hw": hw,
		"distance": _last_distance,
	}


## The lateral distance of a world position from the centerline, the index of
## the sample it belongs to and the distance to it: { lateral, index, distance },
## packed into a Vector3.  The index is -1 when there is no route.
##
## The same as project() but without the five entries nobody looks at.  The
## scatter of the plants asks this question once per plant — twenty-five
## thousand plants on alpine_pass — and a dictionary per answer was the
## second biggest cost of laying out a forest.
func project_lean(pos: Vector3) -> Vector3:
	if _count == 0:
		return Vector3(0.0, -1.0, 0.0)
	var best := _nearest_sample(pos)
	if best < 0:
		return Vector3(0.0, -1.0, 0.0)
	var o := _offsets[best]
	var sx := _samples[o + 1]
	var sz := _samples[o + 3]
	var tx := _samples[o + 4]
	var tz := _samples[o + 5]
	var lateral := (pos.x - sx) * -tz + (pos.z - sz) * tx
	return Vector3(lateral, float(best), _last_distance)


## The left and the right offset of the cross-section that starts at `o`.
func _extent_at(o: int, n: int) -> Vector2:
	if n == 0:
		return Vector2.ZERO
	var b := o + SAMPLE_HEADER
	var dmin := INF
	var dmax := -INF
	for k in n:
		dmin = minf(dmin, _samples[b + k * stride + 1])
		dmax = maxf(dmax, _samples[b + k * stride + 2])
	return Vector2(dmin, dmax)


## The sample whose centerline segment is closest to the position, or -1 when
## nothing is near it. The distance ends up in _last_distance.
##
## One cell holds every sample within HASH_CELL of the position; when the
## position is further away (a wide square next to the road, say), the search
## widens.
func _nearest_sample(pos: Vector3) -> int:
	var cx := int(floor(pos.x / HASH_CELL))
	var cz := int(floor(pos.z / HASH_CELL))
	var best := -1
	var best_d := INF
	for radius in [1, 3]:
		for dz in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if radius == 1 and (dx != 0 and dz != 0):
					continue
				var key := (cx + dx + 32768) * 65536 + (cz + dz + 32768)
				if not _hash.has(key):
					continue
				for i in _hash[key]:
					# Cheap reject: the segment of a sample reaches at most
					# _spans[i] from its centre, so a sample further away than
					# that cannot beat the closest hit so far.
					var o := _offsets[i]
					var ddx := pos.x - _samples[o + 1]
					var ddz := pos.z - _samples[o + 3]
					if best_d < INF:
						var reach := best_d + _spans[i]
						if ddx * ddx + ddz * ddz > reach * reach:
							continue
					var d := _distance_to_sample(pos, i)
					if d < best_d:
						best_d = d
						best = i
		if best >= 0:
			break
	_last_distance = best_d
	return best


## Distance from a point to the centerline segment of sample i, in the XZ
## plane.
func _distance_to_sample(pos: Vector3, i: int) -> float:
	var o := _offsets[i]
	var ax := _samples[o + 1]
	var az := _samples[o + 3]
	var bx := ax
	var bz := az
	if i + 1 < _count:
		var o2 := _offsets[i + 1]
		bx = _samples[o2 + 1]
		bz = _samples[o2 + 3]
	else:
		# The last sample has no successor: extend it along its tangent.
		bx = ax + _samples[o + 4] * _samples[o + 6]
		bz = az + _samples[o + 5] * _samples[o + 6]
	var abx := bx - ax
	var abz := bz - az
	var l2 := abx * abx + abz * abz
	if l2 < 1e-9:
		var dx := pos.x - ax
		var dz := pos.z - az
		return sqrt(dx * dx + dz * dz)
	var t := clampf(((pos.x - ax) * abx + (pos.z - az) * abz) / l2, 0.0, 1.0)
	var dx := pos.x - (ax + abx * t)
	var dz := pos.z - (az + abz * t)
	return sqrt(dx * dx + dz * dz)


## The route as a minimap chain: [x, z, half_width] every 4 m.
## Same shape as generated/minimap/<id>.json, so the minimap can read either.
func minimap_chain() -> Array:
	var out: Array = []
	var step := 4.0
	if _count == 0:
		return out
	var next_s := 0.0
	for i in _count:
		var sm := sample(i)
		if sm.s < next_s:
			continue
		out.append([sm.x, sm.z, sm.hw])
		next_s = sm.s + step
	return out


## The lateral extent of the road at a sample: the left and the right offset
## of the cross-section (not necessarily symmetric around the centerline).
func road_extent(index: int) -> Vector2:
	if index < 0 or index >= _count:
		return Vector2.ZERO
	var o := _offsets[index]
	return _extent_at(o, int(_samples[o + 7]))


## The height of the road surface at a lateral offset, interpolated over the
## cross-section of a sample.
##
## The scenery filter needs this: a level can have several roads stacked on
## top of each other (a road under an overpass), and only the one the route
## runs on is replaced by the rebuild. The other levels must stay.
func road_height_at(index: int, lateral: float) -> float:
	if index < 0 or index >= _count:
		return 0.0
	var o := _offsets[index]
	var n := int(_samples[o + 7])
	if n == 0:
		return _samples[o + 2]
	var b := o + 8
	var dmin := INF
	var dmax := -INF
	var h_left := 0.0
	var h_right := 0.0
	for k in n:
		var dL := _samples[b + k * stride + 1]
		var dR := _samples[b + k * stride + 2]
		var yL := _samples[b + k * stride + 3]
		var yR := _samples[b + k * stride + 4]
		if dL < dmin:
			dmin = dL
			h_left = yL
		if dR > dmax:
			dmax = dR
			h_right = yR
		if lateral >= dL and lateral <= dR:
			if dR - dL < 0.001:
				return yL
			return lerpf(yL, yR, (lateral - dL) / (dR - dL))
	# Outside the cross-section: clamp to the nearest edge.
	if lateral < dmin:
		return h_left
	return h_right


## Whether the track has ground around the road.
func has_terrain() -> bool:
	return not terrain.is_empty() and not terrain.get("segments", []).is_empty()


## The ground at an arc length along the route: { left: Array, right: Array }.
##
## Every band is { out, dz, mat }: how far from the edge of the road the band
## starts, how high it is relative to the road, and which material it is.
##
## Where two segments meet, the ground blends from one profile to the other
## over `blend` metres centred on the boundary — break by break, so the
## transition has no step in it.  Both segments have to agree at the boundary
## itself: each one blends halfway into the other there (a segment that blended
## all the way to the neighbour would meet the neighbour blending all the way
## back, and the ground would jump across the seam).
func terrain_at(s: float) -> Dictionary:
	if not has_terrain():
		return {}
	var segs: Array = terrain.get("segments", [])
	var profiles: Dictionary = terrain.get("profiles", {})
	var blend := maxf(float(terrain.get("blend", 20.0)), 0.001)

	# The segment that holds this distance: the last one that starts before it.
	var idx := 0
	for i in segs.size():
		if float(segs[i].get("s0", 0.0)) <= s:
			idx = i
		else:
			break
	var seg: Dictionary = segs[idx]
	var s0 := float(seg.get("s0", 0.0))
	var s1 := float(seg.get("s1", 0.0))

	var left := _profile(profiles, str(seg.get("left", "")))
	var right := _profile(profiles, str(seg.get("right", "")))

	# Blend at the start of the segment: the previous profile before the
	# boundary, this one after it.
	if idx > 0:
		var w := clampf((s - (s0 - blend * 0.5)) / blend, 0.0, 1.0)
		if w < 1.0:
			var prev: Dictionary = segs[idx - 1]
			left = _lerp_profile(_profile(profiles, str(prev.get("left", ""))), left, w)
			right = _lerp_profile(_profile(profiles, str(prev.get("right", ""))), right, w)
	# Blend at the end of the segment: this profile before the boundary, the
	# next one after it.
	if idx + 1 < segs.size():
		var w2 := clampf((s - (s1 - blend * 0.5)) / blend, 0.0, 1.0)
		if w2 > 0.0:
			var next: Dictionary = segs[idx + 1]
			left = _lerp_profile(left, _profile(profiles, str(next.get("left", ""))), w2)
			right = _lerp_profile(right, _profile(profiles, str(next.get("right", ""))), w2)

	return {"left": left, "right": right}


## The slope breaks of a named profile.
func _profile(profiles: Dictionary, name: String) -> Array:
	var raw: Array = profiles.get(name, [])
	var out: Array = []
	for b in raw:
		out.append({
			"out": float(b.get("out", 0.0)),
			"dz": float(b.get("dz", 0.0)),
			"mat": int(b.get("mat", 0)),
		})
	return out


## Two profiles blended into each other.  The breaks have to match one by one —
## that is why the profiles of one side all have the same number of them.
func _lerp_profile(a: Array, b: Array, t: float) -> Array:
	if a.is_empty():
		return b
	if b.is_empty():
		return a
	var out: Array = []
	for i in range(mini(a.size(), b.size())):
		var ba: Dictionary = a[i]
		var bb: Dictionary = b[i]
		out.append({
			"out": lerpf(float(ba.out), float(bb.out), t),
			"dz": lerpf(float(ba.dz), float(bb.dz), t),
			# The material cannot be blended: the nearer profile wins.
			"mat": int(ba.mat) if t < 0.5 else int(bb.mat),
		})
	return out


## The ground profile of one sample: { left: Array, right: Array }.
##
## The profile of a track is written once and never changes, so it is worth
## remembering.  Everything that asks about the ground asks it a lot — the
## scatter of the plants asks "how steep is it here?" once per candidate, and
## every one of those questions used to rebuild the profile from scratch.
func sample_terrain(index: int) -> Dictionary:
	if _terrain_cache.has(index):
		return _terrain_cache[index]
	var out := terrain_at(float(sample(index).s))
	_terrain_cache[index] = out
	return out


## One side of the ground at an arc length s: the two profiles it is stitched
## from, and where s sits between them.
##
## Only the side that is asked for is built — the other one would be a profile
## nobody looks at.
func _ground_profile(s: float, side: String) -> Dictionary:
	var br := bracket_at(s)
	if br.is_empty():
		return {}
	var ia := int(br.ia)
	var ib := int(br.ib)
	return {
		"t": float(br.t),
		"a": sample_terrain(ia).get(side, []),
		"b": sample_terrain(ib).get(side, []),
	}


## The height of the ground **as the mesh builds it**: at the arc length s,
## `out` metres from the edge of the road.
##
## Between two samples the mesh stitches the slope breaks of the two, so the
## ground is not the height of either profile — it is the bilinear surface
## between them.  The road's own height is not part of this: it is the height
## relative to the road, the way the profiles are written.
func terrain_surface_height(s: float, out: float, side: String) -> float:
	var g := _ground_profile(s, side)
	if g.is_empty():
		return 0.0
	var t := float(g.t)
	var ba: Array = g.get("a", [])
	var bb: Array = g.get("b", [])
	if ba.size() < 2 or bb.size() < 2:
		return 0.0
	var last := mini(ba.size(), bb.size())
	for k in range(last - 1):
		# The band at this point of the step: the breaks of the two samples
		# blended into each other.
		var o0 := lerpf(float(ba[k].out), float(bb[k].out), t)
		var o1 := lerpf(float(ba[k + 1].out), float(bb[k + 1].out), t)
		if out >= o0 and out <= o1:
			var u := 0.0 if o1 <= o0 else (out - o0) / (o1 - o0)
			var ha := lerpf(float(ba[k].dz), float(ba[k + 1].dz), u)
			var hb := lerpf(float(bb[k].dz), float(bb[k + 1].dz), u)
			return lerpf(ha, hb, t)
	# Past the last break the ground holds the height of that break.
	var a_last: Dictionary = ba[last - 1]
	var b_last: Dictionary = bb[last - 1]
	return lerpf(float(a_last.dz), float(b_last.dz), t)


## The slope of the ground at (s, out): how fast it rises per metre outwards.
## This is the slope of the band the point falls in, not the average of the
## whole profile — a cliff is one steep band among gentle ones.
func terrain_slope_at(s: float, out: float, side: String) -> float:
	var g := _ground_profile(s, side)
	if g.is_empty():
		return 0.0
	var t := float(g.t)
	var ba: Array = g.get("a", [])
	var bb: Array = g.get("b", [])
	if ba.size() < 2 or bb.size() < 2:
		return 0.0
	var last := mini(ba.size(), bb.size())
	for k in range(last - 1):
		var o0 := lerpf(float(ba[k].out), float(bb[k].out), t)
		var o1 := lerpf(float(ba[k + 1].out), float(bb[k + 1].out), t)
		if out >= o0 and out <= o1:
			var h0 := lerpf(float(ba[k].dz), float(bb[k].dz), t)
			var h1 := lerpf(float(ba[k + 1].dz), float(bb[k + 1].dz), t)
			return absf(h1 - h0) / maxf(0.001, o1 - o0)
	return 0.0


## The height of the ground in world space: the road's height at s plus the
## ground's height there.
func ground_y_at(s: float, out: float, side: String) -> float:
	var br := bracket_at(s)
	if br.is_empty():
		return 0.0
	var ya := float(sample(int(br.ia)).y)
	var yb := float(sample(int(br.ib)).y)
	return lerpf(ya, yb, float(br.t)) + terrain_surface_height(s, out, side)


## Whether the track has features — the stretches the road runs through.
func has_features() -> bool:
	return not features.is_empty()


## The feature that covers an arc length s, or {} when none does.
##
## A feature owns the stretch [from_s, to_s): at the very end of the route a
## feature that runs to the finish still ends at to_s, which is the last
## sample.
func feature_at(s: float) -> Dictionary:
	for f in features:
		if s >= float(f.get("from_s", 0.0)) and s < float(f.get("to_s", 0.0)):
			return f
	return {}


## Whether one feature covers s: is it a bridge, a tunnel, or nothing?
func feature_type_at(s: float) -> String:
	return str(feature_at(s).get("type", ""))


## The features of one type, in the order they run along the route.
func features_of(type: String) -> Array:
	var out: Array = []
	for f in features:
		if str(f.get("type", "")) == type:
			out.append(f)
	return out


## Whether the track has branches — roads that leave the route and meet it
## again.
func has_branches() -> bool:
	return not branches.is_empty()


## Whether the track has parallel highways — roads running beside the route.
func has_highways() -> bool:
	return not highways.is_empty()


## Whether the track has props standing along the road (lamps, signs, ...).
func has_props() -> bool:
	return not props.is_empty()


## Whether the track has settlements — buildings standing along the road.
func has_settlements() -> bool:
	return not settlements.is_empty()


## The branch route that covers s (its from_s <= s < to_s), or {} when none
## does.
func branch_at(s: float) -> Dictionary:
	for b in branches:
		if s >= float(b.get("from_s", 0.0)) and s < float(b.get("to_s", 0.0)):
			return b
	return {}


## The branch routes as TrackData objects, in the order of `branches`.
##
## A branch carries its own baked centerline and cross-section in the track
## file, so it is loaded exactly like a route — the road builder tiles it the
## same way, and its samples can be queried (point_at, sample, ...) without
## knowing the difference.
func branch_routes() -> Array:
	var out: Array = []
	for b in branches:
		var d: Dictionary = b
		var dict := {
			"id": "%s:%s" % [id, str(d.get("id", "branch"))],
			"length": float(d.get("length", 0.0)),
			"sample_spacing": sample_spacing,
			"stride": stride,
			"materials": materials,
			"samples": d.get("samples", []),
		}
		out.append(TrackData._from_dict(str(dict.id), dict))
	return out


## The parallel highways as TrackData objects, in the order of `highways`.
##
## A highway carries its own baked centerline and cross-section in the track
## file — a road parallel to the route on a level of its own — so it is read
## exactly like a branch: the road builder tiles it the same way, and its
## samples can be queried without knowing the difference.
func highway_routes() -> Array:
	var out: Array = []
	for h in highways:
		var d: Dictionary = h
		var dict := {
			"id": "%s:%s" % [id, str(d.get("id", "highway"))],
			"length": float(d.get("length", 0.0)),
			"sample_spacing": sample_spacing,
			"stride": stride,
			"materials": materials,
			"samples": d.get("samples", []),
		}
		out.append(TrackData._from_dict(str(dict.id), dict))
	return out


## The roads beside the route that the scenery has to keep clear of: the
## branches and the parallel highways.  Both are baked like small routes of
## their own, so the same "is this point on that road" query answers for both.
func side_roads() -> Array:
	var out: Array = []
	if has_branches():
		out.append_array(branch_routes())
	if has_highways():
		out.append_array(highway_routes())
	return out


## The height of the ground **across the road** at arc length s: the first
## slope break of the left profile at the left edge of the road, the first
## slope break of the right profile at its right edge, interpolated in between.
##
## The corridor leaves the road's own span open — on both sides of the road
## there is ground, under the road there is none.  This is the height that
## closes that gap: under a bridge deck it is the floor of the valley the
## bridge crosses, and it is where the piers land.  The terrain builds the
## same strip, so the piers stand on the ground the player sees.
func across_road_y_at(s: float, lateral: float) -> float:
	var br := bracket_at(s)
	if br.is_empty():
		return 0.0
	var ia := int(br.ia)
	var ib := int(br.ib)
	var road_y := lerpf(float(sample(ia).y), float(sample(ib).y), float(br.t))
	if not has_terrain():
		return road_y
	var left := road_y + terrain_surface_height(s, 0.0, "left")
	var right := road_y + terrain_surface_height(s, 0.0, "right")
	var ext := road_extent(ia)
	var span := ext.y - ext.x
	if span < 1e-6:
		return (left + right) * 0.5
	var t := clampf((lateral - ext.x) / span, 0.0, 1.0)
	return lerpf(left, right, t)


## Whether the track has biomes — the kinds of ground and what grows in them.
func has_biomes() -> bool:
	return not biomes.is_empty() and not biomes.get("segments", []).is_empty()


## The biome at an arc length along the route.
##
## { kind: String, trees: float, bushes: float, rocks: float, grass: float }
## The densities are per hectare.  They blend at the boundary between two
## biomes, the way the terrain blends: over `blend` metres centred on the
## boundary, each side halfway into the other at the boundary itself.
func biome_at(s: float) -> Dictionary:
	if not has_biomes():
		return {}
	var segs: Array = biomes.get("segments", [])
	var kinds: Dictionary = biomes.get("kinds", {})
	var blend := maxf(float(biomes.get("blend", 20.0)), 0.001)

	var idx := 0
	for i in segs.size():
		if float(segs[i].get("s0", 0.0)) <= s:
			idx = i
		else:
			break
	var seg: Dictionary = segs[idx]
	var s0 := float(seg.get("s0", 0.0))
	var s1 := float(seg.get("s1", 0.0))
	var kind := str(seg.get("kind", ""))

	var density := _density(kinds, kind)
	# Blend at the start of the segment: the previous biome before the
	# boundary, this one after it.
	if idx > 0:
		var w := clampf((s - (s0 - blend * 0.5)) / blend, 0.0, 1.0)
		if w < 1.0:
			var prev: Dictionary = segs[idx - 1]
			var prev_kind := str(prev.get("kind", ""))
			density = _lerp_density(_density(kinds, prev_kind), density, w)
			if w < 0.5:
				kind = prev_kind
	# Blend at the end of the segment: this biome before the boundary, the
	# next one after it.
	if idx + 1 < segs.size():
		var w2 := clampf((s - (s1 - blend * 0.5)) / blend, 0.0, 1.0)
		if w2 > 0.0:
			var next: Dictionary = segs[idx + 1]
			var next_kind := str(next.get("kind", ""))
			density = _lerp_density(density, _density(kinds, next_kind), w2)
			if w2 >= 0.5:
				kind = next_kind

	return {"kind": kind, "trees": density.trees, "bushes": density.bushes,
		"rocks": density.rocks, "grass": density.grass}


## The densities of a named biome.
func _density(kinds: Dictionary, name: String) -> Dictionary:
	var raw: Dictionary = kinds.get(name, {})
	return {
		"trees": float(raw.get("trees", 0.0)),
		"bushes": float(raw.get("bushes", 0.0)),
		"rocks": float(raw.get("rocks", 0.0)),
		"grass": float(raw.get("grass", 0.0)),
	}


## Two sets of densities blended into each other.
func _lerp_density(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	return {
		"trees": lerpf(float(a.trees), float(b.trees), t),
		"bushes": lerpf(float(a.bushes), float(b.bushes), t),
		"rocks": lerpf(float(a.rocks), float(b.rocks), t),
		"grass": lerpf(float(a.grass), float(b.grass), t),
	}


## The models the vegetation is built from: { trees: [...], bushes: [...], ... }.
func biome_models() -> Dictionary:
	var models: Dictionary = biomes.get("models", {})
	var out: Dictionary = {}
	for what in ["trees", "bushes", "rocks", "grass"]:
		var list: Array = models.get(what, [])
		var names: Array = []
		for m in list:
			names.append(str(m))
		out[what] = names
	return out


## The checkpoints as dictionaries with their world position.
func checkpoint_nodes() -> Array:
	var out: Array = []
	for cp in checkpoints:
		var s := float(cp.get("s", 0.0))
		var idx := _sample_at_arc(s)
		var sm := sample(idx)
		out.append({
			"index": int(cp.get("i", 0)),
			"s": s,
			"position": Vector3(float(cp.get("x", sm.x)), sm.y, float(cp.get("z", sm.z))),
			"forward": Vector3(float(cp.get("tx", 0.0)), 0.0, float(cp.get("tz", 1.0))).normalized(),
		})
	return out
