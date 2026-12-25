class_name CameraRig
extends Camera3D
## 跟随相机：多视角可切换（V 键循环）+ 鼠标视角。
##
## 移植自上一级目录的 dirt-rally 工程（scripts/camera_rig.gd + scripts/look_settings.gd）：
## 视角表、三种鼠标行为、切视角过渡、停手回中、撞击震动全部按原版搬过来。
##
## 五组机位：
##   close    近身追尾：贴着车尾，追弯道用
##   far     远景追尾：拉远 + 抬高，高速时能提前看见下一个弯
##   hood    引擎盖：看不见自己的车，视角钉死在车头正前方
##   cockpit 车内：坐在驾驶位上，能看到方向盘、仪表台与内饰
##
## 机位类型（kind）：
##   follow   跟在车后：平滑**方向**、用车的**当前位置**重建机位，镜头不跟车身侧倾
##   attached 刚性挂在车上：引擎盖 / 车内视角，连侧倾俯仰一起跟
##
## offset 是**车身局部坐标**（x = 右，y = 上，z = 后；车头朝 -Z）。
##
## ⚠️ 视角到车的**距离必须恒定**：
##   早先 reNFS 的追尾机位是在**世界坐标**里平滑机位的，
##   直线加速时 want_pos 以车速往前跑，机位追不上，
##   稳态滞后 = 车速 × 时间常数 = v / 6.5 米：
##     15.6 m/s 时水平距离 5.80 → 8.24 m
##     47 m/s（极速）时是 14.5 m，车在画面里小了一半 ——
##   看着像「镜头自己往后跑」，其实是滞后。
##   现在改成：**平滑方向、用车当前的位置重建机位**。
##   方向有滞后 → 转向时镜头还是会甩到车后面；距离恒定 → 跟速度无关。

## 视角切换后发出：外部据此同步车身显隐与提示文案。
##
## 车身显隐放在外面做，是因为 reNFS 的车身网格在 session.gd 里
## （GEVP 车辆是运行时拼出来的，CameraRig 拿不到那些 MeshInstance3D）。
signal view_changed(index: int)

## 视角定义。改这里就等于加一个视角，不用改别的代码。
##
## hide_body：第一人称视角要把自己车的车身藏起来 ——
##   引擎盖视角不看内饰，藏掉车身 = 干净的视野。
const VIEWS := [
	{
		"id": "close", "name": "近身追尾", "kind": "follow",
		"distance": 5.0, "height": 2.2, "look_ahead": 6.0, "fov": 70.0, "shake": true,
		"hide_body": false,
		# 鼠标左右 = 绕着车身转（轨道式），不是原地扭头
		"look": "orbit",
	},
	{
		# 远景追尾（GTA5 的第二档追尾）。
		# 远档不只是「拉远」：机位同时**抬高**，俯角从近身档的 5.5° 变成 8.9°，
		# 于是画面下缘能看到车头附近的路面，上半屏留给远处的弯 —— 高速时
		# 能提前看见下一个弯才是远档的意义。
		#
		# 俯角 = atan((height − 1.15) / (distance + look_ahead)) ——
		# 视点固定在车前 ahead 米、车顶上方 1.15 m 处（见 _update 的 want_look）。
		# 改了任一档的 distance / height / look_ahead，这个角度要重算。
		# FOV 跟近身档一样（70°）：远档的视野变化应该来自机位，不是来自镜头。
		"id": "far", "name": "远景追尾", "kind": "follow",
		"distance": 7.2, "height": 3.3, "look_ahead": 6.5, "fov": 70.0, "shake": true,
		"hide_body": false,
		# 跟近身档一样：绕着车身转
		"look": "orbit",
	},
	{
		"id": "hood", "name": "引擎盖", "kind": "attached",
		"offset": Vector3(0.0, 0.88, -1.45), "fov": 72.0, "shake": true, "hide_body": true,
		# 引擎盖：鼠标**完全不管用** —— 视角钉死在车头正前方。
		# 引擎盖的意义就是「透过车头看路」，一个不动的取景框；
		# 给它自由视角反而让人找不到车头朝哪。
		"look": "fixed",
	},
	{
		# 车内视角：坐在驾驶位上。
		#
		# 机位不是写死的偏移，而是**从车模算出来的驾驶位眼点**
		# （CarInterior 按座椅靠背 + 方向盘位置推的），五辆车座舱布局不一样，
		# 写死一个偏移会让有的车眼睛插在座椅里、有的车贴在车顶。
		#
		# 车身**不藏**：藏了就看不到方向盘和仪表台了 —— 这个视角要看的就是内饰。
		# 近平面压到 0.04 m：眼点离方向盘只有半米，不压近平面仪表台会被切掉。
		"id": "cockpit", "name": "车内视角", "kind": "attached",
		"offset": Vector3.ZERO, "fov": 74.0, "shake": true, "hide_body": false,
		# 鼠标左右 = 扭头看侧后方（原地转，不绕车）；纵向仍然丢弃。
		"look": "glance",
		"near": 0.04,
		# 视线往下压 5°：驾驶员本来就看路面前方一点，
		# 稍微低头才能把仪表台和方向盘收进画面下缘。
		"look_down": 5.0,
		# 机位来自车模（驾驶位眼点），不取视角表里的固定偏移。
		"interior": true,
	},
]

