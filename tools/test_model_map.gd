extends SceneTree
## 模型地图门禁（assets/maps/<id>/）：模型能加载、碰撞在、出生点在路上、检查点齐全。
##
## 为什么要有这个门禁：模型地图接入出错**全是静默的** ——
## glb 没导入、COL_* 改了名、route.json 轴向反了、碰撞体忘了进 Road 组，
## 程序一个错都不报：车只是掉进虚空、生成在地底下，或者轮胎抓地力悄悄变成草地。
##
## 判据：
##   1) MapAsset.has_model()，glb 能 load 成 PackedScene
##   2) route.json 自洽：长度 / 闭合 / 检查点都在中心线上 / 起跑点与朝向对得上切线
##   3) session.build() 成功；COL_* 全部隐藏，并且都变成了 CollisionShape3D
##   4) RoadBody 的第一个组是 Road（GEVP 读 get_groups()[0] 决定抓地力），
##      其余碰撞体（COL_Shoulder / COL_Barrier / COL_Terrain）在 Grass 组
##   5) 出生点落在路面碰撞体上（向下的射线打在 RoadBody 上，高度就是中心线高度）
##   6) 轮子落地（contact >= 3）
##   7) 通用标记门：起终点门（index 0）+ 每个 route.json 检查点各一道门，位置在路面上
##   8) 小地图链条够密（> 200 点）
##
## 跑法: godot --headless --fixed-fps 60 --path . --script res://tools/test_model_map.gd -- [map_id]

const ROAD_HALF := 6.0

var failed := 0
var _center: Array = []


func _log(msg: String) -> void:
	print("[MAP] " + msg)


