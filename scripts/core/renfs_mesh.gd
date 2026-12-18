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

static func make_map_material(rec: Dictionary, cache: Dictionary) -> Material:
	var key: String = str(rec.get("texture", "untextured"))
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
	var missing := bool(rec.get("missing", false)) or key.ends_with("untextured")
	if missing:
		mat.albedo_color = Color(0.24, 0.25, 0.27)
	else:
		var tex := load(key) as Texture2D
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
	cache[key] = mat
	return mat

## Godot caps a single mesh at 256 surfaces; a level has one surface per
## material, so the big tracks have to be split over several meshes.
const MAX_SURFACES_PER_MESH := 256

## Builds ArrayMeshes from selected surface indices. Materials are created once per texture.
## Returns an array of meshes, each with at most MAX_SURFACES_PER_MESH surfaces.
static func _build_meshes(data: Dictionary, surface_ids: Array, cache: Dictionary) -> Array:
	var header: Dictionary = data.header
	var payload: PackedByteArray = data.payload
	var meshes: Array = []
	var mesh := ArrayMesh.new()
	var all_surfaces: Array = header.surfaces
	for sid in surface_ids:
		if mesh.get_surface_count() >= MAX_SURFACES_PER_MESH:
			meshes.append(mesh)
			mesh = ArrayMesh.new()
		var rec: Dictionary = all_surfaces[int(sid)]
		var arrays := _surface_arrays(payload, rec)
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mat := make_map_material(rec, cache)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	if mesh.get_surface_count() > 0:
		meshes.append(mesh)
	return meshes

## Returns { meshes, collision_faces, header, materials }.
## collision_faces is a PackedVector3Array with 3 points per triangle.
## meshes is a list of ArrayMesh: a level has one surface per material and
## Godot only allows 256 surfaces per mesh.
static func build_map(path: String) -> Dictionary:
	var data: Dictionary = load_binary(path)
	if data.is_empty():
		return {}
	var header: Dictionary = data.header
	var payload: PackedByteArray = data.payload
	var cache := {}
	var ids: Array = range(header.surfaces.size())
	var meshes := _build_meshes(data, ids, cache)
	var col: Dictionary = header.collision
	var faces: PackedVector3Array = payload.slice(int(col.offset), int(col.offset) + int(col.length)).to_vector3_array()
	return {"meshes": meshes, "collision_faces": faces, "header": header, "materials": cache}
