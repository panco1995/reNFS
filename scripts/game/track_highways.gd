class_name TrackHighways
extends RefCounted
## Builds the parallel highways: the roads running beside the route at a level
## of their own (a viaduct above the ground, a road in a cutting).
##
## The compiler baked every highway as a small route of its own — a centerline
## parallel to the route, offset sideways and up, with the road's own
## cross-section — so the road is tiled with the same road builder the route
## uses.  Under the deck hangs a box girder and along its edges stand concrete
## guard walls: the bridge deck geometry, without the end abutments, because a
## viaduct does not end at land — it ends on its piers.
##
## The piers reach from the girder down to the ground of the **main** route:
## the highway is a road beside the route, and the ground below it is the
## corridor the main route's terrain builds.  A pier station where the deck is
## already on the ground builds nothing.

## One column of a pier: its lateral width and its thickness along the road.
const PIER_SIZE := 1.2
const PIER_THICKNESS := 1.6
## A pier shorter than this is not built: the deck is already on the ground.
const PIER_MIN_HEIGHT := 0.5
## Where the two columns stand across the deck, as a fraction of its width
## from the centerline — one under each half of the deck.
const PIER_OFFSET := 0.25
## How deep a pier is pushed into the ground, so it does not float.
const PIER_SINK := 0.3


## Builds the highways of a track.
## Returns one entry per highway:
##   { id, side, from_s, to_s, lateral, height, length, samples, piers,
##     road_meshes, road_faces, deck_meshes, deck_faces, pier_meshes,
##     pier_faces }
## `road_*` is the asphalt deck the tyres drive on; `deck_*` (girder and
## guard walls) and `pier_*` are the concrete structure under and beside it.
static func build(track: TrackData) -> Array:
	var out: Array = []
	if track == null or not track.has_highways():
		return out
	var routes := track.highway_routes()
	for k in routes.size():
		var ht: TrackData = routes[k]
		var info: Dictionary = track.highways[k]
		if ht == null or ht.sample_count() < 2:
			continue
		var road := TrackBuilder.build_road(ht)
		if road.is_empty():
			continue
		# The deck: the bridge geometry without abutments — the girder under
		# the road and the concrete guard walls on its edges.
		ht.features = [{
			"type": "bridge",
			"from_s": 0.0,
			"to_s": float(ht.length),
			"railings": str(info.get("railings", "both")),
			"piers": [],
			"abutments": false,
		}]
		var deck: Dictionary = TrackFeatures.build(ht)
		var piers := _piers(track, ht, info)
		out.append({
			"id": str(info.get("id", "highway")),
			"side": str(info.get("side", "left")),
			"from_s": float(info.get("from_s", 0.0)),
			"to_s": float(info.get("to_s", 0.0)),
			"lateral": float(info.get("lateral", 0.0)),
			"height": float(info.get("height", 0.0)),
			"length": float(ht.length),
			"samples": ht.sample_count(),
			"piers": int(piers.get("count", 0)),
			"road_meshes": road.meshes,
			"road_faces": road.faces,
			"deck_meshes": deck.get("meshes", []),
			"deck_faces": deck.get("faces", PackedVector3Array()),
			"pier_meshes": piers.get("meshes", []),
			"pier_faces": piers.get("faces", PackedVector3Array()),
			"gantries": _gantries(ht, info),
		})
	return out


