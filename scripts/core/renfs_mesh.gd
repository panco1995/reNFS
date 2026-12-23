class_name RenfsMesh
extends RefCounted
## Loads the compact binary meshes produced by tools/build_assets.mjs (maps).
## The generated files keep positions / normals / UVs / indices in separate
## ready-to-read blocks so Godot can upload them without slow GDScript loops.

const MAGIC := "RENFSBIN"

static func load_binary(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("RenfsMesh: cannot open %s" % path)
		return {}
	var magic := f.get_buffer(8).get_string_from_ascii()
	if magic != MAGIC:
		push_error("RenfsMesh: bad magic in %s" % path)
		return {}
	var header_len := f.get_32()
	var payload_offset := f.get_32()
	var header_json := f.get_buffer(header_len).get_string_from_utf8()
	var parsed = JSON.parse_string(header_json)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("RenfsMesh: bad header in %s" % path)
		return {}
	f.seek(payload_offset)
	var payload := f.get_buffer(f.get_length() - payload_offset)
	return {"header": parsed, "payload": payload, "path": path}

static func _surface_arrays(payload: PackedByteArray, rec: Dictionary) -> Array:
	var vcount := int(rec.vcount)
	var icount := int(rec.icount)
	var pos := payload.slice(int(rec.pos), int(rec.pos) + vcount * 12).to_vector3_array()
	var nrm := payload.slice(int(rec.nrm), int(rec.nrm) + vcount * 12).to_vector3_array()
	var uv := payload.slice(int(rec.uv), int(rec.uv) + vcount * 8).to_vector2_array()
	var idx := payload.slice(int(rec.idx), int(rec.idx) + icount * 4).to_int32_array()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = pos
	arrays[Mesh.ARRAY_NORMAL] = nrm
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = idx
	return arrays

## `triplanar` projects the textures from the three world axes instead of the
## mesh UVs: the ground around the road is a steep, folded corridor whose UVs
## (a flat x/z projection) stretch into streaks on a cliff — a triplanar
## projection keeps the texture the same size on every face.  The road keeps
## its UVs: the lane lines have to stay where the road builder put them.
static func make_map_material(rec: Dictionary, cache: Dictionary, triplanar := false) -> Material:
	var tex_path := str(rec.get("texture", "untextured"))
	if tex_path == "":
		tex_path = "untextured"
	# The normal and the packed map are part of the identity of a material:
	# the same albedo with another normal is another material — and so is the
	# same texture projected by UV or by triplanar.
	var key := "%s|%s|%s%s" % [
		tex_path, str(rec.get("normal", "")), str(rec.get("orm", "")),
		"|tri" if triplanar else "",
	]
	if cache.has(key):
		return cache[key]
	var mat := StandardMaterial3D.new()
	mat.resource_name = str(rec.get("name", "map_mat"))
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.92
	mat.metallic = 0.0
	mat.metallic_specular = 0.18
	if triplanar:
		# World-space triplanar: the projection follows the world position, so
		# neighbouring strips of the ground share the same texture space and
		# the seams between them disappear.  uv1_scale still sets the tile size
		# (the caller sets it right after this returns).
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
	var missing := bool(rec.get("missing", false)) or tex_path == "untextured"
	if missing:
		mat.albedo_color = Color(0.24, 0.25, 0.27)
	else:
		var tex := load(tex_path) as Texture2D
		if tex != null:
			mat.albedo_texture = tex
		else:
			mat.albedo_color = Color(0.24, 0.25, 0.27)
		var alpha_mode := str(rec.get("alpha", "opaque"))
		if alpha_mode == "cutout":
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			mat.alpha_scissor_threshold = 0.38
		elif alpha_mode == "blend":
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	# The normal map: OpenGL convention, the way Poly Haven ships them.
	var normal_path := str(rec.get("normal", ""))
	if normal_path != "":
		var ntex := load(normal_path) as Texture2D
		if ntex != null:
			mat.normal_enabled = true
			mat.normal_texture = ntex
	# The packed map: occlusion, roughness and metallic in the red, green and
	# blue channel — Godot reads every map from its own channel.
	var orm_path := str(rec.get("orm", ""))
	if orm_path != "":
		var otex := load(orm_path) as Texture2D
		if otex != null:
			mat.ao_enabled = true
			mat.ao_texture = otex
			mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
			mat.roughness_texture = otex
			mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
			mat.metallic_texture = otex
			mat.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
			# The maps multiply the values, so the values have to be able to
			# make a surface rough or metal — not scale it down.
			mat.roughness = 1.0
			mat.metallic = 1.0
	cache[key] = mat
	return mat

## Godot caps a single mesh at 256 surfaces; a level has one surface per
## material, so the big tracks have to be split over several meshes.
const MAX_SURFACES_PER_MESH := 256

## Builds ArrayMeshes from selected surface indices. Materials are created once per texture.
## Returns { meshes, faces }: the meshes are split over several ArrayMesh (Godot
## allows 256 surfaces per mesh) and `faces` holds the collision triangles of
## the surfaces that are not alpha-blended — only when `filter` is given, since
## the unfiltered path uses the precomputed collision block.
##
## `filter` is optional: a Callable (surface_name, centroid) -> bool that
## decides per triangle whether it stays. Dropped triangles leave the mesh and
## the collision, which is how the road that the track model rebuilds is taken
## out of the scenery.
static func _build_meshes(data: Dictionary, surface_ids: Array, cache: Dictionary, filter: Callable = Callable()) -> Dictionary:
	var header: Dictionary = data.header
	var payload: PackedByteArray = data.payload
	var meshes: Array = []
	var mesh := ArrayMesh.new()
	var faces := PackedVector3Array()
	var all_surfaces: Array = header.surfaces
	for sid in surface_ids:
		if mesh.get_surface_count() >= MAX_SURFACES_PER_MESH:
			meshes.append(mesh)
			mesh = ArrayMesh.new()
		var rec: Dictionary = all_surfaces[int(sid)]
		var arrays := _surface_arrays(payload, rec)
		if filter.is_valid():
			arrays = _filter_arrays(rec, arrays, filter)
			var fidx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			if fidx.is_empty():
				continue
			# The alpha-blended decoration sheets should not block driving.
			if str(rec.get("alpha", "opaque")) != "blend":
				var fpos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				for t in range(0, fidx.size(), 3):
					faces.append(fpos[fidx[t]])
					faces.append(fpos[fidx[t + 1]])
					faces.append(fpos[fidx[t + 2]])
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mat := make_map_material(rec, cache)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	if mesh.get_surface_count() > 0:
		meshes.append(mesh)
	return {"meshes": meshes, "faces": faces}

## Drops the triangles the filter rejects and compacts the vertex arrays.
## The vertex remap is a flat array, not a dictionary: the filter runs over
## every triangle of the imported model (65k on the big tracks), and a
## dictionary lookup per triangle corner is the dominant cost.
static func _filter_arrays(rec: Dictionary, arrays: Array, filter: Callable) -> Array:
	var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var nrm: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var out_pos := PackedVector3Array()
	var out_nrm := PackedVector3Array()
	var out_uv := PackedVector2Array()
	var out_idx := PackedInt32Array()
	var remap := PackedInt32Array()
	remap.resize(pos.size())
	remap.fill(-1)
	var name := str(rec.get("name", ""))
	for t in range(0, idx.size(), 3):
		var a := idx[t]
		var b := idx[t + 1]
		var c := idx[t + 2]
		var centroid := (pos[a] + pos[b] + pos[c]) / 3.0
		if not bool(filter.call(name, centroid)):
			continue
		if remap[a] < 0:
			remap[a] = out_pos.size()
			out_pos.append(pos[a])
			out_nrm.append(nrm[a])
			out_uv.append(uv[a])
		if remap[b] < 0:
			remap[b] = out_pos.size()
			out_pos.append(pos[b])
			out_nrm.append(nrm[b])
			out_uv.append(uv[b])
		if remap[c] < 0:
			remap[c] = out_pos.size()
			out_pos.append(pos[c])
			out_nrm.append(nrm[c])
			out_uv.append(uv[c])
		out_idx.append(remap[a])
		out_idx.append(remap[b])
		out_idx.append(remap[c])
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = out_pos
	out[Mesh.ARRAY_NORMAL] = out_nrm
	out[Mesh.ARRAY_TEX_UV] = out_uv
	out[Mesh.ARRAY_INDEX] = out_idx
	return out

## Returns { meshes, collision_faces, header, materials }.
## collision_faces is a PackedVector3Array with 3 points per triangle.
## meshes is a list of ArrayMesh: a level has one surface per material and
## Godot only allows 256 surfaces per mesh.
##
## `filter` (optional) is a Callable (surface_name, centroid) -> bool; the
## triangles it rejects are left out of both the mesh and the collision.
static func build_map(path: String, filter: Callable = Callable()) -> Dictionary:
	var data: Dictionary = load_binary(path)
	if data.is_empty():
		return {}
	var header: Dictionary = data.header
	var payload: PackedByteArray = data.payload
	var cache := {}
	var ids: Array = range(header.surfaces.size())
	var built := _build_meshes(data, ids, cache, filter)
	var meshes: Array = built.meshes
	var faces: PackedVector3Array = built.faces
	if not filter.is_valid():
		# The precomputed collision block is cheaper than rebuilding it from
		# the surfaces — it is only usable when nothing was filtered out.
		var col: Dictionary = header.collision
		faces = payload.slice(int(col.offset), int(col.offset) + int(col.length)).to_vector3_array()
	return {"meshes": meshes, "collision_faces": faces, "header": header, "materials": cache}
