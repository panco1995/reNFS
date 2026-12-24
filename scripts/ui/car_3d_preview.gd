class_name Car3DPreview
extends SubViewportContainer
## 选车页右侧的 3D 车模预览 —— 车模在展台上慢慢摆动，点色板实时换漆，
## 鼠标能拖动转车、滚轮能缩放。
##
## 为什么不用静态渲染图：换配色要**当场**看到车漆变色。静态图得为每种配色各
## 渲一张，切车 / 切色都得等下一张图出来，还占一堆显存。
##
## 结构：SubViewportContainer（页面里的一块矩形）+ SubViewport（3D 渲染到
## 这里）+ 转盘 Node3D（车模挂在它下面）+ Camera3D + 两盏灯。
## 背景透明 —— 车浮在页面背景上，不挡后面的贴图。
##
## 车模是 source/vehicles 建模导出的 GLB 场景（CarModel.build），换色改的是
## 名字以 Paint_ 开头的车漆材质的 albedo_color（见 CarSpecs.PAINT_SCHEMES）。
## 第一项「原厂配色」不改色，还原 GLB 车漆材质自带颜色。
##
## 换车是异步的：GLB 走 ResourceLoader.load_threaded_request 在线程里加载，
## 期间在展台正中播一圈加载动画（LoadingMark），界面照常响应点击不会卡住；
## 加载完成再在主线程 instantiate / 拆轮 / 补清漆 / 上漆（~6 ms）。

const SPIN_SPEED := 0.55        ## 自动摆动速度（弧度 / 秒）
const SWING_AMPLITUDE := 0.62   ## 自动摆动幅度（弧度，≈±35°）
const FOV := 30.0               ## 相机视场角：长一点，压扁透视，像产品图
const ORBIT_YAW := 0.55         ## 相机绕车的方位角（弧度），斜前方 3/4 视角
const ORBIT_PITCH := 0.21       ## 相机俯角（弧度）
const FILL_RATIO := 0.72        ## 车在画面里占的高度比例（留白越多越像产品图）
const ZOOM_MIN := 0.62         ## 滚轮缩放下限（越小 = 越近）
const ZOOM_MAX := 2.40         ## 滚轮缩放上限
const DRAG_YAW := 0.004        ## 拖动一像素转多少弧度
## 车在展台里的水平偏移（像素，正 = 偏右）。
##
## 展台是贴着「右侧内容区」摆的（左边整列缩略图占着），它的中心比屏幕中心
## 偏右几十像素，车跟着展台摆就看着偏右。这里把车往左拉一点，让它落到屏幕
## 中心附近。
const CENTER_NUDGE_X := -12.0
## 加载动画最短显示时长（秒）：GLB 就算瞬时就绪也让转圈至少露一下，
## 不然动画一帧都看不见。
const LOAD_MIN_SECONDS := 0.16

var _viewport: SubViewport
var _turntable: Node3D
var _camera: Camera3D
var _car_root: Node3D
var _body_root: Node3D
## 车身（不含轮组）包围盒，车身局部坐标 —— 取景与假阴影用它。
var _body_bounds := AABB()
## CarModel.build 的返回值（body / wheels / paint_materials …）
var _car_model: Dictionary = {}
var _car_id := ""

var _spin_time := 0.0
## 用户拖出来的偏航（叠加在自动摆动之上）
var _yaw := 0.0
## 滚轮缩放系数（1 = 默认取景）
var _zoom := 1.0
var _dragging := false
var _drag_last := Vector2.ZERO
## 鼠标在控件里的位置（从鼠标事件里拿）。
##
## 不用 get_local_mouse_position() —— 它读的是真实指针的位置，窗口挪到屏幕外
## 或者合成事件的时候给的是 (-6904, -1336) 这种垃圾值，光标判定会失效。
var _mouse_pos := Vector2(-1.0, -1.0)
## 车模在视口里的屏幕包围盒（用来判断鼠标是不是停在车上）
var _screen_rect := Rect2()
## 展台上的加载动画（换车加载时显示）
var _overlay: LoadingMark
## 异步加载状态：请求中的 GLB 路径 / 加载完成的场景 / 已计时
var _loading := false
var _loading_path := ""
var _loaded_packed: PackedScene
var _load_elapsed := 0.0


