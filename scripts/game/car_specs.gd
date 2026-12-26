class_name CarSpecs
extends RefCounted
## Static tuning data for the playable maps and cars.
##
## 地图全部是模型地图（assets/maps/<id>/）：起跑点、检查点、路线都读同目录的
## `<id>.route.json`（见 MapAsset），这里只给显示名 / 实机景色照 / 环境参数。
## `game_spawn` / `game_yaw` 只是 route.json 缺失时的参考坐标，游戏不读。
##
## 悬挂参数（front_spring / rear_spring / front_rest / rear_rest）：
## GEVP 的轮子没有实体碰撞体，视觉轮子的位置由射线长度决定
## （addons/gevp/scripts/wheel.gd：wheel_node.position.y = min(0, -raw_spring_length)）。
## 两条必须记住的恒等式：
##   - **静态悬挂长度 = 行程 × (1 - rest)**，也就是车身能下沉多少才把悬挂压到底；
##   - **胎顶上抬量 ≡ 车身下沉量** —— 轮胎始终贴地，所以车身一沉，轮胎就相对
##     车身上抬，抬过头就插进翼子板（轮拱都不大：996 前轮 30 mm、F40 前轮 27.5 mm）。
## 这两条还互相牵制：GEVP 的**触底支撑力 = 单轮重量 / rest**，行程砍一半、rest 抬到
## 0.93 以后，触底力只剩单轮重量的 1.07 倍，落地时刹不住剩余速度，车身会一路
## 扎进地面（实测下沉 190 mm）。把 rest 压回 0.5 触底力才回到 2 倍单轮重量。
## 所以这里的取法是：
##   1. **rest 一律 0.5**：触底力 = 2 × 单轮重量，落地不会扎进地面；行程取
##      70~100 mm 级别的常见值，静态压缩量（行程 × rest）决定刚度与阻尼，
##      改行程就要同步改 rest 才能保持操控不变；
##   2. **胎顶不再靠调参数避让，而是靠胎壁压缩** —— wheel.gd 会把超出轮拱余量
##      的那部分上抬量用胎壁压扁吃掉（余量由 tools/measure_arch_gaps.mjs 实测，
##      写入 generated/arch_gaps.json，session.gd 读出来交给每个轮子）；
##   3. 门禁 tools/test_suspension.gd 同时核对「胎顶没超过余量」和「车身没沉进
##      地面」，两个方向都不许退。
## 余量（单位 m，前/后）：gt1 0.050/0.055、996 0.030/0.0325、f40 0.0275/0.0325、
## model_y 0.075/0.075、santana 0.055/0.055。
##
## 车身离地高度（ride_height）：
## 低前唇车（gt1 / 996 / f40）静止时车壳最低点离地只有几十毫米；落地压缩到
## 硬限位时车头下沉近 100 mm，前唇会直接插进路面。抬车高是唯一的解：
## 急刹点头由弹簧刚度决定（改刚度就改手感），缩短行程也治不了。
##
## 抬车高的实现是**把轮子挂点往下挪同样的距离**（session.gd）：车身离地 X，
## 轮胎照样贴地，悬挂的静态长度、弹簧刚度、阻尼、CG 离地高度全都不变，操控零
## 影响。代价是胎顶相对翼子板下降 X —— 轮拱余量随之变大，所以实测余量
## （generated/arch_gaps.json）与胎壁压缩上限都要加上 ride_height。
##
## 取值（2026-12-22 在五车模型上重测）：gt1 0.07 m、996 0.04 m、
## f40 0.035 m、model_y / santana 0。三辆低前唇车归零都会刮地，抬到上面值后
## 悬挂门禁实测落地余量 gt1 +8.9 mm、996 +7.1 mm、f40 +2.7 mm；model_y /
## santana 底盘高，归零后落地车壳仍离地 +38.9 / +17.0 mm，不需要抬。
##
## f40 从 0.02 抬到 0.035 的原因：资产侧 2026-12-22 把 F40 的底盘护板随座舱
## 一起下移了 20 mm（护板底 8.2 → 6.2 cm），整车最低点从护板变成护板本身，
## 落地余量随之下滑，抬高三档补回来。
##
## f40 2026-12-26 六视图重构后再从 0.035 抬到 0.040：新车身按参考图整体压低
## （车顶 1.227 → 1.120），最低点变成底盘护板底 6.3 cm，落地（车头下沉
## 95 mm）余量掉到 +0.9 mm，抬 5 mm 后实测 +9.0 mm（静止离地 103 mm）。

##
## 动力与极速（max_torque / max_rpm / gears / final_drive / drag）
##
## `gauge_speed_full`：车内仪表的速度表满量程（km/h）——
## 按各车实测极速给（`make bench`：GT1 328 / 996 304 / F40 322 / Model Y 217 / 桑塔纳 169），
## 这样每辆车的速度表都是「跑到底刚好满格」，而不是所有车共用一个 320。
##
## `cockpit_eye`：车内视角眼点的**逐车微调**（米，x = 右、y = 上、z = 后）。
##
## 基准是按座椅靠背推出来的眼点（`CarInterior`），这里只做**前后 / 上下**微调，
## 横向一般不动 —— 左右由方向盘那一侧决定，资产换手不用改这里。
##
## 为什么不用资产侧量好的机位（源资产里的 interior_camera.json）：
## 那份是给**参考渲染**用的取景，照着摆并不合驾驶用途 ——
## GT1 那个赛车座舱会把眼点整个陷进座舱里（上半屏全是车顶），
## 996 / F40 / 桑塔纳则低到越过仪表台看不见路。
## 逐车手调更合用：眼点抬到仪表台沿以上、坐姿往前挪到能看见路。
##
## 调完用 `tools/preview_cockpit.gd` 出图目视（门禁只查数字，查不出「看不见路」）。
##
## 三个参数各管一段，改之前先记住：
##
##   max_torque —— 峰值扭矩（N·m）。GEVP 的扭矩曲线是**所有车共用**的一条
##     （scripts/game/session.gd）：峰值在 62% 红线，红线处只剩 68%。
##     所以峰值功率 = 0.774 × max_torque × max_rpm，0-100 基本由它决定。
##
##   gears + final_drive —— 决定**极速**。末挡的总速比（末挡齿比 × 主减速比）
##     要满足「红断油时正好是目标极速」：
##       末挡总速比 = max_rpm × 轮半径 / (9.5493 × 目标极速[m/s])
##     总速比偏小 → 极速上不去；偏大 → 极速够但中段没劲（出弯慢）。
##
##   drag（风阻系数）—— 决定**极速能不能站住**。极速处的推力
##     （≈ 0.68 × max_torque × 末挡总速比 / 轮半径）必须和阻力
##     （0.5 × 1.225 × v² × frontal_area × drag + 滚动阻力）平衡，
##     否则车要么继续加速、要么根本到不了目标极速。
##
## 轮胎与刹车（cof / long_ratio / brake_decel）
##
##   胎模型 —— `addons/gevp/scripts/wheel.gd` 的 `process_tires()` 已换成简化
##     Pacejka（`sin(C·atan(B·s))`，C = 1.5）：横向约 7°（0.12 rad）侧偏达峰、
##     纵向约 11% 滑移率达峰，峰后回落到峰值的 ~71%；横向与纵向一起受摩擦圆
##     |F| ≤ μ_eff·Fz 截断；μ_eff = cof × (Fz_ref / Fz)^0.08（载荷敏感性，
##     外侧胎载荷翻倍 μ 降约 5%）。`stiffness` / `lateral_assist` 两个字段
##     新模型不再使用（保留只为接口不变）。
##
##   cof —— 峰值摩擦系数（μ_peak）。峰值横向加速度 ≈ cof × g（2.0 → 2.0 g），
##     但满舵极限弯会被峰后回落 / 摩擦圆截在 ~1.35~1.40 g（实测定舵 37~73 km/h
##     横向 13.0~13.7 m/s²）。旧刷子胎没有峰值-回落，0.4° 侧偏就贴满，当年用
##     3.0/2.4/2.0 也不过是给「一有侧偏就给满力」封顶；换 Pacejka 后按真胎
##     μ 量级给 **2.0/1.4/1.0** 就能咬住地面，同时保留 0.12 rad 的渐进段，
##     极限侧偏角不再 30°~40° 犁地。试过 1.5/1.05/0.75：极限弯只有 ~1.06 g、
##     键盘满舵发 sluggish，所以用 2.0。
##
##   long_ratio —— 纵向力相对摩擦圆的倍率。1.0 = 纵向可用满摩擦圆（真胎如此）。
##
##   brake_decel —— 刹车系统的目标减速度（m/s²），与轮胎摩擦系数无关。
##     刹车系统和胎摩擦是两回事：胎决定「最多能刹住多少」，刹车系统决定
##     「想刹多狠」。实际减速度取两者小的那个，实测 0.92~1.13 g。
##     （改之前刹车扭矩是从轮胎摩擦系数推出来的，改 cof 会连刹车一起改。）
##
## 改完这三项必须跑 `make probe` + `make bench` 复测 —— 手感和加速都会变。
##
## 各车目标值（tools/bench_perf.gd 实测，括号里是实车数据）：
##
##   车          0-100       极速         备注
##   gt1         3.31 s     328.2 km/h  实车 3.9 s / 310 km/h（沿用 `.sim` 调校）
##   996         3.94 s     303.8 km/h  实车 4.2 s / 305 km/h（996 Turbo 3.6L 双涡轮）
##   f40         3.68 s     322.3 km/h  实车 4.1 s / 324 km/h（3.0L 双涡轮 V8）
##   model_y     5.07 s     217.0 km/h  实车 5.1 s / 217 km/h（2020 长续航双电机纯电）
##   santana    12.60 s     168.9 km/h  实车 12.5 s / 170 km/h（2003 普桑 1.8L）
##
## model_y 是纯电单速车：`gears` 只有一项（1.0），极速由 max_rpm 与 final_drive
## 卡死，不是靠风阻平衡；GEVP 变速箱对单速 + 倒挡的越界已打补丁（vehicle.gd）。
##
## 换胎模型后动力基准会轻微变化（新胎纵向滑移刚度不同），`drag` 随胎模型
## 微调过两轮：gt1 0.341、996 0.352，用来把极速拉回上面的目标值。
##
## 改完必须跑 `make bench` 复测 —— 光看参数看不出极速对不对。
## 调参工具：tools/bench_perf.gd（平直路面全油门，量 0-100 / 0-200 / 极速）。

