class_name MapMaterials
extends RefCounted
## 模型地图的材质写实化：按 glb 里的材质**名字**把纯色材质换成带 PBR 贴图的材质。
##
## 模型地图（assets/maps/<id>/<id>.glb）只带纯色材质和顶点色（见 assets/maps/README.md
## 「已知取舍」）。这里在 Godot 侧补材质，不动 Blender 管线，改完直接截图对比：
##
## 1. **关掉「顶点色当 albedo」**（全部材质）。模型的顶点色是数据通道，不是颜色：
##    - 地形 `masks`：R=礁石权重、G=植被权重、B=0
##    - 植物 `Wind`：R=摆动幅度、G=高度比例、B=0
##    glb 没有顶点色语义，Godot 导入器一律 `vertex_color_use_as_albedo = true`，
##    于是 B 通道 0 把蓝色整个乘没：地形发黑发红、棕榈发黄绿。顶点色数据本身留在
##    网格上（水面 / 植被的 shader 以后还要读它）。
## 2. **主要材质换成贴图版**：albedo + 法线 + ORM（R=AO / G=粗糙度 / B=金属度）三张
##    图，来自 CC0 贴图集 `assets/textures/pbr/`（Poly Haven，见那里的 README）。
##    - 有米制 UV 的（路面 / 木桥面顶面：u = 横向米数、v = 沿路里程米数）走 UV 平铺；
##      木桥面侧面 / 底面 lat 恒定（u 不变）会拉成竖条，归 `Timber_Dark` 走三平面；
##    - 没 UV 的（地形 / 树干 / 茅草 / 礁石 / 护栏 / 路缘）走**世界空间三平面投影**
##      （triplanar），贴图密度按「米」统一，不依赖 UV、不拉伸。
## 3. **没有合适贴图的材质加噪声微变化**（NOISE 表）：保留 glb 原色 / 金属度 / 粗糙度，
##    只叠一层运行时生成的灰度噪声当 roughness_texture、噪声法线当 normal_texture，
##    同样走三平面。用来打破「整块光滑塑料」的观感（护栏镀锌钢、轮胎墙、路面油漆、
##    建筑屋顶 / 卷帘门 / 玻璃）。
##    没进表的材质保持 glb 原色（只做第 1 步）。

## 贴图集根目录：`<root><集名>/<集名>_{diff,nor_gl,arm}_1k.jpg`
const TEX_ROOT := "res://assets/textures/pbr/"

## 地形三层（glb 里按面分配的三个材质名）合成一套混合 shader（见 terrain_blend.gdshader）
const TERRAIN_SHADER := "res://scripts/game/terrain_blend.gdshader"
const TERRAIN_LAYERS := ["Terrain_Sand", "Terrain_Soil", "Terrain_ReefRock"]
## 三个层名 → shader uniform 前缀（最后一项是 shader 里的 `reef` 层）
const TERRAIN_UNIFORMS := {
	"Terrain_Sand": "sand", "Terrain_Soil": "soil", "Terrain_ReefRock": "reef",
}

## 山地地形三层（alpine）：草甸 / 裸岩 / 积雪 —— 共用 terrain_alpine.gdshader（无海面湿沙 / 焦散）
const TERRAIN_ALPINE_SHADER := "res://scripts/game/terrain_alpine.gdshader"
const TERRAIN_ALPINE_LAYERS := ["Terrain_Grass", "Terrain_Rock", "Terrain_Snow"]
## 三个层名 → shader uniform 前缀
const TERRAIN_ALPINE_UNIFORMS := {
	"Terrain_Grass": "grass", "Terrain_Rock": "rock", "Terrain_Snow": "snow",
}

## 悬崖海岸地形三层（cliff）：草甸 / 裸岩 / 干草 —— 共用同一套 terrain_alpine.gdshader，
## 第三层（干草）接在 shader 的 `snow_*` 槽上（mask 的 B 通道 → 干草）
const TERRAIN_CLIFF_LAYERS := ["Terrain_Grass", "Terrain_Rock", "Terrain_DryGrass"]
const TERRAIN_CLIFF_UNIFORMS := {
	"Terrain_Grass": "grass", "Terrain_Rock": "rock", "Terrain_DryGrass": "snow",
}

## 东京城市地形三层（tokyo）：街道沥青 / 人行道 / 公园 —— 共用同一套 terrain_alpine.gdshader。
## 顶点色 masks 是 R = 街道沥青、G = 人行道、B = 公园（见 source/maps/tokyo/scripts/terrain.py），
## shader 里固定按 G→grass_*、R→rock_*、B→snow_* 取权重，所以「人行道」接 grass 槽、
## 「街道沥青」接 rock 槽、「公园」接 snow 槽。
const TERRAIN_CITY_LAYERS := ["Terrain_City_Road", "Terrain_City_Pave", "Terrain_City_Park"]
const TERRAIN_CITY_UNIFORMS := {
	"Terrain_City_Road": "rock", "Terrain_City_Pave": "grass", "Terrain_City_Park": "snow",
}

## 水面 shader（见 water.gdshader）：glb 里的水面是一张 y=0 的平面网格 + 纯色材质
const WATER_SHADER := "res://scripts/game/water.gdshader"

## 植被 shader（见 foliage.gdshader）：单面薄片几何 + `Wind` 顶点色（R=摆动权重、G=高度比例）
const FOLIAGE_SHADER := "res://scripts/game/foliage.gdshader"

## 门架横幅 shader（见 banner.gdshader）：纯色 + 风吹摆动（只挂在 Sign_Gantry_*_Banner 实例上）
const BANNER_SHADER := "res://scripts/game/banner.gdshader"

## 鱼群游动 shader（见 reef_swim.gdshader）：整群巡游 + 逐鱼摆尾
const REEF_SWIM_SHADER := "res://scripts/game/reef_swim.gdshader"

## 珊瑚 / 贝壳程序化图案 shader（见 coral.gdshader）：脑纹 Voronoi / 扇面放射肋 /
## 鹿角节瘤 / 珠光虹彩（0 几何，花纹由局部坐标推出来）
const CORAL_SHADER := "res://scripts/game/coral.gdshader"

## 建筑窗户程序化 shader（见 building_window.gdshader）：室内灯光 / 百叶 / 窗帘 / 窗框 /
## 污渍 / 玻璃反光全由窗格 quad 的 UV + 顶点色推出来，并随天气 window_glow 收放
const WINDOW_SHADER := "res://scripts/game/building_window.gdshader"

## 混凝土外墙夜间 shader（见 city_wall.gdshader）：三平面贴图 + 夜间压暗 / 街道暖光渗出 /
## 竖向水渍 / 层间暗带 / 雨天湿化，全部乘天气 window_glow（0 白天 = 与旧材质一致）
const WALL_SHADER := "res://scripts/game/city_wall.gdshader"

