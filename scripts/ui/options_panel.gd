class_name OptionsPanel
extends Control
## 主菜单上的 OPTIONS 整页 —— 按 design/option.png 重做。
##
## 版面：左边一列分类标签（Gameplay / Audio / Video / Controls / Keys / Language，
## 带剪影图标），右边是当前分类的设置面板：子标题牌 + 一行行「◀ 名字 值 ▶」，
## 左下 BACK / 右下 APPLY 两个按钮。
##
## **没实现的项一律置灰**（点不动）：设计稿上有的项先摆出来，位置和节奏
## 才是真的；等实现了再接上。
##
## 真接上的只有这些（其余全灰）：
## - Audio：Master / Music / Sound Effects（音量档位）、UI Sounds / Engine /
##   Tire & Crash（开关）
## - Video：Glow（画面辉光）、SSR（屏幕空间反射）、SSAO（环境光遮蔽）、
##   Soft Shadows（柔和阴影）、Anti-Aliasing（抗锯齿）、Camera View（镜头视角）、
##   Fullscreen（全屏，默认关）、Resolution（窗口分辨率，全屏时置灰）
## - Controls：Mouse Look / Sensitivity / Auto Recenter
## - Keys：每个动作 × 2 个键位格 + RESET KEYS（这一页是后加的，设计稿上只有
##   四个分类 —— 键位塞不进 Controls 那 4 行里，索性单开一页）
## - Language：界面语言（英文 / 简体中文 / 日文，i18n 之后新加的一页）
## 没做的是：难度、驾驶风格、变速箱、小地图、路线线、损伤、画质、
## 转向设置、语音。
##
## 文案全部走 I18n（locales/<lang>.json）：分类 / 页标题 / 行名 / 值都是 key。
## 语言页（"i18n:lang"）被点时会发 language_changed，由 main.gd 去让所有页面 retranslate()。

signal closed
signal look_changed
signal render_changed
## 音频设置改了（音量 / 引擎声开关）。main.gd 收到后立刻把音量应用到总线上。
signal audio_changed
## 界面语言换了（语言页那一行被点了）。main.gd 收到后把所有页面重挂文案。
signal language_changed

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

## Keys 页的行高 / 行距上限。动作数变多（> 8 行，含 RESET）时
## `_build_key_rows` 会按面板可用高度自动压小行距与行高，保证一屏放下。
const KEY_ROW_H := 36.0
const KEY_ROW_STEP := 38.0
## Keys 页能用到的最下沿（面板底 142 + 463 = 605，留一点余量）
const KEYS_BOTTOM := 596.0


# ---------------------------------------------------------------- 配色

const C_TEXT := Color("dbe6f2")
const C_VALUE := Color("f2f6fb")
const C_DIM := Color("5c6a78")
const C_LINE := Color("2f6fd0")
const C_ACCENT := Color("3d8bff")

# ---------------------------------------------------------------- 文案

## 分类标签（图标种类见 GlyphIcon；文字 key 见 locales）。
##
## Keys / Language 是**后加的两个分类**（设计稿上只有前四个）：
## 键位每个动作 × 2 个格子塞不进 Controls；语言是 i18n 之后新加的设置项，
## 单独开一页最直观。
const TABS := [
	{"id": "gameplay", "key": "options.tab.gameplay", "icon": "gear"},
	{"id": "audio", "key": "options.tab.audio", "icon": "speaker"},
	{"id": "video", "key": "options.tab.video", "icon": "monitor"},
	{"id": "controls", "key": "options.tab.controls", "icon": "pad"},
	{"id": "keys", "key": "options.tab.keys", "icon": "keyboard"},
	{"id": "language", "key": "options.tab.language", "icon": "globe"},
]