## 每张地图 `TRACKS[<id>]["birds"]` 允许出现的键（见 bird_flock.gd）。
## 写错键名会被 test_model_map 挡下 —— 否则配置静默不生效（没鸟或位置不对）。
const BIRD_KEYS := ["groups", "lateral", "altitude", "sample"]

const TRACKS := {
	# 模型地图（当前唯一的正式地图）：整张地图是 Blender 建好的 assets/maps/atoll/atoll.glb，
	# 路面 / 地形 / 布景 / 碰撞（COL_*）全在模型里，游戏不再程序化生成；路线读同目录的
	# atoll.route.json（见 MapAsset）。天空 / 太阳 / 雾这些环境参数只在这里给。
	"atoll": {
		"id": "atoll",
		"display": "atoll",
		"surface": "沥青路面",
		# 可选天气（选图页第二个列表）：从 WEATHERS 里挑这张图能用的档位，
		# "weather" 是默认档（也决定没传天气时 session 建哪一档）。
		"weathers": ["day", "dawn", "sunset", "overcast", "night"],
		"weather": "day",
		# shots = 选图页四宫格用的 3 张实机景色照（tools/capture_map_art.gd 按 3 个
		# 不同路段各截一张：起终点直道 / 低段（跨海木栈桥）/ 最急弯；第 4 张
		# 「照片」是选图页现画的路线图）。左边列表是文字选项，用地图名。选图页只
		# 显示地图名，走 locales 的 map.<id>.name，这里的 display 是回退。
		"shots": [
			"res://assets/maps/atoll/atoll_shot_1.png",
			"res://assets/maps/atoll/atoll_shot_2.png",
			"res://assets/maps/atoll/atoll_shot_3.png",
		],
		"game_spawn": Vector3(-124.55, 2.6, -245.73),
		"game_yaw": -1.54705,
		# 天空：HDRI 全景（Poly Haven CC0，assets/textures/sky/）。有 sky_hdri 就用
		# PanoramaSkyMaterial，没有才退回下面的程序化渐变 sky_top / sky_horizon 等。
		# sky_rotation 是贴图旋转（度，绕 Y 偏航）：把贴图里的太阳转到与 sun_rot
		# 同方向（贴图太阳 u=0.5947 → 方位 214.1°，sun_rot 方位 212° → 偏航 +2.1°）。
		# sky_energy 是贴图亮度倍率（背景 / 反射 / 环境光一起缩放，保持三者一致）。
		# HDRI 的天空亮度比原来的程序化天空高得多：这里压到 0.7，环境光 0.85→0.45、
		# 曝光 0.95→0.75 才像晴天正午（不压会把沙地冲白、白云糊成一片）。
		"sky_hdri": "res://assets/textures/sky/kloofendal_48d_partly_cloudy_puresky/kloofendal_48d_partly_cloudy_puresky_4k.hdr",
		"sky_rotation": Vector3(0.0, 2.1, 0.0),
		"sky_energy": 0.7,
		"sky_top": Color(0.10, 0.35, 0.71),
		"sky_horizon": Color(0.64, 0.81, 0.93),
		"ground_horizon": Color(0.52, 0.78, 0.86),
		"ground_bottom": Color(0.04, 0.20, 0.32),
		# 太阳高度角对齐 HDRI 贴图里的太阳（48°）；方位 -32° 对齐贴图（见 sky_rotation）
		"sun_rot": Vector3(-48.0, -32.0, 0.0),
		"sun_color": Color(1.0, 0.97, 0.90),
		"sun_energy": 1.20,
		"ambient": 0.45,
		"fog_color": Color(0.72, 0.85, 0.93),
		"fog_density": 0.00012,
		"exposure": 0.75,
		# 水面材质按材质名的参数覆盖（可选，session.gd → MapMaterials.apply(model, overrides)）：
		# 材质名 → MapMaterials.WATER 的键 → 新值（部分覆盖即可，没给的键沿用 WATER 表默认）。
		# atoll 的 WATER 表默认值就是按这张图的白天 HDRI 调的，所以这里是空 dict。
		# 换不同天空的新地图把水色 / 反射天空色写在这里，例如日落：
		#   "water": {
		#       "Water_Lagoon": {
		#           "shallow": Color(0.34, 0.42, 0.40), "deep": Color(0.05, 0.13, 0.24),
		#           "sky_horizon": Color(0.96, 0.62, 0.36), "sky_zenith": Color(0.26, 0.34, 0.58),
		#       },
		#       "Water_Ocean": {
		#           "shallow": Color(0.16, 0.30, 0.40), "deep": Color(0.02, 0.07, 0.18),
		#           "sky_horizon": Color(0.94, 0.58, 0.34), "sky_zenith": Color(0.24, 0.32, 0.56),
		#       },
		#   },
		# 可覆盖全部 WATER 键（shallow / deep / absorb_rgb / depth_scale / absorb /
		# wave_* / foam_* / crest_foam / refract / rough_min / rough_max /
		# sky_horizon / sky_zenith / refl_strength）；键名拼错会被 test_model_map 挡下。
		"water": {},
		# 海鸥群（bird_flock.gd，可选：不写这一节 = 这张图没有海鸥）。海鸥只适合
		# 海岛 / 海岸图 —— atoll 路侧 54..72 m 外就是海面和沙滩上空；内陆图别抄。
		#   groups   群数；群中心沿 route.json 中心线均匀撒（或按 sample）
		#   lateral  每群横向偏移（米，行进方向右为正），长度 = groups
		#   altitude 每群离地高度（米），长度 = groups
		#   sample   可选：采样位置 0..1 递增，长度 = groups；不写就 0.08..0.90 均匀撒
		# 键名 / 长度写错会被 test_model_map 挡下（否则静默没鸟或全堆在一处）。
		"birds": {
			"groups": 4,
			"lateral": [58.0, -66.0, 72.0, -54.0],
			"altitude": [21.0, 27.0, 23.0, 30.0],
		},
	},
	# 山地地图 alpine：Zandvoort（2009 Chicane）路线描线放大的 4.4 km 闭环山路，多坡度
	# （最高 ~10% 上坡 / ~9% 下坡）、连绵群山 + 针叶林 + 雪顶。山路版设施：护栏 + 门架 + 标牌，
	# 没有维修区 / 发车格 / 轮胎墙 / 水面，也不放海鸥（TRACKS 不写 birds）。
	# 天空沿用同一张晴天 HDRI（与 atoll 同太阳方向），雾略浓一点给山谷纵深。
	"alpine": {
		"id": "alpine",
		"display": "alpine",
		"surface": "沥青路面",
		"weathers": ["day", "dawn", "sunset", "overcast", "night"],
		"weather": "day",
		"shots": [
			"res://assets/maps/alpine/alpine_shot_1.png",
			"res://assets/maps/alpine/alpine_shot_2.png",
			"res://assets/maps/alpine/alpine_shot_3.png",
		],
		"game_spawn": Vector3(-288.11, 92.37, -122.57),
		"game_yaw": -0.56659,
		"sky_hdri": "res://assets/textures/sky/kloofendal_48d_partly_cloudy_puresky/kloofendal_48d_partly_cloudy_puresky_4k.hdr",
		"sky_rotation": Vector3(0.0, 2.1, 0.0),
		"sky_energy": 0.7,
		"sky_top": Color(0.10, 0.35, 0.71),
		"sky_horizon": Color(0.64, 0.81, 0.93),
		"ground_horizon": Color(0.52, 0.78, 0.86),
		"ground_bottom": Color(0.04, 0.20, 0.32),
		"sun_rot": Vector3(-48.0, -32.0, 0.0),
		"sun_color": Color(1.0, 0.97, 0.90),
		"sun_energy": 1.20,
		"ambient": 0.45,
		"fog_color": Color(0.76, 0.86, 0.94),
		"fog_density": 0.00012,
		"exposure": 0.75,
		"water": {},
	},
	# 悬崖海岸地图 cliff：开放路线（非环形，起点到终点 ~4.83 km）的盘山崖道 —— 起点在
	# 西端崖台（z ~ 45 m），两段长上坡爬到垭口（z ~ 147 m），再两段下坡落到东端终点；
	# 7 个 15 m 发卡弯，外侧是海（全图仅 Water_Ocean 海面）、内侧是崖壁。
	# 海侧是石砌护墙（Parapet_Sea）+ 轮廓桩，山侧是波纹护栏 + 挡土墙；垭口有观景台，
	# 海岬近水处有灯塔，崖台上有 3 栋海岸石屋，海里有海蚀柱。海鸥按 atoll 的写法放在
	# 崖外海面上空（lateral 负值 = 行进方向左侧沿海侧 … 这里给左右两列）。
	# 天空沿用晴天 HDRI，雾比 alpine 淡一点（海面开阔，能见度高）。
	"cliff": {
		"id": "cliff",
		"display": "cliff",
		"surface": "沥青路面",
		"weathers": ["day", "dawn", "sunset", "overcast", "night"],
		"weather": "day",
		"shots": [
			"res://assets/maps/cliff/cliff_shot_1.png",
			"res://assets/maps/cliff/cliff_shot_2.png",
			"res://assets/maps/cliff/cliff_shot_3.png",
		],
		"game_spawn": Vector3(-498.86, 45.33, 477.46),
		"game_yaw": -1.85145,
		"sky_hdri": "res://assets/textures/sky/kloofendal_48d_partly_cloudy_puresky/kloofendal_48d_partly_cloudy_puresky_4k.hdr",
		"sky_rotation": Vector3(0.0, 2.1, 0.0),
		"sky_energy": 0.7,
		"sky_top": Color(0.10, 0.35, 0.71),
		"sky_horizon": Color(0.64, 0.81, 0.93),
		"ground_horizon": Color(0.52, 0.78, 0.86),
		"ground_bottom": Color(0.04, 0.20, 0.32),
		"sun_rot": Vector3(-48.0, -32.0, 0.0),
		"sun_color": Color(1.0, 0.97, 0.90),
		"sun_energy": 1.20,
		"ambient": 0.45,
		"fog_color": Color(0.74, 0.86, 0.94),
		"fog_density": 0.00009,
		"exposure": 0.75,
		"water": {},
		"birds": {
			"groups": 5,
			"lateral": [-64.0, -82.0, -70.0, -58.0, -76.0],
			"altitude": [24.0, 30.0, 22.0, 28.0, 26.0],
		},
	},
	# 东京城市夜景地图 tokyo：4.7 km 闭环（街头路网 + 高架首都高速，高架面 z = 11 m）。
	# 街面路线两侧有**可见护栏**（City_RaceBarrier：混凝土基座 + 红白板条 + 钢顶盖，正好压在
	# 碰撞条 COL_Barrier 的线上；高架段边界是桥上的混凝土护墙）；没有维修区 / 发车格 / 水面，
	# 也不放海鸥。楼房 258 栋 + 外圈环带 74 栋（19 套原型）+ 156 栋天际线剪影、三座地标
	# （TokyoTower / Skytree / City_Station）、街景（934 路灯 / 138 信号灯 / 90 售货机 /
	# 647 行道树 / 523 电线杆 + 495 跨电线 / 934 停放车 / 136 公交站 / 1256 街道小品）与
	# 4 个街块公园。
	# 夜景：不挂 HDRI（`sky_hdri` 空 → 程序化天空），默认档位是通用的 `night`（冷蓝夜空 +
	# 冷蓝环境光补光 + 车灯倍率；路面可见性由 night 档的曝光 / 补光 + `Terrain_City_Road`
	# 的亮乘色一起撑住），可选 sunset / dawn / overcast（弱光基调）+ `day`（白天：楼体和
	# 窗户程序化材质也要好看，见下面的 `weather_over`）。
	# `window_glow` 是窗户 shader 的室内灯系数（夜 1.0 / 日落 0.5 / 清晨 0.35 / 阴天 0.2 /
	# 白天 0），由 session 传给 `MapMaterials.apply(..., window_glow)`；它是**环境键**，
	# 所以跟着天气档走（WEATHERS 里各档有值），地图里给的是默认（= night 档）。
	# `glow` 是辉光强度，夜色档在 `weather_over.night` 里覆盖成 1.0 + `glow_threshold`
	# 1.10（打开辉光时亮窗芯 / 霓虹起小光晕，大面积白灯条压在阈值下），同时
	# `ssao_radius` / `ssao_intensity` 2.4（楼体尺度遮蔽）；辉光开关仍只听设置里的辉光项。
	# `art_spot2 = "high"` 是给 tools/capture_map_art.gd 的提示：第 2 张景色照拍高架段。
	"tokyo": {
		"id": "tokyo",
		"display": "tokyo",
		"surface": "沥青路面",
		"weathers": ["night", "sunset", "dawn", "overcast", "day"],
		"weather": "night",
		"shots": [
			"res://assets/maps/tokyo/tokyo_shot_1.png",
			"res://assets/maps/tokyo/tokyo_shot_2.png",
			"res://assets/maps/tokyo/tokyo_shot_3.png",
		],
		"game_spawn": Vector3(-560.0, 0.0, 217.998),
		"game_yaw": 0.0,
		"sky_hdri": "",
		"sky_rotation": Vector3(0.0, 0.0, 0.0),
		"sky_energy": 1.0,
		"sky_top": Color(0.03, 0.05, 0.11),
		"sky_horizon": Color(0.10, 0.15, 0.26),
		"ground_horizon": Color(0.07, 0.11, 0.18),
		"ground_bottom": Color(0.02, 0.03, 0.05),
		"sun_rot": Vector3(-38.0, -32.0, 0.0),
		"sun_color": Color(0.66, 0.78, 1.0),
		"sun_energy": 0.55,
		"ambient": 1.3,
		"fog_color": Color(0.08, 0.11, 0.18),
		"fog_density": 0.00022,
		"exposure": 1.25,
		"glow": 2.4,
		"window_glow": 1.0,
		"water": {},
		# 地图级「按天气覆盖」：叠在 WEATHERS[<档>] 之后（键仍受 WEATHER_ENV_KEYS 过滤）。
		# 通用的 `day` 档不写天空 / 太阳（沿用地图自己的），而 tokyo 自己的默认 env 是夜色，
		# 所以这里给白天写一套城市晴天的天空 / 太阳 / 雾 / 曝光（强光下窗户不发光、霓虹压一点）。
		"weather_over": {
			"day": {
				"sky_hdri": "",
				"sky_top": Color(0.20, 0.42, 0.78),
				"sky_horizon": Color(0.74, 0.84, 0.92),
				"ground_horizon": Color(0.62, 0.66, 0.68),
				"ground_bottom": Color(0.26, 0.28, 0.30),
				"sun_rot": Vector3(-52.0, -128.0, 0.0),
				"sun_color": Color(1.0, 0.94, 0.84),
				"sun_energy": 1.55,
				"ambient": 0.55,
				"fog_color": Color(0.70, 0.77, 0.85),
				"fog_density": 0.00020,
				"exposure": 0.95,
				"glow": 1.1,
				"headlight": 0.7,
				"rain_chance": 0.0,
				"rain": 0.0,
				"window_glow": 0.0,
				"vfog_density": 0.004,
				"vfog_albedo": Color(0.86, 0.90, 0.96),
				"vfog_anisotropy": 0.60,
				"vfog_length": 110.0,
				"vfog_ambient": 0.35,
			},
			# 通用档的体积雾密度（0.012–0.016）是给海面 / 山地的，城市图 100–300 m 内全是
			# 实心楼体，这个密度会把整片楼群糊成蓝雾（实测 200 m 外透过率 < 10%）。tokyo 各档
			# 一并压到很薄的一层，只留车灯 / 霓虹的光柱与空气感。
			"night": {
				"fog_density": 0.00026,
				"vfog_density": 0.0020,
				"vfog_ambient": 0.12,
				# 夜景写实（P3-C）：打开辉光时亮窗 / 霓虹起小光晕（阈值 1.10；亮窗档 / 霓虹
				# 能量见 LAMPS，大面积白灯条压在阈值下），楼体遮蔽半径放到 2.4 m（默认
				# 1.2 m 只够车体）。辉光开关仍由设置里的辉光项决定（默认关）。
				"glow": 1.0,
				"glow_threshold": 1.10,
				"ssao_radius": 2.4,
				"ssao_intensity": 2.4,
			},
			"sunset": {"vfog_density": 0.0022},
			"dawn": {"vfog_density": 0.0022},
			"overcast": {"vfog_density": 0.0020},
		},
		"art_spot2": "high",
		# 景色照机位微调（tools/capture_map_art.gd 读）：城市图楼房离中心线只有 9.5 m，
		# 默认 13 / 26..30 / 23 m 的侧向机位会钻进楼里，三个机位都收回到路面走廊内
		# （街面 ≤ 7 m、高架 ≤ 12 m，都在建筑避让距离之内）。
		"art_views": {
			"start_finish": {"side": 3.0, "height": 5.5},
			"causeway": {"side": 12.0, "height": 7.0},
			# 街面建筑净空 9.5 m：侧向机位必须收进走廊，不然镜头钻进楼里（白天楼体
			# 是实心墙，会整张拍成黑墙）
			"corner": {"side": 7.0, "height": 8.5},
		},
	},
}