## glb 材质名 → 贴图覆盖配置。
##
## - `tex`：贴图集目录名（assets/textures/pbr/<tex>/）
## - `map`："uv" 用网格自带的米制 UV（uv1_scale = 1/米）；"triplanar" 世界空间投影
## - `tile`：uv = Vector2(横向米数, 纵向米数)；triplanar = 一张贴图覆盖的米数（标量）
## - `tint`：albedo 乘色（sRGB，Godot 的 albedo_color 按 sRGB 转线性）。贴图本身的
##   平均色是「灯光下的材质色」，这里按原来的设计色往回收一点亮度 / 调一点色温。
## - `rough`：roughness = glb 原值 × 该倍率 × ORM 贴图 G 通道（默认 1.0）
## - `normal`：法线强度（默认 1.0）
const MATERIALS := {
	# --- 路面 / 桥面
	"Track_Asphalt": {
		"tex": "asphalt_04", "map": "uv", "tile": 3.2,
		"tint": Color(0.56, 0.56, 0.585), "rough": 0.9, "normal": 0.8,
	},
	"Track_Deck_Planks": {
		"tex": "weathered_brown_planks", "map": "uv", "tile": Vector2(2.4, 1.2),
		"tint": Color(0.95, 0.94, 0.92), "rough": 1.0, "normal": 0.8,
	},
	# --- 地形（无 UV，三平面投影）
	"Terrain_Sand": {
		"tex": "dense_sand", "map": "triplanar", "tile": 6.0,
		"tint": Color(1.03, 1.06, 1.03), "rough": 1.0, "normal": 0.55,
	},
	"Terrain_Soil": {
		"tex": "park_dirt", "map": "triplanar", "tile": 6.0,
		"tint": Color(0.88, 0.88, 0.84), "rough": 1.0, "normal": 0.8,
	},
	"Terrain_ReefRock": {
		"tex": "coral_ground_02", "map": "triplanar", "tile": 8.0,
		"tint": Color(0.64, 0.68, 0.68), "rough": 1.0, "normal": 0.8,
	},
	"Reef_Rock": {
		"tex": "coral_ground_02", "map": "triplanar", "tile": 1.6,
		"tint": Color(0.50, 0.52, 0.52), "rough": 1.0, "normal": 0.9,
	},
	# --- 山地地形三层（alpine：草甸 / 裸岩 / 积雪，无 UV，三平面投影）与花岗岩巨石
	"Terrain_Grass": {
		"tex": "aerial_grass_rock", "map": "triplanar", "tile": 13.0,
		"tint": Color(0.60, 0.84, 0.92), "rough": 1.0, "normal": 0.50,
	},
	"Terrain_Rock": {
		"tex": "rock_face_03", "map": "triplanar", "tile": 26.0,
		"tint": Color(0.70, 0.86, 1.14), "rough": 1.0, "normal": 1.05,
	},
	"Terrain_Snow": {
		"tex": "snow_02", "map": "triplanar", "tile": 20.0,
		"tint": Color(1.10, 1.11, 1.15), "rough": 1.0, "normal": 1.15,
	},
	"Rock_Granite": {
		"tex": "rock_08", "map": "triplanar", "tile": 2.6,
		"tint": Color(0.80, 0.92, 1.06), "rough": 1.0, "normal": 1.0,
	},
	# --- 悬崖海岸（cliff）：干草第三层 + 海岸岩石 + 石质护墙 / 灯塔 / 石屋 / 观景台
	"Terrain_DryGrass": {
		"tex": "aerial_grass_rock", "map": "triplanar", "tile": 13.0,
		"tint": Color(1.12, 0.94, 0.52), "rough": 1.0, "normal": 0.50,
	},
	"Rock_Coast": {
		"tex": "rock_08", "map": "triplanar", "tile": 3.0,
		"tint": Color(0.78, 0.72, 0.64), "rough": 1.0, "normal": 1.0,
	},
	"Prop_Stone_Parapet": {
		"tex": "concrete_wall_009", "map": "triplanar", "tile": 1.8,
		"tint": Color(0.88, 0.85, 0.79), "rough": 1.0, "normal": 1.10,
	},
	"Prop_Stone_Wall": {
		"tex": "concrete_wall_009", "map": "triplanar", "tile": 1.4,
		"tint": Color(0.70, 0.66, 0.60), "rough": 1.0, "normal": 1.15,
	},
	"Prop_CoastHouse_Wall": {
		"tex": "concrete_wall_009", "map": "triplanar", "tile": 2.2,
		"tint": Color(1.02, 0.99, 0.93), "rough": 1.0, "normal": 0.80,
	},
	"Prop_CoastHouse_Roof": {
		"tex": "concrete_wall_009", "map": "triplanar", "tile": 1.5,
		"tint": Color(0.80, 0.38, 0.21), "rough": 1.0, "normal": 0.90,
	},
	"Prop_Lookout_Deck": {
		"tex": "weathered_brown_planks", "map": "triplanar", "tile": 1.3,
		"tint": Color(0.82, 0.72, 0.58), "rough": 1.0, "normal": 0.90,
	},
	"Prop_Lighthouse_White": {
		"tex": "concrete_wall_009", "map": "triplanar", "tile": 2.4,
		"tint": Color(1.05, 1.04, 1.00), "rough": 1.0, "normal": 0.60,
	},
	"Prop_Lighthouse_Red": {
		"tex": "concrete_wall_009", "map": "triplanar", "tile": 2.4,
		"tint": Color(0.88, 0.17, 0.13), "rough": 1.0, "normal": 0.60,
	},
	"Prop_Lighthouse_Stone": {
		"tex": "rock_08", "map": "triplanar", "tile": 2.2,
		"tint": Color(0.72, 0.69, 0.64), "rough": 1.0, "normal": 1.00,
	},
	# --- 东京城市（tokyo）：街道 / 人行道 / 公园三层地形 + 混凝土城市构件（无 UV，三平面投影）
	# 街道沥青的乘色比其它图的路面（Track_Asphalt 0.56）亮得多：夜景里深色沥青
	# 线性 albedo 只有 ~0.07，街道又被楼群挡住月光，画面里会黑成一片（驾驶视角路面
	# sRGB 亮度 ~0.04）。乘色 0.90 → 线性 albedo ~0.19，路灯下读得出沥青纹理和标线，
	# 配合 CarSpecs night 档的冷蓝环境光补光（AMBIENT_SOURCE_COLOR）。
	"Terrain_City_Road": {
		"tex": "asphalt_04", "map": "triplanar", "tile": 7.0,
		"tint": Color(0.90, 0.91, 0.93), "rough": 1.0, "normal": 0.80,
	},
	"Terrain_City_Pave": {
		"tex": "concrete_wall_009", "map": "triplanar", "tile": 3.4,
		"tint": Color(0.74, 0.75, 0.78), "rough": 1.0, "normal": 1.00,
	},
	"Terrain_City_Park": {
		"tex": "aerial_grass_rock", "map": "triplanar", "tile": 9.0,
		"tint": Color(0.46, 0.66, 0.52), "rough": 1.0, "normal": 0.60,
	},
	"City_Concrete": {
		"tex": "concrete_wall_009", "map": "triplanar", "tile": 4.2,
		"tint": Color(0.66, 0.67, 0.70), "rough": 1.0, "normal": 1.10,
	},
	"City_Concrete_Dark": {
		"tex": "concrete_wall_009", "map": "triplanar", "tile": 4.2,
		"tint": Color(0.28, 0.29, 0.33), "rough": 1.0, "normal": 1.15,
	},
	"City_Concrete_Light": {
		"tex": "concrete_wall_009", "map": "triplanar", "tile": 4.2,
		"tint": Color(0.86, 0.86, 0.84), "rough": 1.0, "normal": 0.90,
	},
	"City_Pave": {
		"tex": "concrete_wall_009", "map": "triplanar", "tile": 2.6,
		"tint": Color(0.58, 0.59, 0.62), "rough": 1.0, "normal": 1.20,
	},
	"City_Parapet": {
		"tex": "concrete_wall_009", "map": "triplanar", "tile": 3.0,
		"tint": Color(0.70, 0.71, 0.73), "rough": 1.0, "normal": 1.10,
	},
	"City_Pier": {
		"tex": "concrete_wall_009", "map": "triplanar", "tile": 5.0,
		"tint": Color(0.50, 0.51, 0.54), "rough": 1.0, "normal": 1.10,
	},
	"City_Bridge": {
		"tex": "concrete_wall_009", "map": "triplanar", "tile": 6.0,
		"tint": Color(0.60, 0.61, 0.64), "rough": 1.0, "normal": 0.90,
	},
	# --- 山地隧道（alpine）：混凝土内衬 / 洞门：同一张混凝土贴图三平面，深色带做洞口修饰
	"Tunnel_Concrete": {
		"tex": "concrete_wall_009", "map": "triplanar", "tile": 5.0,
		"tint": Color(0.74, 0.77, 0.81), "rough": 1.0, "normal": 0.85,
	},
	"Tunnel_Concrete_Dark": {
		"tex": "concrete_wall_009", "map": "triplanar", "tile": 3.0,
		"tint": Color(0.46, 0.48, 0.52), "rough": 1.0, "normal": 0.95,
	},
	# 洞门混凝土外框：更冷更暗、贴图密度高一些，免得拱门糊成一整块米黄色
	"Tunnel_Portal": {
		"tex": "concrete_wall_009", "map": "triplanar", "tile": 2.6,
		"tint": Color(0.60, 0.63, 0.68), "rough": 1.0, "normal": 0.95,
	},
	# --- 山地路边布景（alpine scenery：木屋 / 牧场栅栏 / 草垛 / 原木堆 / 徒步路牌）
	"Prop_Chalet_Wall": {
		"tex": "weathered_brown_planks", "map": "triplanar", "tile": 1.6,
		"tint": Color(0.82, 0.70, 0.56), "rough": 1.0, "normal": 0.95,
	},
	"Prop_Chalet_Trim": {
		"tex": "weathered_brown_planks", "map": "triplanar", "tile": 0.9,
		"tint": Color(1.05, 1.00, 0.92), "rough": 1.0, "normal": 0.80,
	},
	"Prop_Chalet_Stone": {
		"tex": "concrete_wall_009", "map": "triplanar", "tile": 1.5,
		"tint": Color(0.62, 0.62, 0.60), "rough": 1.0, "normal": 1.00,
	},
	"Prop_Chalet_Roof": {
		"tex": "weathered_brown_planks", "map": "triplanar", "tile": 1.2,
		"tint": Color(0.42, 0.39, 0.37), "rough": 1.0, "normal": 1.00,
	},
	"Prop_Chalet_Door": {
		"tex": "weathered_brown_planks", "map": "triplanar", "tile": 1.0,
		"tint": Color(0.44, 0.34, 0.26), "rough": 1.0, "normal": 0.80,
	},
	"Prop_Fence_Wood": {
		"tex": "weathered_brown_planks", "map": "triplanar", "tile": 1.1,
		"tint": Color(0.86, 0.78, 0.66), "rough": 1.0, "normal": 0.90,
	},
	"Prop_Hay": {
		"tex": "reed_roof_04", "map": "triplanar", "tile": 1.4,
		"tint": Color(1.05, 0.96, 0.78), "rough": 1.0, "normal": 0.90,
	},
	"Prop_Log": {
		"tex": "weathered_brown_planks", "map": "triplanar", "tile": 0.7,
		"tint": Color(0.70, 0.60, 0.48), "rough": 1.0, "normal": 1.00,
	},
	"Prop_SignPost": {
		"tex": "weathered_brown_planks", "map": "triplanar", "tile": 0.8,
		"tint": Color(0.72, 0.62, 0.50), "rough": 1.0, "normal": 0.80,
	},
	# 针叶树干（Pine_Trunk 走 foliage shader 的三平面树皮分支，贴图 / 平铺 / 色调取自这里）
	"Pine_Trunk": {
		"tex": "palm_bark", "map": "triplanar", "tile": 0.75,
		"tint": Color(0.62, 0.52, 0.44), "rough": 1.0, "normal": 1.0,
	},
	# --- 木作
	"Timber": {
		"tex": "weathered_brown_planks", "map": "triplanar", "tile": 1.4,
		"tint": Color(1.0, 0.98, 0.95), "rough": 1.0, "normal": 0.8,
	},
	"Timber_Dark": {
		"tex": "weathered_brown_planks", "map": "triplanar", "tile": 1.1,
		"tint": Color(0.80, 0.78, 0.76), "rough": 1.0, "normal": 0.8,
	},
	# --- 植物 / 茅草
	"Palm_Trunk": {
		"tex": "palm_bark", "map": "triplanar", "tile": 0.9,
		"tint": Color(0.95, 0.93, 0.90), "rough": 1.0, "normal": 1.0,
	},
	"Villa_Thatch": {
		"tex": "reed_roof_04", "map": "triplanar", "tile": 1.6,
		"tint": Color(0.95, 0.93, 0.90), "rough": 1.0, "normal": 1.0,
	},
	# --- 赛道护栏 / 路缘（混凝土贴图 + 乘色，无 UV 走三平面）
	"Barrier_Concrete": {
		"tex": "concrete_wall_009", "map": "triplanar", "tile": 2.4,
		"tint": Color(0.96, 0.95, 0.92), "rough": 1.0, "normal": 0.8,
	},
	"Kerb_Red": {
		"tex": "concrete_wall_009", "map": "triplanar", "tile": 1.0,
		"tint": Color(0.62, 0.17, 0.13), "rough": 0.9, "normal": 0.7,
	},
	"Kerb_White": {
		"tex": "concrete_wall_009", "map": "triplanar", "tile": 1.0,
		"tint": Color(0.83, 0.81, 0.77), "rough": 0.9, "normal": 0.7,
	},
	# --- 维修区大楼 / 水上屋（无 UV，走三平面）
	"Pit_Wall": {
		"tex": "concrete_wall_009", "map": "triplanar", "tile": 2.4,
		"tint": Color(1.18, 1.15, 1.08), "rough": 1.0, "normal": 0.7,
	},
	"Villa_Wall_Cladding": {
		"tex": "weathered_brown_planks", "map": "triplanar", "tile": 1.4,
		"tint": Color(0.86, 0.74, 0.58), "rough": 1.0, "normal": 0.9,
	},
	"Villa_Door": {
		"tex": "weathered_brown_planks", "map": "triplanar", "tile": 1.0,
		"tint": Color(0.42, 0.32, 0.24), "rough": 1.0, "normal": 0.8,
	},
	"Villa_Trim": {
		"tex": "weathered_brown_planks", "map": "triplanar", "tile": 0.8,
		"tint": Color(0.58, 0.47, 0.37), "rough": 1.0, "normal": 0.8,
	},
	"Villa_Thatch_Dark": {
		"tex": "reed_roof_04", "map": "triplanar", "tile": 1.4,
		"tint": Color(0.62, 0.51, 0.37), "rough": 1.0, "normal": 1.0,
	},
}

