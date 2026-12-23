class_name RenfsMesh
extends RefCounted
## The materials of a track: one PBR material per texture, cached by the
## textures it is built from.
##
## The meshes themselves are generated at runtime — the road, the terrain, the
## structures, the vegetation. The imported NFS5 maps are gone (M7), so there is
## no binary mesh loader left here.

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
		# 地形是**一条没有底面的带子**：双面渲染时，从下方看会看到整片地面
		# 翻到天上（实测是路左 340 m 外那块 450×79×55 m 的地形带，在天空里
		# 挂着一块半透明的大板）。地形的三角形朝向是一致的，剔背面即可 ——
		# 从下往上看会「透」过去，但那种视角本来就该看到天。
		mat.cull_mode = BaseMaterial3D.CULL_BACK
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
