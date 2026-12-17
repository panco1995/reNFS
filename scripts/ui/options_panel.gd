class_name OptionsPanel
extends Control
## 主菜单上的 OPTIONS 整页 —— 按 design/option.png 重做。
##
## 版面：左边一列分类标签（Gameplay / Audio / Video / Controls，带剪影图标），
## 右边是当前分类的设置面板：子标题牌 + 一行行「◀ 名字 值 ▶」，
## 底部一行当前项的说明，左下 BACK / 右下 APPLY 两个按钮。
##
## **没实现的项一律置灰**（点不动）：设计稿上有的项先摆出来，位置和节奏
## 才是真的；等实现了再接上。
##
## 真接上的只有这些（其余全灰）：
## - Video：Glow（画面辉光）、Camera View（镜头视角）
## - Controls：Mouse Look / Sensitivity / Auto Recenter
## 没做的是：难度、驾驶风格、变速箱、小地图、路线线、损伤、分辨率、画质、
## 转向设置、音频（项目里根本没有音频系统）。
##
## 文案是英文的，但设置项的文案在核心文件里是中文（暂停菜单在用）。
## 所以这里**自己维护一份英文表**，不去改核心文件 —— 改了会把暂停菜单的中文
## 也一起改掉，那是另一块界面，不该被主菜单的重构带着走。

signal closed
signal look_changed
signal render_changed

# ---------------------------------------------------------------- 布局
#
# 全部按 design/option.png（1672×941）换算到 1280×720 的坐标，系数 0.7656。

const TITLE_POS := Vector2(23, 8)
const TITLE_SIZE := Vector2(666, 95)

const TAB_X := 38.0
const TAB_TOP := 176.0
const TAB_W := 307.0
const TAB_H := 66.0
const TAB_GAP := 5.0

const PANEL_X := 368.0
const PANEL_TOP := 142.0
const PANEL_W := 750.0
const PANEL_H := 463.0

const SUBTITLE_Y := 152.0
const ROW_X := 383.0
const ROW_TOP := 214.0
const ROW_W := 689.0
const ROW_H := 38.0
const ROW_STEP := 46.0

const HINT_TEXT_X := 582.0

# ---------------------------------------------------------------- 配色

const C_TEXT := Color("dbe6f2")
const C_VALUE := Color("f2f6fb")
const C_DIM := Color("5c6a78")
const C_LINE := Color("2f6fd0")
const C_ACCENT := Color("3d8bff")

# ---------------------------------------------------------------- 文案

## 灵敏度档位的英文（顺序跟 LookSettings.SENSITIVITY_DEG 一致：最慢 → 最快）。
const EN_SENSITIVITY := ["Very Slow", "Slow", "Medium", "Fast", "Very Fast"]
## 视角的英文名（按 CameraRig.VIEWS 的顺序，键是视角 id）。
const EN_VIEWS := {"close": "Close Chase", "far": "Far Chase", "hood": "Hood"}

## 分类标签（图标种类见 Icon）。
const TABS := [
	{"id": "gameplay", "label": "Gameplay", "icon": "gear"},
	{"id": "audio", "label": "Audio", "icon": "speaker"},
	{"id": "video", "label": "Video", "icon": "monitor"},
	{"id": "controls", "label": "Controls", "icon": "pad"},
]