## 切换视角时的过渡时长（秒）。硬切太生硬，从追尾甩到车头有个滑的过程。
const BLEND_TIME := 0.32

# ---------------------------------------------------------------- 速度感 FOV
#
# 高速时视野微微拉开（最多 +SPEED_FOV_MAX 度），给「越快越冲」的体感；
# 松油 / 减速回落。只加在视角表的基础 FOV 上，切视角 / 出生归位时清零 ——
# 门禁（test_camera）按视角表校验 cam.fov，停车时 boost 必须是 0。
const SPEED_FOV_MAX := 4.0      ## 极速时的最大加宽（度）
const SPEED_FOV_FULL_MPS := 62.0 ## 速度到这个值（≈223 km/h）加满
const SPEED_FOV_RATE := 2.4     ## 跟随速度的速率（1/s），越大越快跟上

# ---------------------------------------------------------------- 鼠标视角
#
## 玩法跟 GTA / 其他赛车游戏一样：鼠标往哪边动，镜头就往哪边看。
#
## ⚠️ 但**视角分两种鼠标行为**（视角表里每个视角有一个 `look` 字段决定）：
#
##   orbit   车外（close / far）：横向 = 镜头**绕着车身转**（轨道式），不是原地扭头。
##     原地扭头看着像「只有头在动，身子没动」；赛车时想看侧面弯道，
##     想要的其实是镜头真的绕到车身侧面去 —— 绕过去之后，
##     画面里能同时看到车侧面和侧面的路，这才是绕车看车的意义。
#
##   fixed   引擎盖：鼠标**完全不管用**，视角钉死在车头正前方。
##     引擎盖视角就是「透过车头看路」，一动不动的取景框；
##     给它自由视角反而会让人找不到车头在哪。
##
##   glance  车内：横向 = **原地扭头**（相机不动，只转视线），
##     像驾驶员侧头看侧后方；机位不绕车，所以视线角度就是机位朝向。
#
## ⚠️ **所有视角都不能上下转**（纵向鼠标位移一律丢弃）。
##   车外：抬头低头会把画面掀到天上或埋进地里，赛道上没法判断车头朝向。
##   车内：抬头低头会穿出车顶 / 挡风玻璃。
##   驾驶员本来也是左右扭头看侧后方，不是上下点头。
##
## 符号跟 Godot 官方 3D 教程的 mouse look 一致：
##   鼠标右移 = 看右（_look_yaw 变负）。
##   车外轨道的旋转角就直接用 _look_yaw（负 = 镜头绕到车身左侧、视线朝右），
##   这样「鼠标右移 = 看右」在所有视角里都成立。

## 车外视角：绕车身最大角度（度）。
## 180° = 正好绕到车头正前方：镜头站到车前面回头看，能看到整个车头。
## 再大就转回车尾那侧了（同一根轴的两端），没意义。
const LOOK_ORBIT_LIMIT := 180.0
## 车内视角：扭头看侧后方的最大角度（度）。
## 驾驶员能扭头看侧后视镜，但看不到正后方（要回头），60° 差不多是这个极限。
const LOOK_GLANCE_LIMIT := 60.0
## 鼠标停手多久开始回中（秒）
const LOOK_RECENTER_DELAY := 0.45
## 回中速度（越大回得越快）
const LOOK_RECENTER_SPEED := 4.5

