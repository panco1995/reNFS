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
## 选项按**本机屏幕上限**过滤（`available_resolutions()`）：不会给出比屏幕还大
## 的分辨率（例如 4K 屏才有 3840×2160）；无屏幕环境（无头门禁）不过滤，列全表。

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


## 本机可用分辨率表下标：只留不超过屏幕尺寸的项。
##
## 屏幕尺寸取所有已连接显示器里宽 / 高各自的最大值（多屏时 4K 外接屏也能
## 选 4K）；没屏幕（无头）返回全表。
static func available_indices() -> Array[int]:
	var out: Array[int] = []
	var limit := _max_screen_size()
	for i in RESOLUTIONS.size():
		var r: Vector2i = RESOLUTIONS[i]
		if limit.x <= 0 or limit.y <= 0 or (r.x <= limit.x and r.y <= limit.y):
			out.append(i)
	if out.is_empty():
		out.append(DEFAULT_RESOLUTION)
	return out


## 本机可选的窗口分辨率（16:9，且不超过屏幕尺寸）。
static func available_resolutions() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for i in available_indices():
		out.append(RESOLUTIONS[i])
	return out


## 本机屏幕尺寸上限（逻辑像素，所有屏幕宽 / 高的最大值）；无屏幕返回 (0, 0)。
##
## 要除以系统缩放（`screen_get_scale`）：macOS Retina / Windows 高分屏上
## `screen_get_size` 报的是物理像素（如 5120×2880 @ scale 2），而窗口尺寸
## 是逻辑像素（2560×1440）—— 不除的话会把比屏幕还大的 4K 窗口当成可选。
static func _max_screen_size() -> Vector2i:
	if DisplayServer.get_name() == "headless":
		return Vector2i.ZERO
	var n := DisplayServer.get_screen_count()
	if n <= 0:
		return Vector2i.ZERO
	var limit := Vector2i.ZERO
	for i in n:
		var s := DisplayServer.screen_get_size(i)
		var scale := maxf(DisplayServer.screen_get_scale(i), 0.01)
		limit.x = maxi(limit.x, int(float(s.x) / scale))
		limit.y = maxi(limit.y, int(float(s.y) / scale))
	return limit


## 当前选中的分辨率表下标。
##
## 存的下标如果超出本机屏幕（换过小屏 / 挪过配置），回落到不超过它的最大
## 可用档；再不行用最小档。保证返回值一定在 available_indices() 里。
static func resolution_index() -> int:
	var cfg := GameSettings.load_config()
	return _resolve_index(int(cfg.get_value(SECTION, "resolution", DEFAULT_RESOLUTION)))


## 把下标收进本机可用范围：可用就原样，不可用就取不超过它的最大可用档。
static func _resolve_index(want: int) -> int:
	want = clampi(want, 0, RESOLUTIONS.size() - 1)
	var avail := available_indices()
	if avail.has(want):
		return want
	var best := int(avail[0])
	for idx in avail:
		if idx <= want:
			best = idx
	return best


static func set_resolution_index(idx: int) -> void:
	var cfg := GameSettings.load_config()
	cfg.set_value(SECTION, "resolution", _resolve_index(idx))
	GameSettings.save_config(cfg)


## 切到上 / 下一档分辨率（只在可用档里循环，到头绕回）
static func cycle_resolution(dir: int) -> void:
	var avail := available_indices()
	if avail.is_empty():
		return
	var cur := resolution_index()
	var pos := avail.find(cur)
	if pos == -1:
		pos = 0
	set_resolution_index(avail[posmod(pos + dir, avail.size())])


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
