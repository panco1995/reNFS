class_name WindowHelper
extends RefCounted
## 把门禁的窗口挪到所有屏幕之外 —— 跑门禁时不要在用户面前弹窗。
##
## 为什么不用 --headless：auto_test 的合成鼠标事件要走**窗口的** GUI 命中
## 测试，无头模式下按不到任何控件（见 docs/testing.md）。窗口必须是真的。
##
## 为什么也不能光靠 --position：macOS 会把窗口拉回「标题栏还在屏幕上」的
## 位置 —— 传一个落在屏幕范围内的坐标，窗口会被整个拖回屏幕中央偏下，
## 正好挡在人眼前（双屏机器上尤其明显）。所以位置得自己算：取所有屏幕的
## 并集的右下角再往外推一大截，让系统把窗口挂在那个角上、整个露在屏幕外。
##
## 环境变量 RENFS_SHOW_WINDOW=1 可以不挪（想亲眼看着门禁跑时用）。

## 把窗口移到所有屏幕之外。窗口建好之后调用。
static func hide_offscreen() -> void:
	# 门禁 / 截图运行期间不许 DisplaySettings 改窗口模式 / 大小（见 display_settings.gd）
	DisplaySettings.apply_enabled = false
	if OS.has_environment("RENFS_SHOW_WINDOW"):
		return
	if DisplayServer.get_name() == "headless":
		return
	var max_x := 0
	var max_y := 0
	for i in DisplayServer.get_screen_count():
		var p := DisplayServer.screen_get_position(i)
		var s := DisplayServer.screen_get_size(i)
		max_x = maxi(max_x, p.x + s.x)
		max_y = maxi(max_y, p.y + s.y)
	# 往右下角外推：系统会把窗口挂在那个角上，整个露在屏幕之外
	DisplayServer.window_set_position(Vector2i(max_x + 5000, max_y + 5000))


## 驾驶类门禁的统一准备：窗口挪到屏幕外 + 关掉鼠标视角。
##
## 鼠标视角必须关：门禁跑自动驾驶，鼠标一动镜头就转，车的轨迹和断言都会
## 跟着飘（曾出现过「油门踩了 3 秒只跑 8 km/h」这种飘掉的结果）；用户同时在
## 用鼠标的话，门禁这边转镜头也会碍手碍脚。
##
## 测相机本身的门禁（test_camera.gd）别用这个 —— 它就是要测鼠标视角。
static func prepare_for_test() -> void:
	hide_offscreen()
	LookSettings.set_mouse_look_enabled(false)
	# 别抢键盘焦点：门禁跑的时候用户该能接着用电脑 —— 打字、切窗口都归他。
	# 门禁自己的键盘输入走 Input.parse_input_event 直接投递，不依赖窗口焦点。
	# （Godot 4.8 的 Window 没有 focus_mode 属性，用 unfocusable。）
	var loop := Engine.get_main_loop()
	if loop is SceneTree:
		var win := (loop as SceneTree).root
		if win != null:
			win.unfocusable = true