# ---------------------------------------------------------------- 拍照模式
#
# 相机脱离车，自由飞行：整个世界都能去，视角随便转。
#
# 进出：按 P（KeyBindings 的 photo_mode 系统动作）。
# 进模式那一刻**接住当前机位**（世界坐标 + 朝向），所以从任何视角切过去都
# 是无缝的，不会「跳一下」；退出时用视角表那套过渡滑回车上的视角。
#
# 鼠标这次**允许上下转**（普通视角是刻意丢弃纵向位移的 —— 抬头低头会把画面
# 掀到天上或埋进地里；拍照模式要仰拍俯拍，就不能丢）。
#
# 移动键复用驾驶的动作：油门=前进、刹车=后退、左/右=横移、空格=上升。
# 这样改过键、或者用手柄的玩家也能直接飞，不用记另一套键位。
## 基础飞行速度（米/秒）
##
## 6 m/s ≈ 22 km/h：站着慢慢挪、再微调的速度。
## 之前是 14 m/s（50 km/h）—— 那个速度下相机的位移比人的直觉快一大截，
## 想给车换个角度它已经从车头冲到车尾了，拍都来不及对焦。
const PHOTO_SPEED := 6.0
## 按住 Shift 的加速速度（米/秒）—— 长距离挪位用
const PHOTO_SPEED_FAST := 24.0
## 速度跟随目标的快慢（越大越跟手，越小越飘）
const PHOTO_ACCEL := 6.0
## 松键后的减速（越大停得越快）
##
## ⚠️ 减速必须**比起速快**，否则相机会「自己滑出去」：
## 速度是跟随的（松开键只是把目标速度归零），衰减太慢的话松手后
## 还能滑出好几米，看着像视角在自己动 —— 这跟「松手就停」是两回事。
## 18 → 从 6 m/s 松手后残余滑行约 0.33 m，肉眼看就是「立刻停住」。
const PHOTO_DECEL := 18.0
## 俯仰限幅（度）：不能正好竖着看，竖了 basis 会翻
const PHOTO_PITCH_LIMIT := 85.0
## 拍照模式的近平面（米）：拍近景要贴得近，0.04 会把模型切掉
const PHOTO_NEAR := 0.02
## 单次鼠标位移的上限（像素）
##
## 超出这个量的一定不是人手在动 —— 是窗口失焦再回来时补发的大位移，
## 或者捕获鼠标时光标瞬移带出来的跳变。照单全收的话视角会猛地甩一下，
## 玩家会觉得「视角自己动了」。
const PHOTO_MOUSE_MAX := 400.0

var target: Node3D
var view: int = 0              ## 当前视角在 VIEWS 里的下标

var _look_pos := Vector3.ZERO   ## 当前视点（切视角的过渡要用）
var _back_dir := Vector3.BACK   ## 平滑后的「车后方向」（水平单位向量）
var _fwd_dir := Vector3.FORWARD ## 平滑后的「车头方向」（水平单位向量）
var _initialized := false
var _shake := 0.0              ## 当前震动强度 0~1
var _shake_t := 0.0
var _blend := 0.0              ## 切换视角的过渡剩余时间
var _blend_from_pos := Vector3.ZERO
var _blend_from_look := Vector3.ZERO
var _focus_dist := 0.0         ## 镜头到车的空间距离（实测，含撞击抖动）
var _focus_dist_h := 0.0       ## 镜头到车的水平距离（实测）
var _fov_boost := 0.0          ## 速度感 FOV 当前加宽量（度）

