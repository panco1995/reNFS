class_name CarDriverHands
extends RefCounted
## 手跟方向盘：把驾驶员的两只手钉在轮缘上，方向盘怎么转手就怎么跟。
##
## 资产侧的坐姿是**烘死的静态姿态**（手握在 9:30 / 2:30），方向盘一转辐条走了、
## 手还停在原地 —— 车内视角一眼就能看出来。所以这里在运行时解一次两骨 IK：
##
##   1. 方向盘轮圈节点（`Interior_SteeringWheel_Rim`）此刻相对骨架的变换，
##      与建表时（转角 0）的变换相除，得到轮圈在骨架空间里的刚体运动 D；
##   2. 手是**刚性跟着轮缘走**的：手腕目标 = D · 初始手腕，手掌朝向 = D 的旋转 ·
##      初始手掌朝向。这样手永远在轮缘上，不会滑、也不会脱离握点；
##   3. 肩 → 肘 → 腕按解析两骨 IK 解出肘位（骨长不变，肘部极向量取初始肘位在
##      新肩腕连线法平面上的投影），再把锁骨 / 上臂 / 前臂 / 手四根骨的姿态写回骨架；
##   4. 满舵时手要够到轮盘另一侧，肩腕距离会超过臂展 —— 这时让**锁骨朝目标方向
##      前伸**（肩关节前送），把差的那几厘米补回来，手才不会被拉离轮缘。
##
## **为什么不去问 CarInterior 要转角和转向柱轴**：轮圈的实际变换就是全部信息 ——
## 转向柱是斜的、转角正负号、STEERING_RATIO 倍率都在 CarInterior 里，
## 这里直接跟轮圈节点走，两边不会各算各的、也不会因为改了一边忘了另一边而错位。
##
## 坐标：全部在**骨架空间**（Skeleton3D 局部）里算。角色和车模挂在同一个 BodyModel 下，
## 两者之间的相对变换由 `_rel` 沿父链累乘得到，不依赖节点是否在场景树里
## （门禁里车模是游离节点，global_transform 不可用）。
##
## ⚠️ 骨架的全局姿态一律**自己沿骨链累乘**（`get_bone_pose` 是实时的，
## `get_bone_global_pose` 返回的是引擎缓存的 pose_global，写完姿态不会立刻刷新）——
## 靠它读肩位会在锁骨一动就拿到旧值。
##
## 只动上肢四根骨（shoulder / upperarm / forearm / hand），躯干、头、腿一律不碰 ——
## 方向盘转动不该让身体跟着晃。

## 左右手（骨名后缀）
const SIDES := ["L", "R"]
const BONE_CLAVICLE := "shoulder.%s"
const BONE_UPPER := "upperarm.%s"
const BONE_FORE := "forearm.%s"
const BONE_HAND := "hand.%s"
## 两骨 IK 的最大伸展比例。1 = 完全伸直；留一点余量，伸直锁死时肘位会抖。
const MAX_STRETCH := 0.999
## 够不着时至少保留的肩腕距离（避免 l1 == l2 时除零）。
const MIN_DIST_EPS := 1e-4
## 锁骨最多前伸多少（米）。实测满舵时肩腕距离最多超臂展 ~49 mm，
## 锁骨长约 160 mm，前伸 70 mm ≈ 转 26°，肉眼是「探身够方向盘」，不会夸张。
const MAX_PROTRACT := 0.070

var _skel: Skeleton3D
var _rim: Node3D
## 骨架与轮圈的公共祖先（建表时算一次；节点树结构不会变）
var _common: Node
## 建表时轮圈在骨架空间里的变换（方向盘转角 0 的基准）
var _rim_ref := Transform3D.IDENTITY
## 每侧手臂：{ clav, upper, fore, hand, chest, local_clav0, local_upper0, local_fore0,
##            local_hand0, g_upper0, g_fore0, g_hand0, l1, l2, d1, d2, elbow0, wrist0,
##            stretch, reach, protract }
var _arms: Array = []


