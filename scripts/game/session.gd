class_name RaceSession
extends Node3D
## One playable driving session: environment, map collision, GEVP vehicle,
## chase camera, input handling and reset logic.

signal toast(text: String)
## 进出拍照模式（相机脱离车自由飞行）。外部据此收起 HUD、换上操作提示。
signal photo_mode_changed(on: bool)
## 整个 HUD 藏起来 / 放出来（拍照模式里要一张干净画面时用）。
signal hud_visibility_changed(hidden: bool)

const ROAD_GROUP := "Road"
## The scenery (everything that is not the road of the race route) gets its
## own group, so the tyres know they left the road: GEVP reads the surface
## parameters from the first group of the body they touch.
const SCENERY_GROUP := "Grass"
const GROUND_RAY_UP := 60.0
const GROUND_RAY_DOWN := 180.0
## Measured wheel-arch clearances (see tools/measure_arch_gaps.mjs). Each entry
## is { front: <m>, rear: <m> }: how far the tyre top may rise inside the arch
## before it would poke through the fender.
const ARCH_GAPS_FILE := "res://generated/arch_gaps.json"

var map_id := ""
var car_id := ""
var track: Dictionary = {}
var spec: Dictionary = {}
## The track model of the level (route, road width, checkpoints). Null when
## the level still runs on the imported model only.
var track_data: TrackData = null

var vehicle: Vehicle
var camera: CameraRig
## 车灯系统：按 GLB 零件树里的灯组节点做发光材质 + 前照灯 SpotLight（见 car_lights.gd）。
var lights: CarLights
## 车内动态件（方向盘转动 / 仪表指针 / 驾驶位眼点），见 car_interior.gd。
var interior: CarInterior
var map_body: StaticBody3D
var spawn_point := Vector3.ZERO
var spawn_normal := Vector3.UP
var spawn_yaw := 0.0
var spawn_transform := Transform3D.IDENTITY
var is_active := false
## 拍照模式：相机脱离车自由飞行（见 CameraRig 的拍照模式说明）。
var photo_mode := false
## 整个 HUD 藏起来了（拍照模式里要一张干净画面）。
var hud_hidden := false

var max_steer_rad := 0.6

## 车掉出世界（低于出生点 45 m）时置位：只用来避免每帧重复弹提示。
## 不再触发任何自动复位 —— 复位一律由玩家按 R 或暂停菜单触发。
var _out_of_world := false

# camera state
var body_mi: Node3D
var wheel_meshes: Array[Node3D] = []
var _shake_cd := 0.0

# --- vehicle audio state
## 引擎 / 轮胎打滑的循环播放器。挂在 session 下面（PROCESS_MODE_PAUSABLE）：
## 暂停时跟着一起停，session 释放时跟着一起没。
var _engine_player: AudioStreamPlayer
var _skid_player: AudioStreamPlayer
## 上一帧的挡位：变了就播一声换挡
var _last_gear := 0
## 引擎声开关（AudioSettings.engine_enabled() 的缓存，不在每帧读盘）
var _engine_on := true
## 轮胎 / 碰撞等车辆音效开关（AudioSettings.vehicle_enabled() 的缓存）
var _vehicle_on := true
var _engine_vol := 0.0
## The background traffic on the highways: one entry per highway with cars.
## Each entry holds the highway's route and, per body colour, the MultiMesh
## and the cars drawn with it.
var _traffic: Array = []
## The vegetation chunks: one entry per (model, chunk) of plants, with the
## chunk's centre, its MultiMesh and its collision body.  Chunks far from the
## player are dropped: not drawn, no collision, no shadow.
var _vegetation_chunks: Array = []
## How far away a chunk of plants is still drawn (m).
const VEGETATION_CULL := 600.0
## How far away a chunk of ground is still drawn (m).  The ground reaches
## 220 m to the side of the road, so it can be cut off further away than the
## plants.
const TERRAIN_CULL := 900.0
## How far away a chunk of road is still drawn (m).  The road vanishes with
## the ground it lies on, so the two have to go at the same distance — a road
## that ends in mid-air looks like a bug.
const ROAD_CULL := 900.0
## How far away a chunk of guardrail is still drawn (m).  The rail stands on
## the edge of the road, so it goes with the road.
const STRUCTURE_CULL := 900.0
## How far away a bridge or a tunnel is still drawn (m).
const FEATURE_CULL := 900.0
## How far a chunk fades out before it disappears (m).
##
## Without the fade the chunk would pop out of the frame: the edge of the
## world would jump.  With it the chunk dissolves into the fog over the last
## few hundred metres.
const CHUNK_FADE_MARGIN := 150.0
## How far away a chunk of plants still casts a shadow (m).
const VEGETATION_SHADOW_CULL := 120.0
## How far away a chunk of plants still has its collision (m).
const VEGETATION_COLLISION_CULL := 200.0
## How often the chunks are checked against the player (s).
const CHUNK_UPDATE_INTERVAL := 0.25
var _chunk_timer := 0.0
var _skid_level := 0.0
## 撞车音效的冷却（跟镜头抖动分开：轻蹭不抖镜头，但也要有声音）
var _crash_cd := 0.0

func build(p_track_id: String, p_car_id: String) -> bool:
	map_id = p_track_id
	car_id = p_car_id
	track = CarSpecs.TRACKS[map_id]
	spec = CarSpecs.CARS[car_id]

	_build_environment()

	# A level with a track model is rebuilt from it: the road comes from the
	# route the model describes, the imported model becomes scenery.
	track_data = TrackData.load(map_id)
	if track_data != null:
		if not _build_map_from_track(track_data):
			push_error("RaceSession: failed to build track %s" % map_id)
			return false
	else:
		var built: Dictionary = RenfsMesh.build_map(str(track.map_bin))
		if built.is_empty():
			push_error("RaceSession: failed to load map %s" % map_id)
			return false
		_build_map(built)

	# Let the physics server register the new concave body before probing the ground.
	await get_tree().physics_frame
	await get_tree().physics_frame
	_find_ground()

	if not _build_vehicle():
		return false

	_build_camera()
	_build_audio()
	is_active = true
	return true

# ---------------------------------------------------------------- environment

func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.background_energy_multiplier = 1.0

	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = track.sky_top
	sky_mat.sky_horizon_color = track.sky_horizon
	sky_mat.sky_curve = 0.12
	sky_mat.ground_horizon_color = track.ground_horizon
	sky_mat.ground_bottom_color = track.ground_bottom
	sky_mat.ground_curve = 0.06
	sky_mat.sun_angle_max = 10.0
	sky_mat.sun_curve = 0.1
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.sky = sky

	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = float(track.ambient)
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = float(track.exposure)
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.1
	var fog_density: float = float(track.fog_density)
	if fog_density > 0.0:
		env.fog_enabled = true
		env.fog_light_color = track.fog_color
		env.fog_density = fog_density
		env.fog_sky_affect = 0.1

	# --- 辉光
	#
	# 阈值 0.95 = ACES 色调映射**之前**的 HDR 值。亮沥青（约 0.8）和雪地
	# （约 0.9）都在阈值附近或以下，不会被整片带亮；真正过曝的才会发光：
	# 太阳圆盘（1.0）、镜面高光、以后加的车灯。
	#
	# levels 收得很紧是关键。Godot 默认是 0 / 0.8 / 0.4 / 0.1 —— 第 2、3 级
	# 是大范围模糊，只要路面有一个像素过阈，整条路就糊成一片白（实测雪地
	# 赛道整车被冲淡）。改成 1 / 0.5 / 0.15 之后光晕只贴着亮像素本身，
	# 雪地赛道的画面与不开辉光几乎无差别。
	#
	# bloom 保持 0：bloom 会给低于阈值的暗部也加一层泛光，整幅画面发灰。
	#
	# 要按赛道微调就在 car_specs 的该赛道里加 "glow" 字段（不给就用默认值）。
	env.glow_enabled = RenderSettings.glow_enabled()
	env.glow_intensity = float(track.get("glow", 1.5))
	env.glow_strength = 1.5
	env.glow_bloom = 0.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.glow_hdr_threshold = 0.95
	env.glow_hdr_scale = 2.0
	env.glow_hdr_luminance_cap = 12.0
	env.glow_normalized = false
	var glow_levels := [1.0, 0.5, 0.15, 0.0, 0.0, 0.0, 0.0]
	for i in 7:
		env.set("glow_levels/" + str(i + 1), glow_levels[i])

	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = track.sun_rot
	sun.light_color = track.sun_color
	sun.light_energy = float(track.sun_energy)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 140.0
	sun.directional_shadow_split_1 = 0.22
	sun.directional_shadow_blend_splits = true
	sun.shadow_bias = 0.08
	sun.shadow_normal_bias = 1.6
	add_child(sun)