# 鼠标视角的当前状态（弧度 / 秒）
var _look_yaw := 0.0           ## 左右偏转（正 = 看左）
var _look_idle := 99.0         ## 鼠标已经静止了多久（秒）
## 车内视角的驾驶位眼点（车辆局部坐标），由 session 从车模算好后塞进来。
var _cockpit_eye := Vector3.ZERO
var _has_cockpit_eye := false
## 拍照模式：相机脱离车自由飞行
var _photo := false
var _photo_pos := Vector3.ZERO   ## 自由相机的世界位置
var _photo_vel := Vector3.ZERO   ## 自由相机的速度（带跟随，松开键是滑行停下）
var _photo_yaw := 0.0            ## 朝向：绕竖直轴（弧度，0 = 朝 −Z）
var _photo_pitch := 0.0          ## 朝向：抬头为正（弧度）


## 接管一台车。
##
## view_index：开赛用哪个视角（VIEWS 的下标）。session 传的是**上次用的那个**
## （存在设置里，见 LookSettings.view_index），默认第一个（近身追尾）。
## 这里是**硬切**（_apply_view(true)），没有过渡 —— 开赛第一帧就该是那个视角。
func setup(p_target: Node3D, view_index: int = 0) -> void:
	target = p_target
	near = 0.12
	far = 9000.0
	view = clampi(view_index, 0, VIEWS.size() - 1)
	_apply_view(true)


## 设置车内视角的驾驶位眼点（车辆局部坐标）。
func set_cockpit_eye(eye: Vector3) -> void:
	_cockpit_eye = eye
	_has_cockpit_eye = true


## 进出拍照模式。
##
## on = true：相机脱离车，从**当前机位**开始自由飞行（无缝接上，不跳）。
## on = false：回到车上的视角（带过渡滑回去）。
func set_photo_mode(on: bool) -> void:
	if on == _photo:
		return
	_photo = on
	if on:
		# 接住当前机位：位置直接用，朝向从视线方向反推（yaw / pitch）。
		_photo_pos = global_position
		var fwd := -global_transform.basis.z
		if fwd.length_squared() > 1e-6:
			fwd = fwd.normalized()
			_photo_pitch = asin(clampf(fwd.y, -1.0, 1.0))
			_photo_yaw = atan2(-fwd.x, -fwd.z)
		_photo_vel = Vector3.ZERO
		# 近平面压到 2 cm：拍车身特写要贴得近，0.12 会把模型整个切掉。
		near = PHOTO_NEAR
	else:
		_photo_vel = Vector3.ZERO
		# 过渡的起点用现在的机位（_look_pos 是车上的视点，已经过时了）。
		_look_pos = global_position
		_apply_view(false)


## 现在是不是拍照模式（相机脱离车）。
func photo_mode() -> bool:
	return _photo


## 鼠标移动 → 视角偏转
##
## 符号跟 Godot 官方 3D 教程的 mouse look 一致：
##   rotate_y(-relative.x) → **鼠标右移看右**。
##
## 两种视角的鼠标行为不一样（见上面的说明）：
##   orbit   车外：横向 = 绕着车身转
##   fixed   引擎盖：鼠标完全不管用
##
## ⚠️ **纵向位移一律丢弃**（所有视角都不能上下转）：
##   代码里**根本没有 pitch 这个量** —— 纵向位移从输入层就不参与计算，
##   所以不存在「攒着的 pitch 在切视角时突然冒出来」这种问题。
##
## 用 `_unhandled_input` 而不是 `_input`：UI（暂停菜单）先吃事件，
## 菜单打开时鼠标是用来点按钮的，不该同时转镜头。
func _unhandled_input(event: InputEvent) -> void:
	var mm := event as InputEventMouseMotion
	if mm == null:
		return
	if _photo:
		# 拍照模式：可以上下转 —— 普通视角刻意丢弃纵向位移，拍照模式不能丢。
		#
		# 符号跟下面一样：鼠标右移 = 看右（_photo_yaw 变负），
		# 鼠标上移 = 抬头（relative.y 变负 → _photo_pitch 变大）。
		if mm.relative.length() > PHOTO_MOUSE_MAX:
			# 不是人手动的位移（失焦补发 / 光标瞬移），丢掉
			return
		var rad := deg_to_rad(LookSettings.sensitivity_deg())
		_photo_yaw -= mm.relative.x * rad
		_photo_pitch = clampf(_photo_pitch - mm.relative.y * rad,
			-deg_to_rad(PHOTO_PITCH_LIMIT), deg_to_rad(PHOTO_PITCH_LIMIT))
		return
	if not LookSettings.enabled():
		return
	if _look_mode() == "fixed":
		# 引擎盖：视角钉死，鼠标一点作用都没有
		return
	var rad := deg_to_rad(LookSettings.sensitivity_deg())
	var lim := deg_to_rad(_yaw_limit_deg())
	_look_yaw = clampf(_look_yaw - mm.relative.x * rad, -lim, lim)
	_look_idle = 0.0