## 每个分类的选项。
##
## bind 为空 = 还没实现，置灰。bind 有值 = 真接上的设置：
##   "look:<Opt>"  → LookSettings.Opt 的名字
##   "render:<Opt>" → RenderSettings.Opt 的名字
const PAGES := {
	"gameplay": {
		"title": "Gameplay Settings",
		"rows": [
			{"name": "Difficulty", "value": "Normal", "bind": "",
				"hint": "Choose the game difficulty level."},
			{"name": "Racing Style", "value": "Arcade", "bind": "",
				"hint": "Choose how the cars handle: arcade, semi-real or simulation."},
			{"name": "Transmission", "value": "Automatic", "bind": "",
				"hint": "Switch between manual and automatic gearbox."},
			{"sep": true},
			{"name": "Mini Map", "value": "On", "bind": "",
				"hint": "Show the mini map while driving."},
			{"name": "Raceline", "value": "On", "bind": "",
				"hint": "Show the racing line on the track."},
			{"name": "Damage", "value": "Off", "bind": "",
				"hint": "Enable vehicle damage."},
		],
	},
	"audio": {
		"title": "Audio Settings",
		"rows": [
			{"name": "Music Volume", "value": "80%", "bind": "",
				"hint": "Set the music volume."},
			{"name": "Sound Effects", "value": "80%", "bind": "",
				"hint": "Set the sound effects volume."},
			{"name": "Engine Sound", "value": "On", "bind": "",
				"hint": "Toggle the engine sound."},
			{"name": "Voice", "value": "On", "bind": "",
				"hint": "Toggle the announcer voice."},
		],
	},
	"video": {
		"title": "Video Settings",
		"rows": [
			{"name": "Glow", "bind": "render:glow",
				"hint": "Bloom on over-bright surfaces such as the sun and brake lights."},
			{"name": "Camera View", "bind": "look:view",
				"hint": "Choose the chase camera or the hood camera."},
			{"name": "Resolution", "value": "1280 x 720", "bind": "",
				"hint": "Choose the screen resolution."},
			{"name": "Anti-Aliasing", "value": "On", "bind": "",
				"hint": "Smooth the edges of the geometry."},
		],
	},
	"controls": {
		"title": "Controls Settings",
		"rows": [
			{"name": "Mouse Look", "bind": "look:enabled",
				"hint": "Turn the camera with the mouse."},
			{"name": "Sensitivity", "bind": "look:sensitivity",
				"hint": "How fast the camera turns with the mouse."},
			{"name": "Auto Recenter", "bind": "look:recenter",
				"hint": "Bring the camera back on its own when you stop moving the mouse."},
			{"name": "Steering", "value": "Keyboard", "bind": "",
				"hint": "Choose the steering input."},
			{"name": "Keyboard Layout", "value": "Default", "bind": "",
				"hint": "Choose the key layout."},
		],
	},
}

var _page_id := "gameplay"
var _tabs: Array = []
var _rows: Array = []
var _subtitle: Label
var _hint_label: Label
var _first_tab: TabItem
var _back_btn: MenuItem
var _apply_btn: MenuItem
var _row_index := 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()


# ---------------------------------------------------------------- build

func _build() -> void:
	_build_background()
	_build_title()
	_build_tabs()
	_build_panel()
	_build_buttons()


## 背景：整页一张实景图 + 压暗。
##
## 用 main_bg.png 左侧「隧道口 + 崖壁」那块（跟选车页同一块，视觉连贯），
## region 右缘 1100 留在背景里那辆静态红车的车头起点之前。
func _build_background() -> void:
	var bg := TextureRect.new()
	var atlas := AtlasTexture.new()
	atlas.atlas = load(SelectPage.TEX_BG)
	atlas.region = Rect2(0, 430, 1100, 619)
	bg.texture = atlas
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.03, 0.07, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)


func _build_title() -> void:
	var head := SelectPage.TitleBlock.new()
	head.setup("OPTIONS", "")
	head.position = TITLE_POS
	head.size = TITLE_SIZE
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(head)


func _build_tabs() -> void:
	for i in TABS.size():
		var t: Dictionary = TABS[i]
		var tab := TabItem.new()
		tab.setup(str(t["label"]), str(t["icon"]))
		tab.set_meta("id", str(t["id"]))
		tab.position = Vector2(TAB_X, TAB_TOP + float(i) * (TAB_H + TAB_GAP))
		tab.size = Vector2(TAB_W, TAB_H)
		tab.pressed.connect(func(_id): _on_tab_pressed(str(t["id"])))
		add_child(tab)
		_tabs.append(tab)
		if _first_tab == null:
			_first_tab = tab


