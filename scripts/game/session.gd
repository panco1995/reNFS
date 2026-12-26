class_name RaceSession
extends Node3D
## One playable driving session: environment, map collision, GEVP vehicle,
## chase camera, input handling and reset logic.

signal toast(text: String)
## 起步倒计时结束、驾驶输入解锁（开赛）。门禁 / HUD / 音效可以等它。
signal race_started
## 进出拍照模式（相机脱离车自由飞行）。外部据此收起 HUD、换上操作提示。
signal photo_mode_changed(on: bool)
## 整个 HUD 藏起来 / 放出来（拍照模式里要一张干净画面时用）。
signal hud_visibility_changed(hidden: bool)

const ROAD_GROUP := "Road"
## The scenery (everything that is not the road of the race route) gets its
## own group, so the tyres know they left the road: GEVP reads the surface
## parameters from the first group of the body they touch.
const SCENERY_GROUP := "Grass"
const GROUND_RAY_UP := 60.0
const GROUND_RAY_DOWN := 180.0
## Measured wheel-arch clearances (see tools/measure_arch_gaps.mjs). Each entry
## is { front: <m>, rear: <m> }: how far the tyre top may rise inside the arch
## before it would poke through the fender.
const ARCH_GAPS_FILE := "res://generated/arch_gaps.json"
## 起步倒计时（起点门架上的倒计时灯，见 start_lights.gd）：进入赛道 DELAY 秒后亮
## 第一盏红灯，每 STEP 秒再亮一盏；最后一盏亮完再停 HOLD 秒 → 全灭 + 闪绿 GO，解锁
## 驱动输入。atoll 是 5 盏：0.5 + 4 × 0.8 + 0.8 = 4.5 s 锁输入，绿灯再亮 1.2 s。
const COUNTDOWN_DELAY := 0.5
const COUNTDOWN_STEP := 0.8
const COUNTDOWN_HOLD := 0.8
const COUNTDOWN_GO := 1.2
## HDRI 天空的漂移 shader（见 sky_drift.gdshader）：全景图 + 云层缓慢位移。
const SKY_DRIFT_SHADER := "res://scripts/game/sky_drift.gdshader"
## 跟随车的反射探针（见 _build_car_probe）：车漆清漆 / 镀铬 / 玻璃反射的不只是
## 天空，还有车周围的路面、护栏、建筑 —— 没有它的时候纯色漆只有天光渐变 + 一个
## 太阳硬高光，像塑料。盒子罩住车周围（米）；更新走 UPDATE_ONCE，每走
## PROBE_REFRESH_DIST 米或开动后每隔 PROBE_REFRESH_INTERVAL 秒挪到车上重拍一次，
## 不每帧拍（6 面立方体图）。
const PROBE_SIZE := Vector3(16.0, 10.0, 18.0)
const PROBE_HEIGHT := 0.9
const PROBE_ORIGIN_OFFSET := Vector3(0.0, 0.4, 0.0)
const PROBE_BLEND := 3.0
const PROBE_REFRESH_DIST := 24.0
const PROBE_REFRESH_INTERVAL := 1.2

var map_id := ""
var car_id := ""
## 本局用的天气 id（CarSpecs.WEATHERS 的键，已收束成这张地图真有的那一档）
var weather_id := ""
var track: Dictionary = {}
## 合并后的环境参数（地图字段 ← 天气覆盖，见 CarSpecs.weather_env）
var env_cfg: Dictionary = {}
## 合并后的水面参数覆盖（地图 water ← 天气 water，见 CarSpecs.weather_water）
var water_cfg: Dictionary = {}
## 本局实际雨强（0..1）：天气定下来后按 CarSpecs.roll_rain 掷一次骰子得到，0 = 这局不下雨。
## 雨丝遮罩 / 湿路面 / 水面雨点涟漪 / 轮后水雾全看它（不直接读 env_cfg["rain"]）。
var rain := 0.0
## 掷骰覆盖：< 0 用随机骰子；>= 0 固定用这个骰子值（门禁 / 截图脚本要可复现的结果时设它）。
var rain_roll := -1.0
var spec: Dictionary = {}

var vehicle: Vehicle
var camera: CameraRig
## 车灯系统：按 GLB 零件树里的灯组节点做发光材质 + 前照灯 SpotLight（见 car_lights.gd）。
var lights: CarLights
## 车内动态件（方向盘转动 / 仪表指针 / 驾驶位眼点），见 car_interior.gd。
var interior: CarInterior
## 车门开关（独立门板绕铰链转，F40 才有），见 car_doors.gd。
var doors: CarDoors
## 车辆视觉特效（0 物理改动、只读物理状态）：胎痕 / 胎烟 + 扬尘 + 水雾 / 尾气 + 回火 / 撞墙火花。
## 见 skid_marks.gd / wheel_fx.gd / exhaust_fx.gd / impact_fx.gd。
var skid_marks: SkidMarks
var wheel_fx: WheelFx
var exhaust_fx: ExhaustFx
var impact_fx: ImpactFx
var bird_flock: BirdFlock
var map_body: StaticBody3D
var spawn_point := Vector3.ZERO
var spawn_normal := Vector3.UP
var spawn_yaw := 0.0
var spawn_transform := Transform3D.IDENTITY
var is_active := false
## 起步倒计时灯：起点门架上的 `Sign_StartLight_01..05`（按节点名找，见 start_lights.gd）。
## 没有灯的地图 lamp_count() 是 0。
var start_lights: StartLights
## 水面平面反射（镜像相机 → SubViewport，见 water_reflection.gd）。没有水面的地图是 null。
var water_reflection: WaterReflection
## 开赛中（倒计时结束才置 true）。手动构造的 session（bench / probe / test_suspension
## 直接 RaceSession.new() + _build_vehicle()，不走 build()）默认 true —— 行为不变。
var racing := true
## 倒计时走完没有（一局只倒计时一次；reset_car 不重开）。
var _countdown_done := false
var _countdown_t := 0.0
## 倒计时按几盏灯排（= 模型实际灯数；没灯的地图按 5 盏的名义时长走完解锁）。
var _countdown_total := 5
var _countdown_lit := 0
## GO 绿灯 / HUD 「GO」还剩多久。
var _go_t := 0.0
## HUD 显示的倒计时文字：数字 / "GO" / ""。
var _countdown_text := ""
## 拍照模式：相机脱离车自由飞行（见 CameraRig 的拍照模式说明）。
var photo_mode := false
## 整个 HUD 藏起来了（拍照模式里要一张干净画面）。
var hud_hidden := false

var max_steer_rad := 0.6

## 车掉出世界（低于出生点 45 m）时置位：只用来避免每帧重复弹提示。
## 不再触发任何自动复位 —— 复位一律由玩家按 R 或暂停菜单触发。
var _out_of_world := false

# camera state
var body_mi: Node3D
## 驾驶员角色（挂在 body_mi 下，变换单位）。车内视角只藏它的头盔，见 _apply_body_visibility。
var driver: Node3D
## 手跟方向盘的两骨 IK（CarDriverHands）。方向盘一转，握着轮缘的手跟着走。
## 必须在方向盘第一次转动之前建表（它要记下转角 0 的轮圈姿态当基准）。
var driver_hands: CarDriverHands
var wheel_meshes: Array[Node3D] = []
var _shake_cd := 0.0

# --- vehicle audio state
## 引擎 / 轮胎打滑的循环播放器。挂在 session 下面（PROCESS_MODE_PAUSABLE）：
## 暂停时跟着一起停，session 释放时跟着一起没。
var _engine_player: AudioStreamPlayer
var _skid_player: AudioStreamPlayer
## 上一帧的挡位：变了就播一声换挡
var _last_gear := 0
## 引擎声开关（AudioSettings.engine_enabled() 的缓存，不在每帧读盘）
var _engine_on := true
## 轮胎 / 碰撞等车辆音效开关（AudioSettings.vehicle_enabled() 的缓存）
var _vehicle_on := true
var _engine_vol := 0.0
## 赛道的太阳（方向光）。留着引用：玩家在设置里改「柔和阴影」时，
## 要能改它的半影半径。
var _sun: DirectionalLight3D = null
## 跟随车的反射探针（见 _build_car_probe）与上次拍照时的车位置 / 计时。
var car_probe: ReflectionProbe
var _probe_anchor := Vector3.INF
var _probe_timer := 0.0
var _skid_level := 0.0
## 撞车音效的冷却（跟镜头抖动分开：轻蹭不抖镜头，但也要有声音）
var _crash_cd := 0.0

