extends SceneTree
## 渲染菜单缩略图：透明底的五辆车 3/4 视角（generated/ui/car_<id>.png）。
## 地图的 3 张实机景色照不在这里出 —— 见 tools/capture_map_art.gd
## （make map-shot → assets/maps/<id>/<id>_shot_1..3.png）。
## Usage: godot --path . --script res://tools/render_art.gd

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
	# 影棚天空：背景仍透明（缩略图要抠底），但车漆 / 镀铬 / 玻璃的反射用它。
	# 之前这里没设 sky / 反射源，纯色漆（GT1 黄 / F40 红）只有方向光直射，
	# 一片平色像塑料模型 —— 跟选车页共用 CarStudio 的程序化影棚全景。
	CarStudio.apply(env)
	env.ssao_enabled = true
	env.ssao_radius = 0.8
	env.ssao_intensity = 1.6
	env.ssao_power = 1.5
	env.ssao_detail = 0.5
	env.ssao_horizon = 0.06
	env.ssao_sharpness = 0.98
	env.ssao_light_affect = 0.2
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
	var car: Dictionary = CarModel.build(str(spec.glb), id)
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
