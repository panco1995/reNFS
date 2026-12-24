extends SceneTree
## 目视复核：车身配色
##
## 门禁（tools/test_paint.gd）查的是材质参数，这个工具出的是眼睛能看的图：
## 每辆车把色板上的所有方案各出一张，一眼就能看出
##   - 涂装面（车身 / 车顶 / 后视镜 / 尾翼）确实上了色
##   - 玻璃 / 灯组 / 轮毂 / 碳纤维保持原色，没有被染
##   - 清漆层（glTF 导入后补的）反光正常
##
## 用法：godot --path . --resolution 1600x600 --fixed-fps 60 -s res://tools/preview_paint.gd
## （必须开窗口：headless 模式下没有渲染帧，截不到图。）
## 输出：tools/shots/paint_<car>.png

const OUT_DIR := "res://tools/shots/"
const SPACING := 5.6

var cam: Camera3D
var rig: Node3D


func _initialize() -> void:
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(file_name: String) -> void:
	## 不能死等 RenderingServer.frame_post_draw：窗口被别的窗口盖住时它可能
	## 永远不触发。多等几帧读纹理就够了。
	for i in 4:
		await process_frame
	var img := get_root().get_texture().get_image()
	var path := ProjectSettings.globalize_path(OUT_DIR + file_name)
	var err := img.save_png(path)
	print("[PAINT] %s -> %s (%dx%d)" % [
		"ok" if err == OK else "FAILED", path, img.get_width(), img.get_height()])


func _build_environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.35, 0.52, 0.78)
	sky_mat.sky_horizon_color = Color(0.72, 0.79, 0.86)
	sky_mat.ground_bottom_color = Color(0.24, 0.24, 0.26)
	sky_mat.ground_horizon_color = Color(0.55, 0.56, 0.58)
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.1
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 4.0
	we.environment = env
	get_root().add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -38, 0)
	sun.light_energy = 1.5
	sun.light_color = Color(1.0, 0.97, 0.92)
	get_root().add_child(sun)

	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(160, 160)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.30, 0.31, 0.33)
	gm.roughness = 0.95
	plane.material = gm
	ground.mesh = plane
	get_root().add_child(ground)

	cam = Camera3D.new()
	cam.fov = 42.0
	cam.current = true
	get_root().add_child(cam)


## 把一辆车摆到 rig 下的某个位置（静态姿态：轮心离地 = 轮半径）。
func _add_car(spec: Dictionary, params: Dictionary, x: float) -> Node3D:
	var car := CarModel.build(str(spec.glb), str(spec.get("id", "")))
	if car.is_empty():
		return null
	CarModel.apply_paint(car, params)
	var root := Node3D.new()
	root.position = Vector3(x, 0.0, 0.0)
	rig.add_child(root)

	root.add_child(car.body)
	for wi in car.wheels:
		var wd: Dictionary = wi
		var holder := Node3D.new()
		var center: Vector3 = wd.center
		holder.position = Vector3(center.x, float(wd.radius), center.z)
		holder.add_child(wd.node)
		root.add_child(holder)
	return root


func _run() -> void:
	await process_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_build_environment()
	rig = Node3D.new()
	get_root().add_child(rig)

	for cid in CarSpecs.CAR_ORDER:
		var spec: Dictionary = CarSpecs.CARS[cid]
		var schemes: Array = PaintSettings.schemes_for(cid)
		for i in schemes.size():
			var sid := str(schemes[i])
			var s: Dictionary = CarSpecs.PAINT_SCHEMES.get(sid, {})
			var params := {}
			if sid == PaintSettings.FACTORY:
				params = {"factory": true}
			else:
				params = {"color": s.get("color", Color(1, 1, 1, 1))}
			# 清掉上一张图的车
			for c in rig.get_children():
				rig.remove_child(c)
				c.queue_free()
			_add_car(spec, params, 0.0)
			print("[PAINT] %s/%s" % [cid, sid])

			# 相机：车头 3/4 视角（车头朝 -Z），涂装面积最大的角度
			var pos := Vector3(4.9, 1.95, -6.4)
			var target := Vector3(0.0, 0.55, 0.1)
			var aim := Transform3D().looking_at(target - pos, Vector3.UP)
			cam.global_transform = Transform3D(aim.basis, pos)
			await _frames(6)
			await _shot("paint_%s_%s.png" % [cid, sid])

	quit(0)
