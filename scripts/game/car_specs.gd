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
##     车身上抬，抬过头就插进翼子板（NFS5 车模的轮拱余量差别很大，gt1 前轮只剩
##     7.5 mm）。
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
## 余量（单位 m）：gt1 0.0075/0.0575、356_1 0.135/0.01、914 0.065/0.156、
## 996 0.0725/0.045、m5 0.0575/0.035。
##
## 车身离地高度（ride_height）：
## NFS5 车模的离地余量天差地别，gt1 的前扰流板静止时离地只有 31 mm，而车头在
## 2.41 m 外 —— 急刹点头 0.9° 就是 38 mm 下坠，落地压缩更深时前唇会直接插进
## 路面。抬车高是唯一的解：急刹点头由弹簧刚度决定（改刚度就改手感），缩短行程
## 也治不了。
##
## 抬车高的实现是**把轮子挂点往下挪同样的距离**（session.gd）：车身离地 X，
## 轮胎照样贴地，悬挂的静态长度、弹簧刚度、阻尼、CG 离地高度全都不变，操控零
## 影响。代价是胎顶相对翼子板下降 X —— 轮拱余量随之变大，所以实测余量
## （generated/arch_gaps.json）与胎壁压缩上限都要加上 ride_height。
##
## 取值：gt1 0.09 m（落地车壳余量 +8.6 mm、急刹 +61.9 mm），其余车 0。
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
##   cof —— 路面摩擦系数。它是**手感的横向抓地上限**，不是「真胎 μ」：
##     GEVP 的刷子胎在 0.4° 侧偏就贴到摩擦极限、峰后不回落，有效摩擦力
##     约等于 cof（胎宽修正只占 ~9%），极限横向加速度 ≈ cof × g，而且
##     高速时横摆角速度上限 = 横向 g ÷ 车速 —— 所以 cof 直接决定「快车
##     转不转得动」。
##     2026-12-18 两轮实测：按真胎 μ=1.05~1.35 给 → 0.75~1.1 g（gt1 1.07 g），
##     中低速就推头；折中到 1.9~2.4（gt1 2.4 ≈ 1.9 g）→ 280 km/h 横摆只有
##     0.27 rad/s，高速还是「转不动」。最终**恢复原来的 3.0/2.4/2.0**
##     （gt1 ≈ 2.4 g、280 km/h 横摆 0.33 rad/s），别再按真胎 μ 往下调。
##
##   long_ratio —— 纵向力能用多少摩擦圆。1.0 = 纵向可用满整个摩擦圆
##     （真胎就是这样）；原来的 0.5 是在补偿偏大的 cof。
##
##   brake_decel —— 刹车系统的目标减速度（m/s²），与轮胎摩擦系数无关。
##     刹车系统和胎摩擦是两回事：胎决定「最多能刹住多少」，刹车系统决定
##     「想刹多狠」。实际减速度取两者小的那个，实测 0.92~1.08 g。
##     （改之前刹车扭矩是从轮胎摩擦系数推出来的，改 cof 会连刹车一起改。）
##
## 改完这三项必须跑 `make probe` + `make bench` 复测 —— 手感和加速都会变。
##
## 各车目标值（tools/bench_perf.gd 实测，括号里是实车数据）：
##
##   车          0-100       极速         备注
##   gt1         3.33 s     327 km/h    实车 3.9 s / 310 km/h
##   356_1       7.30 s     199 km/h    1952 年老车，扭矩按实车 235 N·m
##   914         9.11 s     210 km/h    实车 9.0 s / 220 km/h
##   996         4.97 s     268 km/h    实车 5.3 s / 275 km/h
##   m5          5.24 s     259 km/h    实车 5.2 s / 250 km/h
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

const CAR_ORDER := ["gt1", "356_1", "914", "996", "m5"]
const TRACK_ORDER := [
	"autobahn", "alps", "canyon", "castle", "coastal", "farmland", "foothills",
	"forest", "industrial", "monaco1", "monaco2", "monaco3", "monaco4", "monaco5", "skidpad",
]

