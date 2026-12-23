class_name EditorCamera
extends Camera3D
## 编辑器相机 —— 自由飞，不追车。
##
## 操作：WASD 平移（相对视线）、Q/E 升降、右键拖动转视角、滚轮推拉、
## F 聚焦选中的东西。
##
## 相机自己按着「目标点 + 距离」转：右键拖动改的是绕着目标点的方位角和仰角，
## WASD 挪的是目标点 —— 这样推近之后还能围着看，不会晕。

const SPEED := 60.0            ## 平移速度（m/s，按住 Shift 加速）
const FAST := 3.0
const LOOK_SPEED := 0.005      ## 鼠标转视角的灵敏度
const MIN_PITCH := -1.45
const MAX_PITCH := 1.45
const MIN_DIST := 3.0
const MAX_DIST := 3000.0

## 绕着转的目标点
var target := Vector3.ZERO
var distance := 120.0
var yaw := 0.0
var pitch := -0.5

var _dragging := false
var _last_mouse := Vector2.ZERO
var _keys: Dictionary = {}


func _ready() -> void:
	far = 6000.0
	near = 0.2
	current = true
	_apply()


## 把这一串点整个装进画面（换赛道时用）
func fit_points(points: Array) -> void:
	if points.is_empty():
		return
	var mn := Vector3.INF
	var mx := -Vector3.INF
	for p: Dictionary in points:
		var v: Vector3 = p["pos"]
		mn = mn.min(v)
		mx = mx.max(v)
	target = (mn + mx) * 0.5
	var radius := maxf((mx - mn).length() * 0.5, 20.0)
	distance = clampf(radius * 2.2, MIN_DIST, MAX_DIST)
	_apply()


## 把相机放到某一点附近（换赛道、聚焦用）
func focus_on(point: Vector3, dist := -1.0) -> void:
	target = point
	if dist > 0.0:
		distance = clampf(dist, MIN_DIST, MAX_DIST)
	_apply()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_dragging = mb.pressed
			_last_mouse = mb.position
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			distance = clampf(distance * 0.88, MIN_DIST, MAX_DIST)
			_apply()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			distance = clampf(distance * 1.14, MIN_DIST, MAX_DIST)
			_apply()
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		yaw -= (mm.position.x - _last_mouse.x) * LOOK_SPEED
		pitch = clampf(pitch - (mm.position.y - _last_mouse.y) * LOOK_SPEED, MIN_PITCH, MAX_PITCH)
		_last_mouse = mm.position
		_apply()
	elif event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed:
			_keys[k.physical_keycode] = true
		else:
			_keys.erase(k.physical_keycode)


func _process(delta: float) -> void:
	var move := 0.0
	var strafe := 0.0
	var climb := 0.0
	if _keys.has(KEY_W):
		move += 1.0
	if _keys.has(KEY_S):
		move -= 1.0
	if _keys.has(KEY_D):
		strafe += 1.0
	if _keys.has(KEY_A):
		strafe -= 1.0
	if _keys.has(KEY_E):
		climb += 1.0
	if _keys.has(KEY_Q):
		climb -= 1.0
	if move == 0.0 and strafe == 0.0 and climb == 0.0:
		return
	# 方向要按**相机自己的基底**算：-basis.z 是视线方向（W 往前走），
	# basis.x 是屏幕右（D 往右走）。
	# 以前是写死的 Vector3.FORWARD / RIGHT —— 但这台相机的视线是 +Z
	# （位置在 target - dir * distance），屏幕右是 -X，所以 WASD 四个方向
	# 全是反的：按 W 往后退、按 D 往左飘。
	var fwd := -global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right := global_transform.basis.x
	right.y = 0.0
	right = right.normalized()
	var flat := fwd * move + right * strafe
	if flat.length() > 0.0:
		flat = flat.normalized()
	var speed := SPEED * (FAST if _keys.has(KEY_SHIFT) else 1.0)
	target += flat * speed * delta
	target += Vector3.UP * climb * speed * delta
	_apply()


func _apply() -> void:
	var basis_yaw := Basis(Vector3.UP, yaw)
	var dir := basis_yaw * Vector3(0.0, sin(pitch), cos(pitch))
	global_position = target - dir * distance
	look_at(target, Vector3.UP)