## 天气预设表：选图页可选（图标 + 名字），session.gd 按「地图基础环境 ← 天气覆盖」建场景。
##
## 每张地图在 `TRACKS[<id>]["weathers"]` 里列出可用档位（从这张表按 id 挑），
## `"weather"` 是默认档。天气只覆盖环境（天空 / 太阳 / 雾 / 曝光 / 环境光 / 辉光）
## 与水面参数，不改地图几何。id 是通用的：同一套天气任何地图都能挂。
##
## 覆盖规则（见 `weather_env()` / `weather_water()`）：
##   - 环境只覆盖 `WEATHER_ENV_KEYS` 里的键（键名写错会被 test_model_map 挡下）；
##     其中 `"rain"`（0..1，下雨时的雨强）与 `"rain_chance"`（0..1，这一档的下雨概率）
##     不是 Environment 字段：每局开始时 session 掷一次骰子（`roll_rain`），掷中了才用
##     `"rain"` 建屏幕空间雨丝遮罩（`rain_overlay.gd`）+ 把 `MapMaterials.WET` 表湿化到
##     路面 + 水面 `rain_ripple` + 轮后水雾；没掷中就是干爽的这一档；
##   - 水面沿用 `TRACKS[<id>]["water"]` 的格式，按「地图 water ← 天气 water」逐材质、
##     逐键叠上去 —— 天气没写的键沿用地图 / MapMaterials.WATER 默认值。
##   - `day` 不写任何覆盖字段：沿用地图自己的天空（atoll 是晴天 HDRI）。地图自己的默认
##     env 不是白天的（tokyo 默认夜色）就在 `TRACKS[<id>]["weather_over"][<档>]` 里写
##     地图级覆盖（叠在天气档之后，键同样只认 WEATHER_ENV_KEYS）。
##
## 没有 HDRI 的天气（`"sky_hdri": ""`）走 `ProceduralSkyMaterial` 渐变（session.gd）：
## 太阳圆盘 / 地平线光晕由太阳方向自动生成，不用额外贴图。
const WEATHERS := {
	# 白天：晴天正午，沿用地图自己的 HDRI 天空与太阳（= 原来的 atoll 默认画面）
	"day": {
		"display": "Day",
		"icon": "res://assets/icons/weather/day.svg",
		# 晴天也有小概率飘一场弱太阳雨（25% 概率，雨强 0.35）
		"rain_chance": 0.25,
		"rain": 0.35,
		# 体积雾：正午只留一层极薄的水汽（几乎看不见，给海面一点空气感）
		"vfog_density": 0.0035,
		"vfog_albedo": Color(0.88, 0.93, 0.98),
		"vfog_anisotropy": 0.60,
		"vfog_length": 96.0,
		"vfog_ambient": 0.30,
		# 白天：楼下窗户不发光（只剩玻璃反光 + 百叶 / 窗帘）
		"window_glow": 0.0,
	},
	# 清晨：低角度的暖白太阳 + 偏粉的地平线，海面有一层薄雾
	"dawn": {
		"display": "Dawn",
		"icon": "res://assets/icons/weather/dawn.svg",
		"sky_hdri": "",
		"sky_top": Color(0.17, 0.29, 0.56),
		"sky_horizon": Color(0.92, 0.64, 0.50),
		"ground_horizon": Color(0.64, 0.55, 0.54),
		"ground_bottom": Color(0.06, 0.11, 0.19),
		"sun_rot": Vector3(-14.0, -32.0, 0.0),
		"sun_color": Color(1.0, 0.80, 0.66),
		"sun_energy": 1.05,
		"ambient": 0.40,
		"fog_color": Color(0.84, 0.78, 0.74),
		"fog_density": 0.00028,
		"exposure": 0.82,
		# 前照灯倍率（弱光档：车灯要能照出路面）
		"headlight": 2.2,
		# 清晨阵雨概率 30%，雨强 0.45
		"rain_chance": 0.30,
		"rain": 0.45,
		# 体积雾：清晨低太阳 + 暖色散射，海面一层金粉色薄雾
		"vfog_density": 0.016,
		"vfog_albedo": Color(0.95, 0.85, 0.80),
		"vfog_anisotropy": 0.68,
		"vfog_length": 140.0,
		"vfog_ambient": 0.40,
		# 清晨：室内还亮着灯，但比夜里收掉一多半
		"window_glow": 0.35,
		"water": {
			"Water_Lagoon": {
				"shallow": Color(0.22, 0.44, 0.52), "deep": Color(0.03, 0.12, 0.26),
				"sky_horizon": Color(0.82, 0.60, 0.54), "sky_zenith": Color(0.20, 0.32, 0.54),
				"refl_strength": 0.66,
			},
			"Water_Ocean": {
				"shallow": Color(0.12, 0.27, 0.40), "deep": Color(0.02, 0.07, 0.19),
				"sky_horizon": Color(0.78, 0.56, 0.50), "sky_zenith": Color(0.18, 0.30, 0.52),
				"refl_strength": 0.66,
			},
		},
	},
	# 日落：贴地平线的橙色太阳 + 紫蓝高空，海面映晚霞（水面数值已在 atoll 实拍验证）
	"sunset": {
		"display": "Sunset",
		"icon": "res://assets/icons/weather/sunset.svg",
		"sky_hdri": "",
		"sky_top": Color(0.16, 0.22, 0.46),
		"sky_horizon": Color(0.96, 0.56, 0.32),
		"ground_horizon": Color(0.74, 0.40, 0.24),
		"ground_bottom": Color(0.05, 0.06, 0.12),
		"sun_rot": Vector3(-9.0, -32.0, 0.0),
		"sun_color": Color(1.0, 0.56, 0.30),
		"sun_energy": 1.35,
		"ambient": 0.30,
		"fog_color": Color(0.86, 0.54, 0.36),
		"fog_density": 0.00024,
		"exposure": 0.85,
		# 前照灯倍率（弱光档：车灯要能照出路面）
		"headlight": 2.2,
		# 日落阵雨概率 30%，雨强 0.45
		"rain_chance": 0.30,
		"rain": 0.45,
		# 体积雾：日落橙色低角度光 + 高各向异性，逆光路段有光晕
		"vfog_density": 0.014,
		"vfog_albedo": Color(0.98, 0.84, 0.72),
		"vfog_anisotropy": 0.72,
		"vfog_length": 130.0,
		"vfog_ambient": 0.35,
		# 日落：天开始暗，窗灯亮起一半
		"window_glow": 0.5,
		"water": {
			"Water_Lagoon": {
				"shallow": Color(0.34, 0.42, 0.40), "deep": Color(0.05, 0.13, 0.24),
				"sky_horizon": Color(0.96, 0.62, 0.36), "sky_zenith": Color(0.26, 0.34, 0.58),
			},
			"Water_Ocean": {
				"shallow": Color(0.16, 0.30, 0.40), "deep": Color(0.02, 0.07, 0.18),
				"sky_horizon": Color(0.94, 0.58, 0.34), "sky_zenith": Color(0.24, 0.32, 0.56),
			},
		},
	},
	# 阴天：灰白低对比天空，偏弱的漫射光 + 更浓的雾，水面反光压低；
	# 下雨概率 80%（最高的一档）：掷中就按雨强 0.85 下大雨（雨丝 + 湿路面 + 水面雨点涟漪），
	# 没掷中就是干阴天（水面涟漪由 MapMaterials.apply 按本局实际雨强写，不在 water 里写死）
	"overcast": {
		"display": "Overcast",
		"icon": "res://assets/icons/weather/overcast.svg",
		"sky_hdri": "",
		"sky_top": Color(0.36, 0.40, 0.46),
		"sky_horizon": Color(0.56, 0.60, 0.64),
		"ground_horizon": Color(0.44, 0.48, 0.52),
		"ground_bottom": Color(0.09, 0.11, 0.13),
		"sun_rot": Vector3(-58.0, -32.0, 0.0),
		"sun_color": Color(0.86, 0.88, 0.92),
		"sun_energy": 0.50,
		"ambient": 0.46,
		"fog_color": Color(0.54, 0.58, 0.62),
		"fog_density": 0.00026,
		"exposure": 0.72,
		# 前照灯倍率（阴雨天车灯要能照出路面）
		"headlight": 2.0,
		"rain_chance": 0.80,
		"rain": 0.85,
		# 体积雾：阴雨灰冷、散射均匀（各向异性压低，别出现明显光柱）
		"vfog_density": 0.012,
		"vfog_albedo": Color(0.78, 0.82, 0.86),
		"vfog_anisotropy": 0.45,
		"vfog_length": 120.0,
		"vfog_ambient": 0.45,
		# 阴天：室内灯只在暗处微微透出来
		"window_glow": 0.2,
		"water": {
			"Water_Lagoon": {
				"shallow": Color(0.24, 0.42, 0.46), "deep": Color(0.05, 0.12, 0.18),
				"sky_horizon": Color(0.58, 0.62, 0.67), "sky_zenith": Color(0.30, 0.35, 0.42),
				"refl_strength": 0.62,
			},
			"Water_Ocean": {
				"shallow": Color(0.10, 0.23, 0.30), "deep": Color(0.025, 0.07, 0.13),
				"sky_horizon": Color(0.56, 0.60, 0.65), "sky_zenith": Color(0.28, 0.33, 0.40),
				"refl_strength": 0.62,
			},
		},
	},
	# 夜晚（全部地图共用，含 tokyo 的城市夜景）：深蓝夜空 + 冷蓝月光，水面映夜色。
	# 路面可见性靠三件事一起撑（只压曝光会黑成一片，实测驾驶视角深色沥青路面
	# sRGB 亮度只有 0.04）：
	#   1) 环境光改 AMBIENT_SOURCE_COLOR 的冷蓝补光（ambient 1.05 × (0.32, 0.38, 0.54)）
	#      —— 夜空本身在线性空间几乎为零（~0.005），靠 SKY 环境光在楼影 / 背光面照不出
	#      任何东西；城市图楼高 30–130 m，月光 38–42° 仰角也照不进街谷。
	#   2) 月光 0.65、曝光 1.32 —— 沥青纹理与标线看得清；LAMPS 的自发光能量按这个曝光
	#      配好（窗带 1.0–1.2、霓虹 2.2–2.4），ACES 下仍是彩色。
	#   3) 车灯 `headlight` 6.0（SpotLight 能量 4.0 → 24.0）：深色沥青 albedo 很低
	#      (~0.07 线性)，原来的 4.0 只能把车头前照出 ~0.02 的亮度，等于没开灯。
	"night": {
		"display": "Night",
		"icon": "res://assets/icons/weather/night.svg",
		"sky_hdri": "",
		"sky_top": Color(0.03, 0.05, 0.11),
		"sky_horizon": Color(0.10, 0.15, 0.26),
		"ground_horizon": Color(0.07, 0.11, 0.18),
		"ground_bottom": Color(0.02, 0.03, 0.05),
		"sun_rot": Vector3(-38.0, -32.0, 0.0),
		"sun_color": Color(0.66, 0.78, 1.0),
		"sun_energy": 0.65,
		"ambient": 1.05,
		"ambient_color": Color(0.32, 0.38, 0.54),
		"fog_color": Color(0.08, 0.11, 0.18),
		"fog_density": 0.00030,
		"exposure": 1.32,
		"headlight": 6.0,
		# 夜雨概率 35%，雨强 0.45
		"rain_chance": 0.35,
		"rain": 0.45,
		# 体积雾：夜里偏冷蓝的薄雾，车灯 / 尾灯的光柱在雾里打出来
		"vfog_density": 0.012,
		"vfog_albedo": Color(0.55, 0.62, 0.78),
		"vfog_anisotropy": 0.55,
		"vfog_length": 120.0,
		"vfog_ambient": 0.25,
		# 夜晚：窗灯全开（tokyo 城市夜景的主光源）
		"window_glow": 1.0,
		"water": {
			"Water_Lagoon": {
				"shallow": Color(0.03, 0.06, 0.10), "deep": Color(0.006, 0.018, 0.045),
				"sky_horizon": Color(0.035, 0.06, 0.11), "sky_zenith": Color(0.008, 0.016, 0.040),
				"absorb": 1.8, "depth_scale": 2.0,
				"refl_strength": 0.55,
			},
			"Water_Ocean": {
				"shallow": Color(0.02, 0.04, 0.075), "deep": Color(0.004, 0.012, 0.035),
				"sky_horizon": Color(0.03, 0.055, 0.10), "sky_zenith": Color(0.006, 0.014, 0.035),
				"absorb": 0.9, "depth_scale": 9.0,
				"refl_strength": 0.55,
			},
		},
	},
}

