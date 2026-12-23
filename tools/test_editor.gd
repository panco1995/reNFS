extends SceneTree
## Gate for the map editor scene (M8).
##
##   godot --headless --path . --script res://tools/test_editor.gd
##
## The data layer has its own gate (tools/test_editor_yaml.gd).  This one
## drives the **scene**: it loads the editor, walks every category, edits
## through the same entry points the mouse and the keyboard use, and checks
## that the YAML underneath really changed.
##
## What it checks — the things that go **wrong silently**:
##   * the editor scene loads and builds its panels without a script error
##   * every category lists its entries (route / terrain / biomes / …)
##   * a control point edit rewrites the YAML line, and undo puts it back
##   * the timeline interval drag rewrites from_s / to_s
##   * the terrain profile drag rewrites out / dz
##   * saving writes a file that reads back identical
##   * the preview compile never fails
##   * the viewport really holds the scenery — guardrail, bridge / tunnel,
##     lamps, houses, plants — and as many of them as the rules ask for

var failed := 0

## 编辑器实例 —— 换场景测试之前要把它清掉
var _ed = null

const DocumentClass := preload("res://scripts/editor/editor_document.gd")
## 布景的摆位规则（和游戏共用同一套）。用绝对路径引用，不依赖全局 class_name
## 的注册缓存 —— 门禁要能在刚改完文件、还没重新导入项目的时候跑。
const PropsClass := preload("res://scripts/game/track_props.gd")
const SettlementsClass := preload("res://scripts/game/track_settlements.gd")
const StructuresClass := preload("res://scripts/game/track_structures.gd")
const FeaturesClass := preload("res://scripts/game/track_features.gd")
const ScatterClass := preload("res://scripts/game/track_scatter.gd")

const TMP_TRACK := "_gate_tmp"
const TMP_PATH := "res://source/tracks/_gate_tmp.yaml"


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("[EDTOR] ok: ", msg)
	else:
		failed += 1
		print("[EDTOR] FAIL: ", msg)


func _initialize() -> void:
	_run()