## 把画面设置应用到已经建好的环境（暂停菜单里改了辉光开关时调）。
##
## 必须立刻生效：菜单上写着「关」、画面里还有辉光，玩家会以为这个开关没用。
func apply_render_settings() -> void:
	var we := get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we == null or we.environment == null:
		return
	we.environment.glow_enabled = RenderSettings.glow_enabled()

# ---------------------------------------------------------------- map

## Sets the distance at which a chunk of static geometry leaves the frame, and
## the fade that dissolves it on the way out.
##
## The fade matters: a chunk that simply stops being drawn pops out of the
## frame, and the edge of the world jumps.  Dissolving it over the last few
## hundred metres turns the edge into a haze instead.
func _cull_chunk(mi: GeometryInstance3D, distance: float) -> void:
	mi.visibility_range_begin = 0.0
	mi.visibility_range_end = distance
	mi.visibility_range_end_margin = CHUNK_FADE_MARGIN
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


func _build_map(built: Dictionary) -> void:
	# A level has one surface per material and Godot allows 256 surfaces per
	# mesh, so big tracks are split over several mesh instances.
	var meshes: Array = built.meshes
	for i in meshes.size():
		var mi := MeshInstance3D.new()
		mi.name = "MapMesh%d" % i
		mi.mesh = meshes[i]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mi)

	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(built.collision_faces)

	var col := CollisionShape3D.new()
	col.name = "MapShape"
	col.shape = shape

	map_body = StaticBody3D.new()
	map_body.name = "MapBody"
	map_body.collision_layer = 1
	map_body.collision_mask = 0
	map_body.add_to_group(ROAD_GROUP)
	map_body.add_child(col)
	add_child(map_body)