## 右侧主面板：斜切蓝边板 + 子标题牌 + 选项行 + 底部说明文字。
func _build_panel() -> void:
	var frame := SkewBox.new()
	frame.position = Vector2(PANEL_X, PANEL_TOP)
	frame.size = Vector2(PANEL_W, PANEL_H)
	frame.fill = Color(0.02, 0.05, 0.11, 0.86)
	frame.border = Color(0.20, 0.45, 0.85, 0.75)
	frame.skew = 30.0
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)

	var sub := SkewBox.new()
	sub.position = Vector2(PANEL_X + 14, SUBTITLE_Y)
	sub.size = Vector2(436, 34)
	sub.fill = Color(0.06, 0.12, 0.24, 0.92)
	sub.border = Color(0.28, 0.60, 1.0, 0.9)
	sub.skew = 22.0
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sub)

	_subtitle = Label.new()
	_subtitle.add_theme_font_override("font", RenfsUI.display_font(900, -0.2))
	_subtitle.add_theme_font_size_override("font_size", 24)
	_subtitle.add_theme_color_override("font_color", C_TEXT)
	_subtitle.add_theme_color_override("font_outline_color", Color("0a1424"))
	_subtitle.add_theme_constant_override("outline_size", 6)
	_subtitle.position = Vector2(PANEL_X + 44, SUBTITLE_Y + 3)
	_subtitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_subtitle)

	# 底部说明：当前项是干什么的（说明文字挨着最后一行设置）
	_hint_label = Label.new()
	_hint_label.add_theme_font_override("font", RenfsUI.display_font(700, -0.12))
	_hint_label.add_theme_font_size_override("font_size", 17)
	_hint_label.add_theme_color_override("font_color", Color("c8d6e4"))
	_hint_label.position = Vector2(HINT_TEXT_X, 528)
	_hint_label.size = Vector2(505, 28)
	_hint_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hint_label)


## 底部两个按钮：左边 BACK（红，取消变体），右边 APPLY（绿，确认变体）。
##
## 样式跟选车页 / 选图页那对按钮一致 —— 同一套「取消 / 确认」的配色语言，
## 玩家在哪儿都认得。
func _build_buttons() -> void:
	_back_btn = MenuItem.new()
	_back_btn.setup("BACK", Vector2(180, 46), 19)
	_back_btn.set_variant(MenuItem.Variant.CANCEL)
	_back_btn.position = Vector2(36, 634)
	_back_btn.pressed.connect(func(): closed.emit())
	add_child(_back_btn)

	_apply_btn = MenuItem.new()
	_apply_btn.setup("APPLY", Vector2(150, 50), 20)
	_apply_btn.set_variant(MenuItem.Variant.CONFIRM)
	_apply_btn.always_selected = true
	# always_selected 是 setup() 之后才设的，得手动刷一次外观。
	_apply_btn.set_selected(true)
	_apply_btn.position = Vector2(1078, 630)
	_apply_btn.pressed.connect(func(): closed.emit())
	add_child(_apply_btn)


# ---------------------------------------------------------------- 切换分类

func _on_tab_pressed(id: String) -> void:
	if id == _page_id:
		return
	_page_id = id
	_build_rows()
	for t in _tabs:
		t.set_picked(str(t.get_meta("id", "")) == id)
	_refresh_hint()


## 当前分类的选项行：重建（不同分类的项不一样）。
func _build_rows() -> void:
	for r in _rows:
		r.queue_free()
	_rows.clear()

	var page: Dictionary = PAGES.get(_page_id, {})
	_subtitle.text = str(page.get("title", ""))

	var y := ROW_TOP
	for entry: Dictionary in page.get("rows", []):
		if bool(entry.get("sep", false)):
			var sep := ColorRect.new()
			sep.color = Color(0.30, 0.58, 0.95, 0.45)
			sep.position = Vector2(ROW_X + 16, y + 8)
			sep.size = Vector2(ROW_W - 32, 2)
			sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(sep)
			# 分隔线只占一小段行距，别把后面的行往下推
			y += 20
			continue
		var row := SettingRow.new()
		row.setup(str(entry["name"]), str(entry.get("bind", "")))
		row.position = Vector2(ROW_X, y)
		row.size = Vector2(ROW_W, ROW_H)
		row.enabled = str(entry.get("bind", "")) != ""
		row.set_value(_value_of(entry))
		var idx := _rows.size()
		row.pressed.connect(func(dir: int): _on_row_pressed(entry, idx, dir))
		add_child(row)
		_rows.append(row)
		y += ROW_STEP

	_row_index = 0
	_update_hint()


## 点一行 = 切一档（点左箭头是上一档，其余是下一档）。
func _on_row_pressed(entry: Dictionary, row_index: int, dir: int) -> void:
	_row_index = row_index
	_update_hint()
	_step_row(entry, dir)


