class_name AudioSettings
extends RefCounted
## 音频设置：音乐音量 / 音效音量 / 引擎声开关。
##
## 跟 RenderSettings / LookSettings 同一套写法：存储是 user://settings.cfg 的
## audio 段，每项一个下标（int，指向 OPTIONS 里的 values）；越界回落默认值。
##
## 这里只管配置，不碰 AudioServer —— 真正把数值应用到总线上的是 AudioManager
## （apply_volumes()），引擎声开关由 RaceSession 读。

const SECTION := "audio"

## 选项下标（和 OPTIONS 的顺序一一对应）
enum Opt { MUSIC, SFX, ENGINE }

## 音量档位（百分比）。默认 80%（下标 8）—— 跟旧版设置页里的占位值一致。
const VOLUME_STEPS := [0, 10, 20, 30, 40, 50, 60, 70, 80, 90, 100]

## 每一项：
##   id      存进设置文件的键名
##   label   这一项的名字
##   values  可选值（按这个顺序循环切换）
##   default 默认值的下标
const OPTIONS := [
	{
		"id": "music", "label": "音乐音量",
		"values": VOLUME_STEPS, "default": 8,
	},
	{
		"id": "sfx", "label": "音效音量",
		"values": VOLUME_STEPS, "default": 8,
	},
	{
		"id": "engine", "label": "引擎声",
		"values": ["开", "关"], "default": 0,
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
		out.append(v if v >= 0 and v < arr.size() else int(o["default"]))
	return out


## 这一项当前选中的值下标
static func value_of(idx: int) -> int:
	return int(values()[idx])


## 值下标 -> 显示文案
static func label_of(idx: int, v: int) -> String:
	var arr: Array = option(idx)["values"]
	return str(arr[clampi(v, 0, arr.size() - 1)])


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


## 当前音量百分比（0..100）
static func percent(idx: int) -> int:
	return int(label_of(idx, value_of(idx)))


static func music_percent() -> int:
	return percent(Opt.MUSIC)


static func sfx_percent() -> int:
	return percent(Opt.SFX)


## 引擎声开着吗（0 = 开，1 = 关）
static func engine_enabled() -> bool:
	return value_of(Opt.ENGINE) == 0