## 噪声微变化材质（按 glb 材质名）：不换 albedo，保留 glb 原色 / 金属度 / 粗糙度。
## - `kind`：噪声档位（见 _make_surface_noise）：`steel` = 细颗粒镀锌钢，`soft` = 低频橡胶 / 漆面，
##   `ribbed` = 横向条纹（卷帘门 / 金属板，另外带一条条纹 albedo）
## - `tile`：一张噪声覆盖的米数（三平面）
## - `rough`：roughness = glb 原值 × 该倍率 × 噪声（噪声均值 ~0.5，所以倍率一般 > 1）
## - `normal`：噪声法线强度
## - `tint`：可选，覆盖 albedo_color（sRGB）；不给就保留 glb 原色
## - `metallic`：可选，覆盖 metallic（玻璃 / 金属板用；不给保留 glb 原值）
const NOISE := {
	"Barrier_Steel": {
		"kind": "steel", "tile": 0.8, "rough": 1.7, "normal": 0.15,
		"tint": Color(0.74, 0.75, 0.77),
	},
	"Barrier_TireWall": {
		"kind": "soft", "tile": 0.9, "rough": 1.9, "normal": 0.30,
	},
	"Barrier_TireWall_Band": {
		"kind": "soft", "tile": 0.9, "rough": 1.7, "normal": 0.28,
		"tint": Color(0.86, 0.85, 0.82),
	},
	"Track_Paint": {
		"kind": "soft", "tile": 1.2, "rough": 1.4, "normal": 0.10,
	},
	# --- 标牌（漆面板 / 文字漆面）：叠低频漆面磨损噪声 + 轻法线；不给 tint 的保留 glb 原色
	#     `Sign_Banner_White` 同时是门架横幅的共享基材质 —— `_apply_banner_sway` 会从它读
	#     albedo / roughness 当布面参数，所以这里不 tint（横幅底色不变）。
	"Sign_Banner_White": {
		"kind": "soft", "tile": 1.0, "rough": 1.35, "normal": 0.08,
	},
	"Sign_Board_Black": {
		"kind": "soft", "tile": 1.1, "rough": 1.5, "normal": 0.12,
		"tint": Color(0.055, 0.057, 0.062),
	},
	"Sign_Arrow_Yellow": {
		"kind": "soft", "tile": 0.9, "rough": 1.3, "normal": 0.10,
		"tint": Color(0.93, 0.69, 0.03),
	},
	"Sign_Text_Black": {
		"kind": "soft", "tile": 0.9, "rough": 1.4, "normal": 0.05,
		"tint": Color(0.06, 0.06, 0.065),
	},
	"Sign_Text_White": {
		"kind": "soft", "tile": 0.9, "rough": 1.35, "normal": 0.05,
	},
	# --- 贝壳（非珠光的 3 种：保留原色，叠轻噪声；珠光 / 珊瑚走 CORAL 表）
	"Shell_Conch": {
		"kind": "soft", "tile": 0.4, "rough": 1.3, "normal": 0.30,
	},
	"Shell_Scallop": {
		"kind": "soft", "tile": 0.4, "rough": 1.3, "normal": 0.35,
	},
	"Shell_Cowrie": {
		"kind": "soft", "tile": 0.3, "rough": 1.4, "normal": 0.16,
	},
	# --- 维修区大楼（屋顶金属板 / 条纹卷帘门 / 上层玻璃带 / 深色金属构件）
	"Pit_Trim": {
		"kind": "steel", "tile": 0.9, "rough": 1.35, "normal": 0.12,
		"metallic": 0.55, "tint": Color(0.27, 0.28, 0.30),
	},
	"Pit_Roof": {
		"kind": "soft", "tile": 2.0, "rough": 1.4, "normal": 0.25,
		"metallic": 0.25, "tint": Color(0.38, 0.39, 0.42),
	},
	"Pit_GarageDoor": {
		"kind": "ribbed", "tile": 1.2, "rough": 1.3, "normal": 1.0,
		"metallic": 0.35, "tint": Color(0.28, 0.29, 0.31),
	},
	"Pit_Glass": {
		"kind": "soft", "tile": 2.0, "rough": 1.6, "normal": 0.04,
		"metallic": 0.55, "tint": Color(0.34, 0.41, 0.47),
	},
	# --- 水上屋（深色反射玻璃）
	"Villa_Glass": {
		"kind": "soft", "tile": 1.0, "rough": 1.5, "normal": 0.04,
		"metallic": 0.52, "tint": Color(0.30, 0.36, 0.42),
	},
	# --- 山地路边布景（alpine scenery：雪杆漆面 / 路牌板 / 木屋玻璃）
	"Prop_SnowPole_Red": {
		"kind": "soft", "tile": 1.0, "rough": 1.35, "normal": 0.08,
	},
	"Prop_SnowPole_White": {
		"kind": "soft", "tile": 1.0, "rough": 1.35, "normal": 0.08,
	},
	"Prop_Sign_Yellow": {
		"kind": "soft", "tile": 1.0, "rough": 1.30, "normal": 0.06,
	},
	"Prop_Sign_White": {
		"kind": "soft", "tile": 1.0, "rough": 1.30, "normal": 0.06,
	},
	"Prop_Chalet_Glass": {
		"kind": "soft", "tile": 1.2, "rough": 1.5, "normal": 0.04,
		"metallic": 0.5, "tint": Color(0.20, 0.27, 0.34),
	},
	# --- 东京城市（tokyo）：玻璃幕墙 / 屋顶 / 钢构 / 塔身 / 招牌底板（都是无贴图的纯色件，
	#     只叠噪声与法线与金属度；不写 tint 的保留 palette 里的原色）
	"City_Glass": {
		"kind": "soft", "tile": 2.5, "rough": 1.4, "normal": 0.05, "metallic": 0.55,
	},
	"City_Glass_Blue": {
		"kind": "soft", "tile": 2.5, "rough": 1.4, "normal": 0.05, "metallic": 0.60,
	},
	"City_Roof": {
		"kind": "soft", "tile": 2.5, "rough": 1.4, "normal": 0.30, "metallic": 0.30,
	},
	"City_Steel": {
		"kind": "steel", "tile": 0.9, "rough": 1.35, "normal": 0.12,
	},
	"City_Tower_Steel": {
		"kind": "steel", "tile": 1.1, "rough": 1.35, "normal": 0.12,
	},
	"City_Tower_White": {
		"kind": "soft", "tile": 1.6, "rough": 1.35, "normal": 0.18,
	},
	"City_Tower_Red": {
		"kind": "soft", "tile": 1.6, "rough": 1.35, "normal": 0.18,
	},
	"City_Sign_Dark": {
		"kind": "soft", "tile": 1.4, "rough": 1.4, "normal": 0.10,
	},
	"City_Screen_Dark": {
		"kind": "soft", "tile": 2.0, "rough": 1.5, "normal": 0.06,
	},
	# --- 东京城市（tokyo）街具扩件：赛道护栏漆面 / 停放车漆面 / 路牌 / 街道家具
	#     （都是纯色件，叠 roughness 噪声 + 轻法线，保留 glb 原色）
	"City_Barrier_White": {
		"kind": "soft", "tile": 1.6, "rough": 1.15, "normal": 0.10, "metallic": 0.10,
	},
	"City_Barrier_Red": {
		"kind": "soft", "tile": 1.6, "rough": 1.15, "normal": 0.10, "metallic": 0.10,
	},
	"City_Barrier_Yellow": {
		"kind": "soft", "tile": 1.6, "rough": 1.15, "normal": 0.10, "metallic": 0.10,
	},
	"City_Car_White": {
		"kind": "soft", "tile": 1.5, "rough": 0.85, "normal": 0.05, "metallic": 0.45,
	},
	"City_Car_Black": {
		"kind": "soft", "tile": 1.5, "rough": 0.85, "normal": 0.05, "metallic": 0.55,
	},
	"City_Car_Silver": {
		"kind": "soft", "tile": 1.5, "rough": 0.85, "normal": 0.05, "metallic": 0.75,
	},
	"City_Car_Red": {
		"kind": "soft", "tile": 1.5, "rough": 0.85, "normal": 0.05, "metallic": 0.45,
	},
	"City_Car_Blue": {
		"kind": "soft", "tile": 1.5, "rough": 0.85, "normal": 0.05, "metallic": 0.45,
	},
	"City_Car_Green": {
		"kind": "soft", "tile": 1.5, "rough": 0.85, "normal": 0.05, "metallic": 0.45,
	},
	"City_Car_Taxi": {
		"kind": "soft", "tile": 1.5, "rough": 0.85, "normal": 0.05, "metallic": 0.40,
	},
	"City_RoadSign_Blue": {
		"kind": "soft", "tile": 1.2, "rough": 1.20, "normal": 0.08, "metallic": 0.20,
	},
	"City_RoadSign_Green": {
		"kind": "soft", "tile": 1.2, "rough": 1.20, "normal": 0.08, "metallic": 0.20,
	},
	"City_RoadSign_Yellow": {
		"kind": "soft", "tile": 1.2, "rough": 1.20, "normal": 0.08, "metallic": 0.20,
	},
	"City_Furniture_Light": {
		"kind": "soft", "tile": 1.6, "rough": 1.25, "normal": 0.20, "metallic": 0.10,
	},
}

## 鱼群游动材质（按 glb 材质名，见 reef_swim.gdshader）。
## Fish_School_* 的几何是静态的一群鱼，顶点数据（UV = 尾重 / 相位，COLOR = 鱼的侧向轴）
## 由 source/maps/lib/reef_kit.py::school_mesh 写入；这里按材质配游动参数（保留 glb 原色 /
## 粗糙度 / 金属度）：`spin` 整群巡游角速度（rad/s，负值反向）、`bob` 上下浮动幅度（m）、
## `wiggle` 摆尾幅度（m）、`rate` 摆尾频率（rad/s）。
const SWIM := {
	"Fish_Orange": {"spin": 0.055, "bob": 0.14, "wiggle": 0.020, "rate": 6.4},
	"Fish_Blue": {"spin": -0.048, "bob": 0.12, "wiggle": 0.018, "rate": 7.2},
	"Fish_Yellow": {"spin": 0.041, "bob": 0.16, "wiggle": 0.022, "rate": 5.8},
}

## 珊瑚 / 贝壳程序化图案材质（按 glb 材质名，见 coral.gdshader）。
## 0 几何：花纹全部由网格局部坐标推出来；保留 glb 原色 / 粗糙度 / 金属度
## （`_build_coral_material` 从 src 材质换算成线性传 `base_color` 等）。
## - `pattern`：0 = 脑纹 Voronoi 沟槽（Coral_Brain）、1 = 放射条纹（Coral_Fan_*）、
##   2 = 节瘤 / 分枝噪声（Coral_Staghorn_*）、3 = 珠光虹彩（nacre，无花纹）
## - `scale`：图案密度（局部空间倍率）；`groove`：沟槽压暗强度；`ridge`：隆起提亮强度
## - `accent`：隆起 / 条纹的提亮色（sRGB）；不给 = 原色提亮
## - `irid` / `irid_power`：虹彩强度 / Fresnel 指数（只对 pattern 3 有效）
const CORAL := {
	"Coral_Brain": {
		"pattern": 0, "scale": 1.0, "groove": 0.62, "ridge": 0.38,
		"accent": Color(0.62, 0.55, 0.34),
	},
	"Coral_Staghorn_Orange": {
		"pattern": 2, "scale": 1.0, "groove": 0.55, "ridge": 0.72,
		"accent": Color(1.0, 0.92, 0.78),
	},
	"Coral_Staghorn_Purple": {
		"pattern": 2, "scale": 1.0, "groove": 0.55, "ridge": 0.72,
		"accent": Color(0.92, 0.82, 1.0),
	},
	"Coral_Staghorn_Blue": {
		"pattern": 2, "scale": 1.0, "groove": 0.55, "ridge": 0.72,
		"accent": Color(0.88, 0.96, 1.0),
	},
	"Coral_Fan_Red": {
		"pattern": 1, "scale": 1.0, "groove": 0.58, "ridge": 0.55,
		"accent": Color(0.95, 0.55, 0.50),
	},
	"Coral_Fan_Purple": {
		"pattern": 1, "scale": 1.0, "groove": 0.58, "ridge": 0.55,
		"accent": Color(0.80, 0.55, 0.95),
	},
	"Shell_Nacre": {
		"pattern": 3, "irid": 0.62, "irid_power": 2.1,
	},
	"Shell_Nacre_Pink": {
		"pattern": 3, "irid": 0.58, "irid_power": 2.2,
	},
	"Shell_Cowrie_Lip": {
		"pattern": 3, "irid": 0.40, "irid_power": 2.4,
	},
}

## 水面材质参数（按 glb 材质名，见 water.gdshader）。
## `Water_Lagoon` = 礁盘内的浅水泻湖，`Water_Ocean` = 礁盘外的深海。
## 颜色是 sRGB（给 shader 前转成线性）；深度 / 平铺 / 带宽都是米。
## `absorb_rgb`（线性）：每米 RGB 吸收系数，透传背景按 exp(-深度 × absorb_rgb) 衰减；
## `sky_horizon` / `sky_zenith`（sRGB）：解析天空反射的渐变色；
## `refl_strength`：菲涅尔反射强度系数（0~1）。
##
## 表里是**默认值**（按 atoll 白天 HDRI 调的）。换不同天空的新地图不用改这张表：
## 在 `CarSpecs.TRACKS[<id>]["water"]` 里按材质名覆盖任意 WATER 键即可（部分覆盖也行，
## 没给的键沿用这里 / 下面的 WATER_DEFAULTS），由 `session.gd` 传给
## `MapMaterials.apply(model, overrides)`。例如日落天空：
##   "water": {
##       "Water_Ocean": {
##           "shallow": Color(0.20, 0.34, 0.42), "deep": Color(0.03, 0.09, 0.22),
##           "sky_horizon": Color(0.96, 0.62, 0.36), "sky_zenith": Color(0.26, 0.34, 0.58),
##       },
##   },
const WATER := {
	"Water_Lagoon": {
		"shallow": Color(0.20, 0.60, 0.58),   # 浅处：看得见沙底，偏青绿（太亮会把水下珊瑚洗白）
		"deep": Color(0.025, 0.28, 0.46),     # 深处：蒂芙尼蓝往深里走
		"absorb_rgb": Vector3(0.55, 0.18, 0.12),
		"depth_scale": 3.5,                   # shallow → deep 渐变的水深
		"absorb": 0.50,                       # alpha = 1 - exp(-深度 × absorb)；太高 2 m 就看不见礁石了
		"wave_tile": 9.0, "wave_tile_b": 31.0,
		"wave_strength": 0.40, "wave_speed": 0.35, "wave_warp": 2.2,
		"wave_amp": 0.16,
		"foam_width": 1.0, "foam_tile": 3.5,
		"foam_runup": 0.16, "foam_speed": 0.65, "crest_foam": 0.10,
		"refract": 0.06,
		"rough_min": 0.04, "rough_max": 0.20,
		"sky_horizon": Color(0.64, 0.78, 0.88), "sky_zenith": Color(0.17, 0.38, 0.66),
		"refl_strength": 0.85,
	},
	"Water_Ocean": {
		"shallow": Color(0.06, 0.38, 0.52),   # 礁石外沿的浅蓝
		"deep": Color(0.012, 0.07, 0.20),     # 深海
		"absorb_rgb": Vector3(0.50, 0.15, 0.09),
		"depth_scale": 16.0,
		"absorb": 0.34,
		"wave_tile": 16.0, "wave_tile_b": 58.0,
		"wave_strength": 0.85, "wave_speed": 0.45, "wave_warp": 4.0,
		"wave_amp": 0.12,
		"foam_width": 1.4, "foam_tile": 5.5,
		"foam_runup": 0.24, "foam_speed": 0.75, "crest_foam": 0.35,
		"refract": 0.035,
		"rough_min": 0.03, "rough_max": 0.24,
		"sky_horizon": Color(0.62, 0.77, 0.87), "sky_zenith": Color(0.16, 0.36, 0.64),
		"refl_strength": 0.85,
	},
}

