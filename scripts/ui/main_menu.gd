extends Control
## 主菜单（第一屏）：按设计稿做的 NFS 风格界面。
##
## 版面：背景大图 + 左侧压暗渐变 + 文字 LOGO + 一列斜切菜单条 + 底部按键提示。
##
## 层级关系：Quick Race 进**选地图页**（scripts/ui/map_select.gd），选完点下一步
## 进**选车页**（scripts/ui/car_select.gd），选好点开始游戏才开赛；
## Career / Multiplayer 还没做，置灰标 SOON；Options 是独立一层上的设置页
## （scripts/ui/options_panel.gd，由 main.gd 持有 —— 主菜单和暂停菜单共用一个）。
##
## 文案走 I18n（英文 / 简体中文 / 日文）：菜单项的节点名用**英文 id**
## （QuickRace / Options …），不随语言变 —— 门禁按名字找节点，语言一变名字就
## 找不到是静默失败。显示文字每次重建时从 I18n 取。
## LOGO「reNFS」和红条「HOT PURSUIT」是品牌字，不翻译、固定拉丁展示字。

signal quick_race_requested
signal options_requested
signal map_editor_requested
signal quit_requested

const TEX_BG := "res://assets/image/main_bg.png"

const C_DEEP := Color("050a12")
const C_BLUE := Color("3d8bff")
const C_BLUE_SOFT := Color("8fb6ff")
const C_YELLOW := Color("ffd83d")
const C_TEXT := Color("e8eef5")

## 菜单条的几何。左边 11% 的斜切 + 右边 20% 的方格旗，文字只占中间那段。
const ITEM_W := 470.0
const ITEM_H := 46.0
const ITEM_GAP := 10.0
const MENU_X := 58.0
const MENU_TOP := 250.0

var _items: Array[MenuItem] = []
var _first_enabled: MenuItem


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()


# ---------------------------------------------------------------- build

func _build() -> void:
	_add_background()
	_add_logo()
	_add_menu()
	_add_footer()


## 语言切换：整页重建（文案和字库都跟着换）。
## 节点本身不动 —— main.gd 拿着这个实例，信号连接也还在。
func retranslate() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_items.clear()
	_first_enabled = null
	_build()


## 背景大图 + 左侧压暗 + 底部压暗 + 蓝色边框。
func _add_background() -> void:
	var bg := TextureRect.new()
	bg.texture = load(TEX_BG)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	# 左边压一层暗的：菜单和 LOGO 都压在这半边上，不压暗就看不清字。
	add_child(_gradient(Color(0.01, 0.03, 0.07, 0.93), Color(0.01, 0.03, 0.07, 0.0), Vector2(0, 0), Vector2(0.62, 1)))
	# 底部也压一层：按键提示那行压在亮路面上会看不清。
	add_child(_gradient(Color(0.01, 0.03, 0.07, 0.0), Color(0.01, 0.02, 0.05, 0.9), Vector2(0, 0.74), Vector2(1, 1)))

	var frame := Frame.new()
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)


## 左右（or 上下）线性渐变的遮罩贴图。
func _gradient(from: Color, to: Color, from_uv: Vector2, to_uv: Vector2) -> TextureRect:
	var g := Gradient.new()
	g.set_color(0, from)
	g.set_color(1, to)
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 256
	gt.height = 256
	gt.fill_from = from_uv
	gt.fill_to = to_uv
	var tr := TextureRect.new()
	tr.texture = gt
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


## 文字 LOGO：「reNFS」用字体画出来（没有 LOGO 素材，先用文字顶着）。
func _add_logo() -> void:
	var logo := Logo.new()
	logo.position = Vector2(MENU_X - 4, 30)
	logo.custom_minimum_size = Vector2(560, 104)
	logo.size = Vector2(560, 104)
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(logo)

	var banner := Banner.new()
	banner.position = Vector2(MENU_X + 6, 138)
	banner.custom_minimum_size = Vector2(330, 32)
	banner.size = Vector2(330, 32)
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(banner)


func _add_menu() -> void:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", int(ITEM_GAP))
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.position = Vector2(MENU_X, MENU_TOP)
	col.size = Vector2(ITEM_W, 0)
	add_child(col)

	# 六项。Career / Multiplayer 还没做 —— 置灰标 SOON，键鼠都跳过它们，
	# 避免玩家按了半天没反应。选车不再单列一项：快速游戏里走
	# 「选地图 → 下一步 → 选车 → 开始游戏」。
	# MapEditor 是可视化地图编辑器（M8）—— 改赛道的入口。
	_add_item(col, "QuickRace", "menu.quick_race", true)
	_add_item(col, "Career", "menu.career", false, "menu.soon")
	_add_item(col, "Multiplayer", "menu.multiplayer", false, "menu.soon")
	_add_item(col, "MapEditor", "menu.map_editor", true)
	_add_item(col, "Options", "menu.options", true)
	_add_item(col, "Quit", "menu.quit", true)


