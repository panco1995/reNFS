class_name TrackFeatures
extends RefCounted
## Builds the things the road runs **through** instead of past: bridges and
## tunnels.
##
## They are swept, not modelled, the same way the guardrail is: a cross-section
## is written as a polyline in the (lateral, height) plane and it is dragged
## along the route, so the bridge follows the road wherever the road goes and no
## artist has to draw one for every curve.
##
## The profile points are in metres from the centerline of the road (positive
## to the right of the driving direction) and metres above the road surface.

# ---------------------------------------------------------------- the bridge

## How deep the box girder hangs under the deck.
const GIRDER_DEPTH := 1.2
## How far the top of the girder sits below the road surface: the shoulder is
## 0.15 m down at the road's edge, and the girder has to stay under it.
const GIRDER_TOP := 0.2
## How far the girder is inset from the edge of the road.
const GIRDER_INSET := 0.4
## How much narrower the underside is than the top, on each side.
const GIRDER_TAPER := 0.35

## The parapet along the deck's edge: a low concrete wall, a bit wider than it
## is tall so it reads as a barrier and not as a fence.
const PARAPET_WIDTH := 0.32
const PARAPET_HEIGHT := 0.95
## The parapet starts a little below the shoulder, so it never floats.
const PARAPET_BASE := -0.15

## One column of a pier: its lateral width and its thickness along the road.
const PIER_SIZE := 1.2
const PIER_THICKNESS := 1.6
## A pier shorter than this is not built: the deck is already on the ground.
const PIER_MIN_HEIGHT := 0.5
## Where the columns stand across the road, as a fraction of the road's width
## from the centerline — two columns, one under each half of the deck.
const PIER_OFFSET := 0.25


## Builds the features of a track.
## Returns { meshes: Array[ArrayMesh], faces: PackedVector3Array, surfaces: int,
##           parts: Dictionary } — `parts` is the triangle count per part
## ("concrete", "rock", "lamp").
static func build(track: TrackData) -> Dictionary:
	if track == null or track.features.is_empty():
		return {}
	var buckets := {}
	for f in track.features:
		var type := str(f.get("type", ""))
		if type == "bridge":
			_bridge(track, f, buckets)
		elif type == "tunnel":
			_tunnel(track, f, buckets)
		elif type != "":
			push_warning("TrackFeatures: 不认识的特征类型 \"%s\"" % type)
	if buckets.is_empty():
		return {}
	return _finish(buckets, track)


# ---------------------------------------------------------------- the bridge

## A bridge: the box girder under the deck, its piers and its parapets.
static func _bridge(track: TrackData, f: Dictionary, buckets: Dictionary) -> void:
	var range_samples := _range(track, float(f.get("from_s", 0.0)), float(f.get("to_s", 0.0)))
	if range_samples.x < 0:
		return
	_girder(track, range_samples.x, range_samples.y, buckets)
	_parapets(track, f, range_samples.x, range_samples.y, buckets)
	_piers(track, f, buckets)


## The box girder: a closed box under the deck, dragged along the route.
static func _girder(track: TrackData, first: int, last: int, buckets: Dictionary) -> void:
	var sections: Array = []
	for i in range(first, last + 1):
		var ext := track.road_extent(i)
		var l := ext.x + GIRDER_INSET
		var r := ext.y - GIRDER_INSET
		var top := -GIRDER_TOP
		var bottom := -GIRDER_TOP - GIRDER_DEPTH
		# Counter-clockwise in the (lateral, height) plane: underside, right
		# flank, top, left flank.  The outward direction of each edge is the
		# hint the sweep uses to wind the faces so they face out of the box.
		sections.append([
			Vector2(l + GIRDER_TAPER, bottom),
			Vector2(r - GIRDER_TAPER, bottom),
			Vector2(r, top),
			Vector2(l, top),
		])
	var hints := [
		Vector2(0.0, -1.0),
		Vector2(1.0, -GIRDER_TAPER),
		Vector2(0.0, 1.0),
		Vector2(-1.0, -GIRDER_TAPER),
	]
	_sweep(_bucket(buckets, "concrete"), track, first, sections, hints)