func _run() -> void:
	# --- the scene loads
	var packed: PackedScene = load("res://scenes/editor.tscn")
	_check(packed != null, "the editor scene loads")
	if packed == null:
		print("[EDTOR] %d failures" % failed)
		quit(1)
		return
	var ed = packed.instantiate()
	_ed = ed
	get_root().add_child(ed)
	# 预览是防抖的（停手 0.3 s 才重编译），所以得等它真的编出来
	await _wait_preview(ed)

	_check(ed.doc != null, "the editor opened a track")
	if ed.doc == null:
		print("[EDTOR] %d failures" % failed)
		quit(1)
		return
	_check(str(ed.doc.track_id) != "", "the track id is %s" % str(ed.doc.track_id))
	_check(ed.track_data != null, "the preview compiled")
	_check(not str(ed._status).contains("编译失败"), "the preview did not fail (%s)" % str(ed._status))
	if ed.track_data != null:
		_check(ed.track_data.length > 3000.0, "the preview track is %.0f m long" % ed.track_data.length)

	# --- 视口里的布景
	await _check_scenery(ed)
	await _check_vegetation_reuse(ed)
	await _check_camera_direction(ed)

	# --- the route list
	var pts: Array = ed._route_points
	_check(pts.size() == 158, "the route has 158 control points (%d)" % pts.size())
	_check(ed._item_box.get_child_count() == pts.size(), "the route list has one row per control point")

	# --- editing a control point through the form
	var before_text := str(ed.doc.text())
	ed._select_point(10)
	ed._on_field_changed("width", "9.5")
	await _frames(4)
	var pts2: Array = ed.doc.route_points()
	_check(pts2.size() == 158, "the edit did not change the point count")
	if pts2.size() > 10:
		_check(is_equal_approx(float(pts2[10]["width"]), 9.5), "the width edit reached the document")
	_check(_changed_line_count(before_text, str(ed.doc.text())) == 1, "the edit changed exactly one line")
	_check(_comment_lines(str(ed.doc.text())) == _comment_lines(before_text), "the comments survived the edit")

	# --- undo / redo through the toolbar
	ed._toolbar("UNDO")
	_check(str(ed.doc.text()) == before_text, "undo restored the text exactly")
	ed._toolbar("REDO")
	_check(str(ed.doc.text()) != before_text, "redo brought the edit back")
	ed._toolbar("UNDO")

	# --- 在 3D 视口里拖控制点（鼠标拖动走的就是这条路径）
	ed._set_tab(0)
	await _frames(3)
	ed._select_point(20)
	for i in 10:
		await process_frame
	var p_before: Vector3 = (ed.doc.route_points()[20] as Dictionary)["pos"]
	var screen: Vector2 = ed._point_world[20]
	ed._begin_drag()
	ed._drag_point(screen + Vector2(40.0, 0.0), false)
	await _frames(3)
	var p_after: Vector3 = (ed.doc.route_points()[20] as Dictionary)["pos"]
	_check(p_after.distance_to(p_before) > 0.01, "dragging a control point moved it")
	_check(is_equal_approx(p_after.y, p_before.y), "the horizontal drag kept the height")
	_check(ed.doc.can_undo(), "the drag pushed one undo step")
	ed._toolbar("UNDO")
	await _frames(3)
	var p_undone: Vector3 = (ed.doc.route_points()[20] as Dictionary)["pos"]
	_check(p_undone.distance_to(p_before) < 0.01, "undo put the control point back")
	# Shift + 拖动 = 只改高度（得真的往上拖，停在原地当然不动）
	ed._begin_drag()
	ed._drag_point(screen + Vector2(0.0, -60.0), true)
	await _frames(3)
	var p_v: Vector3 = (ed.doc.route_points()[20] as Dictionary)["pos"]
	_check(absf(p_v.y - p_before.y) > 0.01, "the vertical drag changed the height")
	_check(is_equal_approx(p_v.x, p_before.x) and is_equal_approx(p_v.z, p_before.z),
		"the vertical drag kept the horizontal position")
	ed._toolbar("UNDO")
	await _frames(3)
	var p_back: Vector3 = (ed.doc.route_points()[20] as Dictionary)["pos"]
	_check(p_back.distance_to(p_before) < 0.01, "undo put the control point back after the vertical drag")

	# --- insert / delete a control point
	ed._select_point(5)
	ed._insert_point()
	await _frames(2)
	_check(ed.doc.route_points().size() == 159, "a control point was inserted (%d)" % ed.doc.route_points().size())
	ed._delete_point()
	await _frames(2)
	_check(ed.doc.route_points().size() == 158, "the control point was deleted (%d)" % ed.doc.route_points().size())

	# --- 编译出错时状态栏得有话可说
	await _check_compile_error(ed)

	# --- the terrain profile
	ed._set_tab(1)  # Tab.TERRAIN
	await _frames(3)
	_check(bool(ed._profile_view.visible), "the terrain tab shows the profile view")
	_check(not bool(ed._timeline.visible), "the terrain tab hides the timeline")
	_check(ed._item_box.get_child_count() >= 12, "the terrain list shows the profiles (%d)" % ed._item_box.get_child_count())
	ed._select_profile("farm_l")
	await _frames(2)
	_check(ed._profile_view.breaks.size() == 4, "the farm_l profile has 4 slope breaks (%d)" % ed._profile_view.breaks.size())
	ed._on_break_moved(1, 12.0, -7.0)
	await _frames(2)
	var bs: Array = ed.doc.profile_breaks("farm_l")
	_check(bs.size() == 4, "the drag did not add or remove slope breaks")
	if bs.size() > 1:
		_check(is_equal_approx(float(bs[1]["dz"]), -7.0), "the slope break drag reached the document")
	ed._toolbar("UNDO")
	await _frames(2)
	var bs2: Array = ed.doc.profile_breaks("farm_l")
	if bs2.size() > 1:
		_check(not is_equal_approx(float(bs2[1]["dz"]), -7.0), "undo put the slope break back")

	# --- the rule categories and the timeline
	for tab in [2, 3, 4, 5, 6, 7]:
		ed._set_tab(tab)
		await _frames(2)
		_check(ed._item_box.get_child_count() > 0, "tab %d lists its entries (%d)" % [tab, ed._item_box.get_child_count()])
		_check(ed._timeline.intervals.size() > 0, "tab %d shows intervals on the timeline (%d)" % [tab, ed._timeline.intervals.size()])

	ed._set_tab(3)  # structures
	await _frames(2)
	var structs: Array = ed.doc.rules(["structures"])
	if structs.size() > 0:
		ed._on_interval_resized(0, 120.0, 900.0)
		await _frames(3)
		var sv: Dictionary = ed.doc.rules(["structures"])[0]["values"]
		_check(is_equal_approx(float(str(sv.get("from_s", "0"))), 120.0), "the interval drag rewrote from_s (%s)" % str(sv.get("from_s")))
		_check(is_equal_approx(float(str(sv.get("to_s", "0"))), 900.0), "the interval drag rewrote to_s (%s)" % str(sv.get("to_s")))
		ed._toolbar("UNDO")
		await _frames(2)

	# --- the biomes (segments + kinds)
	ed._set_tab(2)
	await _frames(2)
	_check(ed._item_box.get_child_count() >= 10, "the biome list shows segments and kinds (%d)" % ed._item_box.get_child_count())

	# --- save round trip on a throwaway copy
	var src := FileAccess.open("res://source/tracks/straight_test.yaml", FileAccess.READ)
	_check(src != null, "the source track is readable")
	if src != null:
		var original := src.get_as_text()
		src.close()
		var out := FileAccess.open(TMP_PATH, FileAccess.WRITE)
		out.store_string(original)
		out.close()
		var d2 = DocumentClass.new()
		_check(d2.load_track(TMP_TRACK), "the throwaway copy loads")
		# straight_test 只有 3 个控制点，改最后一个。
		var n_src: int = d2.route_points().size()
		_check(d2.set_route_point(n_src - 1, Vector3(11.0, 1.0, 22.0), 7.0), "the throwaway copy accepts an edit")
		var res: Dictionary = d2.save()
		_check(bool(res.get("ok", false)), "the save succeeded (%s)" % str(res.get("error", "")))
		var d3 = DocumentClass.new()
		_check(d3.load_track(TMP_TRACK), "the saved file reads back")
		var p3: Array = d3.route_points()
		_check(p3.size() == n_src, "the saved file kept its %d control points (%d)" % [n_src, p3.size()])
		if p3.size() == n_src:
			_check((p3[n_src - 1]["pos"] as Vector3).distance_to(Vector3(11.0, 1.0, 22.0)) < 0.01,
				"the saved file kept the edited control point")
		_check(_comment_lines(d3.text()) == _comment_lines(original), "the saved file kept every comment")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP_PATH))

	# --- 横截面和材质：编辑器里能改，改完还编得过
	await _check_cross_and_materials(ed)

	# --- 新建地图：模板编得过、非法 id 不落盘、合法 id 走完整条流程
	await _check_new_track(ed)

	# --- 本轮审查发现的那批问题的回归用例
	await _check_editor_fixes(ed)

	# --- the entry point in the main menu
	await _check_menu_entry()

	# --- 真的换场景进去（玩家点菜单项走的就是这条路）
	await _check_scene_switch()

	print("[EDTOR] %d failures" % failed)
	quit(1 if failed > 0 else 0)