## 天气下拉顺序（选图页每个地图在自己 "weathers" 里的顺序为准，这里只是全局登记顺序）
const WEATHER_ORDER := ["day", "dawn", "sunset", "overcast", "night"]

## 天气预设允许覆盖的环境字段（= session.gd::_build_environment 读的那组字段）。
## 写错键名（如 sky_top_color）会被 test_model_map 挡下 —— 否则静默不生效。
## `"rain"`（0..1，下雨时的雨强）/ `"rain_chance"`（0..1，下雨概率）不在 Environment 上：
## session 每局掷骰（roll_rain）决定本局雨强 → 雨丝遮罩 + 湿路面 + 水面涟漪 + 轮后水雾。
## `"ambient_color"`（Color，可选）：给了就把环境光从 SKY 切成 AMBIENT_SOURCE_COLOR
## （颜色 × `ambient`）—— 夜空在线性空间几乎为零，靠 SKY 环境光照不亮背光 / 楼影；
## `"headlight"`（倍率，缺省 1.0）：前照灯 SpotLight 能量倍率（CarLights.SPOT_ENERGY ×
## 该值），暗天 / 夜景把车灯能量放大到能照出深色沥青。
## `"window_glow"`（0..1，缺省 1.0）：楼下窗户材质的发光系数（MapMaterials.WINDOW /
## building_window.gdshader 的 `glow` uniform）—— 夜 1.0 是室内灯，白天 0 只剩玻璃 +
## 百叶 / 窗帘 / 反光。只对有窗户 shader 材质的地图（tokyo）有意义。
const WEATHER_ENV_KEYS := [
	"sky_hdri", "sky_rotation", "sky_energy",
	"sky_top", "sky_horizon", "ground_horizon", "ground_bottom",
	"sun_rot", "sun_color", "sun_energy",
	"ambient", "ambient_color", "fog_color", "fog_density", "exposure", "glow",
	"headlight", "rain", "rain_chance", "window_glow",
	# 辉光细化 + 遮蔽尺度（session._build_environment / _apply_quality 读）：
	#   `glow_threshold`（HDR 阈值，缺省 0.95）：亮窗芯过阈才起光晕（辉光开关仍只听设置）。
	#   `ssao_radius` / `ssao_intensity`（缺省 1.2 / 2.0）：楼体大尺度遮蔽用。
	"glow_threshold", "ssao_radius", "ssao_intensity",
	# 体积雾（session._apply_quality 读；设置里关掉时整组不生效）
	"vfog_density", "vfog_albedo", "vfog_anisotropy", "vfog_length", "vfog_ambient",
]

