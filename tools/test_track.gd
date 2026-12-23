extends SceneTree
## Gate for the track model: the route, the rebuilt road and the checkpoints.
##
## 无头可跑：
##   godot --headless --fixed-fps 60 --path . --script res://tools/test_track.gd
##   godot --headless --fixed-fps 60 --path . --script res://tools/test_track.gd --track autobahn
##
## 查什么：
##   * the track file loads and describes a route with a sane length
##   * the road rebuilt from the model has a surface, and its triangles sit on
##     the route (the start line included)
##   * the start line lies on the road, and the driving direction follows it
##   * the checkpoints are ordered along the route and cover it
##   * the scenery of the level no longer carries the road the model rebuilds

var failed := 0

## The ground of every track, as the triangles to look a height up in.
##
## The mesh is the same every time it is built, so it is built once per track
## and kept: the vegetation, the props and the settlements all stand on it.
var _terrain_cache: Dictionary = {}


## The triangle budget of a track (M6): how many triangles per kilometre of
## route the static geometry (the road, the ground, the guardrails, the
## bridges and tunnels, the branches, the highways) and the instanced scenery
## (the plants, the props, the buildings) may use.
##
## The scenery is the expensive half — a plant is drawn per instance — so it
## gets its own, much larger budget.  Both numbers are per kilometre, so a
## long track is not punished for being long.
##
## The numbers are **calibrated on the real track** (alpine_pass, 3.9 km of
## mountain road), not on the 400 m test straight:
##   * static   alpine_pass 25,316 /km  → 72 % of the budget
##   * scenery  alpine_pass 566,946 /km → 87 % of the budget
## The scenery is 95 % of the whole track: the plants are the cost, and they
## are the one thing that waits for the art to be final (the models are CC0
## assets, not something the track generator controls).
const STATIC_TRIANGLES_PER_KM := 35000.0
const SCENERY_TRIANGLES_PER_KM := 650000.0


func _initialize() -> void:
	WindowHelper.prepare_for_test()
	_run()


func _log(msg: String) -> void:
	print("[TRACK] " + msg)


func _check(cond: bool, msg: String) -> void:
	if not cond:
		failed += 1
		_log("FAIL: " + msg)
	else:
		_log("ok: " + msg)


## The height of the road surface at an arc length and a lateral offset.
##
## `TrackData.road_height_at` takes a **sample index**, so the road's height
## is only known at the samples — and the nearest sample to a point between
## two of them can be a metre away.  On a road that climbs 7% that is 7 cm
## of error, which is enough to measure a guardrail as taller than it is.
## This one interpolates between the two samples that bracket the arc length.
func _road_y_at_s(track: TrackData, s: float, lateral: float) -> float:
	var br := track.bracket_at(s)
	if br.is_empty():
		return 0.0
	var ia := int(br.ia)
	var ib := int(br.ib)
	var t := float(br.t)
	return lerpf(track.road_height_at(ia, lateral), track.road_height_at(ib, lateral), t)


func _run() -> void:
	# Every track that has a track model is checked. A single track can be
	# asked for on the command line:
	#   godot --headless --fixed-fps 60 --path . --script res://tools/test_track.gd -- alps
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("-"):
			only = arg
			break

	var ids: Array = CarSpecs.TRACK_ORDER
	if only != "":
		ids = [only]
	for id in ids:
		_check_track(str(id))

	print("[TRACK] %d failures" % failed)
	quit(1 if failed > 0 else 0)