## 横截面和材质：编辑器里能改，改完文档合法（真编一遍）。
##
## 挡的是这两件事：
##   * 改横截面的一个边界，相邻带的那一端没跟着走 —— 编译器直接拒「不接」，
##     用户每调一次都要手工改两处。
##   * 改材质只写回了 path 文本却没带引号 / 写进了不合法的值 —— YAML 被拆坏。
func _check_cross_and_materials(ed) -> void:
	# --- 横截面
	ed._set_tab(8)  # Tab.CROSS_SECTION
	await _frames(3)
	_check(ed._item_box.get_child_count() == 3,
		"the cross-section tab lists its 3 bands (%d)" % ed._item_box.get_child_count())
	_check(not bool(ed._timeline.visible), "the cross-section tab hides the timeline")
	ed._select_rule(8, 0)
	await _frames(3)
	var keys: Array = []
	for k: String in ed._field_types.keys():
		keys.append(k)
	_check(keys.has("mat") and keys.has("from") and keys.has("to") and keys.has("dz"),
		"the band form shows its fields (%s)" % str(keys))
	var before_band := str(ed.doc.text())
	ed._on_field_changed("to", "-4.0")
	await _frames(3)
	var bands: Array = ed.doc.cross_section()
	_check(str(bands[0]["to"]) == "-4.0", "the band edge edit reached the document (%s)" % str(bands[0]["to"]))
	_check(str(bands[1]["from"]) == "-4.0",
		"the neighbour band followed the edge (%s)" % str(bands[1]["from"]))
	var broken := _compile_text(str(ed.doc.text()))
	_check(broken == "", "the description still compiles after a band edit (%s)" % broken)
	var edited_band := str(ed.doc.text())
	ed._on_field_changed("to", "somewhere")
	await _frames(3)
	_check(str(ed.doc.text()) == edited_band, "an invalid edge is not written into the YAML")
	ed._toolbar("UNDO")
	await _frames(3)
	_check(str(ed.doc.text()) == before_band, "undo put the cross-section back")
	ed._select_rule(8, 0)
	await _frames(3)
	ed._on_field_changed("mat", "dirt")
	await _frames(3)
	_check(str(ed.doc.cross_section()[0]["mat"]) == "dirt",
		"the band material edit reached the document")
	ed._toolbar("UNDO")
	await _frames(3)

	# --- 材质
	ed._set_tab(9)  # Tab.MATERIALS
	await _frames(3)
	_check(ed._item_box.get_child_count() == ed.doc.materials().size(),
		"the materials tab lists every material (%d)" % ed._item_box.get_child_count())
	_check(not bool(ed._timeline.visible), "the materials tab hides the timeline")
	ed._select_rule(9, 0)
	await _frames(3)
	var before_mat := str(ed.doc.text())
	ed._on_field_changed("tex_set", "brick")
	await _frames(3)
	var m0: Dictionary = ed.doc.materials()[0]
	_check(DocumentClass.material_sub_value(m0, "tex").ends_with("/brick/brick_albedo.jpg"),
		"the texture set edit reached the document (%s)" % DocumentClass.material_sub_value(m0, "tex"))
	broken = _compile_text(str(ed.doc.text()))
	_check(broken == "", "the description still compiles after a texture set edit (%s)" % broken)
	ed._toolbar("UNDO")
	await _frames(3)
	_check(str(ed.doc.text()) == before_mat, "undo put the textures back")
	ed._select_rule(9, 0)
	await _frames(3)
	ed._on_field_changed("u_scale", "not_a_number")
	await _frames(3)
	_check(str(ed.doc.text()) == before_mat, "a non-numeric u_scale is not written into the YAML")
	ed._on_field_changed("u_scale", "0.5")
	await _frames(3)
	_check(DocumentClass.material_sub_value(ed.doc.materials()[0], "u_scale") == "0.5",
		"the u_scale edit reached the document")
	ed._toolbar("UNDO")
	await _frames(3)


