class_name GameSettings
extends RefCounted
## 用户设置持久化：目前只有「视角」一段（见 LookSettings）。
##
## 单独一个文件是为了**读写盘只有一处**：以后加别的设置（音量、车控灵敏度之类）
## 直接在这份 ConfigFile 上加 section 就行，不用再拆一次。
##
## 存储位置：user://settings.cfg。

const PATH := "user://settings.cfg"

## 盘上配置的版本号。每写一次盘 +1。
##
## 依赖它的模块（见 LookSettings）据此判断「自己的缓存过期了」——
## 不靠调用方记得手动失效：忘了的话就是「菜单里数字变了、游戏里还是老的」，
## 静悄悄失效，玩家只能当成「这设置没用」。
static var config_version := 0


## 读盘。读不到（第一次进游戏 / 文件损坏）返回空配置，各模块按默认值回落。
static func load_config() -> ConfigFile:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return ConfigFile.new()
	return cfg


## 写盘。只有真的写成功了才 +1 版本号。
static func save_config(cfg: ConfigFile) -> bool:
	var ok := cfg.save(PATH) == OK
	if ok:
		config_version += 1
	return ok


# ---------------------------------------------------------------- 语言
#
# 支持哪些语言、系统地区怎么映射、回落规则都在 I18n 里；
# 这里只管「玩家在设置页里选过的那个代码存哪」。

## 存着的语言代码（en / zh_CN / ja）。没选过（从没写过这一段）返回 ""。
##
## 返回空串是有意的：I18n 看到空串才会去按系统地区检测 ——
## 第一次打开跟着系统走；玩家一旦在设置里选过，就以他选的为准。
static func get_language() -> String:
	var cfg := load_config()
	if cfg.has_section_key("language", "code"):
		return str(cfg.get_value("language", "code", ""))
	return ""


## 存语言代码（玩家在 Options → Language 里切换时调）
static func set_language(code: String) -> void:
	var cfg := load_config()
	cfg.set_value("language", "code", code)
	save_config(cfg)


# ---------------------------------------------------------------- 按键绑定
#
# 键位是谁的、长什么样（默认表 / 槽位 / 改键）由 KeyBindings 说了算，
# 这里只管「怎么存」。

## 读用户自定义按键绑定：{action: [physical_keycode, ...]}
##
## 没有 bindings 段（从没改过键）返回空表。
static func load_bindings() -> Dictionary:
	var cfg := load_config()
	var out: Dictionary = {}
	if not cfg.has_section("bindings"):
		return out
	for action in cfg.get_section_keys("bindings"):
		var v = cfg.get_value("bindings", action, [])
		if v is Array:
			out[str(action)] = (v as Array).duplicate()
	return out


## 写按键绑定：整个 bindings 段替换掉。
##
## 不能只覆盖给到的键 ——「恢复默认」传空表进来，只删内存不删段的话，
## 下次启动用户改过的键又回来了。
static func save_bindings(bindings: Dictionary) -> bool:
	var cfg := load_config()
	if cfg.has_section("bindings"):
		cfg.erase_section("bindings")
	for action in bindings.keys():
		cfg.set_value("bindings", str(action), bindings[action])
	return save_config(cfg)