func build(p_track_id: String, p_car_id: String, p_weather_id: String = "") -> bool:
	map_id = p_track_id
	car_id = p_car_id
	# 空 / 未知（含选了别的地图没有的档）→ 地图默认天气（Tracks[<id>]["weather"]）
	weather_id = CarSpecs.resolve_weather(map_id, p_weather_id)
	track = CarSpecs.TRACKS[map_id]
	env_cfg = CarSpecs.weather_env(map_id, weather_id)
	water_cfg = CarSpecs.weather_water(map_id, weather_id)
	# 每档天气都有下雨概率：这一局下不下雨由一次骰子决定（rain_roll >= 0 = 固定骰子）
	rain = CarSpecs.roll_rain(weather_id, rain_roll if rain_roll >= 0.0 else randf())
	spec = CarSpecs.CARS[car_id]

	_build_environment()

	# 模型地图（assets/maps/<id>/）直接加载 Blender 导出的 .glb，几何 / 材质 / 碰撞都在模型里。
	if not MapAsset.has_model(map_id):
		push_error("RaceSession: no model map for %s" % map_id)
		return false
	if not _build_map_from_model(map_id):
		push_error("RaceSession: failed to build map model %s" % map_id)
		return false

	# Let the physics server register the new concave body before probing the ground.
	await get_tree().physics_frame
	await get_tree().physics_frame
	_find_ground()

	if not _build_vehicle():
		return false

	_build_camera()
	_build_audio()
	_build_birds()
	_begin_countdown()
	is_active = true
	return true

# ---------------------------------------------------------------- environment

func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.background_energy_multiplier = 1.0

	# 天空：地图配了 HDRI 就用全景天空（反射 / 环境光的唯一来源，车漆 / 玻璃 /
	# 水面 / 金属都靠它）；没有就退回程序化渐变。HDRI 走 sky_drift.gdshader（同一张
	# 全景图 + 云层缓慢漂移，替代静态的 PanoramaSkyMaterial；贴图 / shader 缺失时退回
	# PanoramaSkyMaterial）。
	# `sky_rotation` 是贴图相对世界的旋转（度）：把贴图里的太阳转到与 `sun_rot`
	# 同一个方向，否则影子方向和画面里的太阳圆盘会错位（见 docs/solved.md）。
	# 天气通过 env_cfg 覆盖这组字段（见 CarSpecs.WEATHERS）。
	var sky := Sky.new()
	var sky_mat: Material
	var hdri_path := String(env_cfg.get("sky_hdri", ""))
	if not hdri_path.is_empty() and ResourceLoader.exists(hdri_path):
		var pano_tex := load(hdri_path) as Texture2D
		var drift_shader := load(SKY_DRIFT_SHADER) as Shader
		if pano_tex != null and drift_shader != null:
			var drift := ShaderMaterial.new()
			drift.shader = drift_shader
			drift.set_shader_parameter("panorama", pano_tex)
			drift.set_shader_parameter("energy", float(env_cfg.get("sky_energy", 1.0)))
			sky_mat = drift
			# TIME 驱动的 sky shader 每帧都会让辐射图变脏；改用增量更新（分帧刷新），
			# 云飘得很慢，反射图晚几帧跟上完全看不出来，别白花每帧 6 遍天空渲染。
			sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
		else:
			var pano := PanoramaSkyMaterial.new()
			pano.panorama = pano_tex
			pano.energy_multiplier = float(env_cfg.get("sky_energy", 1.0))
			sky_mat = pano
		var rot: Vector3 = env_cfg.get("sky_rotation", Vector3.ZERO)
		env.sky_rotation = Vector3(deg_to_rad(rot.x), deg_to_rad(rot.y), deg_to_rad(rot.z))
	else:
		var grad := ProceduralSkyMaterial.new()
		grad.sky_top_color = env_cfg.get("sky_top", Color(0.10, 0.35, 0.71))
		grad.sky_horizon_color = env_cfg.get("sky_horizon", Color(0.64, 0.81, 0.93))
		grad.sky_curve = 0.12
		grad.ground_horizon_color = env_cfg.get("ground_horizon", Color(0.52, 0.78, 0.86))
		grad.ground_bottom_color = env_cfg.get("ground_bottom", Color(0.04, 0.20, 0.32))
		grad.ground_curve = 0.06
		grad.sun_angle_max = 10.0
		grad.sun_curve = 0.1
		sky_mat = grad
	sky.sky_material = sky_mat
	# 256 而不是 128：天空是车漆清漆、玻璃、镀铬件唯一的反射源，反射图
	# 越糊，车越像塑料。
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	env.sky = sky

	# 环境光：默认取自天空辐射（白天 HDRI / 渐变天空都靠它）；天气档给了 `ambient_color`
	# 就切到纯色补光（color × `ambient`）—— 夜空在线性空间几乎为零，靠 SKY 环境光
	# 照不亮楼影 / 背光面（见 CarSpecs.WEATHERS 的 night）。
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	var amb_col = env_cfg.get("ambient_color", null)
	if amb_col is Color:
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = amb_col
	env.ambient_light_energy = float(env_cfg.get("ambient", 1.0))
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = float(env_cfg.get("exposure", 1.0))
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.1
	var fog_density: float = float(env_cfg.get("fog_density", 0.0))
	if fog_density > 0.0:
		env.fog_enabled = true
		env.fog_light_color = env_cfg.get("fog_color", Color(0.72, 0.85, 0.93))
		env.fog_density = fog_density
		env.fog_sky_affect = 0.1

	# --- 辉光
	#
	# 阈值 0.95 = ACES 色调映射**之前**的 HDR 值。亮沥青（约 0.8）和雪地
	# （约 0.9）都在阈值附近或以下，不会被整片带亮；真正过曝的才会发光：
	# 太阳圆盘（1.0）、镜面高光、以后加的车灯。
	#
	# levels 收得很紧是关键。Godot 默认是 0 / 0.8 / 0.4 / 0.1 —— 第 2、3 级
	# 是大范围模糊，只要路面有一个像素过阈，整条路就糊成一片白（实测雪地
	# 赛道整车被冲淡）。改成 1 / 0.5 / 0.15 之后光晕只贴着亮像素本身，
	# 雪地赛道的画面与不开辉光几乎无差别。
	#
	# bloom 保持 0：bloom 会给低于阈值的暗部也加一层泛光，整幅画面发灰。
	#
	# 开关只听设置里的辉光项（RenderSettings；默认关，菜单里可开）。
	# 阈值：`glow_threshold`（缺省 0.95；tokyo 夜色档 1.10 —— 打开辉光时亮窗芯 / 霓虹
	# 起小光晕，大面积白灯条压在阈值下）。
	# 要按赛道微调就在 car_specs 的该赛道里加 "glow" 字段（不给就用默认值）。
	env.glow_enabled = RenderSettings.glow_enabled()
	env.glow_intensity = float(env_cfg.get("glow", 1.5))
	env.glow_strength = 1.5
	env.glow_bloom = 0.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.glow_hdr_threshold = float(env_cfg.get("glow_threshold", 0.95))
	env.glow_hdr_scale = 2.0
	env.glow_hdr_luminance_cap = 12.0
	env.glow_normalized = false
	var glow_levels := [1.0, 0.5, 0.15, 0.0, 0.0, 0.0, 0.0]
	for i in 7:
		env.set("glow_levels/" + str(i + 1), glow_levels[i])

	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = env_cfg.get("sun_rot", Vector3(-48.0, -32.0, 0.0))
	sun.light_color = env_cfg.get("sun_color", Color(1.0, 0.97, 0.90))
	sun.light_energy = float(env_cfg.get("sun_energy", 1.2))
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 140.0
	sun.directional_shadow_split_1 = 0.22
	sun.directional_shadow_blend_splits = true
	sun.shadow_bias = 0.08
	sun.shadow_normal_bias = 1.6
	# 半影：低模场景里硬边阴影很假（车底的影子像刀切出来的）。
	# light_angular_distance 是太阳的角直径 —— 0 就是硬边。
	sun.light_angular_distance = 0.7 if RenderSettings.soft_shadow_enabled() else 0.0
	add_child(sun)
	_sun = sun

	# 画质项：屏幕空间反射 / 环境光遮蔽 / 抗锯齿（都在设置里，默认开）。
	_apply_quality(env)
	# 雨天：屏幕空间雨丝遮罩（本局掷骰掷中了才建，即 rain > 0；没下雨不建节点）
	if rain > 0.0:
		_build_rain_overlay(rain)
	var vp := get_viewport()
	if vp != null:
		vp.msaa_3d = RenderSettings.msaa_level()


## 海鸥群（见 bird_flock.gd）：按地图配置 `TRACKS[<id>]["birds"]` 在路线两侧上空建几群
## （程序化低模 + 单 MultiMesh）。没配这一节的地图不建节点；配置有缺 / 路线采样不足
## 时 setup 返回 false 也不建（不影响其他系统）。
func _build_birds() -> void:
	var birds_cfg: Dictionary = track.get("birds", {}) as Dictionary
	if birds_cfg.is_empty():
		return
	var flock := BirdFlock.new()
	flock.name = "BirdFlockRoot"
	add_child(flock)
	if not flock.setup(map_id, env_cfg, birds_cfg):
		bird_flock = null
		remove_child(flock)
		flock.free()
		return
	bird_flock = flock


## 雨天屏幕空间雨丝遮罩（见 rain_overlay.gd / rain_screen.gdshader）：
## 强度 = 本局掷骰得到的实际雨强 `rain`（0..1，掷中时 = 天气表 `WEATHERS[<id>]["rain"]`），
## 节点名固定 `RainOverlay`（test_model_map 按名字查）。这局没下雨就不建节点。
func _build_rain_overlay(intensity: float) -> void:
	var rain_fx := RainOverlay.new()
	rain_fx.name = "RainOverlay"
	rain_fx.setup(intensity)
	add_child(rain_fx)


