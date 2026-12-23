class_name TrackScatter
extends RefCounted
## Scatters the vegetation on the ground around the road.
##
## The rules come from two places.  The **biome** says how much grows in it
## (per hectare), and the **ground itself** has a say: a cliff does not carry
## trees, and nothing grows on the road.
##
## The placement is **deterministic** — the same track always grows the same
## forest.  The seed comes from the track id, so a change in the description
## shows up as a change in the scenery and not as a reshuffle of it.
##
## The result is one list of instances per model; the runtime turns each list
## into a MultiMesh.

## How each kind of vegetation behaves.
##   margin     how far from the edge of the road it starts to grow (m)
##   max_slope  the steepest ground it can stand on (rise over run)
##   solid      whether the car crashes into it
##   radius     how wide it is, for the collision (m, at the model's own size)
##   height     how tall it is, for the collision (m)
const KINDS := {
	"trees": {"margin": 3.0, "max_slope": 0.7, "solid": true, "radius": 1.4, "height": 9.0},
	"bushes": {"margin": 2.0, "max_slope": 1.2, "solid": false, "radius": 0.9, "height": 1.2},
	"rocks": {"margin": 1.5, "max_slope": 1.6, "solid": true, "radius": 1.2, "height": 1.5},
	"grass": {"margin": 0.6, "max_slope": 2.5, "solid": false, "radius": 0.0, "height": 0.6},
}

## How much the size of a plant varies.
const SIZE_VARIATION := Vector2(0.85, 1.15)

## A hectare — the unit the densities are in.
const PER_HECTARE := 10000.0

## How deep a plant is pushed into the ground, so it does not float.
const SINK := 0.08

## How many samples of the route one chunk of vegetation covers.  The chunk
## is the unit the runtime drops: a chunk far away is not drawn, has no
## collision and casts no shadow — the frame cost then follows what the
## player can see, not how long the track is.
const CHUNK_SAMPLES := 25


## Scatters the vegetation of a track.
## Returns { instances: { model_id: Array }, count: int }
static func build(track: TrackData) -> Dictionary:
	if track == null or not track.has_biomes() or not track.has_terrain():
		return {}
	var models := track.biome_models()
	var scales: Dictionary = track.biomes.get("scales", {})
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed(track.id)

	# Roads beside the route — the branches and the parallel highways: nothing
	# grows on them (or right next to them).
	var branches: Array = track.side_roads()
	var instances: Dictionary = {}
	var count := 0
	for side in ["left", "right"]:
		for i in range(track.sample_count() - 1):
			var a := track.sample(i)
			var b := track.sample(i + 1)
			# Nothing grows in the stretch the road runs through a tunnel: the
			# shell of the tunnel is not ground, and a tree through its wall
			# would be a tree growing out of a mountain that is not there.
			if track.feature_type_at(float(a.s)) == "tunnel" \
					or track.feature_type_at(float(b.s)) == "tunnel":
				continue
			var pa := track.terrain_at(float(a.s))
			var pb := track.terrain_at(float(b.s))
			var ba: Array = pa.get(side, [])
			var bb: Array = pb.get(side, [])
			if ba.size() < 2 or bb.size() < 2:
				continue
			var step := float(b.s) - float(a.s)
			if step <= 0.0:
				continue
			var biome := track.biome_at(float(a.s))
			for k in range(ba.size() - 1):
				for what in KINDS.keys():
					_scatter_band(track, branches, instances, rng, scales, models, biome,
						what, side, i, i + 1, a, b, ba, bb, k, step)
	# The count is the sum of the lists.
	for key in instances.keys():
		count += (instances[key] as Array).size()
	return {"instances": instances, "count": count}


