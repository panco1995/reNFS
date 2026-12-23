class_name TrackEditor
extends Node
## 可视化地图编辑器（M8）。
##
## 在游戏里跑的一个独立场景：左边是分类和条目，右边是属性表单，底下是时间轴
## （规则类）或 2D 剖面图（地形），中间是 3D 视口。
##
## 数据流：
##   source/tracks/<id>.yaml  ←→  EditorDocument（行级模型，改动按行补丁）
##        ↓ 保存 / 预览
##   node tools/compile_tracks.mjs  →  compiled json  →  TrackData（3D 预览）
##
## 预览走的是**临时副本**：编辑中的 YAML 写到 user:// 下的临时文件，编译到临时
## json，再读回来建 3D —— 源文件只有按「保存」才会动。

const DocumentClass := preload("res://scripts/editor/editor_document.gd")
const CameraClass := preload("res://scripts/editor/editor_camera.gd")
const OverlayClass := preload("res://scripts/editor/editor_overlay.gd")
## 布景（道具 / 建筑 / 植物）的节点构建 —— 和比赛共用同一套，
## 所以编辑器里看到的布景就是游戏里跑出来的那一份。
const SceneryClass := preload("res://scripts/game/track_scenery.gd")

const COMPILER := "res://tools/compile_tracks.mjs"
const TMP_DIR := "user://editor_tmp"
## 赛道描述目录与新建地图用的骨架模板（模板放仓库里、门禁也编它 ——
## 埋在脚本字符串里的模板会在编译器加校验之后悄悄过期）。
const TRACK_DIR := "res://source/tracks"
const TEMPLATE_PATH := "res://source/templates/minimal.yaml"
## 停手多久之后才重编译预览（秒）。路面和地形的重建要几百毫秒，
## 拖动的时候每一帧都重建会卡得没法用。
const PREVIEW_DEBOUNCE := 0.3

enum Tab { ROUTE, TERRAIN, BIOMES, STRUCTURES, PROPS, FEATURES, BRANCHES, SETTLEMENTS, CROSS_SECTION, MATERIALS }

const TAB_NAMES := {
	Tab.ROUTE: "路线",
	Tab.TERRAIN: "地形",
	Tab.BIOMES: "群系",
	Tab.STRUCTURES: "结构件",
	Tab.PROPS: "道具",
	Tab.FEATURES: "特征",
	Tab.BRANCHES: "支线",
	Tab.SETTLEMENTS: "建筑群",
	Tab.CROSS_SECTION: "横截面",
	Tab.MATERIALS: "材质",
}

var doc: EditorDocument = null
var track_data: TrackData = null
var cam: EditorCamera = null

var _tab: int = Tab.ROUTE
var _selected := -1              ## 当前分类里的第几项
var _selected_point := -1        ## 路线分类里选中的控制点
var _selected_kind := ""         ## 群系分类里选中的群系 kind（区别于群系段）
var _profile := ""               ## 地形分类里当前剖面
var _profile_side := "left"
var _route_points: Array = []    ## 控制点（来自 YAML）
var _point_world: Array = []     ## 控制点对应的屏幕坐标（每帧刷新）
var _dragging := false
var _drag_moved := false
var _drag_snapshot := false      ## 拖动开始时压过一次撤销栈没有
var _status := ""
var _compile_msg := ""        ## 编译结果（成功 / 失败）；空 = 没有编译消息
var _preview_dirty := false
var _preview_wait := 0.0
var _last_cam_dist := -1.0
var _applying := false           ## 正在把表单的值写回文档（防自激）
var _profile_snapshot_taken := false  ## 这一次拖动坡折点压过撤销栈没有
var _num_ok := true              ## 上一次 _parse_num 解析成功没有
var _field_types := {}          ## key -> "num" / "text" / "enum"（表单字段的类型）
var _interval_snapshot_taken := false  ## 这一次拖时间轴压过撤销栈没有
var _texture_sets_cache: Array = []    ## 素材库里有哪些贴图集（进编辑器扫一次）

var _world: Node3D
var _road_root: Node3D
var _vegetation_root: Node3D
var _poly_mi: MeshInstance3D
var _markers: Node3D
var _overlay = null
## 上一页的植被是撒在什么地面上的 —— 地面没动，树就还在原地。
var _ground_key: Array = []

var _ui: CanvasLayer
var _status_label: Label
var _hint_label: Label
var _item_box: VBoxContainer
var _form: EditorForm
var _timeline: EditorTimeline
var _profile_view: EditorProfile
var _tab_buttons: Array = []
var _track_picker: OptionButton
var _new_dialog: Control
var _new_id_edit: LineEdit
var _new_error_label: Label


func _ready() -> void:
	# 刻意**不**调 WindowHelper.hide_offscreen()：那是门禁用的
	# （把窗口挪到所有屏幕之外，免得在用户面前弹窗）。
	# 编辑器是玩家自己从主菜单点进来的，窗口得留在屏幕上。
	doc = DocumentClass.new()
	_build_world()
	_build_ui()
	DirAccess.make_dir_recursive_absolute(TMP_DIR)
	var ids := _track_ids()
	if ids.is_empty():
		_status = "source/tracks 里没有赛道描述"
		return
	_track_picker.select(0)
	_open_track(str(ids[0]))


func _track_ids() -> Array:
	var ids: Array = []
	var dir := DirAccess.open(TRACK_DIR)
	if dir == null:
		return ids
	for f in dir.get_files():
		if f.ends_with(".yaml"):
			ids.append(f.get_basename())
	ids.sort()
	return ids


# ---------------------------------------------------------------- 场景

func _build_world() -> void:
	_world = Node3D.new()
	_world.name = "EditorWorld"
	add_child(_world)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("10161c")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.62, 0.72)
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var we := WorldEnvironment.new()
	we.environment = env
	_world.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -34, 0)
	sun.light_energy = 1.1
	sun.shadow_enabled = false
	_world.add_child(sun)

	# 真的路面和地形挂在这儿 —— 重编译时整棵换掉
	_road_root = Node3D.new()
	_road_root.name = "RoadRoot"
	_world.add_child(_road_root)

	# 植被单独一棵 —— 地面没动的时候不用重撒（撒一次半秒），
	# 所以它不能跟着 _road_root 一起换掉。
	_vegetation_root = Node3D.new()
	_vegetation_root.name = "VegetationRoot"
	_world.add_child(_vegetation_root)

	# 控制点折线：实时更新，拖动时立刻看得出路线怎么变
	_poly_mi = MeshInstance3D.new()
	_poly_mi.name = "PolyRibbon"
	_world.add_child(_poly_mi)

	# 控制点折线的材质
	var pmat := StandardMaterial3D.new()
	pmat.vertex_color_use_as_albedo = true
	pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_poly_mi.material_override = pmat

	_markers = Node3D.new()
	_markers.name = "Markers"
	_world.add_child(_markers)

	cam = CameraClass.new()
	cam.name = "EditorCamera"
	_world.add_child(cam)


# ---------------------------------------------------------------- 界面

