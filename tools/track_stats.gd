extends SceneTree
## Prints the triangle budget of a track: how many triangles every subsystem
## contributes, and how many draw calls (surfaces) they need.
##
##   godot --headless --path . --script res://tools/track_stats.gd -- [track_id]
##
## The numbers are what the M6 budget gate compares against: the geometry
## that has to be drawn every frame (the road, the ground, the structures, the
## bridges and tunnels, the branches, the highways) and the instanced scenery
## (the plants, the props, the buildings), whose triangles are paid per
## instance.
##
## The second table is the **collision**: how many triangles the physics
## server has to walk, and how many analytic boxes stand in for them.  A box
## is answered without touching a triangle, so a rail made of boxes is much
## cheaper than the same rail made of quads.

func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var track_id := "straight_test" if args.size() < 1 else str(args[0])
	var track := TrackData.load(track_id)
	if track == null:
		print("[STATS] no track \"", track_id, "\"")
		quit(1)
		return

	# rows: [label, render triangles, draw calls, collision triangles, boxes]
	var rows: Array = []
	var total := 0
	var surfaces := 0
	var col_tris := 0
	var col_boxes := 0

	# --- the road
	var road := TrackBuilder.build_road(track)
	var road_faces: PackedVector3Array = road.get("faces", PackedVector3Array())
	var road_calls := _surfaces(road.get("meshes", []))
	rows.append(["路面 road", road_faces.size() / 3, road_calls, road_faces.size() / 3, 0])
	total += int(rows[-1][1])
	surfaces += road_calls
	col_tris += int(rows[-1][3])

	# --- the ground
	if track.has_terrain():
		var terrain := TrackTerrain.build(track)
		var t_faces: PackedVector3Array = terrain.get("faces", PackedVector3Array())
		var t_calls := _surfaces(terrain.get("meshes", []))
		rows.append(["地形 terrain", t_faces.size() / 3, t_calls, t_faces.size() / 3, 0])
		total += int(rows[-1][1])
		surfaces += t_calls
		col_tris += int(rows[-1][3])

	# --- the structures on the edge of the road
	#
	# The rail is drawn as triangles but collided with as boxes (M6).
	var structures := TrackStructures.build(track)
	var s_faces: PackedVector3Array = structures.get("faces", PackedVector3Array())
	var s_calls := _surfaces(structures.get("meshes", []))
	var s_boxes: Array = structures.get("boxes", [])
	rows.append(["护栏 structures", s_faces.size() / 3, s_calls, 0, s_boxes.size()])
	total += int(rows[-1][1])
	surfaces += s_calls
	col_boxes += s_boxes.size()

	# --- the bridges and tunnels
	#
	# The rock shell around a tunnel is drawn but not collided with.
	if track.has_features():
		var feats := TrackFeatures.build(track)
		var f_faces: PackedVector3Array = feats.get("faces", PackedVector3Array())
		var parts: Dictionary = feats.get("parts", {})
		var f_tris := 0
		for k in parts.keys():
			f_tris += int(parts[k])
		var f_calls := int(feats.get("surfaces", 0))
		rows.append(["桥隧 features", f_tris, f_calls, f_faces.size() / 3, 0])
		total += f_tris
		surfaces += f_calls
		col_tris += f_faces.size() / 3

	# --- the branches
	if track.has_branches():
		var b_tris := 0
		var b_calls := 0
		for b in TrackBranches.build(track):
			var bd: Dictionary = b
			var bf: PackedVector3Array = bd.get("faces", PackedVector3Array())
			b_tris += bf.size() / 3
			b_calls += _surfaces(bd.get("meshes", []))
		rows.append(["支线 branches", b_tris, b_calls, b_tris, 0])
		total += b_tris
		surfaces += b_calls
		col_tris += b_tris

	# --- the parallel highways
	if track.has_highways():
		var h_tris := 0
		var h_calls := 0
		var h_col := 0
		for h in TrackHighways.build(track):
			var hd: Dictionary = h
			var hr: PackedVector3Array = hd.get("road_faces", PackedVector3Array())
			var hdeck: PackedVector3Array = hd.get("deck_faces", PackedVector3Array())
			var hpier: PackedVector3Array = hd.get("pier_faces", PackedVector3Array())
			h_tris += (hr.size() + hdeck.size() + hpier.size()) / 3
			h_col += (hr.size() + hdeck.size() + hpier.size()) / 3
			h_calls += _surfaces(hd.get("road_meshes", []))
			h_calls += _surfaces(hd.get("deck_meshes", []))
			h_calls += _surfaces(hd.get("pier_meshes", []))
		rows.append(["高速路 highways", h_tris, h_calls, h_col, 0])
		total += h_tris
		surfaces += h_calls
		col_tris += h_col

	# --- the scenery: plants, props, buildings (instanced)
	var inst_rows: Array = []
	if track.has_biomes():
		inst_rows.append(["植被 plants", TrackScatter.build(track).get("instances", {})])
	if track.has_props():
		inst_rows.append(["小件 props", TrackProps.build(track).get("instances", {})])
	if track.has_settlements():
		inst_rows.append(["建筑 buildings", TrackSettlements.build(track).get("instances", {})])
	for row in inst_rows:
		var label := str(row[0])
		var instances: Dictionary = row[1]
		var tris := 0
		var count := 0
		var models := 0
		for path in instances.keys():
			var list: Array = instances[path]
			count += list.size()
			models += 1
			tris += list.size() * _model_triangles(str(path))
		rows.append(["%s（%d 个模型 / %d 个实例）" % [label, models, count], tris, models, 0, 0])
		total += tris
		surfaces += models

	print("[STATS] === %s（路线 %.1f m，%d 个采样）===" % [
		track_id, track.length, track.sample_count()])
	for row in rows:
		print("[STATS]   %-42s %9d 三角  %3d 个 draw call" % [row[0], int(row[1]), int(row[2])])
	print("[STATS]   %-42s %9d 三角  %3d 个 draw call" % ["合计 total", total, surfaces])
	print("[STATS]   每公里：%d 三角" % int(total / maxf(1.0, track.length / 1000.0)))

	print("[STATS] === 碰撞 collision ===")
	for row in rows:
		if int(row[3]) == 0 and int(row[4]) == 0:
			continue
		print("[STATS]   %-42s %9d 三角  %5d 个盒" % [row[0], int(row[3]), int(row[4])])
	print("[STATS]   %-42s %9d 三角  %5d 个盒" % ["合计 total", col_tris, col_boxes])
	quit()


## The number of surfaces (draw calls) of a list of meshes.
func _surfaces(meshes: Array) -> int:
	var count := 0
	for raw in meshes:
		var mesh := raw as ArrayMesh
		if mesh == null:
			continue
		count += mesh.get_surface_count()
	return count


## The triangles of a model scene (every mesh part, counted per instance).
func _model_triangles(path: String) -> int:
	var packed := load(path) as PackedScene
	if packed == null:
		return 0
	var node := packed.instantiate()
	var tris := 0
	var stack: Array = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			var mesh := mi.mesh
			if mesh != null:
				for i in mesh.get_surface_count():
					tris += int(mesh.surface_get_array_len(i) / 3)
		for c in n.get_children():
			stack.append(c)
	node.free()
	return tris