func _check_track(track_id: String) -> void:
	_log("=== track model: %s ===" % track_id)
	var track := TrackData.load(track_id)
	_check(track != null, "%s: track model loads" % track_id)
	if track == null:
		return

	# --- the route
	_check(track.length > 100.0, "%s: route is %0.0f m long" % [track_id, track.length])
	_check(track.sample_count() > 10, "%s: %d centerline samples" % [track_id, track.sample_count()])
	_check(track.checkpoints.size() >= 2, "%s: %d checkpoints" % [track_id, track.checkpoints.size()])
	_check(track.materials.size() > 0, "%s: %d road materials" % [track_id, track.materials.size()])

	# The samples have to follow the route without jumping.
	var max_jump := 0.0
	var max_step := 0.0
	var prev := Vector3.ZERO
	for i in track.sample_count():
		var sm := track.sample(i)
		var p := Vector3(sm.x, sm.y, sm.z)
		if i > 0:
			max_jump = maxf(max_jump, p.distance_to(prev))
			max_step = maxf(max_step, Vector2(p.x - prev.x, p.z - prev.z).length())
		prev = p
	# The samples are 2.4 m apart on the straight; the tight corners widen the
	# spacing to four or five metres. A hole in the road is what the coverage
	# check below is for.
	_check(max_step < 5.0, "%s: no gap in the centerline (max step %0.2f m)" % [track_id, max_step])
	_check(max_jump < 20.0, "%s: the centerline does not jump (max %0.2f m)" % [track_id, max_jump])

	# The route may not change the level it drives on. At a crossing the road
	# below and the bridge above are the same cells in plan view, and a route
	# that hops from one to the other rebuilds the road with a wall in it.
	var max_climb := 0.0
	for i in range(1, track.sample_count()):
		var sa := track.sample(i - 1)
		var sb := track.sample(i)
		max_climb = maxf(max_climb, absf(sb.y - sa.y))
	_check(max_climb < 6.0,
		"%s: the route stays on one level (max climb %0.2f m)" % [track_id, max_climb])

	# --- the rebuilt road
	var road := TrackBuilder.build_road(track)
	_check(not road.is_empty(), "%s: the road builds" % track_id)
	if road.is_empty():
		return
	var faces: PackedVector3Array = road.faces
	_log("%s: road %d surfaces, %d collision triangles, %d meshes" % [
		track_id, int(road.surfaces), faces.size() / 3, road.meshes.size()])
	_check(faces.size() / 3 > 1000, "%s: the road has a surface (%d triangles)" % [track_id, faces.size() / 3])

	# The road triangles have to sit on the route: every triangle belongs to
	# some sample of the route.
	#
	# The road under the route also has to lie flat. A slice that is stitched
	# to the wrong band draws a quad across the road, and that quad can stand
	# on edge. Only the road the car drives on is checked: at the outer edge
	# of a wide square the scan reaches triangles that tilt steeply, and
	# those do not matter.
	var worst := 0.0
	var steep := 0
	var worst_steep := 1.0
	for i in range(0, faces.size(), 3):
		var c := (faces[i] + faces[i + 1] + faces[i + 2]) / 3.0
		var p := track.project(c)
		if p.is_empty():
			worst = 9999.0
			break
		var lat := absf(float(p.lateral))
		worst = maxf(worst, lat)
		if lat > 8.0:
			continue
		var n := (faces[i + 1] - faces[i]).cross(faces[i + 2] - faces[i])
		var l := n.length()
		if l < 0.000001:
			continue
		# A tile that stands on edge is a wall, not a road. The threshold is
		# low on purpose: a wide slice of a steep ramp (a 20% climb with a
		# cross slope) tilts its own triangles, and that is the road's shape.
		var flat := absf(n.y / l)
		if flat < 0.15:
			steep += 1
			if steep <= 4:
				_log("  vertical tile at (%.1f, %.1f, %.1f), flat=%.2f, lateral=%.1f" % [
					c.x, c.y, c.z, flat, lat])
		if flat < worst_steep:
			worst_steep = flat
	# A road can be very wide where a square or a junction sits next to it, so
	# the lateral offset is only bounded by the width the scan can reach.
	_check(worst < 40.0, "%s: the road follows the route (worst offset %0.2f m)" % [track_id, worst])
	_check(steep == 0, "%s: the road under the route lies flat (%d vertical tiles, flattest %.2f)" % [
		track_id, steep, worst_steep])

	# The road has to be continuous under the route: every sample needs road
	# geometry under it, or the car drives through a hole.
	#
	# The check looks at the middle of two neighbouring samples as well, not
	# just at the samples themselves. A tile that is stitched to the wrong
	# band opens a hole *between* two samples, and a check that only looks at
	# the samples never sees it — that is how a road with a hole in it passed
	# this gate before.
	var grid := _triangle_grid(faces)
	var holes := 0
	var hole_at := ""
	for i in range(0, track.sample_count()):
		var sm := track.sample(i)
		if not _covered(grid, faces, float(sm.x), float(sm.z)):
			holes += 1
			hole_at = "sample %d (%.0f, %.0f)" % [i, sm.x, sm.z]
			if holes <= 6:
				_log("  hole at sample %d s=%.1f (%.1f, %.1f)" % [i, float(sm.s), sm.x, sm.z])
			continue
		if i == 0:
			continue
		var before := track.sample(i - 1)
		var mx := (float(before.x) + float(sm.x)) * 0.5
		var mz := (float(before.z) + float(sm.z)) * 0.5
		if not _covered(grid, faces, mx, mz):
			holes += 1
			hole_at = "between sample %d and %d (%.0f, %.0f)" % [i - 1, i, mx, mz]
			if holes <= 6:
				_log("  hole between sample %d and %d s=%.1f (%.1f, %.1f)" % [i - 1, i, float(sm.s), mx, mz])
	_check(holes == 0, "%s: the road is continuous under the route (%d holes, last at %s)" % [
		track_id, holes, hole_at])

	# --- the ground around the road
	#
	# The ground is generated from the track data: a corridor swept along the
	# route, out of the slope breaks of the profile.  Three things have to
	# hold: it stays out of the road, it reaches the road everywhere (a
	# stretch of road with no ground beside it is a hole the car drives into),
	# and no triangle of it is upside down.
	if track.has_terrain():
		var terrain := TrackTerrain.build(track)
		_check(not terrain.is_empty(), "%s: the ground builds" % track_id)
		if not terrain.is_empty():
			var tf: PackedVector3Array = terrain.faces
			_log("%s: ground %d surfaces, %d collision triangles" % [
				track_id, int(terrain.surfaces), tf.size() / 3])
			_check(tf.size() / 3 > 100, "%s: the ground has a surface (%d triangles)" % [
				track_id, tf.size() / 3])

			# The centroids, once: the checks below scan them per sample.
			var centroids: Array = []
			for i in range(0, tf.size(), 3):
				centroids.append((tf[i] + tf[i + 1] + tf[i + 2]) / 3.0)

			# The ground may not be inside the road, and no triangle of it may
			# face down.  A cliff is steep, not upside down: the ground drops
			# away, so the triangles there stand on edge and that is fine.
			#
			# The one place the ground is allowed inside the road's span is
			# under a bridge: there it is the floor of the valley the bridge
			# crosses.  It rises to the shoulder at the bridge's ends — the
			# height of the road at its edge — but never pokes up through the
			# road itself.
			var inside := 0
			var flipped := 0
			for i in range(0, tf.size(), 3):
				var c: Vector3 = centroids[i / 3]
				var pr := track.project(c)
				if pr.is_empty():
					continue
				var lat := float(pr.lateral)
				var ext := track.road_extent(int(pr.index))
				if lat > ext.x + 0.05 and lat < ext.y - 0.05:
					var h := track.road_height_at(int(pr.index), lat)
					if c.y > h + 0.02:
						inside += 1
				var n := (tf[i + 1] - tf[i]).cross(tf[i + 2] - tf[i])
				# The mesh is wound so that the front face points the way the
				# stored normal does; for a ground triangle that is up, which
				# puts the cross product below zero.
				if n.y > 0.02:
					flipped += 1
			_check(inside == 0, "%s: no ground pokes up into the road (%d triangles above it)" % [
				track_id, inside])
			_check(flipped == 0, "%s: no triangle of the ground is upside down (%d)" % [
				track_id, flipped])

			# The ground has to reach the road at every sample.  A bridge is
			# the stretch where the ground is deliberately far below the road
			# — the valley it crosses — and its floor is checked by the
			# feature gate instead.
			var missing := 0
			var missing_at := ""
			for i in track.sample_count():
				var sm := track.sample(i)
				if track.feature_type_at(float(sm.s)) == "bridge":
					continue
				var ext2 := track.road_extent(i)
				var reached := false
				for c2 in centroids:
					var cc: Vector3 = c2
					if absf(cc.y - float(sm.y)) > 4.0:
						continue
					var dx := cc.x - float(sm.x)
					var dz := cc.z - float(sm.z)
					if absf(dx * float(sm.tx) + dz * float(sm.tz)) > 4.0:
						continue
					var lat2 := dx * -float(sm.tz) + dz * float(sm.tx)
					if lat2 >= ext2.x - 2.0 and lat2 <= ext2.x + 0.5:
						reached = true
					if lat2 >= ext2.y - 0.5 and lat2 <= ext2.y + 2.0:
						reached = true
				if not reached:
					missing += 1
					if missing_at == "":
						missing_at = "sample %d (%.0f, %.0f)" % [i, sm.x, sm.z]
			_check(missing == 0, "%s: the ground reaches the road everywhere (%d samples without, first at %s)" % [
				track_id, missing, missing_at])

		# --- the two sides of the ground, and the cliff
		#
		# A profile per side: left and right may drop away differently, and
		# they may even have a different number of slope breaks — that is how
		# a cliff on one side and a hillside on the other is written.  The
		# cliff itself is a stretch of the profile that drops away faster
		# than it goes out: nearly vertical ground.
		var asym := 0
		var steep_breaks := 0
		var steepest := 0.0
		for i in track.sample_count():
			var sm2 := track.sample(i)
			var at := track.terrain_at(float(sm2.s))
			var left: Array = at.get("left", [])
			var right: Array = at.get("right", [])
			if left.size() != right.size():
				asym += 1
			else:
				for k in left.size():
					if absf(float(left[k].dz) - float(right[k].dz)) > 1.0:
						asym += 1
						break
			for side in [left, right]:
				for k in range(side.size() - 1):
					var w := maxf(0.001, float(side[k + 1].out) - float(side[k].out))
					var slope := absf(float(side[k + 1].dz) - float(side[k].dz)) / w
					steepest = maxf(steepest, slope)
					if slope > 1.5:
						steep_breaks += 1
		_check(asym > 0, "%s: the two sides of the ground differ somewhere (%d samples)" % [track_id, asym])
		_check(steep_breaks > 0, "%s: there is a cliff face (%d breaks steeper than 1.5, worst %.2f)" % [
			track_id, steep_breaks, steepest])

	# --- the vegetation
	if track.has_biomes():
		var scatter := TrackScatter.build(track)
		_check(not scatter.is_empty(), "%s: the vegetation scatters" % track_id)
		var inst: Dictionary = scatter.get("instances", {})
		var total := 0
		var on_road := 0
		var too_steep := 0
		var off_ground := 0
		# The terrain mesh: the ground the plants have to stand on.
		var ground_grid := {}
		var ground_faces := PackedVector3Array()
		if track.has_terrain():
			var terrain := _terrain_of(track)
			ground_faces = terrain.get("faces", PackedVector3Array())
			ground_grid = terrain.get("grid", {})
		for path in inst.keys():
			_check(ResourceLoader.exists(str(path)), "%s: the model %s exists" % [
				track_id, str(path).get_file()])
			var list: Array = inst[path]
			for i in list.size():
				var o: Dictionary = list[i]
				total += 1
				var p: Vector3 = o.pos
				var pr := track.project(p)
				if pr.is_empty():
					continue
				var ext := track.road_extent(int(pr.index))
				# Nothing grows on the road.
				if float(pr.lateral) > ext.x and float(pr.lateral) < ext.y:
					on_road += 1
				# Nor on ground steeper than the plant can hold on to: the
				# slope of the ground the plant stands on, taken from the
				# ground itself (the way the mesh builds it).
				var side := "left" if float(pr.lateral) < 0.0 else "right"
				var edge := absf(ext.x) if side == "left" else absf(ext.y)
				var out := maxf(0.0, absf(float(pr.lateral)) - edge)
				var sa := float(pr.s_along)
				var limit := float(TrackScatter.KINDS[str(o.kind)].max_slope)
				if track.terrain_slope_at(sa, out, side) > limit + 0.05:
					too_steep += 1
				# And it has to stand on the ground, not float above it or
				# sink below.
				#
				# The ground is read from the **terrain mesh** — the ground
				# the player drives past.  Re-deriving it from the route
				# (project the plant, look the profile up at that arc
				# length) is only an approximation: on a curve the arc
				# length of the projection is not the arc length the plant
				# was placed at, and where the profile changes fast (a cliff
				# meeting a ravine) that is tens of metres of difference.
				var ground := _ground_height(ground_grid, ground_faces, p.x, p.z)
				if ground == -INF:
					ground = track.ground_y_at(sa, out, side)
				# A plant is placed **on the mesh** (TrackScatter puts it on
				# the triangle of the ground), so the only difference is the
				# depth it is sunk into the ground — a couple of centimetres.
				# Anything more than that is a plant that really does hang in
				# the air.
				if absf(float(p.y) - ground) > 0.25:
					off_ground += 1
		_log("%s: vegetation %d instances, %d models" % [track_id, total, inst.size()])
		_check(total > 0, "%s: the vegetation is scattered (%d instances)" % [track_id, total])
		_check(on_road == 0, "%s: no plant grows on the road (%d)" % [track_id, on_road])
		_check(too_steep == 0, "%s: no plant stands on a cliff (%d)" % [track_id, too_steep])
		_check(off_ground == 0, "%s: every plant stands on the ground (%d off)" % [track_id, off_ground])
		# The same track always grows the same forest: the seed comes from
		# the track id, so a rebuild is the same scattered set.
		var again := TrackScatter.build(track)
		var same := true
		var a_keys := inst.keys()
		var b_keys: Array = (again.get("instances", {}) as Dictionary).keys()
		if a_keys.size() != b_keys.size():
			same = false
		else:
			for path2 in a_keys:
				var a: Array = inst[path2]
				var b: Array = (again.get("instances", {}) as Dictionary).get(path2, [])
				if a.size() != b.size():
					same = false
					break
				for i in a.size():
					if (a[i].pos as Vector3).distance_to(b[i].pos) > 0.001:
						same = false
						break
		_check(same, "%s: the vegetation is the same every time it is built" % track_id)

	# --- the structures on the edge of the road
	if track.structures.size() > 0:
		var structures := TrackStructures.build(track)
		_check(not structures.is_empty(), "%s: the structures build" % track_id)
		if not structures.is_empty():
			var sf: PackedVector3Array = structures.faces
			var sboxes: Array = structures.get("boxes", [])
			_log("%s: structures %d triangles, %d collision boxes, %d meshes" % [
				track_id, sf.size() / 3, sboxes.size(), (structures.get("meshes", []) as Array).size()])
			# A guardrail stands on the edge of the road: neither in the road
			# nor far away from it, and the beam has to be a metre above the
			# asphalt — not lying on it, not as tall as a wall.
			var worst_lat := 0.0
			var beam := 0
			var tallest := 0.0
			for i in range(0, sf.size(), 3):
				var c3 := (sf[i] + sf[i + 1] + sf[i + 2]) / 3.0
				var pr2 := track.project(c3)
				if pr2.is_empty():
					continue
				var lat3 := float(pr2.lateral)
				var ext3 := track.road_extent(int(pr2.index))
				var edge := ext3.x if lat3 < 0.0 else ext3.y
				worst_lat = maxf(worst_lat, absf(lat3 - edge))
				# The height above the road, taken at the triangle's **own**
				# arc length.  The nearest sample is up to half a sample
				# (1 m) away, and on a 7% road that is 7 cm — enough to
				# measure the rail as 1.35 m when it is 1.20 m.
				var h := c3.y - _road_y_at_s(track, float(pr2.get("s_along", 0.0)), lat3)
				tallest = maxf(tallest, h)
				if h >= 0.35 and h <= 0.95:
					beam += 1
			_check(worst_lat < 1.5, "%s: the guardrail stands on the edge of the road (worst %.2f m off)" % [
				track_id, worst_lat])
			_check(beam > 0, "%s: the guardrail has a beam above the road (%d triangles)" % [
				track_id, beam])
			_check(tallest < 1.3, "%s: the guardrail is not taller than 1.3 m (%.2f m)" % [
				track_id, tallest])
			# The collision of the rail is a box every few metres (M6): the
			# boxes have to stand where the rail stands, or the car would
			# drive through it.
			_check(sboxes.size() > 0, "%s: the guardrail has its collision (%d boxes)" % [
				track_id, sboxes.size()])
			var worst_box := 0.0
			var box_height := 0.0
			for raw in sboxes:
				var b: Dictionary = raw
				var centre: Vector3 = b["center"]
				var pr3 := track.project(centre)
				if pr3.is_empty():
					continue
				var lat4 := float(pr3.lateral)
				var ext4 := track.road_extent(int(pr3.index))
				var edge4 := absf(ext4.x) if lat4 < 0.0 else ext4.y
				worst_box = maxf(worst_box, absf(absf(lat4) - edge4))
				box_height = maxf(box_height, float((b["size"] as Vector3).y))
			_check(worst_box < 0.6, "%s: the collision boxes stand on the edge of the road (worst %.2f m off)" % [
				track_id, worst_box])
			_check(box_height > 0.5 and box_height < 1.3,
				"%s: the collision boxes are as tall as the rail (%.2f m)" % [track_id, box_height])

	# --- the features the road runs through: bridges and tunnels
	if track.has_features():
		var feats := TrackFeatures.build(track)
		_check(not feats.is_empty(), "%s: the features build" % track_id)
		if not feats.is_empty():
			var ff: PackedVector3Array = feats.faces
			_log("%s: features %d surfaces, %d collision triangles %s" % [
				track_id, int(feats.surfaces), ff.size() / 3, str(feats.get("parts", {}))])
			_check(ff.size() / 3 > 100, "%s: the features have a surface (%d triangles)" % [
				track_id, ff.size() / 3])
			for f in track.features_of("bridge"):
				_check_bridge(track, track_id, f, feats)
			for f in track.features_of("tunnel"):
				_check_tunnel(track, track_id, f, feats)

	# --- the branches: the roads that leave the route and join it again
	if track.has_branches():
		var bro := TrackBranches.build(track)
		_check(not bro.is_empty(), "%s: the branches build" % track_id)
		if not bro.is_empty():
			_log("%s: %d branch(es), %s" % [
				track_id, bro.size(), ", ".join(bro.map(func(b): return "%s %d tris" % [b.id, (b.faces as PackedVector3Array).size() / 3]))])
			var routes := track.branch_routes()
			for k in bro.size():
				_check_branch(track, track_id, track.branches[k], bro[k], routes[k])

	# --- the props: lamps, signs, barriers, cones, fences
	if track.has_props():
		_check_props(track, track_id)

	# --- the settlements: the buildings along the road
	if track.has_settlements():
		_check_settlements(track, track_id)

	# --- the parallel highways: roads beside the route at their own level
	if track.has_highways():
		_check_highways(track, track_id)

	# --- the background traffic on the highways
	if track.has_highways():
		_check_traffic(track, track_id)

	# --- the triangle budget (M6)
	_check_triangle_budget(track, track_id)

	# --- the start line
	#
	# The start line is a point *on the route*, not a coordinate the game data
	# happened to have: it has to sit on a centerline sample of the route, and
	# the driving direction has to be the direction of the route there.
	var start := track.start_point
	var on_road := track.project(start)
	_check(on_road.get("on_road", false), "%s: the start line is on the road" % track_id)

	# The start line sits on a centerline sample, so the lateral offset to it
	# is zero. "Somewhere on the road" is not enough: the car spawns here, and
	# a start line half a road width to the side puts the car on the kerb.
	var start_sample := -1
	var best_d := INF
	for i in track.sample_count():
		var sm := track.sample(i)
		var d := Vector2(float(sm.x) - start.x, float(sm.z) - start.z).length()
		if d < best_d:
			best_d = d
			start_sample = i
	_check(best_d < 0.5, "%s: the start line is on a centerline sample (%.2f m)" % [track_id, best_d])
	var lateral := 999.0
	var route_dir := Vector3.ZERO
	if start_sample >= 0:
		var sm0 := track.sample(start_sample)
		# The lateral axis points to the right of the driving direction.
		lateral = absf((start.x - float(sm0.x)) * -float(sm0.tz) + (start.z - float(sm0.z)) * float(sm0.tx))
		route_dir = Vector3(float(sm0.tx), 0.0, float(sm0.tz))
	_check(lateral < 0.5, "%s: the start line is on the centerline (%.2f m off)" % [track_id, lateral])

	# The driving direction has to point along the route.
	var yaw := track.start_yaw
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var align := rad_to_deg(absf(acos(clampf(fwd.dot(route_dir), -1.0, 1.0))))
	_check(align < 5.0, "%s: the start direction follows the road (%.1f° off)" % [track_id, align])

	# The finish line is the end of the route.
	var last_sm := track.sample(track.sample_count() - 1)
	var finish_d := Vector2(float(last_sm.x) - track.finish_point.x, float(last_sm.z) - track.finish_point.z).length()
	_check(finish_d < 0.5, "%s: the finish line is the end of the route (%.2f m)" % [track_id, finish_d])

	# --- the start line and the finish line painted on the road
	#
	# The chequered band is paint on the road. It has to lie on the asphalt
	# (not hover over it) and it has to cover the line it marks: the start
	# band under the start line, the finish band at the end of the route.
	var lines: Dictionary = TrackLines.build(track)
	var line_mesh: ArrayMesh = lines.get("mesh", null)
	_check(line_mesh != null and line_mesh.get_surface_count() == 2,
		"%s: the start and finish lines are painted" % track_id)
	if line_mesh == null or line_mesh.get_surface_count() == 0:
		return
	var bands: Array = lines.get("bands", [])
	var start_arc := 0.0
	for i in track.sample_count():
		var sm := track.sample(i)
		if Vector2(float(sm.x) - start.x, float(sm.z) - start.z).length() < 0.5:
			start_arc = float(sm.s)
			break
	var start_ok := false
	var finish_ok := false
	for b in bands:
		var bs0 := float(b.get("s0", 0.0))
		var bs1 := float(b.get("s1", 0.0))
		var left := float(b.get("lateral_left", 0.0))
		var right := float(b.get("lateral_right", 0.0))
		if str(b.get("name", "")) == "start":
			# The band covers the start line and the centreline of the road.
			start_ok = bs0 <= start_arc and start_arc <= bs1 and left <= 0.0 and 0.0 <= right
		elif str(b.get("name", "")) == "finish":
			# The band ends at the **last sample** of the route.  The route's
			# length can be up to one sample longer than that — the samples
			# are evenly spaced, the route is not — so the band is compared
			# with the last sample, not with the length.
			var last_s := float(track.sample(track.sample_count() - 1).s)
			finish_ok = absf(bs1 - last_s) < 0.5 and left <= 0.0 and 0.0 <= right
	_check(start_ok, "%s: the start band covers the start line" % track_id)
	_check(finish_ok, "%s: the finish band ends at the end of the route" % track_id)

	# The paint has to lie on the road: every corner of it has to sit on a
	# road triangle, right above its surface. Comparing against the cross
	# sections would not do — the road between two samples is a quad, and its
	# surface is not the height of either sample.
	var off_road := 0
	var worst_off := 0.0
	for surface in range(line_mesh.get_surface_count()):
		var arr := line_mesh.surface_get_arrays(surface)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for v in verts:
			var off := _height_off(grid, faces, v)
			if off >= INF:
				off_road += 1
				continue
			if off > worst_off:
				worst_off = off
	_check(off_road == 0, "%s: the paint stays on the road (%d corners off)" % [track_id, off_road])
	_check(worst_off < 0.08, "%s: the paint lies on the asphalt (worst %.3f m off)" % [
		track_id, worst_off])

	# --- the checkpoints
	var prev_s := -1.0
	var ordered := true
	var covered := true
	for cp in track.checkpoints:
		var s := float(cp.get("s", 0.0))
		if s < prev_s:
			ordered = false
		prev_s = s
		var p: Dictionary = track.project(Vector3(float(cp.get("x", 0.0)), 0.0, float(cp.get("z", 0.0))))
		if not p.get("on_road", false):
			covered = false
			_log("  checkpoint %d at s=%.0f is off the road (lateral %.1f m, sample %d)" % [
				int(cp.get("index", -1)), s, float(p.get("lateral", 0.0)), int(p.get("index", -1))])
	_check(ordered, "%s: the checkpoints are ordered along the route" % track_id)
	_check(covered, "%s: every checkpoint sits on the road" % track_id)
	var last_s := float(track.checkpoints[track.checkpoints.size() - 1].get("s", 0.0))
	_check(last_s > track.length * 0.9, "%s: the checkpoints reach the finish line" % track_id)

	# --- the road beyond the ends of the route has to stay
	#
	# The rebuild only covers the race route. The imported road past its ends
	# is the only thing left to drive on there — when the scenery filter drops
	# it too, the car falls off the end of the track as soon as it drives
	# backwards off the start line.
	var road_filter := TrackBuilder.road_filter(track)
	var scenery_filter := TrackBuilder.scenery_filter(track)
	var first := track.sample(0)
	var last := track.sample(track.sample_count() - 1)
	var middle := track.sample(track.sample_count() / 2)
	var fwd0 := Vector3(first.tx, 0.0, first.tz)
	var fwd1 := Vector3(last.tx, 0.0, last.tz)
	# Several distances, not just one: the rule cuts the road at the end of the
	# route, so a single probe could sit inside a lucky triangle.
	var before_ok := true
	var after_ok := true
	for d in [5.0, 10.0, 20.0, 40.0]:
		var dist := float(d)
		var b: Vector3 = Vector3(first.x, first.y, first.z) - fwd0 * dist
		var a: Vector3 = Vector3(last.x, last.y, last.z) + fwd1 * dist
		if not bool(road_filter.call("rd_probe", b)):
			before_ok = false
		if not bool(road_filter.call("rd_probe", a)):
			after_ok = false
	_check(before_ok, "%s: the road before the start line stays" % track_id)
	_check(after_ok, "%s: the road past the finish line stays" % track_id)
	_check(not bool(road_filter.call("rd_probe", Vector3(middle.x, middle.y, middle.z))),
		"%s: the road under the route is replaced by the rebuild" % track_id)
	_check(not bool(scenery_filter.call("rd_probe", Vector3(middle.x, middle.y, middle.z))),
		"%s: the road does not end up in the scenery" % track_id)
	_check(bool(scenery_filter.call("tree_probe", Vector3(middle.x, middle.y, middle.z))),
		"%s: the terrain ends up in the scenery" % track_id)

	# --- the scenery
	var spec: Dictionary = CarSpecs.TRACKS.get(track_id, {})
	var map_bin := str(spec.get("map_bin", ""))
	if map_bin != "":
		var built := RenfsMesh.build_map(map_bin)
		_check(not built.is_empty(), "%s: the imported model still loads" % track_id)
		var all_faces: PackedVector3Array = built.collision_faces
		_log("%s: imported model %d collision triangles" % [track_id, all_faces.size() / 3])

		# --- the rebuilt road has to sit on the imported model's road surface
		#
		# The whole point of the rebuild is to reproduce the original road, only
		# as data. If the heights drift the car floats above the road or sinks
		# into it, and none of the checks above would notice: the route still
		# looks right, the road still covers it.
		#
		# The comparison is "does the rebuilt height match one of the road
		# surfaces at this spot", not "the highest one": the original maps are
		# multi-level (a road under an overpass), and the road sheets are
		# separate quads that do not quite meet — a point in the middle of
		# the centre line can fall into a seam between two of them.
		var buckets := _road_surface_buckets(built)

		# --- a road on another level has to stay
		#
		# A level can have several roads stacked on top of each other (a road
		# under an overpass). The rebuild only replaces the one the route runs
		# on — dropping the other one would leave a hole in the world.
		var wrong_level := 0
		var probe_step := maxi(1, track.sample_count() / 60)
		for i in range(0, track.sample_count(), probe_step):
			var sm := track.sample(i)
			for tri in _surface_triangles(buckets, sm.x, sm.z, 14.0):
				var centroid: Vector3 = ((tri[0] as Vector3) + (tri[1] as Vector3) + (tri[2] as Vector3)) / 3.0
				var p := track.project(centroid)
				if p.is_empty():
					continue
				var ext2 := track.road_extent(int(p.index))
				var lat2 := float(p.lateral)
				if lat2 < ext2.x or lat2 > ext2.y:
					continue
				var h2 := track.road_height_at(int(p.index), lat2)
				if absf(centroid.y - h2) <= TrackBuilder.LEVEL_TOLERANCE:
					continue
				if not bool(road_filter.call("rd_probe", centroid)):
					wrong_level += 1
		_check(wrong_level == 0,
			"%s: the roads on another level stay (%d dropped)" % [track_id, wrong_level])

		var worst_h := 0.0
		var worst_s := 0.0
		var matched := 0
		var h_step := maxi(1, track.sample_count() / 200)
		var h_total := 0
		for i in range(0, track.sample_count(), h_step):
			var sm := track.sample(i)
			h_total += 1
			var heights := _surface_heights(buckets, sm.x, sm.z)
			if heights.is_empty():
				continue
			var best: float = INF
			for h in heights:
				best = minf(best, absf(h - sm.y))
			if best > 0.05:
				if best > worst_h:
					worst_h = best
					worst_s = sm.s
			else:
				matched += 1
		_check(matched > h_total * 0.9,
			"%s: the rebuilt road sits on the original road (%d of %d samples)" % [
				track_id, matched, h_total])
		_check(worst_h < 0.05,
			"%s: the rebuilt road matches the original road (worst %.3f m at s=%.0f)" % [
				track_id, worst_h, worst_s])


