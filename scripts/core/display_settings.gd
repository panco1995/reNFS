class_name DisplaySettings
extends RefCounted
## 显示设置：全屏与窗口分辨率。
##
## 存储：user://settings.cfg 的 display 段（fullscreen 0/1、resolution 分辨率表下标）。
##
## 全屏走桌面分辨率（`WINDOW_MODE_FULLSCREEN`，不切显示器模式），所以全屏时
## 分辨率没有意义 —— 设置页会把「分辨率」那一行置灰，切回窗口才能选。
##
## 分辨率表只收 16:9：project.godot 的基准是 1280×720，界面按 16:9 排的，
## 16:9 的窗口缩放时逻辑版面不变形（`canvas_items` + `expand`）。

const SECTION := "display"
const RESOLUTIONS := [
	Vector2i(1280, 720),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(2560, 1440),
	Vector2i(3840, 2160),
]
const DEFAULT_RESOLUTION := 0
const DEFAULT_FULLSCREEN := 0

## 门禁 / 截图脚本把窗口挂在屏幕外跑的时候，不许再改窗口模式或大小 ——
## 否则用户设置里存着全屏 / 1080p 会把门禁窗口顶成全屏，版面断言和截图全乱。
## WindowHelper 在挪窗口时把它置 false。
static var apply_enabled := true


## 全屏开着吗
static func fullscreen() -> bool:
	var cfg := GameSettings.load_config()
	return int(cfg.get_value(SECTION, "fullscreen", DEFAULT_FULLSCREEN)) == 1


static func set_fullscreen(on: bool) -> void:
	var cfg := GameSettings.load_config()
	cfg.set_value(SECTION, "fullscreen", 1 if on else 0)
	GameSettings.save_config(cfg)


## 当前选中的分辨率表下标（越界回落到默认）
static func resolution_index() -> int:
	var cfg := GameSettings.load_config()
	var idx := int(cfg.get_value(SECTION, "resolution", DEFAULT_RESOLUTION))
	return clampi(idx, 0, RESOLUTIONS.size() - 1)


static func set_resolution_index(idx: int) -> void:
	idx = clampi(idx, 0, RESOLUTIONS.size() - 1)
	var cfg := GameSettings.load_config()
	cfg.set_value(SECTION, "resolution", idx)
	GameSettings.save_config(cfg)


## 切到上 / 下一档分辨率（到头绕回）
static func cycle_resolution(dir: int) -> void:
	set_resolution_index(posmod(resolution_index() + dir, RESOLUTIONS.size()))


static func resolution() -> Vector2i:
	return RESOLUTIONS[resolution_index()]


## 界面显示用：「1280 x 720」
static func resolution_text() -> String:
	var r := resolution()
	return "%d x %d" % [r.x, r.y]


## 把当前设置应用到窗口（启动时和设置页改完时调）。
##
## 门禁 / 截图脚本（`--script` 跑 SceneTree）不应用 —— 那些脚本用固定
## 1280×720 窗口和屏幕外位置；普通游戏跑 `main.tscn` 才应用。
static func apply() -> void:
	if not apply_enabled:
		return
	if DisplayServer.get_name() == "headless":
		return
	if _running_from_script():
		return
	if fullscreen():
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var res := resolution()
	DisplayServer.window_set_size(res)
	_center_window(res)


## 以 `--script` 启动的 SceneTree：根 SceneTree 自己带脚本（普通游戏没有）。
static func _running_from_script() -> bool:
	var loop := Engine.get_main_loop()
	return loop != null and loop is Object and (loop as Object).get_script() != null


## 把窗口居中到当前显示器（窗口化分辨率改完不往左上角跑）。
static func _center_window(res: Vector2i) -> void:
	var screen := DisplayServer.window_get_current_screen()
	if screen < 0:
		return
	var scr_pos := DisplayServer.screen_get_position(screen)
	var scr_size := DisplayServer.screen_get_size(screen)
	DisplayServer.window_set_position(scr_pos + (scr_size - res) / 2)
