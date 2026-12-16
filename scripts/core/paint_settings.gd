class_name PaintSettings
extends RefCounted
## 车身配色设置：每辆车选了哪个配色方案。
##
## 存储：user://settings.cfg 的 paint 段，键是车 id，值是**方案 id**。
##
## 存 id 而不是下标：色板以后增删条目时，下标会错位（选好的红车突然变蓝），
## id 不会。
##
## 写入方：菜单里的配色色板（scripts/ui/menu.gd）。
## 读取方：RaceSession 建车时（scripts/game/session.gd）。
## 唯一定义处 —— 两边各取所需，不然改一处必然漏另一处。
##
## 两代车模的配色机制不一样（见 CarSpecs.PAINT_SCHEMES），但对外是同一套接口：
## 每辆车都能选一份色板里的方案，内部怎么实现由车模自己决定。

const SECTION := "paint"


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
## 盘上没有记录、或者记录的是这辆车现在不支持的方案（换了车模 / 改了色板），
## 一律回落到第一个（白）—— 不能返回空，否则建车时会拿到没有颜色的材质。
static func current(car_id: String) -> String:
	var list := schemes_for(car_id)
	var fallback := str(list[0])
	var cfg := GameSettings.load_config()
	var v := str(cfg.get_value(SECTION, car_id, fallback))
	if list.has(v):
		return v
	return fallback


## 设某辆车的配色方案。
## 不在这辆车支持列表里的 id 不写盘 —— 存进去的方案车模用不了，
## 下次读出来还是得回落，等于白写一次盘。
static func set_current(car_id: String, scheme_id: String) -> void:
	var list := schemes_for(car_id)
	if not list.has(scheme_id):
		return
	var cfg := GameSettings.load_config()
	cfg.set_value(SECTION, car_id, scheme_id)
	GameSettings.save_config(cfg)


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