func _mesh_world_points(mi: MeshInstance3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	if mi.mesh == null:
		return out
	for s in mi.mesh.get_surface_count():
		var arr := mi.mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for v in verts:
			out.append(mi.global_transform * v)
	return out


func _initialize() -> void:
	_run()


func _check(cond: bool, msg: String) -> void:
	if cond:
		_log("ok: " + msg)
	else:
		failed += 1
		_log("FAIL: " + msg)


func _run() -> void:
	await process_frame
	KeyBindings.register_all()
	var args := OS.get_cmdline_user_args()
	var map_id := "atoll" if args.size() < 1 else str(args[0])
	_log("=== model map: %s ===" % map_id)

	# --- 1) the files
	_check(MapAsset.has_model(map_id), "%s: MapAsset sees the map model" % map_id)
	var glb := MapAsset.model_path(map_id)
	_check(ResourceLoader.exists(glb), "%s: %s is imported" % [map_id, glb.get_file()])
	var packed: PackedScene = load(glb) as PackedScene if ResourceLoader.exists(glb) else null
	_check(packed != null, "%s: the glb loads as a PackedScene" % map_id)
	if packed == null:
		_finish()
		return

	# --- 2) the route data
	var route := MapAsset.route(map_id)
	_check(not route.is_empty(), "%s: route.json parses" % map_id)
	var length := float(route.get("length_m", 0.0))
	_check(length > 100.0, "%s: route is %.0f m long" % [map_id, length])
	# 两种路线拓扑：闭环赛道（closed=true）或点到点开放赛道（closed=false + finish）
	var closed := bool(route.get("closed", false))
	if closed:
		_check(true, "%s: route is a closed circuit" % map_id)
	else:
		var fin_ref: Dictionary = route.get("finish", {})
		_check(fin_ref.has("x") and fin_ref.has("z") and float(fin_ref.get("s", 0.0)) > length - 5.0,
			"%s: route is an open stage with a finish line at s=%.1f" % [
				map_id, float(fin_ref.get("s", 0.0))])
	var cps: Array = route.get("checkpoints", [])
	var cp_specs: Array = MapAsset.checkpoint_specs(map_id)
	_check(cps.size() > 0 and cp_specs.size() == cps.size(),
		"%s: route carries %d checkpoints (MapAsset reads %d)" % [map_id, cps.size(), cp_specs.size()])
	_center = route.get("centerline", [])
	_check(_center.size() > 1000, "%s: %d centreline points" % [map_id, _center.size()])
	if _center.size() < 2:
		_finish()
		return
	var first := _pt(_center[0])
	var last := _pt(_center[_center.size() - 1])
	if closed:
		_check(first.distance_to(last) < 4.0, "%s: the centreline closes on itself (%.2f m gap)" % [
			map_id, first.distance_to(last)])
	else:
		_check(first.distance_to(last) > 100.0,
			"%s: the centreline is an open stage (start to finish %.0f m apart)" % [
				map_id, first.distance_to(last)])

	var st: Dictionary = route.get("start", {})
	var sp := Vector3(float(st.get("x", 0.0)), float(st.get("y", 0.0)), float(st.get("z", 0.0)))
	_check(_dist_to_centerline(sp) < 0.5, "%s: the start line sits on the centreline (%.2f m off)" % [
		map_id, _dist_to_centerline(sp)])
	var want_yaw := atan2(-float(st.get("tx", 0.0)), -float(st.get("tz", 1.0)))
	_check(absf(angle_difference(float(st.get("yaw", 0.0)), want_yaw)) < 0.01,
		"%s: start yaw follows the tangent" % map_id)
	# 起终点是通用标记点（第 0 道门）：MapAsset 把它和检查点统一成同一形状
	var start_spec: Dictionary = MapAsset.start_spec(map_id)
	_check(String(start_spec.get("kind", "")) == "start" and int(start_spec.get("index", -1)) == 0
		and (start_spec.get("position", Vector3.ZERO) as Vector3).distance_to(sp) < 0.05
		and (start_spec.get("forward", Vector3.ZERO) as Vector3).dot(
			Vector3(float(st.get("tx", 0.0)), 0.0, float(st.get("tz", 1.0))).normalized()) > 0.99,
		"%s: MapAsset.start_spec gives the generic start/finish marker" % map_id)
	# 发车位（可选 spawn）：车实际生成的格位在起点线后方、中心线上；没有该字段就退回起点线
	var spw: Dictionary = route.get("spawn", st)
	var spawn_pt := Vector3(float(spw.get("x", 0.0)), float(spw.get("y", 0.0)), float(spw.get("z", 0.0)))
	_check(_dist_to_centerline(spawn_pt) < 1.0,
		"%s: the spawn point sits on the centreline (%.2f m off)" % [map_id, _dist_to_centerline(spawn_pt)])
	var spawn_spec: Dictionary = MapAsset.spawn_spec(map_id)
	_check((spawn_spec.get("position", Vector3.ZERO) as Vector3).distance_to(spawn_pt) < 0.05
		and (spawn_spec.get("forward", Vector3.ZERO) as Vector3).dot(
			Vector3(float(spw.get("tx", 0.0)), 0.0, float(spw.get("tz", 1.0))).normalized()) > 0.99,
		"%s: MapAsset.spawn_spec gives the grid slot (behind the line)" % map_id)
	if route.has("spawn"):
		var spawn_back := float(start_spec.get("s", 0.0)) - float(spw.get("s", 0.0))
		if closed:
			spawn_back = fposmod(spawn_back, float(route.get("length_m", 1.0)))
		_check(spawn_back > 1.0 and spawn_back < 60.0,
			"%s: the spawn slot is %.1f m behind the start line" % [map_id, spawn_back])
	var bad_cp := 0
	var worst_cp := 0.0
	for raw in cps:
		var cp: Dictionary = raw
		var d := _dist_to_centerline(Vector3(float(cp.get("x", 0.0)), float(cp.get("y", 0.0)), float(cp.get("z", 0.0))))
		worst_cp = maxf(worst_cp, d)
		if d > 1.5:
			bad_cp += 1
	_check(bad_cp == 0, "%s: every checkpoint sits on the centreline (worst %.2f m off)" % [
		map_id, worst_cp])

	# --- 3) the session: the model goes into the game
	var sess := RaceSession.new()
	sess.name = "MapGateSession"
	# 固定骰子（不下雨）：默认天气这一局保持干爽 —— 每档天气都有下雨概率了，
	# 不固定的话默认天气也有小概率下雨，这里的「默认晴天」断言会随机翻脸。
	# 下雨的路径在下面天气探针（roll=0）+ 雨档探针（wet_probe）里确定性验证。
	sess.rain_roll = 1.0
	get_root().add_child(sess)
	await process_frame
	var ok: bool = await sess.build(map_id, "gt1")
	_check(ok, "%s: the session builds" % map_id)
	if not ok:
		sess.queue_free()
		_finish()
		return

	var model := sess.get_node_or_null("MapModel")
	_check(model != null, "%s: MapModel is in the session" % map_id)
	var meshes: Array = RaceSession._mesh_instances(model) if model != null else []
	_check(meshes.size() > 100, "%s: the model brings its geometry (%d mesh nodes)" % [map_id, meshes.size()])
	var col_nodes: Array = []
	var visible_cols: Array = []
	for n in meshes:
		var mi := n as MeshInstance3D
		if String(mi.name).begins_with("COL_"):
			col_nodes.append(String(mi.name))
			if mi.visible:
				visible_cols.append(String(mi.name))
	_check(col_nodes.size() == 4, "%s: 4 COL_* meshes in the model (%s)" % [map_id, str(col_nodes)])
	_check(visible_cols.is_empty(), "%s: every COL_* mesh is hidden (%s)" % [map_id, str(visible_cols)])

	# --- 3b) 材质（MapMaterials）：贴图 / shader 没挂上是静默的 —— 画面只是退回纯色
	var mats := {}  ## 材质名 → 材质（StandardMaterial3D 或 ShaderMaterial）
	for n in meshes:
		var mi := n as MeshInstance3D
		if mi.mesh == null or String(mi.name).begins_with("COL_"):
			continue
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s)
			if m != null and not String(m.resource_name).is_empty():
				mats[String(m.resource_name)] = m
	var vcol_left: Array = []
	for mat_name in mats:
		var m := mats[mat_name] as StandardMaterial3D
		if m != null and m.vertex_color_use_as_albedo:
			vcol_left.append(mat_name)
	_check(vcol_left.is_empty(),
		"%s: no material multiplies the data-channel vertex colours into albedo (%s)" % [map_id, str(vcol_left)])
	var missing_tex: Array = []
	for mat_name in MapMaterials.MATERIALS:
		if not mats.has(mat_name):
			continue  # 地形三层合成 ShaderMaterial，不在这里查
		if MapMaterials.FOLIAGE.has(mat_name):
			continue  # 植被材质走 foliage shader（Palm_Trunk 用树干贴图，见下）
		if MapMaterials.WALL.has(mat_name):
			continue  # 混凝土外墙走 city_wall shader（贴图见下门禁）
		var m := mats[mat_name] as StandardMaterial3D
		if m == null or m.albedo_texture == null or m.normal_texture == null or m.roughness_texture == null:
			missing_tex.append(mat_name)
	_check(missing_tex.is_empty(),
		"%s: every textured material has albedo/normal/roughness (%s)" % [map_id, str(missing_tex)])
	# 地形混合材质：atoll 的 Terrain_Blend（沙 / 土 / 礁石 + 焦散噪声）或 alpine 的
	# Terrain_Alpine（草甸 / 裸岩 / 积雪）—— 模型里有哪套就验哪套，三层贴图缺一张都不行
	var terrain_families := [
		{"mat": "Terrain_Blend", "prefixes": ["sand", "soil", "reef"], "extra": ["caustic_noise"]},
		{"mat": "Terrain_Alpine", "prefixes": ["grass", "rock", "snow"], "extra": []},
		# 悬崖海岸图（cliff）：第三层干草接在 terrain_alpine 的 snow_* 槽上
		{"mat": "Terrain_Cliff", "prefixes": ["grass", "rock", "snow"], "extra": []},
		# 东京城市图（tokyo）：三层同样接在 terrain_alpine 的槽上
		# （grass = 人行道 / rock = 街道沥青 / snow = 公园）
		{"mat": "Terrain_City", "prefixes": ["grass", "rock", "snow"], "extra": []},
	]
	var terrain_ok := false
	var terrain_bad: Array = []
	for fam in terrain_families:
		var tm := mats.get(fam["mat"]) as ShaderMaterial
		if tm == null:
			continue
		if tm.shader == null:
			terrain_bad.append("%s:no-shader" % fam["mat"])
			continue
		for prefix in fam["prefixes"]:
			for suffix in ["albedo", "normal", "orm"]:
				if tm.get_shader_parameter("%s_%s" % [prefix, suffix]) == null:
					terrain_bad.append("%s:%s_%s" % [fam["mat"], prefix, suffix])
		for extra in fam["extra"]:
			if tm.get_shader_parameter(extra) == null:
				terrain_bad.append("%s:%s" % [fam["mat"], extra])
		terrain_ok = true
	_check(terrain_ok and terrain_bad.is_empty(),
		"%s: the terrain blend shader has its textures (3 layers) (%s)" % [map_id, str(terrain_bad)])
	var water_bad: Array = []
	for mat_name in MapMaterials.WATER:
		if not mats.has(mat_name):
			continue  # 无水面地图（alpine）没有水面材质
		var wm := mats.get(mat_name) as ShaderMaterial
		if wm == null or wm.shader == null or wm.get_shader_parameter("wave_normal_a") == null \
				or wm.get_shader_parameter("foam_noise") == null:
			water_bad.append(mat_name)
	_check(water_bad.is_empty(),
		"%s: every water material runs the water shader with its noise textures (%s)" % [
			map_id, str(water_bad)])
	# 地图级水面参数覆盖（TRACKS[<id>]["water"]）：材质名 / 键名必须有效，且真的落到 shader 参数上
	# —— 材质名写错 / 键名拼错都是静默无效，换天空的新地图会以为改了水色其实没改
	var w_ov_bad: Array = []
	var w_ov: Dictionary = CarSpecs.TRACKS.get(map_id, {}).get("water", {})
	for om in w_ov:
		var ov: Dictionary = w_ov[om]
		if not MapMaterials.WATER.has(om):
			w_ov_bad.append("%s (not a WATER material)" % om)
			continue
		var wmat := mats.get(om) as ShaderMaterial
		for key in ov:
			if not MapMaterials.WATER_DEFAULTS.has(key):
				w_ov_bad.append("%s.%s (unknown key)" % [om, key])
				continue
			if wmat == null:
				continue
			var uni := String(MapMaterials.WATER_UNIFORMS.get(key, key))
			var want = MapMaterials.water_value(key, ov[key])
			var got = wmat.get_shader_parameter(uni)
			var ok_val := false
			if typeof(want) == TYPE_VECTOR3:
				ok_val = got is Vector3 and (got as Vector3).distance_to(want as Vector3) < 0.002
			else:
				ok_val = got != null and absf(float(got) - float(want)) < 0.0005
			if not ok_val:
				w_ov_bad.append("%s.%s (got %s, want %s)" % [om, key, str(got), str(want)])
	_check(w_ov_bad.is_empty(),
		"%s: every TRACKS water override reaches the water shader (%s)" % [map_id, str(w_ov_bad)])
	# 地图级海鸥群配置（TRACKS[<id>]["birds"]，可选）：键名 / 长度写错 = 静默没鸟或全堆在一处
	var birds_cfg: Dictionary = CarSpecs.TRACKS.get(map_id, {}).get("birds", {})
	var bird_bad: Array = []
	if not birds_cfg.is_empty():
		for bk in birds_cfg:
			if not CarSpecs.BIRD_KEYS.has(bk):
				bird_bad.append("%s (unknown key)" % bk)
		var b_groups := int(birds_cfg.get("groups", 0))
		if b_groups <= 0:
			bird_bad.append("groups must be > 0")
		for arr_key in ["lateral", "altitude"]:
			var arr: Array = birds_cfg.get(arr_key, [])
			if arr.size() != b_groups:
				bird_bad.append("%s size %d != groups %d" % [arr_key, arr.size(), b_groups])
		var smp: Array = birds_cfg.get("sample", [])
		if not smp.is_empty():
			if smp.size() != b_groups:
				bird_bad.append("sample size %d != groups %d" % [smp.size(), b_groups])
			else:
				for i in smp.size():
					var fv := float(smp[i])
					if fv < 0.0 or fv > 1.0 or (i > 0 and fv <= float(smp[i - 1])):
						bird_bad.append("sample must increase in 0..1")
						break
	_check(bird_bad.is_empty(),
		"%s: the TRACKS birds config is valid (%s)" % [map_id, str(bird_bad)])
	# 天气预设（WEATHERS + TRACKS[<id>]["weathers"]）：键名 / 材质名写错都是静默无效，
	# 换天气会「看起来改了其实没改」—— 表本身和每档合并结果都在这里验一遍
	var wl: Array = CarSpecs.weathers_of(map_id)
	var w_bad: Array = []
	var seen_w := {}
	for wid in wl:
		if seen_w.has(wid):
			w_bad.append("%s (duplicate)" % wid)
		seen_w[wid] = true
		if not CarSpecs.WEATHERS.has(wid):
			w_bad.append("%s (not in WEATHERS)" % wid)
			continue
		var wdef: Dictionary = CarSpecs.WEATHERS[wid]
		for key in wdef:
			if key == "display" or key == "water" or key == "icon":
				continue
			if not CarSpecs.WEATHER_ENV_KEYS.has(key):
				w_bad.append("%s.%s (unknown env key)" % [wid, key])
		if wdef.has("rain") and (float(wdef["rain"]) < 0.0 or float(wdef["rain"]) > 1.0):
			w_bad.append("%s.rain (out of 0..1: %s)" % [wid, str(wdef["rain"])])
		if wdef.has("rain_chance") and (float(wdef["rain_chance"]) < 0.0
				or float(wdef["rain_chance"]) > 1.0):
			w_bad.append("%s.rain_chance (out of 0..1: %s)" % [wid, str(wdef["rain_chance"])])
		var icon_path := str(wdef.get("icon", ""))
		if icon_path.is_empty() or not ResourceLoader.exists(icon_path):
			w_bad.append("%s.icon (missing %s)" % [wid, icon_path])
		elif not (load(icon_path) is Texture2D):
			w_bad.append("%s.icon (not a Texture2D: %s)" % [wid, icon_path])
		var ww = wdef.get("water", {})
		if ww is Dictionary:
			for om in ww:
				if not MapMaterials.WATER.has(om):
					w_bad.append("%s.water.%s (not a WATER material)" % [wid, om])
					continue
				for wk in (ww[om] as Dictionary):
					if not MapMaterials.WATER_DEFAULTS.has(wk):
						w_bad.append("%s.water.%s.%s (unknown key)" % [wid, om, wk])
	# 地图级按天气覆盖（TRACKS[<id>]["weather_over"]）：档名必须是这张图可选的天气，
	# 键名同样只认 WEATHER_ENV_KEYS —— 写错就是静默不生效
	var w_over: Variant = CarSpecs.TRACKS.get(map_id, {}).get("weather_over", {})
	if w_over is Dictionary:
		for oid in (w_over as Dictionary):
			if not wl.has(oid):
				w_bad.append("weather_over.%s (not a selectable weather)" % str(oid))
			var ov: Variant = (w_over as Dictionary)[oid]
			if not (ov is Dictionary):
				w_bad.append("weather_over.%s (not a Dictionary)" % str(oid))
				continue
			for key in (ov as Dictionary):
				if not CarSpecs.WEATHER_ENV_KEYS.has(key):
					w_bad.append("weather_over.%s.%s (unknown env key)" % [str(oid), str(key)])
	_check(w_bad.is_empty(),
		"%s: every weather preset uses valid env / water keys (%s)" % [map_id, str(w_bad)])
	# 窗户发光系数：天气表里写了的必须在 0..1（0 = 白天不发光，1 = 夜），
	# 且合并后默认天气确实落到 0..1 的 window_glow 上
	var wg_bad: Array = []
	for wid in CarSpecs.WEATHERS:
		var wg_v = (CarSpecs.WEATHERS[wid] as Dictionary).get("window_glow", null)
		if wg_v != null and (float(wg_v) < 0.0 or float(wg_v) > 1.0):
			wg_bad.append("%s.window_glow (out of 0..1: %s)" % [wid, str(wg_v)])
	var wg_def = CarSpecs.weather_env(map_id, CarSpecs.default_weather(map_id)).get("window_glow", null)
	if wg_def == null or float(wg_def) < 0.0 or float(wg_def) > 1.0:
		wg_bad.append("default weather window_glow=%s" % str(wg_def))
	_check(wg_bad.is_empty(),
		"%s: every weather has a window_glow in 0..1 (default %s) (%s)" % [
			map_id, str(wg_def), str(wg_bad)])
	# 每档天气都要配下雨概率（旧行为「只有阴天会下雨、其余天气写死 0」在这里被挡掉）
	var rc_bad: Array = []
	for wid in CarSpecs.WEATHERS:
		var wd: Dictionary = CarSpecs.WEATHERS[wid]
		var rc_v = wd.get("rain_chance", null)
		var ri_v := float(wd.get("rain", 0.0))
		if rc_v == null or not (rc_v is float or rc_v is int):
			rc_bad.append("%s (missing rain_chance)" % wid)
		elif float(rc_v) < 0.0 or float(rc_v) > 1.0:
			rc_bad.append("%s.rain_chance=%s (out of 0..1)" % [wid, str(rc_v)])
		elif float(rc_v) > 0.0 and (ri_v <= 0.0 or ri_v > 1.0):
			rc_bad.append("%s (chance=%s but rain=%s)" % [wid, str(rc_v), str(ri_v)])
		elif ri_v < 0.0 or ri_v > 1.0:
			rc_bad.append("%s.rain=%s (out of 0..1)" % [wid, str(ri_v)])
	_check(rc_bad.is_empty(),
		"%s: every weather preset has a valid rain_chance / rain intensity (%s)" % [
			map_id, str(rc_bad)])
	var w_default := String(CarSpecs.TRACKS.get(map_id, {}).get("weather", ""))
	_check(not wl.is_empty() and wl.has(w_default) and CarSpecs.default_weather(map_id) == w_default,
		"%s: the map's default weather is one of its selectable weathers ('%s' in %s)" % [
			map_id, w_default, str(wl)])
	# 合并规则：天气 water 按材质 / 键叠在地图 water 上（只改点名的键，其余沿用地图 / 默认）
	var w_merge_ok := true
	for wid in wl:
		if not CarSpecs.WEATHERS.has(wid):
			continue
		var base_w: Dictionary = CarSpecs.TRACKS.get(map_id, {}).get("water", {})
		var merged := CarSpecs.weather_water(map_id, wid)
		var wdef2: Dictionary = CarSpecs.WEATHERS[wid]
		for om in merged:
			for key in (merged[om] as Dictionary):
				var want_v = (wdef2.get("water", {}).get(om, {}) as Dictionary).get(key,
					(base_w.get(om, {}) as Dictionary).get(key))
				if want_v == null or merged[om][key] != want_v:
					w_merge_ok = false
	_check(w_merge_ok,
		"%s: weather water overrides merge over the map's own water overrides" % map_id)
	# 下雨概率掷骰（CarSpecs.roll_rain）：roll=0 必中（雨强 = 该档 rain）、roll=1 必不中；
	# chance=0 的档永远不下。水面涟漪由 MapMaterials.apply 按实际雨强写（在 wet_probe 里验）。
	var roll_bad: Array = []
	for wid in CarSpecs.WEATHERS:
		var ri := CarSpecs.rain_intensity_of(wid)
		var ch := CarSpecs.rain_chance_of(wid)
		if ch > 0.0 and ri > 0.0:
			if absf(CarSpecs.roll_rain(wid, 0.0) - ri) > 0.0001:
				roll_bad.append("%s roll=0 -> %s (want %s)" % [
					wid, str(CarSpecs.roll_rain(wid, 0.0)), str(ri)])
			if CarSpecs.roll_rain(wid, 1.0) != 0.0:
				roll_bad.append("%s roll=1 -> %s (want 0)" % [
					wid, str(CarSpecs.roll_rain(wid, 1.0))])
			# 概率是「门槛」：刚好低于概率的下雨、刚好等于概率的（roll == chance）不下
			if CarSpecs.roll_rain(wid, maxf(ch - 0.0001, 0.0)) <= 0.0:
				roll_bad.append("%s roll just below chance -> dry" % wid)
			if CarSpecs.roll_rain(wid, ch) != 0.0:
				roll_bad.append("%s roll == chance -> %s (want 0)" % [
					wid, str(CarSpecs.roll_rain(wid, ch))])
		elif CarSpecs.roll_rain(wid, 0.0) != 0.0:
			roll_bad.append("%s should never rain" % wid)
	_check(roll_bad.is_empty(),
		"%s: the rain roll maps [0, chance) to rain and the rest to dry (%s)" % [
			map_id, str(roll_bad)])
	# 空 / 未知天气 id 收束成地图默认天气（选图页与 session 共用这条规则）
	_check(CarSpecs.resolve_weather(map_id, "") == CarSpecs.default_weather(map_id)
		and CarSpecs.resolve_weather(map_id, "bogus") == CarSpecs.default_weather(map_id),
		"%s: an empty / unknown weather id falls back to the map default" % map_id)
	# 不存储：天气选择不落盘（settings 里不该出现天气字段）
	var cfg_path := "user://settings.cfg"
	if FileAccess.file_exists(cfg_path):
		var cfg_txt := FileAccess.get_file_as_string(cfg_path)
		_check(not cfg_txt.contains("weather"), "%s: the weather choice is not persisted to settings" % map_id)
	# 覆盖路径自检（不管这张图有没有配 override）：部分覆盖只改点名的键，其余沿用默认
	var w_def := MapMaterials.water_uniforms("Water_Lagoon")
	var w_one := MapMaterials.water_uniforms("Water_Lagoon", {
		"sky_horizon": Color(1.0, 0.5, 0.2), "shallow": Color(1.0, 0.0, 0.0),
	})
	_check(w_def.get("sky_horizon") != w_one.get("sky_horizon")
		and w_def.get("shallow_color") != w_one.get("shallow_color")
		and w_def.get("deep_color") == w_one.get("deep_color"),
		"%s: a partial water override changes only the keys it names" % map_id)
	var foliage_bad: Array = []
	for mat_name in MapMaterials.FOLIAGE:
		if not mats.has(mat_name):
			continue  # 只验这张地图里真的有的植被（atoll 棕榈 / alpine 针叶树）
		var fm := mats.get(mat_name) as ShaderMaterial
		if fm == null or fm.shader == null or fm.get_shader_parameter("detail_noise") == null \
				or fm.get_shader_parameter("sway_amp") == null \
				or fm.get_shader_parameter("cut_shape") == null:
			foliage_bad.append(mat_name)
			continue
		# 树干走三平面树皮贴图：三张图都得挂上
		if MapMaterials.FOLIAGE[mat_name].has("mat"):
			for key in ["albedo_tex", "normal_tex", "orm_tex"]:
				if fm.get_shader_parameter(key) == null:
					foliage_bad.append(mat_name + ":" + key)
		# 叶材质（带 cut）必须拿到叶片级细节参数（叶脉 / 枯边 / 色相抖动），
		# 漏传不会报错只是画面悄悄退回平色
		if float(MapMaterials.FOLIAGE[mat_name].get("cut", 0)) > 0.0:
			for key in ["vein_amount", "dry_amount", "hue_jitter"]:
				if fm.get_shader_parameter(key) == null:
					foliage_bad.append(mat_name + ":" + key)
	_check(foliage_bad.is_empty(),
		"%s: every foliage material runs the foliage shader (sway + noise + bark + cutout) (%s)" % [
			map_id, str(foliage_bad)])
	# alpha 轮廓（foliage shader 按 UV 裁叶片剪影）：带 cut 的叶材质所在的网格必须有 UV，
	# 少了 UV（全 0）整片叶子会被裁光 —— 这是静默掉叶子的坑
	var cut_no_uv: Array = []
	for n in meshes:
		var cmi := n as MeshInstance3D
		if cmi.mesh == null or String(cmi.name).begins_with("COL_"):
			continue
		for s in cmi.mesh.get_surface_count():
			var cm := cmi.mesh.surface_get_material(s)
			if cm == null:
				continue
			var cm_name := String(cm.resource_name)
			if not MapMaterials.FOLIAGE.has(cm_name):
				continue
			if float(MapMaterials.FOLIAGE[cm_name].get("cut", 0)) <= 0.0:
				continue
			if (cmi.mesh.surface_get_format(s) & Mesh.ARRAY_FORMAT_TEX_UV) == 0:
				cut_no_uv.append(String(cmi.name) + ":" + cm_name)
	_check(cut_no_uv.is_empty(),
		"%s: every leaf-card mesh carries UVs for the alpha cutout (%s)" % [
			map_id, str(cut_no_uv)])
	var noise_bad: Array = []
	for mat_name in MapMaterials.NOISE:
		if not mats.has(mat_name):
			continue  # 只验这张地图里真的用到的噪声材质
		var nm := mats.get(mat_name) as StandardMaterial3D
		if nm == null or nm.roughness_texture == null or nm.normal_texture == null \
				or not nm.uv1_world_triplanar:
			noise_bad.append(mat_name)
	_check(noise_bad.is_empty(),
		"%s: every noise material has its roughness + normal noise (triplanar) (%s)" % [
			map_id, str(noise_bad)])
	# 珊瑚 / 贝壳程序化图案（coral.gdshader）：材质得挂 shader + 花纹 / 虹彩参数——
	# 漏传不会报错，只是花纹悄悄消失或是整块死色
	var coral_bad: Array = []
	for mat_name in MapMaterials.CORAL:
		if not mats.has(mat_name):
			continue
		var cm := mats.get(mat_name) as ShaderMaterial
		if cm == null or cm.shader == null or cm.get_shader_parameter("base_color") == null \
				or cm.get_shader_parameter("pattern") == null:
			coral_bad.append(mat_name)
			continue
		var cspec: Dictionary = MapMaterials.CORAL[mat_name]
		if int(cspec.get("pattern", 0)) == 3 \
				and float(cm.get_shader_parameter("iridescence")) <= 0.0:
			coral_bad.append(mat_name + ":iridescence")
		if int(cspec.get("pattern", 0)) != 3 \
				and float(cm.get_shader_parameter("groove_depth")) <= 0.0:
			coral_bad.append(mat_name + ":groove_depth")
	_check(coral_bad.is_empty(),
		"%s: every coral / nacre material runs the coral pattern shader (%s)" % [
			map_id, str(coral_bad)])
	# 建筑窗户程序化材质（building_window.gdshader）：材质得挂 shader + 色 / 能量 / 天气发光，
	# `glow` 要等于默认天气的 window_glow（漏传就是夜景 / 白天一个样，静默失效）；
	# 用窗户材质的网格必须带 COLOR（seed / style / v01）和 UV（u、窗高），
	# 缺一个 shader 就退回无数据分支（虚拟窗格），画面对着但数据链条已断
	var win_bad: Array = []
	var has_win := false
	for mat_name in MapMaterials.WINDOW:
		if not mats.has(mat_name):
			continue
		has_win = true
		var wm := mats.get(mat_name) as ShaderMaterial
		if wm == null or wm.shader == null \
				or wm.get_shader_parameter("glass_color") == null \
				or wm.get_shader_parameter("lit_color") == null \
				or wm.get_shader_parameter("energy") == null \
				or wm.get_shader_parameter("glow") == null:
			win_bad.append(mat_name)
			continue
		if absf(float(wm.get_shader_parameter("glow")) - float(wg_def)) > 0.001:
			win_bad.append("%s:glow=%s (want %s)" % [
				mat_name, str(wm.get_shader_parameter("glow")), str(wg_def)])
	_check(win_bad.is_empty(),
		"%s: every window material runs the window shader with the weather glow (%s)" % [
			map_id, str(win_bad)])
	# 混凝土外墙夜间 shader（city_wall.gdshader）：贴图三件套得挂上、`glow` 要等于默认
	# 天气的 window_glow、`night_dim` 要落在 NIGHT_DIM 表里（漏了就是白天被压暗 / 夜里没压）
	var wall_bad: Array = []
	for mat_name in MapMaterials.WALL:
		if not mats.has(mat_name):
			continue
		var wsm := mats.get(mat_name) as ShaderMaterial
		if wsm == null or wsm.shader == null \
				or wsm.get_shader_parameter("wall_albedo") == null \
				or wsm.get_shader_parameter("wall_normal") == null \
				or wsm.get_shader_parameter("wall_orm") == null \
				or wsm.get_shader_parameter("night_dim") == null \
				or wsm.get_shader_parameter("glow") == null:
			wall_bad.append(mat_name)
			continue
		if absf(float(wsm.get_shader_parameter("glow")) - float(wg_def)) > 0.001:
			wall_bad.append("%s:glow=%s (want %s)" % [
				mat_name, str(wsm.get_shader_parameter("glow")), str(wg_def)])
		if absf(float(wsm.get_shader_parameter("night_dim"))
				- float(MapMaterials.NIGHT_DIM.get(mat_name, -1.0))) > 0.001:
			wall_bad.append("%s:night_dim" % mat_name)
	_check(wall_bad.is_empty(),
		"%s: every concrete wall runs the night wall shader with the weather glow (%s)" % [
			map_id, str(wall_bad)])
	var win_no_data: Array = []
	for n in meshes:
		var wmi := n as MeshInstance3D
		if wmi.mesh == null or String(wmi.name).begins_with("COL_"):
			continue
		for s in wmi.mesh.get_surface_count():
			var wmat := wmi.mesh.surface_get_material(s)
			if wmat == null or not MapMaterials.WINDOW.has(String(wmat.resource_name)):
				continue
			var wfmt: int = wmi.mesh.surface_get_format(s)
			if (wfmt & Mesh.ARRAY_FORMAT_COLOR) == 0 or (wfmt & Mesh.ARRAY_FORMAT_TEX_UV) == 0:
				win_no_data.append(String(wmi.name) + ":" + String(wmat.resource_name))
	if has_win:
		_check(win_no_data.is_empty(),
			"%s: every window mesh carries the window data channels (COLOR + UV) (%s)" % [
				map_id, str(win_no_data)])
	# 鱼群游动（reef_swim.gdshader）：材质得是泳动 shader，网格得带 COLOR（侧向轴编码）
	# 和 UV（尾重 / 相位）—— 缺任何一个，鱼会冻成标本且没有任何报错
	var swim_bad: Array = []
	var has_swim := false
	for mat_name in MapMaterials.SWIM:
		if not mats.has(mat_name):
			continue
		has_swim = true
		var sm := mats.get(mat_name) as ShaderMaterial
		if sm == null or sm.shader == null or sm.get_shader_parameter("swim_spin") == null \
				or sm.get_shader_parameter("wiggle_rate") == null:
			swim_bad.append(mat_name)
	_check(swim_bad.is_empty(),
		"%s: every fish material runs the swim shader (%s)" % [map_id, str(swim_bad)])
	var fish_nodes := 0
	var fish_no_data: Array = []
	for n in meshes:
		var fmi := n as MeshInstance3D
		if fmi.mesh == null or not String(fmi.name).begins_with("Fish_School_"):
			continue
		fish_nodes += 1
		var has_col := false
		var has_uv := true
		for s in fmi.mesh.get_surface_count():
			var fmt: int = fmi.mesh.surface_get_format(s)
			if (fmt & Mesh.ARRAY_FORMAT_COLOR) != 0:
				has_col = true
			if (fmt & Mesh.ARRAY_FORMAT_TEX_UV) == 0:
				has_uv = false
		if not has_col or not has_uv:
			fish_no_data.append(String(fmi.name))
	if has_swim:
		_check(fish_nodes >= 3 and fish_no_data.is_empty(),
			"%s: every fish school carries the swim data channels (COLOR + UV) (%d schools, bad %s)" % [
				map_id, fish_nodes, str(fish_no_data)])
	else:
		_check(fish_nodes == 0,
			"%s: a map without fish materials has no fish schools (%d)" % [map_id, fish_nodes])
	# 起跑线：路面上画的线 == 起终点门（gate 0）的真实位置，宽 12 m、厚 0.45 m；
	# 12 个发车格编号都在 —— 过线判定 / 画出来的线 / 出生格位绑在同一组数字上
	var line_mi: MeshInstance3D = null
	var slot_nums := 0
	for n in meshes:
		var lmi := n as MeshInstance3D
		if lmi.mesh == null:
			continue
		if String(lmi.name) == "Track_StartLine":
			line_mi = lmi
		elif String(lmi.name).begins_with("Track_SlotNum_"):
			slot_nums += 1
	var line_ok := false
	var line_detail := "missing Track_StartLine"
	if line_mi != null:
		var lpts := _mesh_world_points(line_mi)
		if lpts.size() >= 4:
			var cen := Vector3.ZERO
			for p in lpts:
				cen += p
			cen /= float(lpts.size())
			var gate_pos: Vector3 = start_spec.get("position", Vector3.ZERO)
			var fwd: Vector3 = start_spec.get("forward", Vector3.FORWARD)
			fwd = Vector3(fwd.x, 0.0, fwd.z).normalized()
			var left := Vector3.UP.cross(fwd).normalized()
			var lat_min := 1e9
			var lat_max := -1e9
			var fwd_min := 1e9
			var fwd_max := -1e9
			for p in lpts:
				var d := p - cen
				var a := d.dot(left)
				var b := d.dot(fwd)
				lat_min = minf(lat_min, a)
				lat_max = maxf(lat_max, a)
				fwd_min = minf(fwd_min, b)
				fwd_max = maxf(fwd_max, b)
			var cdist := cen.distance_to(gate_pos)
			var lwidth := lat_max - lat_min
			var band := fwd_max - fwd_min
			line_ok = cdist < 0.08 and absf(lwidth - 12.0) < 0.12 and absf(band - 0.45) < 0.09
			line_detail = "centre %.3f m from gate 0, width %.2f m, band %.2f m" % [cdist, lwidth, band]
	_check(line_ok, "%s: the painted start line sits on gate 0 (%s)" % [map_id, line_detail])
	_check(slot_nums == 0 or slot_nums == 12,
		"%s: painted grid slot numbers are none (trail map) or 12 (%d)" % [map_id, slot_nums])
	# 终点线判定平面 = 起跑线的真实位置（不是门架造型 / 出生点）：前进穿过 +1、反向 -1、
	# 从赛道外 20 m 绕过去不算（0）
	var sfwd_n: Vector3 = start_spec.get("forward", Vector3.FORWARD)
	sfwd_n = Vector3(sfwd_n.x, 0.0, sfwd_n.z).normalized()
	var sleft_n := Vector3.UP.cross(sfwd_n).normalized()
	var ahead_pt := sp + sfwd_n * 2.0
	var wide_pt := ahead_pt + sleft_n * 20.0
	_check(MapAsset.start_line_crossed(map_id, spawn_pt, ahead_pt) == 1
		and MapAsset.start_line_crossed(map_id, ahead_pt, spawn_pt) == -1
		and MapAsset.start_line_crossed(map_id, wide_pt, wide_pt - sfwd_n * 4.0) == 0,
		"%s: the finish-line plane follows the painted line position (+1 forward / -1 back / 0 off road)" % map_id)

	# --- 3c) 天空 / 环境：地图配了 HDRI 但没挂上会静默退回程序化渐变（画面看着正常但没反射）
	var we := sess.get_node_or_null("WorldEnvironment") as WorldEnvironment
	var env: Environment = we.environment if we != null else null
	_check(env != null and env.sky != null and env.sky.sky_material != null,
		"%s: the session builds a sky and environment" % map_id)
	_check(sess.weather_id == CarSpecs.default_weather(map_id),
		"%s: the session starts on the map's default weather (%s)" % [map_id, sess.weather_id])
	var def_env: Dictionary = CarSpecs.weather_env(map_id, CarSpecs.default_weather(map_id))
	# 雨丝遮罩 / 湿路面跟着本局掷骰结果 sess.rain 走（这一局用固定骰子让它没下雨），
	# 不再看天气表的静态 rain —— 否则默认天气没下雨也会被当成雨天
	_check(sess.rain == 0.0 and sess.get_node_or_null("RainOverlay") == null,
		"%s: a dry roll builds no rain overlay (rain=%s)" % [map_id, str(sess.rain)])
	var dry_road_m := mats.get("Track_Asphalt") as StandardMaterial3D
	_check(dry_road_m != null and not dry_road_m.clearcoat_enabled,
		"%s: dry weather leaves the road material dry (no clearcoat water film)" % map_id)
	var hdri := String(def_env.get("sky_hdri", ""))
	if not hdri.is_empty() and env != null and env.sky != null:
		# HDRI 天空走 sky_drift.gdshader（全景图 uniform `panorama` + 云层漂移）；
		# 贴图 / shader 缺失时退回 PanoramaSkyMaterial —— 两种都算绑上了
		var skym: Material = env.sky.sky_material
		var pano_bound := false
		if skym is PanoramaSkyMaterial:
			pano_bound = (skym as PanoramaSkyMaterial).panorama != null
		elif skym is ShaderMaterial:
			pano_bound = (skym as ShaderMaterial).shader != null and (skym as ShaderMaterial).get_shader_parameter("panorama") != null
		_check(pano_bound,
			"%s: the HDRI sky is bound (sky drift shader / panorama material) (%s)" % [map_id, hdri.get_file()])
		_check(env.sky.radiance_size == Sky.RADIANCE_SIZE_256,
			"%s: the sky radiance map is 256 (paint / water reflections need it)" % map_id)
	# --- 3d) 每档天气真的落到环境上：只靠静态表无法发现「weather_env 没被读」
	# （太阳 / 曝光 / 天空类型全看 env_cfg）；这里不载地图，只调 _build_environment
	var wx_env_bad: Array = []
	var wx_fp := {}
	for wid in wl:
		if not CarSpecs.WEATHERS.has(wid):
			continue
		var probe := RaceSession.new()
		probe.name = "WeatherProbe"
		probe.map_id = map_id
		probe.weather_id = wid
		probe.track = CarSpecs.TRACKS[map_id]
		probe.env_cfg = CarSpecs.weather_env(map_id, wid)
		# 固定骰子 roll = 0：这一档必掷中 → 本局雨强 = 该档 rain（会下雨的一侧）
		probe.rain = CarSpecs.roll_rain(wid, 0.0)
		get_root().add_child(probe)
		await process_frame
		probe._build_environment()
		var pwe := probe.get_node_or_null("WorldEnvironment") as WorldEnvironment
		var psun := probe.get_node_or_null("Sun") as DirectionalLight3D
		var penv: Environment = pwe.environment if pwe != null else null
		var cfg: Dictionary = probe.env_cfg
		if penv == null or penv.sky == null or penv.sky.sky_material == null:
			wx_env_bad.append("%s:no-sky" % wid)
		else:
			var want_hdri := String(cfg.get("sky_hdri", ""))
			if not want_hdri.is_empty() and ResourceLoader.exists(want_hdri):
				var psm: Material = penv.sky.sky_material
				var hdri_ok := false
				if psm is PanoramaSkyMaterial:
					hdri_ok = (psm as PanoramaSkyMaterial).panorama != null
				elif psm is ShaderMaterial:
					hdri_ok = (psm as ShaderMaterial).get_shader_parameter("panorama") != null
				if not hdri_ok:
					wx_env_bad.append("%s:hdri-not-bound" % wid)
			else:
				var grad := penv.sky.sky_material as ProceduralSkyMaterial
				if grad == null or not grad.sky_top_color.is_equal_approx(
						cfg.get("sky_top", Color(0.10, 0.35, 0.71))):
					wx_env_bad.append("%s:procedural-sky" % wid)
			if absf(penv.tonemap_exposure - float(cfg.get("exposure", 1.0))) > 0.001 \
					or absf(penv.ambient_light_energy - float(cfg.get("ambient", 1.0))) > 0.001:
				wx_env_bad.append("%s:exposure/ambient" % wid)
			var fd := float(cfg.get("fog_density", 0.0))
			if fd > 0.0 and (not penv.fog_enabled or absf(penv.fog_density - fd) > 0.00001):
				wx_env_bad.append("%s:fog" % wid)
			# 辉光阈值与遮蔽尺度（`glow_threshold` / `ssao_*`）：键名写错或漏读都是静默无效
			# （夜里窗灯不起 bloom、遮蔽半径还是车体尺度）；辉光开关只听设置项
			if absf(penv.glow_hdr_threshold - float(cfg.get("glow_threshold", 0.95))) > 0.001:
				wx_env_bad.append("%s:glow-threshold" % wid)
			if penv.glow_enabled != RenderSettings.glow_enabled():
				wx_env_bad.append("%s:glow-toggle" % wid)
			if penv.ssao_enabled and (
					absf(penv.ssao_radius - float(cfg.get("ssao_radius", 1.2))) > 0.001
					or absf(penv.ssao_intensity - float(cfg.get("ssao_intensity", 2.0))) > 0.001):
				wx_env_bad.append("%s:ssao" % wid)
			# 体积雾：开关跟设置走；开着时密度 / 颜色 / 各向异性必须来自这档天气
			var vf_on := RenderSettings.volumetric_fog_enabled()
			if penv.volumetric_fog_enabled != vf_on:
				wx_env_bad.append("%s:volumetric-fog-toggle" % wid)
			elif vf_on:
				if absf(penv.volumetric_fog_density - float(cfg.get("vfog_density", 0.006))) > 0.00001 \
						or not penv.volumetric_fog_albedo.is_equal_approx(
							cfg.get("vfog_albedo", Color(0.86, 0.92, 0.98)) as Color) \
						or absf(penv.volumetric_fog_anisotropy - float(cfg.get("vfog_anisotropy", 0.55))) > 0.001:
					wx_env_bad.append("%s:volumetric-fog" % wid)
		var want_rain := probe.rain
		var rain_fx := probe.get_node_or_null("RainOverlay")
		if want_rain > 0.0:
			var rain_mat: ShaderMaterial = null
			if rain_fx != null:
				var rr := rain_fx.get_node_or_null("RainScreen") as ColorRect
				if rr != null:
					rain_mat = rr.material as ShaderMaterial
			if rain_mat == null or rain_mat.shader == null \
					or absf(float(rain_mat.get_shader_parameter("intensity")) - want_rain) > 0.001:
				wx_env_bad.append("%s:rain-overlay" % wid)
		elif rain_fx != null:
			wx_env_bad.append("%s:unexpected-rain-overlay" % wid)
		if psun == null \
				or absf(psun.light_energy - float(cfg.get("sun_energy", 1.2))) > 0.001 \
				or not psun.rotation_degrees.is_equal_approx(cfg.get("sun_rot", Vector3(-48, -32, 0))) \
				or not psun.light_color.is_equal_approx(cfg.get("sun_color", Color(1, 0.97, 0.9))):
			wx_env_bad.append("%s:sun" % wid)
		wx_fp[str([cfg.get("sun_energy"), cfg.get("sky_hdri"), cfg.get("sky_top"),
			cfg.get("exposure"), cfg.get("fog_density")])] = true
		probe.free()
	_check(wx_env_bad.is_empty(),
		"%s: every weather preset reaches the environment / sun (%s)" % [map_id, str(wx_env_bad)])
	if wl.size() > 1:
		_check(wx_fp.size() > 1, "%s: switching weather changes the environment" % map_id)
	# 没掷中（roll = 1）时即使是原先必定下雨的阴天也必须是干的（没有 RainOverlay）
	var dry_wid := ""
	if CarSpecs.WEATHERS.has("overcast"):
		dry_wid = "overcast"
	elif not wl.is_empty():
		dry_wid = str(wl[0])
	if dry_wid != "" and CarSpecs.WEATHERS.has(dry_wid):
		var dry_probe := RaceSession.new()
		dry_probe.name = "DryProbe"
		dry_probe.map_id = map_id
		dry_probe.weather_id = dry_wid
		dry_probe.track = CarSpecs.TRACKS[map_id]
		dry_probe.env_cfg = CarSpecs.weather_env(map_id, dry_wid)
		dry_probe.rain = CarSpecs.roll_rain(dry_wid, 1.0)
		get_root().add_child(dry_probe)
		await process_frame
		dry_probe._build_environment()
		_check(dry_probe.rain == 0.0 and dry_probe.get_node_or_null("RainOverlay") == null,
			"%s: a %s weather that didn't roll rain stays dry (rain=%s)" % [
				map_id, dry_wid, str(dry_probe.rain)])
		dry_probe.free()

	# --- 4) the collision bodies
	# 海鸥群：配置声明了就该建出来且群数 × 每群只数对得上；没声明就一个都不建
	var want_birds := not birds_cfg.is_empty() and int(birds_cfg.get("groups", 0)) > 0
	if want_birds:
		var bf: BirdFlock = sess.bird_flock
		_check(bf != null and bf._birds.size() == int(birds_cfg.get("groups", 0)) * BirdFlock.PER_GROUP,
			"%s: the bird flock follows the TRACKS birds config (%s)" % [
				map_id, str(bf._birds.size()) if bf != null else "none"])
	else:
		_check(sess.bird_flock == null,
			"%s: no birds config -> no bird flock" % map_id)

	var road_body := sess.get_node_or_null("RoadBody") as StaticBody3D
	var ground_body := sess.get_node_or_null("MapGroundBody") as StaticBody3D
	_check(road_body != null and ground_body != null, "%s: the collision bodies exist" % map_id)
	if road_body != null:
		var groups := road_body.get_groups()
		_check(groups.size() > 0 and String(groups[0]) == RaceSession.ROAD_GROUP,
			"%s: RoadBody's first group is Road (tyre grip reads groups[0])" % map_id)
		var road_shapes := 0
		var road_faces := 0
		for c in road_body.get_children():
			if c is CollisionShape3D and (c as CollisionShape3D).shape is ConcavePolygonShape3D:
				road_shapes += 1
				road_faces += ((c as CollisionShape3D).shape as ConcavePolygonShape3D).get_faces().size() / 3
		_check(road_shapes == 1 and road_faces > 4000,
			"%s: RoadBody carries the road trimesh (%d shapes, %d tris)" % [map_id, road_shapes, road_faces])
	if ground_body != null:
		var groups2 := ground_body.get_groups()
		_check(groups2.size() > 0 and String(groups2[0]) == RaceSession.SCENERY_GROUP,
			"%s: the ground body is in the Grass group (%s)" % [map_id, str(groups2)])
		_check(ground_body.get_child_count() == 3,
			"%s: shoulder + barrier + terrain collision (%d shapes)" % [map_id, ground_body.get_child_count()])

	# --- 5) the spawn point rests on the road collision
	var space := sess.get_world_3d().direct_space_state
	var from := sess.spawn_point + Vector3(0.0, 3.0, 0.0)
	var to := sess.spawn_point - Vector3(0.0, 10.0, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.collision_mask = 1
	var hit: Dictionary = space.intersect_ray(q)
	_check(not hit.is_empty(), "%s: a downward ray from the spawn hits the map" % map_id)
	if not hit.is_empty():
		var hy := float((hit.position as Vector3).y)
		_check(absf(hy - sess.spawn_point.y) < 0.3,
			"%s: spawn rests on the road surface (ray %.2f, spawn %.2f)" % [map_id, hy, sess.spawn_point.y])
		_check(hit.collider == road_body, "%s: the spawn ray hits RoadBody" % map_id)
		_check(absf(hy - sess.spawn_point.y) < 0.3 and absf(hy - spawn_pt.y) < 0.3,
			"%s: road height at the spawn matches route.json (ray %.2f, spawn y=%.2f)" % [
				map_id, hy, spawn_pt.y])

	# --- 6) the wheels rest on the ground
	#
	# 起步倒计时灯契约：起点门架上 5 盏 `Sign_StartLight_01..05`（Godot 按节点名找，
	# 见 start_lights.gd）；倒计时没结束前输入被锁（racing=false），灯走完才解锁。
	_check(sess.start_lights != null and sess.start_lights.lamp_count() == 5,
		"%s: start gantry carries 5 countdown lamps (Sign_StartLight_01..05, got %d)" % [
			map_id, sess.start_lights.lamp_count() if sess.start_lights != null else -1])
	_check(not sess.racing,
		"%s: driving is locked while the start lights count down" % map_id)
	for i in 150:
		await process_frame
	var v: Vehicle = sess.vehicle
	_check(v != null and v.get_wheel_contact_count() >= 3,
		"%s: wheels rest on the road (contacts=%d)" % [map_id, v.get_wheel_contact_count() if v != null else -1])
	if v != null:
		var drift := v.global_position.distance_to(sess.spawn_point)
		_check(drift < 4.0, "%s: the car stays on its spawn while idle (%.2f m)" % [map_id, drift])
	# 倒计时走完（5 盏 × 0.8 s + 0.5 延迟 + 0.8 停顿 ≈ 4.5 s ≈ 270 帧）后开赛
	var go_frames := 0
	while not sess.racing and go_frames < 600:
		await process_frame
		go_frames += 1
	var hud: Dictionary = sess.hud_state()
	_check(sess.racing, "%s: the start countdown ends and unlocks the race (after %d frames)" % [
		map_id, go_frames])
	_check(bool(hud.get("racing", false)) and String(hud.get("countdown_text", "")) == "GO",
		"%s: HUD reports GO when the countdown ends (racing=%s text=%s)" % [
			map_id, str(hud.get("racing")), str(hud.get("countdown_text"))])

	# --- 7) the generic gates: start/finish (index 0) + one per route checkpoint
	var gate_specs: Array = MapAsset.gate_specs(map_id)
	var want_gates := 1 + cps.size()
	_check(gate_specs.size() == want_gates and String(gate_specs[0].get("kind", "")) == "start"
		and int(gate_specs[0].get("index", -1)) == 0,
		"%s: MapAsset.gate_specs = start/finish + %d checkpoints (%d gates)" % [
			map_id, cps.size(), gate_specs.size()])
	var gates := sess.get_node_or_null("Gates")
	_check(gates != null and gates.get_child_count() == want_gates,
		"%s: %d gates in the session (start/finish + %d checkpoints, got %d)" % [
			map_id, want_gates, cps.size(), gates.get_child_count() if gates != null else -1])
	if gates != null:
		var off := 0
		var start_gate: Area3D = null
		var cp_gates := 0
		for g in gates.get_children():
			var area := g as Area3D
			if area == null:
				off += 1
				continue
			var d2 := _dist_to_centerline(area.position - Vector3(0.0, 3.0, 0.0))
			if d2 > ROAD_HALF:
				off += 1
			if String(area.get_meta("gate_kind", "")) == "start":
				start_gate = area
			else:
				cp_gates += 1
		_check(off == 0, "%s: every gate stands over the road (%d off)" % [map_id, off])
		_check(cp_gates == cps.size(), "%s: one gate per route checkpoint (%d/%d)" % [
			map_id, cp_gates, cps.size()])
		var start_pos: Vector3 = start_spec.get("position", Vector3.ZERO)
		_check(start_gate != null and start_gate.name == "StartFinish"
			and int(start_gate.get_meta("gate_index", -1)) == 0
			and start_gate.global_position.distance_to(start_pos + Vector3(0.0, 3.0, 0.0)) < 0.5,
			"%s: start/finish gate sits on the route start (start line, not the grid slot)" % map_id)

	# --- 8) the minimap chain
	var chains: Array[PackedVector3Array] = MapAsset.chains(map_id)
	var pts := 0
	for c in chains:
		pts += c.size()
	_check(pts > 200, "%s: the minimap ribbon has %d points" % [map_id, pts])
	var near_spawn := false
	for c in chains:
		for p in c:
			if Vector2(p.x, p.y).distance_to(Vector2(sess.spawn_point.x, sess.spawn_point.z)) < 40.0:
				near_spawn = true
				break
	_check(near_spawn, "%s: the minimap shows road around the spawn" % map_id)
	# 缓存不能被调用方清掉：Minimap.setup 每次都先清空手里那份数组再装数据，
	# 如果 MapAsset.chains 把静态缓存直接递出去，第二次 setup 会把缓存本身清空
	# —— 重启一局后小地图和选图页路线图双双变空白，没有任何报错。
	var mine: Array[PackedVector3Array] = MapAsset.chains(map_id)
	mine.clear()
	var again: Array[PackedVector3Array] = MapAsset.chains(map_id)
	var pts2 := 0
	for c in again:
		pts2 += c.size()
	_check(pts2 == pts, "%s: clearing a fetched chain copy leaves the cache intact (%d vs %d)" % [map_id, pts2, pts])

	sess.queue_free()
	# 清掉测试里留下的节点引用，让旧的 Mesh 资源可以被释放
	model = null
	meshes = []
	line_mi = null
	for i in 3:
		await process_frame
	# --- 9) 雨天档真的落到地图材质上：再开一个雨档 session，验路面变湿 + 水面雨点涟漪
	# 参数都从天气表 / water override 推出来 —— 忘了把 rain 传进 MapMaterials.apply、
	# 或水面 override 没写，都能在这里抓到。session 用 CACHE_MODE_IGNORE 载模型，
	# 两局不会共享 Mesh / 材质，所以这里也顺带验了「换天气重开不会残留上一局的材质」。
	var rain_wid := ""
	var rain_wid_int := 0.0
	for wid in wl:
		if not CarSpecs.WEATHERS.has(wid):
			continue
		var ri := CarSpecs.rain_intensity_of(str(wid))
		if ri > rain_wid_int:
			rain_wid = str(wid)
			rain_wid_int = ri
	if rain_wid != "" and ResourceLoader.exists(glb):
		var wet_probe := RaceSession.new()
		wet_probe.name = "WetProbe"
		wet_probe.map_id = map_id
		wet_probe.weather_id = rain_wid
		wet_probe.track = CarSpecs.TRACKS[map_id]
		wet_probe.env_cfg = CarSpecs.weather_env(map_id, rain_wid)
		wet_probe.water_cfg = CarSpecs.weather_water(map_id, rain_wid)
		# 固定骰子 roll = 0：这一档必掷中 → 雨强 = 该档 rain
		wet_probe.rain = CarSpecs.roll_rain(rain_wid, 0.0)
		get_root().add_child(wet_probe)
		await process_frame
		var wet_built := false
		var wet_detail := "map build failed"
		if wet_probe._build_map_from_model(map_id):
			wet_built = true
			var wmodel := wet_probe.get_node_or_null("MapModel")
			var wmats := {}
			for n in RaceSession._mesh_instances(wmodel):
				var wmi := n as MeshInstance3D
				if wmi.mesh == null or String(wmi.name).begins_with("COL_"):
					continue
				for s in wmi.mesh.get_surface_count():
					var m2 := wmi.mesh.surface_get_material(s)
					if m2 != null and not String(m2.resource_name).is_empty():
						wmats[String(m2.resource_name)] = m2
			var dry_road := mats.get("Track_Asphalt") as StandardMaterial3D
			var wet_road := wmats.get("Track_Asphalt") as StandardMaterial3D
			# 水面雨点涟漪：只在这张地图真的带水面材质时验（atoll 有 Water_Lagoon / Water_Ocean）
			var wet_water: ShaderMaterial = null
			var wet_water_name := ""
			for wn in MapMaterials.WATER:
				if mats.has(wn):
					wet_water = wmats.get(wn) as ShaderMaterial
					wet_water_name = str(wn)
					break
			var road_wet := dry_road != null and wet_road != null and wet_road != dry_road \
				and wet_road.roughness < dry_road.roughness * 0.8 \
				and wet_road.clearcoat_enabled and wet_road.clearcoat > 0.2 \
				and wet_road.albedo_color.v < dry_road.albedo_color.v
			var rip_ok := true
			var want_rip := 0.0
			var rip_got = null
			if wet_water != null:
				want_rip = float(CarSpecs.weather_water(map_id, rain_wid).get(
					wet_water_name, {}).get("rain_ripple", clampf(wet_probe.rain, 0.0, 1.0)))
				rip_got = wet_water.get_shader_parameter("rain_ripple")
				rip_ok = want_rip > 0.0 and rip_got != null \
					and absf(float(rip_got) - want_rip) < 0.001
			wet_detail = "road rough %s, clearcoat=%s, albedo %.2f->%.2f, water_ripple=%s (want %.2f)" % [
				"%.3f->%.3f" % [dry_road.roughness if dry_road else -1.0, wet_road.roughness if wet_road else -1.0],
				str(wet_road.clearcoat_enabled if wet_road else false),
				dry_road.albedo_color.v if dry_road else -1.0,
				wet_road.albedo_color.v if wet_road else -1.0,
				("%s=%s" % [wet_water_name, str(rip_got)]) if wet_water != null else "n/a",
				want_rip]
			_check(road_wet and rip_ok,
				"%s: rainy weather (%s) wets the road%s (%s)" % [
					map_id, rain_wid, " + turns on water ripples" if wet_water != null else "", wet_detail])
		else:
			_check(false, "%s: rainy weather (%s) map build failed (%s)" % [map_id, rain_wid, wet_detail])
		wet_probe.free()
	for i in 2:
		await process_frame
	_finish()


func _pt(raw: Array) -> Vector3:
	return Vector3(float(raw[0]), float(raw[1]), float(raw[2]))


func _dist_to_centerline(p: Vector3) -> float:
	var best := INF
	var px := p.x
	var pz := p.z
	for raw in _center:
		var q: Array = raw
		var d := Vector2(float(q[0]) - px, float(q[2]) - pz).length()
		if d < best:
			best = d
	return best


func _finish() -> void:
	_log("%d failures" % failed)
	quit(1 if failed > 0 else 0)