## The parapets along the edges of the deck.
static func _parapets(track: TrackData, f: Dictionary, first: int, last: int,
		buckets: Dictionary) -> void:
	var railings := str(f.get("railings", "both"))
	if railings == "none":
		return
	var sides: Array = ["left", "right"] if railings == "both" else [railings]
	var bucket := _bucket(buckets, "concrete")
	var hints := [
		Vector2(0.0, -1.0),
		Vector2(1.0, 0.0),
		Vector2(0.0, 1.0),
		Vector2(-1.0, 0.0),
	]
	for side in sides:
		var sections: Array = []
		for i in range(first, last + 1):
			var ext := track.road_extent(i)
			var edge := ext.x if side == "left" else ext.y
			var lo := edge if side == "left" else edge - PARAPET_WIDTH
			var hi := lo + PARAPET_WIDTH
			sections.append([
				Vector2(lo, PARAPET_BASE),
				Vector2(hi, PARAPET_BASE),
				Vector2(hi, PARAPET_HEIGHT),
				Vector2(lo, PARAPET_HEIGHT),
			])
		_sweep(bucket, track, first, sections, hints)


## The piers: two columns under the deck at every pier position, from the
## girder down to the ground under the road.
static func _piers(track: TrackData, f: Dictionary, buckets: Dictionary) -> void:
	var piers: Array = f.get("piers", [])
	if piers.is_empty():
		return
	var bucket := _bucket(buckets, "concrete")
	for p in piers:
		var s := float(p)
		var i := _nearest_sample(track, s)
		if i < 0:
			continue
		var sm := track.sample(i)
		var s_at := float(sm.s)
		var ext := track.road_extent(i)
		var span := ext.y - ext.x
		if span < 1.5:
			continue
		var top := float(sm.y) - GIRDER_TOP - GIRDER_DEPTH + 0.05
		var nx := -float(sm.tz)
		var nz := float(sm.tx)
		# Two columns, one under each half of the deck, so the deck does not
		# look like it balances on a single leg.
		for sign in [-1.0, 1.0]:
			var lateral: float = float(sign) * span * PIER_OFFSET
			var bottom := track.across_road_y_at(s_at, lateral)
			var height := top - bottom
			if height < PIER_MIN_HEIGHT:
				continue
			var centre := Vector3(
				float(sm.x) + nx * lateral,
				(top + bottom) * 0.5,
				float(sm.z) + nz * lateral)
			_box(bucket, centre, Vector3(PIER_SIZE, height, PIER_THICKNESS), nx, nz, float(sm.tx), float(sm.tz))


# ---------------------------------------------------------------- the tunnel

## The springline of the arch: the vertical wall of the tunnel rises this far
## above the road before the curve of the arch begins.
const TUNNEL_WALL := 2.2
## How far the crown of the arch rises above the springline.
const TUNNEL_CROWN := 3.6
## How many segments the arch is drawn with.
const TUNNEL_ARCH := 10
## How thick the shell around the tunnel is: the mountain the road is cut
## through, seen from the outside.
const TUNNEL_SHELL := 2.2
## The tunnel wall starts a little under the shoulder of the road.
const TUNNEL_FLOOR := -0.2
## The lamp strip along each wall: how high it sits and how tall it is.
const TUNNEL_LAMP_LO := 1.75
const TUNNEL_LAMP_HI := 1.95