## 按方向切一档（左右箭头 / 键盘左右键）。
func _step_row(entry: Dictionary, dir: int) -> void:
	var bind := str(entry.get("bind", ""))
	if bind == "":
		return
	if bind.begins_with("look:"):
		var opt := _look_opt(bind.substr(5))
		var n: int = LookSettings.option(opt)["values"].size()
		LookSettings.set_value(opt, posmod(LookSettings.value_of(opt) + dir, n))
		look_changed.emit()
	elif bind.begins_with("render:"):
		var opt2 := _render_opt(bind.substr(7))
		var n2: int = RenderSettings.option(opt2)["values"].size()
		RenderSettings.set_value(opt2, posmod(RenderSettings.value_of(opt2) + dir, n2))
		render_changed.emit()
	_refresh_values()


func _refresh_values() -> void:
	var page: Dictionary = PAGES.get(_page_id, {})
	var i := 0
	for entry: Dictionary in page.get("rows", []):
		if bool(entry.get("sep", false)):
			continue
		if i < _rows.size():
			# 得走 set_value()：直接赋值不会更新标签文字（值变了显示不变）。
			(_rows[i] as SettingRow).set_value(_value_of(entry))
		i += 1


## 底部的说明文字跟着当前项走。
func _update_hint() -> void:
	var page: Dictionary = PAGES.get(_page_id, {})
	var rows: Array = page.get("rows", [])
	var idx := 0
	for entry: Dictionary in rows:
		if bool(entry.get("sep", false)):
			continue
		if idx == _row_index:
			_hint_label.text = str(entry.get("hint", ""))
			return
		idx += 1
	_hint_label.text = str(page.get("note", ""))


func _refresh_hint() -> void:
	_update_hint()


# ---------------------------------------------------------------- 值

func _value_of(entry: Dictionary) -> String:
	var bind := str(entry.get("bind", ""))
	if bind == "":
		return str(entry.get("value", ""))
	if bind.begins_with("look:"):
		return _look_value_text(_look_opt(bind.substr(5)))
	if bind.begins_with("render:"):
		return _render_value_text(_render_opt(bind.substr(7)))
	return ""


func _look_opt(name: String) -> int:
	match name:
		"enabled":
			return LookSettings.Opt.ENABLED
		"sensitivity":
			return LookSettings.Opt.SENSITIVITY
		"recenter":
			return LookSettings.Opt.RECENTER
		"view":
			return LookSettings.Opt.VIEW
	return 0


func _render_opt(name: String) -> int:
	if name == "glow":
		return RenderSettings.Opt.GLOW
	return 0


func _look_value_text(opt: int) -> String:
	var v := LookSettings.value_of(opt)
	match opt:
		LookSettings.Opt.ENABLED, LookSettings.Opt.RECENTER:
			# 设置里 0 = 开、1 = 关
			return "On" if v == 0 else "Off"
		LookSettings.Opt.SENSITIVITY:
			return EN_SENSITIVITY[clampi(v, 0, EN_SENSITIVITY.size() - 1)]
		LookSettings.Opt.VIEW:
			var names := _view_names()
			return str(names[clampi(v, 0, names.size() - 1)])
	return str(v)


func _render_value_text(opt: int) -> String:
	return "On" if RenderSettings.value_of(opt) == 0 else "Off"


## 视角的英文名表（按 CameraRig.VIEWS 的顺序）。
func _view_names() -> Array:
	var out: Array = []
	for v: Dictionary in CameraRig.VIEWS:
		out.append(str(EN_VIEWS.get(str(v["id"]), str(v["id"]))))
	return out


# ---------------------------------------------------------------- 开关

## 打开面板并把焦点落在当前分类标签上。
func show_panel() -> void:
	_page_id = "gameplay"
	for t in _tabs:
		t.set_picked(str(t.get_meta("id", "")) == _page_id)
	_build_rows()
	_refresh_values()
	visible = true
	focus_first()


func focus_first() -> void:
	if _first_tab != null:
		_first_tab.grab_focus.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("pause"):
		closed.emit()
		get_viewport().set_input_as_handled()
		return
	# 焦点在选项行上：左右改值，上下一行。
	if _focus_on_row():
		if event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right"):
			var dir := -1 if event.is_action_pressed("ui_left") else 1
			var entry := _row_at(_row_index)
			if not entry.is_empty():
				_step_row(entry, dir)
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("ui_down") or event.is_action_pressed("ui_up"):
			var step := -1 if event.is_action_pressed("ui_up") else 1
			_focus_row(posmod(_row_index + step, maxi(_rows.size(), 1)))
			get_viewport().set_input_as_handled()
		return
	# 焦点在左侧分类标签上：上下换分类，右键进设置区。
	if event.is_action_pressed("ui_down") or event.is_action_pressed("ui_up"):
		var step2 := -1 if event.is_action_pressed("ui_up") else 1
		_move_focus(step2)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_right"):
		_focus_row(_row_index)
		get_viewport().set_input_as_handled()