## 把画质设置写进环境。
##
## 反射（SSR）与遮蔽（SSAO）是**整个场景**的画质项，不是车的特效：
## SSR 让车漆清漆、玻璃、镀铬映出路面和景物；SSAO 给轮拱、车底、部件
## 之间的接触处补上遮蔽阴影。参数是 Godot 默认值附近的一组实测值。
func _apply_quality(env: Environment) -> void:
	env.ssr_enabled = RenderSettings.ssr_enabled()
	if env.ssr_enabled:
		env.ssr_max_steps = 64
		env.ssr_fade_in = 0.15
		env.ssr_fade_out = 2.0
		env.ssr_depth_tolerance = 2.0
	env.ssao_enabled = RenderSettings.ssao_enabled()
	if env.ssao_enabled:
		# 半径 / 强度按天气档（`ssao_radius` / `ssao_intensity`，缺省 1.2 / 2.0 是车体
		# 接触阴影的尺度）：tokyo 夜色档把半径放到 2.4 m 才盖得住楼体转角 / 雨棚下的遮蔽
		env.ssao_radius = float(env_cfg.get("ssao_radius", 1.2))
		env.ssao_intensity = float(env_cfg.get("ssao_intensity", 2.0))
		env.ssao_power = 1.5
		env.ssao_detail = 0.5
		env.ssao_horizon = 0.06
		env.ssao_sharpness = 0.98
		env.ssao_light_affect = 0.2
	# --- 体积雾（设置里默认开、可关；参数按天气表）
	#
	# 跟普通深度雾（fog_*，只染远处的颜色）不同：体积雾是屏幕空间里的散射，
	# 车灯 / 太阳光柱 / 景点雾团有真实的光束与前后遮挡。密度整体压得很低，
	# 白天几乎是「薄薄一层水汽」，只有清晨 / 日落 / 夜晚的车灯光柱明显。
	# 参数全部来自 env_cfg 的 vfog_*（缺省用下面的默认值），关掉时 Godot 不跑这一步。
	env.volumetric_fog_enabled = RenderSettings.volumetric_fog_enabled()
	if env.volumetric_fog_enabled:
		env.volumetric_fog_density = float(env_cfg.get("vfog_density", 0.006))
		env.volumetric_fog_albedo = env_cfg.get("vfog_albedo", Color(0.86, 0.92, 0.98))
		env.volumetric_fog_emission = Color(0.0, 0.0, 0.0)
		env.volumetric_fog_emission_energy = 0.0
		env.volumetric_fog_anisotropy = float(env_cfg.get("vfog_anisotropy", 0.55))
		env.volumetric_fog_length = float(env_cfg.get("vfog_length", 110.0))
		env.volumetric_fog_detail_spread = 1.5
		env.volumetric_fog_ambient_inject = float(env_cfg.get("vfog_ambient", 0.35))
		env.volumetric_fog_gi_inject = 0.0
		env.volumetric_fog_sky_affect = 0.0
		env.volumetric_fog_temporal_reprojection_enabled = true
		env.volumetric_fog_temporal_reprojection_amount = 0.9


## 把画面设置应用到已经建好的环境（暂停菜单里改了辉光 / 反射 / 遮蔽时调）。
##
## 必须立刻生效：菜单上写着「关」、画面里还有辉光，玩家会以为这个开关没用。
func apply_render_settings() -> void:
	var we := get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we == null or we.environment == null:
		return
	we.environment.glow_enabled = RenderSettings.glow_enabled()
	_apply_quality(we.environment)
	if _sun != null:
		_sun.light_angular_distance = 0.7 if RenderSettings.soft_shadow_enabled() else 0.0
	var vp := get_viewport()
	if vp != null:
		vp.msaa_3d = RenderSettings.msaa_level()

# ---------------------------------------------------------------- map

## 模型地图：整张地图是一个 .glb（见 MapAsset），Blender 建好后原样搬进游戏。
##
## 几何、材质、顶点色都在模型里，这里只做两件事：
##   1) 把模型里隐藏的 COL_* 网格变成碰撞体 —— COL_Road 进 Road 组（轮胎按 body 的
##      组决定抓地力，见 GEVP wheel.gd 的 get_groups()[0]），COL_Shoulder /
##      COL_Barrier / COL_Terrain 进 Grass 组；COL_* 自己不再渲染。
##   2) 通用标记门（起终点 + 检查点）读 route.json（MapAsset.gate_specs）—— 门架
##      只是模型里的装饰几何，过线判定靠这里的 Area3D；换地图只要 route.json 有
##      start + checkpoints 就能复用。
##
## COL_* 的名字和 extras.collision 是 source/maps/<id>/scripts/track.py 与
## terrain.py 出的约定；少一个就会掉进虚空，所以这里一个也找不到直接判失败。
func _build_map_from_model(map_id: String) -> bool:
	var path := MapAsset.model_path(map_id)
	var packed: PackedScene = null
	if ResourceLoader.exists(path):
		# CACHE_MODE_IGNORE：每局自己解析一份模型资源。glb 的 Mesh 在实例间共享，走资源缓存的话
		# 上一局 apply 换过的材质（水 / 植被 / 地形是 ShaderMaterial，路面是湿过的
		# StandardMaterial3D）会留在缓存场景里，下一局重开 / 换天气时 apply 会跳过它们、
		# 或把湿化再乘一遍。glb 没有内嵌贴图，重新加载约 70 ms，比材质残留的代价低。
		packed = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if packed == null:
		push_error("RaceSession: cannot load map model %s" % path)
		return false
	var model := packed.instantiate()
	model.name = "MapModel"
	add_child(model)
	# 纯色材质 → 贴图 PBR 材质（按材质名换，见 map_materials.gd）。
	# water_cfg 是合并后的水面参数覆盖（地图 water ← 天气 water，材质名 → WATER 表的键 → 新值）；
	# 第三个参数是本局实际雨强 `rain`（0..1）：> 0 时湿化路面 / 路缘 / 混凝土（MapMaterials.WET）
	# 并把水面 rain_ripple 设成这个强度。
	# 第四个参数是窗户材质的天气发光系数（env_cfg 的 `window_glow`：夜 1.0 / 白天 0），
	# 决定程序化窗户是室内灯还是只剩玻璃反光。
	# 换天空 / 换天气只改 car_specs.gd 的 TRACKS / WEATHERS 条目，不动 MapMaterials 默认表。
	MapMaterials.apply(model, water_cfg, rain, float(env_cfg.get("window_glow", 1.0)))
	# 水面平面反射：镜像相机渲染到 SubViewport，water.gdshader 采它当反射色
	var wmats := MapMaterials.water_materials(model)
	if not wmats.is_empty():
		water_reflection = WaterReflection.new()
		water_reflection.name = "WaterReflection"
		add_child(water_reflection)
		if not water_reflection.setup(wmats):
			water_reflection = null
	# 起步倒计时灯：起点门架上的 Sign_StartLight_01..05（按名找，找不到就 0 盏）
	start_lights = StartLights.build(model)

	var road_body := StaticBody3D.new()
	road_body.name = "RoadBody"
	road_body.collision_layer = 1
	road_body.collision_mask = 0
	road_body.add_to_group(ROAD_GROUP)
	add_child(road_body)
	map_body = road_body

	var ground_body := StaticBody3D.new()
	ground_body.name = "MapGroundBody"
	ground_body.collision_layer = 1
	ground_body.collision_mask = 0
	ground_body.add_to_group(SCENERY_GROUP)
	add_child(ground_body)

	var shapes := 0
	for node in _mesh_instances(model):
		var mi := node as MeshInstance3D
		var nm := String(mi.name)
		if not nm.begins_with("COL_"):
			continue
		mi.visible = false
		var mesh: Mesh = mi.mesh
		if mesh == null:
			continue
		var shape: ConcavePolygonShape3D = mesh.create_trimesh_shape()
		if shape == null:
			continue
		shape.backface_collision = true
		var col := CollisionShape3D.new()
		col.name = nm
		col.shape = shape
		col.transform = mi.global_transform
		if nm == "COL_Road":
			road_body.add_child(col)
		else:
			ground_body.add_child(col)
		shapes += 1
	if shapes == 0:
		push_error("RaceSession: %s has no COL_* collision meshes" % path)
		return false
	_build_gates(MapAsset.gate_specs(map_id))
	return true


## 模型里所有 MeshInstance3D（glb 导出的节点是平铺的，但这里按树递归，层级变了也不怕）。
static func _mesh_instances(node: Node) -> Array:
	var out: Array = []
	if node is MeshInstance3D:
		out.append(node)
	for c in node.get_children():
		out.append_array(_mesh_instances(c))
	return out


## 本局地图的通用标记门（起终点 + 检查点），供游戏逻辑（过线 / 圈数 / 计时）读取。
## 起终点是第 0 道门（kind="start"），检查点 1..N 依次排在后面。
func gate_specs() -> Array:
	return MapAsset.gate_specs(map_id)


