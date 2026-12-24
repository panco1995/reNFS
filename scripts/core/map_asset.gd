class_name MapAsset
extends RefCounted
## 模型地图（assets/maps/<id>/）的运行时读取口。
##
## 一张模型地图 = 一个目录 `assets/maps/<id>/`，里面两样运行时文件：
##   <id>.glb         整张地图的几何、材质、顶点色，以及 COL_* 碰撞网格（Godot 导入成 PackedScene）
##   <id>.route.json  路线：中心线 / 起跑点与朝向 / 检查点（Godot 轴向：x, y 上, z）
##
## 老的自研赛道（source/tracks/*.yaml → generated/）没有地图目录，路线走
## generated/tracks/<id>.json 与 generated/minimap/<id>.json。两条路都从这里出，
## 调用方（session / minimap / 选图页）不用分辨是哪一种。
##
## 为什么要有这一层：模型地图的这些数字（起跑点、检查点、小地图链条）读错了
## **不会报错** —— 车生成在地底下、小地图画反、检查点门埋进沙里，程序全都正常。
## 所以轴向换算在导出时就用 verify.py 钉子钉住，这里只负责按同一约定读。

const ROOT := "res://assets/maps"
## 小地图的取点步长（m）—— 和 tools/compile_tracks.mjs 的 MINIMAP_STEP 一致。
const MINIMAP_STEP := 4.0
const MINIMAP_TEMPLATE := "res://generated/minimap/%s.json"

static var _routes: Dictionary = {}
static var _chains: Dictionary = {}


static func dir_of(map_id: String) -> String:
	return "%s/%s" % [ROOT, map_id]


static func model_path(map_id: String) -> String:
	return "%s/%s.glb" % [dir_of(map_id), map_id]


static func route_path(map_id: String) -> String:
	return "%s/%s.route.json" % [dir_of(map_id), map_id]


## 这张地图是不是模型地图（有 route.json 且有导入好的 glb）。
static func has_model(map_id: String) -> bool:
	return FileAccess.file_exists(route_path(map_id)) and ResourceLoader.exists(model_path(map_id))


## route.json 的原始字典（缓存）。没有就返回空字典。
static func route(map_id: String) -> Dictionary:
	if _routes.has(map_id):
		return _routes[map_id]
	var out: Dictionary = {}
	var path := route_path(map_id)
	if FileAccess.file_exists(path):
		var f := FileAccess.open(path, FileAccess.READ)
		if f != null:
			var parsed = JSON.parse_string(f.get_as_text())
			f.close()
			if typeof(parsed) == TYPE_DICTIONARY:
				out = parsed
	_routes[map_id] = out
	return out


## 起跑点与朝向：{ "point": Vector3, "yaw": float }。
##
## 模型地图读 route.json；自研赛道读 TrackData（它知道起跑线在哪）；两边都没有时
## 才退回 CarSpecs 里的 game_spawn / game_yaw（只是兜底，不是真实起跑点）。
static func start(map_id: String) -> Dictionary:
	var r := route(map_id)
	if not r.is_empty():
		var st: Dictionary = r.get("start", {})
		return {
			"point": Vector3(float(st.get("x", 0.0)), float(st.get("y", 0.0)), float(st.get("z", 0.0))),
			"yaw": float(st.get("yaw", 0.0)),
		}
	var td := TrackData.load(map_id)
	if td != null:
		return {"point": td.start_point, "yaw": td.start_yaw}
	var t: Dictionary = CarSpecs.TRACKS.get(map_id, {})
	var sp = t.get("game_spawn", Vector3.ZERO)
	var p: Vector3 = sp if sp is Vector3 else Vector3.ZERO
	return {"point": p, "yaw": float(t.get("game_yaw", 0.0))}


## 路线长度（m）。
static func length(map_id: String) -> float:
	var r := route(map_id)
	if not r.is_empty():
		return float(r.get("length_m", 0.0))
	var td := TrackData.load(map_id)
	return td.length if td != null else 0.0


## 检查点门：和 TrackData.checkpoint_nodes() 同一个形状
## [{ index, s, position: Vector3, forward: Vector3 }]。
static func checkpoint_specs(map_id: String) -> Array:
	var out: Array = []
	var r := route(map_id)
	if not r.is_empty():
		for raw in r.get("checkpoints", []):
			var cp: Dictionary = raw
			var fwd := Vector3(float(cp.get("tx", 0.0)), 0.0, float(cp.get("tz", 1.0)))
			out.append({
				"index": int(cp.get("i", 0)),
				"s": float(cp.get("s", 0.0)),
				"position": Vector3(float(cp.get("x", 0.0)), float(cp.get("y", 0.0)), float(cp.get("z", 0.0))),
				"forward": fwd.normalized() if fwd.length() > 1e-6 else Vector3.FORWARD,
			})
		return out
	var td := TrackData.load(map_id)
	if td != null:
		return td.checkpoint_nodes()
	return out


## 小地图 / 选图页用的路网链条：每条链是一串 Vector3(x, z, 半路宽 m)。
##
## 模型地图由中心线按 MINIMAP_STEP 抽点（跟 compile_tracks.mjs 给自研赛道抽的一样），
## 除封闭赛道首尾之外不重复取点。
static func chains(map_id: String) -> Array[PackedVector3Array]:
	if _chains.has(map_id):
		return _chains[map_id]
	var out: Array[PackedVector3Array] = []
	var r := route(map_id)
	if not r.is_empty():
		var pts := PackedVector3Array()
		var half := float(r.get("road_width_m", 12.0)) * 0.5
		var step := maxf(1.0, minf(MINIMAP_STEP, float(r.get("length_m", 0.0)) / 220.0))
		var next_s := 0.0
		var acc := 0.0
		var prev := Vector3.ZERO
		var first := true
		for raw in r.get("centerline", []):
			var p: Array = raw
			var v := Vector3(float(p[0]), float(p[2]), half)
			if not first:
				acc += Vector2(v.x - prev.x, v.y - prev.y).length()
			if first or acc >= next_s:
				pts.append(v)
				next_s = acc + step
			prev = v
			first = false
		if pts.size() >= 2:
			out.append(pts)
		_chains[map_id] = out
		return out
	# 自研赛道：编译期就写好了 generated/minimap/<id>.json
	var path := MINIMAP_TEMPLATE % map_id
	if FileAccess.file_exists(path):
		var f := FileAccess.open(path, FileAccess.READ)
		if f != null:
			var parsed = JSON.parse_string(f.get_as_text())
			f.close()
			if typeof(parsed) == TYPE_DICTIONARY:
				for chain in parsed.get("chains", []):
					var raw2: Array = chain.get("pts", [])
					if raw2.size() < 2:
						continue
					var cp := PackedVector3Array()
					for p2 in raw2:
						cp.append(Vector3(float(p2[0]), float(p2[1]), float(p2[2])))
					out.append(cp)
	_chains[map_id] = out
	return out
