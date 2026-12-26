class_name KeyBindings
extends RefCounted
## 按键绑定：默认键位表 + 玩家自定义（每个动作最多 2 个键）。
##
## 参考 race 项目的 scripts/game_input.gd，按 reNFS 的情况裁了一下：
## 多了「每个动作 2 个槽位」的模型，少了 i18n（reNFS 没有多语言层，文案直接写英文）。
##
## 为什么单独一个文件：默认键位表、InputMap 注册、改键即时生效、落盘
## 是同一件事的四张脸。散在 main.gd 和设置页两边，改一处必然漏另一处 ——
## 比如菜单里改了键、InputMap 没跟着换，看着改了，开赛还是老键位。
##
## 存储：user://settings.cfg 的 bindings 段，每个动作一个物理键码数组。
## 盘上没有 / 认不出来的动作一律回落到这里的默认键位。

## 每个动作能绑几个键（槽位）。跟设置页 Keys 页的两个格子一一对应。
const SLOTS := 2

## 可改键的动作。顺序 = 设置页 Keys 页的行序；
## 默认键位按槽位排（第 0 个 = 键位 1，第 1 个 = 键位 2）。
const ACTIONS := {
	"throttle": [KEY_W, KEY_UP],
	"brake": [KEY_S, KEY_DOWN],
	"steer_left": [KEY_A, KEY_LEFT],
	"steer_right": [KEY_D, KEY_RIGHT],
	"handbrake": [KEY_SPACE],
	"lights": [KEY_L],
	"indicator_left": [KEY_Q],
	"indicator_right": [KEY_E],
	"hazard": [KEY_H],
	"reset": [KEY_R],
	"camera_cycle": [KEY_V],
	"doors": [KEY_F],
}

## 不改键的系统动作：暂停键固定 Esc。
##
## 不开放改键是有意的：Esc 是「关界面 / 退出」的通用键，绑到别处（或者被
## 某个动作抢走）就等于把人锁在菜单里 —— 这种事出一次就够玩家卸载了。
const SYSTEM := {
	"pause": [KEY_ESCAPE],
	## 拍照模式：相机脱离车自由飞行。跟 Esc 同级 —— 也是「切模式」而不是
	## 「操作车」，所以不开放改键（P 默认没人用）。
	"photo_mode": [KEY_P],
	## 隐藏 / 显示整个 HUD（拍照模式里要一张干净画面时用）。
	##
	## 也是系统动作：不进改键页。H 被双闪占了，Tab 是 Godot 的 ui_focus_next
	##（会被 GUI 焦点系统吃掉，按了没反应），U 挨着 P，两只手都够得着。
	"hud_toggle": [KEY_U],
}

## 常用键的显示名（逻辑键码 → 文案或 i18n key）。
## 以 "key." 开头的是 i18n key（空格 / 回车在中文日文里写法不一样）；
## 符号和通用名（↑ ↓ Shift…）直接显示。表里没有的走 OS.get_keycode_string。
const KEY_LABELS := {
	KEY_UP: "↑",
	KEY_DOWN: "↓",
	KEY_LEFT: "←",
	KEY_RIGHT: "→",
	KEY_SPACE: "key.space",
	KEY_ENTER: "key.enter",
	KEY_ESCAPE: "Esc",
	KEY_SHIFT: "Shift",
	KEY_CTRL: "Ctrl",
	KEY_ALT: "Alt",
	KEY_TAB: "Tab",
}

## 没绑键时格子里显示的占位
const EMPTY_TEXT := "—"


## 把所有动作写进 InputMap：默认键位打底，再用盘上的自定义覆盖。
## 启动时 main.gd 调一次；之后改键走 rebind()，不用再调这个。
static func register_all() -> void:
	for action in ACTIONS.keys():
		_apply(str(action), ACTIONS[action])
	for action in SYSTEM.keys():
		_apply(str(action), SYSTEM[action])
	var custom := GameSettings.load_bindings()
	for action in custom.keys():
		if not ACTIONS.has(str(action)):
			continue
		var codes: Array = []
		for c in custom[action]:
			codes.append(int(c))
		# 盘上有这个动作就按盘上的来 —— 空数组也是合法的「两个槽都清空了」
		_apply(str(action), codes.slice(0, SLOTS))


## 把某个动作的键位事件整个换掉（可改键 / 系统动作都走这里）
static func _apply(action: String, codes: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)
	InputMap.action_erase_events(action)
	for code in codes:
		var ev := InputEventKey.new()
		ev.physical_keycode = int(code)
		InputMap.action_add_event(action, ev)


## 某个动作当前的物理键码列表（按槽位顺序；空槽位不占位）。
static func current(action: String) -> Array:
	var out: Array = []
	if not InputMap.has_action(action):
		return out
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey and ev.physical_keycode != 0:
			out.append(ev.physical_keycode)
	return out


## 改键并落盘。physical_codes 是物理键码数组（最多 2 个）。
static func rebind(action: String, codes: Array) -> bool:
	if not ACTIONS.has(action):
		return false
	var out: Array = []
	for c in codes.slice(0, SLOTS):
		out.append(int(c))
	_apply(action, out)
	var custom := GameSettings.load_bindings()
	custom[action] = out
	return GameSettings.save_bindings(custom)


## 全部恢复默认键位（写盘时整段清掉，不留死数据）
static func reset_all() -> void:
	for action in ACTIONS.keys():
		_apply(str(action), ACTIONS[action])
	GameSettings.save_bindings({})


## 物理键码 -> 可读键名（"W" / "Space" / "↑"）
##
## 先转成逻辑键码再查表：同一颗物理键在别的键盘布局上是另一个字符，
## 玩家要的是「我键盘上这颗键现在印着什么」，不是布局里的位置。
static func key_name(code: int) -> String:
	var logical := code
	# headless 没有显示服务，physical → logical 的转换不被支持（会刷一屏 ERROR）。
	# 这时直接拿物理键码显示，键名一样对。
	if DisplayServer.get_name() != "headless":
		var conv := DisplayServer.keyboard_get_keycode_from_physical(code)
		if conv != 0:
			logical = conv
	if KEY_LABELS.has(logical):
		var label := str(KEY_LABELS[logical])
		if label.begins_with("key."):
			return I18n.t(label)
		return label
	var s := OS.get_keycode_string(logical)
	return s if not s.is_empty() else "Key%d" % code


## 当前绑定的人类可读文本："W / ↑"（没绑就 "-"）
static func binding_text(action: String) -> String:
	var codes := current(action)
	if codes.is_empty():
		return "-"
	var parts: Array[String] = []
	for c in codes:
		parts.append(key_name(int(c)))
	return " / ".join(parts)
