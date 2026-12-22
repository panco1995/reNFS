class_name TrackBranches
extends RefCounted
## Builds the road of the branches: the stretches that leave the route and
## come back (a shortcut, the other side of a fork).
##
## The compiler baked every branch as a small route of its own — its own
## centerline samples and cross-section — so the branch is tiled with the
## same road builder the main route uses.  The two roads overlap where the
## branch leaves and rejoins the route; the branch sits BRANCH_LIFT above the
## route so the shared stretch does not z-fight.

## How far the branch road sits above the route where they overlap.
const BRANCH_LIFT := 0.02


## Builds the road of every branch of a track.
## Returns one entry per branch:
##   { id, from_s, to_s, meshes: Array[ArrayMesh], faces: PackedVector3Array,
##     length: float, samples: int }
## The faces are already lifted by BRANCH_LIFT; the meshes are not — lift the
## MeshInstance3D that shows them by the same amount.
static func build(track: TrackData) -> Array:
	var out: Array = []
	if track == null or not track.has_branches():
		return out
	var routes := track.branch_routes()
	for k in routes.size():
		var bt: TrackData = routes[k]
		if bt == null or bt.sample_count() < 2:
			continue
		var road := TrackBuilder.build_road(bt)
		if road.is_empty():
			continue
		var faces := PackedVector3Array()
		for f in road.faces:
			faces.append(f + Vector3(0.0, BRANCH_LIFT, 0.0))
		var info: Dictionary = track.branches[k]
		out.append({
			"id": str(info.get("id", "branch")),
			"from_s": float(info.get("from_s", 0.0)),
			"to_s": float(info.get("to_s", 0.0)),
			"meshes": road.meshes,
			"faces": faces,
			"length": float(bt.length),
			"samples": bt.sample_count(),
		})
	return out