## WATER 表未覆盖时的兜底默认值（shader 里同一套默认值；表的项 / 地图 override 按
## 「WATER_DEFAULTS ← WATER[材质名] ← 地图 override」的顺序叠上去）。
const WATER_DEFAULTS := {
	"shallow": Color(0.3, 0.7, 0.7),
	"deep": Color(0.02, 0.1, 0.2),
	"absorb_rgb": Vector3(0.42, 0.14, 0.09),
	"depth_scale": 5.0,
	"absorb": 0.5,
	"wave_tile": 10.0, "wave_tile_b": 30.0,
	"wave_strength": 0.4, "wave_speed": 0.4, "wave_warp": 2.5, "wave_amp": 0.16,
	"foam_width": 1.2, "foam_tile": 4.0,
	"foam_runup": 0.15, "foam_speed": 0.6, "crest_foam": 0.2,
	"refract": 0.04,
	"rough_min": 0.05, "rough_max": 0.20,
	"sky_horizon": Color(0.70, 0.83, 0.91), "sky_zenith": Color(0.20, 0.42, 0.68),
	"refl_strength": 0.85,
	"rain_ripple": 0.0,
}

## WATER 表键名 → water.gdshader uniform 名（没列出的同名直传）
const WATER_UNIFORMS := {
	"shallow": "shallow_color",
	"deep": "deep_color",
	"refract": "refract_amount",
}

## 值类型是 sRGB Color、要转成线性 Vector3 再传 shader 的键
const WATER_COLOR_KEYS := ["shallow", "deep", "sky_horizon", "sky_zenith"]

## 雨天湿化（本局 rain > 0 时由 `apply()` 叠在已建好的 StandardMaterial3D 上，不换 shader）：
## 材质名 → 湿化参数（全部按 rain 0..1 线性插值）：
## - `rough`：roughness 乘的倍率（湿了更光滑 → 天空 / 车灯倒影更亮）
## - `dark`：albedo 压暗比例（湿沥青 / 湿混凝土变深）
## - `clear`：清漆层强度（水膜高光，Godot BaseMaterial3D clearcoat；0 = 不开）
## - `clear_rough`：水膜粗糙度（越小越镜面）
## 没列出的材质保持原样（植被 / 玻璃 / 珊瑚 / 远处礁石等）。
const WET := {
	"Track_Asphalt": {"rough": 0.40, "dark": 0.34, "clear": 0.85, "clear_rough": 0.10},
	"Track_Paint": {"rough": 0.55, "dark": 0.16, "clear": 0.55, "clear_rough": 0.16},
	"Track_Deck_Planks": {"rough": 0.62, "dark": 0.30, "clear": 0.45, "clear_rough": 0.18},
	"Kerb_Red": {"rough": 0.55, "dark": 0.16, "clear": 0.40, "clear_rough": 0.18},
	"Kerb_White": {"rough": 0.55, "dark": 0.14, "clear": 0.40, "clear_rough": 0.18},
	"Barrier_Concrete": {"rough": 0.68, "dark": 0.24, "clear": 0.30, "clear_rough": 0.22},
	"Pit_Wall": {"rough": 0.72, "dark": 0.20, "clear": 0.28, "clear_rough": 0.22},
	# 东京城市（tokyo）：湿混凝土楼体 / 人行道 / 高架护墙 / 桥面 / 桥墩
	"City_Concrete": {"rough": 0.66, "dark": 0.22, "clear": 0.32, "clear_rough": 0.20},
	"City_Concrete_Dark": {"rough": 0.66, "dark": 0.22, "clear": 0.34, "clear_rough": 0.20},
	"City_Pave": {"rough": 0.62, "dark": 0.20, "clear": 0.40, "clear_rough": 0.18},
	"City_Parapet": {"rough": 0.68, "dark": 0.20, "clear": 0.28, "clear_rough": 0.22},
	"City_Bridge": {"rough": 0.66, "dark": 0.24, "clear": 0.32, "clear_rough": 0.20},
	"City_Pier": {"rough": 0.72, "dark": 0.20, "clear": 0.26, "clear_rough": 0.22},
	"City_Barrier_White": {"rough": 0.62, "dark": 0.14, "clear": 0.45, "clear_rough": 0.16},
	"City_Barrier_Red": {"rough": 0.62, "dark": 0.14, "clear": 0.45, "clear_rough": 0.16},
}


## 植被材质参数（按 glb 材质名，见 foliage.gdshader）：棕榈三件 + 灌木两件 +
## 阔叶树 / 芭蕉 / 露兜 / 沙草四件（Tree_Leaf / Banana_Leaf / Banana_Stem /
## Pandanus_Leaf / Grass_Blade）。
## - `mat`：指向 MATERIALS 表里的一条，用它的贴图走三平面（树干树皮）
## - `color` / `tip`：sRGB 底色 / 叶尖色（tip 按顶点色 R 混合，棕榈沿叶轴、灌木按叶片）
## - `backlight`：sRGB 透光色（逆光时阳光透过叶片）；不给就不透光
## - `sway`：摆动幅度（米，实际位移还要乘顶点色 R 的权重）；`speed`：阵风频率倍率
## - `cut`：alpha 轮廓档位（见 foliage.gdshader）：0 = 不裁（树干 / 椰子 / 茎），
##   1 = 菱形叶卡（棕榈小叶 / 灌木 / 阔叶树叶），2 = 条带叶（芭蕉 / 露兜 / 草叶）；
##   `cut_teeth`：锯齿数、`cut_serr`：齿深（0 = 光滑叶缘）、`cut_taper`：条带叶收尖指数
## - 叶片级细节（只给叶材质；树干 / 椰子 / 茎不写 = 0 关闭）：
##   `vein`：叶脉强度、`vein_count`：侧脉条数、`vein_width`：中脉半宽；
##   `dry`：枯边强度、`dry_tile`：枯边噪声米数；
##   `hue`：每叶色相 / 明度抖动幅度、`cell`：抖动分块米数（同一块 ≈ 同一片叶）
const FOLIAGE := {
	"Palm_Trunk": {
		"mat": "Palm_Trunk",       # palm_bark 贴图（三平面 0.9 m）
		"sway": 0.28, "speed": 0.9,
	},
	"Palm_Frond": {
		"color": Color(0.24, 0.45, 0.16), "tip": Color(0.46, 0.58, 0.20), "tip_mix": 1.0,
		"backlight": Color(0.34, 0.52, 0.14),
		"rough": 0.48, "spec": 0.45, "noise": 0.16, "noise_tile": 2.4,
		"sway": 0.28, "speed": 1.0,
		"cut": 1, "cut_teeth": 8.0, "cut_serr": 0.16, "cut_taper": 1.25,
		"vein": 0.40, "vein_count": 9.0, "vein_width": 0.14,
		"dry": 0.45, "dry_tile": 0.5, "hue": 0.20, "cell": 0.55,
	},
	"Palm_Coconut": {
		"color": Color(0.42, 0.37, 0.18), "tip_mix": 0.0,
		"rough": 0.65, "spec": 0.4, "noise": 0.12, "noise_tile": 1.2,
		"sway": 0.28, "speed": 0.9,
	},
	"Shrub_Leaf": {
		"color": Color(0.17, 0.37, 0.11), "tip": Color(0.36, 0.52, 0.16), "tip_mix": 0.9,
		"backlight": Color(0.30, 0.48, 0.12),
		"rough": 0.5, "spec": 0.45, "noise": 0.18, "noise_tile": 1.5,
		"sway": 0.05, "speed": 1.15,
		"cut": 1, "cut_teeth": 3.0, "cut_serr": 0.12, "cut_taper": 1.45,
		"vein": 0.34, "vein_count": 7.0, "vein_width": 0.16,
		"dry": 0.30, "dry_tile": 0.35, "hue": 0.24, "cell": 0.45,
	},
	"Shrub_Stem": {
		"color": Color(0.34, 0.26, 0.16), "tip_mix": 0.0,
		"rough": 0.7, "spec": 0.35, "noise": 0.12, "noise_tile": 1.2,
		"sway": 0.05, "speed": 1.15,
	},
	"Tree_Leaf": {
		"color": Color(0.18, 0.40, 0.13), "tip": Color(0.34, 0.52, 0.16), "tip_mix": 0.85,
		"backlight": Color(0.24, 0.44, 0.12),
		"rough": 0.5, "spec": 0.42, "noise": 0.18, "noise_tile": 1.4,
		"sway": 0.20, "speed": 0.85,
		"cut": 1, "cut_teeth": 4.0, "cut_serr": 0.12, "cut_taper": 1.40,
		"vein": 0.36, "vein_count": 8.0, "vein_width": 0.16,
		"dry": 0.34, "dry_tile": 0.4, "hue": 0.22, "cell": 0.55,
	},
	"Banana_Leaf": {
		"color": Color(0.24, 0.46, 0.14), "tip": Color(0.48, 0.62, 0.20), "tip_mix": 0.9,
		"backlight": Color(0.36, 0.54, 0.16),
		"rough": 0.42, "spec": 0.5, "noise": 0.14, "noise_tile": 1.8,
		"sway": 0.30, "speed": 1.05,
		"cut": 2, "cut_teeth": 6.0, "cut_serr": 0.30, "cut_taper": 0.55,
		"vein": 0.46, "vein_count": 18.0, "vein_width": 0.13,
		"dry": 0.50, "dry_tile": 0.45, "hue": 0.20, "cell": 1.0,
	},
	"Banana_Stem": {
		"color": Color(0.44, 0.48, 0.24), "tip_mix": 0.0,
		"rough": 0.6, "spec": 0.35, "noise": 0.12, "noise_tile": 1.2,
		"sway": 0.14, "speed": 1.05,
	},
	"Pandanus_Leaf": {
		"color": Color(0.22, 0.42, 0.18), "tip": Color(0.44, 0.56, 0.24), "tip_mix": 0.85,
		"backlight": Color(0.30, 0.48, 0.16),
		"rough": 0.45, "spec": 0.48, "noise": 0.15, "noise_tile": 1.6,
		"sway": 0.14, "speed": 1.1,
		"cut": 2, "cut_teeth": 14.0, "cut_serr": 0.25, "cut_taper": 0.95,
		"vein": 0.30, "vein_count": 20.0, "vein_width": 0.14,
		"dry": 0.40, "dry_tile": 0.4, "hue": 0.18, "cell": 0.45,
	},
	# --- 针叶树（alpine）：树干走三平面树皮，折叶枝卡（UV 菱形叶卡）走纯色 + cut 1
	"Pine_Trunk": {
		"mat": "Pine_Trunk",
		"sway": 0.10, "speed": 0.75,
	},
	"Pine_Needle": {
		"color": Color(0.10, 0.23, 0.10), "tip": Color(0.21, 0.36, 0.15), "tip_mix": 0.9,
		"backlight": Color(0.16, 0.30, 0.11),
		"rough": 0.62, "spec": 0.32, "noise": 0.20, "noise_tile": 1.2,
		"sway": 0.10, "speed": 0.8,
		"cut": 1, "cut_teeth": 5.0, "cut_serr": 0.16, "cut_taper": 1.45,
		"vein": 0.28, "vein_count": 9.0, "vein_width": 0.15,
		"dry": 0.26, "dry_tile": 0.4, "hue": 0.16, "cell": 0.8,
	},
	"Grass_Blade": {
		"color": Color(0.42, 0.46, 0.22), "tip": Color(0.66, 0.62, 0.32), "tip_mix": 0.9,
		"backlight": Color(0.48, 0.50, 0.22),
		"rough": 0.65, "spec": 0.35, "noise": 0.16, "noise_tile": 2.0,
		"sway": 0.10, "speed": 1.5,
		"cut": 2, "cut_teeth": 9.0, "cut_serr": 0.10, "cut_taper": 0.75,
		"vein": 0.20, "vein_count": 5.0, "vein_width": 0.16,
		"dry": 0.35, "dry_tile": 0.3, "hue": 0.28, "cell": 0.35,
	},
}