func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.name = "UI"
	add_child(_ui)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(root)

	# 控制点的圆点画在 2D 层上（先加，后面加的面板盖着它）。
	# 3D 的球做不到「远看近看一样大」，圆点可以。
	_overlay = OverlayClass.new()
	_overlay.name = "Overlay"
	root.add_child(_overlay)

	# --- 顶栏
	var top := PanelContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_bottom = 44.0
	top.add_theme_stylebox_override("panel", RenfsUI.flat_box(
		Color("0b0f13"), Color("26323c"), 0, 0, Vector4(12, 6, 12, 6)))
	root.add_child(top)

	var bar := RenfsUI.hbox(10)
	top.add_child(bar)

	var title := RenfsUI.make_label("MAP EDITOR", 20, RenfsUI.C_ACCENT, 900, true)
	bar.add_child(title)

	_track_picker = OptionButton.new()
	_track_picker.add_theme_font_size_override("font_size", 13)
	for id in _track_ids():
		_track_picker.add_item(str(id))
	_track_picker.item_selected.connect(func(i: int):
		_open_track(_track_picker.get_item_text(i)))
	bar.add_child(_track_picker)

	bar.add_child(RenfsUI.make_label("　", 14))

	for spec: Array in [["NEW", "新建"], ["UNDO", "撤销"], ["REDO", "重做"], ["SAVE", "保存"], ["COMPILE", "编译"], ["RELOAD", "重载"], ["EXIT", "退出"]]:
		var b := Button.new()
		b.text = str(spec[1])
		b.add_theme_font_size_override("font_size", 13)
		b.custom_minimum_size = Vector2(56, 26)
		var key := str(spec[0])
		b.pressed.connect(func(): _toolbar(key))
		bar.add_child(b)

	_status_label = RenfsUI.make_label("", 12, RenfsUI.C_MUTED, 500)
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bar.add_child(_status_label)

	# --- 左栏：分类 + 条目
	var left := PanelContainer.new()
	left.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	left.offset_right = 250.0
	left.offset_top = 44.0
	left.offset_bottom = -180.0
	left.add_theme_stylebox_override("panel", RenfsUI.flat_box(
		Color("0b0f13"), Color("26323c"), 0, 0, Vector4(10, 8, 10, 8)))
	root.add_child(left)

	var left_box := RenfsUI.vbox(6)
	left.add_child(left_box)

	var tabs_grid := GridContainer.new()
	tabs_grid.columns = 2
	tabs_grid.add_theme_constant_override("h_separation", 4)
	tabs_grid.add_theme_constant_override("v_separation", 4)
	left_box.add_child(tabs_grid)
	for tab: int in [Tab.ROUTE, Tab.TERRAIN, Tab.BIOMES, Tab.STRUCTURES, Tab.PROPS, Tab.FEATURES, Tab.BRANCHES, Tab.SETTLEMENTS, Tab.CROSS_SECTION, Tab.MATERIALS]:
		var tb := Button.new()
		tb.text = str(TAB_NAMES[tab])
		tb.add_theme_font_size_override("font_size", 12)
		tb.custom_minimum_size = Vector2(104, 24)
		var tid := tab
		tb.pressed.connect(func(): _set_tab(tid))
		tabs_grid.add_child(tb)
		_tab_buttons.append(tb)

	left_box.add_child(RenfsUI.thick_line(RenfsUI.C_LINE))

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_box.add_child(scroll)
	_item_box = RenfsUI.vbox(2)
	_item_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_item_box)

	# --- 右栏：属性表单
	var right := PanelContainer.new()
	right.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	right.offset_left = -280.0
	right.offset_top = 44.0
	right.offset_bottom = -180.0
	right.add_theme_stylebox_override("panel", RenfsUI.flat_box(
		Color("0b0f13"), Color("26323c"), 0, 0, Vector4(10, 8, 10, 8)))
	root.add_child(right)

	var right_box := RenfsUI.vbox(6)
	right.add_child(right_box)
	right_box.add_child(RenfsUI.make_label("属性", 14, RenfsUI.C_ACCENT, 900))
	_form = EditorForm.new()
	_form.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_form.field_changed.connect(_on_field_changed)
	right_box.add_child(_form)

	# --- 底栏：时间轴 / 剖面
	var bottom := PanelContainer.new()
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_top = -180.0
	bottom.add_theme_stylebox_override("panel", RenfsUI.flat_box(
		Color("0b0f13"), Color("26323c"), 0, 0, Vector4(10, 6, 10, 6)))
	root.add_child(bottom)

	var bottom_box := RenfsUI.vbox(4)
	bottom.add_child(bottom_box)

	_timeline = EditorTimeline.new()
	_timeline.interval_selected.connect(_on_interval_selected)
	_timeline.interval_resized.connect(_on_interval_resized)
	_timeline.interval_drag_started.connect(_on_interval_drag_started)
	bottom_box.add_child(_timeline)

	_profile_view = EditorProfile.new()
	_profile_view.break_moved.connect(_on_break_moved)
	_profile_view.break_added.connect(_on_break_added)
	_profile_view.break_removed.connect(_on_break_removed)
	_profile_view.break_selected.connect(_on_break_selected)
	_profile_view.visible = false
	bottom_box.add_child(_profile_view)

	_hint_label = RenfsUI.make_label(
		"路线：左键点选 / 拖动控制点　Shift+拖动改高度　Insert 加点　Delete 删点　F 聚焦　　地形：拖坡折点　右键加点　Delete 删点　　视角：右键转　滚轮缩放　WASD 平移　Q/E 升降",
		11, RenfsUI.C_DIM, 500)
	bottom_box.add_child(_hint_label)

	_build_new_dialog(root)


# ---------------------------------------------------------------- 新建地图

## 「新建地图」的模态框：压暗全屏 + 居中面板 + 一个 id 输入框。
func _build_new_dialog(root: Control) -> void:
	_new_dialog = Control.new()
	_new_dialog.name = "NewDialog"
	_new_dialog.set_anchors_preset(Control.PRESET_FULL_RECT)
	_new_dialog.mouse_filter = Control.MOUSE_FILTER_STOP
	_new_dialog.visible = false
	root.add_child(_new_dialog)

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_new_dialog.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_new_dialog.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(400, 0)
	panel.add_theme_stylebox_override("panel", RenfsUI.flat_box(
		Color("0b0f13"), Color("2f3c47"), 0, 0, Vector4(16, 14, 16, 14)))
	center.add_child(panel)

	var box := RenfsUI.vbox(8)
	panel.add_child(box)
	box.add_child(RenfsUI.make_label("新建地图", 16, RenfsUI.C_ACCENT, 900))
	var info := RenfsUI.make_label(
		"会写入 source/tracks/<id>.yaml（400 m 直道 + 路面 + 地形 + 群系 + 护栏），并编译 generated/ 下的赛道与小地图 JSON。",
		11, RenfsUI.C_MUTED, 500)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(info)
	_new_id_edit = LineEdit.new()
	_new_id_edit.placeholder_text = "赛道 id（小写字母 / 数字 / 下划线，如 my_pass）"
	_new_id_edit.add_theme_font_size_override("font_size", 13)
	_new_id_edit.text_submitted.connect(func(_t: String): _on_new_track_confirm())
	box.add_child(_new_id_edit)
	_new_error_label = RenfsUI.make_label("", 11, Color("ff8c7a"), 500)
	_new_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_new_error_label)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	var cancel := Button.new()
	cancel.text = "取消"
	cancel.custom_minimum_size = Vector2(64, 26)
	cancel.add_theme_font_size_override("font_size", 13)
	cancel.pressed.connect(func(): _close_new_dialog())
	row.add_child(cancel)
	var create := Button.new()
	create.text = "创建"
	create.custom_minimum_size = Vector2(64, 26)
	create.add_theme_font_size_override("font_size", 13)
	create.pressed.connect(func(): _on_new_track_confirm())
	row.add_child(create)


func _open_new_dialog() -> void:
	if _new_dialog == null:
		return
	_new_id_edit.text = ""
	_new_error_label.text = ""
	_new_dialog.visible = true
	_new_id_edit.grab_focus()
	# 对话框开着的时候别让相机吃键盘 —— 在输入框里打 wasd 不该让相机乱飞
	if cam != null:
		cam.set_process_unhandled_input(false)
		cam._keys.clear()


func _close_new_dialog() -> void:
	if _new_dialog == null:
		return
	_new_dialog.visible = false
	_new_id_edit.release_focus()
	if cam != null:
		cam.set_process_unhandled_input(true)


func _new_dialog_open() -> bool:
	return _new_dialog != null and bool(_new_dialog.visible)


## 赛道 id 合不合法：小写字母开头，只含小写字母 / 数字 / 下划线，最长 32。
## 文件名 = id，编译器要求 YAML 里的 id 和文件名一致。
func _valid_track_id(id: String) -> bool:
	if id.length() < 1 or id.length() > 32:
		return false
	var first: String = id[0]
	if first < "a" or first > "z":
		return false
	for i in range(1, id.length()):
		var ch: String = id[i]
		if (ch < "a" or ch > "z") and (ch < "0" or ch > "9") and ch != "_":
			return false
	return true


## 对话框里点了「创建」（或按回车）：校验 → 造文件 → 编译 → 刷新下拉 → 打开
func _on_new_track_confirm() -> void:
	var id := _new_id_edit.text.strip_edges().to_lower()
	if id == "":
		_new_error_label.text = "先填一个赛道 id"
		return
	if not _valid_track_id(id):
		_new_error_label.text = "id 只能用小写字母开头、字母 / 数字 / 下划线，最长 32 个字符"
		return
	if FileAccess.file_exists("%s/%s.yaml" % [TRACK_DIR, id]):
		_new_error_label.text = "已经有一条叫 %s 的赛道了" % id
		return
	var err := _create_track(id)
	if err != "":
		_new_error_label.text = err
		return
	_close_new_dialog()
	_refresh_track_picker(id)
	_open_track(id)
	_status = "已新建 %s（还没登记 car_specs.gd，选图页看不到）" % id