const CAR_ORDER := ["gt1", "996", "f40", "model_y", "santana"]

## 车身配色方案（统一色板）。
##
## 车模车漆是名字以 `Paint_` 开头的 PBR 材质（911 GT1 是 Paint_SpeedYellow，
## 996 Turbo 是 Paint_LapisBlue_Metallic，F40 是 Paint_RossoCorsa，Model Y 是
## Paint_MidnightSilver_Metallic，桑塔纳是 Paint_MagicBlack_Metallic），换色 = 改
## 这份材质的 albedo_color，金属度 / 粗糙度 / 清漆保持不变。尾灯、玻璃、轮毂、
## 碳纤维等其它材质不受影响。
## 车漆色表：可换配色方案。每辆车色板的第一项「原厂配色」（factory）不在这里 ——
## 它的颜色来自 GLB 车模 Paint_ 材质的原始 albedo_color（由 PaintSettings.FACTORY
## 自动排在每车牌色第一位，CarModel.apply_paint({"factory": true}) 还原）。
## 各车 paint 字段只列原厂之外的可换方案。
const PAINT_SCHEMES := {
	"factory": {"label": "原厂配色"},
	"white": {"label": "珍珠白", "color": Color(1.0, 0.99, 0.97)},
	"silver": {"label": "流银", "color": Color(0.72, 0.75, 0.80)},
	"gray": {"label": "石墨灰", "color": Color(0.30, 0.32, 0.35)},
	"black": {"label": "曜石黑", "color": Color(0.06, 0.06, 0.08)},
	"red": {"label": "烈焰红", "color": Color(0.80, 0.10, 0.11)},
	"orange": {"label": "熔岩橙", "color": Color(0.90, 0.36, 0.06)},
	"yellow": {"label": "竞速黄", "color": Color(0.93, 0.74, 0.06)},
	"green": {"label": "墨绿", "color": Color(0.10, 0.38, 0.26)},
	"blue": {"label": "深海蓝", "color": Color(0.09, 0.22, 0.62)},
	"purple": {"label": "午夜紫", "color": Color(0.36, 0.14, 0.48)},
	"champagne": {"label": "香槟金", "color": Color(0.74, 0.63, 0.40)},
	"brown": {"label": "摩卡棕", "color": Color(0.35, 0.21, 0.13)},
}

