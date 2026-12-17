class_name I18n
extends RefCounted
## 多语言：英文 / 简体中文 / 日文。翻译表在 res://locales/<lang>.json，运行时读。
##
## 参考 race 项目的 scripts/i18n.gd（同样的静态类 + JSON 表 + 英文回退）。
##
## 为什么用**静态类**而不是 autoload：无头门禁用 `-s` 脚本跑，脚本在 autoload
## 注册之前就编译了，autoload 的标识符解析不到；class_name 任何时候都在。
##
## 语言从哪来（优先级从高到低）：
##   1. force()  —— 只改内存，不写盘（门禁 / 文档截图工具用）
##   2. settings.cfg 的 [language] code —— 玩家在 Options → Language 里选过的
##   3. 系统地区 OS.get_locale() —— 第一次打开：zh* → 简体中文，ja* → 日文，
##      其余一律英文（没装对应语言也能玩）
##
## 缺 key 的处理：当前语言没有 → 回退英文 → 再没有就把 key 本身显示出来 ——
## 一眼看得出是漏翻，而不是显示成空白。

## 默认语言（兜底）
const DEFAULT_LANG := "en"
## 支持的语言，顺序 = Language 页里循环切换的顺序
const SUPPORTED := ["en", "zh_CN", "ja"]
## 语言在设置页里显示的名字（各自的母语写法，不随界面语言翻译）
const DISPLAY_NAMES := {"en": "English", "zh_CN": "简体中文", "ja": "日本語"}
## 翻译表目录
const DIR := "res://locales/"

## 当前语言代码。空 = 还没算过（见 lang()）
static var _lang := ""
## 已加载的翻译表：lang -> Dictionary
static var _tables: Dictionary = {}


## 当前语言代码。没设过就看盘上有没有玩家选过的，再没有就按系统地区检测。
static func lang() -> String:
	if _lang.is_empty():
		var saved := GameSettings.get_language()
		_lang = normalize(saved) if not saved.is_empty() else detect(OS.get_locale())
	return _lang


## 切换语言并写盘（玩家在设置页里选的时候走这条）
static func set_lang(code: String) -> void:
	var c := normalize(code)
	_lang = c
	GameSettings.set_language(c)


## 只切内存、不写盘 —— 门禁和截图工具用（它们不该改玩家的设置文件）
static func force(code: String) -> void:
	_lang = normalize(code)


## 丢掉内存里的语言缓存，下次 lang() 重新按 盘上/系统地区 算（门禁还原用）
static func reset() -> void:
	_lang = ""


## 系统地区 → 支持的语言代码。
## zh_CN / zh_TW / zh-Hans … 都归简体中文（没做繁体表）；ja* 归日文；其余英文。
static func detect(locale: String) -> String:
	var l := locale.to_lower().replace("-", "_")
	if l.begins_with("zh"):
		return "zh_CN"
	if l.begins_with("ja"):
		return "ja"
	return DEFAULT_LANG


## 翻译一个 key。args 用来替换文案里的 {name} 占位符。
static func t(key: String, args: Dictionary = {}) -> String:
	var s := _lookup(key)
	if not args.is_empty():
		for k in args.keys():
			s = s.replace("{" + str(k) + "}", str(args[k]))
	return s


## 某个语言代码对应的显示名（"English" / "简体中文" / "日本語"）
static func display_name(code: String) -> String:
	return str(DISPLAY_NAMES.get(normalize(code), code))


## 取某个语言的整张表（门禁漏翻检查 / 调试用）
static func table(code: String) -> Dictionary:
	return _table(normalize(code))


## 当前语言下有没有这个 key（含英文回退）
static func has(key: String) -> bool:
	return _table(lang()).has(key) or _table(DEFAULT_LANG).has(key)


static func _lookup(key: String) -> String:
	var tab := _table(lang())
	if tab.has(key):
		return str(tab[key])
	var fb := _table(DEFAULT_LANG)
	if fb.has(key):
		return str(fb[key])
	return key


static func _table(code: String) -> Dictionary:
	if _tables.has(code):
		return _tables[code]
	var tab: Dictionary = {}
	var f := FileAccess.open(DIR + code + ".json", FileAccess.READ)
	if f != null:
		var parsed = JSON.parse_string(f.get_as_text())
		f.close()
		if parsed is Dictionary:
			tab = parsed
	_tables[code] = tab
	return tab


## 不支持的语言代码一律当英文
static func normalize(code: String) -> String:
	if SUPPORTED.has(code):
		return code
	return DEFAULT_LANG
