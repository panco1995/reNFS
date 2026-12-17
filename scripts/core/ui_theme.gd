class_name RenfsUI
extends RefCounted
## Shared palette, fonts and style helpers for the racing UI.

const C_BG := Color("090c0f")
const C_BG2 := Color("0e1318")
const C_PANEL := Color("12181e")
const C_PANEL_HI := Color("18222a")
const C_LINE := Color("26323c")
const C_LINE_HI := Color("3b4a56")
const C_TEXT := Color("f2f5f4")
const C_MUTED := Color("8d9ca6")
const C_DIM := Color("5a6a75")
const C_ACCENT := Color("d4ff3f")
const C_ACCENT_SOFT := Color("a9cc33")
const C_ON_ACCENT := Color("0d1105")
const C_WARN := Color("ff5c38")

# 字体：三套打包的开源字库（全部 SIL OFL 1.1，许可文本跟字体放在一起）。
#
#   Anton         assets/fonts/Anton-Regular.ttf   —— 英文展示字（Impact 那种窄粗体）
#   Noto Sans SC  assets/fonts/NotoSansSC-VF.ttf   —— 简体中文（可变字重）
#   Noto Sans JP  assets/fonts/NotoSansJP-VF.ttf   —— 日文（可变字重）
#
# 为什么不再用 SystemFont 找系统字体：之前按名字列表找 Impact / PingFang /
# 微软雅黑，换台机器（没装某个字 / 系统不同）菜单字就变样，而且英文以外
# 的界面语言根本没法保证字形。打包字库后三台机器三台系统长得一样。
#
# 展示字体按界面语言挑字库：英文 → Anton，中文 → Noto Sans SC，日文 → Noto Sans JP。
# 中文日文字库是可变字体，默认实例（wght 最小档）是发丝粗细 —— **必须按 weight
# 调 wght 轴**，不调的话整个菜单细得像没加载完。
# **不再施加合成的斜切（skew）**：FontVariation 的 skew 会让整行字往右倒 ——
# 汉字没有斜体，粗黑体一 skew 就歪；英文 Anton 斜过来也是整行歪（用户明确要求
# 「中文、英文都不要歪」）。三语言统一切正体，NFS 的味道靠字重 + 描边撑。
# 品牌字（LOGO / 车型名 / 赛道名这些不翻译的拉丁文）传 latin=true 固定 Anton。

const FONT_LATIN := "res://assets/fonts/Anton-Regular.ttf"
const FONT_SC := "res://assets/fonts/NotoSansSC-VF.ttf"
const FONT_JP := "res://assets/fonts/NotoSansJP-VF.ttf"

static var _font_cache: Dictionary = {}
static var _display_cache: Dictionary = {}
## 字库文件（按路径缓存，只 load 一次）
static var _files: Dictionary = {}
## OpenType 的 wght 轴 tag（-1 = 还没算过）
static var _wght_tag := -1

## NFS 风格的展示字体：粗体。
##
## **不再施加合成斜切**：`_slant` 只是为了不惊动各调用点（都还按旧签名传值），
## 实际一律正体 —— 合成斜体（skew）让整行字往右倒，中文汉字、英文 Anton 都不例外，
## 看着就是「歪」。字形风格靠 weight（SC/JP 的 wght 轴）和描边来撑。
## weight：中文日文字库按它调 wght 轴（700~900）；Anton 单字重，忽略。
## latin：固定用拉丁展示字（品牌 / 车型名 / 赛道名 —— 这些不随语言翻译，
##        中文界面里也保持 NFS 原版的拉丁字形）。
static func display_font(weight: int = 900, _slant: float = -0.22, embolden: float = 0.0, latin: bool = false) -> Font:
	var base := _lang_font(latin)
	var path := base.resource_path if base != null else ""
	var key := "%s_%d_%.2f" % [path, weight, embolden]
	if _display_cache.has(key):
		return _display_cache[key]
	var fv := FontVariation.new()
	fv.base_font = base
	fv.variation_embolden = embolden
	if path != FONT_LATIN:
		fv.variation_opentype = {_wght(): float(weight)}
	_display_cache[key] = fv
	return fv

