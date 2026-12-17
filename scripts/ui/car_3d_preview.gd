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
## 换色按两代车模各自的机制来（见 CarSpecs.PAINT_SCHEMES）：
## - NFS5（gt1 / 356_1 / 914 / 996）：涂装面的贴图是中性白底，改材质
##   albedo_color 就是乘法染色，白 → 目标色。
## - NFS6（m5）：整车共用一张 skin 图集，改 albedo_texture 换贴图。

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

var _viewport: SubViewport
var _turntable: Node3D
var _camera: Camera3D
var _car_root: Node3D
var _body_mi: MeshInstance3D
## 车身材质，按 body surface 顺序；改色时按 surface 记录里的 paint / skin
## 标志挑出该改的那些（别把尾灯、裙边一起染了）。
var _body_materials: Array = []
var _body_recs: Array = []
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


func _ready() -> void:
	stretch = true
	# 要收鼠标事件（拖动 / 滚轮），不能 IGNORE。
	mouse_filter = Control.MOUSE_FILTER_STOP
	# 光标由 _update_cursor 按「鼠标是不是停在车模上」动态切，别写死。
	mouse_default_cursor_shape = Control.CURSOR_ARROW
	_build_viewport()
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

## 换一台车（重建车模 + 按当前配色上漆）。
func set_car(car_id: String) -> void:
	if car_id == _car_id and _body_mi != null:
		return
	_car_id = car_id
	_clear_car()

	var spec: Dictionary = CarSpecs.CARS.get(car_id, {})
	if spec.is_empty():
		return
	var car: Dictionary = RenfsMesh.build_car(str(spec.bin), PaintSettings.build_params(car_id))
	if car.is_empty():
		push_error("Car3DPreview: failed to load car %s" % car_id)
		return

	_car_root = Node3D.new()
	_car_root.name = "CarRoot"
	_turntable.add_child(_car_root)

	_body_mi = MeshInstance3D.new()
	_body_mi.name = "BodyMesh"
	_body_mi.mesh = car.body_mesh
	_car_root.add_child(_body_mi)

	# 车身面 → 材质 → surface 记录，三份对齐：改色时才知道该动哪个材质。
	_body_materials = car.get("body_materials", [])
	_body_recs = []
	var header: Dictionary = car.get("header", {})
	var surfaces: Array = header.get("surfaces", [])
	for sid in header.get("body", {}).get("surfaces", []):
		_body_recs.append(surfaces[int(sid)] if int(sid) < surfaces.size() else {})

	_add_wheels(car, spec)
	_add_shadow(car)
	_place_camera()


## 换漆。直接改材质属性，不重建车模 —— 点了就变，没有等待。
func set_paint(scheme_id: String) -> void:
	if _body_mi == null:
		return
	var scheme: Dictionary = CarSpecs.PAINT_SCHEMES.get(scheme_id, {})
	if scheme.is_empty():
		return
	var spec: Dictionary = CarSpecs.CARS.get(_car_id, {})
	# NFS6：整车配色 = 换 skin 贴图。
	if bool(spec.get("nfs6", false)):
		var skin := str(scheme.get("skin", ""))
		if skin == "":
			return
		var tex := load(CarSpecs.NFS6_SKIN_DIR + skin + "-skin.png") as Texture2D
		if tex == null:
			return
		for i in _body_materials.size():
			var rec: Dictionary = _body_recs[i] if i < _body_recs.size() else {}
			if not bool(rec.get("skin", false)):
				continue
			var mat := _body_materials[i] as StandardMaterial3D
			if mat != null:
				mat.albedo_texture = tex
	else:
		# NFS5：涂装面是中性白底贴图，改 albedo_color 就是乘法染色。
		var tint: Color = scheme.get("color", Color(1, 1, 1, 1))
		for i in _body_materials.size():
			var rec: Dictionary = _body_recs[i] if i < _body_recs.size() else {}
			if not bool(rec.get("paint", false)):
				continue
			var mat := _body_materials[i] as StandardMaterial3D
			if mat != null:
				mat.albedo_color = tint


func _clear_car() -> void:
	_body_materials = []
	_body_recs = []
	_body_mi = null
	if _car_root != null:
		_car_root.queue_free()
		_car_root = null


## 车漆材质（门禁用）：换完色后看它的 albedo 就知道车到底上没上色。
## NFS5 车返回涂装面材质（albedo_color 是染色色），NFS6 车返回第一张 skin 材质。
func paint_material() -> StandardMaterial3D:
	for i in _body_materials.size():
		var rec: Dictionary = _body_recs[i] if i < _body_recs.size() else {}
		var mat := _body_materials[i] as StandardMaterial3D
		if mat == null:
			continue
		if bool(rec.get("paint", false)) or bool(rec.get("skin", false)):
			return mat
	return null


# ---------------------------------------------------------------- 轮子 / 影子

## 轮子：位置跟 RaceSession 建车时一致（session.gd 的 _build_vehicle），
## 这样预览里的姿态跟真正开赛时是同一辆车的姿态。
func _add_wheels(car: Dictionary, spec: Dictionary) -> void:
	for wi in car.get("wheels", []):
		var wd: Dictionary = wi
		var radius := float(wd.radius)
		var is_front := str(wd.axle) == "front"
		var spring := float(spec.front_spring if is_front else spec.rear_spring)
		var rest := float(spec.front_rest if is_front else spec.rear_rest)
		var ride := float(spec.get("ride_height", 0.0))
		var center: Vector3 = wd.center
		var holder := Node3D.new()
		holder.name = "Wheel" + str(wd.name)
		holder.position = Vector3(center.x, radius + spring * (1.0 - rest) - ride, center.z)
		_car_root.add_child(holder)
		var mi := MeshInstance3D.new()
		mi.name = "WheelMesh"
		mi.mesh = wd.mesh
		holder.add_child(mi)


## 车底下的假阴影。
##
## 视口里没有地面网格，方向光没处投影，车看着像飘在半空。铺一张中心浓
## 边缘淡的椭圆面片当影子 —— 纯程序生成，不占素材。
func _add_shadow(car: Dictionary) -> void:
	var body: MeshInstance3D = _body_mi
	if body == null or body.mesh == null:
		return
	var s := body.mesh.get_aabb().size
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
	if _body_mi == null or _camera == null:
		return
	var aabb := _body_mi.mesh.get_aabb()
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
	var aabb := _body_mi.mesh.get_aabb()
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
	if vp_size.y < 2.0 or _body_mi == null:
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
	if _body_mi == null:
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