## A tunnel: the arch the driver drives through, a shell around it (the
## mountain), a portal at each end, and the lamps along the walls.
##
## The terrain beside the road is left alone: the tunnel is a shell around the
## road, not a hole cut into the ground, so it is built entirely here.
static func _tunnel(track: TrackData, f: Dictionary, buckets: Dictionary) -> void:
	var range_samples := _range(track, float(f.get("from_s", 0.0)), float(f.get("to_s", 0.0)))
	if range_samples.x < 0:
		return
	var first := range_samples.x
	var last := range_samples.y

	# The two sections at every sample: the inner arch (the wall the driver
	# sees) and the outer shell (the mountain).
	var inner: Array = []
	var outer: Array = []
	for i in range(first, last + 1):
		var sm := track.sample(i)
		var ext := track.road_extent(i)
		var cx := (ext.x + ext.y) * 0.5
		var hw := (ext.y - ext.x) * 0.5
		var section: Array = [Vector2(ext.x, TUNNEL_FLOOR), Vector2(ext.x, TUNNEL_WALL)]
		for k in range(1, TUNNEL_ARCH):
			var th := PI - float(k) * PI / float(TUNNEL_ARCH)
			section.append(Vector2(cx + hw * cos(th), TUNNEL_WALL + TUNNEL_CROWN * sin(th)))
		section.append(Vector2(ext.y, TUNNEL_WALL))
		section.append(Vector2(ext.y, TUNNEL_FLOOR))
		inner.append(section)

		# The shell stands outside the road and sinks into the ground at the
		# road's edge, so it meets the terrain without a visible seam.
		var ol := ext.x - TUNNEL_SHELL
		var og := ext.y + TUNNEL_SHELL
		var ohw := hw + TUNNEL_SHELL
		var base_l := track.terrain_surface_height(float(sm.s), TUNNEL_SHELL, "left") - 0.1
		var base_r := track.terrain_surface_height(float(sm.s), TUNNEL_SHELL, "right") - 0.1
		var shell: Array = [
			Vector2(ol, base_l),
			Vector2(ol, TUNNEL_WALL + TUNNEL_SHELL),
		]
		for k in range(1, TUNNEL_ARCH):
			var th2 := PI - float(k) * PI / float(TUNNEL_ARCH)
			shell.append(Vector2(cx + ohw * cos(th2),
				TUNNEL_WALL + TUNNEL_SHELL + (TUNNEL_CROWN + TUNNEL_SHELL) * sin(th2)))
		shell.append(Vector2(og, TUNNEL_WALL + TUNNEL_SHELL))
		shell.append(Vector2(og, base_r))
		outer.append(shell)

	# The wall faces the road, the shell faces away from it.  The sections run
	# from the left foot over the crown to the right foot, so the inward
	# direction of an edge is the edge turned a quarter to the right.
	var inward := _arch_hints(inner[0])
	var outward: Array = []
	for h in inward:
		var v: Vector2 = h
		outward.append(Vector2(-v.x, -v.y))
	_sweep(_bucket(buckets, "concrete"), track, first, inner, inward)
	_sweep(_bucket(buckets, "rock"), track, first, outer, outward)

	# The portals: a ring closing the space between the arch and the shell at
	# each end, facing out of the tunnel.
	var portal := _bucket(buckets, "concrete")
	for which in [0, inner.size() - 1]:
		var i := first + int(which)
		var sm := track.sample(i)
		var dir := Vector3(float(sm.tx), 0.0, float(sm.tz))
		var hint := -dir if int(which) == 0 else dir
		var a: Array = inner[which]
		var b: Array = outer[which]
		var ua := _profile_u(a)
		for j in range(a.size() - 1):
			var p0 := _point(track, i, a[j])
			var p1 := _point(track, i, a[j + 1])
			var p2 := _point(track, i, b[j + 1])
			var p3 := _point(track, i, b[j])
			_quad(portal, p0, p1, p2, p3, hint,
				Vector2(ua[j], 0.0), Vector2(ua[j + 1], 0.0),
				Vector2(ua[j + 1], 3.0), Vector2(ua[j], 3.0))

	# The lamps: a strip along each wall, a little inside the wall so it does
	# not fight with it.
	if bool(f.get("lights", true)):
		var lamp := _bucket(buckets, "lamp")
		for side in ["left", "right"]:
			var sections: Array = []
			for i in range(first, last + 1):
				var ext2 := track.road_extent(i)
				var x := ext2.x + 0.02 if side == "left" else ext2.y - 0.02
				sections.append([
					Vector2(x, TUNNEL_LAMP_LO),
					Vector2(x, TUNNEL_LAMP_HI),
				])
			var hint2 := Vector2(1.0, 0.0) if side == "left" else Vector2(-1.0, 0.0)
			_sweep(lamp, track, first, sections, [hint2])


## The inward direction of every segment of an arch section: the edge turned a
## quarter to the right in the (lateral, height) plane.
static func _arch_hints(section: Array) -> Array:
	var out: Array = []
	for j in range(section.size() - 1):
		var d: Vector2 = (section[j + 1] as Vector2) - (section[j] as Vector2)
		if d.length_squared() < 1e-9:
			out.append(Vector2(0.0, -1.0))
			continue
		out.append(Vector2(d.y, -d.x).normalized())
	return out


# ---------------------------------------------------------------- sweeping