## 车身配色方案（**统一色板**，两代车模通用）。
##
## 两代车模的换色机制完全不同，这里把它们收敛到同一份色板：
##
## NFS5（gt1 / 356_1 / 914 / 996）
##   颜色是烘焙在 assets/page_N.png 图集里的，每辆车独一份，没有多套配色资源。
##   实测车漆区域是**中性白底**（gt1 214/232、356_1 214、914 216、996 210），
##   所以换色 = 对「涂装面」做乘法染色（贴图白 × 目标色），AO 暗部跟着一起变暗。
##   涂装面 = 资产里 paint: true 的 surface：构建时按 NFS5 article 的 flags & 1
##   拆出来的（Body / Roof / DoorOut / BackWindow / DoorWindow…），正是 NFS5 原版
##   「主涂装件」的集合 —— 尾翼、裙边、贴花这些副涂装件保持原色，与原版一致。
##
## NFS6（m5）
##   车身所有零件（车漆 / 内饰 / 底盘 / 灯罩）共用一张 skin 图集，
##   assets/NFS6_export/cars/m5/textures/skins/ 下有 9 套原生配色（skins.json 里
##   有名字和高光参数）。换色 = 换整张 skin 贴图，一次换掉整车（含内饰），
##   与原版一致。当前资产用的 skin.png 就等于 skin00（白）。
##
## color 是 NFS5 用的染色色，skin 是 NFS6 用的贴图名（NFS5 忽略）。
## 每辆车能选哪些看 CARS[id].paint。
const PAINT_SCHEMES := {
	"white": {"label": "珍珠白", "color": Color(1.0, 0.99, 0.97), "skin": "skin00"},
	"red": {"label": "烈焰红", "color": Color(0.80, 0.10, 0.11), "skin": "skin01"},
	"blue": {"label": "深海蓝", "color": Color(0.09, 0.22, 0.62), "skin": "skin03"},
	"green": {"label": "墨绿", "color": Color(0.10, 0.38, 0.26), "skin": "skin04"},
	"black": {"label": "曜石黑", "color": Color(0.06, 0.06, 0.08), "skin": "skin02"},
	"silver": {"label": "流银", "color": Color(0.72, 0.75, 0.80), "skin": "skin07"},
	"cop": {"label": "警车涂装", "color": Color(0.05, 0.05, 0.07), "skin": "skincop"},
}

## NFS6 车模的 skin 贴图目录（换配色 = 换这里的一张图）
const NFS6_SKIN_DIR := "res://assets/NFS6_export/cars/m5/textures/skins/"