func _ready() -> void:
	stretch = true
	# 要收鼠标事件（拖动 / 滚轮），不能 IGNORE。
	mouse_filter = Control.MOUSE_FILTER_STOP
	# 光标由 _update_cursor 按「鼠标是不是停在车模上」动态切，别写死。
	mouse_default_cursor_shape = Control.CURSOR_ARROW
	_build_viewport()
	_overlay = LoadingMark.new()
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.visible = false
	_overlay.set_process(false)
	visibility_changed.connect(_on_visibility_changed)
	_on_visibility_changed()


## 页面看不见的时候别渲染 3D —— 选车页不在前台还每帧渲染一个视口，
## 白烧 GPU。摆动也一起停。
func _on_visibility_changed() -> void:
	if _viewport == null:
		return
	var on := is_visible_in_tree()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	set_process(on)


func _build_viewport() -> void:
	_viewport = SubViewport.new()
	# 独立 World3D：SubViewport 默认和主视口共用同一个世界 —— 它的
	# WorldEnvironment（清屏色背景、没有天空 / 辉光 / 雾）、两盏方向光和展台
	# 里的车模会一起进到赛道世界里，抢掉 RaceSession 的环境（实测主视口的
	# World3D.environment 变成了这里这个，天空整个消失）。必须自己一份世界。
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.handle_input_locally = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.msaa_3d = Viewport.MSAA_4X
	add_child(_viewport)

	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.52, 0.60, 0.74)
	env.ambient_light_energy = 0.85
	# 影棚天空：背景仍然是透明的（车浮在页面上），但**反射**用它。
	#
	# 不给反射源的话，金属件（镀铬、后视镜、轮毂）和车漆的清漆层没有可反
	# 的东西 —— 画面上只有两盏方向光的直射高光，车看着像塑料。给一份影棚
	# 式的天地渐变，车漆上就有了从地平线到天顶的连续高光带。
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.55, 0.62, 0.72)
	sky_mat.sky_horizon_color = Color(0.86, 0.89, 0.94)
	sky_mat.sky_curve = 0.12
	sky_mat.ground_horizon_color = Color(0.42, 0.43, 0.45)
	sky_mat.ground_bottom_color = Color(0.18, 0.18, 0.19)
	sky_mat.ground_curve = 0.12
	sky_mat.sun_angle_max = 8.0
	sky_mat.sun_curve = 0.1
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	env.sky = sky
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# 色调映射跟赛道一致（默认是 Linear，平得不像照片）。
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.1
	# 接触阴影：轮拱、车底、部件之间的遮蔽。
	env.ssao_enabled = RenderSettings.ssao_enabled()
	if env.ssao_enabled:
		env.ssao_radius = 0.8
		env.ssao_intensity = 1.6
		env.ssao_power = 1.5
		env.ssao_detail = 0.5
		env.ssao_horizon = 0.06
		env.ssao_sharpness = 0.98
		env.ssao_light_affect = 0.2
	var we := WorldEnvironment.new()
	we.environment = env
	_viewport.add_child(we)

	# 主光：斜前上方，勾出车身上面的高光。
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-42.0, -38.0, 0.0)
	key.light_energy = 1.7
	key.light_color = Color(1.0, 0.97, 0.92)
	# 不开阴影：视口里没有地面网格，方向光的阴影没处落，还会给车自己
	# 打出难看的自遮挡瑕疵。车底的影子由 _add_shadow 的面片负责。
	key.shadow_enabled = false
	_viewport.add_child(key)

	# 补光：背面偏冷，把车尾和底部的暗面提起来，不然半边是死黑。
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-18.0, 145.0, 0.0)
	fill.light_energy = 0.55
	fill.light_color = Color(0.62, 0.74, 1.0)
	_viewport.add_child(fill)

	_turntable = Node3D.new()
	_turntable.name = "Turntable"
	_viewport.add_child(_turntable)

	_camera = Camera3D.new()
	_camera.fov = FOV
	_camera.current = true
	_viewport.add_child(_camera)


