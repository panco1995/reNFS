extends SceneTree
## The gate of the runtime side of M6: the chunks of the track.
##
##   godot --headless --fixed-fps 60 --path . --script res://tools/test_chunks.gd -- [track_id]
##
## What it checks — the things that go **wrong silently**: a chunk that is not
## dropped stays in the frame (and in the physics server) without a word, and
## the frame rate drops instead of the gate going red.
##
##   * the vegetation is built per chunk (model × chunk), not one mesh for the
##     whole track
##   * the chunks far from the player lose their collision and stop casting
##     shadows, the ones near keep both
##   * the collision of a chunk comes back when the player comes close again
##   * the road is built per chunk, and its collision still covers the whole
##     route — a chunk that loses its triangles is a hole the car drives into
##   * the guardrail is collided with as a box, not as a mesh of thin quads
##   * the chunks fade out instead of popping out of the frame
##   * the background traffic drives
##   * a gantry has no collision body (it would be a wall across the road)
##   * a plant's collision cylinder stays off the road (an invisible wall)
##   * a plant model of several mesh parts is drawn whole (one MultiMesh per
##     part, in the session and in the editor) — a palm is a canopy and a trunk

var failed := 0


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	KeyBindings.register_all()
	var args := OS.get_cmdline_user_args()
	var track_id := "straight_test" if args.size() < 1 else str(args[0])

	var sess := RaceSession.new()
	get_root().add_child(sess)
	var ok: bool = await sess.build(track_id, "gt1")
	_check(ok, "%s: the session builds" % track_id)
	if not ok:
		_finish()
		return

	# --- the chunks of the vegetation
	var chunk_nodes := 0
	var bodies := 0
	for c in sess.get_children():
		var n := str(c.name)
		if n.begins_with("Vegetation_"):
			chunk_nodes += 1
		elif n.begins_with("VegetationBody_"):
			bodies += 1
	_check(chunk_nodes > 1,
		"%s: the vegetation is built per chunk (%d chunk nodes)" % [track_id, chunk_nodes])
	_check(bodies > 0, "%s: the plants have their collision (%d bodies)" % [track_id, bodies])
	_check(sess._vegetation_chunks.size() == chunk_nodes,
		"%s: every chunk is known to the session (%d of %d)" % [
			track_id, sess._vegetation_chunks.size(), chunk_nodes])

	# --- a plant's collision cylinder stays off the road
	#
	# The cylinder is invisible: if it reaches the asphalt the car hits an
	# invisible trunk in the middle of an empty lane.  It once did — the
	# radius of TrackScatter.KINDS was multiplied by the model scale (a
	# Kenney tree ×8: 1.4 m became 11.2 m), so half the forest stood on the
	# road as far as physics was concerned.
	var td: TrackData = sess.track_data
	var into_road := 0
	var cols_checked := 0
	if td != null and td.has_biomes():
		for c2 in sess.get_children():
			if not str(c2.name).begins_with("VegetationBody_"):
				continue
			for child in c2.get_children():
				if not (child is CollisionShape3D):
					continue
				var shape := (child as CollisionShape3D).shape
				if not (shape is CylinderShape3D):
					continue
				cols_checked += 1
				var cpos: Vector3 = (child as CollisionShape3D).position
				var pr := td.project(cpos)
				if pr.is_empty():
					continue
				var ext := td.road_extent(int(pr.index))
				var lat := float(pr.lateral)
				var edge := absf(ext.x) if lat < 0.0 else absf(ext.y)
				if absf(lat) - (shape as CylinderShape3D).radius < edge - 0.05:
					into_road += 1
		_check(cols_checked > 0,
			"%s: the plants have cylinder colliders (%d)" % [track_id, cols_checked])
		_check(into_road == 0,
			"%s: no plant collider reaches onto the road (%d do)" % [track_id, into_road])

	# --- a gantry has no collision body
	var gantry_body := false
	for c in sess.get_children():
		if str(c.name) == "GantryBody":
			gantry_body = true
	_check(not gantry_body, "%s: a gantry has no collision body" % track_id)

	# --- the road is built per chunk, and the collision still covers it all
	#
	# The road is split so that a piece of it far away is not drawn.  If a
	# chunk loses its triangles on the way to the physics server, the car
	# drives through the road there — and nothing says so.
	var road_meshes := 0
	var road_shapes := 0
	var road_faces := 0
	var road_body: StaticBody3D = null
	for c in sess.get_children():
		var n := str(c.name)
		if n.begins_with("RoadMesh"):
			road_meshes += 1
		elif n == "RoadBody":
			road_body = c as StaticBody3D
	if road_body != null:
		for sc in road_body.get_children():
			var cs := sc as CollisionShape3D
			if cs == null:
				continue
			road_shapes += 1
			var concave := cs.shape as ConcavePolygonShape3D
			if concave != null:
				road_faces += concave.get_faces().size()
	_check(road_meshes > 1, "%s: the road is built per chunk (%d chunks)" % [track_id, road_meshes])
	_check(road_shapes >= road_meshes,
		"%s: every chunk of the road has its collision (%d shapes for %d chunks)" % [
			track_id, road_shapes, road_meshes])
	# The collision of the road has to cover the route: the triangles of the
	# whole road, not a part of them.
	var track := TrackData.load(track_id)
	if track != null:
		var built := TrackBuilder.build_road(track)
		var want: int = (built.get("faces", PackedVector3Array()) as PackedVector3Array).size()
		_check(road_faces >= want,
			"%s: the collision of the road covers the whole route (%d of %d triangles)" % [
				track_id, road_faces, want])

	# --- the guardrail is collided with as a box
	#
	# A box is an analytic shape: the physics server answers a query about it
	# without walking a mesh of thin quads.  And it has to be there at all —
	# a rail without collision is a decoration the car drives through.
	var boxes := 0
	var rail_meshes := 0
	var rail_faces := 0
	var struct_body: StaticBody3D = null
	for c in sess.get_children():
		var n := str(c.name)
		if n.begins_with("StructureMesh"):
			rail_meshes += 1
		elif n == "StructureBody":
			struct_body = c as StaticBody3D
	if struct_body != null:
		for sc in struct_body.get_children():
			var cs := sc as CollisionShape3D
			if cs == null:
				continue
			if cs.shape is BoxShape3D:
				boxes += 1
			elif cs.shape is ConcavePolygonShape3D:
				rail_faces += (cs.shape as ConcavePolygonShape3D).get_faces().size()
	_check(boxes > 0, "%s: the guardrail is collided with as boxes (%d boxes)" % [track_id, boxes])
	_check(rail_faces == 0,
		"%s: the guardrail has no triangle collision left (%d triangles)" % [track_id, rail_faces])
	_check(rail_meshes > 0, "%s: the guardrail is drawn (%d chunks)" % [track_id, rail_meshes])

	# --- and the rail really stops the car
	#
	# A rail that is drawn but not collided with is a decoration: the car
	# drives through it, and nothing says so.  A ray fired sideways from the
	# edge of the road has to hit the rail.
	var rail_hit := 0
	var rail_queries := 0
	var td2 := TrackData.load(track_id)
	if td2 != null and td2.structures.size() > 0:
		var space := sess.get_world_3d().direct_space_state
		for i in td2.sample_count():
			var sm := td2.sample(i)
			var s := float(sm.s)
			if s < 8.0 or s > 72.0:
				continue
			# Every eighth sample: one ray every 16 m is enough.
			if i % 8 != 0:
				continue
			var ext := td2.road_extent(i)
			var nx := -float(sm.tz)
			var nz := float(sm.tx)
			# The right-hand edge of the road.
			var edge := float(ext.y)
			var from := Vector3(float(sm.x) + nx * edge, float(sm.y) + 0.6, float(sm.z) + nz * edge)
			var to := from + Vector3(nx, 0.0, nz) * 2.0
			var params := PhysicsRayQueryParameters3D.create(from, to)
			params.collision_mask = 1
			var hit := space.intersect_ray(params)
			if hit.is_empty():
				continue
			rail_queries += 1
			var node := hit.get("collider") as Node
			while node != null and str(node.name) != "StructureBody":
				node = node.get_parent()
			if node != null:
				rail_hit += 1
	_check(rail_queries > 0, "%s: the guardrail can be queried (%d rays)" % [track_id, rail_queries])
	_check(rail_hit == rail_queries,
		"%s: the guardrail stops the car (%d of %d rays hit the rail)" % [
			track_id, rail_hit, rail_queries])

	# --- the chunks fade out instead of popping out of the frame
	var faded := 0
	var culled := 0
	for c in sess.get_children():
		var mi := c as GeometryInstance3D
		if mi == null:
			continue
		if mi.visibility_range_end <= 0.0:
			continue
		culled += 1
		if mi.visibility_range_end_margin > 0.0 \
				and mi.visibility_range_fade_mode == GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF:
			faded += 1
	_check(culled > 0, "%s: some geometry is culled by distance (%d pieces)" % [track_id, culled])
	_check(culled == faded,
		"%s: every culled piece fades out (%d of %d fade)" % [track_id, faded, culled])

	# --- the traffic drives
	#
	# The position of the cars is read from the traffic data, not from the
	# MultiMesh: in the headless renderer the MultiMesh buffers are not
	# stored, so the transforms read back as the identity.
	var group: Dictionary = {}
	if sess._traffic.size() > 0:
		group = sess._traffic[0]
	var cars: Array = []
	var meshes: Dictionary = group.get("meshes", {})
	for ci in meshes.keys():
		var sub: Dictionary = meshes[ci]
		cars = sub.get("cars", [])
		if not cars.is_empty():
			break
	if cars.is_empty():
		_check(true, "%s: no traffic on this track" % track_id)
	else:
		var before := float((cars[0] as Dictionary).get("s", 0.0))
		for i in 12:
			await process_frame
		var after := float((cars[0] as Dictionary).get("s", 0.0))
		var length := float(group.get("length", 0.0))
		var delta := absf(after - before)
		if length > 0.0:
			delta = minf(delta, length - delta)
		_check(delta > 1.0, "%s: the background traffic drives (%.1f m in 12 frames)" % [
			track_id, delta])

	# --- far away: the chunks lose their collision and their shadows
	if sess.vehicle != null:
		sess.vehicle.global_position = Vector3(0.0, 10.0, 380.0)
	sess._chunk_timer = 0.0
	sess._update_vegetation_chunks(1.0)
	var off_collision := 0
	var off_shadow := 0
	var near_collision := 0
	for raw in sess._vegetation_chunks:
		var c: Dictionary = raw
		var body: StaticBody3D = c.get("body", null)
		if body != null and body.collision_layer == 0:
			off_collision += 1
		var mmi: MultiMeshInstance3D = c.get("mmi", null)
		if mmi != null and mmi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			off_shadow += 1
		if body != null and body.collision_layer == 1:
			near_collision += 1
	_check(off_collision > 0,
		"%s: the chunks far away lose their collision (%d do)" % [track_id, off_collision])
	_check(off_shadow > 0,
		"%s: the chunks far away stop casting shadows (%d do)" % [track_id, off_shadow])
	_check(near_collision > 0,
		"%s: the chunks near the player keep their collision (%d do)" % [track_id, near_collision])

	# --- and they get it back when the player comes close
	if sess.vehicle != null:
		sess.vehicle.global_position = Vector3(0.0, 10.0, 20.0)
	sess._chunk_timer = 0.0
	sess._update_vegetation_chunks(1.0)
	var back := 0
	for raw in sess._vegetation_chunks:
		var c: Dictionary = raw
		var body: StaticBody3D = c.get("body", null)
		if body != null and body.collision_layer == 1:
			back += 1
	_check(back > 0, "%s: the collision comes back near the player (%d bodies)" % [
		track_id, back])

	# --- a plant of several mesh parts is drawn whole
	_check_multipart_vegetation()

	_finish()