## 每个分类的选项。
##
## bind 为空 = 还没实现，置灰。bind 有值 = 真接上的设置：
##   "look:<Opt>"   → LookSettings.Opt 的名字
##   "render:<Opt>" → RenderSettings.Opt 的名字（辉光 / 反射 / 遮蔽 / 体积雾 / 柔影 / 抗锯齿）
##   "display:<项>" → DisplaySettings（fullscreen / resolution）
##   "i18n:lang"    → 界面语言（OptionsPanel 自己处理）
##
## 文案全部走 key（locales/*.json）：name_key / value_key / title_key。
## value_key 是置灰项摆着的占位值（"common.on" 这些），纯字面量（如 "80%"）写 "value"。
const PAGES := {
	"gameplay": {
		"title_key": "options.page.gameplay",
		"rows": [
			{"name_key": "options.row.difficulty", "value_key": "value.normal", "bind": ""},
			{"name_key": "options.row.racing_style", "value_key": "value.arcade", "bind": ""},
			{"name_key": "options.row.transmission", "value_key": "value.automatic", "bind": ""},
			{"sep": true},
			{"name_key": "options.row.minimap", "value_key": "common.on", "bind": ""},
			{"name_key": "options.row.raceline", "value_key": "common.on", "bind": ""},
			{"name_key": "options.row.damage", "value_key": "common.off", "bind": ""},
		],
	},
	"audio": {
		"title_key": "options.page.audio",
		"rows": [
			{"name_key": "options.row.master", "bind": "audio:master"},
			{"name_key": "options.row.music", "bind": "audio:music"},
			{"name_key": "options.row.sfx", "bind": "audio:sfx"},
			{"name_key": "options.row.ui", "bind": "audio:ui"},
			{"name_key": "options.row.engine", "bind": "audio:engine"},
			{"name_key": "options.row.vehicle", "bind": "audio:vehicle"},
		],
	},
	"video": {
		"title_key": "options.page.video",
		"rows": [
			{"name_key": "options.row.glow", "bind": "render:glow"},
			{"name_key": "options.row.ssr", "bind": "render:ssr"},
			{"name_key": "options.row.ssao", "bind": "render:ssao"},
			{"name_key": "options.row.volumetric_fog", "bind": "render:volumetric_fog"},
			{"name_key": "options.row.soft_shadow", "bind": "render:soft_shadow"},
			{"name_key": "options.row.antialiasing", "bind": "render:antialiasing"},
			{"name_key": "options.row.camera_view", "bind": "look:view"},
			{"name_key": "options.row.fullscreen", "bind": "display:fullscreen"},
			{"name_key": "options.row.resolution", "bind": "display:resolution"},
		],
	},
	"controls": {
		"title_key": "options.page.controls",
		"rows": [
			{"name_key": "options.row.mouse_look", "bind": "look:enabled"},
			{"name_key": "options.row.sensitivity", "bind": "look:sensitivity"},
			{"name_key": "options.row.auto_recenter", "bind": "look:recenter"},
			{"name_key": "options.row.steering", "value_key": "value.keyboard", "bind": ""},
		],
	},
	# 键位页的行不是写死的：每个动作一行（名字 + 两个键位格），
	# 从 KeyBindings.ACTIONS 现算 —— 动作表加一项，这里就多一行。
	# 原本这里摆着一行置灰的「Keyboard Layout」，现在真接上了，那一行删掉。
	"keys": {
		"title_key": "options.page.keys",
		"rows": [],
	},
	"language": {
		"title_key": "options.page.language",
		"rows": [
			{"name_key": "options.row.language", "bind": "i18n:lang"},
		],
	},
}

var _page_id := "gameplay"
var _tabs: Array = []
var _rows: Array = []
## 行间分隔线：不在 _rows 里（_rows 要跟设置项一一对应），但切页/重建时
## 也得跟着释放 —— 漏掉的话 Gameplay 页的分隔线会残留到别的页面上。
var _row_decor: Array[Control] = []
var _subtitle: Label
var _first_tab: TabItem
var _back_btn: MenuItem
var _apply_btn: MenuItem
var _row_index := 0
## 正在收键的动作名（空 = 没在收键）与槽位（0 / 1）。
## 捕获期间 OptionsPanel 自己把键盘全吃掉（见 _input）。
var _capturing_action := ""
var _capturing_slot := -1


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
	head.setup(I18n.t("options.title"), "")
	head.position = TITLE_POS
	head.size = TITLE_SIZE
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(head)


func _build_tabs() -> void:
	for i in TABS.size():
		var t: Dictionary = TABS[i]
		var tab := TabItem.new()
		tab.setup(I18n.t(str(t["key"])), str(t["icon"]))
		tab.set_meta("id", str(t["id"]))
		tab.position = Vector2(TAB_X, TAB_TOP + float(i) * (TAB_H + TAB_GAP))
		tab.size = Vector2(TAB_W, TAB_H)
		tab.pressed.connect(func(_id): _on_tab_pressed(str(t["id"])))
		add_child(tab)
		_tabs.append(tab)
		if _first_tab == null:
			_first_tab = tab


## 右侧主面板：蓝边板 + 子标题牌 + 选项行。
func _build_panel() -> void:
	var frame := RectBox.new()
	frame.position = Vector2(PANEL_X, PANEL_TOP)
	frame.size = Vector2(PANEL_W, PANEL_H)
	frame.fill = Color(0.02, 0.05, 0.11, 0.86)
	frame.border = Color(0.20, 0.45, 0.85, 0.75)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)

	var sub := RectBox.new()
	sub.position = Vector2(PANEL_X + 14, SUBTITLE_Y)
	sub.size = Vector2(436, 34)
	sub.fill = Color(0.06, 0.12, 0.24, 0.92)
	sub.border = Color(0.28, 0.60, 1.0, 0.9)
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


