class_name TrackSettlements
extends RefCounted
## Places the settlements: the buildings standing along the road — houses, a
## strip of shops, a factory.  The rules come from the `settlements` section
## of the description: a pool of models, the stretch of the route, the
## spacing, and the band beyond the road's edge the walls stand in.
##
## The placing is deterministic: the model and the exact offset of a slot are
## drawn from the track id and the slot itself, so the same track always has
## the same village, and adding a slot at one end does not reshuffle the rest.
##
## A building is skipped where it can not stand: on a bridge, in a tunnel, on
## a branch road, or on ground too steep for its walls (MAX_SLOPE).  Those
## spots are skipped, not an error.

## How steep the ground under a building may be (rise over run).  A house on
## a slope needs a foundation; past this it floats on one corner.
const MAX_SLOPE := 0.3
## How deep a building is pushed into the ground, so it does not float.
const SINK := 0.15
## The margin kept from a branch road (m): a building is bigger than a lamp,
## and its walls keep clear of the arm of the fork.
const BRANCH_MARGIN := 10.0
## How far out from the centre a building is checked: the ground under its
## walls has to be gentle, not only the single point it stands on.
const SLOPE_REACH := 5.0


## Builds the buildings of a track.
## Returns { instances: { model_path: Array }, count: int } — each instance is
## { pos, yaw, scale, model, rule, side, s, offset }.
static func build(track: TrackData) -> Dictionary:
	var instances: Dictionary = {}
	var count := 0
	if track == null or not track.has_settlements() or not track.has_terrain():
		return {"instances": instances, "count": 0}
	# The branches and the parallel highways: no building stands on either road.
	var branches: Array = track.side_roads()
	for k in track.settlements.size():
		var rule: Dictionary = track.settlements[k]
		var models: Array = rule.get("models", [])
		if models.is_empty():
			continue
		var from_s := float(rule.get("from_s", 0.0))
		var to_s := float(rule.get("to_s", track.length))
		var spacing := maxf(float(rule.get("spacing", 24.0)), 1.0)
		var o_min := float(rule.get("offset_min", 20.0))
		var o_max := maxf(float(rule.get("offset_max", o_min)), o_min)
		var side_rule := str(rule.get("side", "both"))
		var sides: Array = ["left", "right"] if side_rule == "both" else [side_rule]
		var facing := str(rule.get("facing", "road"))
		var extra_yaw := deg_to_rad(float(rule.get("yaw", 0.0)))
		var s := from_s
		while s <= to_s + 1e-6:
			for side_v in sides:
				var side := str(side_v)
				var inst := _place(track, branches, k, models, s, side, o_min, o_max,
					facing, extra_yaw)
				if inst.is_empty():
					continue
				var path := str(inst.get("path", ""))
				if path == "":
					continue
				if not instances.has(path):
					instances[path] = []
				(instances[path] as Array).append(inst)
				count += 1
			s += spacing
	return {"instances": instances, "count": count}


## One building, or {} when it does not stand here: the spot is on a bridge or
## in a tunnel, on a branch road, or on ground too steep.
static func _place(track: TrackData, branches: Array, k: int, models: Array,
		s: float, side: String, o_min: float, o_max: float, facing: String,
		extra_yaw: float) -> Dictionary:
	var ft := track.feature_type_at(s)
	if ft == "bridge" or ft == "tunnel":
		return {}
	# The slot's own draw: the model and the offset come from the track id and
	# the slot, so the village is the same every time the track loads.
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s|%d|%s|%.2f" % [track.id, k, side, s])
	var pick: Dictionary = models[rng.randi() % models.size()]
	var out := rng.randf_range(o_min, o_max)
	if not _ground_ok(track, s, out, side):
		return {}
	var br := track.bracket_at(s)
	if br.is_empty():
		return {}
	var ia := int(br.ia)
	var ib := int(br.ib)
	var t := float(br.t)
	var sa := track.sample(ia)
	var sb := track.sample(ib)
	var cx := lerpf(float(sa.x), float(sb.x), t)
	var cz := lerpf(float(sa.z), float(sb.z), t)
	var tx := lerpf(float(sa.tx), float(sb.tx), t)
	var tz := lerpf(float(sa.tz), float(sb.tz), t)
	var tl := sqrt(tx * tx + tz * tz)
	if tl < 1e-6:
		return {}
	tx /= tl
	tz /= tl
	var ea := track.road_extent(ia)
	var eb := track.road_extent(ib)
	var ex := lerpf(ea.x, eb.x, t)
	var ey := lerpf(ea.y, eb.y, t)
	var lateral := (ex - out) if side == "left" else (ey + out)
	var px := cx + (-tz) * lateral
	var pz := cz + tx * lateral
	var pos := Vector3(px, track.ground_y_at(s, out, side) - SINK, pz)
	if TrackScatter._on_branch(branches, pos, BRANCH_MARGIN):
		return {}
	return {
		"pos": pos,
		"yaw": TrackProps._yaw(tx, tz, side, facing) + extra_yaw,
		"scale": float(pick.get("scale", 1.0)),
		"model": str(pick.get("model", "")),
		"path": str(pick.get("path", "")),
		"rule": k,
		"side": side,
		"s": s,
		"offset": out,
	}


## Whether the ground under the whole building is gentle enough: the slope at
## the spot itself, a few metres to either side, and a few metres along the
## route (in so far as the route goes there).
static func _ground_ok(track: TrackData, s: float, out: float, side: String) -> bool:
	if track.terrain_slope_at(s, out, side) > MAX_SLOPE:
		return false
	if out - SLOPE_REACH >= 0.0 and track.terrain_slope_at(
			s, maxf(0.0, out - SLOPE_REACH), side) > MAX_SLOPE:
		return false
	if track.terrain_slope_at(s, out + SLOPE_REACH, side) > MAX_SLOPE:
		return false
	for ds in [-SLOPE_REACH, SLOPE_REACH]:
		var s2: float = s + float(ds)
		if s2 >= 0.0 and s2 <= track.length \
				and track.terrain_slope_at(s2, out, side) > MAX_SLOPE:
			return false
	return true