# --- the triangle budget

## The gate of the triangle budget: the static geometry and the instanced
## scenery each stay inside their budget per kilometre of route.
##
## The scenery is counted per instance: a plant is drawn as many times as it
## is planted, so the number of triangles of the model times the number of
## instances is what the GPU sees.
func _check_triangle_budget(track: TrackData, track_id: String) -> void:
	var km := maxf(track.length / 1000.0, 0.001)
	var static_tris := 0

	var road := TrackBuilder.build_road(track)
	static_tris += (road.get("faces", PackedVector3Array()) as PackedVector3Array).size() / 3
	if track.has_terrain():
		var terrain := TrackTerrain.build(track)
		static_tris += (terrain.get("faces", PackedVector3Array()) as PackedVector3Array).size() / 3
	var structures := TrackStructures.build(track)
	static_tris += (structures.get("faces", PackedVector3Array()) as PackedVector3Array).size() / 3
	if track.has_features():
		var feats := TrackFeatures.build(track)
		static_tris += (feats.get("faces", PackedVector3Array()) as PackedVector3Array).size() / 3
	if track.has_branches():
		for b in TrackBranches.build(track):
			static_tris += ((b as Dictionary).get("faces", PackedVector3Array()) as PackedVector3Array).size() / 3
	if track.has_highways():
		for h in TrackHighways.build(track):
			var hd: Dictionary = h
			static_tris += (hd.get("road_faces", PackedVector3Array()) as PackedVector3Array).size() / 3
			static_tris += (hd.get("deck_faces", PackedVector3Array()) as PackedVector3Array).size() / 3
			static_tris += (hd.get("pier_faces", PackedVector3Array()) as PackedVector3Array).size() / 3

	var scenery_tris := 0
	var scenery_count := 0
	var groups: Array = []
	if track.has_biomes():
		groups.append(TrackScatter.build(track).get("instances", {}))
	if track.has_props():
		groups.append(TrackProps.build(track).get("instances", {}))
	if track.has_settlements():
		groups.append(TrackSettlements.build(track).get("instances", {}))
	for group in groups:
		var instances: Dictionary = group
		for path in instances.keys():
			var list: Array = instances[path]
			scenery_count += list.size()
			scenery_tris += list.size() * _model_triangles(str(path))

	_log("%s: %d static triangles, %d scenery triangles (%d instances, %.2f km)" % [
		track_id, static_tris, scenery_tris, scenery_count, km])
	var static_budget := STATIC_TRIANGLES_PER_KM * km
	var scenery_budget := SCENERY_TRIANGLES_PER_KM * km
	_check(static_tris <= static_budget,
		"%s: the static geometry is inside the budget (%d of %d triangles)" % [
			track_id, static_tris, int(static_budget)])
	_check(scenery_tris <= scenery_budget,
		"%s: the scenery is inside the budget (%d of %d triangles)" % [
			track_id, scenery_tris, int(scenery_budget)])