## Builds a level out of its track model: the road is rebuilt from the route
## the model describes, the imported model becomes the scenery around it.
func _build_map_from_track(td: TrackData) -> bool:
	var road: Dictionary = TrackBuilder.build_road(td)
	if road.is_empty():
		return false

	# --- the road, rebuilt from the route
	#
	# The road is built in chunks (M6): a stretch of road far from the player
	# is left out of the frame instead of being drawn every frame.
	var road_meshes: Array = road.meshes
	for i in road_meshes.size():
		var mi := MeshInstance3D.new()
		mi.name = "RoadMesh%d" % i
		mi.mesh = road_meshes[i]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_cull_chunk(mi, ROAD_CULL)
		add_child(mi)

	# --- the background traffic on the highways
	#
	# Cars driving along the highways, both ways.  They are scenery: no
	# physics, no collision — the session moves them every frame.
	if td.has_highways():
		_build_traffic(td)

	# --- the start line and the finish line
	#
	# The chequered band is paint on the road, not part of it: it is a
	# separate mesh without collision, so it cannot change where the car
	# drives.
	var lines: Dictionary = TrackLines.build(td)
	var line_mesh: ArrayMesh = lines.get("mesh", null)
	if line_mesh != null and line_mesh.get_surface_count() > 0:
		var lmi := MeshInstance3D.new()
		lmi.name = "StartFinishMesh"
		lmi.mesh = line_mesh
		lmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# The band is paint on the road: it has to go away with the road, or
		# it floats in mid-air where the road already ended.
		_cull_chunk(lmi, ROAD_CULL)
		add_child(lmi)

	# --- the branches: roads that leave the route and join it again
	#
	# A branch is a road like the route, so its collision goes into the same
	# road body: the tyres feel asphalt on it.  The road sits a hair above
	# the route where they overlap (see TrackBranches.BRANCH_LIFT).
	#
	# The faces of the route itself are already split into chunks, so only
	# the branches and the highways go into one extra shape.
	var extra_road_faces := PackedVector3Array()
	var branch_items: Array = TrackBranches.build(td)
	for bi in branch_items:
		var bd: Dictionary = bi
		var bmeshes: Array = bd.meshes
		for i in bmeshes.size():
			var bmi := MeshInstance3D.new()
			bmi.name = "BranchMesh%d" % i
			bmi.mesh = bmeshes[i]
			bmi.position = Vector3(0.0, TrackBranches.BRANCH_LIFT, 0.0)
			bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			_cull_chunk(bmi, ROAD_CULL)
			add_child(bmi)
		for f in bd.faces:
			extra_road_faces.append(f)

	# --- the parallel highways: roads beside the route at a level of their own
	#
	# A highway is a route of its own, so its asphalt goes into the same road
	# body as the route (the tyres would feel asphalt on it).  The box girder
	# under the deck, the guard walls on its edges and the piers reaching down
	# to the ground are concrete structure — not drivable, so into the scenery.
	var highway_items: Array = TrackHighways.build(td)
	for hi in highway_items:
		var hd: Dictionary = hi
		var hroad: Array = hd.get("road_meshes", [])
		for i in hroad.size():
			var hmi := MeshInstance3D.new()
			hmi.name = "HighwayRoadMesh%d" % i
			hmi.mesh = hroad[i]
			hmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			_cull_chunk(hmi, ROAD_CULL)
			add_child(hmi)
		for f in hd.get("road_faces", PackedVector3Array()):
			extra_road_faces.append(f)
		var hstruct: Array = []
		hstruct.append_array(hd.get("deck_meshes", []))
		hstruct.append_array(hd.get("pier_meshes", []))
		var hfaces := PackedVector3Array()
		hfaces.append_array(hd.get("deck_faces", PackedVector3Array()))
		hfaces.append_array(hd.get("pier_faces", PackedVector3Array()))
		for i in hstruct.size():
			var hsm := MeshInstance3D.new()
			hsm.name = "HighwayStructMesh%d" % i
			hsm.mesh = hstruct[i]
			hsm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			_cull_chunk(hsm, FEATURE_CULL)
			add_child(hsm)
		# The sign arches over the highway: they stand on the deck, so they are
		# built like the props (no collision box — the arch is over the road).
		var gantry_instances: Dictionary = hd.get("gantries", {})
		if not gantry_instances.is_empty():
			_build_scenery(gantry_instances, "Gantry")
		if not hfaces.is_empty():
			var hshape := ConcavePolygonShape3D.new()
			hshape.backface_collision = true
			hshape.set_faces(hfaces)
			var hcol := CollisionShape3D.new()
			hcol.name = "HighwayShape"
			hcol.shape = hshape
			var hbody := StaticBody3D.new()
			hbody.name = "HighwayBody"
			hbody.collision_layer = 1
			hbody.collision_mask = 0
			hbody.add_to_group(SCENERY_GROUP)
			hbody.add_child(hcol)
			add_child(hbody)

	# The collision of the road follows the chunks of the road: the physics
	# server then works on the piece of road around the car and not on the
	# whole track.  The branches and the highways drive on asphalt too, so
	# their faces go into one more shape of the same body.
	map_body = StaticBody3D.new()
	map_body.name = "RoadBody"
	map_body.collision_layer = 1
	map_body.collision_mask = 0
	map_body.add_to_group(ROAD_GROUP)
	var chunk_faces: Array = road.get("chunk_faces", [])
	for i in chunk_faces.size():
		var cf: PackedVector3Array = chunk_faces[i]
		if cf.is_empty():
			continue
		var cshape := ConcavePolygonShape3D.new()
		cshape.backface_collision = true
		cshape.set_faces(cf)
		var ccol := CollisionShape3D.new()
		ccol.name = "RoadShape%d" % i
		ccol.shape = cshape
		map_body.add_child(ccol)
	if not extra_road_faces.is_empty():
		var rshape := ConcavePolygonShape3D.new()
		rshape.backface_collision = true
		rshape.set_faces(extra_road_faces)
		var rcol := CollisionShape3D.new()
		rcol.name = "RoadShapeExtra"
		rcol.shape = rshape
		map_body.add_child(rcol)
	add_child(map_body)

	# --- the ground around the road
	#
	# A track written by hand has its ground generated from the track data as
	# well — the imported models bring their own terrain with them.
	if td.has_terrain():
		var terrain := TrackTerrain.build(td)
		if not terrain.is_empty():
			for i in terrain.meshes.size():
				var tmi := MeshInstance3D.new()
				tmi.name = "TerrainMesh%d" % i
				tmi.mesh = terrain.meshes[i]
				tmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				# The ground is built chunk by chunk: a piece of it far from
				# the player is left out of the frame.
				_cull_chunk(tmi, TERRAIN_CULL)
				add_child(tmi)
			var tshape := ConcavePolygonShape3D.new()
			tshape.backface_collision = true
			tshape.set_faces(terrain.faces)
			var tcol := CollisionShape3D.new()
			tcol.name = "TerrainShape"
			tcol.shape = tshape
			var ground := StaticBody3D.new()
			ground.name = "GroundBody"
			ground.collision_layer = 1
			ground.collision_mask = 0
			# The ground is grass, not asphalt: the tyres have to feel the
			# difference when the car leaves the road.
			ground.add_to_group(SCENERY_GROUP)
			ground.add_child(tcol)
			add_child(ground)

	# --- the structures on the edge of the road
	#
	# The rail is built in chunks and its collision is a **box** every few
	# metres instead of the triangles of the beam: a box is an analytic shape,
	# so the physics server answers a query about it without walking a mesh of
	# thin quads (M6).
	var structures := TrackStructures.build(td)
	if not structures.is_empty():
		for i in structures.meshes.size():
			var smi2 := MeshInstance3D.new()
			smi2.name = "StructureMesh%d" % i
			smi2.mesh = structures.meshes[i]
			smi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			_cull_chunk(smi2, STRUCTURE_CULL)
			add_child(smi2)
		var struct := StaticBody3D.new()
		struct.name = "StructureBody"
		struct.collision_layer = 1
		struct.collision_mask = 0
		struct.add_to_group(SCENERY_GROUP)
		var boxes: Array = structures.get("boxes", [])
		for bi in boxes.size():
			var bd: Dictionary = boxes[bi]
			var box := BoxShape3D.new()
			box.size = bd["size"]
			var stcol := CollisionShape3D.new()
			stcol.name = "StructureBox%d" % bi
			stcol.shape = box
			stcol.transform = Transform3D(Basis(Vector3.UP, float(bd["yaw"])), bd["center"])
			struct.add_child(stcol)
		add_child(struct)

	# --- the bridges and tunnels the road runs through
	if td.has_features():
		var feats := TrackFeatures.build(td)
		if not feats.is_empty():
			for i in feats.meshes.size():
				var fmi := MeshInstance3D.new()
				fmi.name = "FeatureMesh%d" % i
				fmi.mesh = feats.meshes[i]
				fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				_cull_chunk(fmi, FEATURE_CULL)
				add_child(fmi)
			var fshape := ConcavePolygonShape3D.new()
			fshape.backface_collision = true
			fshape.set_faces(feats.faces)
			var fcol := CollisionShape3D.new()
			fcol.name = "FeatureShape"
			fcol.shape = fshape
			var feat := StaticBody3D.new()
			feat.name = "FeatureBody"
			feat.collision_layer = 1
			feat.collision_mask = 0
			feat.add_to_group(SCENERY_GROUP)
			feat.add_child(fcol)
			add_child(feat)
			# The tunnel lights: one omni per light the description calls for.
			var light_index := 0
			for li in feats.get("lights", []):
				var ld: Dictionary = li
				var light := OmniLight3D.new()
				light.name = "FeatureLight%d" % light_index
				light.position = ld.pos
				light.light_color = ld.color
				light.light_energy = float(ld.energy)
				light.omni_range = float(ld.range)
				light.omni_attenuation = 1.0
				light.shadow_enabled = false
				add_child(light)
				light_index += 1

	# --- the vegetation on the ground
	#
	# The plants are scattered over the ground and drawn with a MultiMesh:
	# one per model, so a few hundred trees are a few draw calls.
	if td.has_biomes():
		var scatter := TrackScatter.build(td)
		if not scatter.is_empty():
			_build_vegetation(scatter)

	# --- the props standing along the road
	#
	# Lamps, signs, barriers, cones, fences: placed by the rules of the
	# description.  Each prop is drawn through a MultiMesh (one per part of
	# the model) and gets a box of collision the size of the model.
	if td.has_props():
		var props := TrackProps.build(td)
		if not props.is_empty():
			# The gantries stand over the road: they get their own group, so
			# their nodes and their collision body are named apart.
			var split := _split_by_mount(props.get("instances", {}))
			if not (split.get("ground", {}) as Dictionary).is_empty():
				_build_scenery(split.get("ground", {}), "Prop")
			if not (split.get("gantry", {}) as Dictionary).is_empty():
				_build_scenery(split.get("gantry", {}), "Gantry")

	# --- the settlements: the buildings along the road
	#
	# Houses, a strip of shops, a factory: placed by the rules of the
	# description, the same way as the props — a MultiMesh per part of the
	# model and a box of collision the size of the building.
	if td.has_settlements():
		var settlement := TrackSettlements.build(td)
		if not settlement.is_empty():
			_build_scenery(settlement.get("instances", {}), "Building")

	# --- the road of the imported model that the rebuild does not replace
	#
	# The road past the ends of the route, the side roads and the roads on
	# another level (a road under an overpass) stay. They are still asphalt,
	# so they get the same surface parameters as the rebuilt road.
	#
	# A track written by hand has no imported model: the road it describes is
	# the whole level for now, and the terrain around it comes later (M1).
	if _has_imported_model():
		var kept_road: Dictionary = RenfsMesh.build_map(str(track.map_bin), TrackBuilder.road_filter(td))
		if not kept_road.is_empty():
			var kept_meshes: Array = kept_road.meshes
			for i in kept_meshes.size():
				var rmi := MeshInstance3D.new()
				rmi.name = "ImportedRoadMesh%d" % i
				rmi.mesh = kept_meshes[i]
				rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				add_child(rmi)
			var krshape := ConcavePolygonShape3D.new()
			krshape.backface_collision = true
			krshape.set_faces(kept_road.collision_faces)
			var krcol := CollisionShape3D.new()
			krcol.name = "ImportedRoadShape"
			krcol.shape = krshape
			var kept := StaticBody3D.new()
			kept.name = "ImportedRoadBody"
			kept.collision_layer = 1
			kept.collision_mask = 0
			kept.add_to_group(ROAD_GROUP)
			kept.add_child(krcol)
			add_child(kept)

		# --- the scenery: everything of the imported model that is not road
		var built: Dictionary = RenfsMesh.build_map(str(track.map_bin), TrackBuilder.scenery_filter(td))
		if built.is_empty():
			return false
		var scenery_meshes: Array = built.meshes
		for i in scenery_meshes.size():
			var smi := MeshInstance3D.new()
			smi.name = "SceneryMesh%d" % i
			smi.mesh = scenery_meshes[i]
			smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			add_child(smi)

		var sshape := ConcavePolygonShape3D.new()
		sshape.backface_collision = true
		sshape.set_faces(built.collision_faces)
		var scol := CollisionShape3D.new()
		scol.name = "SceneryShape"
		scol.shape = sshape
		var scenery := StaticBody3D.new()
		scenery.name = "SceneryBody"
		scenery.collision_layer = 1
		scenery.collision_mask = 0
		scenery.add_to_group(SCENERY_GROUP)
		scenery.add_child(scol)
		add_child(scenery)

	_build_checkpoints(td)
	return true