## 当前视角的鼠标行为模式：
##   "orbit"   车外，绕着车身转
##   "fixed"   引擎盖，鼠标不管用
func _look_mode() -> String:
	return str(VIEWS[view].get("look", "orbit"))


## 当前视角允许的最大左右偏转（度）
##
## 车外 180°（正好绕到车头正前方），车内 60°（扭头看侧后方），引擎盖 0°（不动）。
func _yaw_limit_deg() -> float:
	match _look_mode():
		"orbit":
			return LOOK_ORBIT_LIMIT
		"glance":
			return LOOK_GLANCE_LIMIT
	# fixed：鼠标不管用，限幅 0 —— 万一有残留偏转也立刻夹回 0
	return 0.0


## 停手回中：鼠标不动一会儿之后，视角慢慢转回正前方。
func _recenter_look(delta: float) -> void:
	_look_idle += delta
	if not LookSettings.recenter():
		return
	if _look_idle < LOOK_RECENTER_DELAY:
		return
	if absf(_look_yaw) < 0.0005:
		_look_yaw = 0.0
		return
	var k := 1.0 - exp(-LOOK_RECENTER_SPEED * delta)
	_look_yaw = lerp_angle(_look_yaw, 0.0, k)


## 当前视角的 id（写进设置 / 调试输出用）
func view_id() -> String:
	return str(VIEWS[view]["id"])


## 当前视角的名字（按界面语言，toast 与设置菜单里显示）。
## 视角表里的 "name" 是中文兜底，界面文案走 I18n 的 "camera.<id>"。
func view_name() -> String:
	var id := str(VIEWS[view]["id"])
	var translated := I18n.t("camera." + id)
	if translated == "camera." + id:
		return str(VIEWS[view]["name"])
	return translated


## 当前视角要不要藏掉自己的车身（第一人称视角）。
func hides_body() -> bool:
	return bool(VIEWS[view].get("hide_body", false))


## 镜头到车的水平距离（米）—— **实测值**，机位实际变换算出来的。
##
## 取的是机位**实际**的变换（撞击抖动也算进去），不是按公式反推的，
## 所以能验出真实的行为 —— 门禁靠它钉死「距离不随速度变」。
##
## ⚠️ 采样口径：Godot 的 `process_frame` 信号在节点 `_process` **之前**发出，
## 所以在信号里读机位读到的是**上一帧**摆好的机位，而车身变换已经是这一帧的了 ——
## 直接拿两者相减会凭空多出一帧的车速路程（125 km/h 时约 0.58 m）。
## 画面里（frame_post_draw）机位与车身是对齐的，这个实测值就是画面里的真实距离。
func focus_distance_h() -> float:
	return _focus_dist_h


## 镜头到车的空间距离（米）—— 实测值。
func focus_distance() -> float:
	return _focus_dist


## 切到下一个视角（循环）
func cycle_view() -> void:
	set_view((view + 1) % VIEWS.size())


func set_view(i: int) -> void:
	var n := VIEWS.size()
	view = clampi(i, 0, n - 1)
	_apply_view(false)
	view_changed.emit(view)


## 立刻把机位摆到目标位姿（出生 / 重置后用）。
##
## 做法是清掉「方向已初始化」的标记再算一帧：
## 这样机位直接用车当前的位置和朝向重建，不会有滑过来的过渡。
func snap() -> void:
	_initialized = false
	_blend = 0.0
	_update(0.0)


## 撞击时要不要抖这个视角
func wants_shake() -> bool:
	return bool(VIEWS[view]["shake"])


