class_name EditorDocument
extends RefCounted
## 赛道描述文件（source/tracks/<id>.yaml）的编辑模型。
##
## 底下是 `EditorYaml`（行级文档），这里给出**按语义分类**的读写口：
## 路线控制点、地形剖面、群系、结构件、道具、特征、支线、建筑群、横截面、材质。
## 所有改动都走 `snapshot()` → 改 → 落盘，撤销 / 重做就是行快照的栈。

const SOURCE_DIR := "res://source/tracks"

## 用绝对路径 preload，而不是靠全局类名 —— 全局类名要等 Godot 扫过脚本才注册，
## 而编辑器进程开着的时候扫描不一定跑得完。
const YamlClass := preload("res://scripts/editor/editor_yaml.gd")

var track_id := ""
## 这个文档绑的是哪个文件。正常是 res://source/tracks/<id>.yaml；
## 门禁要在一份临时的副本上试保存回读，就换成别的路径。
var path := ""
var yaml := YamlClass.new()

## 撤销 / 重做：行快照的栈（一份 450 行的快照几十 KB，几十份没问题）
var _undo: Array = []
var _redo: Array = []
const MAX_UNDO := 64


func load_track(id: String) -> bool:
	return load_path("%s/%s.yaml" % [SOURCE_DIR, id], id)


## 从任意路径加载（门禁在一份临时副本上试保存回读时用）。
func load_path(file_path: String, id := "") -> bool:
	if not FileAccess.file_exists(file_path):
		push_error("EditorDocument: 没有 %s" % file_path)
		return false
	var f := FileAccess.open(file_path, FileAccess.READ)
	if f == null:
		push_error("EditorDocument: 打不开 %s" % file_path)
		return false
	var text := f.get_as_text()
	f.close()
	path = file_path
	if id != "":
		track_id = id
	yaml.load_text(text)
	_undo.clear()
	_redo.clear()
	return true


func text() -> String:
	return yaml.get_text()


## 写回源文件。返回 {"ok": bool, "error": String}
func save() -> Dictionary:
	var target := path if path != "" else "%s/%s.yaml" % [SOURCE_DIR, track_id]
	var f := FileAccess.open(target, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "error": "写不进 %s（导出包里源文件是只读的）" % target}
	f.store_string(text())
	f.close()
	return {"ok": true, "error": ""}


# ---------------------------------------------------------------- 撤销 / 重做

## 改之前调一次：把当前状态存进撤销栈
func snapshot() -> void:
	_undo.append(yaml.clone())
	if _undo.size() > MAX_UNDO:
		_undo.remove_at(0)
	_redo.clear()


func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


func undo() -> bool:
	if _undo.is_empty():
		return false
	_redo.append(yaml.clone())
	var prev: EditorYaml = _undo.pop_back()
	yaml.copy_from(prev)
	return true


func redo() -> bool:
	if _redo.is_empty():
		return false
	_undo.append(yaml.clone())
	var nxt: EditorYaml = _redo.pop_back()
	yaml.copy_from(nxt)
	return true


# ---------------------------------------------------------------- 通用取项

## 某个路径下的序列条目（每行一个 flow map）
func items(path: Array) -> Array:
	var block := yaml.find_block(path)
	return yaml.seq_items(block)


## 某个路径下的 flow map 值（`key: { … }`）
func map_at(path: Array) -> Dictionary:
	return yaml.map_value(yaml.find_block(path))


## 某个路径下的 flow 序列值（`key: [a, b]`）
func seq_at(path: Array) -> Array:
	return yaml.seq_value(yaml.find_block(path))


static func _f(v: Variant, def := 0.0) -> float:
	if v == null:
		return def
	return float(str(v))


static func _s(v: Variant, def := "") -> String:
	if v == null:
		return def
	return str(v)


# ---------------------------------------------------------------- 路线

## 路线控制点：[{ index, line, pos: Vector3, width: float }]
func route_points() -> Array:
	var out: Array = []
	var idx := 0
	for item in items(["routes", 0, "control_points"]):
		var vals: Dictionary = item["values"]
		var pos := _parse_pos(vals.get("pos", "[0, 0, 0]"))
		out.append({
			"index": idx,
			"line": int(item["line"]),
			"pos": pos,
			"width": _f(vals.get("width", 8.0), 8.0),
		})
		idx += 1
	return out