## 自发光材质（隧道顶灯）：glb 里只带占位色，这里给明确的发光颜色与强度。
const LAMPS := {
	"Tunnel_Lamp": {
		"albedo": Color(1.0, 0.93, 0.74), "emission": Color(1.0, 0.84, 0.52),
		"energy": 4.0, "rough": 0.35,
	},
	# 灯塔灯室（悬崖海岸图）：暖白自发光玻璃
	"Prop_Lighthouse_Lantern": {
		"albedo": Color(1.0, 0.95, 0.80), "emission": Color(1.0, 0.86, 0.58),
		"energy": 6.0, "rough": 0.30,
	},
	# --- 东京城市夜景（tokyo）：25 个自发光件，albedo / emission 色沿用
	#     source/maps/lib/palette.py 的 emission(r, g, b)，**能量在 Godot 侧压低**（亮窗带
	#     1.25..1.45、暗窗带 0.34..0.42、霓虹 2.0..2.4、路灯 2.8..3.0、信号 2.4..2.8、
	#     障碍灯 4.2、大面积白色灯条 1.0）：night 档曝光 1.32 下 ACES 会把 >1.5 的发光冲成
	#     纯白，压到这个量级窗带还看得出暖 / 冷 / 白的区别。
	#     亮窗带 + 霓虹的能量要刚好过夜色档的辉光阈值（glow_threshold 1.10）：亮窗芯 / 霓虹
	#     起小光晕，大面积白灯条（公交站棚 / 售货机）压在阈值以下不起团状雾。
	#     改夜景亮度只动这张表（glb 自带的 emission 会被覆盖）。
	#     楼宇窗带（暖 / 冷 / 白）
	#     亮档能量抬高到「窗芯能过辉光阈值（0.95 HDR）」：亮窗起 bloom，暗档（0.34–0.42）
	#     仍不过阈 —— 否则每扇窗一个亮度，夜里全像贴上去的灯箱（见 building_window.gdshader）
	"City_Window_Warm": {
		"albedo": Color(1.0, 0.86, 0.62), "emission": Color(1.0, 0.74, 0.38),
		"energy": 1.45, "rough": 0.30,
	},
	"City_Window_Cool": {
		"albedo": Color(0.82, 0.90, 1.0), "emission": Color(0.72, 0.84, 1.0),
		"energy": 1.32, "rough": 0.30,
	},
	"City_Window_White": {
		"albedo": Color(1.0, 0.96, 0.90), "emission": Color(1.0, 0.92, 0.78),
		"energy": 1.25, "rough": 0.30,
	},
	#     窗户暗档（窗帘 / 百叶 / 远处房间）+ 电视蓝光：跟亮档拉开层次，避免每扇窗一个亮度
	"City_Window_Warm_Dim": {
		"albedo": Color(0.55, 0.44, 0.30), "emission": Color(1.0, 0.68, 0.32),
		"energy": 0.42, "rough": 0.30,
	},
	"City_Window_Cool_Dim": {
		"albedo": Color(0.40, 0.46, 0.56), "emission": Color(0.62, 0.74, 0.95),
		"energy": 0.38, "rough": 0.30,
	},
	"City_Window_White_Dim": {
		"albedo": Color(0.50, 0.48, 0.44), "emission": Color(1.0, 0.88, 0.70),
		"energy": 0.34, "rough": 0.30,
	},
	"City_Window_TV": {
		"albedo": Color(0.26, 0.32, 0.48), "emission": Color(0.42, 0.58, 1.0),
		"energy": 0.75, "rough": 0.30,
	},
	#     霓虹招牌（侧招 / 店招）
	"City_Neon_Pink": {
		"albedo": Color(1.0, 0.30, 0.68), "emission": Color(1.0, 0.20, 0.62),
		"energy": 2.40, "rough": 0.35,
	},
	"City_Neon_Cyan": {
		"albedo": Color(0.25, 0.92, 1.0), "emission": Color(0.10, 0.88, 1.0),
		"energy": 2.40, "rough": 0.35,
	},
	"City_Neon_Yellow": {
		"albedo": Color(1.0, 0.86, 0.25), "emission": Color(1.0, 0.82, 0.15),
		"energy": 2.20, "rough": 0.35,
	},
	"City_Neon_Red": {
		"albedo": Color(1.0, 0.25, 0.20), "emission": Color(1.0, 0.14, 0.10),
		"energy": 2.40, "rough": 0.35,
	},
	"City_Neon_Green": {
		"albedo": Color(0.35, 1.0, 0.52), "emission": Color(0.22, 1.0, 0.42),
		"energy": 2.10, "rough": 0.35,
	},
	"City_Neon_Purple": {
		"albedo": Color(0.78, 0.45, 1.0), "emission": Color(0.72, 0.32, 1.0),
		"energy": 2.20, "rough": 0.35,
	},
	"City_Neon_Blue": {
		"albedo": Color(0.32, 0.52, 1.0), "emission": Color(0.20, 0.42, 1.0),
		"energy": 2.40, "rough": 0.35,
	},
	"City_Neon_White": {
		"albedo": Color(1.0, 0.95, 0.88), "emission": Color(1.0, 0.95, 0.88),
		"energy": 1.00, "rough": 0.35,
	},
	#     路灯（暖钠灯 / 冷白 LED）
	"City_Lamp_Warm": {
		"albedo": Color(1.0, 0.86, 0.60), "emission": Color(1.0, 0.80, 0.50),
		"energy": 3.00, "rough": 0.30,
	},
	"City_Lamp_Cool": {
		"albedo": Color(0.90, 0.95, 1.0), "emission": Color(0.86, 0.92, 1.0),
		"energy": 2.80, "rough": 0.30,
	},
	#     路口信号灯 / 楼顶航空障碍灯 / 地标塔身灯带 / 屋顶广告屏
	"City_Signal_Red": {
		"albedo": Color(1.0, 0.20, 0.14), "emission": Color(1.0, 0.12, 0.08),
		"energy": 2.80, "rough": 0.30,
	},
	"City_Signal_Green": {
		"albedo": Color(0.25, 1.0, 0.55), "emission": Color(0.12, 1.0, 0.45),
		"energy": 2.40, "rough": 0.30,
	},
	"City_Signal_Amber": {
		"albedo": Color(1.0, 0.72, 0.20), "emission": Color(1.0, 0.65, 0.10),
		"energy": 2.40, "rough": 0.30,
	},
	"City_Beacon_Red": {
		"albedo": Color(1.0, 0.16, 0.10), "emission": Color(1.0, 0.08, 0.05),
		"energy": 4.20, "rough": 0.30,
	},
	"City_Tower_Orange": {
		"albedo": Color(1.0, 0.55, 0.22), "emission": Color(1.0, 0.45, 0.12),
		"energy": 2.60, "rough": 0.35,
	},
	"City_Tower_Cyan": {
		"albedo": Color(0.50, 0.86, 1.0), "emission": Color(0.35, 0.80, 1.0),
		"energy": 2.30, "rough": 0.35,
	},
	"City_Screen_Cyan": {
		"albedo": Color(0.45, 0.88, 1.0), "emission": Color(0.35, 0.85, 1.0),
		"energy": 1.65, "rough": 0.35,
	},
	"City_Screen_Pink": {
		"albedo": Color(1.0, 0.45, 0.72), "emission": Color(1.0, 0.34, 0.62),
		"energy": 1.65, "rough": 0.35,
	},
	"City_Screen_Amber": {
		"albedo": Color(1.0, 0.78, 0.35), "emission": Color(1.0, 0.66, 0.28),
		"energy": 1.65, "rough": 0.35,
	},
}


## 建筑窗户程序化材质（按 glb 材质名，见 building_window.gdshader）。
## 0 贴图：室内灯光 / 百叶 / 窗帘 / 窗框 / 污渍 / 玻璃反光全由窗格 quad 的 UV + 顶点色推出来。
## - 7 个自发光窗材质沿用 LAMPS 的 emission / energy（`_build_window_material` 取 LAMPS 值）；
## - `City_Window_Dark` 是关灯的暗玻璃（未亮的窗格 / 白天幕墙），`energy` 固定 0；
## - `glass`：白天玻璃底色（sRGB，转线性后传 `glass_color`）；
## - `style`：强制室内样式（0 百叶 / 1 窗帘 / 2 天花灯 / 3 店面）；没写 = 跟窗格顶点色；
## - `tv`：电视亮带混合（只给 TV 材质）。
## 发光强度随天气 `window_glow`（`apply()` 的第 4 参，来自 CarSpecs 的 window_glow 环境键）
## 线性收放：夜 1.0 / 日落 0.5 / 阴天 0.2 / 白天 0。
const WINDOW := {
	"City_Window_Warm": {"glass": Color(0.10, 0.11, 0.13)},
	"City_Window_Cool": {"glass": Color(0.09, 0.11, 0.15)},
	"City_Window_White": {"glass": Color(0.11, 0.11, 0.12)},
	"City_Window_Warm_Dim": {"glass": Color(0.09, 0.10, 0.12)},
	"City_Window_Cool_Dim": {"glass": Color(0.08, 0.10, 0.14)},
	"City_Window_White_Dim": {"glass": Color(0.10, 0.10, 0.11)},
	"City_Window_TV": {"glass": Color(0.07, 0.09, 0.14), "style": 2.0, "tv": 1.0},
	"City_Window_Dark": {"glass": Color(0.08, 0.10, 0.13), "energy": 0.0},
}


## 夜间外墙压暗（按材质名 → window_glow = 1 时的 albedo 倍率）。
## tokyo 的 night 档用冷蓝环境光撑路面可见性（ambient 1.05），而混凝土反照率是沥青的
## 4 倍多 —— 楼体墙面会整片被染成浅蓝，比亮着的窗户还抢眼。窗灯全开时按这张表把
## **建筑外墙**乘暗（warm 的窗灯 / 霓虹才显出来），白天 window_glow = 0 完全不压。
## 路面 / 人行道 / 护栏 / 街具不在此列（它们的亮度由 night 档的环境光与车灯一起撑）。
## 三件混凝土（见 WALL）改走 city_wall.gdshader，倍率由 shader 的 `night_dim` 用同一份
## 数值；剩下三件玻璃 / 屋顶仍是 StandardMaterial3D，在 apply() 里乘 albedo。
const NIGHT_DIM := {
	"City_Concrete": 0.34, "City_Concrete_Dark": 0.34, "City_Concrete_Light": 0.38,
	"City_Glass": 0.55, "City_Glass_Blue": 0.55, "City_Roof": 0.40,
}


## 走 city_wall.gdshader 的混凝土外墙（贴图 / 平铺 / 乘色 / 法线强度沿用 MATERIALS 表，
## 夜 dim 用 NIGHT_DIM，雨天湿化用 WET）。只列这三件：玻璃幕墙 / 屋顶仍是噪声材质。
const WALL := ["City_Concrete", "City_Concrete_Dark", "City_Concrete_Light"]