func _process(delta: float) -> void:
	if _turntable == null:
		return
	# 往复摆动，不转整圈。
	#
	# 转整圈的话，车转到正对镜头时车头会冲进相机（透视放大），转到侧对
	# 时又变得很窄 —— 尺寸一直在变，看着晕。摆动 ±35° 始终是 3/4 前脸，
	# 大小恒定，也正好是选车时最想看的角度。
	#
	# 用户拖出来的偏航是**叠加**在摆动之上的，不是接管 —— 拖完之后车继续
	# 摆，只是摆动的中心挪到了用户拨的位置。
	_spin_time += delta
	_turntable.rotation.y = _yaw + sin(_spin_time * SPIN_SPEED) * SWING_AMPLITUDE
	if _loading:
		_poll_load(delta)
	_place_camera()
	_update_cursor()


## 鼠标停在车模上时换成手型 —— 告诉用户这儿能拖。
func _update_cursor() -> void:
	var want := Control.CURSOR_ARROW
	if _screen_rect.has_point(_mouse_pos):
		want = Control.CURSOR_POINTING_HAND
	if mouse_default_cursor_shape != want:
		mouse_default_cursor_shape = want


# ---------------------------------------------------------------- 鼠标交互

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		_mouse_pos = mb.position
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_dragging = true
				_drag_last = mb.position
			else:
				_dragging = false
			accept_event()
		elif mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP
				or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			var f := 0.88 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.14
			_zoom = clampf(_zoom * f, ZOOM_MIN, ZOOM_MAX)
			_place_camera()
			accept_event()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		_mouse_pos = mm.position
		if _dragging:
			var d := mm.position - _drag_last
			_drag_last = mm.position
			# 左右拖转车。相机在车的斜前方，屏幕右方向对应世界 -x，所以往右拖
			# 要让转盘角度**增大**（车头转向屏幕右侧）—— 这里用 +。
			_yaw += d.x * DRAG_YAW
			accept_event()


# ---------------------------------------------------------------- 换车 / 换色

## 换一台车：清掉旧车，立刻显示加载动画，GLB 在线程里加载（不卡界面），
## 加载完成后由 _poll_load 统一建车模。
func set_car(car_id: String) -> void:
	if car_id == _car_id and (_body_root != null or _loading):
		return
	_car_id = car_id
	_loading = false
	_loaded_packed = null
	_hide_overlay()
	_clear_car()

	var spec: Dictionary = CarSpecs.CARS.get(car_id, {})
	if spec.is_empty():
		return
	var glb := str(spec.glb)
	if not ResourceLoader.exists(glb):
		push_error("Car3DPreview: missing car model %s" % glb)
		return
	_loading = true
	_loading_path = glb
	_load_elapsed = 0.0
	_show_overlay()
	if ResourceLoader.load_threaded_request(glb, "PackedScene") != OK:
		# 线程请求没起来（资源不是 PackedScene 之类）→ 退回同步加载，别让展台一直空着
		_loaded_packed = load(glb) as PackedScene
	# 页面看不见时 _on_visibility_changed 把 process 关了；加载中也要继续轮询，
	# 否则切回来之前谁也不建车模。
	if is_visible_in_tree():
		set_process(true)


## 当前是否正在加载车模（门禁等待用）。
func is_loading() -> bool:
	return _loading


## 车模是否已经就位（换车加载完成后为 true）。
func has_model() -> bool:
	return _body_root != null