func _focus_on_row() -> bool:
	var f := get_viewport().gui_get_focus_owner()
	return f is SettingRow


## 把焦点落到第 index 行。
func _focus_row(index: int) -> void:
	if _rows.is_empty():
		return
	var i := clampi(index, 0, _rows.size() - 1)
	_row_index = i
	(_rows[i] as SettingRow).grab_focus()
	_update_hint()


## 第 index 个设置项的定义（跳过分隔线）。
func _row_at(index: int) -> Dictionary:
	var page: Dictionary = PAGES.get(_page_id, {})
	var rows: Array = page.get("rows", [])
	var idx := 0
	for entry: Dictionary in rows:
		if bool(entry.get("sep", false)):
			continue
		if idx == index:
			return entry
		idx += 1
	return {}


## 上下键在分类标签之间移动焦点。
func _move_focus(step: int) -> void:
	var n := _tabs.size()
	if n == 0:
		return
	var cur := 0
	for i in n:
		if _tabs[i].has_focus():
			cur = i
			break
	var next := posmod(cur + step, n)
	(_tabs[next] as TabItem).grab_focus()


# ---------------------------------------------------------------- 内部控件

## 斜切边框板。Godot 的 StyleBoxFlat 做不了斜切，只能自己画多边形。
class SkewBox extends Control:
	var fill := Color(0.03, 0.06, 0.12, 0.9)
	var border := Color(0.25, 0.55, 1.0, 0.7)
	var skew := 26.0
	var glow := false

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 0.0 or h <= 0.0:
			return
		var pts := PackedVector2Array([
			Vector2(skew, 0.0), Vector2(w, 0.0),
			Vector2(w - skew, h), Vector2(0.0, h),
		])
		draw_colored_polygon(pts, fill)
		var closed := PackedVector2Array(pts)
		closed.append(pts[0])
		if glow:
			for i in 3:
				var g := Color(0.24, 0.55, 1.0, 0.10 + 0.05 * float(i))
				draw_polyline(closed, g, 6.0 + float(i) * 3.0, true)
		draw_polyline(closed, border, 2.0, true)


## 左侧分类标签：斜切板 + 剪影图标 + 文字。
##
## 自己处理点击（不是 Button）：Button 的 pressed 信号不带点击位置，
## 而这里要靠位置区分「点在标签上」和别的。
class TabItem extends Control:
	signal pressed(id: String)

	var title := ""
	var icon_kind := "gear"
	var picked := false

	var _icon: Icon
	var _label: Label

	func setup(t: String, kind: String) -> void:
		title = t
		icon_kind = kind
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

		_icon = Icon.new()
		_icon.kind = kind
		_icon.position = Vector2(34, 20)
		_icon.size = Vector2(28, 28)
		_icon.color = Color("8fa6bd")
		_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_icon)

		_label = Label.new()
		_label.text = title
		_label.add_theme_font_override("font", RenfsUI.display_font(900, -0.2))
		_label.add_theme_font_size_override("font_size", 27)
		_label.add_theme_color_override("font_color", Color("c3d2e2"))
		_label.add_theme_color_override("font_outline_color", Color("070d18"))
		_label.add_theme_constant_override("outline_size", 7)
		_label.position = Vector2(76, 17)
		_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_label)

		focus_entered.connect(func(): queue_redraw())
		focus_exited.connect(func(): queue_redraw())

	func set_picked(on: bool) -> void:
		picked = on
		if _label != null:
			_label.add_theme_color_override("font_color",
				Color("eaf2ff") if on else Color("b3c3d4"))
		if _icon != null:
			_icon.color = Color("dce9f8") if on else Color("8fa6bd")
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				grab_focus()
				pressed.emit(str(get_meta("id", "")))
				accept_event()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 0.0 or h <= 0.0:
			return
		var skew := 26.0
		var pts := PackedVector2Array([
			Vector2(skew, 0.0), Vector2(w, 0.0),
			Vector2(w - skew, h), Vector2(0.0, h),
		])
		draw_colored_polygon(pts,
			Color(0.05, 0.11, 0.22, 0.92) if picked else Color(0.03, 0.05, 0.10, 0.86))
		var closed := PackedVector2Array(pts)
		closed.append(pts[0])
		if picked:
			for i in 3:
				var g := Color(0.24, 0.55, 1.0, 0.12 + 0.06 * float(i))
				draw_polyline(closed, g, 6.0 + float(i) * 3.0, true)
			draw_polyline(closed, Color(0.45, 0.78, 1.0, 0.95), 2.0, true)
		elif has_focus():
			draw_polyline(closed, Color(0.40, 0.62, 0.95, 0.85), 2.0, true)
		else:
			draw_polyline(closed, Color(0.40, 0.52, 0.68, 0.55), 1.5, true)


