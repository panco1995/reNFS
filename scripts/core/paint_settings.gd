class_name PaintSettings
extends RefCounted
## 车身配色设置：本次运行里每辆车选了哪个配色方案。
##
## **不落盘。** 车色只是选车页里的一个临时选择：下次进选车页一律从默认色
## 重新开始，不记住上次选了什么。存档里旧的 paint 段不再读。
##
## 为什么原来要存盘：怕「选好了红车，下周打开游戏车却是白的」。现在这层
## 持久化去掉，换来的是「每次进页面都是干净的默认色」。
##
## 两代车模的配色机制不一样（见 CarSpecs.PAINT_SCHEMES），但对外是同一套接口：
## 每辆车都能选一份色板里的方案，内部怎么实现由车模自己决定。

const SECTION := "paint"

## 当前选中的方案 id。
##
## 全局一份，不按车分：选红色就是所有车都红（cop 只有 M5 有，切到别的车
## 会回退成默认色）。
static var _override := ""


## 这辆车能选哪些方案（id 列表，顺序就是菜单上色块的顺序）。
## 车模没写 paint 字段就只给白色。
static func schemes_for(car_id: String) -> Array:
	var c: Dictionary = CarSpecs.CARS.get(car_id, {})
	var list: Array = c.get("paint", [])
	if list.is_empty():
		return ["white"]
	return list


## 当前选中的方案 id。
##
## 优先用本次运行里选的；没选过就回落到色板第一个（红色）。
## 不读盘 —— 车色不保存。
static func current(car_id: String) -> String:
	var list := schemes_for(car_id)
	if list.is_empty():
		return "white"
	if _override != "" and list.has(_override):
		return _override
	return str(list[0])


## 设当前配色方案。只改内存，不写盘。
static func set_current(car_id: String, scheme_id: String) -> void:
	var list := schemes_for(car_id)
	if not list.has(scheme_id):
		return
	_override = scheme_id


## 清掉选择：下次进选车页所有车都从默认色开始。
static func clear_all() -> void:
	_override = ""


## 当前方案的显示名
static func label_for(car_id: String) -> String:
	var s: Dictionary = CarSpecs.PAINT_SCHEMES.get(current(car_id), {})
	return str(s.get("label", "原厂色"))


## 当前方案在色板里的下标（UI 用它高亮选中的色块）
static func index_for(car_id: String) -> int:
	var list := schemes_for(car_id)
	return maxi(list.find(current(car_id)), 0)


## NFS5 用的染色色（贴图是中性白底，乘出来就是目标色）。
## 非 NFS5 车也返回这个值 —— 调用方按车模类型决定用不用。
static func tint_for(car_id: String) -> Color:
	var s: Dictionary = CarSpecs.PAINT_SCHEMES.get(current(car_id), {})
	var c: Color = s.get("color", Color(1.0, 1.0, 1.0, 1.0))
	return c


## NFS6 用的 skin 贴图路径（整车配色 = 换这一张图）。
## 非 NFS6 车返回空串 —— 调用方看到空串就不换贴图。
static func skin_texture_for(car_id: String) -> String:
	var c: Dictionary = CarSpecs.CARS.get(car_id, {})
	if not bool(c.get("nfs6", false)):
		return ""
	var s: Dictionary = CarSpecs.PAINT_SCHEMES.get(current(car_id), {})
	var skin := str(s.get("skin", ""))
	if skin == "":
		return ""
	return CarSpecs.NFS6_SKIN_DIR + skin + "-skin.png"


## 建车时传给 RenfsMesh.build_car 的配色参数。
## 两代车模各取所需：NFS5 用 tint 染色涂装面，NFS6 用 skin 贴图换整车。
static func build_params(car_id: String) -> Dictionary:
	return {
		"tint": tint_for(car_id),
		"skin_texture": skin_texture_for(car_id),
	}