## 新建地图：模板真编得过、非法 id 不落盘、合法 id 走完
## 「写源文件 → 编译 → 刷新下拉 → 打开」。
func _check_new_track(ed) -> void:
	# --- 模板门禁：套上 id 之后编译器要收（模板和编译器规则漂移会在这里红）
	var tpl_f := FileAccess.open("res://source/templates/minimal.yaml", FileAccess.READ)
	_check(tpl_f != null, "the new-track template is readable")
	if tpl_f != null:
		var tpl := tpl_f.get_as_text()
		tpl_f.close()
		_check(tpl.contains("__ID__") and tpl.contains("__DISPLAY__"),
			"the template has its placeholders")
		var probe := tpl.replace("__ID__", "gate_tpl").replace("__DISPLAY__", "gate_tpl")
		_check(_compile_template(probe, "gate_tpl") == "", "the template compiles after filling the id")

	# 上一次中断留下的文件先清掉（不然「已有同名赛道」会先拦下来）
	_cleanup_new_track_files("gate_new")

	# --- 对话框从顶栏按钮打开
	ed._toolbar("NEW")
	await _frames(3)
	_check(ed._new_dialog.visible, "the new-track dialog opens from the toolbar")
	_check(not ed.cam.is_processing_unhandled_input(),
		"the dialog turns the camera input off")

	# --- 非法 id：不写盘、对话框不关、有错误提示
	for bad in ["", "1pass", "bad id", "alpine_pass"]:
		ed._new_id_edit.text = bad
		ed._on_new_track_confirm()
		await _frames(2)
		_check(ed._new_dialog.visible, "the dialog stays open for \"%s\"" % bad)
		_check(str(ed._new_error_label.text) != "",
			"an error is shown for \"%s\" (%s)" % [bad, str(ed._new_error_label.text)])
	_check(not FileAccess.file_exists("res://source/tracks/1pass.yaml"), "an invalid id writes no file")

	# --- 合法 id（带空格和大写，应当被规范化成 gate_new）
	ed._new_id_edit.text = " Gate_New "
	ed._on_new_track_confirm()
	await _frames(3)
	_check(not ed._new_dialog.visible, "the dialog closes after creating")
	_check(FileAccess.file_exists("res://source/tracks/gate_new.yaml"),
		"the new track description is written")
	_check(str(ed.doc.track_id) == "gate_new", "the editor opened the new track (%s)" % str(ed.doc.track_id))
	_check(ed.doc.route_points().size() == 3,
		"the new route has 3 control points (%d)" % ed.doc.route_points().size())
	_check(ed.doc.cross_section().size() == 3,
		"the new cross-section has 3 bands (%d)" % ed.doc.cross_section().size())
	_check(ed.doc.materials().size() == 3,
		"the new material table has 3 materials (%d)" % ed.doc.materials().size())
	_check(ed.doc.terrain_profiles().size() >= 1,
		"the new track has a terrain profile (%d)" % ed.doc.terrain_profiles().size())
	_check(ed.doc.biome_kinds().size() >= 1,
		"the new track has a biome kind (%d)" % ed.doc.biome_kinds().size())
	_check(ed.doc.rules(["structures"]).size() >= 1, "the new track has a guardrail")
	_check(FileAccess.file_exists("res://generated/tracks/gate_new.json"), "the new track is compiled")
	_check(FileAccess.file_exists("res://generated/minimap/gate_new.json"),
		"the new minimap is compiled")
	var listed := false
	for i in ed._track_picker.item_count:
		if str(ed._track_picker.get_item_text(i)) == "gate_new":
			listed = true
	_check(listed, "the track picker lists the new track (%d items)" % ed._track_picker.item_count)
	await _wait_compile(ed)
	_check(ed.track_data != null and str(ed.track_data.id) == "gate_new",
		"the viewport built the new track (%s)" % (
			str(ed.track_data.id) if ed.track_data != null else "null"))

	# --- 收拾：删掉临时赛道（源文件 + 两份 json），回到 alpine_pass
	_cleanup_new_track_files("gate_new")
	ed._refresh_track_picker("alpine_pass")
	ed._open_track("alpine_pass")
	await _wait_compile(ed)
	_check(str(ed.doc.track_id) == "alpine_pass", "the editor is back on alpine_pass")


## 删掉新建测试留下的文件（源文件 + 编译产物）
func _cleanup_new_track_files(id: String) -> void:
	for p in ["res://source/tracks/%s.yaml" % id,
			"res://generated/tracks/%s.json" % id,
			"res://generated/minimap/%s.json" % id]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


## 拿一段 YAML 文本去编译（文件名 = track_id，编译器要求 id 和文件名一致）
func _compile_template(text: String, track_id: String) -> String:
	var tmp := "user://editor_gate/%s.yaml" % track_id
	DirAccess.make_dir_recursive_absolute("user://editor_gate")
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	f.store_string(text)
	f.close()
	var out: Array = []
	var code := OS.execute("node", [
		ProjectSettings.globalize_path("res://tools/compile_tracks.mjs"),
		"--in", ProjectSettings.globalize_path(tmp),
		"--out", ProjectSettings.globalize_path("user://editor_gate/%s.json" % track_id),
		"--quiet"], out, true)
	var msg := "\n".join(PackedStringArray(out)).strip_edges()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
	return "" if code == 0 else msg