## 底部两个按钮：左边 BACK（红，取消变体），右边 APPLY（绿，确认变体）。
##
## 样式跟选车页 / 选图页那对按钮一致 —— 同一套「取消 / 确认」的配色语言，
## 玩家在哪儿都认得。
func _build_buttons() -> void:
	_back_btn = MenuItem.new()
	_back_btn.setup(I18n.t("common.back"), Vector2(180, 46), 19)
	_back_btn.set_variant(MenuItem.Variant.CANCEL)
	_back_btn.position = Vector2(36, 634)
	_back_btn.pressed.connect(_close_panel)
	add_child(_back_btn)

	_apply_btn = MenuItem.new()
	_apply_btn.setup(I18n.t("common.apply"), Vector2(150, 50), 20)
	_apply_btn.set_variant(MenuItem.Variant.CONFIRM)
	_apply_btn.always_selected = true
	# always_selected 是 setup() 之后才设的，得手动刷一次外观。
	_apply_btn.set_selected(true)
	_apply_btn.position = Vector2(1078, 630)
	_apply_btn.pressed.connect(_close_panel)
	add_child(_apply_btn)


## 关面板前先把收键状态收掉 —— 否则关闭瞬间还挂着捕获，
## 面板藏了以后下一个按键会被它当成「要绑的键」吞掉。
func _close_panel() -> void:
	_end_capture()
	closed.emit()


## 界面语言换了：整页重建。
##
## 不逐 label 改文案是因为字库对象（RenfsUI.display_font / font 返回的 Font）
## 是跟 I18n.lang() 绑定的 —— 换了语言连字体都得换，重建最省事。
## 保留当前分类和焦点行：切换开关的语言页就在眼前，重建后别把人的位置弄丢。
## 旧子节点当场 remove_child：queue_free 的节点这帧还在树上，会跟新按钮重叠抢输入。
func retranslate() -> void:
	var keep_page := _page_id
	var keep_row := _row_index
	_end_capture()
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_tabs.clear()
	_rows.clear()
	_row_decor.clear()
	_subtitle = null
	_first_tab = null
	_back_btn = null
	_apply_btn = null
	_build()
	if PAGES.has(keep_page):
		_page_id = keep_page
	else:
		_page_id = "gameplay"
	for t in _tabs:
		t.set_picked(str(t.get_meta("id", "")) == _page_id)
	_build_rows()
	_refresh_values()
	if not _rows.is_empty():
		_row_index = clampi(keep_row, 0, _rows.size() - 1)
	if visible:
		if not _rows.is_empty():
			_focus_row(_row_index)
		else:
			focus_first()


# ---------------------------------------------------------------- 切换分类

func _on_tab_pressed(id: String) -> void:
	if id == _page_id:
		return
	AudioManager.play_sfx("click")
	_page_id = id
	_build_rows()
	for t in _tabs:
		t.set_picked(str(t.get_meta("id", "")) == id)


## 当前分类的选项行：重建（不同分类的项不一样）。
func _build_rows() -> void:
	for r in _rows:
		r.queue_free()
	_rows.clear()
	for d in _row_decor:
		if is_instance_valid(d):
			d.queue_free()
	_row_decor.clear()
	# 换页 / 重开面板时正在收键的那一格直接作废（行都没了，捕获挂着没意义）。
	_end_capture()

	var page: Dictionary = PAGES.get(_page_id, {})
	_subtitle.text = I18n.t(str(page.get("title_key", "")))

	var y := ROW_TOP
	if _page_id == "keys":
		y = _build_key_rows(y)
	else:
		y = _build_setting_rows(page, y)
		if _page_id == "audio":
			_build_reset_row(y, I18n.t("audio.reset"), _on_reset_audio)

	_row_index = 0


## Keys 页的行：每个动作一行（名字 + 两个键位格），末尾一条 RESET TO DEFAULTS。
##
## 行数按动作表现算，所以行距 / 行高也是现算的：行少时用满 KEY_ROW_STEP /
## KEY_ROW_H，多了（比如加上灯光 4 个动作 = 11 行 + RESET）就整列压紧到面板底
## 之上，不把 RESET 行挤到下面的 BACK / APPLY 按钮里去。
func _build_key_rows(y: float) -> float:
	var n := KeyBindings.ACTIONS.size() + 1  # + RESET 行
	var step := minf(KEY_ROW_STEP, (KEYS_BOTTOM - y) / float(n))
	var row_h := minf(KEY_ROW_H, step - 1.5)
	for action in KeyBindings.ACTIONS.keys():
		var act := str(action)
		var row := KeyRow.new()
		row.setup(act, I18n.t("keys.action." + act), row_h)
		row.position = Vector2(ROW_X, y)
		row.size = Vector2(ROW_W, row_h)
		row.set_codes(KeyBindings.current(act))
		var idx := _rows.size()
		row.cell_pressed.connect(func(slot: int): _on_cell_pressed(idx, slot))
		row.nav_requested.connect(func(step: int): _focus_row(posmod(idx + step, maxi(_rows.size(), 1))))
		row.focus_entered.connect(func(): _row_index = idx)
		add_child(row)
		_rows.append(row)
		y += step
	_build_reset_row(y, I18n.t("keys.reset"), _on_reset_keys, row_h)
	return y + step


