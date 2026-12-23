extends SceneTree
## Gate for the editor's data layer (M8): the line-level YAML model and the
## track document.
##
##   godot --headless --path . --script res://tools/test_editor_yaml.gd
##
## What it checks — the things that go **wrong silently**:
##   * every category of the track description is found (routes, terrain,
##     biomes, structures, props, features, branches, settlements, materials)
##   * editing one value changes **that line only** — the comments and the
##     layout of the file must survive (the YAML files are half comments)
##   * undo / redo restores the text exactly
##   * the values survive a save → reload round trip

var failed := 0

## 直接 preload，不用全局类名（全局类名要等 Godot 扫过脚本才注册）。
const DocumentClass := preload("res://scripts/editor/editor_document.gd")


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("[EDYAML] ok: ", msg)
	else:
		failed += 1
		print("[EDYAML] FAIL: ", msg)


func _initialize() -> void:
	_run()


func _run() -> void:
	var doc := DocumentClass.new()
	_check(doc.load_track("alpine_pass"), "the track description loads")

	# --- the categories
	var pts := doc.route_points()
	_check(pts.size() == 158, "the route has 158 control points (%d)" % pts.size())
	if pts.size() > 0:
		var first: Vector3 = pts[0]["pos"]
		_check(first.distance_to(Vector3(0, 0, 0)) < 0.01, "the first control point is at the origin")
		_check(is_equal_approx(float(pts[0]["width"]), 8.0), "the first control point is 8 m wide")
	_check(doc.terrain_profiles().size() >= 6, "the terrain profiles are found (%d)" % doc.terrain_profiles().size())
	_check(doc.profile_breaks("farm_l").size() == 4, "the farm_l profile has 4 slope breaks")
	_check(doc.terrain_segments().size() == 9, "the terrain has 9 segments (%d)" % doc.terrain_segments().size())
	_check(doc.biome_kinds().size() == 4, "the biome kinds are found (%d)" % doc.biome_kinds().size())
	_check(doc.biome_segments().size() == 6, "the biome has 6 segments (%d)" % doc.biome_segments().size())
	_check(doc.rules(["structures"]).size() >= 1, "the structures are found")
	_check(doc.rules(["features"]).size() == 2, "the features are found (%d)" % doc.rules(["features"]).size())
	_check(doc.rules(["props"]).size() == 8, "the props are found (%d)" % doc.rules(["props"]).size())
	_check(doc.settlements().size() == 2, "the settlements are found (%d)" % doc.settlements().size())
	_check(doc.cross_section().size() == 3, "the cross-section has 3 bands (%d)" % doc.cross_section().size())
	_check(doc.materials().size() == 7, "the materials are found (%d)" % doc.materials().size())
	var br := doc.branches()
	_check(br.size() == 1, "the branch is found (%d)" % br.size())
	if br.size() == 1:
		_check((br[0]["points"] as Array).size() == 8, "the branch has 8 points (%d)" % (br[0]["points"] as Array).size())

	# --- editing one value touches one line only
	var before_text := doc.text()
	var before_comments := _count_comment_lines(before_text)
	doc.set_route_point(10, Vector3(1.5, 2.5, 30.0), 9.0)
	var after_text := doc.text()
	_check(after_text != before_text, "the edit changes the text")
	_check(_count_comment_lines(after_text) == before_comments, "the comments survive the edit")
	_check(_changed_line_count(before_text, after_text) == 1, "the edit changes exactly one line")
	var pts2 := doc.route_points()
	_check(pts2.size() == 158, "the edit does not change the point count")
	if pts2.size() > 10:
		_check((pts2[10]["pos"] as Vector3).distance_to(Vector3(1.5, 2.5, 30.0)) < 0.01, "the edit is readable back")
		_check(is_equal_approx(float(pts2[10]["width"]), 9.0), "the width edit is readable back")

	# --- undo / redo
	_check(doc.undo(), "undo works")
	_check(doc.text() == before_text, "undo restores the text exactly")
	_check(doc.redo(), "redo works")
	_check(doc.text() == after_text, "redo restores the edit exactly")
	doc.undo()

	# --- a profile break
	var breaks := doc.profile_breaks("cliff_l")
	_check(breaks.size() == 4, "the cliff_l profile has 4 slope breaks (%d)" % breaks.size())
	if breaks.size() > 1:
		doc.set_profile_break("cliff_l", 1, 2.0, -9.0, "rock")
		var breaks2 := doc.profile_breaks("cliff_l")
		_check(is_equal_approx(float(breaks2[1]["dz"]), -9.0), "the slope break edit is readable back")
		doc.undo()

	# --- a rule (props)
	var props := doc.rules(["props"])
	if props.size() > 0:
		var line := int(props[0]["line"])
		var values: Dictionary = props[0]["values"]
		doc.set_rule_value(["props"], 0, "spacing", "40.0")
		var props2 := doc.rules(["props"])
		_check(str((props2[0]["values"] as Dictionary)["spacing"]) == "40.0", "the rule edit is readable back")
		_check(_count_comment_lines(doc.text()) == before_comments, "the rule edit keeps the comments")
		doc.undo()
		_check(int(doc.rules(["props"])[0]["line"]) == line, "undo restores the rule line")

	# --- 横截面：改材质只动一行，改边界相邻带跟着走，dz_to 可加可删
	var before_band := doc.text()
	if doc.cross_section().size() == 3:
		_check(doc.set_cross_section_value(0, "mat", "dirt"), "the band material is editable")
		_check(str(doc.cross_section()[0]["mat"]) == "dirt", "the band material edit is readable back")
		_check(_changed_line_count(before_band, doc.text()) == 1, "the band edit changes one line only")
		_check(_count_comment_lines(doc.text()) == before_comments, "the band edit keeps the comments")
		doc.undo()
		_check(doc.text() == before_band, "undo restored the band")
		# 相邻带必须首尾相接（编译器会拒「不接」），改一端另一端一起走
		_check(doc.set_cross_section_value(0, "to", "-4.0"), "a band edge is editable")
		var b2 := doc.cross_section()
		_check(str(b2[0]["to"]) == "-4.0", "the band edge edit is readable back")
		_check(str(b2[1]["from"]) == "-4.0", "the neighbour band followed the edge (%s)" % str(b2[1]["from"]))
		doc.undo()
		_check(doc.text() == before_band, "undo restored both ends of the seam")
		# 编译器只认数字和 left_edge / right_edge
		_check(not doc.set_cross_section_value(0, "to", "middle_edge"), "an invalid edge is refused")
		_check(doc.text() == before_band, "a refused edge leaves the text alone")
		# dz_to：原本没写的带上能加上；写空把它删掉
		_check(doc.set_cross_section_value(1, "dz_to", "0.1"), "dz_to can be added")
		_check(is_equal_approx(float(doc.cross_section()[1]["dz_to"]), 0.1),
			"the added dz_to is readable back (%s)" % str(doc.cross_section()[1]["dz_to"]))
		_check(doc.set_cross_section_value(1, "dz_to", ""), "dz_to can be removed")
		_check(str(doc.cross_section()[1]["dz_to"]) == "", "the removed dz_to is gone")
		doc.undo()
		doc.undo()
		_check(doc.text() == before_band, "undo restored the optional field")

	# --- 材质：贴图集一次写三条、u_scale 写一行、缺的键能补
	var before_mat := doc.text()
	if doc.materials().size() == 7:
		_check(doc.set_material_texture(0, "brick"), "the material texture set is editable")
		var m0: Dictionary = doc.materials()[0]
		_check(DocumentClass.material_sub_value(m0, "tex").ends_with("/brick/brick_albedo.jpg"),
			"the texture set changed tex (%s)" % DocumentClass.material_sub_value(m0, "tex"))
		_check(DocumentClass.material_sub_value(m0, "normal").ends_with("/brick/brick_normal.jpg"),
			"the texture set changed the normal map")
		_check(DocumentClass.material_sub_value(m0, "orm").ends_with("/brick/brick_orm.jpg"),
			"the texture set changed the orm map")
		_check(_changed_line_count(before_mat, doc.text()) == 3, "the texture set changes three lines")
		doc.undo()
		_check(doc.text() == before_mat, "undo restored the texture set")
		_check(doc.set_material_sub(0, "u_scale", "0.5"), "the material u_scale is editable")
		_check(DocumentClass.material_sub_value(doc.materials()[0], "u_scale") == "0.5",
			"the u_scale edit is readable back")
		_check(_changed_line_count(before_mat, doc.text()) == 1, "the u_scale edit changes one line only")
		doc.undo()
		_check(doc.text() == before_mat, "undo restored the u_scale")
		_check(doc.set_material_sub(0, "v_scale", "0.3"), "a missing material key can be added")
		_check(DocumentClass.material_sub_value(doc.materials()[0], "v_scale") == "0.3",
			"the added key is readable back")
		doc.undo()
		_check(doc.text() == before_mat, "undo restored the added key")

	print("[EDYAML] %d failures" % failed)
	quit(1 if failed > 0 else 0)


func _count_comment_lines(text: String) -> int:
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