## 这一组是「代码审查」挖出来的问题的回归用例 —— 每条都对应一个具体的坑。
func _check_editor_fixes(ed) -> void:
	# --- 群系密度（biome kinds）要能改
	# kinds 写在块映射里（farmland: { trees: 8, … }），不是序列条目 ——
	# 走通用规则读写口会一个都找到，改了等于没改。
	ed._set_tab(2)
	await _frames(3)
	ed._select_kind("farmland")
	await _frames(3)
	var kind_before := str((ed.doc.biome_kinds()[0] as Dictionary)["values"].get("trees", ""))
	ed._on_field_changed("trees", "77")
	await _frames(3)
	var kind_after := str((ed.doc.biome_kinds()[0] as Dictionary)["values"].get("trees", ""))
	_check(kind_after == "77", "the biome density is editable (%s -> %s)" % [kind_before, kind_after])
	ed._toolbar("UNDO")
	await _frames(3)

	# --- 点一个群系段，别把群系 kind 的字段留着
	ed._select_kind("farmland")
	await _frames(2)
	ed._select_rule(2, 0)
	await _frames(2)
	var seg_before := float((ed.doc.biome_segments()[0] as Dictionary)["s0"])
	ed._on_field_changed("s0", "%.1f" % (seg_before + 25.0))
	await _frames(3)
	var seg_after := float((ed.doc.biome_segments()[0] as Dictionary)["s0"])
	_check(is_equal_approx(seg_after, seg_before + 25.0),
		"picking a biome segment edits the segment (%s)" % str(seg_after))
	ed._toolbar("UNDO")
	await _frames(3)

	# --- 切分类之后右侧面板要跟着换
	ed._set_tab(0)
	await _frames(3)
	ed._select_point(3)
	await _frames(3)
	ed._set_tab(3)
	await _frames(3)
	var keys: Array = []
	for k: String in ed._field_types.keys():
		keys.append(k)
	_check(not keys.has("x"), "the property panel switched to the new category (%s)" % str(keys))

	# --- 撤销之后右侧面板要跟着回退
	ed._set_tab(0)
	await _frames(3)
	ed._select_point(3)
	await _frames(3)
	ed._on_field_changed("x", "123.5")
	await _frames(3)
	ed._toolbar("UNDO")
	await _frames(3)
	var vals: Dictionary = ed._form.values()
	var shown := str(vals.get("x", ""))
	_check(shown != "123.5", "the property panel shows the undone value (%s)" % shown)

	# --- 支线 / 建筑群的时间轴拖两端也要有用
	ed._set_tab(6)
	await _frames(3)
	if ed.doc.branches().size() > 0:
		ed._on_interval_drag_started(0)
		ed._on_interval_resized(0, 40.0, 200.0)
		await _frames(3)
		var br: Dictionary = ed.doc.branches()[0]
		_check(is_equal_approx(float(br["from_s"]), 40.0), "the branch timeline rewrote from_s (%s)" % str(br["from_s"]))
		_check(is_equal_approx(float(br["to_s"]), 200.0), "the branch timeline rewrote to_s (%s)" % str(br["to_s"]))
		ed._toolbar("UNDO")
		await _frames(3)
	ed._set_tab(7)
	await _frames(3)
	if ed.doc.settlements().size() > 0:
		ed._on_interval_drag_started(0)
		ed._on_interval_resized(0, 30.0, 150.0)
		await _frames(3)
		var st: Dictionary = ed.doc.settlements()[0]
		_check(is_equal_approx(float(st["from_s"]), 30.0), "the settlement timeline rewrote from_s (%s)" % str(st["from_s"]))
		ed._toolbar("UNDO")
		await _frames(3)

	# --- 数值字段和自由文本要拦下来
	ed._set_tab(4)
	await _frames(3)
	ed._select_rule(4, 0)
	await _frames(3)
	var props_before := str(ed.doc.text())
	ed._on_field_changed("spacing", "not_a_number")
	await _frames(3)
	_check(ed.doc.text() == props_before, "a non-numeric value is not written into the YAML")
	ed._on_field_changed("model", "lamp, evil: 1")
	await _frames(3)
	_check(ed.doc.text() == props_before, "a value with YAML punctuation is not written into the YAML")

	# --- 地形右键加点：坐标要对、缩进要对、文件还得能编过
	ed._set_tab(1)
	await _frames(3)
	ed._select_profile("farm_l")
	await _frames(3)
	var n_before: int = ed.doc.profile_breaks("farm_l").size()
	var idx: int = ed._profile_view._insert_at(10.0, -3.0)
	ed._on_break_added(idx, 10.0, -3.0)
	await _frames(3)
	var bs: Array = ed.doc.profile_breaks("farm_l")
	_check(bs.size() == n_before + 1, "the right-click added a slope break (%d -> %d)" % [n_before, bs.size()])
	var found := false
	for b: Dictionary in bs:
		if is_equal_approx(float(b["out"]), 10.0) and is_equal_approx(float(b["dz"]), -3.0):
			found = true
	_check(found, "the added slope break is at the mouse position")
	# 同一侧的其他剖面也要跟着加 —— 坡折点数必须一致，否则混不出缝
	var cliff_n: int = ed.doc.profile_breaks("cliff_l").size()
	_check(cliff_n == bs.size(), "the other profile on the same side got a break too (%d)" % cliff_n)
	var broken := _compile_text(str(ed.doc.text()))
	_check(broken == "", "the description still compiles after adding a slope break (%s)" % broken)
	ed._toolbar("UNDO")
	await _frames(3)

	# --- 在最后一个控制点上按 Insert 不能越界
	ed._set_tab(0)
	await _frames(3)
	var last: int = ed.doc.route_points().size() - 1
	ed._select_point(last)
	await _frames(3)
	ed._insert_point()
	await _frames(3)
	_check(ed.doc.route_points().size() == last + 2,
		"inserting after the last control point works (%d -> %d)" % [last, ed.doc.route_points().size()])
	ed._delete_point()
	await _frames(3)

	# --- 编不过的描述不能落盘
	#
	# 守卫在控制器的 _save() 里（先编一遍再写），所以要走控制器那条路。
	# 文档的路径临时指到 user:// 下，别碰真的源文件。
	var tmp := "user://editor_gate/gate_track.yaml"
	DirAccess.make_dir_recursive_absolute("user://editor_gate")
	var src := FileAccess.open("res://source/tracks/straight_test.yaml", FileAccess.READ)
	if src != null:
		var original := src.get_as_text()
		src.close()
		var out := FileAccess.open(tmp, FileAccess.WRITE)
		out.store_string(original)
		out.close()
		ed.doc.load_path(tmp, "gate_track")
		ed.doc.yaml.load_text("id: broken\nroutes:\n  - control_points:\n      - { pos: [0, 0, 0], width: 8.0\n")
		ed._save()
		await _frames(4)
		var back := FileAccess.open(tmp, FileAccess.READ)
		var after := back.get_as_text() if back != null else ""
		if back != null:
			back.close()
		_check(after == original, "a description that does not compile is not written to disk")
		_dir_access_remove(tmp)
		# 把编辑器放回正常的赛道，后面的检查还要用它
		ed._open_track("alpine_pass")
		await _wait_preview(ed)


