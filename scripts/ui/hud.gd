extends CanvasLayer
## In-drive HUD: the minimap and the dial.
##
## No instructional text on the driving screen: the controls live in the main
## menu and the pause menu, so the view stays clean. The minimap takes the
## bottom-left corner, the circular dial the bottom-right.
##
## The old top-left (track + car) and top-right (timer + top speed) readouts
## are gone — they duplicated what the loading screen and the menu already
## said, and they sat right where the eye goes when reading the road ahead.

var root: Control
var minimap: Minimap
var speedometer: Speedometer
var toast_panel: PanelContainer
var toast_label: Label
## 起步倒计时大字（数字 / GO；司机侧读完就藏）
var countdown_label: Label
var _countdown_text := ""
## 拍照模式的操作提示条（底部居中）
var photo_panel: PanelContainer
var photo_title: Label
var photo_hint: Label
var _toast_tween: Tween
## 现在是不是拍照模式：决定小地图 / 速度表 / 提示条谁露着
var _photo := false

func _ready() -> void:
	layer = 10
	_build()
	visible = false

func _build() -> void:
	root = Control.new()
	root.name = "HudRoot"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# --- bottom-left: minimap (circular, road + car, heading up)
	minimap = Minimap.new()
	minimap.name = "Minimap"
	minimap.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	minimap.offset_left = 18.0
	minimap.offset_top = -18.0 - Minimap.MAP_PANEL
	minimap.offset_right = 18.0 + Minimap.MAP_PANEL
	minimap.offset_bottom = -18.0
	root.add_child(minimap)

	# --- bottom-right: dial (speed + gear)
	speedometer = Speedometer.new()
	speedometer.name = "Speedometer"
	speedometer.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	speedometer.offset_left = -18.0 - Speedometer.DIAL_SIZE
	speedometer.offset_top = -18.0 - Speedometer.DIAL_SIZE
	speedometer.offset_right = -18.0
	speedometer.offset_bottom = -18.0
	root.add_child(speedometer)

	# --- start countdown (big centred numeral / GO)
	#
	# 跟起点门架上的倒计时灯同步（RaceSession.hud_state()["countdown_text"]）：
	# 倒计时期间显示 5..1，灯全灭时闪一下 GO，然后自动消失。
	var cd_wrap := CenterContainer.new()
	cd_wrap.name = "CountdownWrap"
	cd_wrap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cd_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(cd_wrap)
	countdown_label = Label.new()
	countdown_label.name = "CountdownLabel"
	countdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	countdown_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	countdown_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	countdown_label.add_theme_font_size_override("font_size", 120)
	countdown_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.85))
	countdown_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	countdown_label.add_theme_constant_override("outline_size", 14)
	countdown_label.visible = false
	cd_wrap.add_child(countdown_label)

	# --- toast (top center)
	var toast_wrap := CenterContainer.new()
	toast_wrap.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast_wrap.anchor_left = 0.0
	toast_wrap.anchor_right = 1.0
	toast_wrap.offset_top = 104.0
	toast_wrap.offset_bottom = 150.0
	toast_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(toast_wrap)
	toast_panel = PanelContainer.new()
	toast_panel.add_theme_stylebox_override("panel", RenfsUI.flat_box(Color(0.05, 0.07, 0.09, 0.88), RenfsUI.C_ACCENT, 1, 8, Vector4(20, 8, 20, 8)))
	toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_panel.modulate.a = 0.0
	toast_wrap.add_child(toast_panel)
	toast_label = RenfsUI.make_label("", 16, RenfsUI.C_ACCENT, 700)
	toast_panel.add_child(toast_label)

	# --- photo mode hint (bottom center)
	#
	# 拍照模式下小地图和速度表都收起来 —— 相机已经不在车上了，那两块盘
	# 显示的还是车的数据，对拍画面没有意义。换成一条操作提示条，
	# 键名跟着玩家的改键走（不能写死 W / Space）。
	var photo_wrap := CenterContainer.new()
	photo_wrap.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	photo_wrap.anchor_left = 0.0
	photo_wrap.anchor_right = 1.0
	photo_wrap.offset_top = -96.0
	photo_wrap.offset_bottom = -26.0
	photo_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(photo_wrap)
	photo_panel = PanelContainer.new()
	photo_panel.add_theme_stylebox_override("panel",
		RenfsUI.flat_box(Color(0.05, 0.07, 0.09, 0.82), RenfsUI.C_ACCENT, 1, 8, Vector4(22, 10, 22, 10)))
	photo_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	photo_panel.visible = false
	photo_wrap.add_child(photo_panel)
	var photo_box := VBoxContainer.new()
	photo_box.add_theme_constant_override("separation", 5)
	photo_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	photo_panel.add_child(photo_box)
	photo_title = RenfsUI.make_label("", 15, RenfsUI.C_ACCENT, 700)
	photo_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	photo_box.add_child(photo_title)
	photo_hint = RenfsUI.make_label("", 13, RenfsUI.C_TEXT, 500)
	photo_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	photo_box.add_child(photo_hint)