static func _parse_pos(text: String) -> Vector3:
	var parts := YamlClass.parse_flow_seq(text)
	if parts.size() < 3:
		return Vector3.ZERO
	return Vector3(float(parts[0]), float(parts[1]), float(parts[2]))


## 改一个控制点的位置和 / 或路宽。
##
## take_snapshot = false 时不压撤销栈 —— 拖动控制点时每一帧都会调这个，
## 每帧压一次栈的话，撤销一次只退一帧，栈还会被 64 步的滑动窗口冲掉。
## 拖动开始时手动 snapshot() 一次就够了。
func set_route_point(index: int, pos: Vector3, width: float, take_snapshot := true) -> bool:
	var pts := route_points()
	if index < 0 or index >= pts.size():
		return false
	var line := int(pts[index]["line"])
	if take_snapshot:
		snapshot()
	yaml.set_flow_value(line, "pos", "[%s, %s, %s]" % [
		YamlClass.num(pos.x), YamlClass.num(pos.y), YamlClass.num(pos.z)])
	yaml.set_flow_value(line, "width", YamlClass.num(width))
	return true


## 在第 index 个控制点**之后**插入一个（位置取两点中间，路宽取前一个的）
func insert_route_point(index: int) -> int:
	var pts := route_points()
	if index < 0 or index >= pts.size():
		return -1
	var a: Vector3 = pts[index]["pos"]
	# 最后一个控制点后面没有「下一个」—— 直接往后接一段。
	# 原来写的是 pts[maxi(index + 1, 0)]，在最后一个点上会越界，
	# GDScript 报错之后整个函数就断了（按 Insert 什么也没发生）。
	var b := a
	if index + 1 < pts.size():
		b = pts[index + 1]["pos"]
	elif index > 0:
		b = a + (a - (pts[index - 1]["pos"] as Vector3))
	var mid := (a + b) * 0.5 if b != a else a
	var width := float(pts[index]["width"])
	var text := "      - { pos: [%s, %s, %s], width: %s }" % [
		YamlClass.num(mid.x), YamlClass.num(mid.y), YamlClass.num(mid.z), YamlClass.num(width)]
	snapshot()
	var at := yaml.insert_line(int(pts[index]["line"]), text)
	return at


## 删掉一个控制点
func remove_route_point(index: int) -> bool:
	var pts := route_points()
	if index < 0 or index >= pts.size():
		return false
	snapshot()
	yaml.remove_line(int(pts[index]["line"]))
	return true


# ---------------------------------------------------------------- 地形

## 地形剖面：[{ name, items: [{ line, out, dz, mat }] }]
func terrain_profiles() -> Array:
	var out: Array = []
	var block := yaml.find_block(["terrain", "profiles"])
	if block.is_empty():
		return out
	for i in range(int(block.start), int(block.end)):
		var line := yaml.lines[i]
		if YamlClass.is_skippable(line) or YamlClass.is_item(line):
			continue
		var code := YamlClass.code_of(line)
		var colon := code.find(":")
		if colon < 0:
			continue
		var name := code.substr(0, colon).strip_edges()
		if name == "":
			continue
		out.append({"name": name, "line": i})
	return out


## 某个剖面的坡折点：[{ line, out, dz, mat }]
func profile_breaks(profile: String) -> Array:
	var out: Array = []
	for item in items(["terrain", "profiles", profile]):
		var vals: Dictionary = item["values"]
		out.append({
			"line": int(item["line"]),
			"out": _f(vals.get("out", 0.0)),
			"dz": _f(vals.get("dz", 0.0)),
			"mat": _s(vals.get("mat", "grass"), "grass"),
		})
	return out


func set_profile_break(profile: String, index: int, out: float, dz: float, mat: String, take_snapshot := true) -> bool:
	var bs := profile_breaks(profile)
	if index < 0 or index >= bs.size():
		return false
	var line := int(bs[index]["line"])
	if take_snapshot:
		snapshot()
	yaml.set_flow_value(line, "out", YamlClass.num(out))
	yaml.set_flow_value(line, "dz", YamlClass.num(dz))
	yaml.set_flow_value(line, "mat", mat)
	return true


## 某个剖面用在哪一侧：["left"] / ["right"]
func profile_sides(profile: String) -> Array:
	var out: Array = []
	for seg in terrain_segments():
		var sd: Dictionary = seg
		if str(sd["left"]) == profile and not out.has("left"):
			out.append("left")
		if str(sd["right"]) == profile and not out.has("right"):
			out.append("right")
	return out