## A plant whose model is more than one mesh part — the palm is a canopy and a
## trunk in two nodes of one scene — has to be drawn whole.  Building the
## vegetation around the first mesh of the scene lost half the model without a
## word.  Both places that build plants (the session and the editor) are
## checked.
func _check_multipart_vegetation() -> void:
	var palm := "res://assets/scenery/models/vegetation/tree_palm.glb"
	var parts: Array = TrackScenery.parts(palm)
	_check(parts.size() == 2, "the palm has its 2 mesh parts (%d)" % parts.size())
	if parts.size() != 2:
		return
	var inst := {"pos": Vector3(1.0, 2.0, 3.0), "rot": 0.5, "scale": 0.8, "chunk": 0}
	# the session: a MultiMesh per part and chunk
	var s := RaceSession.new()
	s._build_vegetation({"instances": {palm: [inst]}})
	_check_plant_parts(s, "session")
	s.free()
	# the editor: a MultiMesh per part
	var ed_root := Node3D.new()
	TrackScenery.build_vegetation({palm: [inst]}, ed_root)
	_check_plant_parts(ed_root, "editor")
	ed_root.free()


func _check_plant_parts(root: Node, where: String) -> void:
	var meshes := {}
	var count := 0
	for c in root.get_children():
		if not str(c.name).begins_with("Vegetation_"):
			continue
		var mmi := c as MultiMeshInstance3D
		if mmi == null or mmi.multimesh == null or mmi.multimesh.mesh == null:
			continue
		count += 1
		meshes[mmi.multimesh.mesh.get_instance_id()] = true
		_check(mmi.multimesh.instance_count == 1,
			"%s: %s holds the one plant (%d)" % [where, str(c.name), mmi.multimesh.instance_count])
	_check(count == 2, "%s: the 2 parts of the palm are 2 MultiMeshes (%d)" % [where, count])
	_check(meshes.size() == 2,
		"%s: the 2 MultiMeshes draw 2 different meshes (%d)" % [where, meshes.size()])


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("[CHUNKS] ok: ", msg)
	else:
		failed += 1
		print("[CHUNKS] FAIL: ", msg)


func _finish() -> void:
	print("[CHUNKS] %d failures" % failed)
	quit(1 if failed > 0 else 0)