## 普通分类的行：◀ 名字 值 ▶，没接上的置灰。
func _build_setting_rows(page: Dictionary, y: float) -> float:
	for entry: Dictionary in page.get("rows", []):
		if bool(entry.get("sep", false)):
			var sep := ColorRect.new()
			sep.color = Color(0.30, 0.58, 0.95, 0.45)
			sep.position = Vector2(ROW_X + 16, y + 8)
			sep.size = Vector2(ROW_W - 32, 2)
			sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(sep)
			_row_decor.append(sep)
			# 分隔线只占一小段行距，别把后面的行往下推
			y += 20
			continue
		var row := SettingRow.new()
		row.setup(I18n.t(str(entry["name_key"])), str(entry.get("bind", "")))
		row.position = Vector2(ROW_X, y)
		row.size = Vector2(ROW_W, ROW_H)
		row.set_enabled(_row_enabled(entry))
		row.set_value(_value_of(entry))
		var idx := _rows.size()
		row.pressed.connect(func(dir: int): _on_row_pressed(entry, idx, dir))
		add_child(row)
		_rows.append(row)
		y += ROW_STEP

	return y


## 一整行的重置按钮（Keys 页的重置键位 / Audio 页的重置音频设置共用这套外观）。
func _build_reset_row(y: float, title: String, callback: Callable, row_h: float = KEY_ROW_H) -> Control:
	var reset := ButtonRow.new()
	reset.title = title
	reset.position = Vector2(ROW_X, y)
	reset.size = Vector2(ROW_W, row_h)
	var ridx := _rows.size()
	reset.nav_requested.connect(func(step: int): _focus_row(posmod(ridx + step, maxi(_rows.size(), 1))))
	reset.focus_entered.connect(func(): _row_index = ridx)
	reset.pressed.connect(callback)
	add_child(reset)
	_rows.append(reset)
	return reset


## 点一行 = 切一档（点左箭头是上一档，其余是下一档）。
func _on_row_pressed(entry: Dictionary, row_index: int, dir: int) -> void:
	_row_index = row_index
	_step_row(entry, dir)


## 按方向切一档（左右箭头 / 键盘左右键）。
func _step_row(entry: Dictionary, dir: int) -> void:
	var bind := str(entry.get("bind", ""))
	if bind == "":
		# 置灰项：点/按了也给个反馈，不是没听见
		AudioManager.play_sfx("error")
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
	elif bind.begins_with("i18n:"):
		# 语言：在 SUPPORTED 里循环切。真正重挂界面文案由 main.gd 收到
		# language_changed 之后做（它要把每个页面都重建一遍）。
		var langs: Array = I18n.SUPPORTED
		var cur: int = langs.find(I18n.lang())
		var next := posmod(cur + dir, langs.size())
		I18n.set_lang(str(langs[next]))
		language_changed.emit()
	elif bind.begins_with("audio:"):
		var opt3 := _audio_opt(bind.substr(6))
		var n3: int = AudioSettings.option(opt3)["values"].size()
		AudioSettings.set_value(opt3, posmod(AudioSettings.value_of(opt3) + dir, n3))
		audio_changed.emit()
	elif bind.begins_with("display:"):
		var kind := bind.substr(8)
		if kind == "fullscreen":
			DisplaySettings.set_fullscreen(not DisplaySettings.fullscreen())
			DisplaySettings.apply()
		elif kind == "resolution":
			# 全屏跟显示器走，分辨率不让改（置灰行的错误音在上面已给）
			if DisplaySettings.fullscreen():
				AudioManager.play_sfx("error")
				return
			DisplaySettings.cycle_resolution(dir)
			DisplaySettings.apply()
	_refresh_values()
	AudioManager.play_sfx("toggle")


func _refresh_values() -> void:
	if _page_id == "keys":
		_refresh_keys()
		return
	var page: Dictionary = PAGES.get(_page_id, {})
	var i := 0
	for entry: Dictionary in page.get("rows", []):
		if bool(entry.get("sep", false)):
			continue
		if i < _rows.size():
			# 得走 set_value()：直接赋值不会更新标签文字（值变了显示不变）。
			var sr := _rows[i] as SettingRow
			sr.set_value(_value_of(entry))
			# 可行性也可能随别的行变（切全屏 → 分辨率那一行置灰 / 恢复）
			sr.set_enabled(_row_enabled(entry))
		i += 1


## 刷新 Keys 页所有键位格的文字（改键 / 重置之后调入）
func _refresh_keys() -> void:
	for r in _rows:
		if r is KeyRow:
			var kr := r as KeyRow
			kr.set_codes(KeyBindings.current(kr.action))


# ---------------------------------------------------------------- 值

## 这一行现在能不能改：没接上的 bind 为空 → 置灰；分辨率在全屏时置灰
## （全屏按显示器分辨率走，没有可选的窗口尺寸）。
func _row_enabled(entry: Dictionary) -> bool:
	var bind := str(entry.get("bind", ""))
	if bind == "display:resolution":
		return not DisplaySettings.fullscreen()
	return bind != ""