## 按模板造一条新赛道。返回空串 = 成功，否则是给用户看的错误。
##
## **先拿临时文件试编译**：模板套出来的东西编不过（模板和编译器规则漂移了）就
## 什么也不写 —— source/tracks/ 下不留半成品。
func _create_track(id: String) -> String:
	var f := FileAccess.open(TEMPLATE_PATH, FileAccess.READ)
	if f == null:
		return "读不到模板 %s" % TEMPLATE_PATH
	var text := f.get_as_text()
	f.close()
	text = text.replace("__ID__", id).replace("__DISPLAY__", id)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TMP_DIR))
	var tmp_yaml := "%s/%s.yaml" % [TMP_DIR, id]
	var tmp_json := "%s/%s.json" % [TMP_DIR, id]
	var tf := FileAccess.open(tmp_yaml, FileAccess.WRITE)
	if tf == null:
		return "临时文件写不了（%s）" % tmp_yaml
	tf.store_string(text)
	tf.close()
	var out: Array = []
	var code := OS.execute("node", [ProjectSettings.globalize_path(COMPILER),
		"--in", ProjectSettings.globalize_path(tmp_yaml),
		"--out", ProjectSettings.globalize_path(tmp_json),
		"--quiet"], out, true)
	var output := "\n".join(PackedStringArray(out)).strip_edges()
	if code != 0:
		return "骨架编译失败：%s" % (_last_line(output) if output != "" else "（看终端）")
	var src := "%s/%s.yaml" % [TRACK_DIR, id]
	var wf := FileAccess.open(src, FileAccess.WRITE)
	if wf == null:
		return "写不进 %s（导出包里源文件是只读的）" % src
	wf.store_string(text)
	wf.close()
	# 正式编译：产出 generated/tracks/<id>.json + generated/minimap/<id>.json
	var real_out: Array = []
	var real_code := OS.execute("node", [ProjectSettings.globalize_path(COMPILER), id], real_out, true)
	var real_msg := "\n".join(PackedStringArray(real_out)).strip_edges()
	if real_code != 0:
		# 写进去的文件删掉，别在仓库里留下一条编不过的赛道
		DirAccess.remove_absolute(ProjectSettings.globalize_path(src))
		for p in ["res://generated/tracks/%s.json" % id, "res://generated/minimap/%s.json" % id]:
			if FileAccess.file_exists(p):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
		return "编译失败：%s" % (_last_line(real_msg) if real_msg != "" else "（看终端）")
	_compile_msg = ""
	return ""


## 重填顶栏的赛道下拉（新建之后要能看到新 id）
func _refresh_track_picker(select_id := "") -> void:
	if _track_picker == null:
		return
	_track_picker.clear()
	var ids := _track_ids()
	for id in ids:
		_track_picker.add_item(str(id))
	var idx := ids.find(select_id)
	if idx >= 0:
		_track_picker.select(idx)


# ---------------------------------------------------------------- 工具条

func _toolbar(key: String) -> void:
	match key:
		"NEW":
			_open_new_dialog()
		"UNDO":
			if doc.undo():
				_after_edit()
				# 面板也得跟着回退 —— 文档回到 0 了面板还显示 11.5，
				# 用户会以为撤销没生效。
				_refresh_form()
		"REDO":
			if doc.redo():
				_after_edit()
				_refresh_form()
		"SAVE":
			_save()
		"COMPILE":
			_compile_real(false)
		"RELOAD":
			_open_track(doc.track_id)
		"EXIT":
			get_tree().change_scene_to_file("res://scenes/main.tscn")


func _open_track(id: String) -> void:
	if not doc.load_track(id):
		_status = "打不开 %s" % id
		return
	_selected = -1
	_selected_point = -1
	_selected_kind = ""
	_status = ""
	_after_edit()
	cam.fit_points(_route_points)


## 改完东西：刷新点表、重画列表、重编译预览
func _after_edit() -> void:
	# 先刷新控制点表 —— 列表和 3D 手柄都从它取数据，
	# 顺序反了的话列表会显示上一帧的坐标。
	_route_points = doc.route_points()
	_rebuild_items()
	_schedule_preview()


# ---------------------------------------------------------------- 预览编译

func _recompile_preview() -> void:
	var tmp_yaml := "%s/%s.yaml" % [TMP_DIR, doc.track_id]
	var tmp_json := "%s/%s.json" % [TMP_DIR, doc.track_id]
	var f := FileAccess.open(tmp_yaml, FileAccess.WRITE)
	if f == null:
		_status = "临时文件写不了"
		return
	f.store_string(doc.text())
	f.close()

	var out: Array = []
	# read_stderr = true：编译器的报错走的是 stderr（console.error），
	# OS.execute 默认**不**收 stderr —— 不开这个开关，编辑器里只会看到
	# 「编译失败」四个字，具体哪一行错了得去终端翻。
	var code := OS.execute("node", [ProjectSettings.globalize_path(COMPILER),
		"--in", ProjectSettings.globalize_path(tmp_yaml),
		"--out", ProjectSettings.globalize_path(tmp_json),
		"--quiet"], out, true)
	var output := "\n".join(PackedStringArray(out)).strip_edges()
	if code != 0:
		_compile_msg = "编译失败：%s" % (_last_line(output) if output != "" else "（看终端）")
		# **不清空视口** —— 保留上一次能用的路面和地形。
		# 清掉的话，用户拖歪一个点（比如把控制点拉高，路线变得比
		# 地形覆盖的还长）整个地图就没了，只剩一条报错：
		# 既看不出错前是什么样，也没法对着地形改回来。
		# 控制点折线是实时重画的，错在哪一眼就能看出来。
		_build_poly_ribbon()
		return
	_compile_msg = ""
	track_data = TrackData.load_file(tmp_json, doc.track_id)
	_route_points = doc.route_points()
	_rebuild_view()
	_build_poly_ribbon()
	_build_handles()
	_build_markers()
	_timeline.set_track(track_data.length if track_data != null else 100.0)
	_refresh_intervals()


## 编译输出里最后一行（报错信息通常在最后）
func _last_line(text: String) -> String:
	var lines := text.split("\n")
	for i in range(lines.size() - 1, -1, -1):
		var l := str(lines[i]).strip_edges()
		if l != "":
			return l
	return ""


## 正式编译：写回源文件之后，把真的那条赛道也编译了
## 保存：写回源文件，然后把真的那条赛道也编译一遍。
##
## **先编一遍再落盘** —— 编不过就不写。
## 原来是「先存后编」：源文件先被覆盖，编译失败时文件已经是坏的了，
## 而编辑器里没有备份，「重载」只会把坏文件再读一遍。
func _save() -> void:
	_preview_dirty = false
	_recompile_preview()
	if _compile_msg.begins_with("编译失败"):
		return
	var res := doc.save()
	if not bool(res.get("ok", false)):
		_status = str(res.get("error", ""))
		return
	_compile_real(true)


## 正式编译：把真的那条赛道也编译一遍。
##
## saved = true 是「刚存过盘」，false 是只编译不存 —— 顶栏两个按钮
## 走的是同一个函数，文案要分得开。
func _compile_real(saved: bool) -> void:
	var out: Array = []
	var code := OS.execute("node", [ProjectSettings.globalize_path(COMPILER), doc.track_id], out, true)
	var output := "\n".join(PackedStringArray(out)).strip_edges()
	if code != 0:
		_compile_msg = "编译失败：%s" % (_last_line(output) if output != "" else "（看终端）")
		_status = ""
	else:
		_compile_msg = ""
		_status = ("已保存并编译：" if saved else "已编译：") + output


# ---------------------------------------------------------------- 3D
#
# 视口里有四样东西：
#   * 真的路面和地形 —— 直接用游戏那套构建代码（TrackBuilder / TrackTerrain），
#     所以编辑器里看到的就是游戏里跑出来的那张地图，不是另一张近似图。
#   * 真的布景 —— 护栏、桥隧、路灯标牌、房子、树，也是游戏那套构建代码
#     （TrackStructures / TrackFeatures / TrackProps / TrackSettlements /
#     TrackScatter）。要看到房子和路灯，看的就是这一层。
#   * 控制点的折线 —— 实时更新，拖动时立刻能看到路线怎么变。
#   * 控制点的球 —— 屏幕恒定大小，远看整条赛道时也点得到。