## The gantries over a highway: sign arches standing on the deck, spanning the
## carriageway.  They are placed like the props' gantries, but on the
## highway's own route (so they stand on the deck, not on the ground below).
## Returns { model_path: Array } — the same shape the scenery builder takes.
static func _gantries(ht: TrackData, info: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var spec: Dictionary = info.get("gantries", {})
	if spec.is_empty():
		return out
	var path := str(spec.get("path", ""))
	if path == "":
		return out
	var scale_v := float(spec.get("scale", 1.0))
	var yaw_extra := float(spec.get("yaw", 0.0))
	var spacing := maxf(float(spec.get("spacing", 60.0)), 0.5)
	var from_s := float(spec.get("from_s", 0.0))
	var to_s := float(spec.get("to_s", ht.length))
	var list: Array = []
	var s := from_s
	while s <= to_s + 1e-6:
		var inst := TrackProps.gantry_at(ht, s, yaw_extra, scale_v)
		if not inst.is_empty():
			inst["model"] = path.get_file().get_basename()
			list.append(inst)
		s += spacing
	if not list.is_empty():
		out[path] = list
	return out


## The piers of one highway: two columns at every pier station, from the
## girder down to the ground of the main route below.
## Returns { meshes: Array[ArrayMesh], faces: PackedVector3Array, count: int }.
static func _piers(track: TrackData, ht: TrackData, info: Dictionary) -> Dictionary:
	var bucket := {"positions": [], "normals": [], "uvs": [], "indices": [], "faces": []}
	var count := 0
	var spacing := maxf(float(info.get("pier_spacing", 25.0)), 1.0)
	var side := str(info.get("side", "left"))
	var lateral := float(info.get("lateral", 0.0))
	var from_s := float(info.get("from_s", 0.0))
	var sign := -1.0 if side == "left" else 1.0
	var s := spacing
	while s < float(ht.length) - 0.5:
		var hit: Array = _station(ht, s)
		s += spacing
		if hit.is_empty():
			continue
		var ia := int(hit[0])
		var sm := ht.sample(ia)
		var ext := ht.road_extent(ia)
		var span := ext.y - ext.x
		if span < 1.5:
			continue
		var nx := -float(sm.tz)
		var nz := float(sm.tx)
		var top := float(sm.y) - TrackFeatures.GIRDER_TOP - TrackFeatures.GIRDER_DEPTH + 0.05
		var main_s := from_s + float(sm.s)
		for col in [-1.0, 1.0]:
			var off: float = float(col) * span * PIER_OFFSET
			var lateral_main: float = sign * lateral + off
			var bottom := _ground_under(track, main_s, lateral_main, side)
			if bottom == INF:
				continue
			var height := top - bottom
			if height < PIER_MIN_HEIGHT:
				continue
			var centre := Vector3(
				float(sm.x) + nx * off,
				(top + bottom) * 0.5,
				float(sm.z) + nz * off)
			_box(bucket, centre, Vector3(PIER_SIZE, height, PIER_THICKNESS),
				nx, nz, float(sm.tx), float(sm.tz))
			count += 1
	if count == 0:
		return {"meshes": [], "faces": PackedVector3Array(), "count": 0}
	var mesh := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array(bucket["positions"])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array(bucket["normals"])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array(bucket["uvs"])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array(bucket["indices"])
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _concrete(track))
	var faces := PackedVector3Array()
	for f in bucket["faces"]:
		faces.append(f)
	return {"meshes": [mesh], "faces": faces, "count": count}


## The sample of the highway closest to a pier station s, as [index], or [].
static func _station(ht: TrackData, s: float) -> Array:
	var br := ht.bracket_at(s)
	if br.is_empty():
		return []
	var ia := int(br.ia)
	var ib := int(br.ib)
	return [ia if float(br.t) < 0.5 else ib]


## The height of the main route's ground under a point of the highway at main
## arc length `main_s`, `lateral_main` metres to the right of the main
## centerline (negative = left).  INF when the main route cannot be queried.
static func _ground_under(track: TrackData, main_s: float, lateral_main: float, side: String) -> float:
	var br := track.bracket_at(main_s)
	if br.is_empty():
		return INF
	var ext := track.road_extent(int(br.ia))
	var edge := absf(ext.x) if side == "left" else ext.y
	var out := maxf(absf(lateral_main) - edge, 0.0)
	return track.ground_y_at(main_s, out, side) - PIER_SINK


## The concrete material of the track: the same one the bridges and tunnels
## wear, looked up by name in the track's materials.
static func _concrete(track: TrackData) -> Material:
	for mi in track.materials:
		if str(mi.get("mat", "")) != "concrete":
			continue
		var rec := {
			"name": "concrete",
			"texture": str(mi.get("tex", "")),
			"normal": str(mi.get("normal", "")),
			"orm": str(mi.get("orm", "")),
			"alpha": str(mi.get("alpha", "opaque")),
			"missing": bool(mi.get("missing", false)),
		}
		var mat := RenfsMesh.make_map_material(rec, {})
		if mat is StandardMaterial3D:
			(mat as StandardMaterial3D).uv1_scale = Vector3.ONE * float(mi.get("u_scale", 0.2))
		return mat
	var grey := StandardMaterial3D.new()
	grey.albedo_color = Color(0.55, 0.55, 0.57)
	grey.roughness = 0.85
	grey.cull_mode = BaseMaterial3D.CULL_DISABLED
	return grey


## A box around a centre, with the given size and orientation.
static func _box(bucket: Dictionary, centre: Vector3, size: Vector3,
		nx: float, nz: float, tx: float, tz: float) -> void:
	var lateral := Vector3(nx, 0.0, nz) * (size.x * 0.5)
	var along := Vector3(tx, 0.0, tz) * (size.z * 0.5)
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


static func _quad(bucket: Dictionary, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3) -> void:
	_triangle(bucket, p0, p1, p2)
	_triangle(bucket, p0, p2, p3)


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
	for p in [p0, p1, p2]:
		positions.append(p)
		normals.append(fn)
		uvs.append(Vector2(p.x, p.z))
	indices.append(base)
	indices.append(base + 2)
	indices.append(base + 1)
	faces.append(p0)
	faces.append(p2)
	faces.append(p1)
