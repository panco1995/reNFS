extends SceneTree
## 目视复核：车灯系统（scripts/game/car_lights.gd）
##
## 夜色场景下按车出图，一眼看出：
##   front —— 前照灯（发光材质 + SpotLight）与尾灯示宽
##   drl   —— 不开大灯时的日行灯（只有 Model Y 有独立 DRL 零件）
##   rear  —— 刹车灯（红，常亮）+ 双闪（琥珀，亮相位）
##   beam  —— 前照灯 SpotLight 打在地面上的光束
##
## 用法：godot --path . --resolution 900x600 --fixed-fps 60 -s res://tools/preview_lights.gd -- [car|all] [view|all]
## 默认 car=all、view=all；输出 tools/shots/lights_<car>_<view>.png。
## （必须开窗口：headless 模式下没有渲染帧，截不到图。）

const OUT_DIR := "res://tools/shots/"

var cam: Camera3D


func _initialize() -> void:
	WindowHelper.hide_offscreen()
	_run()


func _run() -> void:
	await process_frame
	_build_env()
	var args := OS.get_cmdline_user_args()
	var car_arg := "all" if args.size() < 1 else args[0]
	var view_arg := "all" if args.size() < 2 else args[1]
	var cars: Array = CarSpecs.CAR_ORDER.duplicate()
	if car_arg != "all":
		cars = [car_arg]
	var views: Array = ["front", "drl", "rear", "beam"]
	if view_arg != "all":
		views = [view_arg]
	for cid in cars:
		if not CarSpecs.CARS.has(cid):
			print("[LIGHTS] unknown car ", cid)
			continue
		for view in views:
			await _render(str(cid), str(view))
	quit()


func _build_env() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	# 夜色：天空 / 环境光压到很暗，车灯和光束才看得出来
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.01, 0.015, 0.03)
	sm.sky_horizon_color = Color(0.04, 0.05, 0.08)
	sm.ground_bottom_color = Color(0.01, 0.01, 0.012)
	sm.ground_horizon_color = Color(0.03, 0.04, 0.05)
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.35
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	# 跟 session.gd 同一套辉光参数（阈值 0.95 / 收窄的 levels）
	env.glow_enabled = true
	env.glow_intensity = 1.5
	env.glow_strength = 1.5
	env.glow_bloom = 0.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.glow_hdr_threshold = 0.95
	env.glow_hdr_scale = 2.0
	env.glow_hdr_luminance_cap = 12.0
	env.glow_normalized = false
	var lv := [1.0, 0.5, 0.15, 0.0, 0.0, 0.0, 0.0]
	for i in 7:
		env.set("glow_levels/" + str(i + 1), lv[i])
	we.environment = env
	get_root().add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -35, 0)
	sun.light_energy = 0.05
	get_root().add_child(sun)

	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(120, 120)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.16, 0.16, 0.17)
	gm.roughness = 0.9
	ground.mesh = plane
	ground.material_override = gm
	get_root().add_child(ground)


func _render(cid: String, view: String) -> void:
	# 每次渲染重建场景：材质副本挂在节点上，整棵树释放后互不串
	var world := Node3D.new()
	get_root().add_child(world)
	var spec: Dictionary = CarSpecs.CARS[cid]
	var model := CarModel.build(str(spec.glb), cid)
	var car := Node3D.new()
	world.add_child(car)
	car.add_child(model.body)
	for w in model.wheels:
		var holder := Node3D.new()
		var c: Vector3 = w.center
		holder.position = Vector3(c.x, float(w.radius), c.z)
		holder.add_child(w.node)
		car.add_child(holder)

	var lights := CarLights.build(cid, model.body, car)
	match view:
		"front":
			lights.toggle_headlights()
			lights.update(0.05, false, false)
		"drl":
			# 大灯不开：日行灯 / 其它常亮通道
			lights.update(0.05, false, false)
		"rear":
			lights.toggle_headlights()
			lights.toggle_hazard()
			lights.update(0.05, true, false)
		"beam":
			lights.toggle_headlights()
			lights.update(0.05, false, false)

	cam = Camera3D.new()
	cam.current = true
	world.add_child(cam)
	cam.near = 0.05
	cam.far = 150.0
	match view:
		"front":
			cam.fov = 32.0
			cam.look_at_from_position(Vector3(3.4, 1.5, -4.8), Vector3(0, 0.55, 0), Vector3.UP)
		"drl":
			cam.fov = 26.0
			cam.look_at_from_position(Vector3(2.6, 1.1, -4.6), Vector3(0, 0.6, -1.2), Vector3.UP)
		"rear":
			cam.fov = 32.0
			cam.look_at_from_position(Vector3(3.4, 1.6, 4.8), Vector3(0, 0.55, 0), Vector3.UP)
		"beam":
			cam.fov = 55.0
			cam.look_at_from_position(Vector3(2.5, 2.4, 7.5), Vector3(0, 0.4, -5.0), Vector3.UP)

	for i in 8:
		await process_frame
	var img := get_root().get_texture().get_image()
	var path := ProjectSettings.globalize_path(OUT_DIR + "lights_%s_%s.png" % [cid, view])
	var err := img.save_png(path)
	print("[LIGHTS] %s %s/%s -> %s" % [
		"ok" if err == OK else "FAILED", cid, view, path])
	world.queue_free()
	await process_frame