## 某一侧用到的所有剖面（去重，顺序按出现）
func profiles_on_side(side: String) -> Array:
	var out: Array = []
	for seg in terrain_segments():
		var name := str((seg as Dictionary)[side])
		if name != "" and not out.has(name):
			out.append(name)
	return out


## 在剖面的第 index 个坡折点**之前**插入一个（index == 条目数 = 追加到最后）。
##
## out / dz 是真的坐标（鼠标点哪儿就写哪儿），mat 沿用参考点那条的材质。
##
## **同一侧的所有剖面一起加。** 坡折点数在同一侧必须一致 —— 两段地形交界处
## 要逐折点混合，数量对不上就混不出缝（编译器直接拒：
## 「左侧的坡折点数必须一致」）。所以加一个点不是只加一个剖面。
##
## 别的剖面按同样的 out 插进去，dz 按它自己那段的形状插值 ——
## 统一抄被点的那条会把各剖面的差异抹平。
##
## 缩进是**照着同级条目抄的**，不是写死的 —— 写死 8 个空格的话，
## 剖面条目是 6 个空格的文件会被写出「缩进对不上」，整个文件编译不过。
func insert_profile_break(profile: String, index: int, out: float, dz: float, mat := "") -> int:
	var targets := _break_insert_targets(profile, index, out, dz, mat)
	if targets.is_empty():
		return -1
	snapshot()
	# 从后往前插 —— 插一行会让后面所有行号 +1，
	# 倒着插才不会把还没插的行号顶掉。
	targets.sort_custom(func(a: Dictionary, b: Dictionary): return int(a["line"]) > int(b["line"]))
	var first := -1
	for t: Dictionary in targets:
		var text := "%s- { out: %s, dz: %s, mat: %s }" % [
			" ".repeat(int(t["indent"])), YamlClass.num(float(t["out"])),
			YamlClass.num(float(t["dz"])), str(t["mat"])]
		var at := yaml.insert_line(int(t["after"]), text)
		if int(t["primary"]) == 1:
			first = at
	return first


## 加点时要动哪些剖面、每条插在哪、插什么值。
func _break_insert_targets(profile: String, index: int, out: float, dz: float, mat: String) -> Array:
	var out_list: Array = []
	var sides := profile_sides(profile)
	if sides.is_empty():
		# 这个剖面没出现在任何地形分段里（自己新建的）：只动它自己
		sides = ["left", "right"]
	var names: Array = []
	for side: String in sides:
		for pname: String in profiles_on_side(side):
			if not names.has(pname):
				names.append(pname)
	if not names.has(profile):
		names.append(profile)
	for pname: String in names:
		var bs := profile_breaks(pname)
		if bs.is_empty():
			continue
		var primary := pname == profile
		var slot := index if primary else _slot_for(out, bs)
		slot = clampi(slot, 0, bs.size())
		var ref: Dictionary = bs[mini(slot, bs.size() - 1)]
		var line := int(ref["line"])
		var use_dz := dz if primary else _dz_at(out, bs)
		var use_mat := mat
		if use_mat == "":
			use_mat = str(ref.get("mat", "grass"))
		out_list.append({
			"profile": pname,
			"line": line,
			# 插在这一行**之后**；slot 在末尾时就是追加到最后一条之后
			"after": line - 1 if slot < bs.size() else line,
			"indent": YamlClass.indent_of(yaml.lines[line]),
			"out": out,
			"dz": use_dz,
			"mat": use_mat,
			"primary": 1 if primary else 0,
		})
	return out_list


## out 该插在哪个位置（第一个 out 比它大的下标）
static func _slot_for(out: float, breaks: Array) -> int:
	for i in breaks.size():
		if out < float((breaks[i] as Dictionary)["out"]):
			return i
	return breaks.size()


## 某个 out 处的高度（在两点之间线性插值）
static func _dz_at(out: float, breaks: Array) -> float:
	if breaks.is_empty():
		return 0.0
	if out <= float((breaks[0] as Dictionary)["out"]):
		return float((breaks[0] as Dictionary)["dz"])
	var last: Dictionary = breaks[breaks.size() - 1]
	if out >= float(last["out"]):
		return float(last["dz"])
	for i in range(1, breaks.size()):
		var a: Dictionary = breaks[i - 1]
		var b: Dictionary = breaks[i]
		var ao := float(a["out"])
		var bo := float(b["out"])
		if out <= bo:
			var t := (out - ao) / maxf(bo - ao, 0.001)
			return lerpf(float(a["dz"]), float(b["dz"]), t)
	return float(last["dz"])