## clutch_out_rpm 是离合器从滑磨过渡到完全锁止的发动机转速：GEVP 起步时离合
## 从怠速开始渐进接合，到这个转速完全锁止。扭矩偏弱的车用较低值，起步响应更快；
## 扭矩大的车保持较高值，避免低转直接锁止把发动机拖低。
##
## 车模来自 source/vehicles 建模导出的 GLB（`assets/vehicles/<资产>/exports/*.glb`），
## 用 CarModel.build 加载、CarModel.apply_paint 换漆；轮组枢轴、零件命名都保留。
##
## `driver` 是驾驶员角色的 GLB（`assets/characters/driver_casual/driver_<资产>.glb`）：
## 该车坐姿已烘成 rest pose、坐标就是车辆坐标，用 CarDriver.build 加载后挂在
## BodyModel 下（BodyModel 自带 Y 轴 180° 的朝向修正，角色不能再转一次）。
## 路径为空 = 该车不挂驾驶员（CarDriver.build 返回 null，session 照常运行）：
## F40 驾驶员兼容 2026-12-26 起暂缓，驾驶位人体工学后期重做后再填回路径。
const CARS := {
	"gt1": {
		"id": "gt1",
		"display": "911 GT1",
		"brand": "PORSCHE",
		"cn": "勒芒 GT1 街道版 · 四驱",
		"tagline": "3.6 L 双涡轮水平对置六缸 · 1120 kg",
		"glb": "res://assets/vehicles/911_gt1/exports/GT1_game.glb",
		"driver": "res://assets/characters/driver_casual/driver_911_gt1.glb",
		"thumb": "res://generated/ui/car_gt1.png",
		"plate": "RNFS 911",
		"mass": 1120.0,
		"front_weight": 0.42,
		"cog_offset": -0.24,
		"inertia_mult": 1.25,
		"max_torque": 560.0,
		"max_rpm": 7600.0,
		"gauge_speed_full": 330.0,
		"idle_rpm": 1100.0,
		"clutch_out_rpm": 3200.0,
		"gears": [3.1, 2.05, 1.5, 1.16, 0.95, 0.8],
		"final_drive": 3.35,
		"reverse_ratio": 5.4,
		"shift_time": 0.22,
		"front_split": 0.35,
		"drag": 0.341,
		"frontal_area": 1.9,
		"max_steer_deg": 31.0,
		"steering_speed": 4.4,
		"countersteer_speed": 9.5,
		"steer_decay": 0.14,
		"countersteer_assist": 0.75,
		"steer_exponent": 1.4,
		"front_spring": 0.14,
		"rear_spring": 0.18,
		"front_damping": 0.62,
		"rear_damping": 0.62,
		"front_rest": 0.5,
		"rear_rest": 0.5,
		"front_arb": 0.3,
		"rear_arb": 0.35,
		"contact_patch": 0.22,
		"braking_grip_mult": 1.4,
		"brake_decel": 14.0,
		"traction_control": 9.0,
		"wheel_to_body_torque": 1.0,
		"front_tire_width": 255.0,
		"rear_tire_width": 316.0,
		"front_wheel_mass": 16.0,
		"rear_wheel_mass": 20.0,
		"stiffness": {"Road": 10.0, "Dirt": 0.5, "Grass": 0.5},
		"cof": {"Road": 2.0, "Dirt": 1.4, "Grass": 1.0},
		"rolling": {"Road": 1.0, "Dirt": 2.0, "Grass": 4.0},
		"lateral_assist": {"Road": 0.05, "Dirt": 0.0, "Grass": 0.0},
		"long_ratio": {"Road": 1.0, "Dirt": 1.0, "Grass": 1.0},
		"collision_size": Vector3(1.7, 0.6, 4.25),
		"ride_height": 0.07,
		# 眼点**往车内侧挪 4 cm + 抬高到座椅基准**（2026-12-22 随新模型重调）。
		# 老模型里 GT1 的座舱又低又往后，座椅推算的眼点几乎贴着车顶内表面，
		# 上半屏全是车顶 / A 柱，所以当时把眼点压低 10 cm、往前挪 8 cm。
		# 新模型把温室顶棚整体抬高了 0.25 m（整车高 1.074 → 1.271 m），
		# 靠背也按肩线重做（顶沿 0.620 → 0.965 m），老微调不再需要。
		# 横向挪 4 cm 是为了躲开**安全带肩带**：模型里两条肩带都摆在驾驶员
		# 正前方（x = −0.30，与眼点重合），不挪的话低头就是一整块黄色挡在
		# 画面正中。横向不动会挡住仪表，抬高 4 cm 会让顶棚重新压下来。
		"cockpit_eye": Vector3(0.04, 0.0, 0.0),
		"paint": ["white", "silver", "gray", "black", "red", "orange", "yellow", "green", "blue", "purple", "champagne", "brown"],
		"collision_pos": Vector3(0.0, 0.58, 0.03),
		"stats": [0.92, 0.8, 0.9],
	},
	"996": {
		"id": "996",
		"display": "996 Turbo",
		"brand": "PORSCHE",
		"cn": "996 世代双涡轮宽体 · 四驱",
		"tagline": "3.6 L 双涡轮水平对置六缸 · 1540 kg",
		"glb": "res://assets/vehicles/996_turbo/exports/996_game.glb",
		"driver": "res://assets/characters/driver_casual/driver_996_turbo.glb",
		"thumb": "res://generated/ui/car_996.png",
		"plate": "RNFS 996",
		"mass": 1540.0,
		"front_weight": 0.42,
		"cog_offset": -0.2,
		"inertia_mult": 1.2,
		"max_torque": 560.0,
		"max_rpm": 7200.0,
		"gauge_speed_full": 305.0,
		"idle_rpm": 900.0,
		"clutch_out_rpm": 2000.0,
		"gears": [3.82, 2.2, 1.52, 1.14, 0.92, 0.815],
		"final_drive": 3.44,
		"reverse_ratio": 3.55,
		"shift_time": 0.22,
		"front_split": 0.2,
		"drag": 0.352,
		"frontal_area": 1.95,
		"max_steer_deg": 32.0,
		"steering_speed": 4.5,
		"countersteer_speed": 9.5,
		"steer_decay": 0.15,
		"countersteer_assist": 0.78,
		"steer_exponent": 1.4,
		"front_spring": 0.16,
		"rear_spring": 0.18,
		"front_damping": 0.6,
		"rear_damping": 0.6,
		"front_rest": 0.5,
		"rear_rest": 0.5,
		"front_arb": 0.3,
		"rear_arb": 0.3,
		"contact_patch": 0.22,
		"braking_grip_mult": 1.4,
		"brake_decel": 14.5,
		"traction_control": 8.0,
		"wheel_to_body_torque": 1.0,
		"front_tire_width": 235.0,
		"rear_tire_width": 305.0,
		"front_wheel_mass": 15.0,
		"rear_wheel_mass": 18.0,
		"stiffness": {"Road": 10.0, "Dirt": 0.5, "Grass": 0.5},
		"cof": {"Road": 2.0, "Dirt": 1.4, "Grass": 1.0},
		"rolling": {"Road": 1.0, "Dirt": 2.0, "Grass": 4.0},
		"lateral_assist": {"Road": 0.05, "Dirt": 0.0, "Grass": 0.0},
		"long_ratio": {"Road": 1.0, "Dirt": 1.0, "Grass": 1.0},
		"collision_size": Vector3(1.72, 0.62, 4.05),
		"ride_height": 0.04,
		# 眼点**压低** 3 cm（2026-12-22 随新模型重调）：新模型靠背按肩线重做，
		# 座椅推算的眼点比老模型高了 15 cm，照搬旧的「抬高 12 cm」会把眼点顶到
		# 仪表台上方，仪表整排滑出画面下沿 —— 压回老取景高度。
		"cockpit_eye": Vector3(0.0, -0.03, 0.0),
		"paint": ["white", "silver", "gray", "black", "red", "orange", "yellow", "green", "blue", "purple", "champagne", "brown"],
		"collision_pos": Vector3(0.0, 0.50, 0.03),
		"stats": [0.95, 0.8, 0.93],
	},
	"f40": {
		"id": "f40",
		"display": "F40",
		"brand": "FERRARI",
		"cn": "1987 中置 V8 双涡轮 · 后驱",
		"tagline": "3.0 L 双涡轮 V8 · 1369 kg",
		"glb": "res://assets/vehicles/f40/exports/F40_game.glb",
		# 驾驶员角色**暂缓**（2026-12-26）：F40 按六视图参考重构后内饰改成静态座舱，
		# 不再给参考驾驶者 Dr_170 让位（座舱压低 / 座椅后移 / 脚坑前移全部撤掉），
		# `driver_f40.glb` 已删除、姿态表移出 F40；驾驶位人体工学后期重做后再接回。
		# 空路径 = 这辆车这局不挂驾驶员（CarDriver.build 返回 null，session 跳过）。
		"driver": "",
		"thumb": "res://generated/ui/car_f40.png",
		"plate": "RNFS F40",
		"mass": 1369.0,
		"front_weight": 0.41,
		"cog_offset": -0.24,
		"inertia_mult": 1.22,
		"max_torque": 540.0,
		"max_rpm": 7700.0,
		"gauge_speed_full": 325.0,
		"idle_rpm": 900.0,
		"clutch_out_rpm": 2600.0,
		"gears": [3.36, 2.19, 1.55, 1.18, 0.96, 0.75],
		"final_drive": 3.9,
		"reverse_ratio": 3.5,
		"shift_time": 0.22,
		"front_split": 0.0,
		"drag": 0.316,
		"frontal_area": 1.85,
		"max_steer_deg": 32.0,
		"steering_speed": 4.4,
		"countersteer_speed": 9.5,
		"steer_decay": 0.14,
		"countersteer_assist": 0.75,
		"steer_exponent": 1.4,
		"front_spring": 0.14,
		"rear_spring": 0.16,
		"front_damping": 0.62,
		"rear_damping": 0.62,
		"front_rest": 0.5,
		"rear_rest": 0.5,
		"front_arb": 0.3,
		"rear_arb": 0.32,
		"contact_patch": 0.22,
		"braking_grip_mult": 1.4,
		"brake_decel": 14.0,
		"traction_control": 8.5,
		"wheel_to_body_torque": 1.0,
		"front_tire_width": 235.0,
		"rear_tire_width": 335.0,
		"front_wheel_mass": 15.0,
		"rear_wheel_mass": 19.0,
		"stiffness": {"Road": 10.0, "Dirt": 0.5, "Grass": 0.5},
		"cof": {"Road": 2.0, "Dirt": 1.4, "Grass": 1.0},
		"rolling": {"Road": 1.0, "Dirt": 2.0, "Grass": 4.0},
		"lateral_assist": {"Road": 0.05, "Dirt": 0.0, "Grass": 0.0},
		"long_ratio": {"Road": 1.0, "Dirt": 1.0, "Grass": 1.0},
		"collision_size": Vector3(1.72, 0.58, 4.2),
		"ride_height": 0.040,
		# 眼点**抬高 10 cm**（2026-12-26 随 F40 去驾驶员妥协的静态座舱重调）：
		# 座椅推算基准仍来自靠背顶（0.903 + 0.05 = 0.953 m），但座舱不再为
		# Dr_170 压低——坐垫抬回 0.238 m、方向盘轮心抬回 0.610 m（轮缘顶 0.787 m，
		# 略高于仪表台顶 0.7725 m）。留在基准高度（0.953）时视线会被抬高的
		# 轮缘挡住仪表盘下沿；抬到 1.053 m 后双大表完整露在轮缘上方，机位仍在
		# 顶棚内衬（内表面约 1.10 m）以下 4~5 cm。
		"cockpit_eye": Vector3(0.0, 0.10, 0.0),
		"paint": ["white", "silver", "gray", "black", "red", "orange", "yellow", "green", "blue", "purple", "champagne", "brown"],
		"collision_pos": Vector3(0.0, 0.52, 0.03),
		"stats": [0.94, 0.82, 0.96],
	},
	"model_y": {
		"id": "model_y",
		"display": "Model Y",
		"brand": "TESLA",
		"cn": "2020 长续航双电机 · 纯电四驱",
		"tagline": "双电机纯电 · 单速 · 2000 kg",
		"glb": "res://assets/vehicles/tesla_model_y/exports/ModelY_game.glb",
		"driver": "res://assets/characters/driver_casual/driver_tesla_model_y.glb",
		"thumb": "res://generated/ui/car_model_y.png",
		"plate": "RNFS MY1",
		"mass": 2000.0,
		"front_weight": 0.47,
		"cog_offset": -0.28,
		"inertia_mult": 1.35,
		"max_torque": 640.0,
		"max_rpm": 16000.0,
		"gauge_speed_full": 220.0,
		"idle_rpm": 700.0,
		"clutch_out_rpm": 1400.0,
		"gears": [1.0],
		"final_drive": 10.78,
		"reverse_ratio": 8.0,
		"shift_time": 0.15,
		"front_split": 0.4,
		"drag": 0.25,
		"frontal_area": 2.55,
		"max_steer_deg": 33.0,
		"steering_speed": 4.5,
		"countersteer_speed": 9.5,
		"steer_decay": 0.15,
		"countersteer_assist": 0.78,
		"steer_exponent": 1.4,
		"front_spring": 0.2,
		"rear_spring": 0.22,
		"front_damping": 0.6,
		"rear_damping": 0.6,
		"front_rest": 0.5,
		"rear_rest": 0.5,
		"front_arb": 0.3,
		"rear_arb": 0.32,
		"contact_patch": 0.22,
		"braking_grip_mult": 1.4,
		"brake_decel": 13.0,
		"traction_control": 9.5,
		"wheel_to_body_torque": 1.0,
		"front_tire_width": 255.0,
		"rear_tire_width": 255.0,
		"front_wheel_mass": 20.0,
		"rear_wheel_mass": 20.0,
		"stiffness": {"Road": 10.0, "Dirt": 0.5, "Grass": 0.5},
		"cof": {"Road": 2.0, "Dirt": 1.4, "Grass": 1.0},
		"rolling": {"Road": 1.0, "Dirt": 2.0, "Grass": 4.0},
		"lateral_assist": {"Road": 0.05, "Dirt": 0.0, "Grass": 0.0},
		"long_ratio": {"Road": 1.0, "Dirt": 1.0, "Grass": 1.0},
		"collision_size": Vector3(1.78, 0.72, 4.48),
		"ride_height": 0.0,
		# 眼点**压低** 5 cm、前后不再挪（2026-12-22 随新模型重调）：
		# 靠背按肩线重做后座椅推算的眼点高了 13 cm；轭式方向盘也整体
		# 后移了 0.183 m（够得着了），所以不用再把眼点往前挪 20 cm。
		"cockpit_eye": Vector3(0.0, -0.05, 0.0),
		"paint": ["white", "silver", "gray", "black", "red", "orange", "yellow", "green", "blue", "purple", "champagne", "brown"],
		"collision_pos": Vector3(0.0, 0.68, 0.03),
		"stats": [0.82, 0.7, 0.68],
	},
	"santana": {
		"id": "santana",
		"display": "Santana 2003",
		"brand": "VOLKSWAGEN",
		"cn": "2003 普桑 1.8L · 前驱",
		"tagline": "1.8 L 自然吸气四缸 · 1040 kg",
		"glb": "res://assets/vehicles/santana_2003/exports/Santana_game.glb",
		"driver": "res://assets/characters/driver_casual/driver_santana_2003.glb",
		"thumb": "res://generated/ui/car_santana.png",
		"plate": "RNFS SAN",
		"mass": 1040.0,
		"front_weight": 0.58,
		"cog_offset": -0.2,
		"inertia_mult": 1.35,
		"max_torque": 152.0,
		"max_rpm": 6200.0,
		"gauge_speed_full": 170.0,
		"idle_rpm": 850.0,
		"clutch_out_rpm": 1600.0,
		"gears": [3.455, 1.944, 1.286, 0.969, 0.8],
		"final_drive": 4.11,
		"reverse_ratio": 3.7,
		"shift_time": 0.28,
		"front_split": 1.0,
		"drag": 0.45,
		"frontal_area": 1.98,
		"max_steer_deg": 35.0,
		"steering_speed": 4.6,
		"countersteer_speed": 9.5,
		"steer_decay": 0.15,
		"countersteer_assist": 0.8,
		"steer_exponent": 1.4,
		"front_spring": 0.18,
		"rear_spring": 0.2,
		"front_damping": 0.62,
		"rear_damping": 0.62,
		"front_rest": 0.5,
		"rear_rest": 0.5,
		"front_arb": 0.25,
		"rear_arb": 0.25,
		"contact_patch": 0.22,
		"braking_grip_mult": 1.4,
		"brake_decel": 10.0,
		"traction_control": 8.0,
		"wheel_to_body_torque": 1.0,
		"front_tire_width": 195.0,
		"rear_tire_width": 195.0,
		"front_wheel_mass": 12.0,
		"rear_wheel_mass": 12.0,
		"stiffness": {"Road": 10.0, "Dirt": 0.5, "Grass": 0.5},
		"cof": {"Road": 2.0, "Dirt": 1.4, "Grass": 1.0},
		"rolling": {"Road": 1.0, "Dirt": 2.0, "Grass": 4.0},
		"lateral_assist": {"Road": 0.05, "Dirt": 0.0, "Grass": 0.0},
		"long_ratio": {"Road": 1.0, "Dirt": 1.0, "Grass": 1.0},
		"collision_size": Vector3(1.68, 0.62, 4.15),
		"ride_height": 0.0,
		# 眼点**压低** 4 cm（2026-12-22 随新模型重调）：靠背按肩线重做后
		# 座椅推算的眼点高了 12 cm，老的「抬高 8 cm」会把眼点顶到 1.30 m，
		# 上半屏整个被车顶 / 挡风玻璃上沿吃掉，路面只剩一条缝。
		"cockpit_eye": Vector3(0.0, -0.04, 0.0),
		"paint": ["white", "silver", "gray", "black", "red", "orange", "yellow", "green", "blue", "purple", "champagne", "brown"],
		"collision_pos": Vector3(0.0, 0.55, 0.03),
		"stats": [0.22, 0.35, 0.28],
	},
}