## clutch_out_rpm 是离合器从滑磨过渡到完全锁止的发动机转速：GEVP 起步时离合
## 从怠速开始渐进接合，到这个转速完全锁止。低扭矩老车用较低值，起步响应更快；
## 扭矩大的车保持较高值，避免低转直接锁止把发动机拖低。
const CARS := {
	"gt1": {
		"id": "gt1",
		"display": "911 GT1",
		"brand": "PORSCHE",
		"cn": "勒芒 GT1 街道版 · 四驱",
		"tagline": "3.6 L 双涡轮水平对置六缸 · 1120 kg",
		"bin": "res://generated/gt1.car.bin",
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
		"drag": 0.33,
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
		"cof": {"Road": 3.0, "Dirt": 2.4, "Grass": 2.0},
		"rolling": {"Road": 1.0, "Dirt": 2.0, "Grass": 4.0},
		"lateral_assist": {"Road": 0.05, "Dirt": 0.0, "Grass": 0.0},
		"long_ratio": {"Road": 1.0, "Dirt": 1.0, "Grass": 1.0},
		"collision_size": Vector3(1.7, 0.6, 4.25),
		"ride_height": 0.09,
		"paint": ["red", "blue", "green", "black", "silver", "white"],
		"collision_pos": Vector3(0.0, 0.58, 0.03),
		"stats": [0.92, 0.8, 0.9],
	},
	"356_1": {
		"id": "356_1",
		"display": "356 1.5",
		"brand": "PORSCHE",
		"cn": "1952 经典轻量化 · 后驱",
		"tagline": "1.5 L 风冷水平对置四缸 · 940 kg",
		"bin": "res://generated/356_1.car.bin",
		"thumb": "res://generated/ui/car_356_1.png",
		"mass": 940.0,
		"front_weight": 0.44,
		"cog_offset": -0.22,
		"inertia_mult": 1.2,
		"max_torque": 230.0,
		"max_rpm": 6200.0,
		"idle_rpm": 900.0,
		"clutch_out_rpm": 2600.0,
		"gears": [3.6, 2.2, 1.5, 1.12, 0.88],
		"final_drive": 3.95,
		"reverse_ratio": 5.0,
		"shift_time": 0.25,
		"front_split": 0.0,
		"drag": 0.46,
		"frontal_area": 1.65,
		"max_steer_deg": 35.0,
		"steering_speed": 4.2,
		"countersteer_speed": 10.0,
		"steer_decay": 0.18,
		"countersteer_assist": 0.85,
		"steer_exponent": 1.5,
		"front_spring": 0.17,
		"rear_spring": 0.2,
		"front_damping": 0.5,
		"rear_damping": 0.5,
		"front_rest": 0.5,
		"rear_rest": 0.5,
		"front_arb": 0.25,
		"rear_arb": 0.25,
		"contact_patch": 0.2,
		"braking_grip_mult": 1.4,
		"brake_decel": 11.0,
		"traction_control": 8.0,
		"wheel_to_body_torque": 1.0,
		"front_tire_width": 176.0,
		"rear_tire_width": 176.0,
		"front_wheel_mass": 11.0,
		"rear_wheel_mass": 11.0,
		"stiffness": {"Road": 10.0, "Dirt": 0.5, "Grass": 0.5},
		"cof": {"Road": 3.0, "Dirt": 2.4, "Grass": 2.0},
		"rolling": {"Road": 1.0, "Dirt": 2.0, "Grass": 4.0},
		"lateral_assist": {"Road": 0.05, "Dirt": 0.0, "Grass": 0.0},
		"long_ratio": {"Road": 1.0, "Dirt": 1.0, "Grass": 1.0},
		"collision_size": Vector3(1.5, 0.56, 3.3),
		"ride_height": 0.0,
		"paint": ["red", "blue", "green", "black", "silver", "white"],
		"collision_pos": Vector3(0.0, 0.62, 0.03),
		"stats": [0.55, 0.72, 0.5],
	},
	"914": {
		"id": "914",
		"display": "914/4",
		"brand": "PORSCHE",
		"cn": "1974 经典 Targa · 后驱",
		"tagline": "1.8 L 风冷水平对置四缸 · 1111 kg",
		"bin": "res://generated/914.car.bin",
		"thumb": "res://generated/ui/car_914.png",
		"mass": 1111.0,
		"front_weight": 0.48,
		"cog_offset": -0.22,
		"inertia_mult": 1.2,
		"max_torque": 210.0,
		"max_rpm": 6300.0,
		"idle_rpm": 1000.0,
		"clutch_out_rpm": 1500.0,
		"gears": [3.091, 1.888, 1.318, 1.0, 0.758],
		"final_drive": 4.30,
		"reverse_ratio": 2.8,
		"shift_time": 0.25,
		"front_split": 0.0,
		"drag": 0.37,
		"frontal_area": 1.72,
		"max_steer_deg": 34.0,
		"steering_speed": 4.3,
		"countersteer_speed": 9.8,
		"steer_decay": 0.17,
		"countersteer_assist": 0.82,
		"steer_exponent": 1.45,
		"front_spring": 0.16,
		"rear_spring": 0.19,
		"front_damping": 0.55,
		"rear_damping": 0.55,
		"front_rest": 0.5,
		"rear_rest": 0.5,
		"front_arb": 0.26,
		"rear_arb": 0.26,
		"contact_patch": 0.21,
		"braking_grip_mult": 1.4,
		"brake_decel": 12.0,
		"traction_control": 7.0,
		"wheel_to_body_torque": 1.0,
		"front_tire_width": 185.0,
		"rear_tire_width": 205.0,
		"front_wheel_mass": 12.0,
		"rear_wheel_mass": 13.0,
		"stiffness": {"Road": 10.0, "Dirt": 0.5, "Grass": 0.5},
		"cof": {"Road": 3.0, "Dirt": 2.4, "Grass": 2.0},
		"rolling": {"Road": 1.0, "Dirt": 2.0, "Grass": 4.0},
		"lateral_assist": {"Road": 0.05, "Dirt": 0.0, "Grass": 0.0},
		"long_ratio": {"Road": 1.0, "Dirt": 1.0, "Grass": 1.0},
		"collision_size": Vector3(1.60, 0.56, 3.60),
		"ride_height": 0.0,
		"paint": ["red", "blue", "green", "black", "silver", "white"],
		"collision_pos": Vector3(0.0, 0.52, 0.05),
		"stats": [0.58, 0.76, 0.56],
	},
	"996": {
		"id": "996",
		"display": "911 Carrera",
		"brand": "PORSCHE",
		"cn": "996 第三代 · 后驱",
		"tagline": "3.4 L 风冷水平对置六缸 · 1066 kg",
		"bin": "res://generated/996.car.bin",
		"thumb": "res://generated/ui/car_996.png",
		"mass": 1066.0,
		"front_weight": 0.5,
		"cog_offset": -0.2,
		"inertia_mult": 1.2,
		"max_torque": 345.0,
		"max_rpm": 7300.0,
		"idle_rpm": 1000.0,
		"clutch_out_rpm": 1800.0,
		"gears": [3.82, 2.2, 1.52, 1.22, 1.02, 0.84],
		"final_drive": 3.82,
		"reverse_ratio": 3.55,
		"shift_time": 0.22,
		"front_split": 0.0,
		"drag": 0.285,
		"frontal_area": 1.85,
		"max_steer_deg": 33.0,
		"steering_speed": 4.6,
		"countersteer_speed": 9.5,
		"steer_decay": 0.15,
		"countersteer_assist": 0.78,
		"steer_exponent": 1.4,
		"front_spring": 0.15,
		"rear_spring": 0.17,
		"front_damping": 0.6,
		"rear_damping": 0.6,
		"front_rest": 0.5,
		"rear_rest": 0.5,
		"front_arb": 0.3,
		"rear_arb": 0.3,
		"contact_patch": 0.22,
		"braking_grip_mult": 1.4,
		"brake_decel": 13.0,
		"traction_control": 8.0,
		"wheel_to_body_torque": 1.0,
		"front_tire_width": 240.0,
		"rear_tire_width": 340.0,
		"front_wheel_mass": 14.0,
		"rear_wheel_mass": 18.0,
		"stiffness": {"Road": 10.0, "Dirt": 0.5, "Grass": 0.5},
		"cof": {"Road": 3.0, "Dirt": 2.4, "Grass": 2.0},
		"rolling": {"Road": 1.0, "Dirt": 2.0, "Grass": 4.0},
		"lateral_assist": {"Road": 0.05, "Dirt": 0.0, "Grass": 0.0},
		"long_ratio": {"Road": 1.0, "Dirt": 1.0, "Grass": 1.0},
		"collision_size": Vector3(1.66, 0.60, 3.95),
		"ride_height": 0.0,
		"paint": ["red", "blue", "green", "black", "silver", "white"],
		"collision_pos": Vector3(0.0, 0.48, 0.03),
		"stats": [0.82, 0.84, 0.8],
	},
	"m5": {
		# 2000 宝马 M5 (E39)：NFS6 导出模型；物理参数按实车数据（4.9 L V8 400 PS / 500 Nm / 1795 kg）。
		"id": "m5",
		"display": "M5",
		"brand": "BMW",
		"cn": "E39 高性能四门轿车 · 后驱",
		"tagline": "4.9 L V8 自然吸气 · 1795 kg",
		"bin": "res://generated/m5.car.bin",
		"thumb": "res://generated/ui/car_m5.png",
		"mass": 1795.0,
		"front_weight": 0.51,
		"cog_offset": -0.18,
		"inertia_mult": 1.18,
		"max_torque": 500.0,
		"max_rpm": 6600.0,
		"idle_rpm": 900.0,
		"clutch_out_rpm": 2200.0,
		"gears": [4.23, 2.52, 1.66, 1.22, 1.0, 0.83],
		"final_drive": 3.62,
		"reverse_ratio": 3.75,
		"shift_time": 0.22,
		"front_split": 0.0,
		"drag": 0.40,
		"frontal_area": 2.05,
		"max_steer_deg": 32.0,
		"steering_speed": 4.5,
		"countersteer_speed": 9.5,
		"steer_decay": 0.15,
		"countersteer_assist": 0.78,
		"steer_exponent": 1.4,
		"front_spring": 0.15,
		"rear_spring": 0.17,
		"front_damping": 0.58,
		"rear_damping": 0.58,
		"front_rest": 0.5,
		"rear_rest": 0.5,
		"front_arb": 0.28,
		"rear_arb": 0.3,
		"contact_patch": 0.22,
		"braking_grip_mult": 1.4,
		"brake_decel": 12.5,
		"traction_control": 8.0,
		"wheel_to_body_torque": 1.0,
		"front_tire_width": 245.0,
		"rear_tire_width": 275.0,
		"front_wheel_mass": 15.0,
		"rear_wheel_mass": 17.0,
		"stiffness": {"Road": 10.0, "Dirt": 0.5, "Grass": 0.5},
		"cof": {"Road": 3.0, "Dirt": 2.4, "Grass": 2.0},
		"rolling": {"Road": 1.0, "Dirt": 2.0, "Grass": 4.0},
		"lateral_assist": {"Road": 0.05, "Dirt": 0.0, "Grass": 0.0},
		"long_ratio": {"Road": 1.0, "Dirt": 1.0, "Grass": 1.0},
		"collision_size": Vector3(1.78, 0.64, 4.25),
		"ride_height": 0.0,
		"nfs6": true,
		"paint": ["red", "blue", "green", "black", "silver", "cop", "white"],
		"collision_pos": Vector3(0.0, 0.50, 0.03),
		"stats": [0.85, 0.74, 0.74],
	},
}

const STAT_NAMES := ["动力", "操控", "极速"]