func _dir_access_remove(p: String) -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


## 拿一段 YAML 文本去编译。返回空串 = 编过了；否则是错误信息。
##
## 临时文件的名字要跟描述里的 id 一致 —— 编译器会校验这个
## （文件名是 probe、描述里写 alpine_pass，它会拒绝）。
func _compile_text(text: String, track_id := "alpine_pass") -> String:
	var tmp := "user://editor_gate/%s.yaml" % track_id
	DirAccess.make_dir_recursive_absolute("user://editor_gate")
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	f.store_string(text)
	f.close()
	var out: Array = []
	var code := OS.execute("node", [
		ProjectSettings.globalize_path("res://tools/compile_tracks.mjs"),
		"--in", ProjectSettings.globalize_path(tmp),
		"--out", ProjectSettings.globalize_path("user://editor_gate/%s.json" % track_id),
		"--quiet"], out, true)
	var msg := "\n".join(PackedStringArray(out)).strip_edges()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
	return "" if code == 0 else msg


## 编译失败时状态栏要说出**哪一行**错了；改好了之后那条报错也得消失。
##
## 这两条对应两个真会踩的坑：
##   * 编译器的报错走 stderr，OS.execute 默认不收 stderr —— 不开
##     read_stderr，编辑器里只有「编译失败」四个字，具体错在哪得去终端翻。
##   * 编译消息和一般状态挤在同一个字段里的话，编译失败过一次之后，
##     下一次编译成功也抹不掉那条报错 —— 用户会一直看着一句不成立的报错。
func _check_compile_error(ed) -> void:
	var good := str(ed.doc.text())
	# 恢复用的这份必须是能编过的 —— 前面那些拖动测试改过控制点，
	# 垂直拖动还把路线拉长过（地形只铺到 3933 m，路线会变成 4156 m，
	# 编译器会拒）。所以先撤销到干净状态再拿基准文本。
	while ed.doc.can_undo():
		ed.doc.undo()
	good = str(ed.doc.text())
	# 一个括号没闭上的 YAML —— 解析器会报错并返回退出码 1
	ed.doc.yaml.load_text("id: broken\nroutes:\n  - control_points:\n      - { pos: [0, 0, 0], width: 8.0\n")
	ed._schedule_preview()
	await _wait_compile(ed)
	_check(str(ed._compile_msg).begins_with("编译失败"), "a broken description reports a compile failure")
	_check(str(ed._compile_msg).length() > len("编译失败："),
		"the compile failure says what went wrong (%s)" % str(ed._compile_msg))
	ed.doc.yaml.load_text(good)
	ed._schedule_preview()
	await _wait_compile(ed)
	_check(str(ed._compile_msg) == "", "the compile failure message clears once the description is fixed (msg=%s dirty=%s)" % [
		str(ed._compile_msg), str(ed._preview_dirty)])


## 等一次预览重编译跑完（防抖 0.3 s，按物理时间算）
func _wait_compile(ed) -> void:
	for i in 400:
		await physics_frame
		if not ed._preview_dirty:
			return