func _value_of(entry: Dictionary) -> String:
	var bind := str(entry.get("bind", ""))
	if bind.begins_with("look:"):
		return _look_value_text(_look_opt(bind.substr(5)))
	if bind.begins_with("render:"):
		return _render_value_text(_render_opt(bind.substr(7)))
	if bind == "display:fullscreen":
		return I18n.t("common.on") if DisplaySettings.fullscreen() else I18n.t("common.off")
	if bind == "display:resolution":
		return DisplaySettings.resolution_text()
	if bind.begins_with("i18n:"):
		# 语言名用各自的母语写法（"English" / "简体中文" / "日本語"）
		return I18n.t("lang." + I18n.lang())
	if bind.begins_with("audio:"):
		return _audio_value_text(_audio_opt(bind.substr(6)))
	var vk := str(entry.get("value_key", ""))
	if vk != "":
		return I18n.t(vk)
	return str(entry.get("value", ""))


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
	match name:
		"glow":
			return RenderSettings.Opt.GLOW
		"ssr":
			return RenderSettings.Opt.SSR
		"ssao":
			return RenderSettings.Opt.SSAO
		"volumetric_fog":
			return RenderSettings.Opt.VOLUMETRIC_FOG
		"soft_shadow":
			return RenderSettings.Opt.SOFT_SHADOW
		"antialiasing":
			return RenderSettings.Opt.ANTIALIASING
	return 0


func _audio_opt(name: String) -> int:
	match name:
		"master":
			return AudioSettings.Opt.MASTER
		"music":
			return AudioSettings.Opt.MUSIC
		"sfx":
			return AudioSettings.Opt.SFX
		"engine":
			return AudioSettings.Opt.ENGINE
		"ui":
			return AudioSettings.Opt.UI
		"vehicle":
			return AudioSettings.Opt.VEHICLE
	return 0


func _audio_value_text(opt: int) -> String:
	if opt == AudioSettings.Opt.MASTER or opt == AudioSettings.Opt.MUSIC or opt == AudioSettings.Opt.SFX:
		return "%d%%" % AudioSettings.percent(opt)
	return I18n.t("common.on") if AudioSettings.value_of(opt) == 0 else I18n.t("common.off")


func _look_value_text(opt: int) -> String:
	var v := LookSettings.value_of(opt)
	match opt:
		LookSettings.Opt.ENABLED, LookSettings.Opt.RECENTER:
			# 设置里 0 = 开、1 = 关
			return I18n.t("common.on") if v == 0 else I18n.t("common.off")
		LookSettings.Opt.SENSITIVITY:
			var n: int = LookSettings.option(opt)["values"].size()
			return I18n.t("look.sensitivity.%d" % clampi(v, 0, n - 1))
		LookSettings.Opt.VIEW:
			var ids: Array = _view_ids()
			var id := str(ids[clampi(v, 0, ids.size() - 1)])
			return I18n.t("camera." + id)
	return str(v)


## 画面设置的值文案。
##
## 值是 i18n 键（"common.on" / "value.msaa_4x"）：两档的项显示开 / 关，
## 抗锯齿是三档（4× / 2× / 关），各显示各的键。
func _render_value_text(opt: int) -> String:
	var vals: Array = RenderSettings.option(opt)["values"]
	var v: int = clampi(RenderSettings.value_of(opt), 0, vals.size() - 1)
	return I18n.t(str(vals[v]))


## 视角 id 表（按 CameraRig.VIEWS 的顺序）
func _view_ids() -> Array:
	var out: Array = []
	for v: Dictionary in CameraRig.VIEWS:
		out.append(str(v["id"]))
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
		AudioManager.play_sfx("menu_close")
		closed.emit()
		get_viewport().set_input_as_handled()
		return
	# 焦点在选项行上：左右改值，上下一行。
	#
	# KeyRow / ButtonRow 不走这里：它们在 _gui_input 里自己把方向键和 Enter
	# 吃掉（accept_event）。交给 _unhandled_input 的话，Godot 的默认焦点导航
	# 会先一步把焦点挪到隔壁控件上（实测：在行上按 →，焦点直接跳走，
	# 本函数根本收不到事件）。
	if _focus_on_row():
		var f := get_viewport().gui_get_focus_owner()
		if not (f is SettingRow):
			return
		if event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right"):
			var dir := -1 if event.is_action_pressed("ui_left") else 1
			var entry := _row_at(_row_index)
			if not entry.is_empty():
				_step_row(entry, dir)
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("ui_down") or event.is_action_pressed("ui_up"):
			var step := -1 if event.is_action_pressed("ui_up") else 1
			AudioManager.play_sfx("hover")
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


