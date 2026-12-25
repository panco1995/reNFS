class_name MapAsset
extends RefCounted
## 模型地图（assets/maps/<id>/）的运行时读取口。
##
## 一张模型地图 = 一个目录 `assets/maps/<id>/`，里面两样运行时文件：
##   <id>.glb         整张地图的几何、材质、顶点色，以及 COL_* 碰撞网格（Godot 导入成 PackedScene）
##   <id>.route.json  路线：中心线 / 起终点（通用标记门，第 0 道门）/ 检查点（Godot 轴向：x, y 上, z）
##
## 调用方（session / minimap / 选图页）都从这里取起跑点、检查点、小地图链条。
##
## 起终点与检查点统一成「通用标记门」{ kind, index, s, position, forward, yaw }：
## 起终点是第 0 道门（kind="start"），检查点 1..N（kind="checkpoint"）。所有地图都读
## 同一份 route.json 字段，不依赖模型里门架的造型（门架只是装饰），换地图 / 换样式时
## 游戏逻辑（过线 / 圈数 / 计时）直接复用。
##
## 为什么要有这一层：模型地图的这些数字（起跑点、检查点、小地图链条）读错了
## **不会报错** —— 车生成在地底下、小地图画反、检查点门埋进沙里，程序全都正常。
## 所以轴向换算在导出时就用 verify.py 钉子钉住，这里只负责按同一约定读。

const ROOT := "res://assets/maps"
## 小地图的取点步长（m）。2 m 时曲线上相邻弦高差 < 0.05 px（最小弯半径
## 17.6 m），画出来的路带不会看出一段段的折线。
const MINIMAP_STEP := 2.0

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


## 通用标记门的形状：{ kind, index, s, position: Vector3, forward: Vector3, yaw: float }。
##
## 起终点是第 0 道门（kind="start"，index 0），检查点依次 1..N（kind="checkpoint"）。
static func _gate_spec(raw: Dictionary, index: int, kind: String) -> Dictionary:
	var fwd := Vector3(float(raw.get("tx", 0.0)), 0.0, float(raw.get("tz", 1.0)))
	if fwd.length() <= 1e-6:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	return {
		"kind": kind,
		"index": index,
		"s": float(raw.get("s", 0.0)),
		"position": Vector3(float(raw.get("x", 0.0)), float(raw.get("y", 0.0)), float(raw.get("z", 0.0))),
		"forward": fwd,
		"yaw": float(raw.get("yaw", atan2(-fwd.x, -fwd.z))),
	}


## 起终点门（通用标记点）：{ kind: "start", index: 0, s, position, forward, yaw }。
## 没有 route.json 时返回原点 + 朝 -Z。
static func start_spec(map_id: String) -> Dictionary:
	var r := route(map_id)
	if r.is_empty():
		return _gate_spec({}, 0, "start")
	return _gate_spec(r.get("start", {}), 0, "start")


## 发车位（车实际生成的位置，route.json 的可选 `spawn` 字段）：形状与起终点门一致。
## 起点线后方的格位（车停在门架后面，起步后再过线）；旧地图没有 `spawn` 就退回 `start`。
static func spawn_spec(map_id: String) -> Dictionary:
	var r := route(map_id)
	if r.is_empty():
		return _gate_spec({}, 0, "start")
	return _gate_spec(r.get("spawn", r.get("start", {})), 0, "start")


## 起跑点与朝向：{ "point": Vector3, "yaw": float }。没有 route.json 时返回零点。
## 读 `spawn`（发车位），没有该字段时退回起点线。
static func start(map_id: String) -> Dictionary:
	var sp := spawn_spec(map_id)
	return {"point": sp.get("position", Vector3.ZERO), "yaw": float(sp.get("yaw", 0.0))}


## 路线长度（m）。
static func length(map_id: String) -> float:
	var r := route(map_id)
	return float(r.get("length_m", 0.0)) if not r.is_empty() else 0.0


