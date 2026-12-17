class_name AudioManager
extends RefCounted
## 全局音频：BGM（菜单曲 + 竞速随机曲）、UI 音效、车辆音效的统一入口。
##
## 静态类而不是 autoload —— 跟 I18n / GameSettings 同一套路：无头门禁用 `-s`
## 脚本跑，autoload 还没注册，静态类任何时候都能解析。
##
## 静态类自己不在场景树里，所以真正的播放器挂在一个懒创建的
## `_AudioRoot` 节点上（挂到 scene tree root 下，PROCESS_MODE_ALWAYS ——
## 暂停菜单里 BGM 和 UI 音效照常响）。
##
## 音频总线：
##   Music —— 两路 AudioStreamPlayer 做交叉淡入淡出（菜单曲 / 竞速曲）
##   SFX   —— 8 个播放器组成的池子（UI 音效、换挡、碰撞）+ 车辆自己持有的
##            引擎 / 轮胎循环播放器（它们跟 session 一起暂停、一起释放）
## 音量由 AudioSettings 控制，apply_volumes() 把百分比写到总线音量上。

const MUSIC_BUS := "Music"
const SFX_BUS := "SFX"
## 车辆音效的两条子总线：都送到 SFX（音效音量会再乘一层），
## 各自再由设置页的「引擎声」「轮胎与碰撞」单独调节。
const ENGINE_BUS := "Engine"
const VEHICLE_BUS := "Vehicle"

const BGM_MENU := "res://assets/music/bgm_menu_synthwave.mp3"
## 竞速曲：开赛随机挑一首，播完再随机挑下一首（不连着放同一首）。
const BGM_RACE := [
	"res://assets/music/bgm_race_dnb.mp3",
	"res://assets/music/bgm_race_electro.mp3",
	"res://assets/music/bgm_race_techno.mp3",
]
const UI_DIR := "res://assets/sounds/ArcadeUI_SFX_FREE_Lite_56/WAV/"
const VEH_DIR := "res://assets/sounds/Vehicles_Engines_SFX_FREE_Lite_34/WAV/"

## 引擎 / 轮胎的循环采样：循环点在 wav.import 里配好（loop_mode=2），
## 直接 load 出来就是无缝循环的。
const ENGINE_LOOP := VEH_DIR + "Engines/idle_loop/idle_loop_01.wav"
const TIRE_SKID_LOOP := VEH_DIR + "Tires_Crashes/tire_skid/tire_skid_01.wav"

## 音效表：名字 → { files: 采样列表（随机挑一个）, db: 基准音量, spread: 音高抖动,
##                    category: "ui" / "vehicle"（对应设置页里的开关）}。
## 相关音效都给了 01/02 两个变体，随机选一个免得连续响一模一样的声音。
const SFX_DEFS := {
	"hover": {
		"files": [UI_DIR + "UI/hover/hover_01.wav", UI_DIR + "UI/hover/hover_02.wav"],
		"db": -12.0, "spread": 0.02, "category": "ui"
	},
	"click": {
		"files": [UI_DIR + "UI/click/click_01.wav", UI_DIR + "UI/click/click_02.wav"],
		"db": -3.0, "spread": 0.02, "category": "ui"
	},
	"confirm": {
		"files": [UI_DIR + "UI/confirm/confirm_01.wav", UI_DIR + "UI/confirm/confirm_02.wav"],
		"db": -3.0, "spread": 0.0, "category": "ui"
	},
	"cancel": {
		"files": [UI_DIR + "UI/cancel/cancel_01.wav", UI_DIR + "UI/cancel/cancel_02.wav"],
		"db": -4.0, "spread": 0.0, "category": "ui"
	},
	"toggle": {
		"files": [UI_DIR + "UI/toggle/toggle_01.wav", UI_DIR + "UI/toggle/toggle_02.wav"],
		"db": -6.0, "spread": 0.02, "category": "ui"
	},
	"error": {
		"files": [UI_DIR + "UI/error/error_01.wav", UI_DIR + "UI/error/error_02.wav"],
		"db": -6.0, "spread": 0.0, "category": "ui"
	},
	"menu_open": {
		"files": [UI_DIR + "UI/menu_open/menu_open_01.wav"],
		"db": -6.0, "spread": 0.0, "category": "ui"
	},
	"menu_close": {
		"files": [UI_DIR + "UI/menu_close/menu_close_01.wav"],
		"db": -6.0, "spread": 0.0, "category": "ui"
	},
	"notify": {
		"files": [UI_DIR + "UI/notify/notify_01.wav"],
		"db": -10.0, "spread": 0.0, "category": "ui"
	},
	"gear_shift": {
		"files": [VEH_DIR + "Engines/gear_shift/gear_shift_01.wav", VEH_DIR + "Engines/gear_shift/gear_shift_02.wav"],
		"db": -10.0, "spread": 0.05, "category": "vehicle"
	},
	"crash": {
		"files": [VEH_DIR + "Tires_Crashes/car_crash/car_crash_01.wav", VEH_DIR + "Tires_Crashes/car_crash/car_crash_02.wav"],
		"db": -4.0, "spread": 0.05, "category": "vehicle"
	},
}

