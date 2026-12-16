class_name RenderSettings
extends RefCounted
## 画面设置：辉光开关、车灯档位（以后 SSAO、体积雾、昼夜预设都往这里放）。
##
## 跟 LookSettings 分开：那边管的是「怎么看」（镜头、鼠标视角），这边管的是
## 「画面本身长什么样」。
##
## 存储：user://settings.cfg 的 render 段，每项一个下标（int）。
##
## 这里**不做缓存**（LookSettings 缓存是因为 CameraRig 每帧都要读）—— 画面
## 设置只在建场景和玩家点菜单时读，几次读盘无关紧要。

const SECTION := "render"

enum Opt { GLOW, HEADLIGHTS }

## 每一项：
##   id       存进设置文件的键名
##   label    这一项的名字（暂停菜单里显示）
##   values   可选值（按这个顺序循环切换）
##   default  默认下标
const OPTIONS := [
	{
		"id": "glow", "label": "辉光",
		# 辉光默认开着 —— 它的阈值卡得很紧，只有真正过曝的东西会发光
		# （太阳圆盘、刹车灯、镜面高光），路面和天空都不会被带亮。
		"values": ["开", "关"], "default": 0,
	},
	{
		"id": "headlights", "label": "车灯",
		# 车灯档位：0 自动 / 1 远光 / 2 近光 / 3 关。
		#
		# 「自动」是第 0 项而不是一个特殊值（比如 -1）：值域一旦有 -1，
		# set_value 的夹取（clampi(v, 0, size-1)）就会把它变成 0，「自动」
		# 永远存不进盘 —— 而且是静默的：菜单里显示「远光」，玩家看不出
		# 自己存的其实是别的。
		#
		# 自动的含义：夜赛道开近光，白天关灯。玩家一旦在菜单里点过，
		# 就存成明确档位，之后不管哪条赛道都按它来。
		"values": ["自动", "远光", "近光", "关"], "default": 0,
	},
]


## 选项总数
static func count() -> int:
	return OPTIONS.size()


## 取一项的定义
static func option(idx: int) -> Dictionary:
	return OPTIONS[idx]


## 这一项的名字
static func label(idx: int) -> String:
	return str(option(idx)["label"])


## 一次读完所有项的当前值（只读一次盘）。
static func values() -> Array:
	var cfg := GameSettings.load_config()
	var out: Array = []
	for o: Dictionary in OPTIONS:
		var v := int(cfg.get_value(SECTION, str(o["id"]), int(o["default"])))
		var arr: Array = o["values"]
		# 值越界（配置文件被手改过 / 选项表改过）一律回落到默认值
		out.append(v if v >= 0 and v < arr.size() else int(o["default"]))
	return out


## 这一项当前选中的值下标
static func value_of(idx: int) -> int:
	return int(values()[idx])


## 值下标 -> 显示文案
static func label_of(idx: int, v: int) -> String:
	var arr: Array = option(idx)["values"]
	return str(arr[clampi(v, 0, arr.size() - 1)])


## 当前值的显示文案
static func value_label(idx: int) -> String:
	return label_of(idx, value_of(idx))


## 设一项的值。越界的值会被夹回合法范围，不写坏数据进设置文件。
static func set_value(idx: int, v: int) -> void:
	var arr: Array = option(idx)["values"]
	v = clampi(v, 0, arr.size() - 1)
	var cfg := GameSettings.load_config()
	cfg.set_value(SECTION, str(option(idx)["id"]), v)
	GameSettings.save_config(cfg)


## 切到下一个值（到头就绕回第一个）
static func cycle(idx: int) -> void:
	set_value(idx, (value_of(idx) + 1) % (option(idx)["values"] as Array).size())


## 辉光开着吗
static func glow_enabled() -> bool:
	return value_of(Opt.GLOW) == 0


## 车灯当前实际档位（CarLights.MODE_*）。
##
## 盘上存的是「玩家选了什么」（0 自动 / 1 远光 / 2 近光 / 3 关），
## 这里解析成「车实际怎么亮」（CarLights.MODE_*）。
static func headlight_mode(night: bool) -> int:
	return resolve_headlight_mode(value_of(Opt.HEADLIGHTS), night)


## 把「玩家选的档位」解析成「实际档位」。纯函数，不读盘 —— 门禁可以直接测它。
##
## 玩家选过明确档位就按它来：玩家在夜赛道特意选了「关」，白天也不该
## 突然自己开灯。只有「自动」才看赛道是白天的还是夜里的。
static func resolve_headlight_mode(stored: int, night: bool) -> int:
	match stored:
		0:
			return CarLights.MODE_LOW if night else CarLights.MODE_OFF
		1:
			return CarLights.MODE_HIGH
		2:
			return CarLights.MODE_LOW
		_:
			return CarLights.MODE_OFF


## 车灯当前档位的显示文案。
##
## 「自动」要带上它解析出来的实际状态 —— 只显示「自动」的话，玩家在夜赛道
## 上根本看不出灯现在是亮的。
static func headlight_label(night: bool) -> String:
	var stored := value_of(Opt.HEADLIGHTS)
	if stored == 0:
		return "自动（近光）" if night else "自动（关）"
	return label_of(Opt.HEADLIGHTS, stored)