## 把整张地图模型的材质换成写实版（原地改 `model` 下各 MeshInstance3D 的网格材质）。
## `overrides`：可选的地图级材质参数覆盖（`CarSpecs.TRACKS[<id>]["water"]`）：
##   材质名 → WATER 表的键 → 新值（如 `{"Water_Ocean": {"sky_horizon": Color(...)}}`）。
## `rain`：本局实际雨强（session.rain，0..1）；> 0 时把 WET 表里的路面 / 路缘 / 混凝土湿化
##   （roughness 降低 + albedo 压暗 + 清漆层水膜高光）+ 水面 `rain_ripple` 设成 rain，0 完全不动。
## `window_glow`：天气的窗户发光系数（CarSpecs 环境键 `window_glow`，0 = 白天 / 1 = 夜）：
##   写进 WINDOW 表每个窗户材质的 `glow` uniform（缺省 1.0，旧调用不变）。
## 返回命中 MATERIALS 表的材质个数（给加载日志 / 门禁看）。
static func apply(model: Node, overrides: Dictionary = {}, rain: float = 0.0,
		window_glow: float = 1.0) -> int:
	for om in overrides:
		if not WATER.has(om):
			push_warning("MapMaterials: water override names unknown material '%s'" % om)
	var meshes := _unique_meshes(model)
	# --- 第一遍：收 glb 原材质；顺手把「顶点色当 albedo」全关掉
	var sources := {}  ## glb 材质名 → glb 原材质
	for mesh in meshes:
		for i in mesh.get_surface_count():
			var src := mesh.surface_get_material(i) as StandardMaterial3D
			# 没有材质 / 不是 StandardMaterial3D（glb 导出的就是它）都不动
			if src == null or String(src.resource_name).is_empty():
				continue
			sources[String(src.resource_name)] = src
			if src.vertex_color_use_as_albedo:
				src.vertex_color_use_as_albedo = false

	# --- 第二遍：按名字造替换材质
	var built := {}  ## glb 材质名 → 替换后的材质（没命中表的保持原材质）
	var terrain: ShaderMaterial = null
	var terrain_layers: Array = []
	if _has_all(sources, TERRAIN_LAYERS):
		terrain = _build_terrain_material(sources)
		terrain_layers = TERRAIN_LAYERS
	elif _has_all(sources, TERRAIN_ALPINE_LAYERS):
		terrain = _build_terrain_alpine_material(sources)
		terrain_layers = TERRAIN_ALPINE_LAYERS
	elif _has_all(sources, TERRAIN_CLIFF_LAYERS):
		terrain = _build_terrain_alpine_material(sources, TERRAIN_CLIFF_LAYERS,
			TERRAIN_CLIFF_UNIFORMS, "Terrain_Cliff")
		terrain_layers = TERRAIN_CLIFF_LAYERS
	elif _has_all(sources, TERRAIN_CITY_LAYERS):
		terrain = _build_terrain_alpine_material(sources, TERRAIN_CITY_LAYERS,
			TERRAIN_CITY_UNIFORMS, "Terrain_City")
		terrain_layers = TERRAIN_CITY_LAYERS
	# 水面：波浪法线 / 泡沫噪声是运行时生成的（NoiseTexture2D），两张水面材质共用
	var water_noise := {}  ## 懒加载：只有模型里真的有水面材质才生成
	# 植被：叶片用的世界空间斑驳噪声，也是运行时生成
	var foliage_noise: Texture2D = null
	# 噪声微变化材质：粗糙度噪声 + 法线噪声，同上懒加载
	var surface_noise := {}
	var textured := 0
	for mat_name in sources:
		if terrain != null and terrain_layers.has(mat_name):
			built[mat_name] = terrain
			textured += 1
		elif WATER.has(mat_name):
			if water_noise.is_empty():
				water_noise = _make_water_noise()
			var w_ov: Dictionary = overrides.get(mat_name, {})
			built[mat_name] = _build_water_material(mat_name, water_noise, w_ov)
		elif FOLIAGE.has(mat_name):
			if foliage_noise == null:
				foliage_noise = _noise_tex(7104, 0.05, 256, false, 0.0, 3)
			built[mat_name] = _build_foliage_material(mat_name, sources[mat_name], foliage_noise)
			textured += 1
		elif SWIM.has(mat_name):
			built[mat_name] = _build_swim_material(mat_name, sources[mat_name])
			textured += 1
		elif CORAL.has(mat_name):
			built[mat_name] = _build_coral_material(mat_name, sources[mat_name])
			textured += 1
		elif WALL.has(mat_name):
			built[mat_name] = _build_wall_material(mat_name, sources[mat_name], window_glow)
			textured += 1
		elif WINDOW.has(mat_name):
			built[mat_name] = _build_window_material(mat_name, sources[mat_name], window_glow)
			textured += 1
		elif LAMPS.has(mat_name):
			built[mat_name] = _build_lamp_material(mat_name, sources[mat_name])
			textured += 1
		elif NOISE.has(mat_name):
			if surface_noise.is_empty():
				surface_noise = _make_surface_noise()
			built[mat_name] = _build_noise_material(mat_name, sources[mat_name], surface_noise)
			textured += 1
		elif MATERIALS.has(mat_name):
			built[mat_name] = _build_material(mat_name, sources[mat_name])
			textured += 1
		else:
			built[mat_name] = sources[mat_name]

	# --- 夜间外墙压暗（只动建筑外墙：见 NIGHT_DIM）—— 跟窗灯同一个 window_glow 拉
	if window_glow > 0.001:
		var g := clampf(window_glow, 0.0, 1.0)
		for mat_name in NIGHT_DIM:
			var dm := built.get(mat_name) as StandardMaterial3D
			if dm == null:
				continue
			var mult := lerpf(1.0, float(NIGHT_DIM[mat_name]), g)
			var ac := dm.albedo_color
			dm.albedo_color = Color(ac.r * mult, ac.g * mult, ac.b * mult, ac.a)

	# --- 第三遍：写回网格（glb 里多个节点共享同一份 Mesh，改一次就够）
	for mesh in meshes:
		for i in mesh.get_surface_count():
			var src := mesh.surface_get_material(i) as StandardMaterial3D
			if src == null:
				continue
			var mat_name := String(src.resource_name)
			if built.has(mat_name):
				mesh.surface_set_material(i, built[mat_name])
	# 水面不投影：y=0 的平面给水下地形挡光会发黑
	for node in _mesh_instances(model):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i)
			if m is ShaderMaterial and WATER.has(String(m.resource_name)):
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				break
	# 雨天：湿路面 / 湿混凝土 + 水面雨点涟漪（本局掷骰掷中了 rain > 0 才改，干天材质完全不动）
	if rain > 0.0:
		apply_wet(built, rain)
		apply_rain_ripples(built, overrides, rain)
		# 窗户 shader 的雨天档（玻璃更亮更冷）
		for wname in WINDOW:
			var wmat := built.get(wname) as ShaderMaterial
			if wmat != null:
				wmat.set_shader_parameter("wet", clampf(rain, 0.0, 1.0))
		# 外墙 shader 的雨天档（albedo 压暗 + roughness 降低 + 清漆水膜，原 WET 表）
		for wname in WALL:
			var wmat := built.get(wname) as ShaderMaterial
			if wmat != null:
				wmat.set_shader_parameter("wet", clampf(rain, 0.0, 1.0))
	# 门架横幅：风吹摆动（只改实例的 surface override，共享材质不动）
	_apply_banner_sway(model)
	return textured


## 把湿化参数应用到 built 里已有的 StandardMaterial3D（返回改到的材质数）。
## `rain` = 0 时什么都不做；1 = 完全湿透（按 rain 线性插值）。给 `apply()` 的 rain 用，
## 门禁也可以直接拿复制材质调它验湿化逻辑。
static func apply_wet(built: Dictionary, rain: float) -> int:
	var k := clampf(rain, 0.0, 1.0)
	if k <= 0.0:
		return 0
	var n := 0
	for mat_name in WET:
		var m := built.get(mat_name) as StandardMaterial3D
		if m == null:
			continue
		var spec: Dictionary = WET[mat_name]
		m.roughness = m.roughness * lerpf(1.0, float(spec.get("rough", 0.6)), k)
		var dark := lerpf(1.0, 1.0 - float(spec.get("dark", 0.2)), k)
		var c := m.albedo_color
		m.albedo_color = Color(c.r * dark, c.g * dark, c.b * dark, c.a)
		var coat := float(spec.get("clear", 0.0)) * k
		if coat > 0.001:
			m.clearcoat_enabled = true
			m.clearcoat = coat
			m.clearcoat_roughness = float(spec.get("clear_rough", 0.16))
		n += 1
	return n


## 水面雨点涟漪随本局实际雨强走（`rain` <= 0 时什么都不做）：把 built 里每张水面
## ShaderMaterial 的 `rain_ripple` 设成 rain（0..1）。overrides 里显式写了
## `rain_ripple` 的材质尊重覆盖值（建材质时已写进去），不在这里改。返回改到的材质数。
static func apply_rain_ripples(built: Dictionary, overrides: Dictionary, rain: float) -> int:
	var k := clampf(rain, 0.0, 1.0)
	if k <= 0.0:
		return 0
	var n := 0
	for mat_name in WATER:
		var sm := built.get(mat_name) as ShaderMaterial
		if sm == null:
			continue
		var ov: Dictionary = overrides.get(mat_name, {}) as Dictionary
		if ov.has("rain_ripple"):
			continue
		sm.set_shader_parameter("rain_ripple", k)
		n += 1
	return n


## 给门架横幅（`Sign_Gantry_*_Banner`）挂风吹摆动的 shader。
##
## 只给这些实例加 surface override —— `Sign_Banner_*` 材质是共享的，也用在维修区
## 门牌（`Pit_Building`）、旗面（`Pit_Flags`）和距离牌背板（`Sign_Board_Frames`）上，
## 那些是硬板不能摆。
## 每块横幅按自己的 AABB 填半宽 / 中心高度 / 半高（不同路段门架宽度可能不同）。
static func _apply_banner_sway(model: Node) -> void:
	var shader := load(BANNER_SHADER) as Shader
	if shader == null:
		return
	var cache := {}  ## 材质名 + 尺寸 → ShaderMaterial
	for node in _mesh_instances(model):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var nm := String(mi.name)
		if not (nm.begins_with("Sign_Gantry_") and nm.ends_with("_Banner")):
			continue
		var bb := mi.mesh.get_aabb()
		var half_w := maxf(bb.size.z * 0.5, 0.01)
		var half_h := maxf(bb.size.y * 0.5, 0.01)
		var cy := bb.get_center().y
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if src == null:
				continue
			var key := "%s|%.3f|%.3f|%.3f" % [src.resource_name, half_w, half_h, cy]
			if not cache.has(key):
				var lin: Color = src.albedo_color.srgb_to_linear()
				var sm := ShaderMaterial.new()
				sm.resource_name = String(src.resource_name)
				sm.shader = shader
				sm.set_shader_parameter("base_color", Vector3(lin.r, lin.g, lin.b))
				sm.set_shader_parameter("base_roughness", src.roughness)
				sm.set_shader_parameter("half_width", half_w)
				sm.set_shader_parameter("center_y", cy)
				sm.set_shader_parameter("half_height", half_h)
				cache[key] = sm
			mi.set_surface_override_material(i, cache[key])


static func _has_all(dict: Dictionary, keys: Array) -> bool:
	for k in keys:
		if not dict.has(k):
			return false
	return true


## 模型里所有跑 water.gdshader 的材质（去重）。给水面平面反射绑反射纹理用
## （见 water_reflection.gd）。
static func water_materials(model: Node) -> Array:
	var out: Array = []
	for node in _mesh_instances(model):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i)
			if m is ShaderMaterial and WATER.has(String(m.resource_name)) and not out.has(m):
				out.append(m)
	return out


## 模型里所有去重后的渲染用 Mesh（跳过隐藏的 COL_* 碰撞网格）。
static func _unique_meshes(model: Node) -> Array:
	var out: Array = []
	var seen := {}
	for node in _mesh_instances(model):
		var mi := node as MeshInstance3D
		# COL_* 是隐藏的碰撞网格，没有材质
		if String(mi.name).begins_with("COL_"):
			continue
		var mesh := mi.mesh
		if mesh == null or seen.has(mesh.get_instance_id()):
			continue
		seen[mesh.get_instance_id()] = true
		out.append(mesh)
	return out


## 地形三层（沙 / 土 / 礁石）合成一套 ShaderMaterial：按顶点色 masks 平滑混合、
## 贴图三平面投影。三层各自的贴图 / 平铺米数 / 色调 / 法线强度仍然取自 MATERIALS 表。
static func _build_terrain_material(sources: Dictionary) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.resource_name = "Terrain_Blend"
	sm.shader = load(TERRAIN_SHADER) as Shader
	for layer_name in TERRAIN_LAYERS:
		var prefix: String = TERRAIN_UNIFORMS[layer_name]
		var spec: Dictionary = MATERIALS[layer_name]
		var tex_id := String(spec.tex)
		sm.set_shader_parameter(prefix + "_albedo", _tex(tex_id, "diff"))
		sm.set_shader_parameter(prefix + "_normal", _tex(tex_id, "nor_gl"))
		sm.set_shader_parameter(prefix + "_orm", _tex(tex_id, "arm"))
		sm.set_shader_parameter(prefix + "_tile", float(spec.get("tile", 4.0)))
		var lin: Color = (spec.get("tint", Color.WHITE) as Color).srgb_to_linear()
		sm.set_shader_parameter(prefix + "_tint", Vector3(lin.r, lin.g, lin.b))
		# 基础粗糙度取 glb 原值，再乘表里的倍率（粗糙度贴图在 shader 里再乘）
		sm.set_shader_parameter(prefix + "_rough",
			float(sources[layer_name].roughness) * float(spec.get("rough", 1.0)))
		sm.set_shader_parameter(prefix + "_normal_scale", float(spec.get("normal", 1.0)))
	# 水下焦散噪声（灰度，运行时生成，不入库）
	sm.set_shader_parameter("caustic_noise", _noise_tex(7301, 0.045, 256, false, 0.0, 3))
	return sm