const SFX_POOL_SIZE := 8
## 启动 / 切页后的一小段时间不播 hover 音：焦点一落位就「嗒」一下很吵。
const HOVER_GRACE_MSEC := 450
const MENU_OPEN_HOVER_GRACE_MSEC := 180

static var _root: Node
static var _hooked_tree: SceneTree
static var _boot_msec := 0
static var _hover_mute_until := 0

static var _sfx_players: Array[AudioStreamPlayer] = []
static var _sfx_next := 0
static var _stream_cache: Dictionary = {}

static var _music_players: Array[AudioStreamPlayer] = []
static var _music_active := 0
static var _music_tween: Tween
## "" = 还没开始放过 / "menu" = 菜单曲 / "race" = 竞速随机曲
static var _music_mode := ""
static var _menu_stream: AudioStream
static var _race_streams: Array = []
static var _race_index := -1
## 根节点还没进树时收到的 BGM 请求（主场景 _ready 里就会调 play_menu_music）：
## 先记着，等 _root 进树（tree_entered）再真正开播。
static var _pending_music_stream: AudioStream


## 音频根节点：挂在 scene tree root 下，暂停时也照常处理。
class _AudioRoot extends Node:
	func _init() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS


# ---------------------------------------------------------------- setup

## 入口：建根节点、总线、播放器池，把设置里的音量应用上。
## main.gd 在搭界面之前调一次（这样界面按钮一进树就能被挂上音效）。
static func init() -> void:
	_ensure_root()
	apply_volumes()


static func _ensure_root() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	if _root == null or not is_instance_valid(_root):
		_root = _AudioRoot.new()
		_root.name = "AudioManager"
		# 用 ready 而不是 tree_entered：tree_entered 是父节点先进树、子节点后进树，
		# 那时候播放器还没进树，play() 会失败。ready 时整棵子树都已就位。
		_root.ready.connect(_on_root_ready)
		# 主场景 _ready 的时候 scene tree root 正忙着挂子节点，当场 add_child 会报
		# 「Parent node is busy setting up children」—— 延迟到本帧末尾再挂。
		tree.root.add_child.call_deferred(_root)
		_boot_msec = Time.get_ticks_msec()
		_hover_mute_until = 0
		_ensure_bus(MUSIC_BUS)
		_ensure_bus(SFX_BUS)
		_build_players()
		# 换了一棵场景树（一般只在门禁里重开树时发生）：重新挂上 node_added 并扫描已有按钮
		_hooked_tree = null
	if _hooked_tree != tree:
		_hooked_tree = tree
		if not _hooked_tree.node_added.is_connected(_on_node_added):
			_hooked_tree.node_added.connect(_on_node_added)
		_hook_existing(tree.root)


static func _ensure_bus(bus_name: String) -> int:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx >= 0:
		return idx
	idx = AudioServer.bus_count
	AudioServer.add_bus(idx)
	AudioServer.set_bus_name(idx, bus_name)
	AudioServer.set_bus_send(idx, "Master")
	return idx


## 把 AudioSettings 里的音量写到总线上。改了设置 / 启动时调。
##
## Master 是 Music / SFX 的上一级（二者的 send 都是 Master），主音量在这里生效。
static func apply_volumes() -> void:
	_set_bus_percent(AudioServer.get_bus_index("Master"), AudioSettings.master_percent())
	_set_bus_percent(_ensure_bus(MUSIC_BUS), AudioSettings.music_percent())
	_set_bus_percent(_ensure_bus(SFX_BUS), AudioSettings.sfx_percent())


static func _set_bus_percent(idx: int, pct: int) -> void:
	var lin := clampf(float(pct) / 100.0, 0.0, 1.0)
	AudioServer.set_bus_mute(idx, lin <= 0.0001)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(lin, 0.0001)))