## Drags a cross-section along the route between two samples.
##
## `sections` holds one profile per sample — an Array of Vector2, all with the
## same number of points, from the first sample of the range to the last one.
## `hints` is the outward direction of every segment in the (lateral, height)
## plane; the winding follows it so the faces are lit from the right side.
static func _sweep(bucket: Dictionary, track: TrackData, first: int,
		sections: Array, hints: Array) -> void:
	if sections.size() < 2:
		return
	for k in range(sections.size() - 1):
		var pa: Array = sections[k]
		var pb: Array = sections[k + 1]
		var ia := first + k
		var ib := first + k + 1
		var va := float(track.sample(ia).s)
		var vb := float(track.sample(ib).s)
		if pa.size() != pb.size():
			continue
		var ua := _profile_u(pa)
		var ub := _profile_u(pb)
		var sm := track.sample(ia)
		var nx := -float(sm.tz)
		var nz := float(sm.tx)
		for j in range(pa.size() - 1):
			var hint2: Vector2 = hints[j]
			var hint := Vector3(nx * hint2.x, hint2.y, nz * hint2.x)
			_quad(bucket,
				_point(track, ia, pa[j]), _point(track, ia, pa[j + 1]),
				_point(track, ib, pb[j + 1]), _point(track, ib, pb[j]),
				hint,
				Vector2(ua[j], va), Vector2(ua[j + 1], va),
				Vector2(ub[j + 1], vb), Vector2(ub[j], vb))


## The distance walked along a cross-section from its first point to every
## point: the u texture coordinate.
static func _profile_u(pts: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(pts.size())
	var acc := 0.0
	if pts.size() > 0:
		out[0] = 0.0
	for i in range(1, pts.size()):
		acc += (pts[i] as Vector2).distance_to(pts[i - 1])
		out[i] = acc
	return out


## A point of the world at a sample: `p` is metres from the centerline
## (positive to the right of the driving direction) and metres above the road.
static func _point(track: TrackData, index: int, p: Vector2) -> Vector3:
	var sm := track.sample(index)
	var nx := -float(sm.tz)
	var nz := float(sm.tx)
	return Vector3(
		float(sm.x) + nx * p.x,
		float(sm.y) + p.y,
		float(sm.z) + nz * p.x)


## The first and the last sample that lie inside [from_s, to_s], or (-1, -1)
## when too few of them do for a sweep.
static func _range(track: TrackData, from_s: float, to_s: float) -> Vector2i:
	var first := -1
	var last := -1
	for i in track.sample_count():
		var s := float(track.sample(i).s)
		if s < from_s - 1e-6:
			continue
		if s > to_s + 1e-6:
			break
		if first < 0:
			first = i
		last = i
	if first < 0 or last <= first:
		return Vector2i(-1, -1)
	return Vector2i(first, last)


## The sample closest to an arc length.
static func _nearest_sample(track: TrackData, s: float) -> int:
	if track.sample_count() == 0:
		return -1
	var br := track.bracket_at(s)
	if br.is_empty():
		return -1
	var ia := int(br.ia)
	var ib := int(br.ib)
	if ia == ib:
		return ia
	var t := float(br.t)
	return ia if t < 0.5 else ib


## One quad of a sweep: a winding that faces along the hint, flat normal, one
## uv per corner.
static func _quad(bucket: Dictionary, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3,
		hint: Vector3, uv0: Vector2, uv1: Vector2, uv2: Vector2, uv3: Vector2) -> void:
	var n := (p1 - p0).cross(p3 - p0)
	if n.length_squared() < 1e-12:
		return
	if n.dot(hint) < 0.0:
		var tp := p1
		p1 = p3
		p3 = tp
		var tu := uv1
		uv1 = uv3
		uv3 = tu
		n = (p1 - p0).cross(p3 - p0)
	# Godot's front faces wind clockwise as seen from the front: emitting the
	# triangles the other way round puts the front face on the side the hint
	# (and the normal) points to.
	_triangle(bucket, p0, p3, p1, uv0, uv3, uv1, n)
	_triangle(bucket, p1, p3, p2, uv1, uv3, uv2, n)


## A box around a centre, with the given size: lateral, vertical, along the
## road.  The faces are wound so their normals point out of the box.
static func _box(bucket: Dictionary, centre: Vector3, size: Vector3,
		nx: float, nz: float, tx: float, tz: float) -> void:
	var lat_dir := Vector3(nx, 0.0, nz)
	var along_dir := Vector3(tx, 0.0, tz)
	var lat := lat_dir * (size.x * 0.5)
	var along := along_dir * (size.z * 0.5)
	var up := Vector3(0.0, size.y * 0.5, 0.0)
	var c := [
		centre - lat - along - up,
		centre + lat - along - up,
		centre + lat + along - up,
		centre - lat + along - up,
		centre - lat - along + up,
		centre + lat - along + up,
		centre + lat + along + up,
		centre - lat + along + up,
	]
	var faces := [
		[0, 1, 2, 3, Vector3.DOWN],
		[4, 7, 6, 5, Vector3.UP],
		[0, 4, 5, 1, -along_dir],
		[1, 5, 6, 2, lat_dir],
		[2, 6, 7, 3, along_dir],
		[3, 7, 4, 0, -lat_dir],
	]
	for face in faces:
		var hint: Vector3 = face[4]
		var pts: Array = [c[face[0]], c[face[1]], c[face[2]], c[face[3]]]
		var uvs: Array = []
		for p in pts:
			var v: Vector3 = p
			if absf(hint.y) > 0.5:
				uvs.append(Vector2(v.dot(lat_dir), v.dot(along_dir)))
			else:
				uvs.append(Vector2(v.dot(along_dir) + v.dot(lat_dir), v.y))
		_quad(bucket, pts[0], pts[1], pts[2], pts[3], hint, uvs[0], uvs[1], uvs[2], uvs[3])


## One triangle with a flat normal.
static func _triangle(bucket: Dictionary, p0: Vector3, p1: Vector3, p2: Vector3,
		uv0: Vector2, uv1: Vector2, uv2: Vector2, n: Vector3) -> void:
	if n.length_squared() < 1e-12:
		return
	var positions: Array = bucket["positions"]
	var normals: Array = bucket["normals"]
	var uvs: Array = bucket["uvs"]
	var indices: Array = bucket["indices"]
	var faces: Array = bucket["faces"]
	var base := positions.size()
	var fn := n.normalized()
	for k in 3:
		positions.append([p0, p1, p2][k])
		normals.append(fn)
		uvs.append([uv0, uv1, uv2][k])
	indices.append(base)
	indices.append(base + 1)
	indices.append(base + 2)
	faces.append(p0)
	faces.append(p1)
	faces.append(p2)


# ---------------------------------------------------------------- output

static func _bucket(buckets: Dictionary, key: String) -> Dictionary:
	if not buckets.has(key):
		buckets[key] = {"positions": [], "normals": [], "uvs": [], "indices": [],
			"faces": [], "tris": 0}
	return buckets[key]


## Turns the buckets into a mesh (one surface per part) and collision faces.
static func _finish(buckets: Dictionary, track: TrackData) -> Dictionary:
	var mesh := ArrayMesh.new()
	var cache := {}
	var faces := PackedVector3Array()
	var parts := {}
	var surfaces := 0
	for key in buckets.keys():
		var bucket: Dictionary = buckets[key]
		var indices: Array = bucket["indices"]
		if indices.is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array(bucket["positions"])
		arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array(bucket["normals"])
		arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array(bucket["uvs"])
		arrays[Mesh.ARRAY_INDEX] = PackedInt32Array(indices)
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _material(track, str(key), cache))
		surfaces += 1
		parts[str(key)] = indices.size() / 3
		for f in bucket["faces"]:
			faces.append(f)
	var meshes: Array = []
	if surfaces > 0:
		meshes.append(mesh)
	return {"meshes": meshes, "faces": faces, "surfaces": surfaces, "parts": parts}