## 把 route.json 里的通用标记门（起终点 + 检查点）摆成 Area3D。
##
## `specs` 是 MapAsset.gate_specs 的返回：{ kind, index, s, position, forward, yaw }。
## 起终点门叫 `StartFinish`（kind="start"，index 0），检查点叫 `CheckpointNN`；
## 位置 / 朝向 / 里程写在 meta（gate_kind / gate_index / gate_s / gate_forward）里，
## 游戏逻辑从这里读，不依赖模型里门架的造型。
func _build_gates(specs: Array) -> void:
	var gates := Node3D.new()
	gates.name = "Gates"
	add_child(gates)
	for g in specs:
		var kind := String(g.get("kind", "checkpoint"))
		var index := int(g.get("index", 0))
		var area := Area3D.new()
		area.name = "StartFinish" if kind == "start" else "Checkpoint%02d" % index
		# The car is on collision layer 2 — without this the gate would never
		# notice it.
		area.collision_mask = 2
		var shape := BoxShape3D.new()
		shape.size = Vector3(28.0, 10.0, 4.0)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		area.add_child(cs)
		var pos: Vector3 = g.get("position", Vector3.ZERO)
		var fwd: Vector3 = g.get("forward", Vector3.FORWARD)
		area.position = pos + Vector3(0.0, 3.0, 0.0)
		area.rotation.y = float(g.get("yaw", atan2(-fwd.x, -fwd.z)))
		area.set_meta("gate_kind", kind)
		area.set_meta("gate_index", index)
		area.set_meta("gate_s", float(g.get("s", 0.0)))
		area.set_meta("gate_forward", fwd)
		gates.add_child(area)

func _find_ground() -> void:
	var st := MapAsset.start(map_id)
	spawn_point = st.get("point", Vector3.ZERO)
	spawn_yaw = float(st.get("yaw", 0.0))
	var space := get_world_3d().direct_space_state
	if space != null:
		var from := spawn_point + Vector3(0.0, GROUND_RAY_UP, 0.0)
		var to := spawn_point - Vector3(0.0, GROUND_RAY_DOWN, 0.0)
		var query := PhysicsRayQueryParameters3D.create(from, to)
		query.collision_mask = 1
		var hit: Dictionary = space.intersect_ray(query)
		if not hit.is_empty():
			spawn_point = hit.position
			var n: Vector3 = hit.normal
			if n.y > 0.5:
				spawn_normal = n.normalized()

## Wheel-arch clearance for this car, as measured by tools/measure_arch_gaps.mjs.
## Returns { front: <m>, rear: <m> }; zeros when the measurements are missing,
## which leaves the tyre squash limit switched off.
func _load_arch_gaps() -> Dictionary:
	if not FileAccess.file_exists(ARCH_GAPS_FILE):
		push_warning("RaceSession: %s missing, tyre arch limit disabled (run: make gaps)" % ARCH_GAPS_FILE)
		return {}
	var f := FileAccess.open(ARCH_GAPS_FILE, FileAccess.READ)
	if f == null:
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	var entry = parsed.get(car_id, {})
	if typeof(entry) != TYPE_DICTIONARY:
		return {}
	return {"front": float(entry.get("front", 0.0)), "rear": float(entry.get("rear", 0.0))}

# ---------------------------------------------------------------- vehicle