## 改键捕获：按下的这个键就是「要绑的键」。
##
## 放在 _input 而不是 _unhandled_input：捕获期间任何按键都归它管，
## 不能让左 / 右 / 上 / 下 / Esc 先被菜单导航吃掉 —— 玩家想绑 ← 键，
## 结果页面翻了一行，还绑不上。
## （_input 跑在 GUI 事件和 _unhandled_input 之前，set_input_as_handled() 一挡到底。）
func _input(event: InputEvent) -> void:
	if not visible or _capturing_action.is_empty():
		return
	if event is InputEventKey:
		var k := event as InputEventKey
		if not k.pressed or k.echo:
			return
		if k.keycode == KEY_ESCAPE:
			# Esc = 取消这次捕获：绑定没动过
			AudioManager.play_sfx("cancel")
			_end_capture()
		else:
			var code := k.physical_keycode
			if code == 0:
				code = k.keycode
			_toggle_key(_capturing_action, _capturing_slot, code)
			AudioManager.play_sfx("confirm")
			_end_capture()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		# 点面板别处（没点在格子上）= 放弃这次捕获。
		# 不放开的话捕获会一直挂着，之后随手按的键全被当成绑定吞掉。
		# 只看按下（抬起是刚才那次点击的尾巴，会把刚开始的捕获立刻掐掉）。
		# 这里不拦事件：点到的控件该响还得响（点格子会接着开新的捕获）。
		if (event as InputEventMouseButton).pressed:
			_end_capture()


## 开始收键：只改被点（选中）的那一格
func _begin_capture(action: String, slot: int) -> void:
	_capturing_action = action
	_capturing_slot = slot
	_refresh_capture_view()


## 结束收键
func _end_capture() -> void:
	if _capturing_action.is_empty():
		return
	_capturing_action = ""
	_capturing_slot = -1
	_refresh_capture_view()


## 刷新键位格的显示（含「正在收键」的高亮）
func _refresh_capture_view() -> void:
	for r in _rows:
		if r is KeyRow:
			var kr := r as KeyRow
			kr.set_capturing_slot(_capturing_slot if kr.action == _capturing_action else -1)
			kr.set_codes(KeyBindings.current(kr.action))


## 收键期间按下某个键：写进被点的那个槽位
##
## 规则参考 race 项目的 _toggle_key：
##   槽位里已经有别的键 → 换成这个键
##   按的是槽位里原来的键 → 清空这一格（留一格空的）
##   这个键在同动作的另一格里 → 从那格挪过来（一个动作里同一个键只出现一次）
func _toggle_key(action: String, slot: int, code: int) -> void:
	var codes := KeyBindings.current(action)
	for i in codes.size():
		if int(codes[i]) == code and i != slot:
			codes.remove_at(i)
			if i < slot:
				slot -= 1
			break
	if slot < codes.size():
		if int(codes[slot]) == code:
			codes.remove_at(slot)
		else:
			codes[slot] = code
	else:
		codes.append(code)
	KeyBindings.rebind(action, codes)


func _on_cell_pressed(row_index: int, slot: int) -> void:
	AudioManager.play_sfx("click")
	_row_index = row_index
	var row := _rows[row_index] as KeyRow
	row.set_active_slot(slot)
	_begin_capture(row.action, slot)


func _on_reset_keys() -> void:
	AudioManager.play_sfx("confirm")
	KeyBindings.reset_all()
	_end_capture()
	_refresh_keys()


## Audio 页底部「恢复默认」：全部音频设置回默认值，并立刻应用到总线。
func _on_reset_audio() -> void:
	AudioSettings.reset_all()
	audio_changed.emit()
	_refresh_values()
	AudioManager.play_sfx("confirm")


func _focus_on_row() -> bool:
	var f := get_viewport().gui_get_focus_owner()
	return f is SettingRow or f is KeyRow or f is ButtonRow


## 把焦点落到第 index 行。
func _focus_row(index: int) -> void:
	if _rows.is_empty():
		return
	var i := clampi(index, 0, _rows.size() - 1)
	_row_index = i
	(_rows[i] as Control).grab_focus()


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
	AudioManager.play_sfx("hover")
	(_tabs[next] as TabItem).grab_focus()


# ---------------------------------------------------------------- 内部控件

## 边框板（矩形）。Godot 的 StyleBoxFlat 画不出描边发光，只能自己画多边形。
class RectBox extends Control:
	var fill := Color(0.03, 0.06, 0.12, 0.9)
	var border := Color(0.25, 0.55, 1.0, 0.7)
	var glow := false

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 0.0 or h <= 0.0:
			return
		var pts := PackedVector2Array([
			Vector2(0.0, 0.0), Vector2(w, 0.0),
			Vector2(w, h), Vector2(0.0, h),
		])
		draw_colored_polygon(pts, fill)
		var closed := PackedVector2Array(pts)
		closed.append(pts[0])
		if glow:
			for i in 3:
				var g := Color(0.24, 0.55, 1.0, 0.10 + 0.05 * float(i))
				draw_polyline(closed, g, 6.0 + float(i) * 3.0, true)
		draw_polyline(closed, border, 2.0, true)


