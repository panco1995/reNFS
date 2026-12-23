class_name TrackTraffic
extends RefCounted
## The background traffic on the parallel highways: cars driving along the
## highway, both ways, at a constant speed.
##
## The traffic is **scenery** — it lives on the highway, twelve metres above
## the race route, where the player never gets.  It is drawn with MultiMeshes
## (one per body colour) and moved every frame by the session, so it costs a
## handful of draw calls and no physics.
##
## The cars are simple boxes: a body, a cabin, four wheels, a red tail light
## and a white head light.  A background car that a player can never reach does
## not need a detailed model, but it has to read as a car from the race route
## — a coloured block with lights does.

## The size of a car: length, width, and the height of its body and cabin.
const CAR_LENGTH := 4.4
const CAR_WIDTH := 1.86
const BODY_HEIGHT := 0.78
const CABIN_LENGTH := 2.3
const CABIN_WIDTH := 1.62
const CABIN_HEIGHT := 0.62
## The wheels: radius and width.
const WHEEL_RADIUS := 0.33
const WHEEL_WIDTH := 0.24
## How far the body sits above the road.
const RIDE_HEIGHT := 0.12

## The colours the cars are painted in.
const COLORS := [
	Color(0.74, 0.76, 0.80),
	Color(0.13, 0.14, 0.17),
	Color(0.26, 0.34, 0.52),
	Color(0.48, 0.15, 0.13),
	Color(0.22, 0.26, 0.28),
]


## Builds the traffic of a track.
## Returns one entry per highway that has traffic:
##   { id, route: TrackData, length: float, cars: Array }
## Every car is { s, lane, dir, speed, color }: its arc length along the
## highway, the lateral offset of its lane (positive = the right of the
## driving direction), the direction it drives (+1 / -1), its speed and the
## index of its colour.
##
## The placing is deterministic: the same track always has the same traffic.
static func build(track: TrackData) -> Array:
	var out: Array = []
	if track == null or not track.has_highways():
		return out
	var routes := track.highway_routes()
	for k in track.highways.size():
		if k >= routes.size():
			continue
		var info: Dictionary = track.highways[k]
		var cfg: Dictionary = info.get("traffic", {})
		if cfg.is_empty():
			continue
		var count := int(cfg.get("count", 0))
		if count <= 0:
			continue
		var route: TrackData = routes[k]
		var length := float(route.length)
		if length < 20.0:
			continue
		var speed := float(cfg.get("speed", 22.0))
		var lane := float(cfg.get("lane_offset", 2.4))
		var direction := str(cfg.get("direction", "both"))
		var rng := RandomNumberGenerator.new()
		rng.seed = absi(hash("%s|traffic" % str(info.get("id", "highway")))) % 2147483647
		var cars: Array = []
		for i in count:
			# Right-hand traffic: the cars going with the route drive on its
			# right, the ones coming towards it on its left.
			var forward := true
			if direction == "both":
				forward = (i % 2) == 0
			elif direction == "backward":
				forward = false
			var s := (float(i) / float(count)) * length + rng.randf_range(-6.0, 6.0)
			cars.append({
				"s": fposmod(s, length),
				"lane": lane if forward else -lane,
				"dir": 1.0 if forward else -1.0,
				"speed": speed * rng.randf_range(0.92, 1.08),
				"color": rng.randi() % COLORS.size(),
			})
		out.append({
			"id": str(info.get("id", "highway")),
			"route": route,
			"length": length,
			"cars": cars,
		})
	return out


## The transform of a car at an arc length of the route: on its lane, on the
## road surface, facing the way it drives.
static func car_xform(route: TrackData, s: float, lane: float, dir: float) -> Transform3D:
	var br := route.bracket_at(s)
	if br.is_empty():
		return Transform3D.IDENTITY
	var ia := int(br.ia)
	var ib := int(br.ib)
	var t := float(br.t)
	var sa := route.sample(ia)
	var sb := route.sample(ib)
	var x := lerpf(float(sa.x), float(sb.x), t)
	var z := lerpf(float(sa.z), float(sb.z), t)
	var tx := lerpf(float(sa.tx), float(sb.tx), t)
	var tz := lerpf(float(sa.tz), float(sb.tz), t)
	var l := sqrt(tx * tx + tz * tz)
	if l < 1e-6:
		return Transform3D.IDENTITY
	tx /= l
	tz /= l
	# The lateral axis points to the right of the driving direction.
	var nx := -tz
	var nz := tx
	var y := route.road_height_at(ia, lane)
	var pos := Vector3(x + nx * lane, y, z + nz * lane)
	# The car's nose points along the route (its local +Z), or against it when
	# it drives the other way.
	var yaw := atan2(tx, tz)
	if dir < 0.0:
		yaw += PI
	return Transform3D(Basis(Vector3.UP, yaw), pos)


