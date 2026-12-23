extends SceneTree
## 目视复核可视化地图编辑器（M8）。
##
##   godot --path . --resolution 1600x900 --fixed-fps 60 -s res://tools/preview_editor.gd
##
## 拍几张：路线 / 地形剖面 / 结构件 / 群系 / 横截面 / 材质 —— 每张都要能看
## 出东西，不能是一片空白或者一个报错框。
##
## 必须开窗口 —— 无头模式下拿不到画面。

## 交付用的两张（README / 文档引用）进 docs/screenshots/ —— 那个目录是入库的；
## 其余的目视复核图进 tools/shots/，那个目录是 gitignore 的临时产物。
const DOC_DIR := "res://docs/screenshots/"
const OUT_DIR := "res://tools/shots/"


func _initialize() -> void:
	_run()


func _run() -> void:
	WindowHelper.hide_offscreen()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DOC_DIR))
	await process_frame

	var packed: PackedScene = load("res://scenes/editor.tscn")
	if packed == null:
		print("[EDPREVIEW] 编辑器场景加载失败")
		quit(1)
		return
	var ed = packed.instantiate()
	get_root().add_child(ed)
	await _frames(20)

	if ed.doc == null:
		print("[EDPREVIEW] 编辑器没打开赛道")
		quit(1)
		return
	print("[EDPREVIEW] 赛道 %s　控制点 %d　预览长度 %.0f m　视口节点 %d（植被 %d）" % [
		str(ed.doc.track_id), ed._route_points.size(), ed.track_data.length if ed.track_data != null else 0.0,
		ed._road_root.get_child_count(), ed._vegetation_root.get_child_count()])
	print("[EDPREVIEW] 圆点层=%s 圆点数=%d" % [
		str(ed._overlay != null), ed._overlay.points.size() if ed._overlay != null else 0])

	# 路线
	await _shot(OUT_DIR + "editor_route.png")
	await _shot(DOC_DIR + "editor.png")

	# 近景：拉近看路面和地形长什么样
	if ed._route_points.size() > 40:
		var p: Vector3 = (ed._route_points[40] as Dictionary)["pos"]
		ed.cam.focus_on(p, 90.0)
		await _frames(8)
		await _shot(OUT_DIR + "editor_closeup.png")
		await _shot(DOC_DIR + "editor-closeup.png")
		ed.cam.fit_points(ed._route_points)
		await _frames(6)

	# 布景近景：路灯那一段（道具）和村子那一段（建筑群）。
	# 视口里有没有房子和路灯，就看这两张。
	if ed.track_data != null:
		await _scenery_shot(ed, 120.0, 70.0, OUT_DIR + "editor_props.png")
		await _scenery_shot(ed, 3600.0, 150.0, OUT_DIR + "editor_village.png")
		await _scenery_shot(ed, 3600.0, 150.0, DOC_DIR + "editor-village.png")
		ed.cam.fit_points(ed._route_points)
		await _frames(6)

	# 地形：选一个剖面
	ed._set_tab(1)
	await _frames(6)
	ed._select_profile("farm_l")
	await _frames(6)
	await _shot(OUT_DIR + "editor_terrain.png")

	# 结构件
	ed._set_tab(3)
	await _frames(6)
	ed._select_rule(3, 0)
	await _frames(6)
	await _shot(OUT_DIR + "editor_structures.png")

	# 群系
	ed._set_tab(2)
	await _frames(6)
	ed._select_rule(2, 0)
	await _frames(6)
	await _shot(OUT_DIR + "editor_biomes.png")

	# 横截面：选中间的沥青带
	ed._set_tab(8)
	await _frames(6)
	ed._select_rule(8, 1)
	await _frames(6)
	await _shot(OUT_DIR + "editor_cross_section.png")

	# 材质
	ed._set_tab(9)
	await _frames(6)
	ed._select_rule(9, 0)
	await _frames(6)
	await _shot(OUT_DIR + "editor_materials.png")

	# 新建地图对话框
	ed._toolbar("NEW")
	await _frames(6)
	await _shot(OUT_DIR + "editor_new_map.png")
	ed._close_new_dialog()

	print("[EDPREVIEW] done")
	quit()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


## 把相机放到赛道弧长 s 上拍一张 —— 布景（路灯、房子）只能这么看得到。
func _scenery_shot(ed, s: float, dist: float, out: String) -> void:
	var p: Vector3 = ed.track_data.point_at(s)
	ed.cam.focus_on(p, dist)
	await _frames(8)
	await _shot(out)


## 等几帧再截图。死等 frame_post_draw 是个陷阱：窗口被盖住时它永远不触发。
func _shot(out: String) -> void:
	for i in 8:
		await process_frame
	var path := ProjectSettings.globalize_path(out)
	get_root().get_texture().get_image().save_png(path)
	print("[EDPREVIEW] saved ", path)