func _build_vehicle() -> bool:
	## 车模：source/vehicles 建模导出的 GLB 场景（保留完整零件树），加载后按
	## PaintSettings 的当前方案给 Paint_ 材质上色。
	var car: Dictionary = CarModel.build(str(spec.glb), car_id)
	if car.is_empty():
		push_error("RaceSession: failed to load car %s" % car_id)
		return false
	CarModel.apply_paint(car, PaintSettings.build_params(car_id))

	vehicle = Vehicle.new()
	vehicle.name = "PlayerCar"

	# --- Vehicle tuning
	vehicle.vehicle_mass = float(spec.mass)
	vehicle.front_weight_distribution = float(spec.front_weight)
	vehicle.center_of_gravity_height_offset = float(spec.cog_offset)
	vehicle.inertia_multiplier = float(spec.inertia_mult)
	vehicle.max_torque = float(spec.max_torque)
	vehicle.max_rpm = float(spec.max_rpm)
	vehicle.idle_rpm = float(spec.idle_rpm)
	vehicle.clutch_out_rpm = float(spec.clutch_out_rpm)
	vehicle.gear_ratios.assign(spec.gears)
	vehicle.final_drive = float(spec.final_drive)
	vehicle.reverse_ratio = float(spec.reverse_ratio)
	vehicle.shift_time = float(spec.shift_time)
	vehicle.automatic_transmission = true
	vehicle.front_torque_split = float(spec.front_split)
	vehicle.coefficient_of_drag = float(spec.drag)
	vehicle.frontal_area = float(spec.frontal_area)
	max_steer_rad = deg_to_rad(float(spec.max_steer_deg))
	vehicle.max_steering_angle = max_steer_rad
	vehicle.steering_speed = float(spec.steering_speed)
	vehicle.countersteer_speed = float(spec.countersteer_speed)
	vehicle.steering_speed_decay = float(spec.steer_decay)
	vehicle.countersteer_assist = float(spec.countersteer_assist)
	vehicle.steering_exponent = float(spec.steer_exponent)
	vehicle.front_spring_length = float(spec.front_spring)
	vehicle.rear_spring_length = float(spec.rear_spring)
	vehicle.front_damping_ratio = float(spec.front_damping)
	vehicle.rear_damping_ratio = float(spec.rear_damping)
	vehicle.front_resting_ratio = float(spec.front_rest)
	vehicle.rear_resting_ratio = float(spec.rear_rest)
	vehicle.front_arb_ratio = float(spec.front_arb)
	vehicle.rear_arb_ratio = float(spec.rear_arb)
	vehicle.contact_patch = float(spec.contact_patch)
	vehicle.braking_grip_multiplier = float(spec.braking_grip_mult)
	vehicle.brake_decel = float(spec.get("brake_decel", 13.0))
	vehicle.traction_control_max_slip = float(spec.traction_control)
	vehicle.wheel_to_body_torque_multiplier = float(spec.wheel_to_body_torque)
	vehicle.tire_stiffnesses = spec.stiffness
	vehicle.coefficient_of_friction = spec.cof
	vehicle.rolling_resistance = spec.rolling
	vehicle.lateral_grip_assist = spec.lateral_assist
	vehicle.longitudinal_grip_ratio = spec.long_ratio
	vehicle.front_tire_width = float(spec.front_tire_width)
	vehicle.rear_tire_width = float(spec.rear_tire_width)
	vehicle.front_wheel_mass = float(spec.front_wheel_mass)
	vehicle.rear_wheel_mass = float(spec.rear_wheel_mass)

	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.56))
	curve.add_point(Vector2(0.35, 0.88))
	curve.add_point(Vector2(0.62, 1.0))
	curve.add_point(Vector2(0.86, 0.9))
	curve.add_point(Vector2(1.0, 0.68))
	vehicle.torque_curve = curve

	# --- Body visuals & collision
	body_mi = car.body as Node3D
	body_mi.name = "BodyModel"
	vehicle.add_child(body_mi)

	var box := BoxShape3D.new()
	box.size = spec.collision_size
	var col := CollisionShape3D.new()
	col.name = "BodyShape"
	col.shape = box
	## 车壳与碰撞盒都是车体的子节点，车体整体抬高 ride 时它们跟着一起抬，
	## 这里不用单独补偿（要补偿的是轮子挂点，见下面的 ride_height 注释）。
	col.position = spec.collision_pos
	vehicle.add_child(col)

	# --- Wheels
	var wheels: Array = car.wheels
	var wheel_by_name: Dictionary = {}
	var wheel_widths: Dictionary = {}
	var arch_gaps := _load_arch_gaps()
	for wi in wheels:
		var wd: Dictionary = wi
		var wname := str(wd.name)
		wheel_widths[wname] = float(wd.width)
		var axle := str(wd.axle)
		var radius := float(wd.radius)
		var is_front := axle == "front"
		var spring := float(spec.front_spring if is_front else spec.rear_spring)
		var rest := float(spec.front_rest if is_front else spec.rear_rest)
		if is_front:
			vehicle.front_tire_radius = radius
		else:
			vehicle.rear_tire_radius = radius

		var center: Vector3 = wd.center
		var wheel := Wheel.new()
		wheel.name = "Wheel" + wname
		## ride_height：车身抬高多少（米）。
		##
		## 实现是把轮子挂点往下挪同样的距离：车身离地 X，轮胎照样贴地，
		## 悬挂的静态长度、刚度、阻尼、CG 离地高度全都不变（操控零影响），
		## 代价是胎顶相对翼子板下降 X —— 轮拱余量随之变大。
		##
		## 低前唇车模（gt1 / 996 / f40）静止时车壳最低点离地只有几十毫米，
		## 落地压到硬限位时车头下沉近百毫米直接蹭地，所以要抬车高
		## （gt1 0.09 m、996 0.05 m、f40 0.06 m …，见 car_specs.gd）。
		var ride := float(spec.get("ride_height", 0.0))
		wheel.position = Vector3(center.x, radius + spring * (1.0 - rest) - ride, center.z)
		wheel.enabled = true
		wheel.collide_with_bodies = true
		wheel.collide_with_areas = false
		wheel.collision_mask = 1
		wheel.exclude_parent = true
		## Compression the suspension sits at when the car is at rest (mm) and
		## the clearance the tyre has inside the wheel arch (m). Together they
		## let the wheel work out how far the tyre has climbed into the fender
		## and squash the sidewall before it gets there.
		##
		## The measured clearance (generated/arch_gaps.json) was taken at the
		## stock ride height, so lifting the body adds exactly that much more
		## room under the fender.
		wheel.rest_compression = spring * rest * 1000.0
		wheel.max_visual_rise = float(arch_gaps.get(axle, 0.0)) + ride

		var wn := Node3D.new()
		wn.name = "WheelNode"
		wn.position = Vector3(0.0, -spring * (1.0 - rest), 0.0)
		wheel.add_child(wn)

		## CarModel 拆出来的轮组子树（Wheel_xx_Root 及其 14 个零件，已居中、
		## 朝向与车身一致）；GEVP 会旋转 wheel_node 做滚动 / 外倾，轮子跟着转。
		var wheel_node := wd.node as Node3D
		wn.add_child(wheel_node)
		wheel_meshes.append(wheel_node)
		wheel.wheel_node = wn

		vehicle.add_child(wheel)
		wheel_by_name[wname] = wheel

	if not (wheel_by_name.has("FL") and wheel_by_name.has("FR") and wheel_by_name.has("RL") and wheel_by_name.has("RR")):
		push_error("RaceSession: car %s is missing wheel meshes (%s)" % [car_id, str(wheel_by_name.keys())])
		return false
	vehicle.front_left_wheel = wheel_by_name["FL"]
	vehicle.front_right_wheel = wheel_by_name["FR"]
	vehicle.rear_left_wheel = wheel_by_name["RL"]
	vehicle.rear_right_wheel = wheel_by_name["RR"]

	# --- RigidBody settings
	vehicle.can_sleep = false
	vehicle.continuous_cd = true
	vehicle.collision_layer = 2
	vehicle.collision_mask = 1
	vehicle.axis_lock_angular_x = false
	## **线性阻尼必须关掉**（Godot 默认给刚体 0.1，见 project setting
	## `physics/3d/default_linear_damp`）。
	##
	## 线性阻尼是「速度每过一秒衰减 10%」的额外阻力，对车来说等于凭空多出
	## 一份 F = 0.1 × 质量 × v 的阻力：1066 kg 的车在 100 km/h 时就是
	## 2.8 kN，比空气阻力（280 N）大十倍，车会被死死按在终端速度上 ——
	## 实测车会被死死按在终端速度上（100 km/h 上下就上不去），都是这个原因。
	##
	## 真正的空气阻力由 spec.drag / spec.frontal_area 单独算（GEVP 的
	## process_drag），这里不该再叠一层。
	##
	## **注意：真正生效的是 project.godot 里的 `3d/default_linear_damp=0`**，
	## 下面这两行只是把意图写明（Godot 4.8 + Jolt 下 RigidBody3D.linear_damp
	## 属性并不会同步到物理服务器，改它没有效果 —— 这一点实测确认过：
	## 只改属性不改项目设置，终极速度一点没变）。
	vehicle.linear_damp = 0.0
	## 角阻尼只影响旋转、不影响车速，保留默认值 0.1（撞车后能自然停下来）。
	vehicle.angular_damp = 0.1
	# 接触监测：撞到东西时按冲量抖镜头（见 _on_body_entered）。
	# max_contacts_reported 必须 > 0 才会记录接触点与冲量。
	vehicle.contact_monitor = true
	vehicle.max_contacts_reported = 4
	vehicle.body_entered.connect(_on_body_entered)

	spawn_transform = Transform3D(Basis(Vector3.UP, spawn_yaw), spawn_point + Vector3(0.0, 0.25, 0.0))
	vehicle.transform = spawn_transform
	add_child(vehicle)

	# GEVP's Wheel keeps its own previous_global_position, which starts at (0,0,0).
	# Without seeding it here, the first physics frame computes an enormous wheel
	# velocity and the tire model launches the car. Also seed Vehicle's own tracker.
	vehicle.previous_global_position = vehicle.global_position
	for w in vehicle.wheel_array:
		var wheel := w as Wheel
		if wheel != null:
			wheel.previous_global_position = wheel.global_position
			wheel.previous_velocity = Vector3.ZERO
			wheel.local_velocity = Vector3.ZERO

	## 车灯要等车身挂在 vehicle 下、transform 生效之后再建：灯位 / 左右判定
	## 都要用节点的全局变换换算到车辆局部坐标。
	## 最后一个参数是天气给的 SpotLight 能量倍率（CarSpecs.WEATHERS 的 `headlight`，
	## 缺省 1.0）：夜景里深色沥青反照率低，不放大照不出来。
	lights = CarLights.build(car_id, body_mi, vehicle, float(env_cfg.get("headlight", 1.0)))
	## 车内动态件同理：方向盘要绕转向柱轴转、指针要绕表盘中心摆，
	## 都要按车模的零件树算，所以也在车身挂好之后建。
	## 最后一项是眼点的逐车微调（CarSpecs 的 cockpit_eye）。
	interior = CarInterior.build(body_mi,
		float(spec.get("max_rpm", 8000.0)),
		float(spec.get("gauge_speed_full", 320.0)),
		spec.get("cockpit_eye", Vector3.ZERO))
	## 车门：门板 / 把手 / 门缝都挂在铰链空物体下，按 door 键绕竖直轴开关。
	## 没有独立门零件的车拿到空壳（available() == false，按键不响）。
	doors = CarDoors.build(car.get("doors", {}))
	# --- 车辆视觉特效（不碰物理）：胎痕 / 胎烟 + 扬尘 + 水雾 / 尾气 + 回火 / 撞墙火花
	#     胎宽按 vehicle.wheel_array 的顺序（FL/FR/RL/RR，见 vehicle.gd::initialize）
	var fx_widths: Array = []
	for tag in ["FL", "FR", "RL", "RR"]:
		fx_widths.append(float(wheel_widths.get(tag, 0.22)))
	skid_marks = SkidMarks.new()
	skid_marks.name = "SkidMarks"
	skid_marks.setup(fx_widths)
	add_child(skid_marks)
	wheel_fx = WheelFx.new()
	wheel_fx.name = "WheelFx"
	wheel_fx.setup(vehicle, fx_widths, env_cfg, rain)
	add_child(wheel_fx)
	exhaust_fx = ExhaustFx.new()
	exhaust_fx.name = "ExhaustFx"
	exhaust_fx.setup(vehicle, car.get("exhaust_tips", []), env_cfg)
	add_child(exhaust_fx)
	impact_fx = ImpactFx.new()
	impact_fx.name = "ImpactFx"
	impact_fx.setup(env_cfg)
	add_child(impact_fx)

	## 驾驶员角色放在最后挂：车灯 / 内饰都是按零件名在车身子树里找节点的，
	## 角色挂得再早也不会撞名（Driver_Rig / Driver_Body / Driver_Helmet），
	## 但放最后最省心 —— 角色不参与任何按名查找。
	##
	## 挂 body_mi（BodyModel）而不是 vehicle：BodyModel 自带 Y 轴 180° 的朝向修正
	## （车模是 −Y 车头 / +Z 上，Godot 车辆朝 +Z），角色与车模同一套坐标，
	## 跟着转一次就对了，自身变换保持单位。
	driver = CarDriver.build(str(spec.get("driver", "")))
	if driver != null:
		body_mi.add_child(driver)
		## 角色跟车模同一个渲染层：反射探针按层把车（含驾驶员）从立方体图里排掉
		## （见 _build_car_probe / CarModel.CAR_RENDER_LAYER）。
		CarModel.set_render_layer(driver)
		## 手跟方向盘：基准是「转角 0 的轮圈姿态」。interior 是在 _process 里才第一次
		## 转方向盘的，这里建表拿到的就是原始姿态。
		if interior != null:
			driver_hands = CarDriverHands.build(driver, interior.steering_rim())

	## 反射探针最后建：车已挂进场景、位置是出生点，_place_car_probe 按车摆。
	_build_car_probe()
	return true


# ---------------------------------------------------------------- 车模反射探针