## The triangles of a model scene: every mesh part of the imported scene.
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


# --- the features

## The gate of one bridge: a girder under the deck, parapets on both edges,
## nothing poking above the parapets, an abutment at each end, and every pier
## standing on the ground under the deck (the ground the player sees, not the
## number the pier was built from).
func _check_bridge(track: TrackData, track_id: String, f: Dictionary,
		feats: Dictionary) -> void:
	var faces: PackedVector3Array = feats.faces
	var from_s := float(f.get("from_s", 0.0))
	var to_s := float(f.get("to_s", 0.0))
	var girder := 0
	var above := 0
	var left_wall := 0
	var right_wall := 0
	for i in range(0, faces.size(), 3):
		var c := (faces[i] + faces[i + 1] + faces[i + 2]) / 3.0
		var pr := track.project(c)
		if pr.is_empty():
			continue
		var sa := float(pr.s_along)
		if sa < from_s - 1.0 or sa > to_s + 1.0:
			continue
		var lat := float(pr.lateral)
		var idx := int(pr.index)
		var ext := track.road_extent(idx)
		if lat <= ext.x or lat >= ext.y:
			continue
		var dy := c.y - track.road_height_at(idx, lat)
		if dy > 1.2:
			above += 1
		elif dy < -0.15 and dy > -1.8:
			girder += 1
		if dy > 0.5 and dy < 1.2:
			if lat < ext.x + 0.45:
				left_wall += 1
			if lat > ext.y - 0.45:
				right_wall += 1
	_check(girder > 0, "%s: the bridge has a girder under the deck (%d triangles)" % [track_id, girder])
	_check(above == 0, "%s: nothing of the bridge rises above the parapets (%d triangles)" % [track_id, above])
	_check(left_wall > 0 and right_wall > 0, "%s: the bridge has a parapet on both edges (%d / %d triangles)" % [
		track_id, left_wall, right_wall])

	# The abutments: a wall under the deck at each end, closing the open girder
	# into the ground.  One box is 12 triangles, so both ends are 24.
	var abut := int(feats.get("parts", {}).get("abutment", 0))
	_check(abut >= 24, "%s: the bridge has an abutment at each end (%d triangles)" % [
		track_id, abut])

	# The piers: the lowest point of the bridge at a pier has to sit on the
	# terrain under the deck.  The ground is read from the terrain mesh itself
	# — the mesh the player drives past — so a floor that stops short of the
	# pier is caught here.
	var ground_grid := {}
	var ground_faces := PackedVector3Array()
	if track.has_terrain():
		var terrain := TrackTerrain.build(track)
		ground_faces = terrain.get("faces", PackedVector3Array())
		ground_grid = _triangle_grid(ground_faces)
	var piers: Array = f.get("piers", [])
	_check(not piers.is_empty(), "%s: the bridge has piers (%d)" % [track_id, piers.size()])
	for p in piers:
		var s := float(p)
		var br := track.bracket_at(s)
		if br.is_empty():
			_check(false, "%s: pier at s=%.0f m is on the route" % [track_id, s])
			continue
		var i := int(br.ia)
		if int(br.ib) != int(br.ia) and float(br.t) >= 0.5:
			i = int(br.ib)
		var sm := track.sample(i)
		var ext2 := track.road_extent(i)
		var span := ext2.y - ext2.x
		var nx := -float(sm.tz)
		var nz := float(sm.tx)
		var ok := true
		for sign in [-1.0, 1.0]:
			var lateral: float = float(sign) * span * TrackFeatures.PIER_OFFSET
			var cx: float = float(sm.x) + nx * lateral
			var cz: float = float(sm.z) + nz * lateral
			var low := INF
			var found := 0
			for k in range(0, faces.size(), 3):
				for v in [faces[k], faces[k + 1], faces[k + 2]]:
					var pv: Vector3 = v
					if Vector2(pv.x - cx, pv.z - cz).length() > 1.3:
						continue
					low = minf(low, pv.y)
					found += 1
			var ground := _ground_height(ground_grid, ground_faces, cx, cz)
			if found == 0:
				ok = false
				_log("  pier at s=%.1f lateral=%.1f: no geometry" % [s, lateral])
			elif ground == -INF:
				ok = false
				_log("  pier at s=%.1f lateral=%.1f: no ground under the bridge" % [s, lateral])
			elif absf(low - ground) > 0.3:
				ok = false
				_log("  pier at s=%.1f lateral=%.1f: bottom %.2f m, ground %.2f m (%0.2f off)" % [
					s, lateral, low, ground, low - ground])
		_check(ok, "%s: the pier at s=%.0f m stands on the ground under the bridge" % [track_id, s])