static func _build_players() -> void:
	_music_players.clear()
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.name = "Music%d" % i
		p.bus = MUSIC_BUS
		p.volume_db = -50.0
		_root.add_child(p)
		p.finished.connect(_on_music_finished.bind(p))
		_music_players.append(p)

	_sfx_players.clear()
	for i in SFX_POOL_SIZE:
		var s := AudioStreamPlayer.new()
		s.name = "Sfx%d" % i
		s.bus = SFX_BUS
		_root.add_child(s)
		_sfx_players.append(s)

	_build_music_streams()


static func _build_music_streams() -> void:
	# 导入配置里 mp3 是 loop=true；菜单曲就让它一直循环。
	# 竞速曲要「播完换下一首」，必须把 loop 关掉 —— 所以复制一份改属性，
	# 不动 load 出来的共享资源。
	_menu_stream = null
	var m := _load_stream(BGM_MENU)
	if m is AudioStreamMP3:
		var md := (m as AudioStreamMP3).duplicate() as AudioStreamMP3
		md.loop = true
		_menu_stream = md
	else:
		_menu_stream = m

	_race_streams.clear()
	for path: String in BGM_RACE:
		var st := _load_stream(path)
		if st is AudioStreamMP3:
			var dup := (st as AudioStreamMP3).duplicate() as AudioStreamMP3
			dup.loop = false
			_race_streams.append(dup)
		elif st != null:
			_race_streams.append(st)


static func _load_stream(path: String) -> AudioStream:
	if _stream_cache.has(path):
		return _stream_cache[path] as AudioStream
	var st: AudioStream = null
	if ResourceLoader.exists(path):
		st = load(path) as AudioStream
	_stream_cache[path] = st
	return st


## 车辆音效（引擎 / 轮胎）用的循环采样。给 RaceSession 用。
## 顺手确保根节点 / 总线已经建好（direct session 测试可能没走 main）。
static func engine_stream() -> AudioStream:
	_ensure_root()
	return _load_stream(ENGINE_LOOP)


static func skid_stream() -> AudioStream:
	_ensure_root()
	return _load_stream(TIRE_SKID_LOOP)


## 根节点整棵子树就绪：把之前排队的 BGM 开播。
static func _on_root_ready() -> void:
	var st := _pending_music_stream
	_pending_music_stream = null
	if st != null:
		_start_crossfade(st)


# ---------------------------------------------------------------- BGM

## 切到菜单曲（主菜单 / 退出比赛回菜单时调）。
static func play_menu_music() -> void:
	_ensure_root()
	if _music_mode == "menu":
		return
	_music_mode = "menu"
	_crossfade_to(_menu_stream)


## 切到竞速曲：开赛随机挑一首，播完自动随机换下一首（不连续放同一首）。
## 已经在放竞速曲时不动它（比如重开本局不用重新起歌）。
static func play_race_music() -> void:
	_ensure_root()
	if _music_mode == "race" and _music_playing():
		return
	_music_mode = "race"
	if _race_streams.is_empty():
		return
	_pick_race_stream()
	_crossfade_to(_race_streams[_race_index])


static func _pick_race_stream() -> void:
	var n := _race_streams.size()
	if n <= 0:
		return
	var idx := randi() % n
	if n > 1 and idx == _race_index:
		# 避开刚才那首，从其余 n-1 首里随机挑
		idx = (idx + 1 + randi() % (n - 1)) % n
	_race_index = idx


static func _on_music_finished(player: AudioStreamPlayer) -> void:
	# 只有竞速曲会播完（loop=false）；菜单曲是循环的，finished 不会触发
	if _music_mode != "race" or _music_players.is_empty():
		return
	if player != _music_players[_music_active]:
		return
	_pick_race_stream()
	var p := _music_players[_music_active]
	p.stream = _race_streams[_race_index] as AudioStream
	p.volume_db = 0.0
	p.play()


static func _music_playing() -> bool:
	return not _music_players.is_empty() and _music_players[_music_active].playing


static func _crossfade_to(stream: AudioStream) -> void:
	if stream == null or _music_players.is_empty():
		return
	# 根节点还没进树：Tween / play 都动不了，先存着，进树就绪后 _on_root_ready 补播
	if _root == null or not _root.is_inside_tree():
		_pending_music_stream = stream
		return
	_start_crossfade(stream)