## 过线判定：从 `from` 走到 `to` 是否穿过一道通用标记门的平面。
## 返回 1 = 沿 `forward` 方向过线、-1 = 反向过线、0 = 没过（或横向超出 `half_width` 米）。
##
## 门平面经过 `gate.position`、法线是 `gate.forward` 的水平投影 —— 和 `_build_gates()`
## 摆的 Area3D 用的是同一份 `position` / `forward`；起终点就是 `start_spec(map_id)`
## （route.json 的 `start`）。路面上画的起跑线（`Track_StartLine`）、`StartFinish` 门、
## 这里的平面三者是同一个点（Blender `i_start` 采样），所以「到达终点」按线的真实
## 位置判定，不靠门架装饰几何。`half_width` 默认取门宽全幅（`road_width_m / 2`）。
static func gate_crossing(gate: Dictionary, from: Vector3, to: Vector3, half_width := INF) -> int:
	var fwd: Vector3 = gate.get("forward", Vector3.FORWARD)
	fwd = Vector3(fwd.x, 0.0, fwd.z)
	if fwd.length() <= 1e-6:
		return 0
	fwd = fwd.normalized()
	var pos: Vector3 = gate.get("position", Vector3.ZERO)
	var d0 := (from - pos).dot(fwd)
	var d1 := (to - pos).dot(fwd)
	if (d0 >= 0.0 and d1 >= 0.0) or (d0 <= 0.0 and d1 <= 0.0):
		return 0
	var tt := clampf(d0 / (d0 - d1), 0.0, 1.0) if absf(d0 - d1) > 1e-9 else 0.5
	var hit := from.lerp(to, tt)
	var side := hit - pos
	side.y = 0.0
	if side.length() > half_width:
		return 0
	return 1 if d1 > d0 else -1


## 起点 / 终点线的过线判定（起终点线的真实位置 + 路宽全幅）。
static func start_line_crossed(map_id: String, from: Vector3, to: Vector3) -> int:
	var r := route(map_id)
	if r.is_empty():
		return 0
	var half := float(r.get("road_width_m", 12.0)) * 0.5
	return gate_crossing(start_spec(map_id), from, to, half)


## 检查点门：[{ kind: "checkpoint", index, s, position: Vector3, forward: Vector3, yaw }]。
static func checkpoint_specs(map_id: String) -> Array:
	var out: Array = []
	var r := route(map_id)
	if r.is_empty():
		return out
	var raw_cps: Array = r.get("checkpoints", [])
	for k in range(raw_cps.size()):
		var cp: Dictionary = raw_cps[k]
		out.append(_gate_spec(cp, int(cp.get("i", k + 1)), "checkpoint"))
	return out


## 一圈按顺序要过的所有门：[起终点（index 0）, 检查点 1..N]。
##
## 游戏逻辑（过线 / 圈数 / 计时）读这个就够 —— 起终点与检查点都是同一形状的通用标记门，
## 换一张地图（模型可以完全不一样）只要 route.json 带 start + checkpoints 就能复用。
static func gate_specs(map_id: String) -> Array:
	if route(map_id).is_empty():
		return []
	var out: Array = [start_spec(map_id)]
	out.append_array(checkpoint_specs(map_id))
	return out


## 赛道是不是闭环（`route.json` 的 `closed`）。
static func is_closed(map_id: String) -> bool:
	var r := route(map_id)
	return bool(r.get("closed", false)) if not r.is_empty() else false


## 小地图 / 选图页用的路网链条：每条链是一串 Vector3(x, z, 半路宽 m)。
##
## 由中心线按 MINIMAP_STEP 抽点；闭环赛道会把起点补在链尾，首尾坐标相同 ——
## 不补的话最后一采样点距起点约一个步长，小地图和选图页路线图都在起跑线处
## 留一条缺口。
##
## 每次返回一份**新数组**（外层拷贝；里面的 PackedVector3Array 是写时拷贝值类型，
## 不额外占内存）。原因：调用方会就地清空手里的数组（Minimap.setup 先
## `chains.clear()` 再装数据），如果直接把静态缓存那个数组递出去，第二次
## setup 就会把缓存本身清空 —— 重启一局后小地图和选图页路线图双双变空白且
## 没有任何报错。
static func chains(map_id: String) -> Array[PackedVector3Array]:
	if _chains.has(map_id):
		var cached: Array[PackedVector3Array] = []
		cached.assign(_chains[map_id])
		return cached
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
		# 闭环：把起点接回链尾，路带和小地图里程都以它作为终点线
		if bool(r.get("closed", false)) and pts.size() >= 2:
			var tail_gap := Vector2(pts[pts.size() - 1].x - pts[0].x,
				pts[pts.size() - 1].y - pts[0].y).length()
			if tail_gap < 0.05:
				pts[pts.size() - 1] = pts[0]
			else:
				pts.append(pts[0])
		if pts.size() >= 2:
			out.append(pts)
	_chains[map_id] = out
	var fresh: Array[PackedVector3Array] = []
	fresh.assign(out)
	return fresh