## 跟随车的反射探针：车漆清漆 / 镀铬 / 玻璃映出车周围的路面、护栏、建筑
## （见顶部 PROBE_* 常量）。挂在 session 下（不挂车：盒子的坐标轴保持世界对齐，
## 车侧倾 / 俯仰不带着反射一起晃）。
func _build_car_probe() -> void:
	car_probe = ReflectionProbe.new()
	car_probe.name = "CarReflectionProbe"
	car_probe.size = PROBE_SIZE
	car_probe.origin_offset = PROBE_ORIGIN_OFFSET
	car_probe.box_projection = true
	car_probe.interior = false
	car_probe.enable_shadows = false
	car_probe.update_mode = ReflectionProbe.UPDATE_ONCE
	# 环境光仍由 Environment 给（按天气的 SKY / 纯色补光）：探针只管反射。
	car_probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	car_probe.blend_distance = PROBE_BLEND
	car_probe.intensity = 1.0
	# 探针拍 6 面立方体图：cull_mask 排掉车模独占的渲染层，不然会把车自己
	# （车身内壳）拍进反射里，车漆反过来映出自己。
	car_probe.cull_mask = 0xFFFFF & ~(1 << (CarModel.CAR_RENDER_LAYER - 1))
	add_child(car_probe)
	_place_car_probe()


## 把探针挪到车上并请求下一帧重拍一次（UPDATE_ONCE）。
## 不用 UPDATE_ALWAYS：那会每帧重画 6 面立方体图。走一段再拍 —— 周围景物
## 变了晚一两秒才进反射，看不出来。
func _place_car_probe() -> void:
	if car_probe == null or vehicle == null:
		return
	var pos := vehicle.global_position
	car_probe.global_position = pos + Vector3(0.0, PROBE_HEIGHT, 0.0)
	_probe_anchor = pos
	_probe_timer = 0.0
	## 重设一次 UPDATE_ONCE（同一个值）：ReflectionProbe.set_update_mode 会把
	## update mode 重新推给 RenderingServer，下一帧重拍 6 面立方体图。
	## （这个 Godot 版本的 ReflectionProbe 没暴露 RID，不能直接调 RenderingServer；
	## 实测：UPDATE_ONCE 探针不会因为场景变了 / 挪了位置自动重拍，但重新赋值一次
	## update_mode 就会重拍。）
	car_probe.update_mode = ReflectionProbe.UPDATE_ONCE


## 每帧检查：离上次拍照点超过 PROBE_REFRESH_DIST 米，或已经开动（离锚点
## >= 2 m）且过了 PROBE_REFRESH_INTERVAL 秒 → 挪到车上重拍一次。车停着不动
## 就不重拍。
func _update_car_probe(delta: float) -> void:
	if car_probe == null or vehicle == null:
		return
	if _probe_anchor == Vector3.INF:
		_place_car_probe()
		return
	_probe_timer += delta
	var pos := vehicle.global_position
	var dist := Vector2(pos.x - _probe_anchor.x, pos.z - _probe_anchor.z).length()
	if dist >= PROBE_REFRESH_DIST or (dist >= 2.0 and _probe_timer >= PROBE_REFRESH_INTERVAL):
		_place_car_probe()

# ---------------------------------------------------------------- camera

## 相机：移植自 dirt-rally 的 CameraRig（四视角 + 鼠标视角 + 切视角过渡）。
##
## 相机挂在场景上而不是车身上：车身侧倾/俯仰/悬挂抖动不会 1:1 传给镜头，
## 也不会跟着车身一起滚转导致画面歪掉。
func _build_camera() -> void:
	camera = CameraRig.new()
	camera.name = "ChaseCamera"
	add_child(camera)
	camera.current = true
	camera.view_changed.connect(_on_camera_view_changed)
	# 开赛用上次用的视角（存在设置里）。
	camera.setup(vehicle, LookSettings.view_index())
	## 车内视角的机位是**驾驶位眼点**，从车模算出来（座椅靠背 + 方向盘位置）。
	if interior != null:
		camera.set_cockpit_eye(interior.driver_eye())
	_apply_body_visibility()
	camera.snap()

## 视角切换：车身显隐 + 提示。
##
## 显隐放在这里做，是因为车身网格是 session 拼出来的（GEVP 车辆是运行时组装的），
## CameraRig 拿不到这些 MeshInstance3D。
func _on_camera_view_changed(index: int) -> void:
	_apply_body_visibility()
	if camera != null:
		toast.emit(I18n.t("toast.view", {"view": camera.view_name()}))

## 第一人称（引擎盖）要藏掉自己的车身和轮子，否则会看到车壳内侧
## （GLB 车模是薄壳，没有从内部看也完整的座舱外壳）。
##
## 拍照模式例外：相机已经脱离车，拍的就是这台车 —— 车身必须露着，
## 不然玩家看到的是一片空地，连自己在拍什么都不知道。
func _apply_body_visibility() -> void:
	var hide := camera != null and not photo_mode and camera.hides_body()
	if body_mi != null:
		body_mi.visible = not hide
	for wm in wheel_meshes:
		wm.visible = not hide
	if driver != null:
		## 车内视角：机位就在驾驶位眼点上，头盔壳会把画面整个包住 —— 藏头盔、
		## 留身体（握方向盘的手臂和腿照常可见）。拍照模式相机在车外，头要露着。
		## 引擎盖视角不用管：它把整个 body_mi 藏了，角色跟着一起没。
		var in_cockpit := camera != null and not photo_mode and camera.view_id() == "cockpit"
		CarDriver.set_head_visible(driver, not in_cockpit)

## V 键：切到下一个视角（循环）。
##
## 切完写回设置：下次开赛还是这个视角。
func cycle_camera() -> void:
	if camera == null:
		return
	camera.cycle_view()
	LookSettings.set_value(LookSettings.Opt.VIEW, camera.view)

## 立即把机位摆到目标位姿（出生 / 重置后用）。
func snap_camera() -> void:
	if camera != null:
		camera.snap()


## 进出拍照模式：相机脱离车，自由飞行。
##
## 进模式时相机会**接住当前机位**（位置 + 朝向），所以从任何视角切过去都
## 是无缝的；退出时滑回车上的视角。驾驶输入在拍照模式里被屏蔽（那几个键
## 变成相机的移动键），同时给车一脚刹车让它停住 —— 不然车会一路滑行，
## 等玩家摆好机位车早就开走了。
func toggle_photo_mode() -> void:
	photo_mode = not photo_mode
	if camera != null:
		camera.set_photo_mode(photo_mode)
	# 拍照模式要看车，所以车身一定要露出来（引擎盖视角原本是藏着的）。
	_apply_body_visibility()
	photo_mode_changed.emit(photo_mode)
	toast.emit(I18n.t("toast.photo_on" if photo_mode else "toast.photo_off"))


## 隐藏 / 显示整个 HUD（拍照模式里要一张干净画面时用）。
##
## 只藏 HUD，别的什么都不动 —— 车还在开、相机还在飞。
## 这个状态是**整局的**：进出拍照模式都不会改它，只有再按一次键才会翻回来。
func toggle_hud() -> void:
	hud_hidden = not hud_hidden
	hud_visibility_changed.emit(hud_hidden)

## ------------------------------------------------------------------ 撞击
#
# 撞击时抖一下镜头（CameraRig.shake）。强度按接触冲量算：
# 冲量 = 质量 × 速度变化，所以同样「蹭一下」，重车抖得更狠。
#
# 只有冲量够大才抖：车身碰撞盒贴着地面蹭过去也会触发接触，
# 每次都抖的话画面会一直在晃。
const SHAKE_IMPULSE_SCALE := 14000.0
const SHAKE_MIN_STRENGTH := 0.12
const SHAKE_COOLDOWN := 0.25

## 撞到东西：抖镜头 + 撞车音效（按冲量定强度）。
func _on_body_entered(_body: Node) -> void:
	if vehicle == null:
		return
	## 接触信息从物理服务器的 direct state 读：RigidBody3D 本身没有 get_contact_* 查询
	## （旧代码里 `has_method("get_contact_impulse")` 永远 false，撞车音效 / 抖镜头一直是死的），
	## body_entered 回调里 direct state 有效（实测有 contact_count / 冲量 / 接触点 / 法线）。
	## 冲量 = 质量 × 速度变化；多个接触点优先取打在 `_body` 上的、其次冲量最大的。
	var impulse := 0.0
	var cpos := vehicle.global_position
	var cn := Vector3.UP
	var st := PhysicsServer3D.body_get_direct_state(vehicle.get_rid())
	if st != null and st.get_contact_count() > 0:
		var best := -1.0
		for ci in st.get_contact_count():
			var obj := st.get_contact_collider_object(ci)
			var imp := st.get_contact_impulse(ci).length()
			var score := imp * (2.0 if (obj == _body or _body == null) else 1.0)
			if score > best:
				best = score
				impulse = imp
				cpos = st.get_contact_local_position(ci)
				cn = st.get_contact_local_normal(ci)
	var strength := clampf(impulse / SHAKE_IMPULSE_SCALE, 0.0, 1.0)
	# 音效门槛比镜头抖动低：轻蹭不抖镜头，但也要听得见
	if strength >= SHAKE_MIN_STRENGTH * 0.5 and _crash_cd <= 0.0:
		_crash_cd = 0.22
		AudioManager.play_crash(strength)
	# 撞墙火花 + 尘土 + 橙色闪光（门槛更低；草地 / 沙地组火花减半、尘土加浓）
	if impact_fx != null and strength >= 0.03:
		var soft := _body != null and _body.is_in_group(SCENERY_GROUP)
		impact_fx.burst(cpos, cn, strength, soft)
	if camera == null or _shake_cd > 0.0 or strength < SHAKE_MIN_STRENGTH:
		return
	_shake_cd = SHAKE_COOLDOWN
	camera.shake(strength)