## The gate of one tunnel: an arch over the road closed at the crown and
## standing on both edges of the road, a shell around it, a portal face at
## each end that faces out of the tunnel, lamps when the description asks for
## them, and no plant growing inside it.
func _check_tunnel(track: TrackData, track_id: String, f: Dictionary,
		feats: Dictionary) -> void:
	var from_s := float(f.get("from_s", 0.0))
	var to_s := float(f.get("to_s", 0.0))
	var faces: PackedVector3Array = feats.faces
	var wall_l := 0
	var wall_r := 0
	var crown := 0
	var shell := 0
	var portal_in := 0
	var portal_out := 0
	var collar_in := 0
	var collar_out := 0
	var wall_top := TrackFeatures.TUNNEL_WALL
	var crown_top := TrackFeatures.TUNNEL_WALL + TrackFeatures.TUNNEL_CROWN
	for i in range(0, faces.size(), 3):
		var c := (faces[i] + faces[i + 1] + faces[i + 2]) / 3.0
		var pr := track.project(c)
		if pr.is_empty():
			continue
		var sa := float(pr.s_along)
		if sa < from_s - 1.5 or sa > to_s + 1.5:
			continue
		var idx := int(pr.index)
		var ext := track.road_extent(idx)
		var lat := float(pr.lateral)
		var dy := c.y - track.road_height_at(idx, clampf(lat, ext.x, ext.y))
		# The two portal faces: the end samples of the tunnel, facing away
		# from its middle.  The mesh is wound so the cross product points
		# against the face normal, so "facing out" reads the other way round.
		var n := (faces[i + 1] - faces[i]).cross(faces[i + 2] - faces[i])
		var nl := n.length()
		if nl > 1e-9:
			var sm := track.sample(idx)
			var along := n / nl
			along.y = 0.0
			var fwd := Vector3(float(sm.tx), 0.0, float(sm.tz))
			if absf(sa - from_s) < 1.4 and along.normalized().dot(fwd) > 0.7 and dy > 1.0:
				portal_in += 1
			if absf(sa - to_s) < 1.4 and along.normalized().dot(fwd) < -0.7 and dy > 1.0:
				portal_out += 1
		# The collar sticks out of the mountain: some of it lies past each end.
		if sa < from_s - 0.2 and sa > from_s - 1.5:
			collar_in += 1
		if sa > to_s + 0.2 and sa < to_s + 1.5:
			collar_out += 1
		if sa < from_s or sa > to_s:
			continue
		# The inner wall stands on the edge of the road, up to the springline.
		if dy > 0.3 and dy < wall_top + 0.3:
			if absf(lat - ext.x) < 0.3:
				wall_l += 1
			if absf(lat - ext.y) < 0.3:
				wall_r += 1
		# And the arch closes over the road at the crown.
		if absf(lat) < 1.2 and dy > wall_top + TrackFeatures.TUNNEL_CROWN - 0.8 \
				and dy < crown_top + 0.8:
			crown += 1
		# The shell stands outside the road, a wall thickness further out.
		if absf(lat - (ext.x - TrackFeatures.TUNNEL_SHELL)) < 0.4 and dy < wall_top + TrackFeatures.TUNNEL_SHELL + 0.5:
			shell += 1
		if absf(lat) < 1.5 and dy > crown_top + TrackFeatures.TUNNEL_SHELL - 0.8:
			shell += 1
	# The lamp strip is a light, not a wall — it is not part of the
	# collision faces (M6 put the rock shell out of them).  It gets its own
	# list, and this is where it is actually looked for: **on** the wall,
	# above the road.
	var lamp_faces: PackedVector3Array = feats.get("lamp_faces", PackedVector3Array())
	var lamp_strip := 0
	for i in range(0, lamp_faces.size(), 3):
		var c := (lamp_faces[i] + lamp_faces[i + 1] + lamp_faces[i + 2]) / 3.0
		var pr := track.project(c)
		if pr.is_empty():
			continue
		var sa := float(pr.s_along)
		if sa < from_s - 1.5 or sa > to_s + 1.5:
			continue
		var idx := int(pr.index)
		var ext := track.road_extent(idx)
		var lat := float(pr.lateral)
		var dy := c.y - _road_y_at_s(track, sa, clampf(lat, ext.x, ext.y))
		if dy > TrackFeatures.TUNNEL_LAMP_LO - 0.15 and dy < TrackFeatures.TUNNEL_LAMP_HI + 0.15 \
				and (absf(lat - ext.x) < 0.3 or absf(lat - ext.y) < 0.3):
			lamp_strip += 1
	_check(wall_l > 0 and wall_r > 0, "%s: the tunnel has a wall on both edges of the road (%d / %d triangles)" % [
		track_id, wall_l, wall_r])
	_check(crown > 0, "%s: the arch of the tunnel closes over the road (%d triangles at the crown)" % [
		track_id, crown])
	_check(shell > 0, "%s: the tunnel has a shell around it (%d triangles)" % [track_id, shell])
	_check(portal_in > 0 and portal_out > 0,
		"%s: the tunnel has a portal at each end facing out (%d / %d triangles)" % [
			track_id, portal_in, portal_out])
	var portal_parts := int(feats.get("parts", {}).get("portal", 0))
	_check(portal_parts > 0, "%s: the tunnel has a concrete portal collar (%d triangles)" % [
		track_id, portal_parts])
	_check(collar_in > 0 and collar_out > 0,
		"%s: the portal collar sticks out of both ends (%d / %d triangles)" % [
			track_id, collar_in, collar_out])
	if bool(f.get("lights", true)):
		_check(lamp_strip > 0, "%s: the tunnel has a lamp strip along its walls (%d triangles)" % [
			track_id, lamp_strip])
		# The lights themselves: inside the tunnel, over the road, under the
		# arch, and no gap wider than one spacing.
		var lights: Array = feats.get("lights", [])
		_check(lights.size() >= 2, "%s: the tunnel has lights inside it (%d)" % [
			track_id, lights.size()])
		var prev := -1.0e9
		var light_ok := true
		for li in lights:
			var ld: Dictionary = li
			var lp: Vector3 = ld.pos
			var prl := track.project(lp)
			if prl.is_empty():
				light_ok = false
				continue
			var ls := float(prl.s_along)
			var llat := float(prl.lateral)
			var lidx := int(prl.index)
			var lext := track.road_extent(lidx)
			var ldy := lp.y - track.road_height_at(lidx, clampf(llat, lext.x, lext.y))
			if ls < from_s or ls > to_s:
				light_ok = false
				_log("  tunnel light at s=%.1f is outside the tunnel" % ls)
			if llat < lext.x or llat > lext.y:
				light_ok = false
				_log("  tunnel light at s=%.1f is off the road (lateral %.1f)" % [ls, llat])
			if ldy < 1.0 or ldy > crown_top - 0.5:
				light_ok = false
				_log("  tunnel light at s=%.1f hangs at %.2f m" % [ls, ldy])
			if prev > -1.0e8 and ls - prev > TrackFeatures.TUNNEL_LIGHT_SPACING + 1.0:
				light_ok = false
				_log("  tunnel lights leave a gap: %.1f m between %.1f and %.1f" % [
					ls - prev, prev, ls])
			prev = ls
		_check(light_ok, "%s: the tunnel lights hang over the road, spaced out" % track_id)
	# Nothing grows inside the tunnel.
	if track.has_biomes():
		var scatter := TrackScatter.build(track)
		var inst: Dictionary = scatter.get("instances", {})
		var in_tunnel := 0
		for path in inst.keys():
			for o in inst[path]:
				var p: Vector3 = o.pos
				var pr2 := track.project(p)
				if pr2.is_empty():
					continue
				var sa2 := float(pr2.s_along)
				if sa2 >= from_s and sa2 <= to_s:
					in_tunnel += 1
		_check(in_tunnel == 0, "%s: nothing grows inside the tunnel (%d plants)" % [track_id, in_tunnel])


# --- the props

## The gate of the props: every one stands on the ground beside the road — not
## on the road itself, not on a bridge or in a tunnel, not on a branch road,
## not on a slope steeper than TrackProps.MAX_SLOPE; along each rule they come
## one spacing apart, and a rule that asks for both sides gets both.
func _check_props(track: TrackData, track_id: String) -> void:
	var built := TrackProps.build(track)
	var instances: Dictionary = built.get("instances", {})
	_check(int(built.get("count", 0)) > 0, "%s: the props build" % track_id)
	var branches: Array = track.side_roads()
	var terrain := _terrain_of(track)
	var ground_grid: Dictionary = terrain.get("grid", {})
	var ground_faces: PackedVector3Array = terrain.get("faces", PackedVector3Array())
	var by_rule := {}
	var off_road := 0
	var in_feature := 0
	var on_branch := 0
	var steep := 0
	var worst_ground := 0.0
	var total := 0
	var gantries: Array = []
	for path in instances.keys():
		for raw in instances[path]:
			var inst: Dictionary = raw
			total += 1
			# A gantry stands **over** the road: it has its own rules, the
			# ground props below do not apply to it.
			if str(inst.get("mount", "ground")) == "gantry":
				gantries.append(inst)
				continue
			var k := int(inst.get("rule", -1))
			if not by_rule.has(k):
				by_rule[k] = []
			(by_rule[k] as Array).append(inst)
			var pos: Vector3 = inst.pos
			var side := str(inst.get("side", "right"))
			var offset := float(inst.get("offset", 0.0))
			var s := float(inst.get("s", 0.0))
			# Not on the road: its centre is outside the road's span.
			var pr := track.project(pos)
			if pr.is_empty() or bool(pr.get("on_road", false)):
				off_road += 1
			# Not on a bridge or in a tunnel.
			var ft := track.feature_type_at(s)
			if ft == "bridge" or ft == "tunnel":
				in_feature += 1
			# Not on a branch road.
			if TrackScatter._on_branch(branches, pos, 0.0):
				on_branch += 1
			# The ground under it: the **mesh** the player sees.  A prop is
			# placed on it, so it has to be *on* it — one that hangs in the
			# air is one the player can see hanging in the air.  And the
			# ground may not be steeper than the prop can hold on to.
			var ground := _ground_height(ground_grid, ground_faces, pos.x, pos.z)
			if ground == -INF:
				ground = track.ground_y_at(s, offset, side)
			var gap := absf((pos.y + TrackProps.SINK) - ground)
			worst_ground = maxf(worst_ground, gap)
			if track.terrain_slope_at(s, offset, side) > TrackProps.MAX_SLOPE + 1e-6:
				steep += 1
	_log("%s: %d props" % [track_id, total])
	_check(off_road == 0, "%s: no prop stands on the road (%d do)" % [track_id, off_road])
	_check(in_feature == 0, "%s: no prop stands on a bridge or in a tunnel (%d do)" % [
		track_id, in_feature])
	_check(on_branch == 0, "%s: no prop stands on a branch road or a highway (%d do)" % [track_id, on_branch])
	_check(steep == 0, "%s: no prop stands on a steep slope (%d do)" % [track_id, steep])
	_check(worst_ground < 0.05, "%s: every prop stands on the ground (worst %.3f m off)" % [
		track_id, worst_ground])
	# Along a rule: one spacing apart, with holes only where a spot was
	# skipped (a bridge, a tunnel, a branch road, a slope): the step between
	# two placed props is a whole multiple of the spacing.
	var bad_step := 0
	var bad_side := 0
	for k in by_rule.keys():
		var rule: Dictionary = track.props[k]
		var list: Array = by_rule[k]
		var spacing := float(rule.get("spacing", 30.0))
		var side_rule := str(rule.get("side", "right"))
		var per_side := {}
		for raw in list:
			var inst: Dictionary = raw
			var side := str(inst.get("side", "right"))
			if not per_side.has(side):
				per_side[side] = []
			(per_side[side] as Array).append(float(inst.get("s", 0.0)))
		if side_rule == "both" and per_side.size() < 2:
			bad_side += 1
		for side in per_side.keys():
			if side_rule != "both" and side != side_rule:
				bad_side += 1
			var ss: Array = per_side[side]
			ss.sort()
			for i in range(1, ss.size()):
				var delta := float(ss[i]) - float(ss[i - 1])
				if delta < spacing - 1e-3:
					bad_step += 1
					continue
				var n := roundf(delta / spacing)
				if n < 1.0 or absf(delta - n * spacing) > 0.05:
					bad_step += 1
	_check(bad_step == 0, "%s: the props come one spacing apart (%d bad steps)" % [
		track_id, bad_step])
	_check(bad_side == 0, "%s: each rule keeps to its sides (%d bad)" % [track_id, bad_side])
	_check_gantries(track, track_id, gantries)


## The gate of the gantries: each one stands on the centerline of the road, on
## its surface, with the sign facing the traffic that comes towards it, and
## without a collision box (a box around it would be a wall across the road).
func _check_gantries(track: TrackData, track_id: String, gantries: Array) -> void:
	if gantries.is_empty():
		return
	_log("%s: %d gantries" % [track_id, gantries.size()])
	var off_center := 0
	var off_surface := 0
	var bad_yaw := 0
	var in_tunnel := 0
	var with_collision := 0
	var by_rule := {}
	for raw in gantries:
		var inst: Dictionary = raw
		var pos: Vector3 = inst.pos
		var s := float(inst.get("s", 0.0))
		var k := int(inst.get("rule", -1))
		if not by_rule.has(k):
			by_rule[k] = []
		(by_rule[k] as Array).append(s)
		# It stands on the centerline of the road.
		var pr := track.project(pos)
		if pr.is_empty() or absf(float(pr.get("lateral", 99.0))) > 0.2:
			off_center += 1
			continue
		# Its feet are on the road surface: the height of the road at that
		# arc length (the cross-section is flat at the centerline).
		var br0 := track.bracket_at(s)
		if not br0.is_empty():
			var surface := lerpf(float(track.sample(int(br0.ia)).y),
				float(track.sample(int(br0.ib)).y), float(br0.t))
			if absf((pos.y + TrackProps.GANTRY_SINK) - surface) > 0.05:
				off_surface += 1
		# The sign faces the traffic that comes towards it: the model's local
		# +X points along the route.
		var br := track.bracket_at(s)
		var yaw := float(inst.get("yaw", 0.0))
		if not br.is_empty():
			var ia := int(br.ia)
			var ib := int(br.ib)
			var t := float(br.t)
			var tx := lerpf(float(track.sample(ia).tx), float(track.sample(ib).tx), t)
			var tz := lerpf(float(track.sample(ia).tz), float(track.sample(ib).tz), t)
			var want := atan2(-tz, tx)
			if k >= 0 and k < track.props.size():
				want += deg_to_rad(float(track.props[k].get("yaw", 0.0)))
			var diff := absf(angle_difference(yaw, want))
			if diff > 0.02:
				bad_yaw += 1
		if track.feature_type_at(s) == "tunnel":
			in_tunnel += 1
		if not bool(inst.get("no_collision", false)):
			with_collision += 1
	_check(off_center == 0, "%s: every gantry stands on the centerline (%d do not)" % [
		track_id, off_center])
	_check(off_surface == 0, "%s: every gantry stands on the road surface (%d do not)" % [
		track_id, off_surface])
	_check(bad_yaw == 0, "%s: every gantry faces the traffic (%d do not)" % [track_id, bad_yaw])
	_check(in_tunnel == 0, "%s: no gantry stands in a tunnel (%d do)" % [track_id, in_tunnel])
	_check(with_collision == 0, "%s: no gantry has a collision box (%d do)" % [
		track_id, with_collision])
	# Along a rule: one spacing apart, like the other props.
	var bad_step := 0
	for k in by_rule.keys():
		var rule: Dictionary = track.props[k]
		var spacing := float(rule.get("spacing", 30.0))
		var ss: Array = by_rule[k]
		ss.sort()
		for i in range(1, ss.size()):
			var delta := float(ss[i]) - float(ss[i - 1])
			if delta < spacing - 1e-3:
				bad_step += 1
				continue
			var n := roundf(delta / spacing)
			if n < 1.0 or absf(delta - n * spacing) > 0.05:
				bad_step += 1
	_check(bad_step == 0, "%s: the gantries come one spacing apart (%d bad steps)" % [
		track_id, bad_step])