## 左侧分类标签：板 + 剪影图标 + 文字。
##
## 自己处理点击（不是 Button）：Button 的 pressed 信号不带点击位置，
## 而这里要靠位置区分「点在标签上」和别的。
class TabItem extends Control:
	signal pressed(id: String)

	var title := ""
	var icon_kind := "gear"
	var picked := false

	var _icon: GlyphIcon
	var _label: Label

	func setup(t: String, kind: String) -> void:
		title = t
		icon_kind = kind
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

		_icon = GlyphIcon.new()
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
		var pts := PackedVector2Array([
			Vector2(0.0, 0.0), Vector2(w, 0.0),
			Vector2(w, h), Vector2(0.0, h),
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

	## 切可用 / 置灰外观（置灰 = 暗底 + 暗字 + 暗箭头，仍可聚焦）
	func set_enabled(on: bool) -> void:
		if enabled == on:
			return
		enabled = on
		var name_col := Color("dbe6f2") if on else C_DIM
		var val_col := Color("f2f6fb") if on else C_DIM
		var arrow_col := Color("8fc0ff") if on else Color("4a5461")
		if _name != null:
			_name.add_theme_color_override("font_color", name_col)
		if _value != null:
			_value.add_theme_color_override("font_color", val_col)
		if _left != null:
			_left.color = arrow_col
			_left.queue_redraw()
		if _right != null:
			_right.color = arrow_col
			_right.queue_redraw()
		queue_redraw()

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
		var pts := PackedVector2Array([
			Vector2(0.0, 0.0), Vector2(w, 0.0),
			Vector2(w, h), Vector2(0.0, h),
		])
		draw_colored_polygon(pts,
			Color(0.07, 0.12, 0.22, 0.88) if enabled else Color(0.04, 0.05, 0.08, 0.72))
		var closed := PackedVector2Array(pts)
		closed.append(pts[0])
		draw_polyline(closed,
			Color(0.32, 0.58, 0.95, 0.75) if enabled else Color(0.26, 0.30, 0.37, 0.55),
			1.5, true)
		if enabled and has_focus():
			draw_polyline(closed, Color(0.45, 0.78, 1.0, 0.9), 2.0, true)


## 键位行：动作名 + 两个键位格（对应 KeyBindings.SLOTS），照设置行的样子画。
##
## 两个格子是「各管各的槽位」—— 点哪一格就只改哪一格，另一格原样不动。
## 格子外观三种状态：空着（占位符）/ 有键 / 正在等下一个键（黄框）。
class KeyRow extends Control:
	signal cell_pressed(slot: int)
	## 键盘上下要换行（交给 OptionsPanel 去找下一行该聚焦谁）
	signal nav_requested(step: int)

	## 格子几何（行内坐标）：两格各 140 宽，居中摆在右半区，
	## 跟设置行的值区（318..538）大致对齐。cell_h / cell_y 按行高自适应
	## （row_h = 36 时就是原来的 28 / 4；行被压紧时跟着收）。
	const CELL_W := 140.0
	const CELL_H := 28.0
	const CELL_Y := 4.0
	const CELL1_X := 346.0
	const CELL2_X := 502.0

	var action := ""
	## 当前键盘选中的格子（Enter 会改这一格）
	var active_slot := 0
	## 正在收键的格子（-1 = 没在收）
	var capturing_slot := -1
	var codes: Array = []
	var cell_h := CELL_H
	var cell_y := CELL_Y

	var _name: Label
	var _cells: Array = []

	func setup(act: String, title: String, row_h: float = 36.0) -> void:
		action = act
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		cell_h = clampf(row_h - 8.0, 16.0, CELL_H)
		cell_y = (row_h - cell_h) * 0.5
		var name_fs := 22 if row_h >= 34.0 else 18
		var cell_fs := 19 if cell_h >= 26.0 else 17

		_name = Label.new()
		_name.text = title
		_name.add_theme_font_override("font", RenfsUI.display_font(800, -0.2))
		_name.add_theme_font_size_override("font_size", name_fs)
		_name.add_theme_color_override("font_color", C_TEXT)
		_name.add_theme_color_override("font_outline_color", Color("070d18"))
		_name.add_theme_constant_override("outline_size", 6 if row_h >= 34.0 else 4)
		_name.position = Vector2(46, (row_h - float(name_fs) * 1.32) * 0.5)
		_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_name)

		for i in KeyBindings.SLOTS:
			var lbl := Label.new()
			lbl.add_theme_font_override("font", RenfsUI.display_font(800, -0.2))
			lbl.add_theme_font_size_override("font_size", cell_fs)
			lbl.add_theme_color_override("font_color", C_VALUE)
			lbl.add_theme_color_override("font_outline_color", Color("070d18"))
			lbl.add_theme_constant_override("outline_size", 5 if cell_h >= 26.0 else 4)
			lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			lbl.position = Vector2(CELL1_X if i == 0 else CELL2_X, cell_y)
			lbl.size = Vector2(CELL_W, cell_h)
			lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(lbl)
			_cells.append(lbl)

		focus_entered.connect(func(): queue_redraw())
		focus_exited.connect(func(): queue_redraw())
		_refresh_cells()

	func set_codes(c: Array) -> void:
		codes = c
		_refresh_cells()

	func set_active_slot(s: int) -> void:
		active_slot = clampi(s, 0, KeyBindings.SLOTS - 1)
		queue_redraw()

	func set_capturing_slot(s: int) -> void:
		capturing_slot = s
		_refresh_cells()

	func _refresh_cells() -> void:
		for i in _cells.size():
			var lbl := _cells[i] as Label
			if not is_instance_valid(lbl):
				continue
			var text := KeyBindings.EMPTY_TEXT
			if capturing_slot == i:
				text = "..."
			elif i < codes.size():
				text = KeyBindings.key_name(int(codes[i]))
			lbl.text = text
			# 空着的那格的占位符压暗，不然跟真键名一样亮
			var col := C_VALUE
			if text == KeyBindings.EMPTY_TEXT:
				col = Color("5f6f7f")
			if capturing_slot == i:
				col = Color("ffd83d")
			lbl.add_theme_color_override("font_color", col)
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				grab_focus()
				# 点在哪个格子上就是改哪一格（两格之间的分界取中点）
				var slot := 0 if mb.position.x < (CELL1_X + CELL2_X) * 0.5 else 1
				active_slot = slot
				cell_pressed.emit(slot)
				accept_event()
			return
		# 键盘：方向键 / Enter 必须在这里吃掉（accept_event）。
		# 放给 _unhandled_input 的话，Godot 的默认焦点导航先一步把焦点挪到
		# 隔壁控件上（实测：按 → 焦点直接跳走），这边根本轮不到。
		if event is InputEventKey:
			var k := event as InputEventKey
			if not k.pressed or k.echo:
				return
			match k.keycode:
				KEY_LEFT:
					set_active_slot(0)
					accept_event()
				KEY_RIGHT:
					set_active_slot(1)
					accept_event()
				KEY_ENTER, KEY_KP_ENTER:
					# Enter = 在选中的格子上开始收键（跟点那一格一样）
					cell_pressed.emit(active_slot)
					accept_event()
				KEY_UP:
					nav_requested.emit(-1)
					accept_event()
				KEY_DOWN:
					nav_requested.emit(1)
					accept_event()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 0.0 or h <= 0.0:
			return
		draw_rect(Rect2(0, 0, w, h), Color(0.07, 0.12, 0.22, 0.88))
		draw_rect(Rect2(0, 0, w, h),
			Color(0.45, 0.78, 1.0, 0.9) if has_focus() else Color(0.32, 0.58, 0.95, 0.75),
			false, 2.0 if has_focus() else 1.5)
		for i in KeyBindings.SLOTS:
			_draw_cell(i)

	func _draw_cell(i: int) -> void:
		var r := Rect2(CELL1_X if i == 0 else CELL2_X, cell_y, CELL_W, cell_h)
		var fill := Color(0.05, 0.09, 0.17, 0.92)
		var border := Color(0.30, 0.52, 0.85, 0.55)
		if capturing_slot == i:
			# 正在等键：黄框 —— 只有这一格亮黄，一眼看出「现在按的键会进这里」
			fill = Color(0.20, 0.16, 0.04, 0.95)
			border = Color("ffd83d")
		elif has_focus() and active_slot == i:
			fill = Color(0.09, 0.16, 0.30, 0.95)
			border = Color(0.45, 0.78, 1.0, 0.95)
		draw_rect(r, fill)
		draw_rect(r, border, false, 1.5)


## 整行就是一个按钮的行（Keys 页的 RESET TO DEFAULTS）。
##
## 没有 ◀ ▶ 也没有键位格 —— 外观跟旁边的设置行同一套底色 / 描边，
## 看起来还是一张列表；文字居中，点一下（或 Enter）就触发。
class ButtonRow extends Control:
	signal pressed
	signal nav_requested(step: int)

	var title := ""

	func _init() -> void:
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	func _ready() -> void:
		focus_entered.connect(func(): queue_redraw())
		focus_exited.connect(func(): queue_redraw())

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				grab_focus()
				pressed.emit()
				accept_event()
			return
		if event is InputEventKey:
			var k := event as InputEventKey
			if not k.pressed or k.echo:
				return
			match k.keycode:
				KEY_ENTER, KEY_KP_ENTER:
					pressed.emit()
					accept_event()
				KEY_UP:
					nav_requested.emit(-1)
					accept_event()
				KEY_DOWN:
					nav_requested.emit(1)
					accept_event()
				KEY_LEFT, KEY_RIGHT:
					# 这一行没有可切的东西：也吃掉，别让默认焦点导航把焦点挪走
					accept_event()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 0.0 or h <= 0.0:
			return
		draw_rect(Rect2(0, 0, w, h), Color(0.06, 0.10, 0.18, 0.88))
		draw_rect(Rect2(0, 0, w, h),
			Color(0.45, 0.78, 1.0, 0.9) if has_focus() else Color(0.32, 0.46, 0.70, 0.55),
			false, 2.0 if has_focus() else 1.5)
		var font := RenfsUI.display_font(900, -0.2)
		var fs := 20 if h >= 33.0 else 17
		var asc := font.get_ascent(fs)
		var desc := font.get_descent(fs)
		var baseline := (h - (asc + desc)) * 0.5 + asc
		draw_string(font, Vector2(0, baseline), title, HORIZONTAL_ALIGNMENT_CENTER, w, fs,
			Color("eaf2ff") if has_focus() else Color("9fc6ff"))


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