# ---------------------------------------------------------------- vehicle audio

## 建车辆音效：引擎循环 + 轮胎打滑循环。
##
## 两段采样在 .wav.import 里配好了循环点（idle_loop_01 / tire_skid_01，
## loop_mode=2），直接 load 就是无缝循环。音量 / 音高每帧按车辆状态更新
## （见 _update_vehicle_audio），一开始先压到 -80 dB 免得突然炸响。
func _build_audio() -> void:
	_engine_on = AudioSettings.engine_enabled()
	_vehicle_on = AudioSettings.vehicle_enabled()
	_last_gear = vehicle.current_gear

	_engine_player = AudioStreamPlayer.new()
	_engine_player.name = "EngineAudio"
	_engine_player.bus = AudioManager.SFX_BUS
	_engine_player.stream = AudioManager.engine_stream()
	_engine_player.volume_db = -80.0
	add_child(_engine_player)
	if _engine_player.stream != null:
		_engine_player.play()

	_skid_player = AudioStreamPlayer.new()
	_skid_player.name = "SkidAudio"
	_skid_player.bus = AudioManager.SFX_BUS
	_skid_player.stream = AudioManager.skid_stream()
	_skid_player.volume_db = -80.0
	add_child(_skid_player)
	if _skid_player.stream != null:
		_skid_player.play()


## 设置页里改了音频选项（引擎声开关）：立刻生效。
## 音量走 AudioManager.apply_volumes() 的总线，不在这里改。
func apply_audio_settings() -> void:
	_engine_on = AudioSettings.engine_enabled()
	_vehicle_on = AudioSettings.vehicle_enabled()
	if not _engine_on and _engine_player != null:
		_engine_vol = 0.0
		_engine_player.volume_db = -80.0
	if not _vehicle_on and _skid_player != null:
		_skid_level = 0.0
		_skid_player.volume_db = -80.0


## 每帧按车辆状态更新引擎声和轮胎声。
func _update_vehicle_audio(delta: float) -> void:
	if vehicle == null:
		return
	# --- 引擎：音高跟转速走，音量跟油门走
	if _engine_player != null:
		if _engine_on and _engine_player.stream != null:
			var max_rpm := maxf(float(vehicle.max_rpm), 1.0)
			var idle_ratio := clampf(float(vehicle.idle_rpm) / max_rpm, 0.01, 0.5)
			var rpm_ratio := clampf(vehicle.motor_rpm / max_rpm, 0.0, 1.0)
			# 把「怠速 → 红线」拉满到 0..1：怠速时音高 0.9，红线时 2.3
			var norm := clampf((rpm_ratio - idle_ratio) / maxf(1.0 - idle_ratio, 0.01), 0.0, 1.0)
			var target_pitch := lerpf(0.9, 2.3, norm)
			_engine_player.pitch_scale = lerpf(_engine_player.pitch_scale, target_pitch, clampf(delta * 8.0, 0.0, 1.0))
			var throttle := clampf(vehicle.throttle_amount, 0.0, 1.0)
			var target_lin := lerpf(0.12, 0.45, throttle)
			_engine_vol = lerpf(_engine_vol, target_lin, clampf(delta * 10.0, 0.0, 1.0))
			_engine_player.volume_db = linear_to_db(maxf(_engine_vol, 0.0001))
		else:
			_engine_vol = 0.0
			_engine_player.volume_db = -80.0

	# --- 轮胎打滑：横向滑角（slip_vector.x，弧度）和纵向滑移率（slip_vector.y）
	#     超过阈值才出声；速度太低不出（原地蹭不出胎响）。
	if _skid_player != null:
		var target_skid := 0.0
		if _vehicle_on and vehicle.speed > 2.5:
			for w in vehicle.wheel_array:
				var ww := w as Wheel
				if ww == null:
					continue
				var lat := absf(ww.slip_vector.x)
				var lon := absf(ww.slip_vector.y)
				target_skid = maxf(target_skid, clampf((lat - 0.16) / 0.30, 0.0, 1.0))
				target_skid = maxf(target_skid, clampf((lon - 0.25) / 0.50, 0.0, 1.0))
		var rate := 6.0 if target_skid > _skid_level else 3.0
		_skid_level = lerpf(_skid_level, target_skid, clampf(delta * rate, 0.0, 1.0))
		if _skid_player.stream != null:
			if _skid_level > 0.01:
				if not _skid_player.playing:
					_skid_player.play()
				_skid_player.pitch_scale = 0.9 + _skid_level * 0.35
				_skid_player.volume_db = linear_to_db(maxf(_skid_level * 0.35, 0.0001))
			else:
				_skid_player.volume_db = -80.0


## 挡位变了就播一声换挡。
func _check_gear_shift() -> void:
	if _last_gear == vehicle.current_gear:
		return
	_last_gear = vehicle.current_gear
	AudioManager.play_gear_shift()
	if exhaust_fx != null and vehicle.current_gear != 0:
		exhaust_fx.puff()