## Builds the vegetation: one MultiMesh per model **and chunk of the route**,
## and the collision of the plants the car crashes into.
##
## The MultiMesh needs the mesh of the model — the models are imported scenes,
## so they are opened, looked through for their mesh, and closed again.
##
## The chunk is what makes a long track affordable: a chunk far from the
## player is not drawn at all, has no collision and casts no shadow.  Without
## it every plant of the whole track would be drawn and collided with, no
## matter how far away it is (M6).
func _build_vegetation(scatter: Dictionary) -> void:
	var instances: Dictionary = scatter.get("instances", {})
	var solid: Array = []
	var bodies := {}
	for path in instances.keys():
		var list: Array = instances[path]
		if list.is_empty():
			continue
		var packed := load(str(path)) as PackedScene
		if packed == null:
			push_warning("植被模型 \"%s\" 加载不了" % str(path))
			continue
		var node := packed.instantiate()
		var mesh_instance := _first_mesh(node)
		if mesh_instance == null:
			node.queue_free()
			continue
		var base_name := str(path).get_file().get_basename()
		# The plants of one model, grouped by the chunk of the route they
		# stand in.
		var by_chunk := {}
		for raw in list:
			var inst: Dictionary = raw
			var chunk := int(inst.get("chunk", 0))
			if not by_chunk.has(chunk):
				by_chunk[chunk] = []
			(by_chunk[chunk] as Array).append(inst)
			if bool(inst.get("solid", false)):
				solid.append(inst)
		node.queue_free()
		for chunk in by_chunk.keys():
			var group: Array = by_chunk[chunk]
			var multimesh := MultiMesh.new()
			multimesh.transform_format = MultiMesh.TRANSFORM_3D
			multimesh.mesh = mesh_instance.mesh
			multimesh.instance_count = group.size()
			var centre := Vector3.ZERO
			for i in group.size():
				var inst2: Dictionary = group[i]
				var basis := Basis(Vector3.UP, float(inst2.rot)).scaled(Vector3.ONE * float(inst2.scale))
				multimesh.set_instance_transform(i, Transform3D(basis, inst2.pos))
				centre += Vector3(inst2.pos)
			centre /= float(group.size())
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "Vegetation_%s_c%d" % [base_name, int(chunk)]
			mmi.multimesh = multimesh
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			# The engine drops the chunk when it is too far away.
			_cull_chunk(mmi, VEGETATION_CULL)
			add_child(mmi)
			_vegetation_chunks.append({
				"mmi": mmi,
				"centre": centre,
				"chunk": int(chunk),
				"body": null,
				"colliding": true,
				"shadow": true,
			})
	# The collision: a cylinder per plant — a tree is a cylinder as far as the
	# car is concerned, and a shape is a lot cheaper than a mesh.  One body
	# per chunk, so a chunk far away can be switched off whole.
	for raw2 in solid:
		var inst3: Dictionary = raw2
		var chunk2 := int(inst3.get("chunk", 0))
		if not bodies.has(chunk2):
			var b := StaticBody3D.new()
			b.name = "VegetationBody_c%d" % chunk2
			b.collision_layer = 1
			b.collision_mask = 0
			b.add_to_group(SCENERY_GROUP)
			add_child(b)
			bodies[chunk2] = b
		var shape := CylinderShape3D.new()
		shape.radius = maxf(0.2, float(inst3.radius) * float(inst3.scale))
		shape.height = maxf(0.5, float(inst3.height) * float(inst3.scale))
		var col := CollisionShape3D.new()
		col.shape = shape
		col.position = Vector3(inst3.pos) + Vector3.UP * shape.height * 0.5
		(bodies[chunk2] as StaticBody3D).add_child(col)
	for raw3 in _vegetation_chunks:
		var entry: Dictionary = raw3
		if bodies.has(int(entry.chunk)):
			entry["body"] = bodies[int(entry.chunk)]