## id 是节点名（英文，稳定不随语言变）；key 是显示文案的翻译 key；
## tag_key 非空时在文字后面挂个小标签（SOON）。
func _add_item(col: VBoxContainer, id: String, key: String, enabled: bool, tag_key: String = "") -> void:
	var item := MenuItem.new()
	item.name = id
	# disabled 要在 setup 之前设：setup 结尾会按 disabled 重画一次外观。
	item.disabled = not enabled
	item.setup(I18n.t(key), Vector2(ITEM_W, ITEM_H), 22)
	if tag_key != "":
		item.set_tag(I18n.t(tag_key))
	if enabled:
		if _first_enabled == null:
			_first_enabled = item
		match id:
			"QuickRace":
				item.pressed.connect(func(): quick_race_requested.emit())
			"MapEditor":
				item.pressed.connect(func(): map_editor_requested.emit())
			"Options":
				item.pressed.connect(func(): options_requested.emit())
			"Quit":
				item.pressed.connect(func(): quit_requested.emit())
	col.add_child(item)
	_items.append(item)


# ---------------------------------------------------------------- footer

func _add_footer() -> void:
	# 左下角原来有 ✕ Select / △ Back 两个手柄按键提示，按要求去掉了 ——
	# 底图上那块位置空着反而干净，键盘操作习惯大家都熟。
	var ver := Label.new()
	ver.text = app_version()
	# 版本号是数字 + v，固定拉丁展示字
	ver.add_theme_font_override("font", RenfsUI.display_font(700, -0.1, 0.0, true))
	ver.add_theme_font_size_override("font_size", 13)
	ver.add_theme_color_override("font_color", Color(1, 1, 1, 0.35))
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ver.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ver.position = Vector2(1080, 654)
	ver.size = Vector2(150, 24)
	add_child(ver)


## 版本号。
##
## 单一来源放在 project.godot 的 application/config/version ——
## 那里也是 Windows 导出时写进 exe 文件版本号的地方，改一处就够，
## 不用在界面代码里再抄一份（抄的那份迟早会忘改）。
static func app_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "v0.0.0"))


# ---------------------------------------------------------------- focus

## 设置页盖在主菜单上时，主菜单那一列不许再抢焦点 ——
## 不然 Tab 几下就跑到面板背后的菜单项上，看着像面板自己关了。
func set_items_focusable(on: bool) -> void:
	for item in _items:
		if item.disabled:
			continue
		item.focus_mode = Control.FOCUS_ALL if on else Control.FOCUS_NONE


## 键盘第一下落在哪个菜单项上。
func focus_first() -> void:
	if _first_enabled != null:
		_first_enabled.grab_focus.call_deferred()


## 从二级页面回主菜单时，把焦点还回第一项。
func focus_default() -> void:
	focus_first()


# ---------------------------------------------------------------- 内部控件

## 「reNFS」文字 LOGO：投影 + 深蓝勾边 + 金属面 + 一点高光。
class Logo extends Control:
	var text := "reNFS"
	var font_size := 112

	func _draw() -> void:
		# 品牌 LOGO：不随界面语言变，固定拉丁展示字（Anton）
		var f := RenfsUI.display_font(900, -0.30, 0.04, true)
		var base := Vector2(0, font_size * 0.84)
		# 落在车身上的投影
		draw_string(f, base + Vector2(5, 7), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0, 0, 0, 0.5))
		# 深蓝勾边：NFS 的 LOGO 全靠这圈厚边撑住立体感
		draw_string_outline(f, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 14, Color("061020"))
		# 金属面
		draw_string(f, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color("e6edf4"))
		# 一点顶部高光，整块字就有反光的感觉了
		draw_string(f, base + Vector2(-2, -3), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(1, 1, 1, 0.2))


## LOGO 下面那条红色横幅（对应设计稿的 HOT PURSUIT）。
class Banner extends Control:
	var text := "HOT PURSUIT"

	func _draw() -> void:
		var w := size.x
		var h := size.y
		draw_rect(Rect2(0, 0, w, h), Color("e01b24"))
		draw_rect(Rect2(0, 0, w, 3), Color(1, 0.45, 0.45, 0.55))
		# 红条上的 HOT PURSUIT 也是品牌字，不翻译，固定拉丁展示字
		var f := RenfsUI.display_font(800, -0.18, 0.0, true)
		draw_string(f, Vector2(14, h * 0.74), text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(h * 0.5), Color("ffffff"))


## 屏幕边框：设计稿四周有一圈蓝线。
class Frame extends Control:
	func _draw() -> void:
		var s := size
		draw_rect(Rect2(7, 7, s.x - 14, s.y - 14), Color(0.24, 0.55, 1.0, 0.5), false, 2.0)
		draw_rect(Rect2(0, 0, s.x, 3), Color(0.55, 0.75, 1.0, 0.8), false, 3.0)