## 建表。driver / rim 任一为空、骨架找不到、公共祖先找不到时返回一个空壳
## （`update()` 空转），某辆车没有方向盘或没有角色都不该让整局起不来。
##
## ⚠️ 必须在方向盘第一次转动**之前**建表：`_rim_ref` 是转角 0 的基准。
static func build(driver: Node3D, rim: Node3D) -> CarDriverHands:
	var h := CarDriverHands.new()
	if driver == null or rim == null:
		return h
	var skel := CarDriver.skeleton(driver)
	if skel == null:
		return h
	var common := _common_ancestor(skel, rim)
	if common == null:
		return h
	h._skel = skel
	h._rim = rim
	h._common = common
	h._rim_ref = h._rim_in_skeleton()
	for side: String in SIDES:
		var ic := skel.find_bone(BONE_CLAVICLE % side)
		var iu := skel.find_bone(BONE_UPPER % side)
		var ifo := skel.find_bone(BONE_FORE % side)
		var ih := skel.find_bone(BONE_HAND % side)
		if ic < 0 or iu < 0 or ifo < 0 or ih < 0:
			continue
		var gu := h._global(iu)
		var gf := h._global(ifo)
		var gh := h._global(ih)
		var v1 := gf.origin - gu.origin
		var v2 := gh.origin - gf.origin
		if v1.length() < 1e-5 or v2.length() < 1e-5:
			continue
		h._arms.append({
			"clav": ic,
			"upper": iu,
			"fore": ifo,
			"hand": ih,
			"chest": skel.get_bone_parent(ic),
			"local_clav0": skel.get_bone_pose(ic),
			"local_upper0": skel.get_bone_pose(iu),
			"local_fore0": skel.get_bone_pose(ifo),
			"local_hand0": skel.get_bone_pose(ih),
			"g_upper0": gu,
			"g_fore0": gf,
			"g_hand0": gh,
			"l1": v1.length(),
			"l2": v2.length(),
			"d1": v1.normalized(),
			"d2": v2.normalized(),
			"elbow0": gf.origin,
			"wrist0": gh.origin,
			"stretch": 0.0,
			"reach": 0.0,
			"protract": 0.0,
		})
	return h


## 每帧调用：读轮圈当前变换，解两侧手臂 IK，写回骨架。
##
## 方向盘没转时 D 是单位阵，解出来的姿态与初始姿态逐位相同（门禁核对这一点）。
func update() -> void:
	## 角色被释放后（session 拆车）就别再碰骨架了 —— 引用还在，对象已经没了。
	if not is_instance_valid(_skel) or not is_instance_valid(_rim):
		return
	var d := _rim_in_skeleton() * _rim_ref.affine_inverse()
	for arm: Dictionary in _arms:
		_solve(arm, d)


## 把上肢恢复成建表时的姿态（方向盘回正时不需要调用 —— update() 自己会回到原位）。
func reset() -> void:
	if not is_instance_valid(_skel):
		return
	for arm: Dictionary in _arms:
		_skel.set_bone_pose(arm["clav"], arm["local_clav0"])
		_skel.set_bone_pose(arm["upper"], arm["local_upper0"])
		_skel.set_bone_pose(arm["fore"], arm["local_fore0"])
		_skel.set_bone_pose(arm["hand"], arm["local_hand0"])


# ---------------------------------------------------------------- 诊断

## 是否真的在驱动（骨架 / 轮圈 / 手臂骨都找到了）。
func is_active() -> bool:
	return is_instance_valid(_skel) and is_instance_valid(_rim) and not _arms.is_empty()


## 驱动了几侧手臂（正常是 2）。
func arm_count() -> int:
	return _arms.size()


## 某侧手臂「够不着」的量（米）：目标手腕与实际手腕的距离。
## 0 = 手严丝合缝在轮缘上；> 0 说明锁骨前伸到头还差一截，手被拉离轮缘。
func stretch(side: String) -> float:
	var arm := _arm(side)
	return 0.0 if arm.is_empty() else float(arm["stretch"])


## 某侧手臂的肩腕距离（米，锁骨前伸**之后**的肩位到目标手腕）。
func reach(side: String) -> float:
	var arm := _arm(side)
	return 0.0 if arm.is_empty() else float(arm["reach"])


## 某侧手臂骨长之和（臂展，米）。
func arm_length(side: String) -> float:
	var arm := _arm(side)
	return 0.0 if arm.is_empty() else float(arm["l1"]) + float(arm["l2"])


