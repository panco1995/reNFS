class_name CarPlate
extends RefCounted
## 车牌材质：GLB 里车牌（`Plate_Front` / `Plate_Rear`）只是 440×140 mm 的白板
## （材质名 `Plate_Base`；`tools/export_vehicles.py` 按车牌矩形给了 0..1 平面 UV）。
## 这里在 Godot 侧程序化生成「蓝底白字」车牌纹理并替换材质 —— 车模 GLB 保持
## 无贴图（跟车漆 / 玻璃 / 碳纤维同一约定）。
##
## 号码来自 `CarSpecs.CARS[car].plate`（"RNFS 911" 这种 8 字符：A-Z / 0-9 / 空格 / -）。
## 字形用内置 5×7 点阵而不是字体资源：headless 门禁里也能生成同一张贴图，
## 不依赖渲染帧 / 系统字体。

const PLATE_MATERIAL := "Plate_Base"
const TEX_W := 264
const TEX_H := 84
const GLYPH_SCALE := 5

const BG := Color8(26, 72, 150)       # 蓝底
const BORDER := Color8(238, 242, 246) # 白边
const RIM := Color8(8, 14, 26)        # 最外圈深色包边（让白边和背景分开）
const TEXT := Color8(245, 248, 252)   # 白字

## 5×7 点阵字形（1 = 点亮）
const GLYPHS := {
	" ": ["00000", "00000", "00000", "00000", "00000", "00000", "00000"],
	"-": ["00000", "00000", "00000", "11111", "00000", "00000", "00000"],
	"0": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
	"1": ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
	"2": ["01110", "10001", "00001", "00010", "00100", "01000", "11111"],
	"3": ["11111", "00010", "00100", "00010", "00001", "10001", "01110"],
	"4": ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
	"5": ["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
	"6": ["00110", "01000", "10000", "11110", "10001", "10001", "01110"],
	"7": ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
	"8": ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
	"9": ["01110", "10001", "10001", "01111", "00001", "00010", "01100"],
	"A": ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
	"B": ["11110", "10001", "10001", "11110", "10001", "10001", "11110"],
	"C": ["01110", "10001", "10000", "10000", "10000", "10001", "01110"],
	"D": ["11100", "10010", "10001", "10001", "10001", "10010", "11100"],
	"E": ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
	"F": ["11111", "10000", "10000", "11110", "10000", "10000", "10000"],
	"G": ["01110", "10001", "10000", "10111", "10001", "10001", "01111"],
	"H": ["10001", "10001", "10001", "11111", "10001", "10001", "10001"],
	"I": ["01110", "00100", "00100", "00100", "00100", "00100", "01110"],
	"J": ["00111", "00010", "00010", "00010", "00010", "10010", "01100"],
	"K": ["10001", "10010", "10100", "11000", "10100", "10010", "10001"],
	"L": ["10000", "10000", "10000", "10000", "10000", "10000", "11111"],
	"M": ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
	"N": ["10001", "11001", "10101", "10011", "10001", "10001", "10001"],
	"O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
	"P": ["11110", "10001", "10001", "11110", "10000", "10000", "10000"],
	"Q": ["01110", "10001", "10001", "10001", "10101", "10010", "01101"],
	"R": ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
	"S": ["01111", "10000", "10000", "01110", "00001", "00001", "11110"],
	"T": ["11111", "00100", "00100", "00100", "00100", "00100", "00100"],
	"U": ["10001", "10001", "10001", "10001", "10001", "10001", "01110"],
	"V": ["10001", "10001", "10001", "10001", "10001", "01010", "00100"],
	"W": ["10001", "10001", "10001", "10101", "10101", "11011", "10001"],
	"X": ["10001", "10001", "01010", "00100", "01010", "10001", "10001"],
	"Y": ["10001", "10001", "01010", "00100", "00100", "00100", "00100"],
	"Z": ["11111", "00001", "00010", "00100", "01000", "10000", "11111"],
}

static var _cache := {}   # 号码串 → StandardMaterial3D（同号码共用一份）


## 该车车牌号（car_id 空 / 车表没写 plate 时给通用号码）
static func number_for(car_id: String) -> String:
	var c: Dictionary = CarSpecs.CARS.get(car_id, {})
	var n := str(c.get("plate", ""))
	return n if n != "" else "RNFS 000"


## 车牌材质（resource_name 保持 Plate_Base，material_for 按号码缓存）
static func material_for(car_id: String) -> StandardMaterial3D:
	var number := number_for(car_id)
	if _cache.has(number):
		return _cache[number]
	var mat := StandardMaterial3D.new()
	mat.resource_name = PLATE_MATERIAL
	mat.albedo_texture = _make_texture(number)
	mat.roughness = 0.38
	mat.metallic = 0.0
	mat.metallic_specular = 0.5
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[number] = mat
	return mat


## 生成车牌纹理：深色包边 + 白边 + 蓝底 + 白字（5×7 点阵按 GLYPH_SCALE 放大）
static func _make_texture(number: String) -> ImageTexture:
	var img := Image.create(TEX_W, TEX_H, false, Image.FORMAT_RGB8)
	for y in TEX_H:
		for x in TEX_W:
			var edge := minf(minf(float(x), float(TEX_W - 1 - x)),
					minf(float(y), float(TEX_H - 1 - y)))
			if edge < 2.0:
				img.set_pixel(x, y, RIM)
			elif edge < 6.0:
				img.set_pixel(x, y, BORDER)
			else:
				img.set_pixel(x, y, BG)
	var text := number.to_upper()
	var n := text.length()
	if n == 0:
		text = " "
		n = 1
	var glyph_h := 7 * GLYPH_SCALE
	var glyph_w := 5 * GLYPH_SCALE
	var total := n * glyph_w + (n - 1) * GLYPH_SCALE
	var x0 := int((TEX_W - total) * 0.5)
	var y0 := int((TEX_H - glyph_h) * 0.5)
	for i in n:
		var ch := text.substr(i, 1)
		var rows: Array = GLYPHS.get(ch, GLYPHS[" "])
		var gx := x0 + i * (glyph_w + GLYPH_SCALE)
		for row in 7:
			var bits: String = rows[row]
			for col in 5:
				if bits[col] == "1":
					img.fill_rect(Rect2i(gx + col * GLYPH_SCALE, y0 + row * GLYPH_SCALE,
							GLYPH_SCALE, GLYPH_SCALE), TEXT)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
