extends SceneTree
## Renders menu art: transparent-background car cutouts and top-down road maps.
## Usage: godot --path . --script res://tools/render_art.gd
##        只重渲车辆缩略图：godot --path . --script res://tools/render_art.gd -- cars

const OUT_DIR := "res://generated/ui"

func _initialize() -> void:
	_run()

func _run() -> void:
	await process_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var args := OS.get_cmdline_user_args()
	var only_tracks := args.has("tracks")
	if not only_tracks:
		await _render_car("gt1", Vector2i(900, 520), Vector3(4.6, 1.75, -5.5), Vector3(0.0, 0.52, 0.0), 25.0)
		await _render_car("996", Vector2i(900, 520), Vector3(4.7, 1.80, -5.6), Vector3(0.0, 0.55, 0.0), 25.0)
		await _render_car("f40", Vector2i(900, 520), Vector3(4.5, 1.70, -5.4), Vector3(0.0, 0.50, 0.0), 25.0)
		await _render_car("model_y", Vector2i(900, 520), Vector3(5.1, 2.00, -6.0), Vector3(0.0, 0.80, 0.0), 25.0)
		await _render_car("santana", Vector2i(900, 520), Vector3(4.8, 1.90, -5.7), Vector3(0.0, 0.65, 0.0), 25.0)
	if args.has("cars"):
		quit()
		return
	for tid in CarSpecs.TRACK_ORDER:
		await _render_map(tid, Vector2i(720, 480))
	quit()

func _render_car(id: String, size_px: Vector2i, cam_pos: Vector3, cam_target: Vector3, fov: float) -> void:
	var vp := SubViewport.new()
	vp.size = size_px
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(vp)

	var world := Node3D.new()
	vp.add_child(world)

	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.68, 0.78)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.08
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-38.0, 155.0, 0.0)
	key.light_color = Color(1.0, 0.96, 0.9)
	key.light_energy = 1.5
	world.add_child(key)

	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-18.0, -35.0, 0.0)
	rim.light_color = Color(0.72, 0.84, 1.0)
	rim.light_energy = 0.85
	world.add_child(rim)

	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-12.0, 40.0, 0.0)
	fill.light_color = Color(1.0, 0.92, 0.82)
	fill.light_energy = 0.35
	world.add_child(fill)

	var spec: Dictionary = CarSpecs.CARS[id]
	var car: Dictionary = CarModel.build(str(spec.glb))
	world.add_child(car.body)
	for w in car.wheels:
		var holder := Node3D.new()
		var center: Vector3 = w.center
		holder.position = Vector3(center.x, float(w.radius), center.z)
		holder.add_child(w.node)
		world.add_child(holder)

	var cam := Camera3D.new()
	cam.fov = fov
	cam.near = 0.05
	cam.far = 100.0
	world.add_child(cam)
	cam.look_at_from_position(cam_pos, cam_target, Vector3.UP)
	cam.current = true

	for i in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	var out_path := "%s/car_%s.png" % [ProjectSettings.globalize_path(OUT_DIR), id]
	img.save_png(out_path)
	print("saved car art ", out_path)
	vp.queue_free()
	await process_frame