## Drops the vegetation chunks that are far from the player: the ones beyond
## the collision range lose their collision, the ones beyond the shadow range
## stop casting shadows.  The rendering is the engine's job (the visibility
## range on the MultiMesh).
func _update_vegetation_chunks(delta: float) -> void:
	if _vegetation_chunks.is_empty():
		return
	_chunk_timer -= delta
	if _chunk_timer > 0.0:
		return
	_chunk_timer = CHUNK_UPDATE_INTERVAL
	var origin := Vector3.ZERO
	if vehicle != null:
		origin = vehicle.global_position
	elif camera != null:
		origin = camera.global_position
	for raw in _vegetation_chunks:
		var c: Dictionary = raw
		var d := origin.distance_to(Vector3(c.centre))
		var mmi: MultiMeshInstance3D = c.get("mmi", null)
		if mmi != null:
			var want_shadow := d <= VEGETATION_SHADOW_CULL
			if bool(c.get("shadow", true)) != want_shadow:
				c["shadow"] = want_shadow
				mmi.cast_shadow = (GeometryInstance3D.SHADOW_CASTING_SETTING_ON
					if want_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		var body: StaticBody3D = c.get("body", null)
		if body == null:
			continue
		var want_collide := d <= VEGETATION_COLLISION_CULL
		if bool(c.get("colliding", true)) != want_collide:
			c["colliding"] = want_collide
			body.set_deferred("collision_layer", 1 if want_collide else 0)


## Splits the instances of the props into the ones that stand on the ground
## and the ones that stand over the road (the gantries).
func _split_by_mount(instances: Dictionary) -> Dictionary:
	var out := {"ground": {}, "gantry": {}}
	for path in instances.keys():
		for raw in instances[path]:
			var inst: Dictionary = raw
			var key := "gantry" if str(inst.get("mount", "ground")) == "gantry" else "ground"
			var group: Dictionary = out[key]
			if not group.has(path):
				group[path] = []
			(group[path] as Array).append(inst)
			out[key] = group
	return out


## Builds a group of scenery instances (the props, the buildings): one
## MultiMesh per part of the model per path, and a box of collision for every
## instance (the box is the model's own bounds, turned by its yaw).
##
## The models are imported scenes, so each one is opened once per path: its
## mesh parts and their local transforms are collected, and the scene is
## closed again.  A model can have several parts (a dumpster is a body, a lid
## and wheels).
func _build_scenery(instances: Dictionary, label: String) -> void:
	var body: StaticBody3D = null
	for path in instances.keys():
		var list: Array = instances[path]
		if list.is_empty():
			continue
		var packed := load(str(path)) as PackedScene
		if packed == null:
			push_warning("%s 的模型 \"%s\" 加载不了" % [label, str(path)])
			continue
		var node := packed.instantiate()
		var parts: Array = []
		_mesh_parts(node, Transform3D.IDENTITY, parts)
		if parts.is_empty():
			node.queue_free()
			continue
		# The bounds of the whole model, for the collision box.
		var bounds := AABB()
		for pi in parts.size():
			var part: Dictionary = parts[pi]
			var a := _bounds_in(part.xform, (part.mesh as Mesh).get_aabb())
			bounds = a if pi == 0 else bounds.merge(a)
		var base_name := str(path).get_file().get_basename()
		for pi in parts.size():
			var part: Dictionary = parts[pi]
			var multimesh := MultiMesh.new()
			multimesh.transform_format = MultiMesh.TRANSFORM_3D
			multimesh.mesh = part.mesh
			multimesh.instance_count = list.size()
			for i in list.size():
				var inst: Dictionary = list[i]
				multimesh.set_instance_transform(i, _prop_xform(inst) * part.xform)
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "%s_%s_d%d" % [label, base_name, pi]
			mmi.multimesh = multimesh
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			add_child(mmi)
		node.queue_free()
		for inst2 in list:
			var d: Dictionary = inst2
			# A gantry stands over the road: a box around it would be a wall
			# across the carriageway.
			if bool(d.get("no_collision", false)):
				continue
			# The body is made when the first shape goes in: a group of props
			# that all stand over the road needs no body at all.
			if body == null:
				body = StaticBody3D.new()
				body.name = "%sBody" % label
				body.collision_layer = 1
				body.collision_mask = 0
				body.add_to_group(SCENERY_GROUP)
				add_child(body)
			var sc := float(d.scale)
			var rot := Basis(Vector3.UP, float(d.yaw))
			var box := BoxShape3D.new()
			box.size = Vector3(
				maxf(bounds.size.x, 0.2),
				maxf(bounds.size.y, 0.2),
				maxf(bounds.size.z, 0.2)) * sc
			var col := CollisionShape3D.new()
			col.shape = box
			col.transform = Transform3D(rot, Vector3(d.pos) + rot * (bounds.get_center() * sc))
			body.add_child(col)


## Builds the background traffic on the highways: cars driving along them.
##
## One MultiMesh per body colour (a couple of draw calls for a whole highway
## of traffic); the cars of a colour share one mesh, and the session moves
## them every frame.
func _build_traffic(td: TrackData) -> void:
	for group in TrackTraffic.build(td):
		var g: Dictionary = group
		var route: TrackData = g.get("route", null)
		if route == null:
			continue
		var cars: Array = g.get("cars", [])
		if cars.is_empty():
			continue
		var by_color := {}
		for raw in cars:
			var car: Dictionary = raw
			var ci := int(car.get("color", 0))
			if not by_color.has(ci):
				by_color[ci] = []
			(by_color[ci] as Array).append(car)
		var meshes := {}
		for ci in by_color.keys():
			var list: Array = by_color[ci]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = TrackTraffic.car_mesh(TrackTraffic.COLORS[int(ci)])
			mm.instance_count = list.size()
			for i in list.size():
				var car2: Dictionary = list[i]
				mm.set_instance_transform(i, TrackTraffic.car_xform(route,
					float(car2.get("s", 0.0)), float(car2.get("lane", 0.0)),
					float(car2.get("dir", 1.0))))
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "Traffic_%s_c%d" % [str(g.get("id", "highway")), int(ci)]
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			add_child(mmi)
			meshes[int(ci)] = {"mm": mm, "cars": list}
		_traffic.append({
			"route": route,
			"length": float(g.get("length", 0.0)),
			"meshes": meshes,
		})


## Moves the background traffic: every car drives along its highway at a
## constant speed and wraps around at the end of it.
func _update_traffic(delta: float) -> void:
	for raw in _traffic:
		var g: Dictionary = raw
		var route: TrackData = g.get("route", null)
		if route == null:
			continue
		var length := float(g.get("length", 0.0))
		if length <= 0.0:
			continue
		var meshes: Dictionary = g.get("meshes", {})
		for ci in meshes.keys():
			var sub: Dictionary = meshes[ci]
			var mm: MultiMesh = sub.get("mm", null)
			if mm == null:
				continue
			var list: Array = sub.get("cars", [])
			for i in list.size():
				var car: Dictionary = list[i]
				var dir := float(car.get("dir", 1.0))
				var s := fposmod(float(car.get("s", 0.0)) + dir * float(car.get("speed", 0.0)) * delta, length)
				car["s"] = s
				mm.set_instance_transform(i, TrackTraffic.car_xform(route, s,
					float(car.get("lane", 0.0)), dir))


## The transform of one prop: at its position, turned by its yaw, scaled.
static func _prop_xform(inst: Dictionary) -> Transform3D:
	var basis := Basis(Vector3.UP, float(inst.yaw)).scaled(Vector3.ONE * float(inst.scale))
	return Transform3D(basis, Vector3(inst.pos))


## Collects the mesh parts of a model scene, each with its local transform
## relative to the root.
func _mesh_parts(node: Node, xform: Transform3D, out: Array) -> void:
	var next := xform
	if node is Node3D:
		next = xform * (node as Node3D).transform
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			out.append({"mesh": mi.mesh, "xform": next})
	for child in node.get_children():
		_mesh_parts(child, next, out)


## The bounds of a mesh, moved by a transform: the eight corners of its AABB
## carried over and boxed again.
static func _bounds_in(xform: Transform3D, aabb: AABB) -> AABB:
	var out := AABB()
	for i in 8:
		var corner := aabb.position + Vector3(
			aabb.size.x * float(i & 1),
			aabb.size.y * float((i >> 1) & 1),
			aabb.size.z * float((i >> 2) & 1))
		var p := xform * corner
		out = AABB(p, Vector3.ZERO) if i == 0 else out.expand(p)
	return out


## The first mesh of a node, looked through in depth.
func _first_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		return node as MeshInstance3D
	for child in node.get_children():
		var found := _first_mesh(child)
		if found != null:
			return found
	return null


## Whether this level has an imported model.
##
## The levels that came from NFS5 do; the tracks written by hand (the ones
## compiled from source/tracks/*.yaml) do not — their road is generated from
## the track data alone, and the terrain around it comes later.
func _has_imported_model() -> bool:
	var map_bin := str(track.get("map_bin", ""))
	if map_bin == "":
		return false
	return FileAccess.file_exists(map_bin)


## The checkpoint gates along the route. They are the anchors the lap logic
## will use; the driving rules are not in yet.
func _build_checkpoints(td: TrackData) -> void:
	var gates := Node3D.new()
	gates.name = "Checkpoints"
	add_child(gates)
	for cp in TrackBuilder.checkpoint_specs(td):
		var area := Area3D.new()
		area.name = "Checkpoint%02d" % int(cp.index)
		# The car is on collision layer 2 — without this the gate would never
		# notice it.
		area.collision_mask = 2
		var shape := BoxShape3D.new()
		shape.size = Vector3(28.0, 10.0, 4.0)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		area.add_child(cs)
		var pos: Vector3 = cp.position
		var fwd: Vector3 = cp.forward
		area.position = pos + Vector3(0.0, 3.0, 0.0)
		area.rotation.y = atan2(-fwd.x, -fwd.z)
		area.set_meta("checkpoint_index", int(cp.index))
		area.set_meta("checkpoint_s", float(cp.s))
		gates.add_child(area)

func _find_ground() -> void:
	if track_data != null:
		# The track model knows where the start line is.
		spawn_point = track_data.start_point
		spawn_yaw = track_data.start_yaw
	else:
		# No track model for this level: fall back to the original game
		# coordinates (CarSpecs.game_spawn / game_yaw).
		spawn_point = _vec3_from_any(track.get("game_spawn", Vector3.ZERO))
		spawn_yaw = float(track.get("game_yaw", 0.0))
	var space := get_world_3d().direct_space_state
	if space != null:
		var from := spawn_point + Vector3(0.0, GROUND_RAY_UP, 0.0)
		var to := spawn_point - Vector3(0.0, GROUND_RAY_DOWN, 0.0)
		var query := PhysicsRayQueryParameters3D.create(from, to)
		query.collision_mask = 1
		var hit: Dictionary = space.intersect_ray(query)
		if not hit.is_empty():
			spawn_point = hit.position
			var n: Vector3 = hit.normal
			if n.y > 0.5:
				spawn_normal = n.normalized()

func _vec3_from_any(v) -> Vector3:
	if v is Vector3:
		return v
	if v is Array and v.size() >= 3:
		return Vector3(float(v[0]), float(v[1]), float(v[2]))
	return Vector3.ZERO

## Wheel-arch clearance for this car, as measured by tools/measure_arch_gaps.mjs.
## Returns { front: <m>, rear: <m> }; zeros when the measurements are missing,
## which leaves the tyre squash limit switched off.
func _load_arch_gaps() -> Dictionary:
	if not FileAccess.file_exists(ARCH_GAPS_FILE):
		push_warning("RaceSession: %s missing, tyre arch limit disabled (run: make gaps)" % ARCH_GAPS_FILE)
		return {}
	var f := FileAccess.open(ARCH_GAPS_FILE, FileAccess.READ)
	if f == null:
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	var entry = parsed.get(car_id, {})
	if typeof(entry) != TYPE_DICTIONARY:
		return {}
	return {"front": float(entry.get("front", 0.0)), "rear": float(entry.get("rear", 0.0))}

# ---------------------------------------------------------------- vehicle

func _build_vehicle() -> bool:
	## 车模：reNFS-assets 导出的 GLB 场景（保留完整零件树），加载后按
	## PaintSettings 的当前方案给 Paint_ 材质上色。
	var car: Dictionary = CarModel.build(str(spec.glb))
	if car.is_empty():
		push_error("RaceSession: failed to load car %s" % car_id)
		return false
	CarModel.apply_paint(car, PaintSettings.build_params(car_id))

	vehicle = Vehicle.new()
	vehicle.name = "PlayerCar"

	# --- Vehicle tuning
	vehicle.vehicle_mass = float(spec.mass)
	vehicle.front_weight_distribution = float(spec.front_weight)
	vehicle.center_of_gravity_height_offset = float(spec.cog_offset)
	vehicle.inertia_multiplier = float(spec.inertia_mult)
	vehicle.max_torque = float(spec.max_torque)
	vehicle.max_rpm = float(spec.max_rpm)
	vehicle.idle_rpm = float(spec.idle_rpm)
	vehicle.clutch_out_rpm = float(spec.clutch_out_rpm)
	vehicle.gear_ratios.assign(spec.gears)
	vehicle.final_drive = float(spec.final_drive)
	vehicle.reverse_ratio = float(spec.reverse_ratio)
	vehicle.shift_time = float(spec.shift_time)
	vehicle.automatic_transmission = true
	vehicle.front_torque_split = float(spec.front_split)
	vehicle.coefficient_of_drag = float(spec.drag)
	vehicle.frontal_area = float(spec.frontal_area)
	max_steer_rad = deg_to_rad(float(spec.max_steer_deg))
	vehicle.max_steering_angle = max_steer_rad
	vehicle.steering_speed = float(spec.steering_speed)
	vehicle.countersteer_speed = float(spec.countersteer_speed)
	vehicle.steering_speed_decay = float(spec.steer_decay)
	vehicle.countersteer_assist = float(spec.countersteer_assist)
	vehicle.steering_exponent = float(spec.steer_exponent)
	vehicle.front_spring_length = float(spec.front_spring)
	vehicle.rear_spring_length = float(spec.rear_spring)
	vehicle.front_damping_ratio = float(spec.front_damping)
	vehicle.rear_damping_ratio = float(spec.rear_damping)
	vehicle.front_resting_ratio = float(spec.front_rest)
	vehicle.rear_resting_ratio = float(spec.rear_rest)
	vehicle.front_arb_ratio = float(spec.front_arb)
	vehicle.rear_arb_ratio = float(spec.rear_arb)
	vehicle.contact_patch = float(spec.contact_patch)
	vehicle.braking_grip_multiplier = float(spec.braking_grip_mult)
	vehicle.brake_decel = float(spec.get("brake_decel", 13.0))
	vehicle.traction_control_max_slip = float(spec.traction_control)
	vehicle.wheel_to_body_torque_multiplier = float(spec.wheel_to_body_torque)
	vehicle.tire_stiffnesses = spec.stiffness
	vehicle.coefficient_of_friction = spec.cof
	vehicle.rolling_resistance = spec.rolling
	vehicle.lateral_grip_assist = spec.lateral_assist
	vehicle.longitudinal_grip_ratio = spec.long_ratio
	vehicle.front_tire_width = float(spec.front_tire_width)
	vehicle.rear_tire_width = float(spec.rear_tire_width)
	vehicle.front_wheel_mass = float(spec.front_wheel_mass)
	vehicle.rear_wheel_mass = float(spec.rear_wheel_mass)

	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.56))
	curve.add_point(Vector2(0.35, 0.88))
	curve.add_point(Vector2(0.62, 1.0))
	curve.add_point(Vector2(0.86, 0.9))
	curve.add_point(Vector2(1.0, 0.68))
	vehicle.torque_curve = curve

	# --- Body visuals & collision
	body_mi = car.body as Node3D
	body_mi.name = "BodyModel"
	vehicle.add_child(body_mi)

	var box := BoxShape3D.new()
	box.size = spec.collision_size
	var col := CollisionShape3D.new()
	col.name = "BodyShape"
	col.shape = box
	## 车壳与碰撞盒都是车体的子节点，车体整体抬高 ride 时它们跟着一起抬，
	## 这里不用单独补偿（要补偿的是轮子挂点，见下面的 ride_height 注释）。
	col.position = spec.collision_pos
	vehicle.add_child(col)

	# --- Wheels
	var wheels: Array = car.wheels
	var wheel_by_name: Dictionary = {}
	var arch_gaps := _load_arch_gaps()
	for wi in wheels:
		var wd: Dictionary = wi
		var wname := str(wd.name)
		var axle := str(wd.axle)
		var radius := float(wd.radius)
		var is_front := axle == "front"
		var spring := float(spec.front_spring if is_front else spec.rear_spring)
		var rest := float(spec.front_rest if is_front else spec.rear_rest)
		if is_front:
			vehicle.front_tire_radius = radius
		else:
			vehicle.rear_tire_radius = radius

		var center: Vector3 = wd.center
		var wheel := Wheel.new()
		wheel.name = "Wheel" + wname
		## ride_height：车身抬高多少（米）。
		##
		## 实现是把轮子挂点往下挪同样的距离：车身离地 X，轮胎照样贴地，
		## 悬挂的静态长度、刚度、阻尼、CG 离地高度全都不变（操控零影响），
		## 代价是胎顶相对翼子板下降 X —— 轮拱余量随之变大。
		##
		## 低前唇车模（gt1 / 996 / f40）静止时车壳最低点离地只有几十毫米，
		## 落地压到硬限位时车头下沉近百毫米直接蹭地，所以要抬车高
		## （gt1 0.09 m、996 0.05 m、f40 0.06 m …，见 car_specs.gd）。
		var ride := float(spec.get("ride_height", 0.0))
		wheel.position = Vector3(center.x, radius + spring * (1.0 - rest) - ride, center.z)
		wheel.enabled = true
		wheel.collide_with_bodies = true
		wheel.collide_with_areas = false
		wheel.collision_mask = 1
		wheel.exclude_parent = true
		## Compression the suspension sits at when the car is at rest (mm) and
		## the clearance the tyre has inside the wheel arch (m). Together they
		## let the wheel work out how far the tyre has climbed into the fender
		## and squash the sidewall before it gets there.
		##
		## The measured clearance (generated/arch_gaps.json) was taken at the
		## stock ride height, so lifting the body adds exactly that much more
		## room under the fender.
		wheel.rest_compression = spring * rest * 1000.0
		wheel.max_visual_rise = float(arch_gaps.get(axle, 0.0)) + ride

		var wn := Node3D.new()
		wn.name = "WheelNode"
		wn.position = Vector3(0.0, -spring * (1.0 - rest), 0.0)
		wheel.add_child(wn)

		## CarModel 拆出来的轮组子树（Wheel_xx_Root 及其 14 个零件，已居中、
		## 朝向与车身一致）；GEVP 会旋转 wheel_node 做滚动 / 外倾，轮子跟着转。
		var wheel_node := wd.node as Node3D
		wn.add_child(wheel_node)
		wheel_meshes.append(wheel_node)
		wheel.wheel_node = wn

		vehicle.add_child(wheel)
		wheel_by_name[wname] = wheel

	if not (wheel_by_name.has("FL") and wheel_by_name.has("FR") and wheel_by_name.has("RL") and wheel_by_name.has("RR")):
		push_error("RaceSession: car %s is missing wheel meshes (%s)" % [car_id, str(wheel_by_name.keys())])
		return false
	vehicle.front_left_wheel = wheel_by_name["FL"]
	vehicle.front_right_wheel = wheel_by_name["FR"]
	vehicle.rear_left_wheel = wheel_by_name["RL"]
	vehicle.rear_right_wheel = wheel_by_name["RR"]

	# --- RigidBody settings
	vehicle.can_sleep = false
	vehicle.continuous_cd = true
	vehicle.collision_layer = 2
	vehicle.collision_mask = 1
	vehicle.axis_lock_angular_x = false
	## **线性阻尼必须关掉**（Godot 默认给刚体 0.1，见 project setting
	## `physics/3d/default_linear_damp`）。
	##
	## 线性阻尼是「速度每过一秒衰减 10%」的额外阻力，对车来说等于凭空多出
	## 一份 F = 0.1 × 质量 × v 的阻力：1066 kg 的车在 100 km/h 时就是
	## 2.8 kN，比空气阻力（280 N）大十倍，车会被死死按在终端速度上 ——
	## 实测车会被死死按在终端速度上（100 km/h 上下就上不去），都是这个原因。
	##
	## 真正的空气阻力由 spec.drag / spec.frontal_area 单独算（GEVP 的
	## process_drag），这里不该再叠一层。
	##
	## **注意：真正生效的是 project.godot 里的 `3d/default_linear_damp=0`**，
	## 下面这两行只是把意图写明（Godot 4.8 + Jolt 下 RigidBody3D.linear_damp
	## 属性并不会同步到物理服务器，改它没有效果 —— 这一点实测确认过：
	## 只改属性不改项目设置，终极速度一点没变）。
	vehicle.linear_damp = 0.0
	## 角阻尼只影响旋转、不影响车速，保留默认值 0.1（撞车后能自然停下来）。
	vehicle.angular_damp = 0.1
	# 接触监测：撞到东西时按冲量抖镜头（见 _on_body_entered）。
	# max_contacts_reported 必须 > 0 才会记录接触点与冲量。
	vehicle.contact_monitor = true
	vehicle.max_contacts_reported = 4
	vehicle.body_entered.connect(_on_body_entered)

	spawn_transform = Transform3D(Basis(Vector3.UP, spawn_yaw), spawn_point + Vector3(0.0, 0.25, 0.0))
	vehicle.transform = spawn_transform
	add_child(vehicle)

	# GEVP's Wheel keeps its own previous_global_position, which starts at (0,0,0).
	# Without seeding it here, the first physics frame computes an enormous wheel
	# velocity and the tire model launches the car. Also seed Vehicle's own tracker.
	vehicle.previous_global_position = vehicle.global_position
	for w in vehicle.wheel_array:
		var wheel := w as Wheel
		if wheel != null:
			wheel.previous_global_position = wheel.global_position
			wheel.previous_velocity = Vector3.ZERO
			wheel.local_velocity = Vector3.ZERO

	## 车灯要等车身挂在 vehicle 下、transform 生效之后再建：灯位 / 左右判定
	## 都要用节点的全局变换换算到车辆局部坐标。
	lights = CarLights.build(car_id, body_mi, vehicle)
	## 车内动态件同理：方向盘要绕转向柱轴转、指针要绕表盘中心摆，
	## 都要按车模的零件树算，所以也在车身挂好之后建。
	## 最后一项是眼点的逐车微调（CarSpecs 的 cockpit_eye）。
	interior = CarInterior.build(body_mi,
		float(spec.get("max_rpm", 8000.0)),
		float(spec.get("gauge_speed_full", 320.0)),
		spec.get("cockpit_eye", Vector3.ZERO))
	return true