## 一行设置：名称 … ◀ 值 ▶。
##
## 行内布局照设计稿：名称在最左，值居中偏右，两侧各一个箭头（◀ 上一档、
## ▶ 下一档）。箭头是画出来的（不用字符）：字体不一定有 ◀ ▶，缺了出豆腐块。
class SettingRow extends Control:
	signal pressed(dir: int)

	var value := ""
	var enabled := true
	var row_index := 0

	var _name: Label
	var _value: Label
	var _left: Arrow
	var _right: Arrow

	func setup(title: String, bind: String) -> void:
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

		_name = Label.new()
		_name.text = title
		_name.add_theme_font_override("font", RenfsUI.display_font(800, -0.2))
		_name.add_theme_font_size_override("font_size", 22)
		_name.add_theme_color_override("font_color", Color("dbe6f2"))
		_name.add_theme_color_override("font_outline_color", Color("070d18"))
		_name.add_theme_constant_override("outline_size", 6)
		_name.position = Vector2(46, 5)
		_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_name)

		_value = Label.new()
		_value.add_theme_font_override("font", RenfsUI.display_font(800, -0.2))
		_value.add_theme_font_size_override("font_size", 22)
		_value.add_theme_color_override("font_color", Color("f2f6fb"))
		_value.add_theme_color_override("font_outline_color", Color("070d18"))
		_value.add_theme_constant_override("outline_size", 6)
		_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_value.position = Vector2(318, 5)
		_value.size = Vector2(220, 28)
		_value.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_value)

		_left = Arrow.new()
		_left.left = true
		_left.position = Vector2(278, 8)
		_left.size = Vector2(22, 22)
		_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_left)

		_right = Arrow.new()
		# 位置写死：setup() 被调用时 size 还是 0，算不出右边缘。
		_right.position = Vector2(637, 8)
		_right.size = Vector2(22, 22)
		_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_right)

		focus_entered.connect(func(): queue_redraw())
		focus_exited.connect(func(): queue_redraw())

	func set_value(v: String) -> void:
		value = v
		if _value != null:
			_value.text = v

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				grab_focus()
				# 点左箭头是上一档，其余（含右箭头）是下一档。
				pressed.emit(-1 if mb.position.x < 320.0 else 1)
				accept_event()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 0.0 or h <= 0.0:
			return
		var skew := 16.0
		var pts := PackedVector2Array([
			Vector2(skew, 0.0), Vector2(w, 0.0),
			Vector2(w - skew, h), Vector2(0.0, h),
		])
		draw_colored_polygon(pts,
			Color(0.07, 0.12, 0.22, 0.88) if enabled else Color(0.04, 0.05, 0.08, 0.72))
		var closed := PackedVector2Array(pts)
		closed.append(pts[0])
		draw_polyline(closed,
			Color(0.32, 0.58, 0.95, 0.75) if enabled else Color(0.26, 0.30, 0.37, 0.55),
			1.5, true)
		if not enabled:
			# 置灰项整体压暗，连字一起
			if _name != null:
				_name.add_theme_color_override("font_color", C_DIM)
			if _value != null:
				_value.add_theme_color_override("font_color", C_DIM)
			if _left != null:
				_left.color = Color("4a5461")
			if _right != null:
				_right.color = Color("4a5461")
		elif has_focus():
			draw_polyline(closed, Color(0.45, 0.78, 1.0, 0.9), 2.0, true)


