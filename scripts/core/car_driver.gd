class_name CarDriver
extends RefCounted
## 驾驶员角色（`assets/characters/driver_casual/driver_<资产>.glb`）。
##
## 资产侧（`source/characters/driver/`，Blender 脚本）按每辆车的座舱几何解算出一个
## 坐姿，并把它**烘成 rest pose**：顶点已变形、骨架 rest = 坐姿、逆绑定矩阵与 rest
## 一致（蒙皮恒等）。所以这里什么都不用摆 —— 实例化后挂在 BodyModel 下、变换保持
## 单位即可，不需要 AnimationPlayer，也**不能**再转一次朝向（BodyModel 自带
## Y 轴 180° 的朝向修正，见 CarModel.FACING）。
##
## 角色分成两个蒙皮网格：`Driver_Body`（躯干 / 四肢 / 手 / 鞋）与 `Driver_Helmet`
## （头盔 —— 角色没有单独的头部网格，头盔就是「头」）。车内视角的机位就在驾驶位
## 眼点上，不藏头盔的话画面会被头盔壳整个包住；藏掉头盔、留着身体，握方向盘的
## 手臂和腿照常可见。
##
## 坐标：GLB 里是车辆资产坐标（+X 车左、−Y 车头、+Z 上），与车模 GLB 同一套，
## 所以两者可以挂在同一个父节点下对位。
##
## 方向盘转动时手跟着轮缘走由 `CarDriverHands` 负责（运行时两骨 IK），这里只管加载与显隐。

## 骨架节点（19 根骨）。glTF 的骨架节点 `Driver_Rig` 导入后是一个 Node3D，
## 真正的 Skeleton3D 是它的子节点（Godot 固定叫 "Skeleton3D"）。
const RIG_NODE := "Driver_Rig"
## 身体网格（躯干 / 四肢 / 手 / 鞋）
const BODY_NODE := "Driver_Body"
## 头盔网格（车内视角要藏的那个）
const HEAD_NODE := "Driver_Helmet"
## 骨架骨数：hips·spine·chest·neck·head + 双侧 肩/上臂/前臂/手 + 双侧 大腿/小腿/脚。
const BONE_COUNT := 19


## 载入驾驶员。路径为空 / 资源缺失时返回 null（某辆车暂时没有角色不该让整局起不来）。
static func build(path: String) -> Node3D:
	if path == "":
		return null
	if not ResourceLoader.exists(path):
		push_warning("CarDriver: 找不到驾驶员资源 %s（本局不显示驾驶员）" % path)
		return null
	var packed := load(path) as PackedScene
	if packed == null:
		push_error("CarDriver: 无法加载 %s" % path)
		return null
	var root := packed.instantiate() as Node3D
	if root == null:
		push_error("CarDriver: %s 的根节点不是 Node3D" % path)
		return null
	root.name = "Driver"
	return root


## 骨架（找不到返回 null）。
static func skeleton(driver: Node3D) -> Skeleton3D:
	if driver == null:
		return null
	var rig := driver.find_child(RIG_NODE, true, false) as Node3D
	if rig == null:
		return null
	for c in rig.get_children():
		if c is Skeleton3D:
			return c as Skeleton3D
	return null


## 身体网格节点（找不到返回 null）。
static func body_node(driver: Node3D) -> Node3D:
	if driver == null:
		return null
	return driver.find_child(BODY_NODE, true, false) as Node3D


## 头盔网格节点（找不到返回 null）。
static func head_node(driver: Node3D) -> Node3D:
	if driver == null:
		return null
	return driver.find_child(HEAD_NODE, true, false) as Node3D


## 藏 / 露头盔。车内视角（机位在眼点上）藏，其它视角与拍照模式露。
static func set_head_visible(driver: Node3D, visible: bool) -> void:
	var head := head_node(driver)
	if head != null:
		head.visible = visible