## 正文字体：HUD 数字、提示条、设置项说明这类「小字」。
## 英文 / 中文都用 Noto Sans SC（它的拉丁字形是 Source Sans 一系，干净），
## 日文用 JP —— 正文经常中英混排，一个字库能显示全部字符最省事。
## `_italic` 保留参数位（速度表盘 / 加载页标题还在传 true），
## 同样不再施加合成斜切 —— 见 display_font 的注释，界面统一正体。
static func font(weight: int = 500, _italic: bool = false) -> Font:
	var base := _file(FONT_JP if I18n.lang() == "ja" else FONT_SC)
	var path := base.resource_path if base != null else ""
	var key := "%s_%d" % [path, weight]
	if _font_cache.has(key):
		return _font_cache[key]
	var fv := FontVariation.new()
	fv.base_font = base
	if path != "":
		fv.variation_opentype = {_wght(): float(weight)}
	_font_cache[key] = fv
	return fv

## 当前界面语言对应的展示字库：英文 Anton、中文 SC、日文 JP；latin=true 恒为 Anton
static func _lang_font(latin: bool = false) -> FontFile:
	_ensure_files()
	if latin:
		return _file(FONT_LATIN)
	var lang := I18n.lang()
	if lang == "zh_CN":
		return _file(FONT_SC)
	if lang == "ja":
		return _file(FONT_JP)
	return _file(FONT_LATIN)

static func _file(path: String) -> FontFile:
	if _files.has(path):
		return _files[path]
	var f := load(path) as FontFile
	_files[path] = f
	return f

## 缺字兜底：Anton → SC → JP，一条链，不绕回去。
##
## 为什么要兜底：Anton 只有拉丁字形 —— 键位格里的 ↑↓←→、▲▼、∞、全角标点
## 它都没有，SC 全有；SC 又能补 JP 偶尔缺的简体字。
## 不能写成三个互相指（Anton↔SC↔JP）：Godot 会报 "Cyclic font fallback"
## 然后把整条链丢掉 —— 等于没兜底。
static func _ensure_files() -> void:
	var anton := _file(FONT_LATIN)
	var sc := _file(FONT_SC)
	var jp := _file(FONT_JP)
	if anton == null or sc == null or jp == null:
		return
	if anton.fallbacks.is_empty():
		var fb: Array[Font] = [sc]
		anton.fallbacks = fb
	if sc.fallbacks.is_empty():
		var fb2: Array[Font] = [jp]
		sc.fallbacks = fb2

## 变量字体的 wght 轴 tag（OpenType 里就是 "wght" 四个字节）
static func _wght() -> int:
	if _wght_tag < 0:
		var ts := TextServerManager.get_primary_interface()
		_wght_tag = ts.name_to_tag("wght") if ts != null else 0
	return _wght_tag

static func flat_box(bg: Color, border: Color, border_w: int = 1, radius: int = 10, pad: Vector4 = Vector4(16, 12, 16, 12)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad.x
	sb.content_margin_top = pad.y
	sb.content_margin_right = pad.z
	sb.content_margin_bottom = pad.w
	sb.anti_aliasing = true
	return sb

static func make_label(text: String, size: int, color: Color = C_TEXT, weight: int = 500, italic: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(weight, italic))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

static func thick_line(color: Color, height: int = 2) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.custom_minimum_size = Vector2(0, height)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

static func vline(color: Color, width: int = 2) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.custom_minimum_size = Vector2(width, 0)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

static func hbox(sep: int = 8) -> HBoxContainer:
	var b := HBoxContainer.new()
	b.add_theme_constant_override("separation", sep)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b

static func vbox(sep: int = 8) -> VBoxContainer:
	var b := VBoxContainer.new()
	b.add_theme_constant_override("separation", sep)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b

static func spacer(expand_h: bool = true, expand_v: bool = false, min_size: Vector2 = Vector2.ZERO) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.custom_minimum_size = min_size
	if expand_h:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if expand_v:
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return c

static func apply_button_style(b: Button, normal: StyleBoxFlat, hover: StyleBoxFlat, pressed: StyleBoxFlat, focus: StyleBoxFlat = null) -> void:
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("disabled", normal)
	b.add_theme_stylebox_override("focus", focus if focus != null else pressed)
	# Kill default button text padding noise; we usually place custom content.
	b.add_theme_color_override("font_color", C_TEXT)
	b.add_theme_color_override("font_hover_color", C_TEXT)
	b.add_theme_color_override("font_pressed_color", C_ON_ACCENT)
	b.add_theme_color_override("font_focus_color", C_TEXT)
