extends CanvasLayer
## Opaque loading screen with a sliding progress bar.

class SlidingBar extends Control:
	var t := 0.0
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(320, 4)
	func _draw() -> void:
		var w := size.x
		draw_rect(Rect2(0, 0, w, size.y), Color(1, 1, 1, 0.08))
		var seg := w * 0.28
		var x := (w + seg) * t - seg
		var x0 := clampf(x, 0.0, w)
		var x1 := clampf(x + seg, 0.0, w)
		if x1 > x0:
			draw_rect(Rect2(x0, 0, x1 - x0, size.y), RenfsUI.C_ACCENT)

var _title: Label
var _sub: Label
var _bar: SlidingBar

func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	visible = false
	set_process(false)

func _build() -> void:
	var bg := ColorRect.new()
	bg.color = RenfsUI.C_BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(bg)

	# top accent line
	var top_line := ColorRect.new()
	top_line.color = RenfsUI.C_ACCENT
	top_line.anchor_right = 1.0
	top_line.offset_bottom = 4.0
	top_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top_line)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var col := RenfsUI.vbox(8)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(col)

	var tag := RenfsUI.make_label(I18n.t("loading.tag"), 14, RenfsUI.C_ACCENT, 800)
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(tag)

	_title = RenfsUI.make_label("ALPINE PASS × 911 GT1", 46, RenfsUI.C_TEXT, 900, true)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_title)

	_sub = RenfsUI.make_label(I18n.t("loading.detail"), 14, RenfsUI.C_MUTED, 500)
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_sub)

	col.add_child(RenfsUI.spacer(false, false, Vector2(0, 14)))
	var bar_wrap := CenterContainer.new()
	bar_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(bar_wrap)
	_bar = SlidingBar.new()
	bar_wrap.add_child(_bar)

## 语言切换：整页重建（载入提示走 I18n）。
func retranslate() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_build()


func show_for(map_id: String, car_id: String) -> void:
	var t: Dictionary = CarSpecs.TRACKS.get(map_id, {})
	var c: Dictionary = CarSpecs.CARS.get(car_id, {})
	# 赛道 × 车辆：拉丁专名（数据里的 display），不翻译
	_title.text = "%s × %s" % [str(t.get("display", map_id)), str(c.get("display", car_id))]
	_sub.text = I18n.t("loading.detail")
	_bar.t = 0.0
	_bar.queue_redraw()
	visible = true
	set_process(true)

func hide_loading() -> void:
	visible = false
	set_process(false)

func _process(delta: float) -> void:
	if _bar == null:
		return
	_bar.t += delta * 0.9
	if _bar.t > 1.0:
		_bar.t -= 1.0
	_bar.queue_redraw()