## 切视角：记下当前机位和视点，用来做过渡
##
## 切视角时把鼠标偏转清零。
##
## 为什么：偏转是「机位绕着车身转了多少」，
## 带着车外的 180° 切进引擎盖再切回来，镜头会歪在 180°，
## 看着像 bug。清零之后每个视角都从正前方开始，行为可预期。
func _apply_view(instant: bool) -> void:
	_fov_boost = 0.0
	fov = float(VIEWS[view]["fov"])
	# 近平面按视角走：车内视角眼点离仪表台很近，默认 0.12 m 会把表盘切掉。
	near = float(VIEWS[view].get("near", 0.12))
	_look_yaw = 0.0
	if instant:
		_blend = 0.0
		_initialized = false
		return
	_blend_from_pos = global_position
	_blend_from_look = _look_pos if _initialized else global_position
	_blend = BLEND_TIME


func _process(delta: float) -> void:
	if target == null:
		return

	# 鼠标视角：先更新停手计时，停够久了就把偏转慢慢收回来
	_recenter_look(delta)

	_update(delta)


## 算机位并摆上去。
##
## delta = 0 时表示「立刻归位」（出生 / 重置）：方向不做平滑，直接用车的当前朝向。
func _update(delta: float) -> void:
	if target == null:
		return
	if _photo:
		# 拍照模式：相机已经脱离车，位置与朝向都在世界坐标里算。
		_update_photo(delta)
		return

	var tp := target.global_position
	var tb := target.global_transform.basis
	var spec: Dictionary = VIEWS[view]
	var kind := str(spec["kind"])

	# 车头方向（水平面）。车头朝 -Z。
	var fwd := -tb.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.001:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()

	var want_pos := Vector3.ZERO
	var want_look := Vector3.ZERO

	match kind:
		"follow":
			# 机位在**车头朝向系**里算：平滑方向，用车当前的位置重建机位。
			#
			# 为什么不平滑世界坐标（那会追一个以车速前进的目标）：
			#   世界坐标平滑 = 稳态滞后 = 车速 × 时间常数，
			#   车速越高镜头离车越远，车在画面里越缩越小。
			#   现在机位每帧用车**当前**位置重建 → 距离恒定，与速度无关。
			#
			# 平滑的是方向，不是位置：
			#   转向时方向有滞后 → 镜头还是会甩到车后面（追尾机位的手感在这）。
			#   方向是单位向量，长度不会因为 lerp 缩短，所以水平距离恒等于 distance。
			var want_back := -fwd
			var want_fwd := fwd
			if not _initialized:
				_back_dir = want_back
				_fwd_dir = want_fwd
				_initialized = true
			else:
				_back_dir = _smooth_dir(_back_dir, want_back, 6.5, delta)
				_fwd_dir = _smooth_dir(_fwd_dir, want_fwd, 9.0, delta)
			var dist := float(spec["distance"])
			var height := float(spec["height"])
			var ahead := float(spec["look_ahead"])
			# **绕着车身转**：机位和视点一起绕车身的竖直轴转 _look_yaw（鼠标横向）。
			#
			# 为什么机位也要转（而不是只转视线方向）：
			#   只转视线 = 原地扭头 —— 相机钉在原地，只有头在动，
			#   画面里的车会滑出画面，看着像「车在开、镜头没跟上」。
			#   绕着车身转 = 相机真的绕车走一圈，车始终在画面里，
			#   变的是**周围的世界**在转 —— 这才是「围着车身看」的意思。
			#
			# 机位和视点用**同一个**旋转 → 两者相对关系不变，
			# 所以车在画面里的位置跟以前一模一样，变的只是整圈世界在转。
			# 旋转不改变长度 → 水平距离仍然恒等于 distance。
			#
			# 方向：鼠标右移 → _look_yaw 变负 → 视线朝 +X（车头朝 -Z 时的正右方）转，
			# 同时机位绕到车的另一侧（-X）。跟「鼠标右移 = 看右」一致。
			var ob := Basis(Vector3.UP, _look_yaw)
			want_pos = tp + (ob * _back_dir) * dist + Vector3.UP * height
			want_look = tp + (ob * _fwd_dir) * ahead + Vector3.UP * 1.15
		"attached":
			# 刚性挂车上：位置和朝向都取车身的变换，侧倾俯仰一起跟
			var off: Vector3 = spec["offset"] as Vector3
			if bool(spec.get("interior", false)) and _has_cockpit_eye:
				# 车内视角：机位是车模算出来的驾驶位眼点
				off = _cockpit_eye
			want_pos = target.global_transform * off
			# 视线：车头方向；车内视角再往下压一点（看得到仪表台）
			var down := deg_to_rad(float(spec.get("look_down", 0.0)))
			var dir := Vector3(0.0, -sin(down), -cos(down))
			want_look = want_pos + (tb * dir) * 40.0
		_:
			# 相对车的固定偏移（侧视 / 俯视）
			want_pos = tp + tb * (spec["offset"] as Vector3)
			want_look = tp

	# 记下当前视点：切视角的过渡要用它做起点
	_look_pos = want_look

	# 切换视角的过渡
	if _blend > 0.0:
		_blend = maxf(0.0, _blend - delta)
		var k := 1.0 - _blend / BLEND_TIME
		want_pos = _blend_from_pos.lerp(want_pos, k)
		want_look = _blend_from_look.lerp(want_look, k)

	if kind == "attached":
		# 车头：相机基向量直接用车身的，视线才会随车身侧倾。
		# 引擎盖是 fixed 视角，鼠标不管用，所以 look_basis 恒为单位阵。
		var basis := tb
		if _look_mode() == "glance":
			# 车内：鼠标左右 = 原地扭头（机位不动，只转视线）
			basis = tb * Basis(Vector3.UP, _look_yaw)
		var down_deg := float(spec.get("look_down", 0.0))
		if absf(down_deg) > 0.001:
			# 视线往下压：绕车身右轴俯（先俯后转，跟 want_look 的方向一致）
			basis = basis * Basis(Vector3.RIGHT, -deg_to_rad(down_deg))
		global_transform = Transform3D(basis, want_pos)
	else:
		global_position = want_pos
		# 车外：横向的偏转已经用在「绕车身转」上了（机位绕车走），
		# 视点也跟着转，所以这里不需要再转视线方向。
		_aim(want_pos, want_look)

	# 速度感 FOV：越快视野越开（basis 已经摆好，改的只是取景框宽度）。
	# delta == 0（snap / 出生归位）直接归零，不残留。
	if delta > 0.0:
		# target 不一定有 speed 属性（相机门禁 / 普通 Node3D 也会 setup），拿不到就当 0
		var sp_raw: Variant = target.get("speed")
		var sp := absf(float(sp_raw)) if sp_raw != null else 0.0
		var want_boost := clampf(sp / SPEED_FOV_FULL_MPS, 0.0, 1.0) * SPEED_FOV_MAX
		_fov_boost = lerpf(_fov_boost, want_boost, 1.0 - exp(-SPEED_FOV_RATE * delta))
	else:
		_fov_boost = 0.0
	fov = float(spec["fov"]) + _fov_boost

	_apply_shake(delta)

	# 记下这一帧「镜头离车多远」—— 门禁靠它钉死距离不随速度变。
	# 取的是机位**实际**的变换（撞击抖动也算进去），不是按公式反推的。
	# 与机位用的是同一个车位置（tp），所以这个值就是画面里的真实距离。
	var off := global_position - tp
	_focus_dist = global_position.distance_to(tp)
	_focus_dist_h = Vector2(off.x, off.z).length()