## 从主菜单点进去 —— 真的换场景，不只是菜单项在不在
func _check_scene_switch() -> void:
	if _ed != null and is_instance_valid(_ed):
		_ed.queue_free()
		_ed = null
		await _frames(3)
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	if main_scene == null:
		_check(false, "the main scene loads")
		return
	var main = main_scene.instantiate()
	get_root().add_child(main)
	# change_scene_to_file 换的是「当前场景」，得先把它设上
	current_scene = main
	await _frames(10)
	main._open_map_editor()
	for i in 120:
		await process_frame
		if current_scene != null and str(current_scene.name) == "TrackEditor":
			break
	var landed := current_scene != null and str(current_scene.name) == "TrackEditor"
	_check(landed, "the Map Editor button switches to the editor scene (%s)" % [
		str(current_scene.name) if current_scene != null else "null"])
	if landed:
		_check(current_scene.doc != null, "the editor scene opened a track")
		_check(current_scene.doc != null and str(current_scene.doc.track_id) != "",
			"the editor scene shows a track (%s)" % [
			str(current_scene.doc.track_id) if current_scene.doc != null else ""])


## 主菜单里的入口 —— 这是玩家进编辑器的第一道门
func _check_menu_entry() -> void:
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	_check(main_scene != null, "the main scene loads")
	if main_scene == null:
		return
	var main = main_scene.instantiate()
	get_root().add_child(main)
	await _frames(20)
	var menu = main.main_menu
	_check(menu != null, "the main menu is built")
	if menu == null:
		return
	var item = _find_node(menu, "MapEditor")
	_check(item != null, "the main menu has a Map Editor item")
	if item != null:
		# 菜单条的文字不在 Button.text 上 —— 是单独摆的一个 Label 子节点。
		var label := _find_label_text(item)
		_check(label != "", "the Map Editor item has a label (%s)" % label)
		_check(not label.contains("menu."), "the Map Editor label is translated (%s)" % label)
	_check(menu.map_editor_requested.get_connections().size() >= 1, "the Map Editor item is wired up")
	# 三种语言都要有这句文案，缺一种就有一个语言下显示成 key
	for code in ["en", "zh_CN", "ja"]:
		_check(I18n.table(code).has("menu.map_editor"), "%s has the menu.map_editor text" % code)
	main.queue_free()
	await _frames(2)


## 按名字递归找节点
func _find_node(root: Node, node_name: String) -> Node:
	if root.name == node_name:
		return root
	for c in root.get_children():
		var hit := _find_node(c, node_name)
		if hit != null:
			return hit
	return null


## 视口里的布景：护栏、桥隧、路灯、房子、树都得真的在，而且数量和规则
## 算出来的一样（规则说该有几盏灯，视口里就得有几盏）。
##
## 这一条挡的是「接进来了一半」—— 比如道具忘了建，视口里静悄悄地什么
## 都没有，门禁却看不出来。
func _check_scenery(ed) -> void:
	if ed.track_data == null:
		_check(false, "the viewport has a track to build scenery from")
		return
	var td: TrackData = ed.track_data
	# 视口里的东西：MultiMesh 按名字前缀数实例，网格按名字前缀数节点。
	# 植被挂在另一棵树下 —— 地面没动的时候它不重撒。
	var instances := {}
	var meshes := {}
	for root in [ed._road_root, ed._vegetation_root]:
		for child in root.get_children():
			var node := child as Node3D
			if node == null:
				continue
			var node_name := str(node.name)
			if node is MultiMeshInstance3D:
				var mmi := node as MultiMeshInstance3D
				if mmi.multimesh == null:
					continue
				var key := node_name.get_slice("_", 0)
				instances[key] = int(instances.get(key, 0)) + mmi.multimesh.instance_count
			elif node is MeshInstance3D:
				var key2 := _stem(node_name)
				meshes[key2] = int(meshes.get(key2, 0)) + 1

	# --- 道具（路灯、标牌、隔离墩……）：地面上的 + 跨在路上的
	var props := PropsClass.build(td)
	var prop_total := _instance_total(props.get("instances", {}))
	_check(prop_total > 0, "the track has props to place (%d)" % prop_total)
	var prop_shown := int(instances.get("Prop", 0)) + int(instances.get("Gantry", 0))
	_check(prop_shown == prop_total,
		"the viewport holds the %d props of the rules (it holds %d)" % [prop_total, prop_shown])

	# --- 建筑群（房子）
	var settlement := SettlementsClass.build(td)
	var house_total := _instance_total(settlement.get("instances", {}))
	_check(house_total > 0, "the track has houses to place (%d)" % house_total)
	_check(int(instances.get("Building", 0)) == house_total,
		"the viewport holds the %d houses of the rules (it holds %d)" % [
			house_total, int(instances.get("Building", 0))])

	# --- 群系的植物
	var scatter := ScatterClass.build(td)
	var plant_total := _instance_total(scatter.get("instances", {}))
	_check(plant_total > 0, "the track has plants to scatter (%d)" % plant_total)
	_check(int(instances.get("Vegetation", 0)) == plant_total,
		"the viewport holds the %d plants of the biomes (it holds %d)" % [
			plant_total, int(instances.get("Vegetation", 0))])

	# --- 护栏和桥隧：扫出来的网格
	var structures := StructuresClass.build(td)
	var struct_total: int = (structures.get("meshes", []) as Array).size()
	_check(struct_total > 0, "the track has a guardrail to sweep (%d meshes)" % struct_total)
	_check(int(meshes.get("StructureMesh", 0)) == struct_total,
		"the viewport holds the %d guardrail meshes (it holds %d)" % [
			struct_total, int(meshes.get("StructureMesh", 0))])
	var feats := FeaturesClass.build(td)
	var feat_total: int = (feats.get("meshes", []) as Array).size()
	_check(feat_total > 0, "the track has a bridge or a tunnel (%d meshes)" % feat_total)
	_check(int(meshes.get("FeatureMesh", 0)) == feat_total,
		"the viewport holds the %d bridge / tunnel meshes (it holds %d)" % [
			feat_total, int(meshes.get("FeatureMesh", 0))])
	# 隧道里的灯也得在（一条黑漆漆的隧道看不出是隧道）
	var light_total: int = (feats.get("lights", []) as Array).size()
	var light_shown := 0
	for child in ed._road_root.get_children():
		if child is OmniLight3D:
			light_shown += 1
	_check(light_shown == light_total,
		"the viewport holds the %d tunnel lights (it holds %d)" % [light_total, light_shown])