# --- the traffic

## The gate of the background traffic: the cars stay on their highway, in
## their lane, on the road surface; they never end up on the race route; and
## they drive (their position changes with the time).
func _check_traffic(track: TrackData, track_id: String) -> void:
	var groups := TrackTraffic.build(track)
	_check(groups.size() > 0, "%s: the traffic builds" % track_id)
	if groups.is_empty():
		return
	var total := 0
	var off_road := 0
	var on_route := 0
	var worst_lane := 0.0
	var worst_height := 0.0
	var moved := 0
	var same := true
	for group in groups:
		var g: Dictionary = group
		var route: TrackData = g.get("route", null)
		var length := float(g.get("length", 0.0))
		var cars: Array = g.get("cars", [])
		total += cars.size()
		for raw in cars:
			var car: Dictionary = raw
			var s := float(car.get("s", 0.0))
			var lane := float(car.get("lane", 0.0))
			var dir := float(car.get("dir", 1.0))
			var xf := TrackTraffic.car_xform(route, s, lane, dir)
			var pos: Vector3 = xf.origin
			var pr := route.project(pos)
			if pr.is_empty() or not bool(pr.get("on_road", false)):
				off_road += 1
				continue
			worst_lane = maxf(worst_lane, absf(float(pr.lateral) - lane))
			worst_height = maxf(worst_height,
				absf(pos.y - route.road_height_at(int(pr.index), float(pr.lateral))))
			# The car drives on the highway, not on the race route.
			var pr2 := track.project(pos)
			if not pr2.is_empty() and bool(pr2.get("on_road", false)):
				on_route += 1
			# And it drives: a second later it is somewhere else.
			var ahead := TrackTraffic.car_xform(route, fposmod(s + dir * 10.0, length), lane, dir)
			if ahead.origin.distance_to(pos) > 1.0:
				moved += 1
	# The traffic is deterministic: the same track always has the same cars.
	var again := TrackTraffic.build(track)
	for i in range(0, mini(groups.size(), again.size())):
		var a: Array = (groups[i] as Dictionary).get("cars", [])
		var b: Array = (again[i] as Dictionary).get("cars", [])
		if a.size() != b.size():
			same = false
			continue
		for j in range(0, a.size()):
			var ca: Dictionary = a[j]
			var cb: Dictionary = b[j]
			if absf(float(ca.get("s", 0.0)) - float(cb.get("s", 0.0))) > 1e-6:
				same = false
	_log("%s: %d cars on the highways" % [track_id, total])
	_check(total > 0, "%s: %d cars drive on the highway(s)" % [track_id, total])
	_check(off_road == 0, "%s: every car stays on its highway (%d do not)" % [track_id, off_road])
	_check(on_route == 0, "%s: no car drives on the race route (%d do)" % [track_id, on_route])
	_check(worst_lane < 0.05, "%s: the cars stay in their lane (worst %.3f m off)" % [
		track_id, worst_lane])
	_check(worst_height < 0.05, "%s: the cars stand on the road (worst %.3f m off)" % [
		track_id, worst_height])
	_check(moved == total, "%s: every car moves (%d of %d)" % [track_id, moved, total])
	_check(same, "%s: the traffic is the same every time it is built" % track_id)


# --- the settlements

## The gate of the settlements: every building stands on the ground in the
## band the rule asks for — not on the road, not on a bridge or in a tunnel,
## not on a branch road, not on ground steeper than TrackSettlements.MAX_SLOPE;
## along each rule they come one spacing apart, and a rule that asks for both
## sides gets both.
func _check_settlements(track: TrackData, track_id: String) -> void:
	var built := TrackSettlements.build(track)
	var instances: Dictionary = built.get("instances", {})
	_check(int(built.get("count", 0)) > 0, "%s: the settlements build" % track_id)
	var branches: Array = track.side_roads()
	var terrain := _terrain_of(track)
	var ground_grid: Dictionary = terrain.get("grid", {})
	var ground_faces: PackedVector3Array = terrain.get("faces", PackedVector3Array())
	var by_rule := {}
	var off_road := 0
	var in_feature := 0
	var on_branch := 0
	var steep := 0
	var out_of_band := 0
	var worst_ground := 0.0
	var total := 0
	var gantries: Array = []
	for path in instances.keys():
		for raw in instances[path]:
			var inst: Dictionary = raw
			total += 1
			# A gantry stands **over** the road: it has its own rules, the
			# ground props below do not apply to it.
			if str(inst.get("mount", "ground")) == "gantry":
				gantries.append(inst)
				continue
			var k := int(inst.get("rule", -1))
			if not by_rule.has(k):
				by_rule[k] = []
			(by_rule[k] as Array).append(inst)
			var pos: Vector3 = inst.pos
			var side := str(inst.get("side", "right"))
			var out := float(inst.get("offset", 0.0))
			var s := float(inst.get("s", 0.0))
			var rule: Dictionary = track.settlements[k]
			if out < float(rule.get("offset_min", 0.0)) - 0.01 \
					or out > float(rule.get("offset_max", 0.0)) + 0.01:
				out_of_band += 1
			var pr := track.project(pos)
			if pr.is_empty() or bool(pr.get("on_road", false)):
				off_road += 1
			var ft := track.feature_type_at(s)
			if ft == "bridge" or ft == "tunnel":
				in_feature += 1
			if TrackScatter._on_branch(branches, pos, TrackSettlements.BRANCH_MARGIN):
				on_branch += 1
			var ground := _ground_height(ground_grid, ground_faces, pos.x, pos.z)
			if ground == -INF:
				ground = track.ground_y_at(s, out, side)
			worst_ground = maxf(worst_ground, absf((pos.y + TrackSettlements.SINK) - ground))
			if track.terrain_slope_at(s, out, side) > TrackSettlements.MAX_SLOPE + 1e-6:
				steep += 1
	_log("%s: %d buildings" % [track_id, total])
	_check(off_road == 0, "%s: no building stands on the road (%d do)" % [track_id, off_road])
	_check(in_feature == 0, "%s: no building stands on a bridge or in a tunnel (%d do)" % [
		track_id, in_feature])
	_check(on_branch == 0, "%s: no building stands on a branch road or a highway (%d do)" % [track_id, on_branch])
	_check(steep == 0, "%s: no building stands on a steep slope (%d do)" % [track_id, steep])
	_check(out_of_band == 0, "%s: every building stands in its offset band (%d do not)" % [
		track_id, out_of_band])
	_check(worst_ground < 0.1, "%s: every building stands on the ground (worst %.3f m off)" % [
		track_id, worst_ground])
	var bad_step := 0
	var bad_side := 0
	for k in by_rule.keys():
		var rule2: Dictionary = track.settlements[k]
		var list: Array = by_rule[k]
		var spacing := float(rule2.get("spacing", 24.0))
		var side_rule := str(rule2.get("side", "both"))
		var per_side := {}
		for raw in list:
			var inst2: Dictionary = raw
			var side2 := str(inst2.get("side", "right"))
			if not per_side.has(side2):
				per_side[side2] = []
			(per_side[side2] as Array).append(float(inst2.get("s", 0.0)))
		if side_rule == "both" and per_side.size() < 2:
			bad_side += 1
		for side3 in per_side.keys():
			if side_rule != "both" and side3 != side_rule:
				bad_side += 1
			var ss: Array = per_side[side3]
			ss.sort()
			for i in range(1, ss.size()):
				var delta := float(ss[i]) - float(ss[i - 1])
				if delta < spacing - 1e-3:
					bad_step += 1
					continue
				var n := roundf(delta / spacing)
				if n < 1.0 or absf(delta - n * spacing) > 0.05:
					bad_step += 1
	_check(bad_step == 0, "%s: the buildings come one spacing apart (%d bad steps)" % [
		track_id, bad_step])
	_check(bad_side == 0, "%s: each settlement rule keeps to its sides (%d bad)" % [
		track_id, bad_side])


# --- the parallel highways

