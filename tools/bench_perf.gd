extends SceneTree
## Powertrain benchmark: every car on an infinite flat tarmac, full throttle from
## a standstill, measuring 0-100 / 0-200 / 0-300 km/h times and top speed.
##
## Why a synthetic flat plane instead of a real track: a track has hills and
## corners, so the numbers depend on where on the map the car happens to be.
## This isolates the powertrain (torque curve, gearing, drag) so the tuning
## knobs in scripts/game/car_specs.gd can be compared apples to apples.
##
## Usage:
##   godot --headless --fixed-fps 60 --path . -s res://tools/bench_perf.gd
##   RENFS_PERF_OVERRIDE='{"gt1":{"max_torque":700.0}}' godot ...   # tune sweep

const PHYSICS_HZ := 120.0
const RUN_SECONDS := 90.0
const SETTLE_FRAMES := 90

var rows: Array = []

func _initialize() -> void:
	_run()

## Seconds to run the benchmark. Short runs are fine for cars whose top speed
## is reached well before the limit; long runs are needed for the slow ones.
func _run_seconds() -> float:
	var raw := OS.get_environment("RENFS_PERF_SECONDS")
	if raw == "":
		return RUN_SECONDS
	return maxf(5.0, float(raw))

## Comma separated list of car ids. Empty = every car.
func _car_list() -> Array:
	var raw := OS.get_environment("RENFS_PERF_CARS")
	if raw == "":
		return CarSpecs.CAR_ORDER.duplicate()
	var out: Array = []
	for id in raw.split(",", false):
		var cid := str(id).strip_edges()
		if CarSpecs.CARS.has(cid):
			out.append(cid)
		else:
			push_warning("unknown car id '%s'" % cid)
	return out

func _build_ground(parent: Node3D) -> StaticBody3D:
	## Flat tarmac in the "Road" group so the tyre model picks up the Road
	## surface parameters (grip, rolling resistance, ...).
	var body := StaticBody3D.new()
	body.name = "BenchGround"
	body.collision_layer = 1
	body.collision_mask = 0
	body.add_to_group("Road")
	var shape := BoxShape3D.new()
	shape.size = Vector3(20000.0, 4.0, 20000.0)
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	body.position = Vector3(0.0, -2.0, 0.0)
	parent.add_child(body)
	return body

func _load_overrides() -> Dictionary:
	var raw := OS.get_environment("RENFS_PERF_OVERRIDE")
	if raw == "":
		return {}
	var parsed = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("RENFS_PERF_OVERRIDE is not a JSON object, ignoring")
		return {}
	return parsed

func _run() -> void:
	var world := Node3D.new()
	world.name = "BenchWorld"
	get_root().add_child(world)
	_build_ground(world)
	await physics_frame

	var overrides := _load_overrides()
	for cid in _car_list():
		var row: Dictionary = await _bench_car(world, cid, overrides)
		rows.append(row)
		world.remove_child(row.get("node", null))
		var n = row.get("node", null)
		if n != null:
			n.queue_free()
		await physics_frame

	_print_table()
	quit(0)

func _bench_car(world: Node3D, cid: String, overrides: Dictionary) -> Dictionary:
	var session := RaceSession.new()
	session.name = "Bench_" + cid
	world.add_child(session)

	# Same tuning path the player gets: spec -> _build_vehicle().
	var spec: Dictionary = (CarSpecs.CARS[cid] as Dictionary).duplicate(true)
	if overrides.has(cid):
		for key in overrides[cid]:
			spec[key] = overrides[cid][key]
	session.spec = spec
	session.track = {}
	session.spawn_point = Vector3.ZERO
	session.spawn_yaw = 0.0
	session.spawn_transform = Transform3D.IDENTITY

	if not session._build_vehicle():
		print("[BENCH] %s: vehicle build FAILED" % cid)
		return {"id": cid, "error": "build failed", "node": null}

	var v: Vehicle = session.vehicle
	for i in SETTLE_FRAMES:
		await physics_frame

	var contacts: int = v.get_wheel_contact_count()
	if contacts < 3:
		print("[BENCH] %s: only %d wheels on the ground, bench aborted" % [cid, contacts])
		return {"id": cid, "error": "no ground contact", "node": session}

	v.throttle_input = 1.0

	var frames := 0
	var max_frames := int(_run_seconds() * PHYSICS_HZ)
	var t100 := -1.0
	var t200 := -1.0
	var t300 := -1.0
	var vmax := 0.0
	var vmax_time := 0.0
	var trace: Array = []
	var next_trace := 2.0
	var last_gear := v.current_gear

	while frames < max_frames:
		await physics_frame
		frames += 1
		var t := frames / PHYSICS_HZ
		var kmh := v.speed * 3.6
		if t100 < 0.0 and kmh >= 100.0:
			t100 = t
		if t200 < 0.0 and kmh >= 200.0:
			t200 = t
		if t300 < 0.0 and kmh >= 300.0:
			t300 = t
		if kmh > vmax:
			vmax = kmh
			vmax_time = t
		if v.current_gear != last_gear:
			last_gear = v.current_gear
		if t >= next_trace:
			next_trace += 4.0
			trace.append("%ds %.0fkm/h g%d %.0frpm" % [int(t), kmh, v.current_gear, v.motor_rpm])

	var row := {
		"id": cid,
		"name": str(spec.display),
		"mass": float(spec.mass),
		"t100": t100,
		"t200": t200,
		"t300": t300,
		"vmax": vmax,
		"vmax_time": vmax_time,
		"gear": v.current_gear,
		"rpm": v.motor_rpm,
		"contacts": contacts,
		"radius": v.rear_tire_radius,
		"top_ratio": float(spec.gears[spec.gears.size() - 1]) * float(spec.final_drive),
		"node": session,
	}
	print("[BENCH] %s" % cid)
	for line in trace:
		print("        ", line)
	return row

func _fmt(t: float) -> String:
	if t < 0.0:
		return "  --  "
	return "%6.2f " % t

func _print_table() -> void:
	print("")
	print("=== 动力基准（全油门 · 平直路面） ===")
	print("%-8s %-16s %8s %8s %8s %10s %6s %8s %8s" % ["car", "name", "0-100", "0-200", "0-300", "vmax", "gear", "R轮胎", "末挡比"])
	for r in rows:
		if r.has("error"):
			print("%-8s ERROR: %s" % [r.id, r.error])
			continue
		print("%-8s %-16s %8s %8s %8s %7.1f km/h %6d %8.4f %8.3f" % [
			r.id, r.name, _fmt(r.t100), _fmt(r.t200), _fmt(r.t300), r.vmax, r.gear, r.radius, r.top_ratio])