## 选图页列出来的地图 —— 全部是模型地图（assets/maps/<id>/）。
## 新地图往这里加一行 + 一个 assets/maps/<id>/ 目录即可。
const TRACK_ORDER := [
	"atoll",
	"alpine",
	"cliff",
	"tokyo",
]

const STAT_NAMES := ["动力", "操控", "极速"]

# ---------------------------------------------------------------- 天气

## 某张地图可选的天气 id 列表（TRACKS[<id>]["weathers"]；没配就退回 ["day"]）。
static func weathers_of(track_id: String) -> Array:
	var raw = TRACKS.get(track_id, {}).get("weathers", ["day"])
	if raw is Array and not (raw as Array).is_empty():
		return (raw as Array).duplicate()
	return ["day"]


## 某张地图的默认天气 id（TRACKS[<id>]["weather"]；没配或不在列表里就用列表第一项）。
static func default_weather(track_id: String) -> String:
	var list := weathers_of(track_id)
	var w := str(TRACKS.get(track_id, {}).get("weather", ""))
	if list.has(w):
		return w
	return str(list[0])


## 把请求的天气 id 收束成这张地图真的有的那一档：未知 / 空 → 地图默认天气。
static func resolve_weather(track_id: String, weather_id: String) -> String:
	if weathers_of(track_id).has(weather_id):
		return weather_id
	return default_weather(track_id)