## 每帧轮询线程加载进度；到时间 + 场景就绪后建车模。
func _poll_load(delta: float) -> void:
	_load_elapsed += delta
	if _loaded_packed == null:
		match ResourceLoader.load_threaded_get_status(_loading_path):
			ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				return
			ResourceLoader.THREAD_LOAD_LOADED:
				_loaded_packed = ResourceLoader.load_threaded_get(_loading_path) as PackedScene
			_:
				_fail_load("cannot load %s" % _loading_path)
				return
	if _load_elapsed < LOAD_MIN_SECONDS:
		return
	var packed := _loaded_packed
	_loaded_packed = null
	_loading = false
	_hide_overlay()
	if packed == null:
		push_error("Car3DPreview: failed to load car %s" % _car_id)
		return
	_build_car(packed)


func _fail_load(why: String) -> void:
	_loading = false
	_loaded_packed = null
	_hide_overlay()
	push_error("Car3DPreview: %s (%s)" % [why, _car_id])


## 主线程建车模：拆轮 / 补清漆 / 上漆（~6 ms）。
func _build_car(packed: PackedScene) -> void:
	var spec: Dictionary = CarSpecs.CARS.get(_car_id, {})
	var car: Dictionary = CarModel.build_from_packed(_loading_path, packed, _car_id)
	if car.is_empty():
		push_error("Car3DPreview: failed to build car %s" % _car_id)
		return
	# 按当前选中的配色上漆（加载期间点过色板也认，PaintSettings 是唯一事实源）
	CarModel.apply_paint(car, PaintSettings.build_params(_car_id))
	_car_model = car

	_car_root = Node3D.new()
	_car_root.name = "CarRoot"
	_turntable.add_child(_car_root)

	_body_root = car.body as Node3D
	_body_root.name = "BodyModel"
	_car_root.add_child(_body_root)
	_body_bounds = car.bounds

	_add_wheels(car, spec)
	_add_shadow()
	_place_camera()


func _show_overlay() -> void:
	if _overlay == null:
		return
	_overlay.visible = true
	_overlay.set_process(true)


func _hide_overlay() -> void:
	if _overlay == null:
		return
	_overlay.visible = false
	_overlay.set_process(false)


## 换漆。直接改车漆材质的 albedo_color，不重建车模 —— 点了就变，没有等待。
func set_paint(scheme_id: String) -> void:
	if _body_root == null:
		return
	if scheme_id == PaintSettings.FACTORY:
		CarModel.apply_paint(_car_model, {"factory": true})
		return
	var scheme: Dictionary = CarSpecs.PAINT_SCHEMES.get(scheme_id, {})
	if scheme.is_empty():
		return
	CarModel.apply_paint(_car_model, {"color": scheme.get("color", Color(1, 1, 1, 1))})


func _clear_car() -> void:
	_car_model = {}
	_body_root = null
	_body_bounds = AABB()
	_screen_rect = Rect2()
	if _car_root != null:
		_car_root.queue_free()
		_car_root = null


## 车漆材质（门禁用）：换完色后看它的 albedo 就知道车到底上没上色。
func paint_material() -> StandardMaterial3D:
	return CarModel.paint_material(_car_model)


## 原厂车漆色（选车页给「原厂配色」色块上色用）。
func factory_color() -> Color:
	return CarModel.paint_original_color(_car_model)


# ---------------------------------------------------------------- 轮子 / 影子

## 轮子：CarModel 拆出来的轮组子树直接摆到轮心（轮心高度 = 轮半径则轮胎贴地）。
## 预览是静止姿态（没有悬挂压缩），按模型原厂落地高度摆即可。
func _add_wheels(car: Dictionary, spec: Dictionary) -> void:
	for wi in car.get("wheels", []):
		var wd: Dictionary = wi
		var center: Vector3 = wd.center
		var radius := float(wd.radius)
		var holder := Node3D.new()
		holder.name = "Wheel" + str(wd.name)
		holder.position = Vector3(center.x, radius, center.z)
		_car_root.add_child(holder)
		holder.add_child(wd.node as Node3D)