## 拍照模式：自由飞行。
##
## 位置与朝向都在**世界坐标**里算 —— 相机已经脱离车，跟车的变换无关
## （车在动、相机在飞，两者互不相干）。
##
## 朝向 = 绕竖直轴的 yaw × 抬头为正的 pitch。刻意不保留车身侧倾：
## 拍照时相机水平比带着车身侧转好用，而且水平机位不会出现万向节翻滚。
func _update_photo(delta: float) -> void:
	var basis := Basis(Vector3.UP, _photo_yaw) * Basis(Vector3.RIGHT, _photo_pitch)
	var fwd := -basis.z
	var right := basis.x
	var dir := Vector3.ZERO
	# 移动键复用驾驶的动作（见文件头的拍照模式说明）。
	if Input.get_action_strength("throttle") > 0.0:
		dir += fwd
	if Input.get_action_strength("brake") > 0.0:
		dir -= fwd
	if Input.get_action_strength("steer_left") > 0.0:
		dir -= right
	if Input.get_action_strength("steer_right") > 0.0:
		dir += right
	if Input.get_action_strength("handbrake") > 0.0:
		dir += Vector3.UP
	if Input.is_physical_key_pressed(KEY_CTRL):
		dir -= Vector3.UP
	var speed := PHOTO_SPEED
	if Input.is_physical_key_pressed(KEY_SHIFT):
		speed = PHOTO_SPEED_FAST
	var want := Vector3.ZERO
	if dir.length_squared() > 1e-6:
		want = dir.normalized() * speed
	# 速度跟随：松开键不是急停，是很快地滑行停下 —— 拍照要的是能推得动、
	# 停得柔。加速用 PHOTO_ACCEL，减速用 PHOTO_DECEL（更快），免得松手后
	# 相机还在自己往前飘。
	var rate := PHOTO_ACCEL if dir.length_squared() > 1e-6 else PHOTO_DECEL
	_photo_vel = _photo_vel.lerp(want, 1.0 - exp(-rate * delta))
	_photo_pos += _photo_vel * delta
	global_transform = Transform3D(basis, _photo_pos)
	_fov_boost = 0.0
	fov = float(VIEWS[view]["fov"])
	_look_pos = _photo_pos
	# 镜头离车的距离照样记（门禁 / 调试会看），拍照模式里它只是参考值。
	var off := global_position - target.global_position
	_focus_dist = global_position.distance_to(target.global_position)
	_focus_dist_h = Vector2(off.x, off.z).length()