## 视口里的全部内容。重编译之后调一次 —— 贵（几百毫秒），所以做了防抖。
##
## 布景**不建碰撞**：编辑器里没有车跑，碰撞只会白费时间。
func _rebuild_view() -> void:
	for c in _road_root.get_children():
		_road_root.remove_child(c)
		c.queue_free()
	if track_data == null:
		return
	# --- 真的路面
	var road: Dictionary = TrackBuilder.build_road(track_data)
	var road_meshes: Array = road.get("meshes", [])
	for i in road_meshes.size():
		var mi := MeshInstance3D.new()
		mi.name = "RoadMesh%d" % i
		mi.mesh = road_meshes[i]
		_road_root.add_child(mi)
	# --- 真的地形
	if track_data.has_terrain():
		var terrain: Dictionary = TrackTerrain.build(track_data)
		var ground_meshes: Array = terrain.get("meshes", [])
		for i in ground_meshes.size():
			var tmi := MeshInstance3D.new()
			tmi.name = "TerrainMesh%d" % i
			tmi.mesh = ground_meshes[i]
			_road_root.add_child(tmi)
	# --- 路边的结构件（护栏）
	var structures := TrackStructures.build(track_data, false)
	var struct_meshes: Array = structures.get("meshes", [])
	for i in struct_meshes.size():
		var smi := MeshInstance3D.new()
		smi.name = "StructureMesh%d" % i
		smi.mesh = struct_meshes[i]
		_road_root.add_child(smi)
	# --- 桥和隧道：路从它们中间穿过去
	if track_data.has_features():
		var feats := TrackFeatures.build(track_data, false)
		var feat_meshes: Array = feats.get("meshes", [])
		for i in feat_meshes.size():
			var fmi := MeshInstance3D.new()
			fmi.name = "FeatureMesh%d" % i
			fmi.mesh = feat_meshes[i]
			_road_root.add_child(fmi)
		# 隧道里的灯 —— 一条亮着的隧道才看得出来是隧道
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
			_road_root.add_child(light)
			light_index += 1
	# --- 道具：路灯、标牌、隔离墩、围挡、路锥
	if track_data.has_props():
		var props := TrackProps.build(track_data)
		var split := SceneryClass.split_by_mount(props.get("instances", {}))
		var ground: Dictionary = split.get("ground", {})
		var gantry: Dictionary = split.get("gantry", {})
		SceneryClass.build(ground, "Prop", _road_root, false)
		SceneryClass.build(gantry, "Gantry", _road_root, false)
	# --- 建筑群：沿路的房子
	if track_data.has_settlements():
		var settlement := TrackSettlements.build(track_data)
		var houses: Dictionary = settlement.get("instances", {})
		SceneryClass.build(houses, "Building", _road_root, false)
	# --- 群系的植物：树、灌木、石头、草
	#
	# 撒一棵树要问一次「这儿斜不斜」，alpine_pass 上是两万多棵树 —— 半秒。
	# 而这些树只在**地面**动了之后才需要重撒：改了道具、护栏、桥隧、建筑群，
	# 地面一个字没动，树还在原地，把上一页的接着用就行。
	var key := _ground_key_of(track_data)
	if key != _ground_key:
		_ground_key = key
		for c in _vegetation_root.get_children():
			_vegetation_root.remove_child(c)
			c.queue_free()
		if track_data.has_biomes():
			var scatter := TrackScatter.build(track_data)
			var plants: Dictionary = scatter.get("instances", {})
			SceneryClass.build_vegetation(plants, _vegetation_root)


## 植被是撒在什么地面上的：路面、地形、群系、支线。
##
## 这四样一样没动，树的落点就一模一样；动了才需要重撒。
func _ground_key_of(td: TrackData) -> Array:
	return [str(td.id), td.route_samples(), td.terrain, td.biomes,
		td.branches, td.highways]


## 控制点折线：跟着控制点实时走，拖动时立刻看得出路线怎么变。
func _build_poly_ribbon() -> void:
	var mesh := ImmediateMesh.new()
	if _route_points.size() >= 2:
		# 世界恒定宽度（2.5 m）：比路面窄，是一条走在路面上的细线，
		# 不会把路面盖掉。
		var half := 1.25
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		mesh.surface_set_color(Color(0.83, 1.0, 0.25, 0.5))
		for i in _route_points.size():
			var p: Vector3 = (_route_points[i] as Dictionary)["pos"]
			var d := Vector3.FORWARD
			if i + 1 < _route_points.size():
				d = ((_route_points[i + 1] as Dictionary)["pos"] as Vector3) - p
			elif i > 0:
				d = p - ((_route_points[i - 1] as Dictionary)["pos"] as Vector3)
			d.y = 0.0
			if d.length() < 0.001:
				d = Vector3.FORWARD
			d = d.normalized()
			var right := Vector3(-d.z, 0.0, d.x)
			mesh.surface_add_vertex(p - right * half + Vector3(0, 0.35, 0))
			mesh.surface_add_vertex(p + right * half + Vector3(0, 0.35, 0))
		mesh.surface_end()
	_poly_mi.mesh = mesh


## 控制点的球。屏幕恒定大小 —— 固定世界尺寸的话，整条赛道缩到屏幕里
## 就只剩一个像素，点都点不到。
## 控制点变了 —— 重新取一遍点表（列表和 2D 圆点都从它取数据）
func _build_handles() -> void:
	_route_points = doc.route_points()


func _build_markers() -> void:
	for c in _markers.get_children():
		_markers.remove_child(c)
		c.queue_free()
	if track_data == null:
		return
	var entries := _interval_entries()
	# 标记盒只是提示位置，太密了既看不清也拖不动帧率 ——
	# 一条护栏横跨 4 km，按 12 m 一个能铺 300 多个盒。
	const MAX_MARKERS := 400
	var box_mesh := BoxMesh.new()
	box_mesh.size = Vector3.ONE
	var budget := MAX_MARKERS
	for e: Dictionary in entries:
		if budget <= 0:
			break
		var s0 := float(e.get("s0", 0.0))
		var s1 := float(e.get("s1", 0.0))
		var col: Color = e.get("color", Color("d4ff3f"))
		var steps := maxi(2, int((s1 - s0) / 12.0))
		steps = mini(steps, budget)
		budget -= steps
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = col
		for i in steps:
			var s := lerpf(s0, s1, float(i) / float(maxi(steps - 1, 1)))
			var p := track_data.point_at(s)
			var box := MeshInstance3D.new()
			box.mesh = box_mesh
			box.material_override = mat
			box.position = p + Vector3(0, 1.2, 0)
			_markers.add_child(box)
	_update_marker_scale()


## 标记盒是**世界恒定大小**（5 m）：远看整条赛道时它们小到看不见是应该的 ——
## 那时候要看的是时间轴；放大之后才看标记落在哪儿。
## 按屏幕恒定大小放大的话，一条护栏的 300 多个盒会连成一根管子。
func _update_marker_scale() -> void:
	for c in _markers.get_children():
		if c is MeshInstance3D:
			(c as MeshInstance3D).scale = Vector3(5.0, 5.0, 5.0)


# ---------------------------------------------------------------- 分类与列表

func _set_tab(tab: int) -> void:
	_tab = tab
	_selected = -1
	_selected_point = -1
	# 群系 kind 的选中要清掉 —— 不清的话，在群系分类里点一个「群系 farmland」
	# 再点「段 1」，右侧面板还是 kind 的字段，改「起点」改的是 kind。
	_selected_kind = ""
	_profile_view.visible = (tab == Tab.TERRAIN)
	# 横截面和材质不是沿路的区间，时间轴上没有它们的区间可画
	_timeline.visible = not (tab in [Tab.TERRAIN, Tab.CROSS_SECTION, Tab.MATERIALS])
	_rebuild_items()
	_refresh_intervals()
	_refresh_form()


