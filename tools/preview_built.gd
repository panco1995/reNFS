extends SceneTree
# Preview a car model: a studio render of the car standing on a flat plane.
# Usage: godot --path . --script res://tools/preview_built.gd -- car <id> <out.png> [view] [rise_mm]
#
# rise_mm：把四个车轮整体抬高这么多毫米，用来模拟悬挂压到底
# 时的姿态，检查轮胎会不会顶进翼子板。

func _initialize() -> void:
	_run()

func _run() -> void:
	WindowHelper.hide_offscreen()
	await process_frame
	var args := OS.get_cmdline_user_args()
	var id := "gt1" if args.size() < 1 else args[0]
	var out := "user://preview.png" if args.size() < 2 else args[1]
	var view := "top" if args.size() < 3 else args[2]
	if view.begins_with("v:"):
		view = view.substr(2)
	var rise := 0.0 if args.size() < 4 else float(args[3]) / 1000.0

	var world := Node3D.new()
	get_root().add_child(world)

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.18, 0.38, 0.72)
	sky_mat.sky_horizon_color = Color(0.62, 0.76, 0.88)
	sky_mat.ground_bottom_color = Color(0.12, 0.14, 0.16)
	sky_mat.ground_horizon_color = Color(0.5, 0.58, 0.65)
	sky.sky_material = sky_mat
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.9
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_exposure = 1.0
	env.environment = e
	world.add_child(env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -28, 0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	world.add_child(sun)

	var cam := Camera3D.new()
	world.add_child(cam)
	cam.current = true

	var spec: Dictionary = CarSpecs.CARS.get(id, {})
	if not spec.has("glb"):
		print("unknown car ", id)
		quit(1)
		return
	var model := CarModel.build(str(spec.glb), id)
	var car := Node3D.new()
	world.add_child(car)
	car.add_child(model.body)
	for w in model.wheels:
		var holder := Node3D.new()
		var center: Vector3 = w.center
		holder.position = Vector3(center.x, float(w.radius) + rise, center.z)
		holder.add_child(w.node)
		car.add_child(holder)
	# ground
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(30, 30)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.22, 0.23, 0.25)
	gm.roughness = 0.85
	ground.material_override = gm
	world.add_child(ground)
	print("car %s wheels=%d" % [id, model.wheels.size()])
	cam.fov = 32.0
	cam.near = 0.05
	cam.far = 100.0
	if view.contains(","):
		# 自定义机位：x,y,z,tx,ty,tz
		var p := view.split(",")
		var pos := Vector3(float(p[0]), float(p[1]), float(p[2]))
		var target := Vector3(float(p[3]), float(p[4]), float(p[5]))
		cam.look_at_from_position(pos, target, Vector3.UP)
	elif view == "side":
		cam.look_at_from_position(Vector3(5.5, 1.4, 0.0), Vector3(0, 0.55, 0), Vector3.UP)
	elif view == "rear":
		cam.look_at_from_position(Vector3(3.8, 2.0, 5.2), Vector3(0, 0.55, 0), Vector3.UP)
	elif view == "top":
		cam.look_at_from_position(Vector3(0.01, 9.0, 0.0), Vector3(0, 0.5, 0), Vector3(0, 0, -1))
	else:
		cam.look_at_from_position(Vector3(3.8, 1.7, -5.0), Vector3(0, 0.55, 0), Vector3.UP)

	# 别死等 frame_post_draw：窗口被遮挡时它可能永远不触发（其余截图工具同理）
	for i in 8:
		await process_frame
	var img := get_root().get_texture().get_image()
	img.save_png(out)
	print("saved ", out)
	quit()