## 植被的落点只跟着**地面**走：地面没动，树就还在原地 —— 编辑器认得出
## 这一点，才不会每改一个道具就把两万多棵树重撒一遍。
##
## 键比的是**值**：同一份数据算两次得一样，换一条赛道得不一样。
func _check_vegetation_reuse(ed) -> void:
	if ed.track_data == null:
		return
	var key: Array = ed._ground_key
	_check(key.size() > 0, "the ground key has something in it (%d)" % key.size())
	_check(ed._ground_key_of(ed.track_data) == key,
		"the ground key of the same track is the same")
	var other: TrackData = TrackData.load_file(
		"res://generated/tracks/straight_test.json", "straight_test")
	if other != null:
		_check(ed._ground_key_of(other) != key,
			"another track has another ground key")
	else:
		_check(false, "the other track loads")


## 视角：WASD 得跟着视线走。
##
## 这台相机站在 target 的**后面**（位置 = target - dir × distance），视线是
## +Z、屏幕右是 -X —— 写死 Vector3.FORWARD / Vector3.RIGHT 的话四个方向
## 全是反的（按 W 往后退、按 D 往左飘），而且编译、门禁一条都不会红。
func _check_camera_direction(ed) -> void:
	var cam = ed.cam
	var home: Vector3 = cam.target
	var fwd: Vector3 = -cam.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	cam._keys[KEY_W] = true
	cam._process(0.1)
	cam._keys.erase(KEY_W)
	var moved: Vector3 = cam.target - home
	_check(moved.length() > 0.01, "W moves the camera target (%s)" % str(moved))
	_check(moved.normalized().dot(fwd) > 0.99,
		"W moves along the view direction (%s vs %s)" % [str(moved.normalized()), str(fwd)])
	var mid: Vector3 = cam.target
	var right: Vector3 = cam.global_transform.basis.x
	right.y = 0.0
	right = right.normalized()
	cam._keys[KEY_D] = true
	cam._process(0.1)
	cam._keys.erase(KEY_D)
	moved = cam.target - mid
	_check(moved.length() > 0.01 and moved.normalized().dot(right) > 0.99,
		"D moves toward the screen right (%s)" % str(moved.normalized()))
	# 放回原处 —— 后面的检查还要看视口
	cam.target = home
	cam._apply()


## 一组实例里的总数
func _instance_total(instances) -> int:
	var total := 0
	if not (instances is Dictionary):
		return 0
	var dict: Dictionary = instances
	for path in dict.keys():
		total += (dict[path] as Array).size()
	return total


## "RoadMesh12" → "RoadMesh"（去掉末尾的数字）
func _stem(node_name: String) -> String:
	var out := node_name
	while out.length() > 0:
		var last := out.substr(out.length() - 1, 1)
		if last < "0" or last > "9":
			break
		out = out.substr(0, out.length() - 1)
	return out


## 菜单条上的文字（MenuItem 用的是单独摆的 Label 子节点，不是 Button.text）
func _find_label_text(root: Node) -> String:
	for c in root.get_children():
		if c is Label:
			return str((c as Label).text)
		var deep := _find_label_text(c)
		if deep != "":
			return deep
	return ""


## 等几帧：编辑器是延迟重编译的，一帧不够。
func _frames(n: int) -> void:
	for i in n:
		await process_frame


## 等预览编出来（最多 400 个物理帧）。防抖是按物理时间算的，
## 所以要等物理帧，不是渲染帧。
func _wait_preview(ed) -> void:
	for i in 400:
		await physics_frame
		if ed.track_data != null:
			return


func _comment_lines(text: String) -> int:
	var n := 0
	for line in text.split("\n"):
		var s := line.strip_edges()
		if s.begins_with("#"):
			n += 1
	return n


func _changed_line_count(a: String, b: String) -> int:
	var la := a.split("\n")
	var lb := b.split("\n")
	var n := 0
	for i in range(maxi(la.size(), lb.size())):
		var x := la[i] if i < la.size() else "<none>"
		var y := lb[i] if i < lb.size() else "<none>"
		if x != y:
			n += 1
	return n
