class_name RainOverlay
extends CanvasLayer
## 雨天屏幕空间雨丝遮罩（每档天气都有下雨概率，掷中才建；见 CarSpecs.roll_rain）。
##
## 不建 3D 几何、不读写场景节点：一层 CanvasLayer（layer 5，在 HUD 的 10 之下）
## + 全屏 ColorRect，由 rain_screen.gdshader 在屏幕空间画三层斜雨丝。
## 强度 = 本局实际雨强 `session.rain`（掷中时 = `CarSpecs.WEATHERS[<id>]["rain"]`，
## 0 = 这局没下雨，不建这个节点）。
##
## 用法（session.gd::_build_rain_overlay）：
##   var fx := RainOverlay.new()
##   fx.name = "RainOverlay"
##   fx.setup(intensity)
##   add_child(fx)
## 节点结构固定：RainOverlay（CanvasLayer）→ RainScreen（ColorRect，挂 RainScreen ShaderMaterial）。
const RAIN_SHADER := "res://scripts/game/rain_screen.gdshader"
const LAYER := 5
const SCREEN_NODE := "RainScreen"

var _rect: ColorRect
var _mat: ShaderMaterial


## 建全屏雨丝遮罩；`intensity` 0..1（= 天气表的 `rain`）。
func setup(intensity: float = 0.0) -> void:
	layer = LAYER
	_mat = ShaderMaterial.new()
	_mat.resource_name = "RainScreen"
	_mat.shader = load(RAIN_SHADER) as Shader
	_mat.set_shader_parameter("intensity", clampf(intensity, 0.0, 1.0))
	_rect = ColorRect.new()
	_rect.name = SCREEN_NODE
	_rect.material = _mat
	_rect.color = Color(1.0, 1.0, 1.0, 1.0)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_rect)
	_apply_aspect()
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_apply_aspect):
		vp.size_changed.connect(_apply_aspect)


## 视口宽高比写进 shader：雨丝的横向斜率按屏幕比例换算，窗口怎么拉都不变形。
func _apply_aspect() -> void:
	if _mat == null:
		return
	var vp := get_viewport()
	if vp == null:
		return
	var sz := vp.get_visible_rect().size
	_mat.set_shader_parameter("aspect", sz.x / maxf(sz.y, 1.0))
