class_name WaterReflection
extends Node
## 水面平面反射：一台镜像相机把场景渲染进 `SubViewport`，`water.gdshader` 采样当反射色。
##
## 水面是 y = `water_y`（契约值 0，见 source/maps/lib/water_kit.py）的一张平面，
## 所以做平面反射不必读深度：把主相机关于水面做镜像，渲染出来的画面就是主相机
## 从反射方向看到的东西。
##
## 变换怎么来的（主相机 basis 列 X=右 / Y=上 / Z=后，关于水平面镜像 R = diag(1,-1,1)）：
##   - 位置：y 取反（`2*water_y - y`）
##   - 姿态：R 作用到三个基向量上会得到**左手系**（行列式 -1），直接给 Camera3D
##     会让正面变背面被剔除。所以再把相机局部 X 取反一次（[-R·X, R·Y, R·Z]，
##     行列式 +1）：画面内容与真正的镜像相机完全一样，只是**左右翻转**了。
##     于是 shader 里采样用 `1 - SCREEN_UV.x`（见 water.gdshader）。
##
## 为什么不用斜裁剪面：镜面相机在水下往上看，水下的东西（海床、珊瑚）从下面看
## 都是背面被剔除、水片自己也是背面被剔除，不会挡住反射；真正留在画面里的只有
## 水面上方的物体和天空 —— 正好就是要反射的东西。
##
## 分辨率取主视口的一半：反射还会被波浪法线扰动，不需要全分辨率。

## 反射相机渲染范围（米）：反射只对中近景有意义，远处交给解析天空。
const MAX_FAR := 1200.0
## 反射缓冲相对主视口的缩放
const RES_SCALE := 0.5

var water_y := 0.0

var _viewport: SubViewport
var _camera: Camera3D
var _materials: Array = []


## 绑定水面材质并创建反射缓冲。`mats` 是模型里所有跑 water.gdshader 的 ShaderMaterial。
func setup(mats: Array, p_water_y: float = 0.0) -> bool:
	water_y = p_water_y
	if mats.is_empty():
		return false
	_viewport = SubViewport.new()
	_viewport.name = "WaterReflectionViewport"
	# 半分辨率起跳，真正尺寸在 _process 里跟主视口对齐
	_viewport.size = Vector2i(640, 360)
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.transparent_bg = false
	_viewport.msaa_3d = Viewport.MSAA_DISABLED
	_viewport.own_world_3d = false
	add_child(_viewport)

	_camera = Camera3D.new()
	_camera.name = "MirrorCamera"
	_camera.current = true
	_viewport.add_child(_camera)

	var tex := _viewport.get_texture()
	_materials = mats.duplicate()
	for m in _materials:
		var sm := m as ShaderMaterial
		if sm == null:
			continue
		sm.set_shader_parameter("reflection_tex", tex)
		sm.set_shader_parameter("reflection_enabled", 1.0)
	# 比 CameraRig 的 _process 晚跑：拿到本帧最新的机位
	process_priority = 10
	return true


## 关掉反射（材质退回解析天空）。release 前调用或测试用。
func disable() -> void:
	for m in _materials:
		var sm := m as ShaderMaterial
		if sm != null:
			sm.set_shader_parameter("reflection_enabled", 0.0)


func _process(_delta: float) -> void:
	if _viewport == null or _camera == null:
		return
	# 本节点挂在主场景树里：get_viewport() 是主视口
	var main_vp := get_viewport()
	if main_vp == null:
		return
	var main_cam := main_vp.get_camera_3d()
	if main_cam == null:
		return
	var vs := main_vp.get_visible_rect().size
	var want := Vector2i(maxi(int(vs.x * RES_SCALE), 8), maxi(int(vs.y * RES_SCALE), 8))
	if _viewport.size != want:
		_viewport.size = want

	# --- 镜像变换：位置 y 取反、姿态反射后把局部 X 再取反（保持右手系）
	var xf := main_cam.global_transform
	var b := xf.basis
	var rx := Vector3(-b.x.x, b.x.y, -b.x.z)
	var ry := Vector3(b.y.x, -b.y.y, b.y.z)
	var rz := Vector3(b.z.x, -b.z.y, b.z.z)
	var o := xf.origin
	_camera.global_transform = Transform3D(
		Basis(rx, ry, rz), Vector3(o.x, 2.0 * water_y - o.y, o.z))
	_camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	_camera.fov = main_cam.fov
	_camera.near = main_cam.near
	_camera.far = minf(main_cam.far, MAX_FAR)
	_camera.keep_aspect = main_cam.keep_aspect
	_camera.cull_mask = main_cam.cull_mask
