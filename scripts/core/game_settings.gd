class_name GameSettings
extends RefCounted
## 用户设置持久化：目前只有「视角」一段（见 LookSettings）。
##
## 单独一个文件是为了**读写盘只有一处**：以后加别的设置（音量、车控灵敏度之类）
## 直接在这份 ConfigFile 上加 section 就行，不用再拆一次。
##
## 存储位置：user://settings.cfg。

const PATH := "user://settings.cfg"

## 测试用的路径覆盖（空 = 用正式路径）。
##
## 门禁要测「设置写盘 → 读回来」，但**不能碰玩家真正的配置文件**：玩家在玩的
## 存档被门禁改成别的值，症状是「我明明设了远光，怎么又变回自动了」，玩家
## 自己根本查不出是谁改的。所以门禁把路径指到自己的临时文件上，测完删掉。
static var path_override := ""


## 当前实际使用的配置文件路径。
static func path() -> String:
	return path_override if path_override != "" else PATH


## 盘上配置的版本号。每写一次盘 +1。
##
## 依赖它的模块（见 LookSettings）据此判断「自己的缓存过期了」——
## 不靠调用方记得手动失效：忘了的话就是「菜单里数字变了、游戏里还是老的」，
## 静悄悄失效，玩家只能当成「这设置没用」。
static var config_version := 0


## 读盘。读不到（第一次进游戏 / 文件损坏）返回空配置，各模块按默认值回落。
static func load_config() -> ConfigFile:
	var cfg := ConfigFile.new()
	if cfg.load(path()) != OK:
		return ConfigFile.new()
	return cfg


## 写盘。只有真的写成功了才 +1 版本号。
static func save_config(cfg: ConfigFile) -> bool:
	var ok := cfg.save(path()) == OK
	if ok:
		config_version += 1
	return ok