## 天气预设（未知 id 返回空 dict）。
static func weather_def(weather_id: String) -> Dictionary:
	return WEATHERS.get(weather_id, {})


## 某档天气的下雨概率（0..1）。表里没写 `rain_chance` 的旧档位沿用旧行为：
## rain > 0 就必下（1.0），rain = 0 就永不下（0.0）。
static func rain_chance_of(weather_id: String) -> float:
	var w := weather_def(weather_id)
	if not w.has("rain_chance"):
		return 1.0 if float(w.get("rain", 0.0)) > 0.0 else 0.0
	return clampf(float(w["rain_chance"]), 0.0, 1.0)


## 某档天气下雨时的雨强（0..1；0 = 这档永远不下雨）。
static func rain_intensity_of(weather_id: String) -> float:
	return clampf(float(weather_def(weather_id).get("rain", 0.0)), 0.0, 1.0)


## 按一次均匀骰子 `roll`（0..1）算这局实际雨强：掷中（roll < 下雨概率）→ 该档 `rain`，
## 没掷中 / 该档不会下雨 → 0.0。纯函数，门禁 / 截图脚本也能直接调它拿确定结果。
static func roll_rain(weather_id: String, roll: float) -> float:
	var intensity := rain_intensity_of(weather_id)
	if intensity <= 0.0:
		return 0.0
	if roll < rain_chance_of(weather_id):
		return intensity
	return 0.0


## 合并后的环境参数：地图自己的字段 ← 天气预设覆盖 ← 地图级按天气覆盖
## （`TRACKS[<id>]["weather_over"][<档>]`，只覆盖 WEATHER_ENV_KEYS 里的键）。
## session.gd::_build_environment() 就按这份读天空 / 太阳 / 雾 / 曝光 / 环境光。
static func weather_env(track_id: String, weather_id: String) -> Dictionary:
	var out: Dictionary = TRACKS.get(track_id, {}).duplicate()
	var wid := resolve_weather(track_id, weather_id)
	var w := weather_def(wid)
	for key in w:
		if WEATHER_ENV_KEYS.has(key):
			out[key] = w[key]
	var over: Variant = TRACKS.get(track_id, {}).get("weather_over", {})
	if over is Dictionary:
		var ov: Variant = (over as Dictionary).get(wid, {})
		if ov is Dictionary:
			for key in (ov as Dictionary):
				if WEATHER_ENV_KEYS.has(key):
					out[key] = (ov as Dictionary)[key]
	return out


## 合并后的水面参数覆盖：地图 ["water"] ← 天气 ["water"]（按材质名、按键逐层叠上去）。
## 格式与 MapMaterials.apply(model, overrides) 一致，可直接传给它。
static func weather_water(track_id: String, weather_id: String) -> Dictionary:
	var out: Dictionary = {}
	_merge_water(out, TRACKS.get(track_id, {}).get("water", {}))
	_merge_water(out, weather_def(resolve_weather(track_id, weather_id)).get("water", {}))
	return out


static func _merge_water(dst: Dictionary, src: Dictionary) -> void:
	for mat_name in src:
		var mat_src: Dictionary = src[mat_name]
		if not dst.has(mat_name):
			dst[mat_name] = {}
		var mat_dst: Dictionary = dst[mat_name]
		for key in mat_src:
			mat_dst[key] = mat_src[key]
