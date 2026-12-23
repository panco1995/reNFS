extends CanvasLayer
## 暂停菜单：按 design/pause.png 重做。
##
## 版面跟设计稿一一对应：
## - 左上角「PAUSED」标题牌（跟设置页的 OPTIONS 牌同位，换页时标题牌不动）
## - 左侧一列四条斜切菜单条：**Resume Game / Restart Race / Options /
##   Quit to Main Menu**，右端按设计稿呈阶梯状收窄
## - 底下左角是按键提示（✕ Select / △ Back）
##
## 四条都是普通菜单项样式（暗底 + 银边 + 暗方格旗），当前聚焦的那条变成
## 蓝框发光 + 亮方格旗 —— 跟设计稿里 Resume Game 那条的选中态一样。
## 这套配色跟主菜单是同一套，不另起「绿=确认 红=取消」那套：
## 设计稿里四条是同一种条目，只有选中与否的区别。
##
## 「设置」进的是 scripts/ui/options_panel.gd，跟主菜单点 OPTIONS 是**同一个
## 设置页实例**（挂在 main.gd 的独立 CanvasLayer 上），不是两份 —— 视角 /
## 画面设置只在一处改。

signal resume_requested
signal restart_requested
signal options_requested
signal exit_requested

## 标题牌：跟设置页的 OPTIONS 牌同位。
const TITLE_POS := Vector2(23, 8)
const TITLE_SIZE := Vector2(666, 95)

## 四条菜单条。
##
## 宽度按设计稿收窄（右端阶梯），但**文字起点统一** —— MenuItem 的文字从
## 条宽的 3% 处起排（PAD_RATIO），条子越宽字起得越靠右，不统一的话四条
## 的字看着是散的。所以条子左缘 = 统一起点 - 0.03 × 宽。
const BAR_H := 46.0
const BAR_GAP := 8.0
const BAR_TOP := 230.0
const TEXT_X := 160.0

## [文案 key, 条宽]：宽度是设计稿量出来换算到 1280 的，各语言共用同一组宽度；
## 文字由 I18n 按当前语言取。
const BARS := [
	["pause.resume", 545.0],
	["pause.restart", 486.0],
	["pause.options", 440.0],
	["pause.quit", 417.0],
]

## 当前赛道 · 车辆：摆在标题牌正下方，跟四条菜单的文字对齐。
##
## 不能放底部 —— 底部左右两块被 HUD 占着（左下小地图、右下速度表）。
const INFO_X := 160.0
const INFO_Y := 118.0

var _bars: Array[MenuItem] = []
var _btn_resume: MenuItem
var _btn_restart: MenuItem
var _btn_options: MenuItem
var _btn_exit: MenuItem
var _info: Label
## 最近一次 show_for 写的「赛道 · 车辆」那行 —— 语言切换重建之后要能写回去
var _info_text := ""


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	visible = false


# ---------------------------------------------------------------- build

func _build() -> void:
	_add_background()
	_add_title()
	_add_bars()
	_add_footer()


## 语言切换：整页重建（标题牌 / 四条菜单 / 按钮文字都跟着换）。
func retranslate() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_bars.clear()
	_btn_resume = null
	_btn_restart = null
	_btn_options = null
	_btn_exit = null
	_build()
	if _info != null:
		_info.text = _info_text


## 背景：整层压黑。
##
## 底色用纯黑，不用带蓝的暗色 —— 菜单条本身是近黑的底 + 银边 / 蓝边，
## 压在纯黑上边界反而更清楚。压得够黑还有个好处：暂停时人一眼就知道
## 画面已经停住了，不用去分辨。
func _add_background() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)



## PAUSED 标题牌。
func _add_title() -> void:
	var head := SelectPage.TitleBlock.new()
	head.setup(I18n.t("pause.title"), "")
	head.position = TITLE_POS
	head.size = TITLE_SIZE
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(head)


## 四条菜单条。
func _add_bars() -> void:
	var y := BAR_TOP
	for i in BARS.size():
		var entry: Array = BARS[i]
		var w := float(entry[1])
		var bar := MenuItem.new()
		bar.setup(I18n.t(str(entry[0])), Vector2(w, BAR_H), 26)
		# 设计稿里选中那条是白字，不是主菜单那种黄字。
		bar.selected_text_color = Color("ffffff")
		bar.position = Vector2(TEXT_X - w * MenuItem.PAD_RATIO, y)
		bar.pressed.connect(func(): _on_bar_pressed(i))
		add_child(bar)
		_bars.append(bar)
		match i:
			0: _btn_resume = bar
			1: _btn_restart = bar
			2: _btn_options = bar
			3: _btn_exit = bar
		y += BAR_H + BAR_GAP


## 底部：赛道 / 车辆。
func _add_footer() -> void:
	_info = Label.new()
	# 「赛道 · 车辆」是拉丁专名（ALPINE PASS · 911 GT1），固定拉丁展示字
	_info.add_theme_font_override("font", RenfsUI.display_font(700, -0.1, 0.0, true))
	_info.add_theme_font_size_override("font_size", 17)
	_info.add_theme_color_override("font_color", Color(1, 1, 1, 0.45))
	_info.position = Vector2(INFO_X, INFO_Y)
	_info.size = Vector2(420, 24)
	_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_info)


## 第 index 条被点了。
func _on_bar_pressed(index: int) -> void:
	match index:
		0:
			resume_requested.emit()
		1:
			restart_requested.emit()
		2:
			options_requested.emit()
		3:
			exit_requested.emit()


# ---------------------------------------------------------------- 开关

func show_for(session) -> void:
	if session != null:
		_info_text = "%s · %s" % [str(session.track.display), str(session.spec.display)]
		if _info != null:
			_info.text = _info_text
	visible = true
	focus_first.call_deferred()


func hide_menu() -> void:
	visible = false


## 键盘第一下落在哪个按钮上。
func focus_first() -> void:
	if not _bars.is_empty():
		_bars[0].grab_focus.call_deferred()


## 设置页盖在暂停菜单上面时，暂停菜单不许再抢焦点 ——
## 不然 Tab 几下就跑到面板背后的按钮上，看着像面板自己关了。
func set_focusable(on: bool) -> void:
	for bar in _bars:
		bar.focus_mode = Control.FOCUS_ALL if on else Control.FOCUS_NONE