## The gate of the parallel highways: every highway builds its road, girder,
## guard walls and piers; its samples sit beside the route on the named side
## (`lateral` off the centerline, `height` above the surface) and never on the
## route itself; the deck lies above the ground; the guard walls rise above the
## deck; the road covers its own centerline; and every pier column reaches the
## ground below.
func _check_highways(track: TrackData, track_id: String) -> void:
	var items: Array = TrackHighways.build(track)
	_check(items.size() == track.highways.size(),
		"%s: %d highway(s) build" % [track_id, items.size()])
	if items.is_empty():
		return
	var routes: Array = track.highway_routes()
	for k in items.size():
		var it: Dictionary = items[k]
		var info: Dictionary = track.highways[k]
		var ht: TrackData = routes[k]
		var hid := str(it.get("id", "?"))
		var hname := "%s: highway %s" % [track_id, hid]
		var rfaces: PackedVector3Array = it.get("road_faces", PackedVector3Array())
		var dfaces: PackedVector3Array = it.get("deck_faces", PackedVector3Array())
		var pfaces: PackedVector3Array = it.get("pier_faces", PackedVector3Array())
		var pier_cols := int(it.get("piers", 0))
		_log("%s: %d road tris, %d deck tris, %d pier columns (%d tris)" % [
			hname, rfaces.size() / 3, dfaces.size() / 3, pier_cols, pfaces.size() / 3])
		_check(rfaces.size() / 3 > 100,
			"%s: the road has a surface (%d triangles)" % [hname, rfaces.size() / 3])
		_check(dfaces.size() / 3 > 100,
			"%s: the deck has a surface (%d triangles)" % [hname, dfaces.size() / 3])
		_check(pier_cols > 0, "%s: %d pier columns stand under the deck" % [hname, pier_cols])

		var side := str(info.get("side", "left"))
		var lateral_rule := float(info.get("lateral", 0.0))
		var height_rule := float(info.get("height", 0.0))
		var from_s := float(info.get("from_s", 0.0))
		var sign := -1.0 if side == "left" else 1.0
		var worst_lat := 0.0
		var worst_h := 0.0
		var wrong_side := 0
		var on_route := 0
		var min_clear := INF
		for i in ht.sample_count():
			var sm := ht.sample(i)
			var pr := track.project(Vector3(sm.x, sm.y, sm.z))
			if pr.is_empty():
				worst_lat = 9999.0
				continue
			var lat := float(pr.lateral)
			worst_lat = maxf(worst_lat, absf(lat - sign * lateral_rule))
			if sign * lat <= 0.0:
				wrong_side += 1
			if bool(pr.get("on_road", false)):
				on_route += 1
			# The height of the highway sample is the route's surface height at
			# that arc length plus the highway's height.
			var main_s := from_s + float(sm.s)
			var br := track.bracket_at(main_s)
			var main_y := 0.0
			if not br.is_empty():
				main_y = lerpf(float(track.sample(int(br.ia)).y), float(track.sample(int(br.ib)).y), float(br.t))
			worst_h = maxf(worst_h, absf(float(sm.y) - (main_y + height_rule)))
			var ext := track.road_extent(int(pr.index))
			var edge := absf(ext.x) if side == "left" else ext.y
			var out := maxf(absf(lat) - edge, 0.0)
			min_clear = minf(min_clear, float(sm.y) - track.ground_y_at(float(pr.s_along), out, side))
		_check(worst_lat < 0.2,
			"%s: the highway runs %0.1f m off the route on its side (worst %.2f m off)" % [
				hname, lateral_rule, worst_lat])
		_check(wrong_side == 0, "%s: the highway stays on its side of the route (%d crossed)" % [
			hname, wrong_side])
		_check(on_route == 0, "%s: the highway never sits on the route (%d samples do)" % [
			hname, on_route])
		_check(worst_h < 0.05,
			"%s: the highway runs %0.1f m above the route (worst %.3f m off)" % [
				hname, height_rule, worst_h])
		_check(min_clear > 0.5, "%s: the deck stays above the ground (min clearance %.2f m)" % [
			hname, min_clear])

		# The road covers its own centerline: no hole under the highway.
		var grid := _triangle_grid(rfaces)
		var holes := 0
		for i in ht.sample_count():
			var sm2 := ht.sample(i)
			if not _covered(grid, rfaces, float(sm2.x), float(sm2.z)):
				holes += 1
		_check(holes == 0, "%s: the road is continuous under its centerline (%d holes)" % [
			hname, holes])

		# Nothing grows on the highway: the scatter keeps the same margin from
		# its edge as from a branch road.
		var scat: Dictionary = TrackScatter.build(track)
		var on_hw := 0
		for key in scat.get("instances", {}).keys():
			for raw in scat.instances[key]:
				var inst2: Dictionary = raw
				var pr2 := ht.project(inst2.pos)
				if pr2.is_empty():
					continue
				var ext2 := ht.road_extent(int(pr2.index))
				var lat2 := float(pr2.lateral)
				if lat2 >= ext2.x - 0.5 and lat2 <= ext2.y + 0.5:
					on_hw += 1
		_check(on_hw == 0, "%s: nothing grows on the highway (%d plants)" % [hname, on_hw])

		# The deck: the guard walls rise above the road surface (at most a
		# wall's height) and there is concrete below the deck (the girder).
		var railings := str(info.get("railings", "both"))
		if railings != "none":
			var wall := 0
			var tallest := 0.0
			for i in range(0, dfaces.size(), 3):
				for corner in [dfaces[i], dfaces[i + 1], dfaces[i + 2]]:
					var p3: Vector3 = corner
					var pr3 := ht.project(p3)
					if pr3.is_empty():
						continue
					var h3 := ht.road_height_at(int(pr3.index), float(pr3.lateral))
					var dh := p3.y - h3
					tallest = maxf(tallest, dh)
					# The shoulder drops 0.15 m at the edge, so the top of the
					# wall (0.95 above the road) reads 1.10 above the edge.
					if dh >= 0.6 and dh <= 1.25:
						wall += 1
			_check(wall > 0, "%s: the guard walls rise above the deck (%d wall samples)" % [
				hname, wall])
			_check(tallest < 1.3, "%s: the guard walls stay under 1.3 m (%.2f m)" % [hname, tallest])

		# Every pier column runs from the girder down to the ground of the
		# route below.  The builder emits the columns in order, a box of 12
		# triangles each, so a column can be read whole: its foot sits
		# PIER_SINK under the ground at the column centre, and its head just
		# under the girder (GIRDER_TOP + GIRDER_DEPTH below the deck surface).
		var cols_built := pfaces.size() / 3 / 12
		_check(cols_built == pier_cols,
			"%s: %d pier columns are whole boxes" % [hname, cols_built])
		var worst_foot := 0.0
		var worst_head := 0.0
		for c in range(mini(cols_built, pier_cols)):
			var base := c * 12 * 3
			var bottom := INF
			var top := -INF
			var cx := 0.0
			var cz := 0.0
			for j in 36:
				var pp: Vector3 = pfaces[base + j]
				bottom = minf(bottom, pp.y)
				top = maxf(top, pp.y)
				cx += pp.x
				cz += pp.z
			cx /= 36.0
			cz /= 36.0
			var pr4 := track.project(Vector3(cx, bottom, cz))
			if pr4.is_empty():
				continue
			var ext4 := track.road_extent(int(pr4.index))
			var edge4 := absf(ext4.x) if side == "left" else ext4.y
			var out4 := maxf(absf(float(pr4.lateral)) - edge4, 0.0)
			var ground4 := track.ground_y_at(float(pr4.s_along), out4, side)
			worst_foot = maxf(worst_foot, absf(bottom - (ground4 - TrackHighways.PIER_SINK)))
			var prh := ht.project(Vector3(cx, top, cz))
			if prh.is_empty():
				continue
			var deck_y := ht.road_height_at(int(prh.index), float(prh.lateral))
			worst_head = maxf(worst_head,
				absf((deck_y - top) - (TrackFeatures.GIRDER_TOP + TrackFeatures.GIRDER_DEPTH)))
		_check(worst_foot < 0.15, "%s: every pier foot stands on the ground below (worst %.3f m off)" % [
			hname, worst_foot])
		_check(worst_head < 0.2, "%s: every pier head meets the girder (worst %.3f m off)" % [
			hname, worst_head])


# --- the branches

## The gate of one branch: it leaves the route at its from_s and comes back at
## its to_s, its centerline is continuous, its road has no hole under it, and
## it lies on the ground under it (the shoulder edge of a flat ground).
func _check_branch(track: TrackData, track_id: String, info: Dictionary,
		built: Dictionary, bt: TrackData) -> void:
	var id := str(info.get("id", "branch"))
	var from_s := float(info.get("from_s", 0.0))
	var to_s := float(info.get("to_s", 0.0))
	var a0 := bt.point_at(0.0)
	var a1 := bt.point_at(bt.length)
	var m0 := _point_at_s(track, from_s)
	var m1 := _point_at_s(track, to_s)
	_check(a0.distance_to(m0) < 0.1,
		"%s: branch %s starts on the route at s=%.0f m (%.2f m off)" % [
			track_id, id, from_s, a0.distance_to(m0)])
	_check(a1.distance_to(m1) < 0.1,
		"%s: branch %s rejoins the route at s=%.0f m (%.2f m off)" % [
			track_id, id, to_s, a1.distance_to(m1)])

	# The centerline is continuous: neighbouring samples are one spacing
	# apart and the direction does not jump.
	var spacing := track.sample_spacing
	var worst_gap := 0.0
	var worst_turn := 0.0
	var prev_dir := Vector3.ZERO
	for i in range(1, bt.sample_count()):
		var a := bt.sample(i - 1)
		var b := bt.sample(i)
		var ds := float(b.s) - float(a.s)
		# Samples sit one spacing apart along the arc (the last one may be
		# shorter), and the 3D step matches the arc step.
		if i < bt.sample_count() - 1:
			worst_gap = maxf(worst_gap, absf(ds - spacing))
		var dist := Vector3(float(b.x) - float(a.x), float(b.y) - float(a.y),
			float(b.z) - float(a.z)).length()
		worst_gap = maxf(worst_gap, absf(dist - ds))
		var seg := Vector3(float(b.x) - float(a.x), 0.0, float(b.z) - float(a.z))
		var gap := seg.length()
		if gap > 1e-6:
			var dir := seg / gap
			if prev_dir != Vector3.ZERO:
				worst_turn = maxf(worst_turn, rad_to_deg(acos(clampf(prev_dir.dot(dir), -1.0, 1.0))))
			prev_dir = dir
	_check(worst_gap < spacing * 0.25, "%s: branch %s is continuous (worst spacing error %.2f m)" % [
		track_id, id, worst_gap])
	_check(worst_turn < 35.0, "%s: branch %s has no kink (worst turn %.1f°)" % [
		track_id, id, worst_turn])

	# It really leaves the route — a branch that stays on the centerline is
	# a duplicate of the road.
	var max_lat := 0.0
	for i in bt.sample_count():
		var sm := bt.sample(i)
		var p := Vector3(float(sm.x), float(sm.y), float(sm.z))
		var pr := track.project(p)
		if pr.is_empty():
			continue
		max_lat = maxf(max_lat, absf(float(pr.lateral)))
	_check(max_lat >= 6.0, "%s: branch %s leaves the route (max %.1f m to the side)" % [
		track_id, id, max_lat])

	# The road surface: a triangle covers every sample of the branch and the
	# surface is on the route's level (the branch is lifted a hair so the
	# overlap at the fork does not z-fight).
	var faces: PackedVector3Array = built.faces
	_check(faces.size() / 3 > 100, "%s: branch %s has a road surface (%d triangles)" % [
		track_id, id, faces.size() / 3])
	var grid := _triangle_grid(faces)
	var missing := 0
	var worst_off := 0.0
	for i in bt.sample_count():
		var sm2 := bt.sample(i)
		var p2 := Vector3(float(sm2.x), float(sm2.y), float(sm2.z))
		if not _covered(grid, faces, p2.x, p2.z):
			missing += 1
			continue
		var d := _height_off(grid, faces, p2)
		if d < INF:
			worst_off = maxf(worst_off, d)
	_check(missing == 0, "%s: branch %s has road under every sample (%d without)" % [
		track_id, id, missing])
	_check(worst_off < 0.15, "%s: branch %s lies on the route level (worst %.3f m off)" % [
		track_id, id, worst_off])

	# The branch lies on the ground under it: away from the fork its outer
	# shoulder edge meets the terrain, the way the route's shoulders do.
	var worst_ground := 0.0
	var checked := 0
	for i in bt.sample_count():
		var sm3 := bt.sample(i)
		var p3 := Vector3(float(sm3.x), float(sm3.y), float(sm3.z))
		var pr3 := track.project(p3)
		if pr3.is_empty():
			continue
		var lat := float(pr3.lateral)
		if absf(lat) < 6.0:
			continue
		var idx := int(pr3.index)
		var ext := track.road_extent(idx)
		var side := "right" if lat > 0.0 else "left"
		var edge := absf(ext.x) if side == "left" else ext.y
		var out := absf(lat) - absf(edge)
		if out < 4.0:
			continue
		var s_main := clampf(float(pr3.s_along), 0.0, track.length)
		var ground := track.ground_y_at(s_main, out, side)
		# the outer shoulder of the cross-section sits 0.15 m below the road
		var gap2 := absf(ground - (float(sm3.y) - 0.15))
		worst_ground = maxf(worst_ground, gap2)
		checked += 1
	_check(checked > 0, "%s: branch %s has samples out in the open" % [track_id, id])
	_check(worst_ground < 0.5, "%s: branch %s lies on the ground (worst %.2f m off)" % [
		track_id, id, worst_ground])

	# Nothing grows on it: a branch is a road like the route.
	if track.has_biomes():
		var scatter := TrackScatter.build(track)
		var inst: Dictionary = scatter.get("instances", {})
		var on_road := 0
		for path in inst.keys():
			for o in inst[path]:
				var p4: Vector3 = o.pos
				var pr4 := bt.project(p4)
				if pr4.is_empty():
					continue
				if pr4.get("on_road", false):
					on_road += 1
		_check(on_road == 0, "%s: nothing grows on branch %s (%d plants)" % [
			track_id, id, on_road])