# ---------------------------------------------------------------- camera

## 相机：移植自 dirt-rally 的 CameraRig（四视角 + 鼠标视角 + 切视角过渡）。
##
## 相机挂在场景上而不是车身上：车身侧倾/俯仰/悬挂抖动不会 1:1 传给镜头，
## 也不会跟着车身一起滚转导致画面歪掉。
func _build_camera() -> void:
	camera = CameraRig.new()
	camera.name = "ChaseCamera"
	add_child(camera)
	camera.current = true
	camera.view_changed.connect(_on_camera_view_changed)
	# 开赛用上次用的视角（存在设置里）。
	camera.setup(vehicle, LookSettings.view_index())
	## 车内视角的机位是**驾驶位眼点**，从车模算出来（座椅靠背 + 方向盘位置）。
	if interior != null:
		camera.set_cockpit_eye(interior.driver_eye())
	_apply_body_visibility()
	camera.snap()

## 视角切换：车身显隐 + 提示。
##
## 显隐放在这里做，是因为车身网格是 session 拼出来的（GEVP 车辆是运行时组装的），
## CameraRig 拿不到这些 MeshInstance3D。
func _on_camera_view_changed(index: int) -> void:
	_apply_body_visibility()
	if camera != null:
		toast.emit(I18n.t("toast.view", {"view": camera.view_name()}))

