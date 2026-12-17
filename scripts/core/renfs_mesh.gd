class_name RenfsMesh
extends RefCounted
## Loads the compact binary meshes produced by tools/build_assets.mjs.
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

## 车身材质。
##
## 换配色有两种完全不同的机制（见 CarSpecs.PAINT_SCHEMES 的注释）：
## - NFS5（gt1 / 356_1 / 914 / 996）：颜色烘焙在 page_N.png 图集里，车漆区是
##   **中性白底**（实测 210~232），所以只能对「涂装面」做乘法染色 ——
##   albedo_color 乘上贴图：白 → 目标色，烘焙的 AO 暗部跟着一起变暗。
##   涂装面在资产里是 paint: true 的 surface（构建时按 article.flags & 1 拆出来的），
##   尾翼、裙边、贴花这些副涂装件不在其中，保持原色 —— 和 NFS5 原版一致。
## - NFS6（m5）：车身所有零件共用一张 skin 图集，skins/ 下有 9 套原生配色，
##   换贴图就是换整车配色（连内饰、底盘一起换），与原版一致。
static func make_car_material(rec: Dictionary, cache: Dictionary, paint: Dictionary = {}) -> Material:
	var tex_key: String = str(rec.get("texture", "untextured"))
	# NFS5 车的面全是不透明；NFS6 的玻璃/灯罩带 trans/add 混合，同一张贴图要分成多个材质。
	var blend: String = str(rec.get("blend", "opaque"))
	var blend_alpha: float = float(rec.get("blend_alpha", 1.0))
	# NFS5 车贴图一张图集干两件事：alpha=0 的区域是「本该透明」的覆盖件（大灯、
	# 门把手、贴花 —— 它们都是独立的平板零件，悬在车皮外一两厘米），alpha>=77
	# 的区域是车漆的烘焙 AO。所以按 alpha 裁剪：全透明的抠掉，AO 暗部照常显示。
	# 阈值 0.25 卡在 0 与最暗的 AO(77/255≈0.30) 之间。
	var alpha_mode: String = str(rec.get("alpha", "opaque"))
	var is_paint: bool = bool(rec.get("paint", false))
	var is_skin: bool = bool(rec.get("skin", false))
	# NFS6：整车配色靠换 skin 图集实现（skin / skin_trans / skin_add 用同一张图）。
	var skin_tex: String = str(paint.get("skin_texture", ""))
	if is_skin and skin_tex != "":
		tex_key = skin_tex
	# NFS5：涂装面用乘法染色（贴图是中性白底，所以乘出来就是目标色）。
	var tint: Color = paint.get("tint", Color(1, 1, 1, 1))
	# 缓存键必须把 paint / skin 算进去：同一张贴图可能有「涂装面」和「副涂装面」
	# 两个 surface，它们的材质不能是同一个 —— 否则染了车身就把尾灯裙边一起染了。
	var key := "%s|%s|%.2f|%s|%s|%s" % [tex_key, blend, blend_alpha, alpha_mode,
		str(is_paint), str(is_skin)]
	if cache.has(key):
		return cache[key]
	var mat := StandardMaterial3D.new()
	mat.resource_name = str(rec.get("name", "car_mat"))
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.46
	mat.metallic = 0.12
	mat.metallic_specular = 0.5
	if alpha_mode == "cutout":
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		mat.alpha_scissor_threshold = 0.25
		# Godot 4 的 alpha scissor 阴影是随 transparency 自动生效的，没有 Godot 3
		# SpatialMaterial 的 alpha_scissor_shadow 这个属性；写上它只是没用的空操作，
		# 还会每建一个材质打一条「remapped parameter not found」警告。
	if blend == "trans" or blend == "add":
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
		mat.albedo_color = Color(1.0, 1.0, 1.0, blend_alpha)
		if blend == "add":
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		if blend == "trans":
			mat.roughness = 0.18
	var tex := load(tex_key) as Texture2D
	if tex != null:
		mat.albedo_texture = tex
	elif blend == "opaque":
		mat.albedo_color = Color(0.3, 0.3, 0.32)
	else:
		mat.albedo_texture = null
	# 涂装面上色放在最后：上面 blend 分支会写 albedo_color（混合模式要固定 alpha），
	# 涂装面都是不透明的（NFS5 没有带混合的车漆面），所以这里覆盖是安全的。
	if is_paint:
		mat.albedo_color = tint
	cache[key] = mat
	return mat

## Godot caps a single mesh at 256 surfaces; a level has one surface per
## material, so the big tracks have to be split over several meshes.
const MAX_SURFACES_PER_MESH := 256

## Builds ArrayMeshes from selected surface indices. Materials are created once per texture.
## Returns an array of meshes, each with at most MAX_SURFACES_PER_MESH surfaces.
static func _build_meshes(data: Dictionary, surface_ids: Array, kind: String, cache: Dictionary, paint: Dictionary = {}) -> Array:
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
		var mat: Material
		if kind == "map":
			mat = make_map_material(rec, cache)
		else:
			mat = make_car_material(rec, cache, paint)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	if mesh.get_surface_count() > 0:
		meshes.append(mesh)
	return meshes

## Builds one ArrayMesh from selected surface indices. Materials are created once per texture.
static func _build_mesh(data: Dictionary, surface_ids: Array, kind: String, cache: Dictionary, paint: Dictionary = {}) -> ArrayMesh:
	var meshes := _build_meshes(data, surface_ids, kind, cache, paint)
	return meshes[0] if meshes.size() > 0 else ArrayMesh.new()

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
	var meshes := _build_meshes(data, ids, "map", cache)
	var col: Dictionary = header.collision
	var faces: PackedVector3Array = payload.slice(int(col.offset), int(col.offset) + int(col.length)).to_vector3_array()
	return {"meshes": meshes, "collision_faces": faces, "header": header, "materials": cache}

## Returns { body_mesh, wheels: Array[{ name, axle, center, radius, width, mesh }], bounds, header }.
static func build_car(path: String, paint: Dictionary = {}) -> Dictionary:
	var data: Dictionary = load_binary(path)
	if data.is_empty():
		return {}
	var header: Dictionary = data.header
	var cache := {}
	var body_ids: Array = header.body.surfaces
	var body := _build_mesh(data, body_ids, "car", cache, paint)
	# 按 surface 顺序取一份材质引用（cache 命中就是同一个实例，不额外建材质）。
	# 门禁要逐面检查「涂装面上了色、轮子没上色」，只看汇总的 materials 字典不够。
	var body_mats: Array = []
	for sid in body_ids:
		body_mats.append(make_car_material(header.surfaces[int(sid)], cache, paint))
	var wheels: Array = []
	for wi in header.wheels:
		var wd: Dictionary = wi
		var wids: Array = wd.surfaces
		var wm := _build_mesh(data, wids, "car", cache, paint)
		wheels.append({
			"name": str(wd.name), "axle": str(wd.axle), "center": _vec3(wd.center),
			"radius": float(wd.radius), "width": float(wd.width), "mesh": wm,
		})
	return {"body_mesh": body, "wheels": wheels, "bounds": header.bounds, "header": header,
		"materials": cache, "body_materials": body_mats}

static func _vec3(a) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))