## Scatters one kind of vegetation over one band of the ground.
static func _scatter_band(track: TrackData, branches: Array, instances: Dictionary,
		rng: RandomNumberGenerator, scales: Dictionary, models: Dictionary, biome: Dictionary,
		what: String, side: String,
		ia: int, ib: int, a: Dictionary, b: Dictionary, ba: Array, bb: Array, k: int,
		step: float) -> void:
	var density := float(biome.get(what, 0.0))
	if density <= 0.0:
		return
	var rule: Dictionary = KINDS[what]

	# The band, at both ends of the step.
	var o0a := float(ba[k].out)
	var o1a := float(ba[k + 1].out)
	var o0b := float(bb[k].out)
	var o1b := float(bb[k + 1].out)
	var dza := float(ba[k].dz)
	var dza1 := float(ba[k + 1].dz)
	var dzb := float(bb[k].dz)
	var dzb1 := float(bb[k + 1].dz)

	# Nothing grows right next to the road.
	var lo := maxf(maxf(o0a, o0b), float(rule.margin))
	var hi := minf(o1a, o1b)
	if hi <= lo:
		return

	# How many plants the density asks for on this patch of ground.
	var area := (hi - lo) * step
	var expected := density / PER_HECTARE * area
	var n := int(expected)
	if rng.randf() < expected - float(n):
		n += 1
	if n <= 0:
		return

	var pool: Array = models.get(what, [])
	if pool.is_empty():
		return

	for _i in range(n):
		var model_id := str(pool[rng.randi() % pool.size()])
		var t := rng.randf()
		var out := rng.randf_range(lo, hi)
		# The ground the plant would stand on: it may not be steeper than
		# the plant can hold on to.
		var s_point := lerpf(float(a.s), float(b.s), t)
		if track.terrain_slope_at(s_point, out, side) > float(rule.max_slope):
			continue
		var pos := _point(track, ia, ib, a, b, side, out, t)
		# Nothing grows on a branch road either: a branch is a road like the
		# route, and the plants keep the same margin from its edge.
		if _on_branch(branches, pos, float(rule.margin)):
			continue
		var size := float(scales.get(model_id, 1.0))
		if size <= 0.0:
			size = 1.0
		var variation := rng.randf_range(SIZE_VARIATION.x, SIZE_VARIATION.y)
		var instance := {
			"pos": pos,
			"rot": rng.randf() * TAU,
			"scale": size * variation,
			"kind": what,
			"radius": float(rule.radius),
			"height": float(rule.height),
			"solid": bool(rule.solid),
			# Which chunk of the route this plant belongs to: the runtime
			# drops whole chunks that are far away.
			"chunk": int(ia / CHUNK_SAMPLES),
		}
		if not instances.has(model_id):
			instances[model_id] = []
		(instances[model_id] as Array).append(instance)


## Whether a point lies on (or within `margin` of) a branch road.
static func _on_branch(branches: Array, pos: Vector3, margin: float) -> bool:
	for b in branches:
		var bt: TrackData = b
		var pr := bt.project(pos)
		if pr.is_empty():
			continue
		if pr.get("on_road", false):
			return true
		var ext := bt.road_extent(int(pr.index))
		var lat := float(pr.lateral)
		if lat >= ext.x - margin and lat <= ext.y + margin:
			return true
	return false


## The point of the ground: `out` metres from the edge of the road, at the
## fraction `t` of the step between the two samples.
##
## The height is the height of the **mesh**: the ground between two samples is
## the surface stitched from the breaks of the two, so it is asked of the
## track rather than computed here.
static func _point(track: TrackData, ia: int, ib: int, a: Dictionary, b: Dictionary,
		side: String, out: float, t: float) -> Vector3:
	var s := lerpf(float(a.s), float(b.s), t)
	# The road, at that fraction of the step.
	var px := lerpf(float(a.x), float(b.x), t)
	var pz := lerpf(float(a.z), float(b.z), t)
	var tx := lerpf(float(a.tx), float(b.tx), t)
	var tz := lerpf(float(a.tz), float(b.tz), t)
	var len := sqrt(tx * tx + tz * tz)
	if len < 0.0001:
		len = 1.0
	tx /= len
	tz /= len

	# The lateral axis points to the right of the driving direction.
	var nx := -tz
	var nz := tx
	var ext_a := track.road_extent(ia)
	var ext_b := track.road_extent(ib)
	var edge_a := absf(ext_a.x) if side == "left" else ext_a.y
	var edge_b := absf(ext_b.x) if side == "left" else ext_b.y
	var half := lerpf(edge_a, edge_b, t)
	var lateral := (half + out) * (-1.0 if side == "left" else 1.0)
	var y := track.ground_y_at(s, out, side) - SINK
	return Vector3(px + nx * lateral, y, pz + nz * lateral)


## The seed of a track: the same track always grows the same forest.
static func _seed(id: String) -> int:
	var h := hash(id)
	return absi(h) % 2147483647
