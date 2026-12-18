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
	await _render_car("gt1", Vector2i(900, 520), Vector3(4.6, 1.75, -5.5), Vector3(0.0, 0.52, 0.0), 25.0)
	await _render_car("996", Vector2i(900, 520), Vector3(4.7, 1.80, -5.6), Vector3(0.0, 0.55, 0.0), 25.0)
	await _render_car("f40", Vector2i(900, 520), Vector3(4.5, 1.70, -5.4), Vector3(0.0, 0.50, 0.0), 25.0)
	await _render_car("model_y", Vector2i(900, 520), Vector3(5.1, 2.00, -6.0), Vector3(0.0, 0.80, 0.0), 25.0)
	await _render_car("santana", Vector2i(900, 520), Vector3(4.8, 1.90, -5.7), Vector3(0.0, 0.65, 0.0), 25.0)
	if OS.get_cmdline_user_args().has("cars"):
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

	var built: Dictionary = RenfsMesh.build_map("res://generated/%s.map.bin" % id)
	# Unshaded so the map reads like a clean aerial route map regardless of lighting.
	for key in built.materials:
		var mat = built.materials[key]
		if mat is StandardMaterial3D:
			var sm := mat as StandardMaterial3D
			sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var meshes: Array = built.meshes
	for i in meshes.size():
		var mi := MeshInstance3D.new()
		mi.mesh = meshes[i]
		world.add_child(mi)

	var header: Dictionary = built.header
	var mn = header.road_bounds.min
	var mx = header.road_bounds.max
	var rmin := Vector3(float(mn[0]), float(mn[1]), float(mn[2]))
	var rmax := Vector3(float(mx[0]), float(mx[1]), float(mx[2]))
	var center := (rmin + rmax) * 0.5
	var span := rmax - rmin
	var aspect := float(size_px.x) / float(size_px.y)
	var ortho_size := maxf(span.z * 1.12, span.x / aspect * 1.12)

	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = ortho_size
	cam.near = 1.0
	cam.far = 12000.0
	world.add_child(cam)
	cam.look_at_from_position(Vector3(center.x, rmax.y + 5000.0, center.z), Vector3(center.x, rmin.y, center.z), Vector3(0, 0, -1))
	cam.current = true

	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	var out_path := "%s/map_%s.png" % [ProjectSettings.globalize_path(OUT_DIR), id]
	img.save_png(out_path)
	print("saved map art ", out_path, " center=", center, " span=", span)
	vp.queue_free()
	await process_frame

func mi_fix(_mesh: Mesh) -> void:
	pass