func _rebuild_items() -> void:
	for c in _item_box.get_children():
		c.queue_free()
	match _tab:
		Tab.ROUTE:
			for i in _route_points.size():
				var pt: Dictionary = _route_points[i]
				var pp: Vector3 = pt["pos"]
				var text := "%3d  (%6.1f, %5.1f, %7.1f)  w%.1f" % [
					i, pp.x, pp.y, pp.z, float(pt["width"])]
				_add_item_button(text, func(): _select_point(i))
		Tab.TERRAIN:
			for p: Dictionary in doc.terrain_profiles():
				var pname := str(p["name"])
				_add_item_button("▸ " + pname, func(): _select_profile(pname))
			_add_item_button("＋ 新分段", func(): _status = "新建地形分段要在 YAML 里加 —— 编辑器现在只能改已有的")
		Tab.BIOMES:
			var segs := doc.biome_segments()
			for i in segs.size():
				var seg: Dictionary = segs[i]
				var text := "段 %d  %d~%d m  %s" % [
					i, int(seg["s0"]), int(seg["s1"]), str(seg["kind"])]
				_add_item_button(text, func(): _select_rule(Tab.BIOMES, i))
			for k in doc.biome_kinds():
				var kd: Dictionary = k
				_add_item_button("群系 " + str(kd["name"]), func(): _select_kind(str(kd["name"])))
		Tab.STRUCTURES:
			_add_rules(Tab.STRUCTURES, ["structures"], "结构件")
		Tab.PROPS:
			_add_rules(Tab.PROPS, ["props"], "道具")
		Tab.FEATURES:
			_add_rules(Tab.FEATURES, ["features"], "特征")
		Tab.BRANCHES:
			for b in doc.branches():
				var bd: Dictionary = b
				_add_item_button("支线 %s  %d~%d m（%d 点）" % [bd["id"], int(bd["from_s"]), int(bd["to_s"]),
					(bd["points"] as Array).size()], func(): _select_rule(Tab.BRANCHES, int(bd["index"])))
		Tab.SETTLEMENTS:
			_add_rules(Tab.SETTLEMENTS, ["settlements"], "建筑群")
		Tab.CROSS_SECTION:
			var bands := doc.cross_section()
			for i in bands.size():
				var band: Dictionary = bands[i]
				_add_item_button("%d  %s  %s → %s" % [i, str(band["mat"]),
					str(band["from"]), str(band["to"])],
					func(): _select_rule(Tab.CROSS_SECTION, i))
		Tab.MATERIALS:
			var mats := doc.materials()
			for i in mats.size():
				var mat: Dictionary = mats[i]
				var set_name := _texture_set_of(mat)
				_add_item_button("%s  %s" % [str(mat["name"]), set_name if set_name != "" else "自定义"],
					func(): _select_rule(Tab.MATERIALS, i))


func _add_rules(tab: int, path: Array, label: String) -> void:
	var list: Array = []
	if tab == Tab.SETTLEMENTS:
		list = doc.settlements()
	else:
		list = doc.rules(path)
	for i in list.size():
		var entry: Dictionary = list[i]
		var desc := ""
		if entry.has("values"):
			var vals: Dictionary = entry["values"]
			# String.join 只吃 PackedStringArray —— 生成器塞进去会炸，
			# 所以这里先攒成数组再拼。
			var parts := PackedStringArray()
			for k: String in vals.keys():
				parts.append("%s %s" % [k, str(vals[k])])
			desc = "  " + ", ".join(parts)
		else:
			desc = "  %d~%d m" % [int(entry.get("from_s", 0)), int(entry.get("to_s", 0))]
		_add_item_button("%s %d%s" % [label, i, desc], func(): _select_rule(tab, i))