func remove_profile_break(profile: String, index: int) -> bool:
	var bs := profile_breaks(profile)
	if index < 0 or index >= bs.size():
		return false
	snapshot()
	yaml.remove_line(int(bs[index]["line"]))
	return true


## 地形分段：[{ line, s0, s1, left, right }]
func terrain_segments() -> Array:
	var out: Array = []
	for item in items(["terrain", "segments"]):
		var vals: Dictionary = item["values"]
		out.append({
			"line": int(item["line"]),
			"s0": _f(vals.get("s0", 0.0)),
			"s1": _f(vals.get("s1", 0.0)),
			"left": _s(vals.get("left", "")),
			"right": _s(vals.get("right", "")),
		})
	return out


# ---------------------------------------------------------------- 群系

## 群系段：[{ line, s0, s1, kind }]
func biome_segments() -> Array:
	var out: Array = []
	for item in items(["biomes", "segments"]):
		var vals: Dictionary = item["values"]
		out.append({
			"line": int(item["line"]),
			"s0": _f(vals.get("s0", 0.0)),
			"s1": _f(vals.get("s1", 0.0)),
			"kind": _s(vals.get("kind", "")),
		})
	return out


## 群系密度表：[{ name, line, values:{trees,bushes,rocks,grass} }]
func biome_kinds() -> Array:
	var out: Array = []
	var block := yaml.find_block(["biomes", "kinds"])
	if block.is_empty():
		return out
	for i in range(int(block.start), int(block.end)):
		var line := yaml.lines[i]
		if YamlClass.is_skippable(line) or YamlClass.is_item(line):
			continue
		var code := YamlClass.code_of(line)
		var colon := code.find(":")
		if colon < 0:
			continue
		var name := code.substr(0, colon).strip_edges()
		if name == "":
			continue
		var rest := code.substr(colon + 1).strip_edges()
		if not rest.begins_with("{"):
			continue
		var parsed := YamlClass.parse_flow_map(rest)
		out.append({"name": name, "line": i, "values": parsed["values"], "order": parsed["order"]})
	return out


# ---------------------------------------------------------------- 规则类

## 改一种群系的密度（trees / bushes / rocks / grass）。
##
## 群系 kind 写在**块映射**里（`farmland: { trees: 8, … }`），不是序列条目 ——
## 走通用规则读写口（rules / set_rule_value）会一个都找不到，改了等于没改。
func set_biome_kind_value(index: int, key: String, value_text: String, take_snapshot := true) -> bool:
	var kinds := biome_kinds()
	if index < 0 or index >= kinds.size():
		return false
	if take_snapshot:
		snapshot()
	yaml.set_flow_value(int(kinds[index]["line"]), key, value_text)
	return true


## 通用：一条规则的字段（结构件 / 道具 / 特征 / 建筑群 / 地形段 / 群系段）
## 规则行都是 flow map，所以用同一套读写。
func rules(path: Array) -> Array:
	var out: Array = []
	for item in items(path):
		var vals: Dictionary = item["values"]
		var entry := {"line": int(item["line"]), "values": vals, "order": item["order"]}
		out.append(entry)
	return out


## 改一条规则里的某个字段（值为原始文本）
func set_rule_value(path: Array, index: int, key: String, value_text: String, take_snapshot := true) -> bool:
	var list := rules(path)
	if index < 0 or index >= list.size():
		return false
	if take_snapshot:
		snapshot()
	yaml.set_flow_value(int(list[index]["line"]), key, value_text)
	return true


func remove_rule(path: Array, index: int) -> bool:
	var list := rules(path)
	if index < 0 or index >= list.size():
		return false
	snapshot()
	yaml.remove_line(int(list[index]["line"]))
	return true


