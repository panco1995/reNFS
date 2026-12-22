class_name TrackLines
extends RefCounted
## The start line and the finish line of a track: a chequered band painted
## across the road.
##
## The band is painted on the road's own surface: it reuses the quads the
## road is built from (TrackBuilder.surface), so the paint lies on the
## asphalt instead of hovering over it — the cross-section of the road is
## not a straight line across, and a band that computes its own height ends
## up floating over the kerbs.
##
## The paint is visual only: it is not part of the collision mesh, so it does
## not change where the car drives.
##
## The band is three strips: a white line, the chequered middle, a white
## line. The chequered middle is exactly one texture tile long, so the
## squares come out square.

## The edge of one chequer square (m).
const SQUARE := 0.8
## One texture tile covers two squares.
const TILE := SQUARE * 2.0
## The white line along each edge of the band (m).
const STRIPE := 0.3
## The length of the whole band along the road (m).
const BAND := TILE + STRIPE * 2.0
## How far apart the stations along the band are (m).
const STATION := 0.4
## The paint sits a hair above the asphalt (m).
const LIFT := 0.012

## The chequer texture, built once.
static var _checker_tex: ImageTexture = null


## Builds the start and the finish band of a track.
##
## Returns { mesh: ArrayMesh, bands: Array }. The bands describe where the
## paint is (the arc range and the lateral range), for the gate.
static func build(track: TrackData) -> Dictionary:
	if track == null or track.sample_count() < 2:
		return {}
	var start_s := _start_arc(track)
	var end_s := float(track.sample(track.sample_count() - 1).s)
	# The start band sits on the start line — the car spawns on it. The
	# finish band ends where the route ends, so all of it stays on the
	# rebuilt road.
	var bands: Array = [
		{"name": "start", "s0": start_s - BAND * 0.5, "s1": start_s + BAND * 0.5},
		{"name": "finish", "s0": end_s - BAND, "s1": end_s},
	]
	var chequer := _surface(track, bands, true)
	var white := _surface(track, bands, false)
	if chequer.is_empty() and white.is_empty():
		return {}
	var mesh := ArrayMesh.new()
	if not chequer.is_empty():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, chequer)
		mesh.surface_set_material(0, _chequer_material())
	if not white.is_empty():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, white)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _white_material())
	return {"mesh": mesh, "bands": bands}


## The arc length of the start line: the centerline sample the start point
## sits on.
static func _start_arc(track: TrackData) -> float:
	var i := track.nearest_centre(track.start_point)
	if i < 0:
		return 0.0
	return float(track.sample(i).s)


# ---------------------------------------------------------------- the band

## The three strips of a band: a white line, the chequered middle, a white
## line. The chequered middle is exactly one tile long, so the squares come
## out square.
static func _strips(s0: float, s1: float) -> Array:
	return [
		{"s0": s0, "s1": s0 + STRIPE, "chequer": false},
		{"s0": s0 + STRIPE, "s1": s1 - STRIPE, "chequer": true},
		{"s0": s1 - STRIPE, "s1": s1, "chequer": false},
	]


# ---------------------------------------------------------------- the meshes

## The arrays of one of the two surfaces: the chequered middle of the bands
## and the white lines along their edges.
static func _surface(track: TrackData, bands: Array, chequer: bool) -> Array:
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for band in bands:
		_emit_band(track, band, chequer, positions, normals, uvs, indices)
	if indices.is_empty():
		return []
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