func _render_map(id: String, size_px: Vector2i) -> void:
	var vp := SubViewport.new()
	vp.size = size_px
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_2X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(vp)

	var world := Node3D.new()
	vp.add_child(world)

	var spec: Dictionary = CarSpecs.TRACKS.get(id, {})
	var map_bin := str(spec.get("map_bin", ""))
	var meshes: Array = []
	var mn := Vector3(INF, INF, INF)
	var mx := Vector3(-INF, -INF, -INF)
	var plate_y := INF

	if map_bin != "":
		var built: Dictionary = RenfsMesh.build_map(map_bin)
		# Unshaded so the map reads like a clean aerial route map regardless of lighting.
		for key in built.materials:
			var mat = built.materials[key]
			if mat is StandardMaterial3D:
				var sm := mat as StandardMaterial3D
				sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		meshes = built.meshes
		var header: Dictionary = built.header
		mn = Vector3(header.road_bounds.min[0], header.road_bounds.min[1], header.road_bounds.min[2])
		mx = Vector3(header.road_bounds.max[0], header.road_bounds.max[1], header.road_bounds.max[2])
	else:
		# A track written by hand has no imported model: its road is generated
		# from the track data, so the thumbnail is drawn from that road — and
		# from the ground around it, which is generated the same way.
		#
		# The card shows the **whole** route, like the imported maps do: the
		# road is a thin line across the picture, and the ground around it is
		# what makes the shape of the track readable.
		var td := TrackData.load(id)
		if td == null:
			print("no track data for ", id, ", skipped")
			vp.queue_free()
			return
		var road: Dictionary = TrackBuilder.build_road(td)
		if road.is_empty():
			print("no road for ", id, ", skipped")
			vp.queue_free()
			return
		meshes = (road.meshes as Array).duplicate()
		if td.has_terrain():
			var ground := TrackTerrain.build(td)
			for gm in ground.get("meshes", []):
				meshes.append(gm)
			# The ground drops tens of metres below the road (the cliffs, the
			# gorge), so the plate under the card has to sit below all of it.
			var faces: PackedVector3Array = ground.get("faces", PackedVector3Array())
			for f in faces:
				plate_y = minf(plate_y, f.y)
		# Unshaded, like the imported maps: the card is a flat map, not a lit
		# scene, and the viewport has no light in it.
		for m in meshes:
			var mesh := m as Mesh
			for surface in mesh.get_surface_count():
				var mat := mesh.surface_get_material(surface)
				if mat is StandardMaterial3D:
					(mat as StandardMaterial3D).shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		for i in td.sample_count():
			var sm := td.sample(i)
			var ext := td.road_extent(i)
			var nx := -float(sm.tz)
			var nz := float(sm.tx)
			mn = mn.min(Vector3(float(sm.x) + nx * ext.x, float(sm.y), float(sm.z) + nz * ext.x))
			mn = mn.min(Vector3(float(sm.x) + nx * ext.y, float(sm.y), float(sm.z) + nz * ext.y))
			mx = mx.max(Vector3(float(sm.x) + nx * ext.x, float(sm.y), float(sm.z) + nz * ext.x))
			mx = mx.max(Vector3(float(sm.x) + nx * ext.y, float(sm.y), float(sm.z) + nz * ext.y))
		if mn.x > mx.x:
			mn = Vector3.ZERO
			mx = Vector3.ZERO

	var center := (mn + mx) * 0.5
	var span := mx - mn
	var aspect := float(size_px.x) / float(size_px.y)
	var ortho_size := maxf(span.z * 1.12, span.x / aspect * 1.12)

	# There is no terrain yet, so the road would float on nothing.  A flat
	# ground plate under it gives the card a background to read against; the
	# real terrain replaces it (M1).
	var ground_mat := StandardMaterial3D.new()
	ground_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ground_mat.albedo_color = Color(0.16, 0.19, 0.15)
	var ground := PlaneMesh.new()
	ground.size = Vector2(ortho_size * aspect * 1.3, ortho_size * 1.3)
	ground.material = ground_mat
	var gmi := MeshInstance3D.new()
	gmi.mesh = ground
	gmi.position = Vector3(center.x, minf(plate_y, mn.y) - 0.15, center.z)
	world.add_child(gmi)

	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = ortho_size
	cam.near = 1.0
	cam.far = 12000.0
	world.add_child(cam)
	cam.look_at_from_position(Vector3(center.x, mx.y + 5000.0, center.z), Vector3(center.x, mn.y, center.z), Vector3(0, 0, -1))
	cam.current = true

	for i in meshes.size():
		var mi := MeshInstance3D.new()
		mi.mesh = meshes[i]
		world.add_child(mi)

	# The viewport renders every frame, so a few frames are enough.  Waiting
	# for RenderingServer.frame_post_draw instead is a trap: when the window
	# is behind another one the signal never comes and the script hangs here.
	for i in 12:
		await process_frame
	var img := vp.get_texture().get_image()
	var out_path := "%s/map_%s.png" % [ProjectSettings.globalize_path(OUT_DIR), id]
	img.save_png(out_path)
	print("saved map art ", out_path, " center=", center, " span=", span)
	vp.queue_free()
	await process_frame

func mi_fix(_mesh: Mesh) -> void:
	pass