## 建筑群：[{ line, models: [..], side, from_s, to_s, spacing, offset, facing }]
func settlements() -> Array:
	var out: Array = []
	var block := yaml.find_block(["settlements"])
	for item in yaml.seq_items_full(block):
		var inline: Dictionary = item["inline"]
		var sub: Dictionary = item["sub"]
		var models: Array = []
		if inline.has("models"):
			models = YamlClass.parse_flow_seq(str(inline["models"]))
		out.append({
			"line": int(item["line"]),
			"models": models,
			"side": _s(sub.get("side", {}).get("value", "left"), "left"),
			"from_s": _f(sub.get("from_s", {}).get("value", "0"), 0.0),
			"to_s": _f(sub.get("to_s", {}).get("value", "0"), 0.0),
			"spacing": _f(sub.get("spacing", {}).get("value", "0"), 0.0),
			"offset": sub.get("offset", {}).get("value", ""),
			"facing": _s(sub.get("facing", {}).get("value", "road"), "road"),
			"sub": sub,
		})
	return out


## 改建筑群规则里的一个缩进子键（from_s / to_s / spacing …）
func set_settlement_value(index: int, key: String, value_text: String, take_snapshot := true) -> bool:
	var list := settlements()
	if index < 0 or index >= list.size():
		return false
	var sub: Dictionary = list[index]["sub"]
	if not sub.has(key):
		return false
	if take_snapshot:
		snapshot()
	yaml.set_line_value(int(sub[key]["line"]), key, value_text)
	return true


## 改支线的一个缩进子键（from_s / to_s）
func set_branch_value(index: int, key: String, value_text: String, take_snapshot := true) -> bool:
	var list := branches()
	if index < 0 or index >= list.size():
		return false
	var block := yaml.find_block(["branches"])
	var entry_items := yaml.seq_items_full(block)
	if index >= entry_items.size():
		return false
	var sub: Dictionary = entry_items[index]["sub"]
	if not sub.has(key):
		return false
	if take_snapshot:
		snapshot()
	yaml.set_line_value(int(sub[key]["line"]), key, value_text)
	return true


# ---------------------------------------------------------------- 杂项

## 横截面段：[{ line, mat, from, to, dz, dz_to }]
func cross_section() -> Array:
	var out: Array = []
	for item in items(["cross_section"]):
		var vals: Dictionary = item["values"]
		out.append({
			"line": int(item["line"]),
			"mat": _s(vals.get("mat", "")),
			"from": _s(vals.get("from", "")),
			"to": _s(vals.get("to", "")),
			"dz": _s(vals.get("dz", "")),
			"dz_to": _s(vals.get("dz_to", "")),
		})
	return out


## 材质：[{ name, line, values, sub }]
## 材质是「`- name: asphalt` + 缩进的 tex / normal / orm / u_scale」，不是 flow map。
func materials() -> Array:
	var out: Array = []
	var block := yaml.find_block(["materials"])
	for item in yaml.seq_items_full(block):
		var inline: Dictionary = item["inline"]
		out.append({
			"name": _s(inline.get("name", "")),
			"line": int(item["line"]),
			"values": inline,
			"sub": item["sub"],
		})
	return out


## 支线：[{ id, line, from_s, to_s, points: [{line, s, lateral}] }]
func branches() -> Array:
	var out: Array = []
	var block := yaml.find_block(["branches"])
	var entry_items := yaml.seq_items_full(block)
	for idx in entry_items.size():
		var item: Dictionary = entry_items[idx]
		var inline: Dictionary = item["inline"]
		var sub: Dictionary = item["sub"]
		var pts: Array = []
		for p in items(["branches", idx, "points"]):
			var pv: Dictionary = p["values"]
			pts.append({"line": int(p["line"]), "s": _f(pv.get("s", 0.0)), "lateral": _f(pv.get("lateral", 0.0))})
		out.append({
			"index": idx,
			"line": int(item["line"]),
			"id": _s(inline.get("id", "")),
			"from_s": _f(sub.get("from_s", {}).get("value", "0"), 0.0),
			"to_s": _f(sub.get("to_s", {}).get("value", "0"), 0.0),
			"points": pts,
		})
	return out


## 支线的一个控制点
func set_branch_point(branch_index: int, point_index: int, s: float, lateral: float) -> bool:
	var bs := branches()
	if branch_index < 0 or branch_index >= bs.size():
		return false
	var pts: Array = bs[branch_index]["points"]
	if point_index < 0 or point_index >= pts.size():
		return false
	snapshot()
	yaml.set_flow_value(int(pts[point_index]["line"]), "s", YamlClass.num(s))
	yaml.set_flow_value(int(pts[point_index]["line"]), "lateral", YamlClass.num(lateral))
	return true