## Puts the quads of one band into the arrays of its surface.
static func _emit_band(track: TrackData, band: Dictionary, chequer: bool,
		positions: PackedVector3Array, normals: PackedVector3Array,
		uvs: PackedVector2Array, indices: PackedInt32Array) -> void:
	var s0 := float(band.get("s0", 0.0))
	var s1 := float(band.get("s1", 0.0))
	var road: Dictionary = TrackBuilder.surface(track, s0, s1)
	var cells: Array = road.get("cells", [])
	if cells.is_empty():
		return

	# The lateral range of the band, for the gate.
	var left := INF
	var right := -INF
	for cell in cells:
		left = minf(left, float(cell.get("c0", 0.0)))
		right = maxf(right, float(cell.get("c1", 0.0)))
	band["lateral_left"] = left
	band["lateral_right"] = right

	for cell in cells:
		var sa := float(cell.get("sa", 0.0))
		var sb := float(cell.get("sb", 0.0))
		var span := sb - sa
		if span < 1e-6:
			continue
		var a0: Vector3 = cell.get("a0", {}).get("pos", Vector3.ZERO)
		var a1: Vector3 = cell.get("a1", {}).get("pos", Vector3.ZERO)
		var b0: Vector3 = cell.get("b0", {}).get("pos", Vector3.ZERO)
		var b1: Vector3 = cell.get("b1", {}).get("pos", Vector3.ZERO)
		var c0 := float(cell.get("c0", 0.0))
		var c1 := float(cell.get("c1", 0.0))
		for strip in _strips(s0, s1):
			if bool(strip.chequer) != chequer:
				continue
			var lo := maxf(sa, float(strip.s0))
			var hi := minf(sb, float(strip.s1))
			if hi - lo < 1e-6:
				continue
			var n := maxi(1, int(ceil((hi - lo) / STATION)))
			# The texture coordinate of the chequered middle: one texture
			# tile covers the whole strip, so the squares are square and
			# the pattern lines up with the edges of the road.
			var v_ref := float(strip.s0)
			for i in range(n):
				var t0 := (lerpf(lo, hi, float(i) / float(n)) - sa) / span
				var t1 := (lerpf(lo, hi, float(i + 1) / float(n)) - sa) / span
				var l0 := a0.lerp(b0, t0)
				var r0 := a1.lerp(b1, t0)
				var l1 := a0.lerp(b0, t1)
				var r1 := a1.lerp(b1, t1)
				l0.y += LIFT
				r0.y += LIFT
				l1.y += LIFT
				r1.y += LIFT
				var u0 := (c0 - left) / TILE
				var u1 := (c1 - left) / TILE
				var v0 := (lerpf(lo, hi, float(i) / float(n)) - v_ref) / TILE
				var v1 := (lerpf(lo, hi, float(i + 1) / float(n)) - v_ref) / TILE
				# The normal of the paint: the cross slope of the road, not
				# straight up.
				var across := r0 - l0
				var along := l1 - l0
				var nrm := across.cross(along)
				if nrm.length_squared() < 1e-12:
					nrm = Vector3.UP
				nrm = nrm.normalized()
				if nrm.y < 0.0:
					nrm = -nrm
				var base := positions.size()
				positions.append(l0)
				positions.append(r0)
				positions.append(r1)
				positions.append(l1)
				normals.append(nrm)
				normals.append(nrm)
				normals.append(nrm)
				normals.append(nrm)
				if chequer:
					uvs.append(Vector2(u0, v0))
					uvs.append(Vector2(u1, v0))
					uvs.append(Vector2(u1, v1))
					uvs.append(Vector2(u0, v1))
				else:
					uvs.append(Vector2.ZERO)
					uvs.append(Vector2.ZERO)
					uvs.append(Vector2.ZERO)
					uvs.append(Vector2.ZERO)
				# Wound so the front face points the way the normal does
				# (Godot's front faces are clockwise as seen from the front).
				indices.append(base)
				indices.append(base + 2)
				indices.append(base + 1)
				indices.append(base)
				indices.append(base + 3)
				indices.append(base + 2)


# ---------------------------------------------------------------- the materials

## The chequered paint: two black and two white squares, with a bit of wear
## so it does not look like a decal.
static func _chequer_material() -> Material:
	var mat := StandardMaterial3D.new()
	mat.resource_name = "line_chequer"
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.texture_repeat = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.86
	mat.metallic = 0.0
	mat.metallic_specular = 0.15
	mat.albedo_texture = _chequer_texture()
	return mat


## The white paint along the edges of the band.
static func _white_material() -> Material:
	var mat := StandardMaterial3D.new()
	mat.resource_name = "line_white"
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.86
	mat.metallic = 0.0
	mat.metallic_specular = 0.15
	mat.albedo_color = Color(0.93, 0.93, 0.90)
	return mat


## The chequer texture: two squares in each direction, so one tile is two
## squares across and the squares stay square whatever the road width is.
static func _chequer_texture() -> ImageTexture:
	if _checker_tex != null:
		return _checker_tex
	var px := 32
	var img := Image.create(px * 2, px * 2, true, Image.FORMAT_RGB8)
	img.fill(Color(0.05, 0.05, 0.06))
	# The two white squares, each a bit dirtier than the last.
	img.fill_rect(Rect2i(0, 0, px, px), Color(0.95, 0.95, 0.92))
	img.fill_rect(Rect2i(px, px, px, px), Color(0.88, 0.88, 0.85))
	img.generate_mipmaps()
	_checker_tex = ImageTexture.create_from_image(img)
	return _checker_tex