## The material of a part: "lamp" is an emissive strip; anything else is looked
## up by name in the materials of the track (concrete, rock), so the feature
## shares the textures the track already uses.
static func _material(track: TrackData, name: String, cache: Dictionary) -> Material:
	if name == "lamp":
		var lamp := StandardMaterial3D.new()
		lamp.albedo_color = Color(0.95, 0.88, 0.66)
		lamp.emission_enabled = true
		lamp.emission = Color(1.0, 0.86, 0.55)
		lamp.emission_energy_multiplier = 2.5
		lamp.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lamp.cull_mode = BaseMaterial3D.CULL_DISABLED
		return lamp
	for mi in track.materials:
		if str(mi.get("mat", "")) == name:
			var rec := {
				"name": name,
				"texture": str(mi.get("tex", "")),
				"normal": str(mi.get("normal", "")),
				"orm": str(mi.get("orm", "")),
				"alpha": str(mi.get("alpha", "opaque")),
				"missing": bool(mi.get("missing", false)),
			}
			var mat := RenfsMesh.make_map_material(rec, cache)
			if mat is StandardMaterial3D:
				(mat as StandardMaterial3D).uv1_scale = Vector3.ONE * float(mi.get("u_scale", 0.2))
			return mat
	# A name the track does not define: plain grey concrete rather than a hole.
	var grey := StandardMaterial3D.new()
	grey.albedo_color = Color(0.55, 0.55, 0.57)
	grey.roughness = 0.85
	grey.cull_mode = BaseMaterial3D.CULL_DISABLED
	return grey