# ---------------------------------------------------------------- runtime

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("reset") and is_active:
		reset_car()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("camera_cycle") and is_active:
		cycle_camera()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("photo_mode") and is_active:
		toggle_photo_mode()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("hud_toggle") and is_active:
		toggle_hud()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("lights") and is_active and lights != null:
		lights.toggle_headlights()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("indicator_left") and is_active and lights != null:
		lights.press_indicator(-1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("indicator_right") and is_active and lights != null:
		lights.press_indicator(1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("hazard") and is_active and lights != null:
		lights.toggle_hazard()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("doors") and is_active and doors != null and doors.available():
		var opened := doors.toggle()
		toast.emit(I18n.t("toast.doors_open" if opened else "toast.doors_closed"))
		get_viewport().set_input_as_handled()

func _physics_process(delta: float) -> void:
	if not is_active or vehicle == null or not vehicle.is_ready:
		return
	var raw_throttle := Input.get_action_strength("throttle")
	var raw_brake := Input.get_action_strength("brake")
	var raw_steer := Input.get_action_strength("steer_left") - Input.get_action_strength("steer_right")
	var hand := Input.get_action_strength("handbrake")
	# 拍照模式：油门 / 刹车 / 转向 / 手刹都不再给车 —— 这几个键在拍照时是
	# **相机的移动键**（前进 / 后退 / 横移 / 上升）。
	if photo_mode:
		raw_throttle = 0.0
		raw_brake = 0.0
		raw_steer = 0.0
		hand = 0.0
	# 起步倒计时：倒计时结束前不给驱动输入（转向保留，跟真车一样可以打方向）。
	# 用手刹 + 离合锁车（hand 同时写 handbrake_input / clutch_input）—— 不能拿
	# brake_input=1 长压：GEVP 自动挡在静止时一直踩刹车会挂进倒挡。
	if not racing:
		raw_throttle = 0.0
		raw_brake = 0.0
		hand = 1.0

	if vehicle.current_gear == -1:
		# In reverse, the brake pedal drives backwards and the throttle pedal brakes.
		vehicle.throttle_input = raw_brake
		vehicle.brake_input = raw_throttle
	else:
		vehicle.throttle_input = raw_throttle
		vehicle.brake_input = raw_brake
	if photo_mode:
		# 拍照时给一脚刹车，让车停住。
		#
		# 只「屏蔽驾驶输入」是不够的：车会一路滑行，从 100 km/h 能滑出去
		# 上百米 —— 等玩家摆好机位，车早就开走了，取景框里什么都不剩。
		# 拍照拍的是这台车，车得留在那儿。
		vehicle.throttle_input = 0.0
		vehicle.brake_input = 1.0
	vehicle.steering_input = raw_steer
	vehicle.handbrake_input = hand
	vehicle.clutch_input = clampf(hand, 0.0, 1.0)

	# 掉出世界不再自动复位 —— 只提示玩家按 R。
	#
	# 以前的兜底是「低于出生点 45 m 就瞬移回出生点」。判据看的是出生点的高度，
	# 而不是赛道本身的高低：出生点在高架或坡顶时，开进谷底 / 桥下同样会越过这条线，
	# 车在人还往前开的时候就被拽回起点。物理修好之后车真的能飞起来，
	# 这条兜底更是经常误触发，所以去掉，只留一句提示。
	if vehicle.global_position.y < spawn_point.y - 45.0:
		if not _out_of_world:
			_out_of_world = true
			toast.emit(I18n.t("toast.out_of_world", {"key": _reset_key_name()}))
	else:
		_out_of_world = false

	_check_gear_shift()
	# 车辆视觉特效：全部只读物理状态，不写回任何东西
	if skid_marks != null:
		skid_marks.update_marks(vehicle, delta)
	if wheel_fx != null:
		wheel_fx.update_wheel_fx(vehicle, delta)
	if exhaust_fx != null:
		exhaust_fx.update_exhaust(vehicle, delta)

func _process(delta: float) -> void:
	if not is_active or vehicle == null:
		return
	_update_countdown(delta)
	# 相机自己每帧算机位（CameraRig._process），这里只管镜头抖动。
	if _shake_cd > 0.0:
		_shake_cd = maxf(0.0, _shake_cd - delta)
	if _crash_cd > 0.0:
		_crash_cd = maxf(0.0, _crash_cd - delta)
	_update_car_probe(delta)
	_update_vehicle_audio(delta)
	if interior != null and vehicle != null:
		## 方向盘转角取前轮**实际**转角（含阿克曼修正），指针按车速 / 转速摆。
		var steer := 0.0
		if vehicle.front_left_wheel != null:
			steer = vehicle.front_left_wheel.rotation.y
		interior.update(steer, vehicle.speed * 3.6, vehicle.motor_rpm)
		## 手跟着轮缘走：读的是轮圈节点**刚刚更新完**的变换，所以要放在 interior.update 之后。
		if driver_hands != null:
			driver_hands.update()
	if lights != null:
		## 刹车灯跟物理刹车踏板（倒挡时油门/刹车输入会互换，brake_input 仍是
		## 真正踩刹车那一路）；倒车灯跟真实挡位。
		lights.update(delta, vehicle.brake_input > 0.05, vehicle.current_gear == -1)
	if doors != null:
		doors.update(delta)

# ------------------------------------------------------------ start countdown

## 开始起步倒计时（build() 末尾调用一次）。灯数取模型里实际找到的几盏；没做灯的
## 地图按 5 盏的名义时长走完，时间到了照样解锁。
func _begin_countdown() -> void:
	var lamps := start_lights.lamp_count() if start_lights != null else 0
	_countdown_total = lamps if lamps > 0 else 5
	_countdown_t = 0.0
	_countdown_lit = 0
	_countdown_done = false
	_go_t = 0.0
	_countdown_text = ""
	racing = false
	if start_lights != null:
		start_lights.all_off()


## 倒计时推进：到点亮下一盏红灯 → 到点全灭 + 闪绿 GO（见顶部 COUNTDOWN_* 常量）。
## 暂停时节点是 PROCESS_MODE_PAUSABLE，自动停；拍照模式里冻结倒计时，免得玩家
## 摆机位时错过开赛。
func _update_countdown(delta: float) -> void:
	if photo_mode:
		return
	if not _countdown_done:
		_countdown_t += delta
		var n := _countdown_total
		var lit := 0
		for i in n:
			if _countdown_t >= COUNTDOWN_DELAY + i * COUNTDOWN_STEP:
				lit += 1
		var t_go := COUNTDOWN_DELAY + (n - 1) * COUNTDOWN_STEP + COUNTDOWN_HOLD
		if _countdown_t >= t_go:
			_finish_countdown()
			return
		if start_lights != null:
			var shown := mini(lit, start_lights.lamp_count())
			if shown != _countdown_lit:
				_countdown_lit = shown
				start_lights.show_state(shown, false)
		# HUD 数字跟灯同步：亮到第 k 盏就显示 n-k+1（5..1），第一盏还没亮时不显示
		_countdown_text = str(n - lit + 1) if lit > 0 else ""
		return
	if _go_t > 0.0:
		_go_t -= delta
		if _go_t <= 0.0:
			if start_lights != null:
				start_lights.all_off()
			_countdown_text = ""


func _finish_countdown() -> void:
	_countdown_done = true
	racing = true
	_go_t = COUNTDOWN_GO
	_countdown_text = "GO"
	_countdown_lit = start_lights.lamp_count() if start_lights != null else 0
	if start_lights != null:
		start_lights.flash_green()
	_announce_rain()
	race_started.emit()


## 立即跳过倒计时（截图工具 / 调试用）：灯全灭、HUD 清空、输入解锁。
func skip_countdown() -> void:
	var was_done := _countdown_done
	_countdown_done = true
	racing = true
	_go_t = 0.0
	_countdown_text = ""
	if start_lights != null:
		start_lights.all_off()
	if not was_done:
		_announce_rain()
		race_started.emit()


## 开赛时如果本局掷中了雨（session.build() 里按天气档 rain_chance 掷骰），顶部
## toast 提示一句 —— 雨丝遮罩 / 湿路面容易忽略，而且白天 0.35 的细雨本来就很淡。
## 雨强 >= 0.6 当大雨（overcast 0.85），否则当小雨（day 0.35 / 其余 0.45）。
func _announce_rain() -> void:
	if rain <= 0.0:
		return
	toast.emit(I18n.t("toast.rain_heavy" if rain >= 0.6 else "toast.rain_light"))


## Puts the car at a transform through the physics server and re-seeds the
## drivetrain and the wheel trackers — a bare teleport launches the car.
##
## Assigning global_transform on the RigidBody3D from input handling (outside
## the physics step) is reverted by the body's stale server state on the next
## physics frame, which yanks the car back to its old spot and launches it.
## Writing the body state directly keeps node and server in sync.
func place_car(xf: Transform3D) -> void:
	if vehicle == null:
		return
	var rid := vehicle.get_rid()
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM, xf)
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
	vehicle.global_transform = xf
	vehicle.linear_velocity = Vector3.ZERO
	vehicle.angular_velocity = Vector3.ZERO
	vehicle.throttle_input = 0.0
	vehicle.brake_input = 0.0
	vehicle.steering_input = 0.0
	vehicle.handbrake_input = 0.0
	vehicle.clutch_input = 0.0
	# Reset the drivetrain too: leaving it in reverse with a spinning motor would dump
	# clutch torque into the freshly zeroed wheels and launch the car after a reset.
	vehicle.current_gear = 0
	vehicle.requested_gear = 0
	vehicle.motor_rpm = vehicle.idle_rpm
	vehicle.throttle_amount = 0.0
	vehicle.brake_amount = 0.0
	vehicle.clutch_amount = 0.0
	vehicle.clutch_torque = 0.0
	vehicle.torque_output = 0.0
	vehicle.is_shifting = false
	vehicle.is_up_shifting = false
	for w in vehicle.wheel_array:
		if w != null:
			w.spin = 0.0
	# Teleporting a rigid body leaves GEVP's per-wheel history at the old position.
	# Re-seed every tracker (same as at spawn) so the first frame after the reset
	# does not compute a huge wheel velocity and launch the car.
	vehicle.previous_global_position = vehicle.global_position
	vehicle.local_velocity = Vector3.ZERO
	for w in vehicle.wheel_array:
		if w != null:
			w.previous_global_position = w.global_position
			w.previous_velocity = Vector3.ZERO
			w.local_velocity = Vector3.ZERO
			w.previous_compression = 0.0
			w.force_vector = Vector2.ZERO
			w.slip_vector = Vector2.ZERO
			w.grip_utilization = 0.0
	## 转向防滑介入的状态也要清掉 —— 不然重置后可能还处在介入里，
	## 表现为「刚重置方向盘就是沉的」。
	vehicle._spin_assist_active = false
	vehicle.reset_physics_interpolation()
	# 视觉特效：断开胎痕上一段（不画跨瞬移的连线）、停掉残留发射
	if skid_marks != null:
		skid_marks.break_chains()
	if wheel_fx != null:
		wheel_fx.reset_state()
	if exhaust_fx != null:
		exhaust_fx.reset_state()
	# 反射探针跟着传送到新位置并重拍（R 重开 / 复位）
	_place_car_probe()


func reset_car() -> void:
	if vehicle == null:
		return
	place_car(spawn_transform)
	# 换挡 / 打滑 / 撞车音效的状态也跟着重置（不然重置瞬间会多响一声换挡）
	_last_gear = vehicle.current_gear
	_skid_level = 0.0
	_crash_cd = 0.0
	if lights != null:
		lights.reset_indicators()
	snap_camera()
	toast.emit(I18n.t("toast.reset"))

## 「回到出发点」那个键当前叫什么 —— 键位可以改，提示里不能写死 R。
## 取那个动作的第一个键；一个键都没绑就显示 <unbound> 里的占位。
func _reset_key_name() -> String:
	var codes: Array = KeyBindings.current("reset")
	if codes.is_empty():
		return "-"
	return KeyBindings.key_name(int(codes[0]))


func gear_text() -> String:
	if vehicle == null:
		return "N"
	var g := vehicle.current_gear
	if g < 0:
		return "R"
	if g == 0:
		return "N"
	return str(g)

func hud_state() -> Dictionary:
	var kmh := 0.0
	var gear := "N"
	var car_x := 0.0
	var car_z := 0.0
	var car_yaw := 0.0
	if vehicle != null:
		kmh = vehicle.speed * 3.6
		gear = gear_text()
		var pos := vehicle.global_position
		car_x = pos.x
		car_z = pos.z
		car_yaw = Minimap.yaw_of(vehicle.global_transform.basis)
	return {
		"speed_kmh": kmh,
		"gear": gear,
		"car_x": car_x,
		"car_z": car_z,
		"car_yaw": car_yaw,
		"racing": racing,
		"countdown_text": _countdown_text,
	}