## 第一人称（引擎盖）要藏掉自己的车身和轮子，否则会看到车壳内侧
## （GLB 车模是薄壳，没有从内部看也完整的座舱外壳）。
##
## 拍照模式例外：相机已经脱离车，拍的就是这台车 —— 车身必须露着，
## 不然玩家看到的是一片空地，连自己在拍什么都不知道。
func _apply_body_visibility() -> void:
	var hide := camera != null and not photo_mode and camera.hides_body()
	if body_mi != null:
		body_mi.visible = not hide
	for wm in wheel_meshes:
		wm.visible = not hide

## V 键：切到下一个视角（循环）。
##
## 切完写回设置：下次开赛还是这个视角。
func cycle_camera() -> void:
	if camera == null:
		return
	camera.cycle_view()
	LookSettings.set_value(LookSettings.Opt.VIEW, camera.view)

## 立即把机位摆到目标位姿（出生 / 重置后用）。
func snap_camera() -> void:
	if camera != null:
		camera.snap()


## 进出拍照模式：相机脱离车，自由飞行。
##
## 进模式时相机会**接住当前机位**（位置 + 朝向），所以从任何视角切过去都
## 是无缝的；退出时滑回车上的视角。驾驶输入在拍照模式里被屏蔽（那几个键
## 变成相机的移动键），同时给车一脚刹车让它停住 —— 不然车会一路滑行，
## 等玩家摆好机位车早就开走了。
func toggle_photo_mode() -> void:
	photo_mode = not photo_mode
	if camera != null:
		camera.set_photo_mode(photo_mode)
	# 拍照模式要看车，所以车身一定要露出来（引擎盖视角原本是藏着的）。
	_apply_body_visibility()
	photo_mode_changed.emit(photo_mode)
	toast.emit(I18n.t("toast.photo_on" if photo_mode else "toast.photo_off"))


## 隐藏 / 显示整个 HUD（拍照模式里要一张干净画面时用）。
##
## 只藏 HUD，别的什么都不动 —— 车还在开、相机还在飞。
## 这个状态是**整局的**：进出拍照模式都不会改它，只有再按一次键才会翻回来。
func toggle_hud() -> void:
	hud_hidden = not hud_hidden
	hud_visibility_changed.emit(hud_hidden)

## ------------------------------------------------------------------ 撞击
#
# 撞击时抖一下镜头（CameraRig.shake）。强度按接触冲量算：
# 冲量 = 质量 × 速度变化，所以同样「蹭一下」，重车抖得更狠。
#
# 只有冲量够大才抖：车身碰撞盒贴着地面蹭过去也会触发接触，
# 每次都抖的话画面会一直在晃。
const SHAKE_IMPULSE_SCALE := 14000.0
const SHAKE_MIN_STRENGTH := 0.12
const SHAKE_COOLDOWN := 0.25

## 撞到东西：抖镜头 + 撞车音效（按冲量定强度）。
func _on_body_entered(_body: Node) -> void:
	if vehicle == null:
		return
	var impulse := 0.0
	if vehicle.has_method("get_contact_impulse"):
		impulse = float(vehicle.get_contact_impulse())
	var strength := clampf(impulse / SHAKE_IMPULSE_SCALE, 0.0, 1.0)
	# 音效门槛比镜头抖动低：轻蹭不抖镜头，但也要听得见
	if strength >= SHAKE_MIN_STRENGTH * 0.5 and _crash_cd <= 0.0:
		_crash_cd = 0.22
		AudioManager.play_crash(strength)
	if camera == null or _shake_cd > 0.0 or strength < SHAKE_MIN_STRENGTH:
		return
	_shake_cd = SHAKE_COOLDOWN
	camera.shake(strength)

# ---------------------------------------------------------------- vehicle audio

## 建车辆音效：引擎循环 + 轮胎打滑循环。
##
## 两段采样在 .wav.import 里配好了循环点（idle_loop_01 / tire_skid_01，
## loop_mode=2），直接 load 就是无缝循环。音量 / 音高每帧按车辆状态更新
## （见 _update_vehicle_audio），一开始先压到 -80 dB 免得突然炸响。
func _build_audio() -> void:
	_engine_on = AudioSettings.engine_enabled()
	_vehicle_on = AudioSettings.vehicle_enabled()
	_last_gear = vehicle.current_gear

	_engine_player = AudioStreamPlayer.new()
	_engine_player.name = "EngineAudio"
	_engine_player.bus = AudioManager.SFX_BUS
	_engine_player.stream = AudioManager.engine_stream()
	_engine_player.volume_db = -80.0
	add_child(_engine_player)
	if _engine_player.stream != null:
		_engine_player.play()

	_skid_player = AudioStreamPlayer.new()
	_skid_player.name = "SkidAudio"
	_skid_player.bus = AudioManager.SFX_BUS
	_skid_player.stream = AudioManager.skid_stream()
	_skid_player.volume_db = -80.0
	add_child(_skid_player)
	if _skid_player.stream != null:
		_skid_player.play()


## 设置页里改了音频选项（引擎声开关）：立刻生效。
## 音量走 AudioManager.apply_volumes() 的总线，不在这里改。
func apply_audio_settings() -> void:
	_engine_on = AudioSettings.engine_enabled()
	_vehicle_on = AudioSettings.vehicle_enabled()
	if not _engine_on and _engine_player != null:
		_engine_vol = 0.0
		_engine_player.volume_db = -80.0
	if not _vehicle_on and _skid_player != null:
		_skid_level = 0.0
		_skid_player.volume_db = -80.0


## 每帧按车辆状态更新引擎声和轮胎声。
func _update_vehicle_audio(delta: float) -> void:
	if vehicle == null:
		return
	# --- 引擎：音高跟转速走，音量跟油门走
	if _engine_player != null:
		if _engine_on and _engine_player.stream != null:
			var max_rpm := maxf(float(vehicle.max_rpm), 1.0)
			var idle_ratio := clampf(float(vehicle.idle_rpm) / max_rpm, 0.01, 0.5)
			var rpm_ratio := clampf(vehicle.motor_rpm / max_rpm, 0.0, 1.0)
			# 把「怠速 → 红线」拉满到 0..1：怠速时音高 0.9，红线时 2.3
			var norm := clampf((rpm_ratio - idle_ratio) / maxf(1.0 - idle_ratio, 0.01), 0.0, 1.0)
			var target_pitch := lerpf(0.9, 2.3, norm)
			_engine_player.pitch_scale = lerpf(_engine_player.pitch_scale, target_pitch, clampf(delta * 8.0, 0.0, 1.0))
			var throttle := clampf(vehicle.throttle_amount, 0.0, 1.0)
			var target_lin := lerpf(0.12, 0.45, throttle)
			_engine_vol = lerpf(_engine_vol, target_lin, clampf(delta * 10.0, 0.0, 1.0))
			_engine_player.volume_db = linear_to_db(maxf(_engine_vol, 0.0001))
		else:
			_engine_vol = 0.0
			_engine_player.volume_db = -80.0

	# --- 轮胎打滑：横向滑角（slip_vector.x，弧度）和纵向滑移率（slip_vector.y）
	#     超过阈值才出声；速度太低不出（原地蹭不出胎响）。
	if _skid_player != null:
		var target_skid := 0.0
		if _vehicle_on and vehicle.speed > 2.5:
			for w in vehicle.wheel_array:
				var ww := w as Wheel
				if ww == null:
					continue
				var lat := absf(ww.slip_vector.x)
				var lon := absf(ww.slip_vector.y)
				target_skid = maxf(target_skid, clampf((lat - 0.16) / 0.30, 0.0, 1.0))
				target_skid = maxf(target_skid, clampf((lon - 0.25) / 0.50, 0.0, 1.0))
		var rate := 6.0 if target_skid > _skid_level else 3.0
		_skid_level = lerpf(_skid_level, target_skid, clampf(delta * rate, 0.0, 1.0))
		if _skid_player.stream != null:
			if _skid_level > 0.01:
				if not _skid_player.playing:
					_skid_player.play()
				_skid_player.pitch_scale = 0.9 + _skid_level * 0.35
				_skid_player.volume_db = linear_to_db(maxf(_skid_level * 0.35, 0.0001))
			else:
				_skid_player.volume_db = -80.0