func _add_item_button(text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", 11)
	b.custom_minimum_size = Vector2(0, 22)
	b.pressed.connect(cb)
	_item_box.add_child(b)


# ---------------------------------------------------------------- 选中

func _select_point(index: int) -> void:
	_selected_point = index
	_selected = index
	_build_handles()
	_refresh_form()


## 把相机推到选中的控制点上（按 F）
func _focus_selected() -> void:
	if _selected_point < 0 or _selected_point >= _route_points.size():
		return
	cam.focus_on((_route_points[_selected_point] as Dictionary)["pos"], 60.0)


func _select_profile(pname: String) -> void:
	_profile = pname
	# 侧别从地形分段里查 —— 剖面名字带 _l / _r 是命名习惯，
	# 真正说了算的是 terrain.segments 里它被用在哪一侧。
	var sides := doc.profile_sides(pname)
	_profile_side = str(sides[0]) if sides.size() > 0 else "left"
	_refresh_profile_view()


func _select_rule(tab: int, index: int) -> void:
	_tab = tab
	_selected = index
	_selected_kind = ""
	_refresh_form()
	_refresh_intervals()
	_timeline.select(index)


func _select_kind(name: String) -> void:
	_selected_kind = name
	_refresh_form()


# ---------------------------------------------------------------- 表单

func _refresh_form() -> void:
	match _tab:
		Tab.ROUTE:
			if _selected_point < 0 or _selected_point >= _route_points.size():
				_set_form_fields([])
				return
			var pt: Dictionary = _route_points[_selected_point]
			var p: Vector3 = pt["pos"]
			_set_form_fields([
				{"key": "x", "label": "X", "type": "num", "value": "%.2f" % p.x},
				{"key": "y", "label": "Y", "type": "num", "value": "%.2f" % p.y},
				{"key": "z", "label": "Z", "type": "num", "value": "%.2f" % p.z},
				{"key": "width", "label": "路宽", "type": "num", "value": "%.2f" % float(pt["width"])},
			])
		Tab.TERRAIN:
			_refresh_profile_form()
		Tab.BIOMES:
			if _selected_kind != "":
				var kinds := doc.biome_kinds()
				for k in kinds:
					var kd: Dictionary = k
					if str(kd["name"]) == _selected_kind:
						var vals: Dictionary = kd["values"]
						_set_form_fields([
							{"key": "trees", "label": "树", "type": "num", "value": str(vals.get("trees", "0"))},
							{"key": "bushes", "label": "灌木", "type": "num", "value": str(vals.get("bushes", "0"))},
							{"key": "rocks", "label": "石", "type": "num", "value": str(vals.get("rocks", "0"))},
							{"key": "grass", "label": "草", "type": "num", "value": str(vals.get("grass", "0"))},
						])
						return
				_set_form_fields([])
				return
			var segs := doc.biome_segments()
			if _selected < 0 or _selected >= segs.size():
				_set_form_fields([])
				return
			var seg: Dictionary = segs[_selected]
			var kinds2: Array = []
			for k2 in doc.biome_kinds():
				kinds2.append(str((k2 as Dictionary)["name"]))
			_set_form_fields([
				{"key": "s0", "label": "起点", "type": "num", "value": "%.1f" % float(seg["s0"])},
				{"key": "s1", "label": "终点", "type": "num", "value": "%.1f" % float(seg["s1"])},
				{"key": "kind", "label": "群系", "type": "enum", "value": str(seg["kind"]), "options": kinds2},
			])
		Tab.BRANCHES:
			var brs := doc.branches()
			if _selected < 0 or _selected >= brs.size():
				_set_form_fields([])
				return
			var br: Dictionary = brs[_selected]
			_set_form_fields([
				{"key": "from_s", "label": "起点", "type": "num", "value": "%.1f" % float(br["from_s"])},
				{"key": "to_s", "label": "终点", "type": "num", "value": "%.1f" % float(br["to_s"])},
			])
		Tab.SETTLEMENTS:
			var sts := doc.settlements()
			if _selected < 0 or _selected >= sts.size():
				_set_form_fields([])
				return
			var st: Dictionary = sts[_selected]
			_set_form_fields([
				{"key": "from_s", "label": "起点", "type": "num", "value": "%.1f" % float(st["from_s"])},
				{"key": "to_s", "label": "终点", "type": "num", "value": "%.1f" % float(st["to_s"])},
				{"key": "spacing", "label": "间距", "type": "num", "value": "%.1f" % float(st["spacing"])},
				{"key": "side", "label": "侧", "type": "enum", "value": str(st["side"]), "options": ["left", "right", "both"]},
			])
		Tab.CROSS_SECTION:
			var bands := doc.cross_section()
			if _selected < 0 or _selected >= bands.size():
				_set_form_fields([])
				return
			var band: Dictionary = bands[_selected]
			var mats: Array = []
			for m in doc.materials():
				mats.append(str((m as Dictionary)["name"]))
			# 材质名要是在材质表里找不到（手改 YAML 改坏了），
			# 也得把它放进选项 —— 不然下拉框会显示成第一个材质，一看就错
			if str(band["mat"]) != "" and not mats.has(str(band["mat"])):
				mats.append(str(band["mat"]))
			_set_form_fields([
				{"key": "mat", "label": "材质", "type": "enum", "value": str(band["mat"]), "options": mats},
				{"key": "from", "label": "左界", "type": "text", "value": str(band["from"])},
				{"key": "to", "label": "右界", "type": "text", "value": str(band["to"])},
				{"key": "dz", "label": "左高 dz", "type": "text", "value": str(band["dz"])},
				{"key": "dz_to", "label": "右高 dz_to", "type": "text", "value": str(band["dz_to"])},
			])
		Tab.MATERIALS:
			var mats2 := doc.materials()
			if _selected < 0 or _selected >= mats2.size():
				_set_form_fields([])
				return
			_set_form_fields(_material_fields(mats2[_selected]))
		_:
			_refresh_rule_form()


func _refresh_rule_form() -> void:
	var path := _rule_path()
	if path.is_empty():
		_set_form_fields([])
		return
	var list: Array = []
	if _tab == Tab.SETTLEMENTS:
		list = doc.settlements()
	else:
		list = doc.rules(path)
	if _selected < 0 or _selected >= list.size():
		_set_form_fields([])
		return
	var entry: Dictionary = list[_selected]
	var fields: Array = []
	if entry.has("values"):
		var vals: Dictionary = entry["values"]
		for k: String in vals.keys():
			var v := str(vals[k])
			var kind := "text"
			var options: Array = []
			if k in ["side"]:
				kind = "enum"
				options = ["left", "right", "both"]
			elif k in ["facing"]:
				kind = "enum"
				options = ["along", "against", "road", "out"]
			elif k in ["type"]:
				kind = "enum"
				options = ["guardrail", "bridge", "tunnel"]
			elif v.strip_edges().is_valid_float():
				# 按**当前的值**判是不是数值字段，不按字段名 ——
				# `offset` 可能是单个数（2.0），也可能是区间（[1, 3]）；
				# 按名字一刀切会把区间当数字，写回去就写坏了。
				kind = "num"
			fields.append({"key": k, "label": k, "type": kind, "value": v, "options": options})
	_set_form_fields(fields)


func _rule_path() -> Array:
	match _tab:
		Tab.STRUCTURES:
			return ["structures"]
		Tab.PROPS:
			return ["props"]
		Tab.FEATURES:
			return ["features"]
	return []


## 材质表单：贴图集（一次写 tex / normal / orm 三条）+ u_scale，
## 文件里另外写了什么（v_scale / alpha …）也照样列出来。
##
## 不显示 name —— 改名会牵动横截面和地形剖面里引用它的地方，
## 编辑器不做这件事（手改 YAML 去改三个地方，比改完悄悄编不过强）。
func _material_fields(entry: Dictionary) -> Array:
	var sub: Dictionary = entry["sub"]
	var cur := _texture_set_of(entry)
	var options := _texture_sets().duplicate()
	var shown := cur
	if cur == "":
		# 贴图路径不是素材库里的那一套：把原值挂到选项里，
		# 别让下拉框显示成别的贴图集（看起来已经把材质换了）
		shown = DocumentClass.material_sub_value(entry, "tex")
		if shown == "":
			shown = "（无）"
		options.push_front(shown)
	var fields: Array = [
		{"key": "tex_set", "label": "贴图集", "type": "enum", "value": shown, "options": options},
		{"key": "u_scale", "label": "u_scale", "type": "num",
			"value": _sub_raw(sub, "u_scale") if sub.has("u_scale") else "0.1667"},
	]
	for k: String in sub.keys():
		if k in ["tex", "normal", "orm", "u_scale"]:
			continue
		var raw := str((sub[k] as Dictionary)["value"]).strip_edges()
		if k == "alpha":
			fields.append({"key": k, "label": k, "type": "enum",
				"value": DocumentClass.unquote(raw), "options": ["opaque", "cutout", "blend"]})
		else:
			fields.append({"key": k, "label": k,
				"type": "num" if raw.is_valid_float() else "text",
				"value": DocumentClass.unquote(raw)})
	return fields


## 材质某个子键的原始值（保留引号，和写回时的文本一致）
func _sub_raw(sub: Dictionary, key: String) -> String:
	if not sub.has(key):
		return ""
	return str((sub[key] as Dictionary)["value"]).strip_edges()


## 素材库里的贴图集名字（assets/scenery/textures 下的子目录，扫一次记住）
func _texture_sets() -> Array:
	if not _texture_sets_cache.is_empty():
		return _texture_sets_cache
	var dir := DirAccess.open("res://assets/scenery/textures")
	if dir == null:
		return _texture_sets_cache
	for d in dir.get_directories():
		_texture_sets_cache.append(str(d))
	_texture_sets_cache.sort()
	return _texture_sets_cache


## 这条材质用的是哪套贴图：tex 指向
## `assets/scenery/textures/<set>/<set>_albedo.jpg` 就是 <set>；否则返回空串。
func _texture_set_of(entry: Dictionary) -> String:
	var tex := DocumentClass.material_sub_value(entry, "tex")
	if tex == "":
		return ""
	for s: String in _texture_sets():
		if tex.ends_with("/textures/%s/%s_albedo.jpg" % [s, s]):
			return s
	return ""


func _on_field_changed(key: String, text: String) -> void:
	# 表单重建时拆旧控件会发 focus_exited，这里挡一下，别把自己绕进去。
	if _applying:
		return
	_applying = true
	_apply_field(key, text)
	_applying = false


## 换一批表单字段，顺带记住每个字段的类型 ——
## 校验要按类型来（数值字段验数字，自由文本验不能把 YAML 写坏）。
func _set_form_fields(fields: Array) -> void:
	_field_types.clear()
	for f in fields:
		var fd: Dictionary = f
		_field_types[str(fd.get("key", ""))] = str(fd.get("type", "text"))
	_form.set_fields(fields)


## 自由文本能不能直接写进 flow map。
##
## flow map 里 `,` 是键值分隔、`}` 结束映射、`#` 起注释、`:` 分键值 ——
## 值里带这些字符会把那一行拆坏，甚至凭空插出一个新键。
func _safe_scalar(text: String) -> bool:
	var t := text.strip_edges()
	if t == "":
		return true
	for bad in [",", "{", "}", "[", "]", "#", ":", "\"", "'", "\n"]:
		if t.contains(str(bad)):
			_status = "「%s」里有不能写进 YAML 的字符（%s）" % [t, str(bad)]
			return false
	return true


## 表单里一个字段被改了。写回 YAML 之前先检查值合不合法 ——
## float("abc") 在 GDScript 里不报错，静悄悄变 0.0，
## 一个手滑就能把控制点搬到原点去。
func _apply_field(key: String, text: String) -> void:
	# **统一在这一道口校验** —— 以前只有路线和地形两条路径查了数字，
	# 群系 / 支线 / 建筑群 / 规则类都是把表单文本原样写进 YAML：
	# 填个 abc 就写进去 `spacing: abc`，要到运行时才报错。
	var ftype := str(_field_types.get(key, "text"))
	var num := 0.0
	if ftype == "num":
		num = _parse_num(text)
		if not _num_ok:
			return
	elif ftype == "text" and not _safe_scalar(text):
		return
	match _tab:
		Tab.ROUTE:
			if _selected_point < 0 or _selected_point >= _route_points.size():
				return
			var pt: Dictionary = _route_points[_selected_point]
			var p: Vector3 = pt["pos"]
			var w := float(pt["width"])
			match key:
				"x":
					p.x = num
				"y":
					p.y = num
				"z":
					p.z = num
				"width":
					if num <= 0.0:
						_status = "路宽得是正数"
						return
					w = num
			doc.set_route_point(_selected_point, p, w)
			_after_edit()
		Tab.BIOMES:
			if _selected_kind != "":
				var kinds := doc.biome_kinds()
				for i in kinds.size():
					var kd: Dictionary = kinds[i]
					if str(kd["name"]) == _selected_kind:
						# 群系 kind 写在**块映射**里（farmland: { … }），
						# 不是序列条目 —— 走通用规则读写口会一个都找不到。
						doc.set_biome_kind_value(i, key, text)
						_after_edit()
						return
				return
			if _selected >= 0:
				doc.set_rule_value(["biomes", "segments"], _selected, key, text)
				_after_edit()
		Tab.BRANCHES:
			doc.set_branch_value(_selected, key, text)
			_after_edit()
		Tab.TERRAIN:
			var bs := doc.profile_breaks(_profile)
			var sel := _profile_view.selected
			if sel < 0 or sel >= bs.size():
				return
			var b: Dictionary = bs[sel]
			var out_v := float(b["out"])
			var dz_v := float(b["dz"])
			var mat_v := str(b["mat"])
			match key:
				"out":
					out_v = num
				"dz":
					dz_v = num
				"mat":
					mat_v = text
			doc.set_profile_break(_profile, sel, out_v, dz_v, mat_v)
			_refresh_profile_view()
			_after_edit()
		Tab.SETTLEMENTS:
			doc.set_settlement_value(_selected, key, text)
			_after_edit()
		Tab.CROSS_SECTION:
			var bands := doc.cross_section()
			if _selected < 0 or _selected >= bands.size():
				return
			var t := text.strip_edges()
			if key == "from" or key == "to":
				if not DocumentClass.valid_cross_edge(t):
					_status = "「%s」只能是数字或 left_edge / right_edge" % t
					return
			elif key == "dz" or key == "dz_to":
				# 写空 = 不要这个字段（dz_to 不给就整条平的）
				if t != "" and not t.is_valid_float():
					_status = "「%s」不是数字" % t
					return
			elif key == "mat":
				if t == "":
					_status = "材质不能是空的"
					return
			if not doc.set_cross_section_value(_selected, key, t):
				return
			_after_edit()
		Tab.MATERIALS:
			var mats := doc.materials()
			if _selected < 0 or _selected >= mats.size():
				return
			if key == "tex_set":
				# 下拉框里挂着的「当前自定义路径」不是素材库里的贴图集，选中它等于没改
				if not _texture_sets().has(text):
					return
				if not doc.set_material_texture(_selected, text):
					return
				_after_edit()
				return
			var val := text.strip_edges()
			if key == "u_scale" or key == "v_scale":
				if not val.is_valid_float():
					_status = "「%s」不是数字" % val
					return
			if not doc.set_material_sub(_selected, key, val):
				return
			_after_edit()
		_:
			var path := _rule_path()
			if not path.is_empty():
				doc.set_rule_value(path, _selected, key, text)
				_after_edit()


## 文本 → 数字。解析不了返回 0 并把 _num_ok 清掉
## （float("abc") 在 GDScript 里不报错，静悄悄变 0.0 ——
##  一个手滑就能把控制点搬到原点去）。
func _parse_num(text: String) -> float:
	_num_ok = true
	var t := text.strip_edges()
	if t == "":
		_num_ok = false
		_status = "值不能为空"
		return 0.0
	if not t.is_valid_float():
		_num_ok = false
		_status = "「%s」不是数字" % t
		return 0.0
	return t.to_float()


# ---------------------------------------------------------------- 时间轴 / 剖面

## 当前分类的规则区间：[{ s0, s1, color, label, kind }]
func _interval_entries() -> Array:
	var out: Array = []
	match _tab:
		Tab.BIOMES:
			for seg in doc.biome_segments():
				out.append({"s0": float(seg["s0"]), "s1": float(seg["s1"]),
					"color": _biome_color(str(seg["kind"])), "label": str(seg["kind"]), "kind": "biome"})
		Tab.STRUCTURES:
			for r in doc.rules(["structures"]):
				var vals: Dictionary = r["values"]
				out.append({"s0": _f(vals.get("from_s", "0")), "s1": _f(vals.get("to_s", "0")),
					"color": Color("7fd4ff"), "label": str(vals.get("type", "")), "kind": "structure"})
		Tab.PROPS:
			for r in doc.rules(["props"]):
				var vals2: Dictionary = r["values"]
				out.append({"s0": _f(vals2.get("from_s", "0")), "s1": _f(vals2.get("to_s", "0")),
					"color": Color("ffa04d"), "label": str(vals2.get("model", "")), "kind": "prop"})
		Tab.FEATURES:
			for r in doc.rules(["features"]):
				var vals3: Dictionary = r["values"]
				out.append({"s0": _f(vals3.get("from_s", "0")), "s1": _f(vals3.get("to_s", "0")),
					"color": Color("ff6bd6"), "label": str(vals3.get("type", "")), "kind": "feature"})
		Tab.BRANCHES:
			for b in doc.branches():
				out.append({"s0": float(b["from_s"]), "s1": float(b["to_s"]),
					"color": Color("9dff5c"), "label": str(b["id"]), "kind": "branch"})
		Tab.SETTLEMENTS:
			for st in doc.settlements():
				out.append({"s0": float(st["from_s"]), "s1": float(st["to_s"]),
					"color": Color("c9a0ff"), "label": "建筑", "kind": "settlement"})
		Tab.ROUTE:
			for r in doc.rules(["features"]):
				var vals4: Dictionary = r["values"]
				out.append({"s0": _f(vals4.get("from_s", "0")), "s1": _f(vals4.get("to_s", "0")),
					"color": Color("ff6bd6"), "label": str(vals4.get("type", "")), "kind": "feature"})
	return out


func _f(v: Variant, def := 0.0) -> float:
	if v == null:
		return def
	return float(str(v))


func _biome_color(kind: String) -> Color:
	match kind:
		"farmland":
			return Color("9ad36a")
		"forest":
			return Color("2f9e5a")
		"cliffside":
			return Color("b08050")
		"alpine":
			return Color("cfd8dc")
	return Color("7fd4ff")


func _refresh_intervals() -> void:
	_timeline.set_intervals(_interval_entries())
	_build_markers()


func _on_interval_selected(index: int) -> void:
	match _tab:
		Tab.BIOMES:
			_select_rule(Tab.BIOMES, index)
		Tab.STRUCTURES:
			_select_rule(Tab.STRUCTURES, index)
		Tab.PROPS:
			_select_rule(Tab.PROPS, index)
		Tab.FEATURES:
			_select_rule(Tab.FEATURES, index)
		Tab.BRANCHES:
			_select_rule(Tab.BRANCHES, index)
		Tab.SETTLEMENTS:
			_select_rule(Tab.SETTLEMENTS, index)
		Tab.ROUTE:
			# 路线分类的时间轴画的是桥 / 隧道 —— 点它就跳到特征分类去编辑
			_tab = Tab.FEATURES
			_selected = index
			_selected_kind = ""
			_refresh_form()
			_refresh_intervals()
			_timeline.select(index)


func _on_interval_resized(index: int, s0: float, s1: float) -> void:
	# 一次拖动 = 一次撤销：拖的过程中每帧都发一次 resized，
	# 每帧压两份快照的话，拖 1 秒就把 64 步的撤销栈冲光了。
	if not _interval_snapshot_taken:
		doc.snapshot()
		_interval_snapshot_taken = true
	match _tab:
		Tab.BIOMES:
			doc.set_rule_value(["biomes", "segments"], index, "s0", "%.1f" % s0, false)
			doc.set_rule_value(["biomes", "segments"], index, "s1", "%.1f" % s1, false)
		Tab.STRUCTURES:
			doc.set_rule_value(["structures"], index, "from_s", "%.1f" % s0, false)
			doc.set_rule_value(["structures"], index, "to_s", "%.1f" % s1, false)
		Tab.PROPS:
			doc.set_rule_value(["props"], index, "from_s", "%.1f" % s0, false)
			doc.set_rule_value(["props"], index, "to_s", "%.1f" % s1, false)
		Tab.FEATURES:
			doc.set_rule_value(["features"], index, "from_s", "%.1f" % s0, false)
			doc.set_rule_value(["features"], index, "to_s", "%.1f" % s1, false)
		Tab.BRANCHES:
			doc.set_branch_value(index, "from_s", "%.1f" % s0, false)
			doc.set_branch_value(index, "to_s", "%.1f" % s1, false)
		Tab.SETTLEMENTS:
			doc.set_settlement_value(index, "from_s", "%.1f" % s0, false)
			doc.set_settlement_value(index, "to_s", "%.1f" % s1, false)
		Tab.ROUTE:
			# 路线分类的时间轴画的是桥 / 隧道的区间（编辑路线时想知道
			# 哪一段是桥），拖两端就是改桥隧的范围。
			doc.set_rule_value(["features"], index, "from_s", "%.1f" % s0, false)
			doc.set_rule_value(["features"], index, "to_s", "%.1f" % s1, false)
	_after_edit()
	_refresh_form()


## 时间轴上一次拖动开始（两端把手被按下的那一刻）
func _on_interval_drag_started(_index: int) -> void:
	_interval_snapshot_taken = false


# ---------------------------------------------------------------- 地形剖面

func _refresh_profile_view() -> void:
	if _profile == "":
		_profile_view.visible = false
		return
	_profile_view.visible = true
	var list := doc.profile_breaks(_profile)
	var out_max := 60.0
	var dz_min := 0.0
	var dz_max := 1.0
	for b in list:
		out_max = maxf(out_max, float(b["out"]))
		dz_min = minf(dz_min, float(b["dz"]))
		dz_max = maxf(dz_max, float(b["dz"]))
	_profile_view.set_profile(_profile, _profile_side, list, out_max, dz_min - 5.0, dz_max + 5.0)


func _refresh_profile_form() -> void:
	var list := doc.profile_breaks(_profile)
	var sel := _profile_view.selected
	if sel < 0 or sel >= list.size():
		_set_form_fields([])
		return
	var b: Dictionary = list[sel]
	var mats: Array = []
	for m in doc.materials():
		mats.append(str((m as Dictionary)["name"]))
	_set_form_fields([
		{"key": "out", "label": "横向", "type": "num", "value": "%.1f" % float(b["out"])},
		{"key": "dz", "label": "高度", "type": "num", "value": "%.1f" % float(b["dz"])},
		{"key": "mat", "label": "材质", "type": "enum", "value": str(b["mat"]), "options": mats},
	])


func _on_break_selected(index: int) -> void:
	# 一次拖动 = 一次撤销：新的拖动开始时把闸重开。
	_profile_snapshot_taken = false
	_refresh_profile_form()


func _on_break_moved(index: int, out: float, dz: float) -> void:
	var bs := doc.profile_breaks(_profile)
	if index < 0 or index >= bs.size():
		return
	if not _profile_snapshot_taken:
		doc.snapshot()
		_profile_snapshot_taken = true
	doc.set_profile_break(_profile, index, out, dz, str(bs[index]["mat"]), false)
	# 只改数值，不重建表单 —— 拖动时每帧重建会把节点堆成垃圾山。
	_form.update_field("out", "%.1f" % out)
	_form.update_field("dz", "%.1f" % dz)
	_schedule_preview()


func _on_break_added(index: int, out: float, dz: float) -> void:
	# 用鼠标点的真坐标 —— 不能让文档自己编一个「相邻条目 + 1 m」
	doc.insert_profile_break(_profile, index, out, dz)
	_profile_snapshot_taken = true
	_after_edit()
	# 同一侧的所有剖面都跟着加了一个 —— 坡折点数必须一致，
	# 不然两段地形交界处混不出缝（编译器会拒）。说一声，免得看着像改多了。
	var sides := doc.profile_sides(_profile)
	var same_side := 0
	for side: String in sides:
		same_side = maxi(same_side, doc.profiles_on_side(side).size())
	if same_side > 1:
		_status = "已在这一侧的 %d 个剖面各加了一个坡折点（数量要一致才能混合）" % same_side


func _on_break_removed(index: int) -> void:
	doc.remove_profile_break(_profile, index)
	_profile_snapshot_taken = true
	_after_edit()


# ---------------------------------------------------------------- 3D 交互

func _process(_delta: float) -> void:
	_point_world.clear()
	if cam == null:
		return
	for p in _route_points:
		var pos: Vector3 = (p as Dictionary)["pos"]
		# 相机背后的点投影出来是一堆怪坐标 —— 扔到屏幕外去，
		# 不然鼠标在画面中间一点就可能「选中」一个背后的点。
		if cam.is_position_behind(pos):
			_point_world.append(Vector2(-9999.0, -9999.0))
		else:
			_point_world.append(cam.unproject_position(pos))
	if _overlay != null:
		_overlay.points = _point_world
		_overlay.selected = _selected_point
		_overlay.queue_redraw()
	# 相机动了，折线的宽度要跟着换（它是屏幕恒定宽度）
	var d := cam.distance
	if absf(d - _last_cam_dist) > _last_cam_dist * 0.01 + 0.01:
		_last_cam_dist = d
		_build_poly_ribbon()
	if _status_label != null:
		# 两类消息分开存：编译消息归 _compile_msg，一般状态归 _status。
		# 合成一个字段的话，编译失败过一次之后，下一次编译成功也抹不掉
		# 那条报错 —— 用户会一直看着一句已经不成立的「编译失败」。
		_status_label.text = _status if _status != "" else _compile_msg
		if _status == "" and _compile_msg == "" and track_data != null:
			_status_label.text = "%s　路线 %.1f m　控制点 %d" % [
				doc.track_id, track_data.length, _route_points.size()]


## 对话框开着的时候 Esc 关掉（输入框自己不吃 Esc）
func _input(event: InputEvent) -> void:
	if not _new_dialog_open():
		return
	if event.is_action_pressed("ui_cancel"):
		_close_new_dialog()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	# 新建对话框开着：F / Delete / Insert 这些快捷键别响应
	if _new_dialog_open():
		return
	if event is InputEventKey:
		var k := event as InputEventKey
		if not k.pressed:
			return
		if k.keycode == KEY_F:
			_focus_selected()
			return
		if k.keycode == KEY_DELETE or k.keycode == KEY_BACKSPACE:
			if _tab == Tab.TERRAIN:
				_delete_break()
			else:
				_delete_point()
			return
		if k.keycode == KEY_INSERT:
			if _tab == Tab.ROUTE:
				_insert_point()
			return
		return
	# 3D 里的点选和拖动只在路线分类下有意义
	if _tab != Tab.ROUTE:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				var hit := _pick_point(mb.position)
				if hit >= 0:
					_select_point(hit)
					_begin_drag()
			else:
				_dragging = false
	elif event is InputEventMouseMotion and _dragging and _selected_point >= 0:
		var mm := event as InputEventMouseMotion
		_drag_point(mm.position, mm.shift_key)


## 删掉地形剖面里选中的坡折点
func _delete_break() -> void:
	if _profile == "":
		return
	if _profile_view.selected < 0:
		_status = "先在剖面图里点一个坡折点"
		return
	if not _profile_view.remove_selected():
		_status = "头尾两个坡折点不能删（剖面要从路边一直连到远处）"


func _pick_point(mouse: Vector2) -> int:
	var best := -1
	var best_d := 16.0
	for i in _point_world.size():
		var d: float = (_point_world[i] as Vector2).distance_to(mouse)
		if d < best_d:
			best_d = d
			best = i
	return best


## 开始一次拖动。鼠标按下时调 —— 门禁也走这一条，
## 这样「一次拖动 = 一次撤销」在两条路径上是一样的。
func _begin_drag() -> void:
	_dragging = true
	_drag_moved = false
	# 撤销栈在**真正拖动**时才压 —— 压早了会留下一条
	# 「什么都没改」的撤销记录。
	_drag_snapshot = false


func _drag_point(mouse: Vector2, vertical: bool) -> void:
	if cam == null or _selected_point < 0:
		return
	var pt: Dictionary = _route_points[_selected_point]
	var p: Vector3 = pt["pos"]
	var from := cam.project_ray_origin(mouse)
	var dir := cam.project_ray_normal(mouse)
	var plane := Plane(Vector3.UP, p.y) if not vertical else Plane(-cam.global_transform.basis.z, p)
	var hit = plane.intersects_ray(from, dir)
	if hit == null:
		return
	var np: Vector3 = hit
	if vertical:
		np.x = p.x
		np.z = p.z
	else:
		np.y = p.y
	# 第一次真的拖动了才压撤销栈 —— 后面每一帧都不压。
	if not _drag_snapshot:
		doc.snapshot()
		_drag_snapshot = true
	doc.set_route_point(_selected_point, np, float(pt["width"]), false)
	_drag_moved = true
	_rebuild_items()
	_build_handles()
	# 折线实时跟 —— 拖动时最需要看到的就是路线怎么变。
	# 路面和地形要等防抖过了才重建（那个贵）。
	_route_points = doc.route_points()
	_build_poly_ribbon()
	_schedule_preview()


func _insert_point() -> void:
	if _selected_point < 0:
		return
	doc.insert_route_point(_selected_point)
	_selected_point += 1
	_after_edit()
	_refresh_form()


func _delete_point() -> void:
	if _selected_point < 0:
		return
	doc.remove_route_point(_selected_point)
	_selected_point = -1
	_after_edit()
	_refresh_form()


## 编辑过程中的预览重编译要**延后** —— 拖动时每一帧都编译 + 重建路面太贵。
## 停手 0.3 秒之后才真的重编译。
func _schedule_preview() -> void:
	_preview_dirty = true
	_preview_wait = PREVIEW_DEBOUNCE


func _physics_process(delta: float) -> void:
	if not _preview_dirty:
		return
	_preview_wait -= delta
	if _preview_wait > 0.0:
		return
	_preview_dirty = false
	_recompile_preview()