## The ground of a track: { grid, faces } — the triangles to look a height up
## in.
func _terrain_of(track: TrackData) -> Dictionary:
	var key := track.id
	if _terrain_cache.has(key):
		return _terrain_cache[key]
	var entry := {"grid": {}, "faces": PackedVector3Array()}
	if track.has_terrain():
		var terrain := TrackTerrain.build(track)
		var faces: PackedVector3Array = terrain.get("faces", PackedVector3Array())
		entry["faces"] = faces
		entry["grid"] = _triangle_grid(faces)
	_terrain_cache[key] = entry
	return entry


## The position of the route at an arc length s, interpolated between the two
## samples that bracket it.
##
## `TrackData.point_at` returns the **nearest sample**, not the position at
## that arc length: with a 2 m spacing that is up to a metre off, and a
## branch that leaves the route half a metre past a sample would be measured
## as a whole metre off.
func _point_at_s(track: TrackData, s: float) -> Vector3:
	var br := track.bracket_at(s)
	if br.is_empty():
		return Vector3.ZERO
	var ia := int(br.ia)
	var ib := int(br.ib)
	var t := float(br.t)
	var a := track.sample(ia)
	var b := track.sample(ib)
	return Vector3(lerpf(float(a.x), float(b.x), t), lerpf(float(a.y), float(b.y), t),
		lerpf(float(a.z), float(b.z), t))


## The height of the terrain at the spot (x, z): the highest triangle of the
## ground that covers it, or -INF when nothing does.
func _ground_height(grid: Dictionary, faces: PackedVector3Array, x: float, z: float) -> float:
	if grid.is_empty():
		return -INF
	var gx := int(floor(x / GRID_CELL))
	var gz := int(floor(z / GRID_CELL))
	var best := -INF
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			for t in grid.get((gx + dx) * 100003 + (gz + dz), []):
				var ti := int(t)
				var a := faces[ti * 3]
				var b := faces[ti * 3 + 1]
				var c := faces[ti * 3 + 2]
				var det := (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
				if absf(det) < 1e-12:
					continue
				var l1 := ((b.z - c.z) * (x - c.x) + (c.x - b.x) * (z - c.z)) / det
				var l2 := ((c.z - a.z) * (x - c.x) + (a.x - c.x) * (z - c.z)) / det
				var l3 := 1.0 - l1 - l2
				if l1 >= -1e-3 and l2 >= -1e-3 and l3 >= -1e-3:
					best = maxf(best, l1 * a.y + l2 * b.y + l3 * c.y)
	return best


# --- the rebuilt road, for the continuity check

## The size of the cells the road triangles are bucketed in.
const GRID_CELL := 4.0


## The road triangles, bucketed by a 4 m grid.
##
## The grid holds the *footprint* of every triangle, not its centre: a quad of
## a wide road (the castle courtyard is 60 m across) has its centre 30 m to
## the side, and the route runs along its edge.
func _triangle_grid(faces: PackedVector3Array) -> Dictionary:
	var grid := {}
	for t in range(faces.size() / 3):
		var a := faces[t * 3]
		var b := faces[t * 3 + 1]
		var c := faces[t * 3 + 2]
		var lo_x := minf(a.x, minf(b.x, c.x))
		var hi_x := maxf(a.x, maxf(b.x, c.x))
		var lo_z := minf(a.z, minf(b.z, c.z))
		var hi_z := maxf(a.z, maxf(b.z, c.z))
		var g0x := int(floor(lo_x / GRID_CELL))
		var g1x := int(floor(hi_x / GRID_CELL))
		var g0z := int(floor(lo_z / GRID_CELL))
		var g1z := int(floor(hi_z / GRID_CELL))
		for gz in range(g0z, g1z + 1):
			for gx in range(g0x, g1x + 1):
				var key := gx * 100003 + gz
				if not grid.has(key):
					grid[key] = []
				(grid[key] as Array).append(t)
	return grid


## Whether a road triangle covers the spot (x, z).
func _covered(grid: Dictionary, faces: PackedVector3Array, x: float, z: float) -> bool:
	var gx := int(floor(x / GRID_CELL))
	var gz := int(floor(z / GRID_CELL))
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var list: Array = grid.get((gx + dx) * 100003 + (gz + dz), [])
			for t in list:
				var ti := int(t)
				if _in_triangle(faces[ti * 3], faces[ti * 3 + 1], faces[ti * 3 + 2], x, z):
					return true
	return false


## How far a point is above the road below it: the closest road triangle that
## covers the spot, and the distance from the point to its plane. INF when no
## triangle covers the spot at all.
func _height_off(grid: Dictionary, faces: PackedVector3Array, p: Vector3) -> float:
	var gx := int(floor(p.x / GRID_CELL))
	var gz := int(floor(p.z / GRID_CELL))
	var best := INF
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var list: Array = grid.get((gx + dx) * 100003 + (gz + dz), [])
			for t in list:
				var ti := int(t)
				var a := faces[ti * 3]
				var b := faces[ti * 3 + 1]
				var c := faces[ti * 3 + 2]
				if not _in_triangle(a, b, c, p.x, p.z):
					continue
				var n := (b - a).cross(c - a)
				var l := n.length()
				if l < 1e-9:
					continue
				var d := absf((p - a).dot(n / l))
				if d < best:
					best = d
	return best


## Whether the spot (x, z) is inside the triangle, in the XZ plane.
##
## The barycentric weights are compared with a tolerance: the route runs
## along the vertices of the rebuilt road, so half of the spots sit exactly
## on an edge of a triangle and would count as outside without it.
func _in_triangle(a: Vector3, b: Vector3, c: Vector3, x: float, z: float) -> bool:
	var det := (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
	if absf(det) < 1e-12:
		return false
	var l1 := ((b.z - c.z) * (x - c.x) + (c.x - b.x) * (z - c.z)) / det
	var l2 := ((c.z - a.z) * (x - c.x) + (a.x - c.x) * (z - c.z)) / det
	var l3 := 1.0 - l1 - l2
	# The coordinates are single precision: a few hundred metres from the
	# origin a weight is only good to a millimetre, so the tolerance has to
	# leave room for that. A real hole is metres wide, not millimetres.
	var eps := -1e-3
	return l1 >= eps and l2 >= eps and l3 >= eps


# --- the imported model's road surface, for comparing against the rebuild

const SURF_CELL := 4.0

## The road triangles of the imported model, bucketed by a 4 m grid.
## Only the nearly horizontal `rd*` surfaces count — the same set the track
## extractor scans, so the comparison is apples to apples.
func _road_surface_buckets(built: Dictionary) -> Dictionary:
	var buckets: Dictionary = {}
	for mesh in built.meshes:
		var mi := mesh as ArrayMesh
		if mi == null:
			continue
		for s in mi.get_surface_count():
			var mat := mi.surface_get_material(s) as Material
			var name := mat.resource_name if mat != null else ""
			if not name.begins_with("rd"):
				continue
			var arrays := mi.surface_get_arrays(s)
			var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			for t in range(0, idx.size(), 3):
				var a := pos[idx[t]]
				var b := pos[idx[t + 1]]
				var c := pos[idx[t + 2]]
				var n := (b - a).cross(c - a)
				var l := n.length()
				if l < 0.000001 or absf(n.y / l) < 0.85:
					continue
				# A road sheet is a long quad: its centre is metres away from
				# its ends, so it goes into every cell it covers — not just the
				# one its centre falls into.
				var lo_x := minf(a.x, minf(b.x, c.x))
				var hi_x := maxf(a.x, maxf(b.x, c.x))
				var lo_z := minf(a.z, minf(b.z, c.z))
				var hi_z := maxf(a.z, maxf(b.z, c.z))
				var g0x := int(floor(lo_x / SURF_CELL))
				var g1x := int(floor(hi_x / SURF_CELL))
				var g0z := int(floor(lo_z / SURF_CELL))
				var g1z := int(floor(hi_z / SURF_CELL))
				for gz in range(g0z, g1z + 1):
					for gx in range(g0x, g1x + 1):
						var key := gx * 100003 + gz
						if not buckets.has(key):
							buckets[key] = []
						buckets[key].append([a, b, c])
	return buckets


## The imported road triangles around (x, z).
func _surface_triangles(buckets: Dictionary, x: float, z: float, radius: float) -> Array:
	var out: Array = []
	var cx := int(floor(x / SURF_CELL))
	var cz := int(floor(z / SURF_CELL))
	var span := int(ceil(radius / SURF_CELL))
	for dz in range(-span, span + 1):
		for dx in range(-span, span + 1):
			for t in buckets.get((cx + dx) * 100003 + (cz + dz), []):
				var centroid: Vector3 = ((t[0] as Vector3) + (t[1] as Vector3) + (t[2] as Vector3)) / 3.0
				if Vector2(centroid.x - x, centroid.z - z).length() <= radius:
					out.append(t)
	return out


## The heights of the imported road surfaces around (x, z). A spot can have
## several of them (a road under an overpass); NAN-free, empty when nothing
## covers that spot.
func _surface_heights(buckets: Dictionary, x: float, z: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var cx := int(floor(x / SURF_CELL))
	var cz := int(floor(z / SURF_CELL))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var list: Array = buckets.get((cx + dx) * 100003 + (cz + dz), [])
			for t in list:
				var a: Vector3 = t[0]
				var b: Vector3 = t[1]
				var c: Vector3 = t[2]
				# The point has to be over the quad's footprint (the road sheets
				# are separate quads; outside one of them the height is fiction).
				if x < minf(a.x, minf(b.x, c.x)) - 0.5 or x > maxf(a.x, maxf(b.x, c.x)) + 0.5:
					continue
				if z < minf(a.z, minf(b.z, c.z)) - 0.5 or z > maxf(a.z, maxf(b.z, c.z)) + 0.5:
					continue
				var det := (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
				if absf(det) < 0.000001:
					continue
				var l1 := ((b.z - c.z) * (x - c.x) + (c.x - b.x) * (z - c.z)) / det
				var l2 := ((c.z - a.z) * (x - c.x) + (a.x - c.x) * (z - c.z)) / det
				out.append(l1 * a.y + l2 * b.y + (1.0 - l1 - l2) * c.y)
	return out
