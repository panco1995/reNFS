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