## 车底下的假阴影。
##
## 视口里没有地面网格，方向光没处投影，车看着像飘在半空。铺一张中心浓
## 边缘淡的椭圆面片当影子 —— 纯程序生成，不占素材。
func _add_shadow() -> void:
	if _body_root == null:
		return
	var s := _body_bounds.size
	var quad := QuadMesh.new()
	quad.size = Vector2(s.x * 1.35, s.z * 1.15)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.0, 0.0, 0.0, 0.55)
	mat.albedo_texture = _make_blob_texture()
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	quad.material = mat
	var mi := MeshInstance3D.new()
	mi.name = "FakeShadow"
	mi.mesh = quad
	mi.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	mi.position = Vector3(0.0, 0.015, 0.0)
	_car_root.add_child(mi)


## 椭圆形的 alpha 图（中心实、边缘淡），给假阴影当遮罩。
func _make_blob_texture() -> Texture2D:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var d := Vector2(float(x) - (n - 1) * 0.5, float(y) - (n - 1) * 0.5).length() / (n * 0.5)
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a * a))
	return ImageTexture.create_from_image(img)


# ---------------------------------------------------------------- 取景

## 摆相机：按车的大小自动取景，再把车在画面里的实际投影中心对到画面正中。
func _place_camera() -> void:
	if _body_root == null or _camera == null:
		return
	var aabb := _body_bounds
	var c := aabb.get_center()
	var s := aabb.size

	# 画面比例：容器可能还没布局好，先按 1.6 估。
	var vp_size := _viewport.get_visible_rect().size
	var aspect := 1.6
	if vp_size.x > 1.0 and vp_size.y > 1.0:
		aspect = float(vp_size.x) / float(vp_size.y)
	var half_fov := deg_to_rad(FOV) * 0.5
	# 水平方向按车长算（转盘转到侧对时最宽，转到正对时最窄，取最宽的来定
	# 距离，任何角度都不会出画）；垂直方向按当前仰角下的投影算。
	var proj_h := s.y * cos(ORBIT_PITCH) \
		+ (s.z * cos(ORBIT_YAW) + s.x * sin(ORBIT_YAW)) * sin(ORBIT_PITCH)
	var need_h := (s.z * 0.5) / maxf(tan(half_fov) * aspect, 0.01)
	var need_v := (proj_h * 0.5) / maxf(tan(half_fov), 0.01)
	var dist := maxf(need_h, need_v) / FILL_RATIO * _zoom

	var look := Vector3(0.0, c.y + s.y * 0.05, 0.0)
	var dir := Vector3(
		-sin(ORBIT_YAW) * cos(ORBIT_PITCH),
		sin(ORBIT_PITCH),
		-cos(ORBIT_YAW) * cos(ORBIT_PITCH))
	_aim(look, dir, dist)


## 车模包围盒的 8 个角（含轮子那一截，往下取到地面）。
func _car_corners() -> PackedVector3Array:
	var aabb := _body_bounds
	var mn := aabb.position
	var mx := mn + aabb.size
	# 车身包围盒不含轮子，往下取到地面（车模原点在地面），居中才准。
	mn.y = minf(mn.y, 0.0)
	var pts := PackedVector3Array()
	for i in 8:
		pts.append(Vector3(
			mx.x if (i & 1) != 0 else mn.x,
			mx.y if (i & 2) != 0 else mn.y,
			mx.z if (i & 4) != 0 else mn.z))
	return pts


## 把相机放到 look + dir * dist 并看向 look。
func _aim(look: Vector3, dir: Vector3, dist: float) -> void:
	_camera.position = look + dir * dist
	_camera.look_at(look)
	_center_on_car(look, dir, dist)
	_update_screen_rect()