## 挡位变了就播一声换挡。
func _check_gear_shift() -> void:
	if _last_gear == vehicle.current_gear:
		return
	_last_gear = vehicle.current_gear
	AudioManager.play_gear_shift()


# ---------------------------------------------------------------- runtime

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("reset") and is_active:
		reset_car()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("camera_cycle") and is_active:
		cycle_camera()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("photo_mode") and is_active:
		toggle_photo_mode()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("hud_toggle") and is_active:
		toggle_hud()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("lights") and is_active and lights != null:
		lights.toggle_headlights()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("indicator_left") and is_active and lights != null:
		lights.press_indicator(-1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("indicator_right") and is_active and lights != null:
		lights.press_indicator(1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("hazard") and is_active and lights != null:
		lights.toggle_hazard()
		get_viewport().set_input_as_handled()

func _physics_process(_delta: float) -> void:
	if not is_active or vehicle == null or not vehicle.is_ready:
		return
	var raw_throttle := Input.get_action_strength("throttle")
	var raw_brake := Input.get_action_strength("brake")
	var raw_steer := Input.get_action_strength("steer_left") - Input.get_action_strength("steer_right")
	var hand := Input.get_action_strength("handbrake")
	# 拍照模式：油门 / 刹车 / 转向 / 手刹都不再给车 —— 这几个键在拍照时是
	# **相机的移动键**（前进 / 后退 / 横移 / 上升）。
	if photo_mode:
		raw_throttle = 0.0
		raw_brake = 0.0
		raw_steer = 0.0
		hand = 0.0

	if vehicle.current_gear == -1:
		# In reverse, the brake pedal drives backwards and the throttle pedal brakes.
		vehicle.throttle_input = raw_brake
		vehicle.brake_input = raw_throttle
	else:
		vehicle.throttle_input = raw_throttle
		vehicle.brake_input = raw_brake
	if photo_mode:
		# 拍照时给一脚刹车，让车停住。
		#
		# 只「屏蔽驾驶输入」是不够的：车会一路滑行，从 100 km/h 能滑出去
		# 上百米 —— 等玩家摆好机位，车早就开走了，取景框里什么都不剩。
		# 拍照拍的是这台车，车得留在那儿。
		vehicle.throttle_input = 0.0
		vehicle.brake_input = 1.0
	vehicle.steering_input = raw_steer
	vehicle.handbrake_input = hand
	vehicle.clutch_input = clampf(hand, 0.0, 1.0)

	# 掉出世界不再自动复位 —— 只提示玩家按 R。
	#
	# 以前的兜底是「低于出生点 45 m 就瞬移回出生点」。判据看的是出生点的高度，
	# 而不是赛道本身的高低：出生点在高架或坡顶时，开进谷底 / 桥下同样会越过这条线，
	# 车在人还往前开的时候就被拽回起点。物理修好之后车真的能飞起来，
	# 这条兜底更是经常误触发，所以去掉，只留一句提示。
	if vehicle.global_position.y < spawn_point.y - 45.0:
		if not _out_of_world:
			_out_of_world = true
			toast.emit(I18n.t("toast.out_of_world", {"key": _reset_key_name()}))
	else:
		_out_of_world = false

	_check_gear_shift()

func _process(delta: float) -> void:
	# The background traffic drives on even when the player is not in the car.
	_update_traffic(delta)
	_update_vegetation_chunks(delta)
	if not is_active or vehicle == null:
		return
	# 相机自己每帧算机位（CameraRig._process），这里只管镜头抖动。
	if _shake_cd > 0.0:
		_shake_cd = maxf(0.0, _shake_cd - delta)
	if _crash_cd > 0.0:
		_crash_cd = maxf(0.0, _crash_cd - delta)
	_update_vehicle_audio(delta)
	if interior != null and vehicle != null:
		## 方向盘转角取前轮**实际**转角（含阿克曼修正），指针按车速 / 转速摆。
		var steer := 0.0
		if vehicle.front_left_wheel != null:
			steer = vehicle.front_left_wheel.rotation.y
		interior.update(steer, vehicle.speed * 3.6, vehicle.motor_rpm)
	if lights != null:
		## 刹车灯跟物理刹车踏板（倒挡时油门/刹车输入会互换，brake_input 仍是
		## 真正踩刹车那一路）；倒车灯跟真实挡位。
		lights.update(delta, vehicle.brake_input > 0.05, vehicle.current_gear == -1)

func reset_car() -> void:
	if vehicle == null:
		return
	# Teleport through the physics server. Assigning global_transform on the RigidBody3D
	# from input handling (outside the physics step) is reverted by the body's stale
	# server state on the next physics frame, which yanks the car back to its old spot
	# and launches it. Writing the body state directly keeps node and server in sync.
	var rid := vehicle.get_rid()
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM, spawn_transform)
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
	vehicle.global_transform = spawn_transform
	vehicle.linear_velocity = Vector3.ZERO
	vehicle.angular_velocity = Vector3.ZERO
	vehicle.throttle_input = 0.0
	vehicle.brake_input = 0.0
	vehicle.steering_input = 0.0
	vehicle.handbrake_input = 0.0
	vehicle.clutch_input = 0.0
	# Reset the drivetrain too: leaving it in reverse with a spinning motor would dump
	# clutch torque into the freshly zeroed wheels and launch the car after a reset.
	vehicle.current_gear = 0
	vehicle.requested_gear = 0
	vehicle.motor_rpm = vehicle.idle_rpm
	vehicle.throttle_amount = 0.0
	vehicle.brake_amount = 0.0
	vehicle.clutch_amount = 0.0
	vehicle.clutch_torque = 0.0
	vehicle.torque_output = 0.0
	vehicle.is_shifting = false
	vehicle.is_up_shifting = false
	for w in vehicle.wheel_array:
		if w != null:
			w.spin = 0.0
	# Teleporting a rigid body leaves GEVP's per-wheel history at the old position.
	# Re-seed every tracker (same as at spawn) so the first frame after the reset
	# does not compute a huge wheel velocity and launch the car.
	vehicle.previous_global_position = vehicle.global_position
	vehicle.local_velocity = Vector3.ZERO
	for w in vehicle.wheel_array:
		if w != null:
			w.previous_global_position = w.global_position
			w.previous_velocity = Vector3.ZERO
			w.local_velocity = Vector3.ZERO
			w.previous_compression = 0.0
			w.force_vector = Vector2.ZERO
			w.slip_vector = Vector2.ZERO
			w.grip_utilization = 0.0
	## 转向防滑介入的状态也要清掉 —— 不然重置后可能还处在介入里，
	## 表现为「刚重置方向盘就是沉的」。
	vehicle._spin_assist_active = false
	vehicle.reset_physics_interpolation()
	# 换挡 / 打滑 / 撞车音效的状态也跟着重置（不然重置瞬间会多响一声换挡）
	_last_gear = vehicle.current_gear
	_skid_level = 0.0
	_crash_cd = 0.0
	if lights != null:
		lights.reset_indicators()
	snap_camera()
	toast.emit(I18n.t("toast.reset"))

## 「回到出发点」那个键当前叫什么 —— 键位可以改，提示里不能写死 R。
## 取那个动作的第一个键；一个键都没绑就显示 <unbound> 里的占位。
func _reset_key_name() -> String:
	var codes: Array = KeyBindings.current("reset")
	if codes.is_empty():
		return "-"
	return KeyBindings.key_name(int(codes[0]))


func gear_text() -> String:
	if vehicle == null:
		return "N"
	var g := vehicle.current_gear
	if g < 0:
		return "R"
	if g == 0:
		return "N"
	return str(g)

func hud_state() -> Dictionary:
	var kmh := 0.0
	var gear := "N"
	var car_x := 0.0
	var car_z := 0.0
	var car_yaw := 0.0
	if vehicle != null:
		kmh = vehicle.speed * 3.6
		gear = gear_text()
		var pos := vehicle.global_position
		car_x = pos.x
		car_z = pos.z
		car_yaw = Minimap.yaw_of(vehicle.global_transform.basis)
	return {
		"speed_kmh": kmh,
		"gear": gear,
		"car_x": car_x,
		"car_z": car_z,
		"car_yaw": car_yaw,
	}