## 山地地形三层（草甸 / 裸岩 / 积雪）合成一套 ShaderMaterial：按顶点色 masks
## 归一化加权、贴图三平面投影。每层的贴图 / 平铺米数 / 色调 / 法线强度取自 MATERIALS 表。
static func _build_terrain_alpine_material(sources: Dictionary,
		layers: Array = TERRAIN_ALPINE_LAYERS,
		uniforms: Dictionary = TERRAIN_ALPINE_UNIFORMS,
		res_name: String = "Terrain_Alpine") -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.resource_name = res_name
	sm.shader = load(TERRAIN_ALPINE_SHADER) as Shader
	for layer_name in layers:
		var prefix: String = uniforms[layer_name]
		var spec: Dictionary = MATERIALS[layer_name]
		var tex_id := String(spec.tex)
		sm.set_shader_parameter(prefix + "_albedo", _tex(tex_id, "diff"))
		sm.set_shader_parameter(prefix + "_normal", _tex(tex_id, "nor_gl"))
		sm.set_shader_parameter(prefix + "_orm", _tex(tex_id, "arm"))
		sm.set_shader_parameter(prefix + "_tile", float(spec.get("tile", 4.0)))
		var lin: Color = (spec.get("tint", Color.WHITE) as Color).srgb_to_linear()
		sm.set_shader_parameter(prefix + "_tint", Vector3(lin.r, lin.g, lin.b))
		# 基础粗糙度取 glb 原值，再乘表里的倍率（粗糙度贴图在 shader 里再乘）
		sm.set_shader_parameter(prefix + "_rough",
			float(sources[layer_name].roughness) * float(spec.get("rough", 1.0)))
		sm.set_shader_parameter(prefix + "_normal_scale", float(spec.get("normal", 1.0)))
	return sm


## 水面用到的噪声贴图（运行时用 NoiseTexture2D 生成，不入库）：
##   wave_normal_a / wave_normal_b：两张无缝噪声法线图（大小两层浪）
##   foam_noise：灰度噪声（打散岸线泡沫）
static func _make_water_noise() -> Dictionary:
	return {
		"wave_normal_a": _noise_tex(7101, 0.012, 512, true, 4.5, 4),
		"wave_normal_b": _noise_tex(7102, 0.030, 512, true, 3.5, 3),
		"foam_noise": _noise_tex(7103, 0.035, 256, false, 0.0, 3),
	}


## 噪声微变化材质用到的噪声图（运行时生成，不入库），分三档：
##   steel ：细颗粒 roughness 噪声（镀锌钢的晶花）+ 很轻的法线噪声
##   soft  ：低频 roughness 噪声（橡胶 / 漆面的磨损斑）+ 稍强的法线噪声
##   ribbed：横向条纹（卷帘门）：albedo 接缝压暗 + roughness 条纹 + 圆棱法线
## roughness 噪声用 color_ramp 收窄到中间段（0.30–0.70），避免出现全亮 / 全暗的大斑块。
static func _make_surface_noise() -> Dictionary:
	const RIBS := 12   # 条纹档：每张贴图 12 条板（tile 1.2 m ≈ 10 cm 一条卷帘片）
	return {
		"steel": {
			"rough": _ramp_tex(7201, 0.11, 256, 3, 0.32, 0.68),
			"normal": _noise_tex(7202, 0.05, 256, true, 3.0, 3),
		},
		"soft": {
			"rough": _ramp_tex(7203, 0.015, 256, 3, 0.30, 0.70),
			"normal": _noise_tex(7204, 0.03, 256, true, 4.0, 3),
		},
		"ribbed": {
			"albedo": _stripe_tex(RIBS, 0.62, 1.0),
			"rough": _stripe_tex(RIBS, 0.35, 0.75),
			"normal": _stripe_normal_tex(RIBS, 0.55),
		},
	}


## 条纹灰度贴图（横向板条）：每条板中间亮、接缝暗（albedo 接缝阴影 / roughness 条纹共用）。
static func _stripe_tex(ribs: int, lo: float, hi: float, size: int = 96) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		var v := float(y) / float(size)
		var s := 0.5 - 0.5 * cos(TAU * float(ribs) * v)
		var c := lerpf(lo, hi, pow(s, 0.55))
		for x in size:
			img.set_pixel(x, y, Color(c, c, c))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## 条纹法线贴图：每条板是圆棱（高度 h = 0.5 - 0.5·cos），法线沿 V 方向按斜率倾斜。
static func _stripe_normal_tex(ribs: int, strength: float, size: int = 96) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		var v := float(y) / float(size)
		var slope := sin(TAU * float(ribs) * v) * strength
		var n := Vector3(0.0, -slope, 1.0).normalized()
		var col := Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5)
		for x in size:
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## 灰度噪声贴图：把 _noise_tex 的输出映射到 [lo, hi] 灰阶（乘在 albedo 上时用来缩对比）。
static func _ramp_tex(seed_value: int, frequency: float, size: int, octaves: int,
		lo: float, hi: float) -> NoiseTexture2D:
	var tex := _noise_tex(seed_value, frequency, size, false, 0.0, octaves)
	var g := Gradient.new()
	g.set_color(0, Color(lo, lo, lo))
	g.set_color(1, Color(hi, hi, hi))
	tex.color_ramp = g
	return tex


static func _noise_tex(seed_value: int, frequency: float, size: int, as_normal: bool,
		bump: float, octaves: int) -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = seed_value
	noise.frequency = frequency
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = octaves
	noise.fractal_gain = 0.5
	var tex := NoiseTexture2D.new()
	tex.width = size
	tex.height = size
	tex.seamless = true
	tex.generate_mipmaps = true
	tex.as_normal_map = as_normal
	tex.bump_strength = bump
	tex.noise = noise
	return tex


## 按 FOLIAGE 表的一项造一份植被 ShaderMaterial（风摆 / 双面 / 透光；树干走三平面贴图）。
static func _build_foliage_material(mat_name: String, src: StandardMaterial3D,
		noise: Texture2D) -> ShaderMaterial:
	var spec: Dictionary = FOLIAGE[mat_name]
	var sm := ShaderMaterial.new()
	sm.resource_name = mat_name
	sm.shader = load(FOLIAGE_SHADER) as Shader
	sm.set_shader_parameter("detail_noise", noise)
	sm.set_shader_parameter("sway_amp", float(spec.get("sway", 0.2)))
	sm.set_shader_parameter("sway_speed", float(spec.get("speed", 1.0)))
	if spec.has("mat"):
		# 树干：贴图 / 平铺 / 色调 / 法线 / 粗糙度倍率都取自 MATERIALS 表
		var mspec: Dictionary = MATERIALS[String(spec.mat)]
		var tex_id := String(mspec.tex)
		sm.set_shader_parameter("use_texture", 1.0)
		sm.set_shader_parameter("albedo_tex", _tex(tex_id, "diff"))
		sm.set_shader_parameter("normal_tex", _tex(tex_id, "nor_gl"))
		sm.set_shader_parameter("orm_tex", _tex(tex_id, "arm"))
		sm.set_shader_parameter("tex_tile", float(mspec.get("tile", 1.0)))
		sm.set_shader_parameter("normal_scale", float(mspec.get("normal", 1.0)))
		var lin: Color = (mspec.get("tint", Color.WHITE) as Color).srgb_to_linear()
		sm.set_shader_parameter("albedo_tint", Vector3(lin.r, lin.g, lin.b))
		# 基础粗糙度取 glb 原值（和 _build_material 一样再乘表里的倍率）
		sm.set_shader_parameter("orm_rough", src.roughness * float(mspec.get("rough", 1.0)))
		sm.set_shader_parameter("base_specular", 0.4)
	else:
		var base: Color = (spec.get("color", Color(0.25, 0.45, 0.15)) as Color).srgb_to_linear()
		var tip: Color = (spec.get("tip", base) as Color).srgb_to_linear()
		sm.set_shader_parameter("base_color", Vector3(base.r, base.g, base.b))
		sm.set_shader_parameter("tip_color", Vector3(tip.r, tip.g, tip.b))
		sm.set_shader_parameter("tip_mix", float(spec.get("tip_mix", 1.0)))
		sm.set_shader_parameter("noise_amount", float(spec.get("noise", 0.2)))
		sm.set_shader_parameter("noise_tile", float(spec.get("noise_tile", 1.1)))
		# 叶片级细节（叶脉 / 枯边 / 每叶色相抖动；树干 / 椰子 / 茎不写 = 0 关闭）
		sm.set_shader_parameter("vein_amount", float(spec.get("vein", 0.0)))
		sm.set_shader_parameter("vein_count", float(spec.get("vein_count", 14.0)))
		sm.set_shader_parameter("vein_width", float(spec.get("vein_width", 0.18)))
		sm.set_shader_parameter("vein_color", Vector3(0.010, 0.030, 0.006))
		sm.set_shader_parameter("dry_amount", float(spec.get("dry", 0.0)))
		sm.set_shader_parameter("dry_color", Vector3(0.20, 0.12, 0.03))
		sm.set_shader_parameter("dry_tile", float(spec.get("dry_tile", 0.35)))
		sm.set_shader_parameter("hue_jitter", float(spec.get("hue", 0.0)))
		sm.set_shader_parameter("leaf_cell", float(spec.get("cell", 0.8)))
		if spec.has("backlight"):
			var bl: Color = (spec.backlight as Color).srgb_to_linear()
			sm.set_shader_parameter("backlight_color", Vector3(bl.r, bl.g, bl.b))
		else:
			sm.set_shader_parameter("backlight_color", Vector3.ZERO)
		sm.set_shader_parameter("base_roughness", float(spec.get("rough", 0.5)))
		sm.set_shader_parameter("base_specular", float(spec.get("spec", 0.45)))
	sm.set_shader_parameter("cut_shape", float(spec.get("cut", 0)))
	sm.set_shader_parameter("cut_teeth", float(spec.get("cut_teeth", 0.0)))
	sm.set_shader_parameter("cut_serr", float(spec.get("cut_serr", 0.0)))
	sm.set_shader_parameter("cut_taper", float(spec.get("cut_taper", 0.7)))
	return sm


## 合成一份 WATER 材质参数：WATER_DEFAULTS ← WATER[材质名] ← 地图 override（逐键覆盖）。
## 未知键（拼错 / 不是水面参数）报警告并忽略 —— 门禁 `test_model_map.gd` 会把它挡下来。
static func water_spec(mat_name: String, override: Dictionary = {}) -> Dictionary:
	var spec: Dictionary = WATER_DEFAULTS.duplicate()
	if WATER.has(mat_name):
		spec.merge(WATER[mat_name], true)
	for key in override:
		if not WATER_DEFAULTS.has(key):
			push_warning("MapMaterials: water override for %s has unknown key '%s'" % [mat_name, key])
			continue
		spec[key] = override[key]
	return spec


## WATER 表的一个值 → shader uniform 值（sRGB Color 转线性 Vector3，数值转 float）。
static func water_value(key: String, value) -> Variant:
	if WATER_COLOR_KEYS.has(key):
		var c: Color = (value as Color).srgb_to_linear()
		return Vector3(c.r, c.g, c.b)
	if value is Color:
		var c2: Color = (value as Color).srgb_to_linear()
		return Vector3(c2.r, c2.g, c2.b)
	if not (value is Vector3):
		return float(value)
	return value


## 一份 WATER 材质最终要写进 shader 的全部参数（uniform 名 → 值；给门禁核对 override 用）。
static func water_uniforms(mat_name: String, override: Dictionary = {}) -> Dictionary:
	var spec := water_spec(mat_name, override)
	var out := {}
	for key in spec:
		out[String(WATER_UNIFORMS.get(key, key))] = water_value(key, spec[key])
	return out