## The mesh of a car in the given body colour: five surfaces — the body, the
## cabin glass, the wheels, the tail lights and the head lights.
static func car_mesh(color: Color) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var body := _bucket()
	_box(body, Vector3(0.0, RIDE_HEIGHT + BODY_HEIGHT * 0.5, 0.0),
		Vector3(CAR_WIDTH, BODY_HEIGHT, CAR_LENGTH))
	_box(body, Vector3(0.0, RIDE_HEIGHT + BODY_HEIGHT + CABIN_HEIGHT * 0.5 - 0.06, -0.15),
		Vector3(CABIN_WIDTH, CABIN_HEIGHT, CABIN_LENGTH))
	_surface(mesh, body, _material(color, 0.35, 0.1))

	var glass := _bucket()
	_box(glass, Vector3(0.0, RIDE_HEIGHT + BODY_HEIGHT + CABIN_HEIGHT * 0.5 - 0.06, -0.15),
		Vector3(CABIN_WIDTH + 0.02, CABIN_HEIGHT * 0.62, CABIN_LENGTH + 0.02))
	_surface(mesh, glass, _material(Color(0.10, 0.12, 0.16), 0.12, 0.0))

	var wheels := _bucket()
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_box(wheels,
				Vector3(sx * (CAR_WIDTH * 0.5 - WHEEL_WIDTH * 0.5), WHEEL_RADIUS,
					sz * (CAR_LENGTH * 0.5 - CAR_LENGTH * 0.22)),
				Vector3(WHEEL_WIDTH, WHEEL_RADIUS * 2.0, WHEEL_RADIUS * 2.0))
	_surface(mesh, wheels, _material(Color(0.06, 0.06, 0.07), 0.85, 0.0))

	var tail := _bucket()
	for sx in [-0.55, 0.55]:
		_box(tail, Vector3(sx, RIDE_HEIGHT + BODY_HEIGHT * 0.75, -CAR_LENGTH * 0.5 - 0.02),
			Vector3(0.34, 0.16, 0.06))
	_surface(mesh, tail, _emissive(Color(0.85, 0.08, 0.06), 2.0))

	var head := _bucket()
	for sx in [-0.55, 0.55]:
		_box(head, Vector3(sx, RIDE_HEIGHT + BODY_HEIGHT * 0.75, CAR_LENGTH * 0.5 + 0.02),
			Vector3(0.34, 0.16, 0.06))
	_surface(mesh, head, _emissive(Color(0.95, 0.93, 0.82), 2.5))

	return mesh


static func _material(color: Color, roughness: float, metallic: float) -> Material:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


static func _emissive(color: Color, energy: float) -> Material:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	mat.roughness = 0.4
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


static func _bucket() -> Dictionary:
	return {"positions": [], "normals": [], "uvs": [], "indices": []}


## Adds one box to a bucket: six quads, one flat normal each.
static func _box(bucket: Dictionary, center: Vector3, size: Vector3) -> void:
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	var c := [
		center + Vector3(-hx, -hy, -hz), center + Vector3(hx, -hy, -hz),
		center + Vector3(hx, -hy, hz), center + Vector3(-hx, -hy, hz),
		center + Vector3(-hx, hy, -hz), center + Vector3(hx, hy, -hz),
		center + Vector3(hx, hy, hz), center + Vector3(-hx, hy, hz),
	]
	var quads := [
		[0, 1, 2, 3], [4, 7, 6, 5], [0, 4, 5, 1],
		[1, 5, 6, 2], [2, 6, 7, 3], [3, 7, 4, 0],
	]
	for q in quads:
		_quad(bucket, c[q[0]], c[q[1]], c[q[2]], c[q[3]])


static func _quad(bucket: Dictionary, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3) -> void:
	var n := (p1 - p0).cross(p3 - p0)
	if n.length_squared() < 1e-12:
		return
	var fn := n.normalized()
	var positions: Array = bucket["positions"]
	var normals: Array = bucket["normals"]
	var uvs: Array = bucket["uvs"]
	var indices: Array = bucket["indices"]
	var base := positions.size()
	for p in [p0, p1, p2, p3]:
		positions.append(p)
		normals.append(fn)
		uvs.append(Vector2(p.x, p.z))
	indices.append(base)
	indices.append(base + 2)
	indices.append(base + 1)
	indices.append(base)
	indices.append(base + 3)
	indices.append(base + 2)


static func _surface(mesh: ArrayMesh, bucket: Dictionary, material: Material) -> void:
	var indices: Array = bucket["indices"]
	if indices.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array(bucket["positions"])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array(bucket["normals"])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array(bucket["uvs"])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array(indices)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(mesh.get_surface_count() - 1, material)
