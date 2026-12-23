class_name RenderSettings
extends RefCounted
## 画面设置：辉光、屏幕空间反射、环境光遮蔽、柔和阴影、抗锯齿。
##
## 跟 LookSettings 分开：那边管的是「怎么看」（镜头、鼠标视角），这边管的是
## 「画面本身长什么样」。
##
## 存储：user://settings.cfg 的 render 段，每项一个下标（int）。
##
## 这里**不做缓存**（LookSettings 缓存是因为 CameraRig 每帧都要读）—— 画面
## 设置只在建场景和玩家点菜单时读，几次读盘无关紧要。

const SECTION := "render"

enum Opt { GLOW, SSR, SSAO, SOFT_SHADOW, ANTIALIASING }

## 每一项：
##   id       存进设置文件的键名
##   label    这一项的名字（暂停菜单里显示）
##   values   可选值（按这个顺序循环切换）—— 写的是 **i18n 键**，面板按键取文案
##   default  默认下标
##
## 默认值全是「效果开着」：反射 / 遮蔽 / 柔影 / 4× 抗锯齿都是画面观感的一部分，
## 关掉只留给跑不动的人（老机器、集显）。想要省性能再逐项关。
const OPTIONS := [
	{
		"id": "glow", "label": "辉光",
		# 辉光默认开着 —— 它的阈值卡得很紧，只有真正过曝的东西会发光
		# （太阳圆盘、刹车灯、镜面高光），路面和天空都不会被带亮。
		"values": ["common.on", "common.off"], "default": 0,
	},
	{
		"id": "ssr", "label": "屏幕空间反射",
		# 车漆的清漆层、玻璃、镀铬件靠它映出路面和景物 —— 只反程序化天空的
		# 话，车身是平的，像塑料。
		"values": ["common.on", "common.off"], "default": 0,
	},
	{
		"id": "ssao", "label": "环境光遮蔽",
		# 轮拱、车底、部件之间的接触阴影；没有它车是浮在路面上的。
		"values": ["common.on", "common.off"], "default": 0,
	},
	{
		"id": "soft_shadow", "label": "柔和阴影",
		# 太阳的半影（light_angular_distance）：硬边阴影在低模场景里很假。
		"values": ["common.on", "common.off"], "default": 0,
	},
	{
		"id": "antialiasing", "label": "抗锯齿",
		# 车缘、灯带、格栅的锯齿。
		"values": ["value.msaa_4x", "value.msaa_2x", "common.off"], "default": 0,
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
##
## values 里存的是 i18n 键（"common.on" / "value.msaa_4x"），这里原样返回，
## 由界面层去 I18n.t() 翻译 —— 设置层不碰界面语言。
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


## 屏幕空间反射开着吗
static func ssr_enabled() -> bool:
	return value_of(Opt.SSR) == 0


## 环境光遮蔽开着吗
static func ssao_enabled() -> bool:
	return value_of(Opt.SSAO) == 0


## 柔和阴影开着吗
static func soft_shadow_enabled() -> bool:
	return value_of(Opt.SOFT_SHADOW) == 0


## 抗锯齿档位 → Viewport 的 MSAA 档
## 0 = 4×、1 = 2×、2 = 关
static func msaa_level() -> int:
	match value_of(Opt.ANTIALIASING):
		0:
			return Viewport.MSAA_4X
		1:
			return Viewport.MSAA_2X
		_:
			return Viewport.MSAA_DISABLED
