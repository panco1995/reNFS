class_name CarSpecs
extends RefCounted
## Static tuning data for the playable maps and cars.
##
## Spawn points come from the original NFS5 route data (see
## tools/extract_routes.mjs): the scenario files ship the exact start and
## finish lines of every track, and the heading is read off the road itself.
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
## 取值：gt1 0.09 m、996 0.05 m（两车都是低前唇，悬挂门禁实测抬这么多后，
## 落地与急刹时车壳最低点都在地面之上：gt1 落地 +28.8 mm，996 落地 +17.1 mm）；
## f40 / model_y / santana 同样按悬挂门禁实测取值（见各车 ride_height）。
##
## 动力与极速（max_torque / max_rpm / gears / final_drive / drag）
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

const TRACKS := {
	"autobahn": {
		"id": "autobahn",
		"display": "AUTOBAHN",
		"cn": "德国高速公路",
		"tagline": "三车道沥青长直道",
		"surface": "沥青路面",
		"map_bin": "res://generated/autobahn.map.bin",
		"thumb": "res://generated/ui/map_autobahn.png",
		"spawn": Vector3(1979.81, -37.16, -4019.92),
		"yaw": 1.5708,
		"finish": Vector3(3265.39, -37.28, -4085.93),
		"sky_top": Color(0.11, 0.30, 0.68),
		"sky_horizon": Color(0.62, 0.76, 0.90),
		"ground_horizon": Color(0.46, 0.49, 0.45),
		"ground_bottom": Color(0.14, 0.15, 0.12),
		"sun_rot": Vector3(-44.0, -38.0, 0.0),
		"sun_color": Color(1.0, 0.95, 0.86),
		"sun_energy": 1.05,
		"ambient": 0.75,
		"fog_color": Color(0.66, 0.77, 0.88),
		"fog_density": 0.00022,
		"exposure": 0.88,
	},
	"alps": {
		"id": "alps",
		"display": "ALPS",
		"cn": "阿尔卑斯山道",
		"tagline": "雪山松林 · 起伏山路",
		"surface": "积雪路面",
		"map_bin": "res://generated/alps.map.bin",
		"thumb": "res://generated/ui/map_alps.png",
		"spawn": Vector3(-101.83, 266.25, 1856.16),
		"yaw": -3.006,
		"finish": Vector3(163.20, 12.73, 5305.45),
		"sky_top": Color(0.10, 0.26, 0.62),
		"sky_horizon": Color(0.66, 0.79, 0.93),
		"ground_horizon": Color(0.62, 0.68, 0.74),
		"ground_bottom": Color(0.22, 0.26, 0.30),
		"sun_rot": Vector3(-38.0, -24.0, 0.0),
		"sun_color": Color(1.0, 0.97, 0.92),
		"sun_energy": 1.0,
		"ambient": 0.95,
		"fog_color": Color(0.74, 0.83, 0.93),
		"fog_density": 0.00030,
		"exposure": 0.86,
	},
	"canyon": {
		"id": "canyon",
		"display": "CANYON",
		"cn": "峡谷公路",
		"tagline": "沙岩峡谷 · 岩壁隧道",
		"surface": "沙岩路面",
		"map_bin": "res://generated/canyon.map.bin",
		"thumb": "res://generated/ui/map_canyon.png",
		"spawn": Vector3(-147.23, 165.11, 248.14),
		"yaw": 1.9585,
		"finish": Vector3(-4681.69, 45.32, 1284.96),
		"sky_top": Color(0.22, 0.40, 0.66),
		"sky_horizon": Color(0.80, 0.73, 0.60),
		"ground_horizon": Color(0.60, 0.53, 0.43),
		"ground_bottom": Color(0.26, 0.21, 0.16),
		"sun_rot": Vector3(-52.0, -96.0, 0.0),
		"sun_color": Color(1.0, 0.92, 0.78),
		"sun_energy": 1.15,
		"ambient": 0.85,
		"fog_color": Color(0.78, 0.72, 0.62),
		"fog_density": 0.00035,
		"exposure": 0.90,
	},
	"castle": {
		"id": "castle",
		"display": "CASTLE",
		"cn": "城堡赛道",
		"tagline": "石砌城墙 · 拱门庭院",
		"surface": "石板路面",
		"map_bin": "res://generated/castle.map.bin",
		"thumb": "res://generated/ui/map_castle.png",
		"spawn": Vector3(-138.11, -15.58, -651.42),
		"yaw": 3.0611,
		"finish": Vector3(-125.05, 17.03, 6775.70),
		"sky_top": Color(0.14, 0.30, 0.60),
		"sky_horizon": Color(0.85, 0.78, 0.66),
		"ground_horizon": Color(0.55, 0.50, 0.45),
		"ground_bottom": Color(0.22, 0.20, 0.18),
		"sun_rot": Vector3(-40.0, -60.0, 0.0),
		"sun_color": Color(1.0, 0.94, 0.82),
		"sun_energy": 1.10,
		"ambient": 0.80,
		"fog_color": Color(0.82, 0.80, 0.74),
		"fog_density": 0.00028,
		"exposure": 0.88,
	},
	"coastal": {
		"id": "coastal",
		"display": "COASTAL",
		"cn": "海岸公路",
		"tagline": "悬崖海角 · 礁石海堤",
		"surface": "沥青路面",
		"map_bin": "res://generated/coastal.map.bin",
		"thumb": "res://generated/ui/map_coastal.png",
		"spawn": Vector3(-73.08, 158.64, 372.10),
		"yaw": -1.5659,
		"finish": Vector3(2325.13, 61.12, -1783.27),
		"sky_top": Color(0.12, 0.34, 0.72),
		"sky_horizon": Color(0.72, 0.84, 0.92),
		"ground_horizon": Color(0.55, 0.60, 0.58),
		"ground_bottom": Color(0.20, 0.28, 0.30),
		"sun_rot": Vector3(-46.0, -120.0, 0.0),
		"sun_color": Color(1.0, 0.97, 0.90),
		"sun_energy": 1.10,
		"ambient": 0.90,
		"fog_color": Color(0.76, 0.85, 0.92),
		"fog_density": 0.00030,
		"exposure": 0.88,
	},
	"farmland": {
		"id": "farmland",
		"display": "FARMLAND",
		"cn": "农田赛道",
		"tagline": "麦田谷仓 · 开阔土路",
		"surface": "沙土路面",
		"map_bin": "res://generated/farmland.map.bin",
		"thumb": "res://generated/ui/map_farmland.png",
		"spawn": Vector3(-328.78, 81.99, -155.62),
		"yaw": 0.1939,
		"finish": Vector3(-3524.97, 109.17, 3373.52),
		"sky_top": Color(0.16, 0.32, 0.64),
		"sky_horizon": Color(0.80, 0.82, 0.74),
		"ground_horizon": Color(0.56, 0.54, 0.40),
		"ground_bottom": Color(0.24, 0.24, 0.16),
		"sun_rot": Vector3(-50.0, -70.0, 0.0),
		"sun_color": Color(1.0, 0.96, 0.86),
		"sun_energy": 1.10,
		"ambient": 0.90,
		"fog_color": Color(0.80, 0.82, 0.74),
		"fog_density": 0.00026,
		"exposure": 0.90,
	},
	"foothills": {
		"id": "foothills",
		"display": "FOOTHILLS",
		"cn": "丘陵小道",
		"tagline": "山脚缓坡 · 发卡弯",
		"surface": "沥青路面",
		"map_bin": "res://generated/foothills.map.bin",
		"thumb": "res://generated/ui/map_foothills.png",
		"spawn": Vector3(-431.23, 65.08, -335.48),
		"yaw": -1.4666,
		"finish": Vector3(1026.05, 230.29, 2465.45),
		"sky_top": Color(0.13, 0.30, 0.66),
		"sky_horizon": Color(0.84, 0.80, 0.70),
		"ground_horizon": Color(0.58, 0.55, 0.44),
		"ground_bottom": Color(0.24, 0.23, 0.18),
		"sun_rot": Vector3(-42.0, -80.0, 0.0),
		"sun_color": Color(1.0, 0.95, 0.85),
		"sun_energy": 1.05,
		"ambient": 0.88,
		"fog_color": Color(0.82, 0.80, 0.72),
		"fog_density": 0.00027,
		"exposure": 0.89,
	},
	"forest": {
		"id": "forest",
		"display": "FOREST",
		"cn": "森林小径",
		"tagline": "林间土路 · 树影落叶",
		"surface": "泥土路面",
		"map_bin": "res://generated/forest.map.bin",
		"thumb": "res://generated/ui/map_forest.png",
		"spawn": Vector3(-330.47, 55.88, -302.01),
		"yaw": -1.6601,
		"finish": Vector3(889.21, 100.03, 2254.72),
		"sky_top": Color(0.10, 0.26, 0.55),
		"sky_horizon": Color(0.66, 0.74, 0.62),
		"ground_horizon": Color(0.32, 0.38, 0.26),
		"ground_bottom": Color(0.12, 0.16, 0.10),
		"sun_rot": Vector3(-55.0, -110.0, 0.0),
		"sun_color": Color(0.96, 0.98, 0.86),
		"sun_energy": 0.90,
		"ambient": 0.75,
		"fog_color": Color(0.62, 0.70, 0.58),
		"fog_density": 0.00045,
		"exposure": 0.95,
	},
	"industrial": {
		"id": "industrial",
		"display": "INDUSTRIAL",
		"cn": "工业区",
		"tagline": "港口厂房 · 集装箱",
		"surface": "水泥路面",
		"map_bin": "res://generated/industrial.map.bin",
		"thumb": "res://generated/ui/map_industrial.png",
		"spawn": Vector3(-6470.89, 2.45, 3647.30),
		"yaw": -1.3998,
		"finish": Vector3(-132.21, 0.26, 220.98),
		"sky_top": Color(0.22, 0.24, 0.28),
		"sky_horizon": Color(0.62, 0.58, 0.52),
		"ground_horizon": Color(0.42, 0.40, 0.36),
		"ground_bottom": Color(0.16, 0.15, 0.14),
		"sun_rot": Vector3(-48.0, -140.0, 0.0),
		"sun_color": Color(1.0, 0.92, 0.80),
		"sun_energy": 1.00,
		"ambient": 0.80,
		"fog_color": Color(0.62, 0.60, 0.56),
		"fog_density": 0.00040,
		"exposure": 0.92,
	},
	"monaco1": {
		"id": "monaco1",
		"display": "MONACO I",
		"cn": "蒙地卡罗 I",
		"tagline": "海堤直角弯 · 蒙地卡罗",
		"surface": "沥青路面",
		"map_bin": "res://generated/monaco1.map.bin",
		"thumb": "res://generated/ui/map_monaco1.png",
		"spawn": Vector3(-183.95, 32.51, -325.16),
		"yaw": -1.8775,
		"finish": Vector3.ZERO,
		"sky_top": Color(0.10, 0.32, 0.78),
		"sky_horizon": Color(0.72, 0.84, 0.94),
		"ground_horizon": Color(0.62, 0.62, 0.58),
		"ground_bottom": Color(0.24, 0.30, 0.34),
		"sun_rot": Vector3(-50.0, -150.0, 0.0),
		"sun_color": Color(1.0, 0.98, 0.94),
		"sun_energy": 1.20,
		"ambient": 0.95,
		"fog_color": Color(0.76, 0.86, 0.94),
		"fog_density": 0.00022,
		"exposure": 0.86,
	},
	"monaco2": {
		"id": "monaco2",
		"display": "MONACO II",
		"cn": "蒙地卡罗 II",
		"tagline": "海堤直角弯 · 蒙地卡罗",
		"surface": "沥青路面",
		"map_bin": "res://generated/monaco2.map.bin",
		"thumb": "res://generated/ui/map_monaco2.png",
		"spawn": Vector3(-259.61, 32.68, -302.03),
		"yaw": 1.2198,
		"finish": Vector3.ZERO,
		"sky_top": Color(0.10, 0.32, 0.78),
		"sky_horizon": Color(0.72, 0.84, 0.94),
		"ground_horizon": Color(0.62, 0.62, 0.58),
		"ground_bottom": Color(0.24, 0.30, 0.34),
		"sun_rot": Vector3(-50.0, -150.0, 0.0),
		"sun_color": Color(1.0, 0.98, 0.94),
		"sun_energy": 1.20,
		"ambient": 0.95,
		"fog_color": Color(0.76, 0.86, 0.94),
		"fog_density": 0.00022,
		"exposure": 0.86,
	},
	"monaco3": {
		"id": "monaco3",
		"display": "MONACO III",
		"cn": "蒙地卡罗 III",
		"tagline": "海堤直角弯 · 蒙地卡罗",
		"surface": "沥青路面",
		"map_bin": "res://generated/monaco3.map.bin",
		"thumb": "res://generated/ui/map_monaco3.png",
		"spawn": Vector3(-182.74, 32.51, -324.95),
		"yaw": -0.8620,
		"finish": Vector3.ZERO,
		"sky_top": Color(0.10, 0.32, 0.78),
		"sky_horizon": Color(0.72, 0.84, 0.94),
		"ground_horizon": Color(0.62, 0.62, 0.58),
		"ground_bottom": Color(0.24, 0.30, 0.34),
		"sun_rot": Vector3(-50.0, -150.0, 0.0),
		"sun_color": Color(1.0, 0.98, 0.94),
		"sun_energy": 1.20,
		"ambient": 0.95,
		"fog_color": Color(0.76, 0.86, 0.94),
		"fog_density": 0.00022,
		"exposure": 0.86,
	},
	"monaco4": {
		"id": "monaco4",
		"display": "MONACO IV",
		"cn": "蒙地卡罗 IV",
		"tagline": "海堤直角弯 · 蒙地卡罗",
		"surface": "沥青路面",
		"map_bin": "res://generated/monaco4.map.bin",
		"thumb": "res://generated/ui/map_monaco4.png",
		"spawn": Vector3(-185.30, 32.61, -332.59),
		"yaw": -3.0778,
		"finish": Vector3.ZERO,
		"sky_top": Color(0.10, 0.32, 0.78),
		"sky_horizon": Color(0.72, 0.84, 0.94),
		"ground_horizon": Color(0.62, 0.62, 0.58),
		"ground_bottom": Color(0.24, 0.30, 0.34),
		"sun_rot": Vector3(-50.0, -150.0, 0.0),
		"sun_color": Color(1.0, 0.98, 0.94),
		"sun_energy": 1.20,
		"ambient": 0.95,
		"fog_color": Color(0.76, 0.86, 0.94),
		"fog_density": 0.00022,
		"exposure": 0.86,
	},
	"monaco5": {
		"id": "monaco5",
		"display": "MONACO V",
		"cn": "蒙地卡罗 V",
		"tagline": "海堤直角弯 · 蒙地卡罗",
		"surface": "沥青路面",
		"map_bin": "res://generated/monaco5.map.bin",
		"thumb": "res://generated/ui/map_monaco5.png",
		"spawn": Vector3(-212.49, -9.04, 103.57),
		"yaw": 1.2135,
		"finish": Vector3.ZERO,
		"sky_top": Color(0.10, 0.32, 0.78),
		"sky_horizon": Color(0.72, 0.84, 0.94),
		"ground_horizon": Color(0.62, 0.62, 0.58),
		"ground_bottom": Color(0.24, 0.30, 0.34),
		"sun_rot": Vector3(-50.0, -150.0, 0.0),
		"sun_color": Color(1.0, 0.98, 0.94),
		"sun_energy": 1.20,
		"ambient": 0.95,
		"fog_color": Color(0.76, 0.86, 0.94),
		"fog_density": 0.00022,
		"exposure": 0.86,
	},
	"skidpad": {
		"id": "skidpad",
		"display": "SKIDPAD",
		"cn": "甩尾练习场",
		"tagline": "标准圆场 · 轮胎护栏",
		"surface": "柏油场地",
		"map_bin": "res://generated/skidpad.map.bin",
		"thumb": "res://generated/ui/map_skidpad.png",
		"spawn": Vector3(-6.84, 0.00, -147.24),
		"yaw": -2.7028,
		"finish": Vector3(-6.81, 0.00, -144.49),
		"sky_top": Color(0.16, 0.32, 0.62),
		"sky_horizon": Color(0.74, 0.80, 0.86),
		"ground_horizon": Color(0.50, 0.52, 0.50),
		"ground_bottom": Color(0.20, 0.21, 0.20),
		"sun_rot": Vector3(-55.0, -60.0, 0.0),
		"sun_color": Color(1.0, 0.98, 0.94),
		"sun_energy": 1.10,
		"ambient": 0.90,
		"fog_color": Color(0.76, 0.80, 0.84),
		"fog_density": 0.00024,
		"exposure": 0.88,
	},
}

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
## 车模来自 reNFS-assets 导出的 GLB（`assets/vehicles/<资产>/exports/*.glb`），
## 用 CarModel.build 加载、CarModel.apply_paint 换漆；轮组枢轴、零件命名都保留。
const CARS := {
	"gt1": {
		"id": "gt1",
		"display": "911 GT1",
		"brand": "PORSCHE",
		"cn": "勒芒 GT1 街道版 · 四驱",
		"tagline": "3.6 L 双涡轮水平对置六缸 · 1120 kg",
		"glb": "res://assets/vehicles/911_gt1/exports/GT1_game.glb",
		"thumb": "res://generated/ui/car_gt1.png",
		"mass": 1120.0,
		"front_weight": 0.42,
		"cog_offset": -0.24,
		"inertia_mult": 1.25,
		"max_torque": 560.0,
		"max_rpm": 7600.0,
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
		"ride_height": 0.09,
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
		"thumb": "res://generated/ui/car_996.png",
		"mass": 1540.0,
		"front_weight": 0.42,
		"cog_offset": -0.2,
		"inertia_mult": 1.2,
		"max_torque": 560.0,
		"max_rpm": 7200.0,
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
		"ride_height": 0.05,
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
		"thumb": "res://generated/ui/car_f40.png",
		"mass": 1369.0,
		"front_weight": 0.41,
		"cog_offset": -0.24,
		"inertia_mult": 1.22,
		"max_torque": 540.0,
		"max_rpm": 7700.0,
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
		"ride_height": 0.06,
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
		"thumb": "res://generated/ui/car_model_y.png",
		"mass": 2000.0,
		"front_weight": 0.47,
		"cog_offset": -0.28,
		"inertia_mult": 1.35,
		"max_torque": 640.0,
		"max_rpm": 16000.0,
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
		"ride_height": 0.04,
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
		"thumb": "res://generated/ui/car_santana.png",
		"mass": 1040.0,
		"front_weight": 0.58,
		"cog_offset": -0.2,
		"inertia_mult": 1.35,
		"max_torque": 152.0,
		"max_rpm": 6200.0,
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
		"ride_height": 0.06,
		"paint": ["white", "silver", "gray", "black", "red", "orange", "yellow", "green", "blue", "purple", "champagne", "brown"],
		"collision_pos": Vector3(0.0, 0.55, 0.03),
		"stats": [0.22, 0.35, 0.28],
	},
}

const TRACK_ORDER := [
	"autobahn", "alps", "canyon", "castle", "coastal", "farmland", "foothills",
	"forest", "industrial", "monaco1", "monaco2", "monaco3", "monaco4", "monaco5", "skidpad",
]

const STAT_NAMES := ["动力", "操控", "极速"]