## 平滑方向：把当前方向朝目标方向转过去，并保持单位长度。
##
## 为什么平滑的是方向而不是位置：
##   平滑位置 = 追一个在动的目标，稳态滞后 = 速度 × 时间常数，
##   车速越高镜头离车越远（见文件头注释）。
##   方向是单位向量，lerp 完再归一化，长度恒为 1 ——
##   机位到车的距离就不会被平滑过程改掉。
##   转向时方向仍然有滞后，追尾机位「镜头甩到车后面」的手感保留。
func _smooth_dir(cur: Vector3, want: Vector3, rate: float, delta: float) -> Vector3:
	var v := cur.lerp(want, 1.0 - exp(-rate * delta))
	if v.length_squared() < 1e-6:
		# 正好差 180° 且插值系数为 0.5 时会算出零向量，直接用目标方向兜底
		return want
	return v.normalized()


## 对准目标点。视线正好竖直时 look_at 会报错（up 向量和视线平行），单独处理。
##
## ⚠️ 没有 yaw / pitch 参数：**车外的左右偏转已经在算机位时用掉了**
## （机位和视点用同一个旋转，视点自然就跟着转），纵向位移一律丢弃 ——
## 所有视角都不能上下转。
func _aim(pos: Vector3, look: Vector3) -> void:
	var d := look - pos
	if d.length_squared() < 0.0001:
		return
	var dir := d.normalized()
	var target := pos + dir * d.length()
	if absf(dir.dot(Vector3.UP)) > 0.999:
		look_at_from_position(pos, target, Vector3.FORWARD)
	else:
		look_at(target, Vector3.UP)


## 撞击震动：位置抖动 + 轻微滚转
func shake(amount: float) -> void:
	if not wants_shake():
		return
	_shake = clampf(_shake + amount, 0.0, 1.0)


func _apply_shake(delta: float) -> void:
	if _shake <= 0.001:
		return
	_shake = maxf(0.0, _shake - delta * 2.4)
	var amp := _shake * _shake * 0.55
	_shake_t += delta
	var off := Vector3(
		sin(_shake_t * 47.0) + 0.6 * sin(_shake_t * 31.0),
		sin(_shake_t * 39.0) + 0.5 * sin(_shake_t * 26.0),
		0.6 * sin(_shake_t * 53.0)) * (amp * 0.22)
	global_position += off
	rotation.z = sin(_shake_t * 41.0) * amp * 0.035