static func _start_crossfade(stream: AudioStream) -> void:
	var old := _music_players[_music_active]
	var next_idx := 1 - _music_active
	var next := _music_players[next_idx]
	_music_active = next_idx
	if _music_tween != null and _music_tween.is_valid():
		_music_tween.kill()
	next.stream = stream
	next.volume_db = -50.0
	next.play()
	_music_tween = _root.create_tween()
	_music_tween.set_parallel(true)
	_music_tween.tween_property(next, "volume_db", 0.0, 0.7)
	if old.playing:
		_music_tween.tween_property(old, "volume_db", -50.0, 0.5)
		_music_tween.tween_callback(old.stop).set_delay(0.55)


# ---------------------------------------------------------------- SFX

## 播一个 UI / 音效池里的声音（名字见 SFX_DEFS）。
static func play_sfx(sfx_name: String) -> void:
	if sfx_name == "hover":
		var now := Time.get_ticks_msec()
		if now < _hover_mute_until or now - _boot_msec < HOVER_GRACE_MSEC:
			return
	_play(sfx_name, 0.0)


## 切页 / 开面板：放菜单开关音，并暂时压掉紧跟着的 hover 音。
static func play_menu_open() -> void:
	_play("menu_open", 0.0)
	_hover_mute_until = Time.get_ticks_msec() + MENU_OPEN_HOVER_GRACE_MSEC


static func _play(sfx_name: String, extra_db: float) -> void:
	_ensure_root()
	if _root == null or not _root.is_inside_tree() or _sfx_players.is_empty():
		return
	var def: Dictionary = SFX_DEFS.get(sfx_name, {})
	if def.is_empty():
		return
	match str(def.get("category", "")):
		"ui":
			if not AudioSettings.ui_enabled():
				return
		"vehicle":
			if not AudioSettings.vehicle_enabled():
				return
	var files: Array = def["files"]
	var stream := _load_stream(str(files[randi() % files.size()]))
	if stream == null:
		return
	var player := _sfx_players[_sfx_next]
	_sfx_next = (_sfx_next + 1) % _sfx_players.size()
	var spread := float(def.get("spread", 0.0))
	player.stream = stream
	player.volume_db = float(def.get("db", 0.0)) + extra_db
	player.pitch_scale = 1.0 + (randf_range(-spread, spread) if spread > 0.0 else 0.0)
	player.play()


# ---------------------------------------------------------------- 车辆音效

static func play_gear_shift() -> void:
	_play("gear_shift", 0.0)


## 撞车：strength 0..1（按接触冲量算，见 RaceSession._on_body_entered）。
## 越狠越响：轻蹭 -16 dB 左右，重撞接近 0 dB。
static func play_crash(strength: float) -> void:
	var s := clampf(strength, 0.0, 1.0)
	_play("crash", lerpf(-12.0, 2.0, s))


# ---------------------------------------------------------------- UI 自动挂音效

## 新节点进树：凡是 BaseButton 都自动挂上音效（MenuItem / Button 子类）。
## 这样各页面不用逐个按钮去接。
static func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		_hook_button(node as BaseButton)


static func _hook_existing(node: Node) -> void:
	if node is BaseButton:
		_hook_button(node as BaseButton)
	for c in node.get_children():
		_hook_existing(c)


static func _hook_button(btn: BaseButton) -> void:
	if btn.has_meta("_sfx_hooked"):
		return
	btn.set_meta("_sfx_hooked", true)
	if btn is MenuItem:
		# MenuItem 鼠标移上去会自己抢焦点（见 _on_mouse_entered），
		# 所以 hover 音挂 focus_entered 就够，不用再挂 mouse_entered（会响两遍）。
		btn.focus_entered.connect(func():
			if not btn.disabled:
				play_sfx("hover"))
		btn.pressed.connect(func(): _play_menu_item(btn as MenuItem))
	else:
		btn.mouse_entered.connect(func():
			if not btn.disabled:
				play_sfx("hover"))
		btn.pressed.connect(func():
			if btn.toggle_mode:
				play_sfx("toggle")
			else:
				play_sfx("click"))


static func _play_menu_item(item: MenuItem) -> void:
	match item.variant:
		MenuItem.Variant.CONFIRM:
			play_sfx("confirm")
		MenuItem.Variant.CANCEL:
			play_sfx("cancel")
		_:
			play_sfx("click")


# ---------------------------------------------------------------- 测试 / 调试

static func music_mode() -> String:
	return _music_mode


static func current_race_index() -> int:
	return _race_index


static func race_track_count() -> int:
	return _race_streams.size()


static func is_music_playing() -> bool:
	return _music_playing()


static func _reset_for_test() -> void:
	# 只给门禁用：清掉记忆状态（不拆根节点，避免影响正在听的播放器）
	_music_mode = ""
	_race_index = -1