## 某侧锁骨前伸了多少（米）。
func protraction(side: String) -> float:
	var arm := _arm(side)
	return 0.0 if arm.is_empty() else float(arm["protract"])


## 某侧手骨当前在骨架空间里的姿态（自己沿骨链累乘，不读引擎缓存）。
func hand_pose(side: String) -> Transform3D:
	var arm := _arm(side)
	if arm.is_empty():
		return Transform3D.IDENTITY
	return _global(arm["hand"])


## 某侧肘位当前在骨架空间里的位置。
func elbow_position(side: String) -> Vector3:
	var arm := _arm(side)
	if arm.is_empty():
		return Vector3.ZERO
	return _global(arm["fore"]).origin


## 某侧肩关节当前在骨架空间里的位置。
func shoulder_position(side: String) -> Vector3:
	var arm := _arm(side)
	if arm.is_empty():
		return Vector3.ZERO
	return _global(arm["upper"]).origin


# ---------------------------------------------------------------- 内部

func _arm(side: String) -> Dictionary:
	if not is_instance_valid(_skel):
		return {}
	for arm: Dictionary in _arms:
		if _skel.get_bone_name(arm["hand"]).ends_with(side):
			return arm
	return {}


## 解一侧手臂：目标手腕 = D·初始手腕，目标手掌朝向 = D 的旋转·初始手掌朝向。
func _solve(arm: Dictionary, d: Transform3D) -> void:
	var ic: int = arm["clav"]
	var iu: int = arm["upper"]
	var ifo: int = arm["fore"]
	var ih: int = arm["hand"]
	var l1: float = arm["l1"]
	var l2: float = arm["l2"]
	var g_hand0: Transform3D = arm["g_hand0"]
	var g_upper0: Transform3D = arm["g_upper0"]
	var g_fore0: Transform3D = arm["g_fore0"]
	var d1: Vector3 = arm["d1"]
	var d2: Vector3 = arm["d2"]

	## 胸腔每帧现读：躯干若被别的系统动了，手臂照样接得上。
	## 锁骨一律从**建表时的局部姿态**起算（不读当前姿态）：否则前伸过一次就再也
	## 回不去，下一帧还会在前伸的基础上再前伸，一路攒到胳膊脱臼。
	var g_chest := _global(arm["chest"])
	var g_clav := g_chest * (arm["local_clav0"] as Transform3D)
	var clav_head := g_clav.origin
	var shoulder := g_clav * (arm["local_upper0"] as Transform3D).origin

	var wrist_t := d * (arm["wrist0"] as Vector3)
	var hand_basis := d.basis * g_hand0.basis
	var max_dist := (l1 + l2) * MAX_STRETCH

	var to := wrist_t - shoulder
	var want := to.length()
	var protract := 0.0
	var clav_vec := shoulder - clav_head
	var clav_len := clav_vec.length()
	if want > max_dist and clav_len > 1e-5:
		## 够不着：让锁骨把肩关节送到「刚好够得着」的位置。
		## 肩关节只能落在绕锁骨头的球面上，同时又必须在臂展球内 ——
		## 两个球相交成一个圆，取圆上离当前肩位最近的点（动作最小）。
		var q := _reach_point(clav_head, wrist_t, clav_len, max_dist, shoulder)
		var shift := q - shoulder
		var plen := shift.length()
		if plen > 1e-6:
			var use := minf(plen, MAX_PROTRACT)
			var moved := (shoulder + shift / plen * use - clav_head).normalized()
			g_clav = Transform3D(
				Basis(Quaternion(clav_vec / clav_len, moved)) * g_clav.basis, clav_head)
			shoulder = clav_head + moved * clav_len
			protract = use
			to = wrist_t - shoulder
			want = to.length()
	## 锁骨每帧都写回（没前伸时就是原姿态），前伸过才回得去。
	_skel.set_bone_pose(ic, g_chest.affine_inverse() * g_clav)

	var dist := clampf(want, absf(l1 - l2) + MIN_DIST_EPS, max_dist)
	var u := to / maxf(want, 1e-6)
	## 余弦定理：肘在肩腕连线上前伸 a，偏离 h。
	var a := (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
	var h := sqrt(maxf(l1 * l1 - a * a, 0.0))
	## 极向量 = 初始肘位在「新肩腕连线法平面」上的投影 —— 肘始终朝初始那一侧
	## （外下方）弯，不会因为方向盘转了半圈就翻到另一边去。
	var pole := (arm["elbow0"] as Vector3) - shoulder
	pole -= u * pole.dot(u)
	if pole.length_squared() < 1e-8:
		## 初始肘位正好落在肩腕连线上（手臂是直的）：退到「朝下」。
		pole = Vector3.DOWN - u * Vector3.DOWN.dot(u)
		if pole.length_squared() < 1e-8:
			pole = Vector3.RIGHT - u * Vector3.RIGHT.dot(u)
	pole = pole.normalized()
	var elbow := shoulder + u * a + pole * h
	var wrist := shoulder + u * dist

	## 骨朝向用「初始方向 → 新方向」的最短弧旋转叠在初始姿态上：
	## 方向盘不动时弧是零，姿态与烘死的坐姿逐位相同；动起来也不会累积误差。
	var g_upper := Transform3D(
		Basis(Quaternion(d1, (elbow - shoulder).normalized())) * g_upper0.basis, shoulder)
	var g_fore := Transform3D(
		Basis(Quaternion(d2, (wrist - elbow).normalized())) * g_fore0.basis, elbow)
	var g_hand := Transform3D(hand_basis, wrist)

	_skel.set_bone_pose(iu, g_clav.affine_inverse() * g_upper)
	_skel.set_bone_pose(ifo, g_upper.affine_inverse() * g_fore)
	_skel.set_bone_pose(ih, g_fore.affine_inverse() * g_hand)

	arm["stretch"] = absf(want - dist)
	arm["reach"] = want
	arm["protract"] = protract


## 肩关节「刚好够得着」的位置：以锁骨头为心、锁骨长 r1 的球，与以目标手腕为心、
## 臂展 r2 的球相交成一个圆，取圆上离当前肩位 p0 最近的点（锁骨动作最小）。
## 两球不相交（怎么伸都够不着 / 手腕就在锁骨球里）时退到「锁骨直指手腕」。
static func _reach_point(c: Vector3, w: Vector3, r1: float, r2: float, p0: Vector3) -> Vector3:
	var cw := w - c
	var d := cw.length()
	if d < 1e-6:
		return p0
	var n := cw / d
	if d >= r1 + r2 or d <= absf(r1 - r2):
		return c + n * r1
	var a := (r1 * r1 - r2 * r2 + d * d) / (2.0 * d)
	var h := sqrt(maxf(r1 * r1 - a * a, 0.0))
	var centre := c + n * a
	var off := p0 - centre
	off -= n * off.dot(n)
	if off.length_squared() < 1e-10:
		off = n.cross(Vector3.UP)
		if off.length_squared() < 1e-10:
			off = n.cross(Vector3.RIGHT)
	return centre + off.normalized() * h


## 某根骨当前在骨架空间里的姿态：从根骨沿父链累乘局部姿态。
##
## 不用 `get_bone_global_pose`：它返回引擎缓存的 pose_global，
## 写完 `set_bone_pose` 不会立刻刷新（进树也一样），拿它读肩位会拿到旧值。
func _global(idx: int) -> Transform3D:
	var chain: Array[int] = []
	var cur := idx
	while cur >= 0:
		chain.push_front(cur)
		cur = _skel.get_bone_parent(cur)
	var xf := Transform3D.IDENTITY
	for i in chain:
		xf = xf * _skel.get_bone_pose(i)
	return xf


## 轮圈节点当前在骨架空间里的变换。
func _rim_in_skeleton() -> Transform3D:
	return _rel(_skel, _common).affine_inverse() * _rel(_rim, _common)


## node 相对 ancestor 的变换（沿父链累乘）。node 不是 ancestor 的后代时结果无意义，
## 调用方先用 `_common_ancestor` 确认过。
static func _rel(node: Node3D, ancestor: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != ancestor:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


## 两个节点的最近公共祖先（不在同一棵树上返回 null）。
static func _common_ancestor(a: Node, b: Node) -> Node:
	var seen := {}
	var cur: Node = a
	while cur != null:
		seen[cur] = true
		cur = cur.get_parent()
	cur = b
	while cur != null:
		if seen.has(cur):
			return cur
		cur = cur.get_parent()
	return null
