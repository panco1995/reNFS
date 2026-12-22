class_name TrackProps
extends RefCounted
## Places the props standing along the road: lamps, signs, barriers, cones,
## fences — the small things whose rules come from the `props` section of the
## description.
##
## A rule says which model, along which stretch of the route, how far apart,
## how far out from the road's edge and which way it faces.  The placing is
## deterministic — the same track always gets the same row of lamps.
##
## A prop does not stand where there is nothing to stand on: not on a bridge
## (there is no ground beside the deck), not inside a tunnel (the shell covers
## the road), not on a branch road, and not on ground steeper than MAX_SLOPE.
## Those spots are skipped, not an error.

## How steep the ground under a prop may be (rise over run).
const MAX_SLOPE := 0.8
## How deep a prop is pushed into the ground, so it does not float.
const SINK := 0.02
## The margin kept from a branch road (m): a prop does not stand on an arm of
## the fork.
const BRANCH_MARGIN := 0.6


## Builds the props of a track.
## Returns { instances: { model_path: Array }, count: int } — each instance is
## { pos, yaw, scale, model, rule, side, s, offset }.
static func build(track: TrackData) -> Dictionary:
	var instances: Dictionary = {}
	var count := 0
	if track == null or not track.has_props() or not track.has_terrain():
		return {"instances": instances, "count": 0}
	var branches: Array = track.branch_routes() if track.has_branches() else []
	for k in track.props.size():
		var rule: Dictionary = track.props[k]
		var path := str(rule.get("path", ""))
		if path == "":
			continue
		var from_s := float(rule.get("from_s", 0.0))
		var to_s := float(rule.get("to_s", track.length))
		var spacing := maxf(float(rule.get("spacing", 30.0)), 0.5)
		var offset := maxf(float(rule.get("offset", 1.0)), 0.0)
		var side_rule := str(rule.get("side", "right"))
		var sides: Array = ["left", "right"] if side_rule == "both" else [side_rule]
		var facing := str(rule.get("facing", "road"))
		var extra_yaw := deg_to_rad(float(rule.get("yaw", 0.0)))
		var scale_v := float(rule.get("scale", 1.0))
		var s := from_s
		while s <= to_s + 1e-6:
			for side_v in sides:
				var side := str(side_v)
				var inst := _place(track, branches, k, path, s, side, offset, facing,
					extra_yaw, scale_v)
				if inst.is_empty():
					continue
				if not instances.has(path):
					instances[path] = []
				(instances[path] as Array).append(inst)
				count += 1
			s += spacing
	return {"instances": instances, "count": count}


## One prop, or {} when it does not stand here: the spot is on a bridge or in
## a tunnel, on a branch road, or on ground too steep.
static func _place(track: TrackData, branches: Array, k: int, path: String,
		s: float, side: String, offset: float, facing: String, extra_yaw: float,
		scale_v: float) -> Dictionary:
	var ft := track.feature_type_at(s)
	if ft == "bridge" or ft == "tunnel":
		return {}
	if track.terrain_slope_at(s, offset, side) > MAX_SLOPE:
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
	var lateral := (ex - offset) if side == "left" else (ey + offset)
	var px := cx + (-tz) * lateral
	var pz := cz + tx * lateral
	var pos := Vector3(px, track.ground_y_at(s, offset, side) - SINK, pz)
	if TrackScatter._on_branch(branches, pos, BRANCH_MARGIN):
		return {}
	var yaw := _yaw(tx, tz, side, facing) + extra_yaw
	return {
		"pos": pos,
		"yaw": yaw,
		"scale": scale_v,
		"model": path.get_file().get_basename(),
		"rule": k,
		"side": side,
		"s": s,
		"offset": offset,
	}


## The yaw that makes the model's local +Z point where `facing` asks for:
## along the driving direction, against it, towards the road's centerline or
## away from it.
static func _yaw(tx: float, tz: float, side: String, facing: String) -> float:
	if facing == "along":
		return atan2(tx, tz)
	if facing == "against":
		return atan2(tx, tz) + PI
	# The direction towards the road: on the right side that is the opposite
	# of the right vector (-tz, tx), on the left side the right vector itself.
	var to_road_x := tz if side == "right" else -tz
	var to_road_z := -tx if side == "right" else tx
	if facing == "road":
		return atan2(to_road_x, to_road_z)
	return atan2(-to_road_x, -to_road_z)