## 进出拍照模式：收起小地图与速度表，换成一条操作提示。
##
## on = false 时把三样东西都还原成原样（小地图 / 速度表露着，提示条藏起来）。
func set_photo_mode(on: bool) -> void:
	_photo = on
	if minimap != null:
		minimap.visible = not on
	if speedometer != null:
		speedometer.visible = not on
	if photo_panel != null:
		photo_panel.visible = on
	_refresh_photo_text()


## 切了界面语言：重挂文案。
##
## 只影响拍照模式的提示条 —— HUD 其余部分没有文字。
func retranslate() -> void:
	_refresh_photo_text()


## 隐藏 / 显示整个 HUD（拍照模式里要一张干净画面时用）。
##
## 藏的是 root 整层：小地图、速度表、操作提示条、toast 全都没了 —— 一张干净画面。
## 各个子控件自己的 visible 状态不动，所以放回来时还是原来的样子
## （拍照模式里仍是「小地图收着、提示条露着」）。
func set_hidden(on: bool) -> void:
	if root != null:
		root.visible = not on


## 重挂提示条的文案。键名取自当前键位设置，改过键的玩家看到的也是自己的键。
func _refresh_photo_text() -> void:
	if not _photo or photo_title == null:
		return
	photo_title.text = I18n.t("photo.title")
	photo_hint.text = I18n.t("photo.hint", {
		"fwd": _keys_of("throttle"),
		"back": _keys_of("brake"),
		"left": _keys_of("steer_left"),
		"right": _keys_of("steer_right"),
		"up": _keys_of("handbrake"),
		"down": KeyBindings.key_name(KEY_CTRL),
		"fast": KeyBindings.key_name(KEY_SHIFT),
		"hud": _keys_of("hud_toggle"),
		"exit": _keys_of("photo_mode"),
	})


## 一个动作的键名，多个键用 + 连起来（"W+↑" = 两个键都管用）。
##
## 不用 KeyBindings.binding_text（它用 " / " 连）是因为提示条里一行有好几组键，
## 全用 " / " 的话分不清哪个斜杠是组内的、哪个是组间的。
func _keys_of(action: String) -> String:
	var codes := KeyBindings.current(action)
	if codes.is_empty():
		return "-"
	var parts: Array[String] = []
	for c in codes:
		parts.append(KeyBindings.key_name(int(c)))
	return "+".join(parts)

func show_toast(text: String) -> void:
	if toast_label == null:
		return
	AudioManager.play_sfx("notify")
	toast_label.text = text
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	toast_panel.modulate.a = 1.0
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.4)
	_toast_tween.tween_property(toast_panel, "modulate:a", 0.0, 0.5)

func reset_for_session(track_id: String = "") -> void:
	if minimap != null:
		minimap.setup(track_id)
	if toast_panel != null:
		toast_panel.modulate.a = 0.0
	_countdown_text = ""
	if countdown_label != null:
		countdown_label.text = ""
		countdown_label.visible = false
	# 新的一局从「车上的视角」开始：上一局可能停在拍照模式里。
	set_photo_mode(false)
	# 上一局可能把 HUD 藏起来了 —— 新的一局一律显示。
	set_hidden(false)

func refresh(state: Dictionary) -> void:
	if root == null or state.is_empty():
		return
	# --- start countdown numeral / GO
	var cd := str(state.get("countdown_text", ""))
	if countdown_label != null and cd != _countdown_text:
		_countdown_text = cd
		countdown_label.text = cd
		countdown_label.visible = not cd.is_empty()
		if cd == "GO":
			countdown_label.add_theme_color_override("font_color", Color(0.35, 1.0, 0.45))
		else:
			countdown_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.85))
	# --- dial: speed, gear
	if speedometer != null:
		speedometer.set_state(
			float(state.get("speed_kmh", 0.0)),
			str(state.get("gear", "N")))

	# --- minimap: the car, heading up
	if minimap != null:
		minimap.set_car(
			float(state.get("car_x", 0.0)),
			float(state.get("car_z", 0.0)),
			float(state.get("car_yaw", 0.0)))
		minimap.queue_redraw()