## 把车在画面里的实际投影中心挪到画面正中。
##
## 光算「相机看向车身包围盒中心」是不够的：相机是斜着俯视的，近处的车头在
## 画面里被压到下方，整台车看着是「沉」在展台底下。这里把包围盒 8 个角投到
## 屏幕上求个中心，再沿相机上 / 右方向把视线挪过去 —— 车就正好落在画面正中。
func _center_on_car(look: Vector3, dir: Vector3, dist: float) -> void:
	var vp_size := _viewport.get_visible_rect().size
	if vp_size.y < 2.0 or _body_root == null:
		return
	var sum := Vector2.ZERO
	for corner in _car_corners():
		sum += _camera.unproject_position(corner)
	var center := sum / 8.0
	# 目标落点：视口中心再往左挪一点（见 CENTER_NUDGE_X）。
	var target := vp_size * 0.5 + Vector2(CENTER_NUDGE_X, 0.0)
	var dx := center.x - target.x
	var dy := center.y - target.y
	if absf(dx) < 0.5 and absf(dy) < 0.5:
		return
	# 像素偏移 → 相机上 / 右方向的世界距离：焦距 px = 半屏高 / tan(半视场角)
	#
	# 两个方向的符号不一样：屏幕 y 向下为正，车的 up 分量与 dy 反号，所以垂直
	# 取 -dy；屏幕 x 向右为正，车的 right 分量与 dx 同号，所以水平取 +dx。
	var focal_px := (vp_size.y * 0.5) / tan(deg_to_rad(FOV) * 0.5)
	var basis := _camera.global_transform.basis
	look += basis.y * (-dy / focal_px * dist) + basis.x * (dx / focal_px * dist)
	_camera.position = look + dir * dist
	_camera.look_at(look)


## 车模在视口里的屏幕包围盒 —— 光标判定「鼠标是不是停在车上」用。
func _update_screen_rect() -> void:
	if _body_root == null:
		return
	var vp_size := _viewport.get_visible_rect().size
	if vp_size.x < 2.0:
		return
	var mn := Vector2.INF
	var mx := -Vector2.INF
	for corner in _car_corners():
		var p := _camera.unproject_position(corner)
		mn = mn.min(p)
		mx = mx.max(p)
	_screen_rect = Rect2(mn, mx - mn)


## 换车加载时盖在展台正中的加载动画：转圈弧线 + 一行文字。
class LoadingMark extends Control:
	const RADIUS := 17.0
	const RING := 3.0
	const ARC := 1.9
	const SPEED := 5.2
	const RING_TRACK := Color(0.45, 0.62, 0.85, 0.22)
	const RING_ARC := Color("63a8ff")
	const RING_TAIL := Color(0.39, 0.66, 1.0, 0.45)
	const TEXT_COLOR := Color("c9d8ea")
	const TEXT_SIZE := 14

	var _angle := 0.0
	var _text := ""

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_text = I18n.t("car.loading")

	func _process(delta: float) -> void:
		_angle += delta * SPEED
		queue_redraw()

	func _draw() -> void:
		# 跟车模的投影中心对齐（CENTER_NUDGE_X）
		var c := size * 0.5 + Vector2(CENTER_NUDGE_X, -10.0)
		draw_arc(c, RADIUS, 0.0, TAU, 40, RING_TRACK, RING, true)
		draw_arc(c, RADIUS, _angle, _angle + ARC, 24, RING_ARC, RING, true)
		draw_arc(c, RADIUS, _angle + ARC * 0.55, _angle + ARC, 12, RING_TAIL, RING, true)
		if _text == "":
			return
		var font := RenfsUI.font(600)
		var tw := font.get_string_size(_text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE).x
		var asc := font.get_ascent(TEXT_SIZE)
		var desc := font.get_descent(TEXT_SIZE)
		var center_y := c.y + RADIUS + 26.0
		var baseline := center_y - (asc + desc) * 0.5 + asc
		draw_string(font, Vector2((size.x - tw) * 0.5, baseline), _text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE, TEXT_COLOR)