## 按 WATER 表的一项（叠加地图 override）造一份水面 ShaderMaterial（glb 的水面网格是
## y=0 的平面，无 UV）。`override` 见 `apply()` 的说明。
static func _build_water_material(mat_name: String, noise: Dictionary,
		override: Dictionary = {}) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.resource_name = mat_name
	sm.shader = load(WATER_SHADER) as Shader
	sm.set_shader_parameter("wave_normal_a", noise.wave_normal_a)
	sm.set_shader_parameter("wave_normal_b", noise.wave_normal_b)
	sm.set_shader_parameter("foam_noise", noise.foam_noise)
	var params := water_uniforms(mat_name, override)
	for uniform in params:
		sm.set_shader_parameter(uniform, params[uniform])
	return sm


## 按 MATERIALS 表的一项造一份贴图材质（从 glb 原材质复制，保留法线朝向 / 裁剪 /
## 透明度 / 金属度这些导入值，只覆盖贴图与投影方式）。
static func _build_material(mat_name: String, src: StandardMaterial3D) -> StandardMaterial3D:
	var spec: Dictionary = MATERIALS[mat_name]
	var m := src.duplicate() as StandardMaterial3D
	m.resource_name = mat_name
	m.vertex_color_use_as_albedo = false

	var tex_id := String(spec.tex)
	var diff := _tex(tex_id, "diff")
	var arm := _tex(tex_id, "arm")
	var nor := _tex(tex_id, "nor_gl")

	m.albedo_texture = diff
	m.albedo_color = spec.get("tint", Color.WHITE)
	# 没有 albedo 贴图就别把 tint 当颜色用（保底退回 glb 原色）
	if diff == null:
		m.albedo_texture = null
		m.albedo_color = src.albedo_color
		return m

	# ORM：R=AO / G=粗糙度 / B=金属度（Poly Haven 的 `arm` 图就是这个排布）
	if arm != null:
		m.roughness_texture = arm
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		m.roughness *= float(spec.get("rough", 1.0))
		m.ao_enabled = true
		m.ao_texture = arm
		m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		m.ao_light_affect = 0.0
	if nor != null:
		m.normal_enabled = true
		m.normal_texture = nor
		m.normal_scale = float(spec.get("normal", 1.0))

	# 投影方式：UV 平铺 or 世界空间三平面
	var mode := String(spec.get("map", "triplanar"))
	if mode == "uv":
		# tile 可以是标量（正方形）或 Vector2（横向米数, 纵向米数）
		var tile: Variant = spec.get("tile", 2.0)
		var tile_u: float = tile.x if tile is Vector2 else float(tile)
		var tile_v: float = tile.y if tile is Vector2 else float(tile)
		m.uv1_triplanar = false
		m.uv1_world_triplanar = false
		m.uv1_scale = Vector3(1.0 / maxf(tile_u, 0.01), 1.0 / maxf(tile_v, 0.01), 1.0)
	else:
		var tile_m := float(spec.get("tile", 2.0))
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3.ONE / maxf(tile_m, 0.01)
	# 掠射角（路面 / 远处地形）各向异性过滤，避免贴图糊成一片
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


## 自发光材质（LAMPS 表）：底色 + emission 颜色 / 强度，glb 原材质其余属性保留。
static func _build_lamp_material(mat_name: String, src: StandardMaterial3D) -> StandardMaterial3D:
	var spec: Dictionary = LAMPS[mat_name]
	var m := src.duplicate() as StandardMaterial3D
	m.resource_name = mat_name
	m.vertex_color_use_as_albedo = false
	m.albedo_color = spec.get("albedo", Color.WHITE)
	m.roughness = float(spec.get("rough", 0.4))
	m.metallic = 0.0
	m.emission_enabled = true
	m.emission = spec.get("emission", Color.WHITE)
	m.emission_energy_multiplier = float(spec.get("energy", 2.0))
	return m


## 按 SWIM 表造一份鱼群游动 ShaderMaterial（见 reef_swim.gdshader）：保留 glb 原色 /
## 粗糙度 / 金属度，顶点阶段整群巡游 + 逐鱼摆尾（UV / COLOR 是数据通道，不参与 albedo）。
static func _build_swim_material(mat_name: String, src: StandardMaterial3D) -> ShaderMaterial:
	var spec: Dictionary = SWIM[mat_name]
	var sm := ShaderMaterial.new()
	sm.resource_name = mat_name
	sm.shader = load(REEF_SWIM_SHADER) as Shader
	var lin: Color = src.albedo_color.srgb_to_linear()
	sm.set_shader_parameter("base_color", Vector3(lin.r, lin.g, lin.b))
	sm.set_shader_parameter("base_roughness", src.roughness)
	sm.set_shader_parameter("base_metallic", src.metallic)
	sm.set_shader_parameter("swim_spin", float(spec.get("spin", 0.05)))
	sm.set_shader_parameter("bob_amp", float(spec.get("bob", 0.14)))
	sm.set_shader_parameter("wiggle_amp", float(spec.get("wiggle", 0.02)))
	sm.set_shader_parameter("wiggle_rate", float(spec.get("rate", 6.6)))
	return sm


## 按 CORAL 表的一项造一份珊瑚 / 贝壳程序化图案 ShaderMaterial（见 coral.gdshader）：
## 保留 glb 原色 / 粗糙度 / 金属度，花纹参数来自表。
static func _build_coral_material(mat_name: String, src: StandardMaterial3D) -> ShaderMaterial:
	var spec: Dictionary = CORAL[mat_name]
	var sm := ShaderMaterial.new()
	sm.resource_name = mat_name
	sm.shader = load(CORAL_SHADER) as Shader
	var lin: Color = src.albedo_color.srgb_to_linear()
	sm.set_shader_parameter("base_color", Vector3(lin.r, lin.g, lin.b))
	sm.set_shader_parameter("base_roughness", src.roughness)
	sm.set_shader_parameter("base_metallic", src.metallic)
	sm.set_shader_parameter("pattern", float(spec.get("pattern", 0)))
	sm.set_shader_parameter("pattern_scale", float(spec.get("scale", 1.0)))
	sm.set_shader_parameter("groove_depth", float(spec.get("groove", 0.55)))
	sm.set_shader_parameter("ridge_light", float(spec.get("ridge", 0.35)))
	var accent: Color = (spec.get("accent", Color(1.0, 1.0, 1.0)) as Color).srgb_to_linear()
	sm.set_shader_parameter("accent_color", Vector3(accent.r, accent.g, accent.b))
	sm.set_shader_parameter("iridescence", float(spec.get("irid", 0.0)))
	sm.set_shader_parameter("iridescence_power", float(spec.get("irid_power", 2.2)))
	return sm


## 按 WINDOW 表的一项造一份窗户程序化 ShaderMaterial（见 building_window.gdshader）：
## 发光色 / 强度取 LAMPS（`City_Window_*` 都在 LAMPS 里；`City_Window_Dark` 没有 → 纯玻璃），
## `glow` 是天气的 window_glow（0 白天 / 1 夜）。
static func _build_window_material(mat_name: String, src: StandardMaterial3D,
		glow: float) -> ShaderMaterial:
	var spec: Dictionary = WINDOW[mat_name]
	var lamp: Dictionary = LAMPS.get(mat_name, {})
	var sm := ShaderMaterial.new()
	sm.resource_name = mat_name
	sm.shader = load(WINDOW_SHADER) as Shader
	var glass: Color = (spec.get("glass", Color(0.09, 0.11, 0.14)) as Color).srgb_to_linear()
	sm.set_shader_parameter("glass_color", Vector3(glass.r, glass.g, glass.b))
	var lit: Color = (lamp.get("emission", Color(1.0, 0.8, 0.5)) as Color).srgb_to_linear()
	sm.set_shader_parameter("lit_color", Vector3(lit.r, lit.g, lit.b))
	sm.set_shader_parameter("energy", float(spec.get("energy", lamp.get("energy", 1.0))))
	sm.set_shader_parameter("glow", clampf(glow, 0.0, 1.0))
	sm.set_shader_parameter("style_lock", float(spec.get("style", -1.0)))
	sm.set_shader_parameter("tv_mix", float(spec.get("tv", 0.0)))
	sm.set_shader_parameter("base_roughness", float(spec.get("rough", 0.12)))
	sm.set_shader_parameter("wet", 0.0)
	return sm


## 按 WALL 表造一份混凝土外墙 ShaderMaterial（见 city_wall.gdshader）：
## 贴图 / 平铺 / 乘色 / 法线强度沿用 MATERIALS 表（和 _build_material 同一套），
## 夜间压暗取 NIGHT_DIM、雨天湿化取 WET 表，`glow` 是天气 window_glow（0 白天 / 1 夜）。
static func _build_wall_material(mat_name: String, src: StandardMaterial3D,
		glow: float) -> ShaderMaterial:
	var spec: Dictionary = MATERIALS[mat_name]
	var tex_id := String(spec.tex)
	var sm := ShaderMaterial.new()
	sm.resource_name = mat_name
	sm.shader = load(WALL_SHADER) as Shader
	sm.set_shader_parameter("wall_albedo", _tex(tex_id, "diff"))
	sm.set_shader_parameter("wall_normal", _tex(tex_id, "nor_gl"))
	sm.set_shader_parameter("wall_orm", _tex(tex_id, "arm"))
	sm.set_shader_parameter("tile", float(spec.get("tile", 2.0)))
	var tint: Color = (spec.get("tint", Color.WHITE) as Color).srgb_to_linear()
	sm.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	sm.set_shader_parameter("roughness_base", src.roughness * float(spec.get("rough", 1.0)))
	sm.set_shader_parameter("metallic_base", src.metallic)
	sm.set_shader_parameter("normal_scale", float(spec.get("normal", 1.0)))
	sm.set_shader_parameter("night_dim", float(NIGHT_DIM.get(mat_name, 1.0)))
	sm.set_shader_parameter("glow", clampf(glow, 0.0, 1.0))
	var wet_spec: Dictionary = WET.get(mat_name, {})
	sm.set_shader_parameter("wet_rough", float(wet_spec.get("rough", 1.0)))
	sm.set_shader_parameter("wet_dark", float(wet_spec.get("dark", 0.0)))
	sm.set_shader_parameter("wet_clear", float(wet_spec.get("clear", 0.0)))
	sm.set_shader_parameter("wet_clear_rough", float(wet_spec.get("clear_rough", 0.2)))
	sm.set_shader_parameter("wet", 0.0)
	return sm


## 按 NOISE 表的一项造一份噪声微变化材质：从 glb 原材质复制，保留原色 / 金属度，
## 只叠 roughness 噪声 + 噪声法线（三平面投影，按米）。
static func _build_noise_material(mat_name: String, src: StandardMaterial3D,
		noise: Dictionary) -> StandardMaterial3D:
	var spec: Dictionary = NOISE[mat_name]
	var m := src.duplicate() as StandardMaterial3D
	m.resource_name = mat_name
	m.vertex_color_use_as_albedo = false
	if spec.has("tint"):
		m.albedo_color = spec.tint
	if spec.has("metallic"):
		m.metallic = float(spec.metallic)

	var kind := String(spec.get("kind", "soft"))
	var noise_set: Dictionary = noise[kind]
	# 条纹档自带一张接缝压暗的 albedo（给卷帘门 / 金属板用）
	if noise_set.has("albedo"):
		m.albedo_texture = noise_set.albedo
	m.roughness_texture = noise_set.rough
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GRAYSCALE
	m.roughness *= float(spec.get("rough", 1.0))
	m.normal_enabled = true
	m.normal_texture = noise_set.normal
	m.normal_scale = float(spec.get("normal", 0.2))

	var tile_m := float(spec.get("tile", 1.5))
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / maxf(tile_m, 0.01)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


static func _tex(tex_id: String, suffix: String) -> Texture2D:
	var path := "%s%s/%s_%s_1k.jpg" % [TEX_ROOT, tex_id, tex_id, suffix]
	if not ResourceLoader.exists(path):
		push_warning("MapMaterials: missing texture %s" % path)
		return null
	return load(path) as Texture2D


## 模型里所有 MeshInstance3D（glb 导出的节点是平铺的，按树递归，层级变了也不怕）。
static func _mesh_instances(node: Node) -> Array:
	var out: Array = []
	if node is MeshInstance3D:
		out.append(node)
	for c in node.get_children():
		out.append_array(_mesh_instances(c))
	return out
