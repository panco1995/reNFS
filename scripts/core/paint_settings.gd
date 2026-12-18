class_name PaintSettings
extends RefCounted
## 车身配色设置：本次运行里每辆车选了哪个配色方案。
##
## **不落盘。** 车色只是选车页里的一个临时选择：下次进选车页一律从原厂配色
## 重新开始，不记住上次选了什么。
##
## 每辆车的色板第一项固定是「原厂配色」（FACTORY）—— 用 GLB 车模自带的
## Paint_ 材质原始 albedo_color（gt1 黄、996 蓝、F40 红、Model Y 银、桑塔纳黑），
## 后面才是 CarSpecs.CARS[car].paint 里的可换配色方案。
##
## 车模的换色机制：涂装材质名以 Paint_ 开头（PBR 车漆），换色就是改这份
## 材质的 albedo_color；尾灯、玻璃、轮毂、碳纤维等其它材质不受影响。

## 原厂配色方案的 id：每辆车色板的第一项。颜色不写在色表里，来自 GLB 车漆材质。
const FACTORY := "factory"

## 当前选中的方案 id。
##
## 全局一份，不按车分：选红色就是所有车都红；不在某车色板里的方案会回退
## 到该车色板的第一个（原厂配色）。
static var _override := ""


## 这辆车能选哪些方案（id 列表，顺序就是菜单上色块的顺序）。
## 固定第一项是 FACTORY，后面接 car_specs.gd 的 paint 字段（可换配色）。
static func schemes_for(car_id: String) -> Array:
	var c: Dictionary = CarSpecs.CARS.get(car_id, {})
	var list: Array = c.get("paint", [])
	if list.is_empty():
		return [FACTORY]
	return [FACTORY] + list


## 当前选中的方案 id。
##
## 优先用本次运行里选的；没选过就回落到色板第一个（原厂配色）。
## 不读盘 —— 车色不保存。
static func current(car_id: String) -> String:
	var list := schemes_for(car_id)
	if list.is_empty():
		return FACTORY
	if _override != "" and list.has(_override):
		return _override
	return str(list[0])


## 设当前配色方案。只改内存，不写盘。
static func set_current(car_id: String, scheme_id: String) -> void:
	var list := schemes_for(car_id)
	if not list.has(scheme_id):
		return
	_override = scheme_id


## 清掉选择：下次进选车页所有车都从原厂配色开始。
static func clear_all() -> void:
	_override = ""


## 当前方案的显示名
static func label_for(car_id: String) -> String:
	var s: Dictionary = CarSpecs.PAINT_SCHEMES.get(current(car_id), {})
	return str(s.get("label", "原厂配色"))


## 当前方案在色板里的下标（UI 用它高亮选中的色块）
static func index_for(car_id: String) -> int:
	var list := schemes_for(car_id)
	return maxi(list.find(current(car_id)), 0)


## 当前方案的车漆颜色（写进 Paint_ 材质的 albedo_color）。
## 原厂方案的颜色来自 GLB 车模，不在色表里 —— 这里返回白色占位，实际由
## CarModel.apply_paint 的 {"factory": true} 分支还原；调用方用
## build_params() 或 CarModel.paint_original_color() 取色。
static func tint_for(car_id: String) -> Color:
	var s: Dictionary = CarSpecs.PAINT_SCHEMES.get(current(car_id), {})
	var c: Color = s.get("color", Color(1.0, 1.0, 1.0, 1.0))
	return c


## 建车时传给 CarModel.apply_paint 的配色参数。
static func build_params(car_id: String) -> Dictionary:
	if current(car_id) == FACTORY:
		return {"factory": true}
	return {"color": tint_for(car_id)}
