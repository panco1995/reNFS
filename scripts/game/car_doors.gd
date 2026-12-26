class_name CarDoors
extends RefCounted
## 车门开关：Door_L / Door_R 门板挂在 Door_xx_Hinge 空物体下（前缘竖直铰链），
## 按车门键绕竖直轴转开 / 关上（见 session.gd 的 doors 动作）。
##
## 门板、门把手、门缝曲线在 GLB 里都是铰链的子节点，CarModel 合并车身时整棵
## 子树保持独立（见 _collect_merge_groups），所以改铰链节点的变换就能整扇门一起动。
##
## 只有带独立车门零件的车（F40）有铰链：CarModel 不给 doors 时 available() 为
## false，按键不响（其余四车门缝仍是车身表面的曲线，不能开）。
##
## 坐标约定：铰链节点在车模场景根（scene_root）的局部坐标里，竖直轴 = +Y
## （glTF 的 Y-up）。车头朝 +Z、+X 是车左（与 Blender 的 +X 左一致）。
## 门在铰链的 −Z 侧（往后延伸）：
##   左门（+X 侧）后缘要向外摆（+X）→ 绕 +Y 负角；
##   右门（−X 侧）后缘向外摆（−X）→ 绕 +Y 正角。
## 旋转在**父空间**里做（Basis(UP, angle) * base.basis）：铰链节点自身可能带着
## glTF 导入的朝向（Blender → Y-up 的转换），绕轴必须用父空间的竖直轴而不是局部轴。

const SIDES := ["L", "R"]
## 全开角（度）：开到 61° 左右门板外缘离开车身，又不会顶到后视镜 / 前轮
const OPEN_ANGLE_DEG := 62.0
## 开门 / 关门角速度（度 / 秒）
const OPEN_SPEED_DEG := 190.0
## 各侧开门角的符号（见上）
const SIDE_SIGN := {"L": -1.0, "R": 1.0}

## [{ node: Node3D, base: Transform3D, sign: float }]（base = 关门时的原始变换）
var _doors: Array = []
## 当前开门角（度）：0 = 关，OPEN_ANGLE_DEG = 全开
var _angle := 0.0
## 目标：0 = 关，1 = 开
var _target := 0.0


## 从 CarModel.build() 返回的 doors 字典（{ "L": hinge, "R": hinge }）建控制器。
## 没有门的车得到空壳（available() == false），调用方照常持有没有副作用。
static func build(doors: Dictionary) -> CarDoors:
	var d := CarDoors.new()
	for tag in SIDES:
		var hinge := doors.get(tag) as Node3D
		if hinge == null or not is_instance_valid(hinge):
			continue
		d._doors.append({
			"node": hinge,
			"base": hinge.transform,
			"sign": float(SIDE_SIGN[tag]),
		})
	d._apply()
	return d


## 这辆车有没有可开关的车门零件
func available() -> bool:
	return not _doors.is_empty()


## 目标是开还是关（目标状态，不是动画中间态）
func is_open() -> bool:
	return _target > 0.5


## 开门进度 0..1（0 = 关严，1 = 全开）
func open_fraction() -> float:
	return _angle / OPEN_ANGLE_DEG


## 切换开 / 关，返回切换后是否处于「开」。
func toggle() -> bool:
	_target = 0.0 if _target > 0.5 else 1.0
	return _target > 0.5


## 直接指定目标状态（门禁 / 截图用）
func set_open(on: bool) -> void:
	_target = 1.0 if on else 0.0


## 立即到位（不播动画，门禁 / 截图摆拍用）
func snap() -> void:
	_angle = OPEN_ANGLE_DEG * _target
	_apply()


## 每帧推进开关动画（session._process 调用）
func update(delta: float) -> void:
	var goal := OPEN_ANGLE_DEG * _target
	if is_equal_approx(_angle, goal):
		return
	_angle = move_toward(_angle, goal, OPEN_SPEED_DEG * delta)
	_apply()


func _apply() -> void:
	for e in _doors:
		var node := e["node"] as Node3D
		var base := e["base"] as Transform3D
		var sign := float(e["sign"])
		node.transform = Transform3D(
			Basis(Vector3.UP, deg_to_rad(sign * _angle)) * base.basis,
			base.origin)