## 小三角箭头（选项行两端的 ◀ ▶）。
class Arrow extends Control:
	var left := false
	var color := Color("8fc0ff")

	func _draw() -> void:
		var s := size
		if s.x <= 0.0 or s.y <= 0.0:
			return
		var pts := PackedVector2Array()
		if left:
			# ◀ 顶点朝左
			pts.append(Vector2(s.x * 0.05, s.y * 0.5))
			pts.append(Vector2(s.x * 0.88, s.y * 0.06))
			pts.append(Vector2(s.x * 0.88, s.y * 0.94))
		else:
			# ▶ 顶点朝右
			pts.append(Vector2(s.x * 0.95, s.y * 0.5))
			pts.append(Vector2(s.x * 0.12, s.y * 0.06))
			pts.append(Vector2(s.x * 0.12, s.y * 0.94))
		draw_colored_polygon(pts, color)


## 分类标签上的剪影图标。
##
## 自己画，不用 emoji 字符：emoji 会渲染成彩色，跟 NFS 风格打架。
class Icon extends Control:
	var kind := "gear"
	var color := Color("8fa6bd")

	func _draw() -> void:
		var s := size
		var w := s.x
		var h := s.y
		if w <= 0.0 or h <= 0.0:
			return
		match kind:
			"gear":
				_draw_gear(w, h)
			"speaker":
				_draw_speaker(w, h)
			"monitor":
				_draw_monitor(w, h)
			"pad":
				_draw_pad(w, h)

	## 齿轮：外圈圆环 + 八个齿。
	func _draw_gear(w: float, h: float) -> void:
		var c := Vector2(w * 0.5, h * 0.5)
		var r := minf(w, h) * 0.28
		draw_arc(c, r, 0.0, TAU, 24, color, maxf(2.0, w * 0.11), true)
		for i in 8:
			var a := TAU * float(i) / 8.0
			var dir := Vector2(cos(a), sin(a))
			var p0 := c + dir * (r * 0.92)
			var p1 := c + dir * (r * 1.42)
			draw_line(p0, p1, color, maxf(2.0, w * 0.13), true)

	## 喇叭：梯形喇叭身 + 两道音波。
	func _draw_speaker(w: float, h: float) -> void:
		var body := PackedVector2Array([
			Vector2(w * 0.12, h * 0.38), Vector2(w * 0.38, h * 0.38),
			Vector2(w * 0.62, h * 0.12), Vector2(w * 0.62, h * 0.88),
			Vector2(w * 0.38, h * 0.62), Vector2(w * 0.12, h * 0.62),
		])
		draw_colored_polygon(body, color)
		for i in 2:
			var r := w * (0.22 + 0.16 * float(i))
			draw_arc(Vector2(w * 0.64, h * 0.5), r, -0.9, 0.9, 10, color, maxf(1.5, w * 0.07), true)

	## 显示器：屏幕 + 底座。
	func _draw_monitor(w: float, h: float) -> void:
		draw_rect(Rect2(w * 0.10, h * 0.14, w * 0.80, h * 0.54), color)
		draw_rect(Rect2(w * 0.42, h * 0.68, w * 0.16, h * 0.14), color)
		draw_rect(Rect2(w * 0.24, h * 0.82, w * 0.52, h * 0.10), color)

	## 手柄：圆角机身 + 十字键 + 两个按钮。
	func _draw_pad(w: float, h: float) -> void:
		var body := PackedVector2Array([
			Vector2(w * 0.18, h * 0.30), Vector2(w * 0.82, h * 0.30),
			Vector2(w * 0.92, h * 0.58), Vector2(w * 0.74, h * 0.80),
			Vector2(w * 0.26, h * 0.80), Vector2(w * 0.08, h * 0.58),
		])
		draw_colored_polygon(body, color)
		draw_rect(Rect2(w * 0.22, h * 0.42, w * 0.18, h * 0.12), Color(0, 0, 0, 0.75))
		draw_rect(Rect2(w * 0.27, h * 0.37, w * 0.08, h * 0.22), Color(0, 0, 0, 0.75))
		draw_circle(Vector2(w * 0.70, h * 0.48), w * 0.07, Color(0, 0, 0, 0.75))
		draw_circle(Vector2(w * 0.60, h * 0.60), w * 0.07, Color(0, 0, 0, 0.75))
