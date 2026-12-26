class_name CarStudio
extends RefCounted
## 影棚环境（选车页 3D 预览 / 车辆缩略图共用）。
##
## 车漆的清漆层、镀铬、玻璃全靠**反射环境**出型面高光 —— Blender 的渲染有影棚
## HDRI，Godot 这边之前：
##   - 选车预览（car_3d_preview.gd）只有一个上蓝下灰的 ProceduralSky 渐变；
##   - 缩略图（tools/render_art.gd）连 env.sky / 反射源都没设，只有环境色 + 三盏
##     方向光 —— 纯色漆（GT1 黄 / F40 红）在菜单里就是一片平色。
##
## 这里程序化生成一张 equirect 影棚全景：上亮下暗的"影棚房间"底色 + 三条 HDR
## 柔光箱灯带（头顶长条 / 左前竖条 / 右前竖条 + 背后冷色轮廓条），做成 Sky 的
## 全景反射源。车漆上就能看到产品图那种**连续的条形高光**。
##
## 全景只用 u / v 直接算方位角与仰角（没有逐像素三角函数），512×256 一次生成
## 约几十毫秒；结果按进程缓存一份，选车页和缩略图渲染共用。

const PANO_W := 512
const PANO_H := 256
const RADIANCE_SIZE := Sky.RADIANCE_SIZE_256

static var _sky: Sky = null


## 影棚天空（整个进程共用一份）。
static func sky() -> Sky:
	if _sky != null:
		return _sky
	var img := _make_panorama()
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	var mat := PanoramaSkyMaterial.new()
	mat.panorama = tex
	mat.energy_multiplier = 1.0
	var s := Sky.new()
	s.sky_material = mat
	s.radiance_size = RADIANCE_SIZE
	_sky = s
	return s


## 把影棚天空装进环境。只影响反射（reflected_light_source）；背景模式 / 环境光
## 由调用方决定 —— 选车页和缩略图都是透明底（BG_CLEAR_COLOR）。
static func apply(env: Environment) -> void:
	env.sky = sky()
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY


## 柔光箱表：az 方位角（弧度，0 = 全景正中）、az_half 半宽、lo/hi 仰角范围、
## soft_az / soft_el 边缘柔化宽度、power HDR 亮度、color 灯色。
## 方位角按 (u - 0.5) * TAU 分布，仰角按 (0.5 - v) * PI（v=0 天顶）。
static func _softboxes() -> Array:
	return [
		# 头顶长条：车顶 / 引擎盖 / 车尾上表面的主要反射
		{"az": 0.0, "az_half": 1.20, "lo": 0.75, "hi": 1.32, "soft_az": 0.28, "soft_el": 0.14,
			"power": 2.3, "color": Color(1.0, 0.98, 0.94)},
		# 左前竖条（车身侧面的长条形高光）
		{"az": -1.25, "az_half": 0.14, "lo": 0.12, "hi": 0.95, "soft_az": 0.12, "soft_el": 0.10,
			"power": 1.9, "color": Color(0.94, 0.97, 1.0)},
		# 右前竖条
		{"az": 1.35, "az_half": 0.12, "lo": 0.18, "hi": 0.88, "soft_az": 0.10, "soft_el": 0.10,
			"power": 1.5, "color": Color(0.96, 0.98, 1.0)},
		# 背后冷色轮廓条（车尾 / 肩线的冷边光）
		{"az": PI, "az_half": 0.80, "lo": 0.08, "hi": 0.50, "soft_az": 0.22, "soft_el": 0.12,
			"power": 0.8, "color": Color(0.82, 0.90, 1.0)},
	]


## "影棚房间"底色：天顶偏暗、地平线有一圈亮带（车侧面的水平反光线）、地面压黑。
static func _base_radiance(e: float) -> Color:
	var horizon := Color(0.16, 0.17, 0.19)
	var c: Color
	if e >= 0.0:
		var t := clampf(e / (PI * 0.5), 0.0, 1.0)
		c = horizon.lerp(Color(0.045, 0.052, 0.070), pow(t, 0.65))
	else:
		var t := clampf(-e / (PI * 0.5), 0.0, 1.0)
		c = horizon.lerp(Color(0.022, 0.023, 0.026), smoothstep(0.0, 0.55, t))
	# 地平线亮带（高斯）
	var g := exp(-(e / 0.16) * (e / 0.16)) * 0.12
	return Color(c.r + g, c.g + g, c.b + g)


static func _make_panorama() -> Image:
	var w := PANO_W
	var h := PANO_H
	var boxes := _softboxes()
	## 先按列算每个柔光箱的方位权重、按行算仰角权重：内层只剩乘加。
	var col_w: Array = []
	var row_w: Array = []
	for b in boxes:
		var cw := PackedFloat32Array()
		cw.resize(w)
		var az_half := float(b.az_half)
		var soft_az := float(b.soft_az)
		for x in w:
			var az := ((float(x) + 0.5) / float(w) - 0.5) * TAU
			var d := wrapf(az - float(b.az), -PI, PI)
			cw[x] = 1.0 - smoothstep(az_half - soft_az, az_half + soft_az, absf(d))
		col_w.append(cw)
		var rw := PackedFloat32Array()
		rw.resize(h)
		var lo := float(b.lo)
		var hi := float(b.hi)
		var soft_el := float(b.soft_el)
		for y in h:
			var e := (0.5 - (float(y) + 0.5) / float(h)) * PI
			rw[y] = smoothstep(lo - soft_el, lo + soft_el, e) \
				* (1.0 - smoothstep(hi - soft_el, hi + soft_el, e))
		row_w.append(rw)

	var img := Image.create(w, h, false, Image.FORMAT_RGBF)
	for y in h:
		var e := (0.5 - (float(y) + 0.5) / float(h)) * PI
		var base := _base_radiance(e)
		for x in w:
			var r := base.r
			var g := base.g
			var bl := base.b
			for i in boxes.size():
				var wgt: float = (col_w[i] as PackedFloat32Array)[x] \
					* (row_w[i] as PackedFloat32Array)[y]
				if wgt <= 0.0:
					continue
				var col: Color = boxes[i].color
				var p := float(boxes[i].power) * wgt
				r += col.r * p
				g += col.g * p
				bl += col.b * p
			img.set_pixel(x, y, Color(r, g, bl))
	return img
