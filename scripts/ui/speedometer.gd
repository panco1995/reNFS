class_name Speedometer
extends Control
## 圆形仪表盘（右下角）—— 样式参考 race 项目的速度表。
##
## 盘面：近黑半透明底盘 + 一圈速度弧（进度弧青柠，进红区转橙红）+ 40 格刻度
## + 9 个刻度数字 + 内圈转速弧 + 细指针 + 盘心的大号速度 + 盘底挡位框。
##
## 全部用 _draw 画：指针、刻度数字、弧段必须按同一个角度严格对齐，
## 用 Control 拼装做不到 —— 弧是一个整体，指针是它上面的一根线。
##
## 量程：320 km/h。8 格 × 40 km/h，主刻度（每 5 格）正好落在 0/40/…/320 上，
## 刻度数字就是这几个值。各车理论极速 213~358 km/h（齿比 × 轮胎半径算的），
## 320 能让最快的车用到表盘 90% 以上，慢的车也不至于空一大半。

const DIAL_BG_RADIUS := 122.0   ## 底盘半径 (px)
const DIAL_RADIUS := 86.0       ## 速度弧半径
const ARC_WIDTH := 13.0         ## 速度弧带宽
const START_DEG := 140.0        ## 弧起点（左下）
const SWEEP_DEG := 260.0        ## 弧扫过的角度（经顶部到右下）
const RED_FROM := 0.75          ## 红区起点（占满程的比例）
const TICKS := 40               ## 刻度格数（每 5 格一根主刻度 → 9 个数字位）
const MAX_KMH := 320.0          ## 表盘满程 (km/h)
const RPM_RADIUS := 50.0        ## 转速弧半径（在刻度数字内侧）
const RPM_WIDTH := 4.0
const RPM_REDLINE := 0.84       ## 转速红区
const DIAL_SIZE := 260.0        ## 控件边长 (px)

var speed_kmh := 0.0
var rpm := 0.0
var rpm_ratio := 0.0
var gear := "N"

var _font_num: Font
var _font_small: Font
var _font_bold: Font
var _gear_box := StyleBoxFlat.new()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(DIAL_SIZE, DIAL_SIZE)
	_font_num = RenfsUI.font(600, true)
	_font_small = RenfsUI.font(700, true)
	_font_bold = RenfsUI.font(800, true)
	_gear_box.bg_color = Color(0.10, 0.11, 0.13, 0.88)
	_gear_box.set_corner_radius_all(6)
	_gear_box.set_border_width_all(1)
	_gear_box.border_color = Color(1, 1, 1, 0.22)

## Feed the dial. Called every frame by the HUD.
func set_state(p_speed_kmh: float, p_rpm: float, p_rpm_ratio: float, p_gear: String) -> void:
	speed_kmh = p_speed_kmh
	rpm = p_rpm
	rpm_ratio = clampf(p_rpm_ratio, 0.0, 1.0)
	gear = p_gear
	queue_redraw()

## 指针角度（弧度）。速度越大角度越大 = 顺时针转，和真表盘一致。
##
## 静态函数：门禁直接调它验方向对不对（tools/test_dial.gd）。
## 表盘画反了不会报错，只会觉得「指针指的位置跟数字对不上」，只有看图才发现。
static func needle_angle(ratio: float) -> float:
	return deg_to_rad(START_DEG) + deg_to_rad(SWEEP_DEG) * clampf(ratio, 0.0, 1.0)

## 第 i 个刻度上的速度值 (km/h)。i = 0..8，对应 0 .. MAX_KMH。
static func tick_value(index: int) -> float:
	return MAX_KMH * float(index) / 8.0

func _draw() -> void:
	var c := size * 0.5
	var start_a := deg_to_rad(START_DEG)
	var sweep := deg_to_rad(SWEEP_DEG)
	var ratio := clampf(speed_kmh / MAX_KMH, 0.0, 1.0)

	# --- 底盘：近黑半透明 + 外圈细描边。底色要够暗 —— 底下的路面是亮的
	# 白色，透上来会把刻度数字淹掉（0.66 不够，0.82 才行）。
	draw_circle(c, DIAL_BG_RADIUS, Color(0.04, 0.05, 0.07, 0.82))
	draw_arc(c, DIAL_BG_RADIUS - 1.0, 0.0, TAU, 72, Color(1, 1, 1, 0.12), 2.0, true)

	_draw_speed_arc(c, start_a, sweep, ratio)
	_draw_ticks(c, start_a, sweep)
	_draw_rpm_arc(c, start_a, sweep)
	_draw_needle(c, start_a, sweep, ratio)
	_draw_readout(c)

# ------------------------------------------------------------------ speed arc

## 速度弧：暗色底槽 + 红区底纹 + 当前速度的进度弧。
##
## 进度弧进到红区就换成橙红 —— 高速时整圈弧的颜色会自己报警，
## 不用去盯着指针看它压在哪个刻度上。
func _draw_speed_arc(c: Vector2, start_a: float, sweep: float, ratio: float) -> void:
	draw_arc(c, DIAL_RADIUS, start_a, start_a + sweep, 96, Color(1, 1, 1, 0.13), ARC_WIDTH, true)
	# 红区底纹：提示这段是极限区，不跟着速度变
	draw_arc(c, DIAL_RADIUS, start_a + sweep * RED_FROM, start_a + sweep, 32,
		Color(1.0, 0.36, 0.22, 0.22), ARC_WIDTH, true)
	if ratio <= 0.0:
		return
	var red_start := start_a + sweep * RED_FROM
	if ratio <= RED_FROM:
		draw_arc(c, DIAL_RADIUS, start_a, start_a + sweep * ratio, 64,
			RenfsUI.C_ACCENT, ARC_WIDTH, true)
	else:
		draw_arc(c, DIAL_RADIUS, start_a, red_start, 48, RenfsUI.C_ACCENT, ARC_WIDTH, true)
		draw_arc(c, DIAL_RADIUS, red_start, start_a + sweep * ratio, 24,
			RenfsUI.C_WARN, ARC_WIDTH, true)

# ------------------------------------------------------------------ ticks

## 40 格刻度，每 5 格一根主刻度（主刻度上写数字）。
func _draw_ticks(c: Vector2, start_a: float, sweep: float) -> void:
	for i in TICKS + 1:
		var t := float(i) / float(TICKS)
		var a := start_a + sweep * t
		var dir := Vector2(cos(a), sin(a))
		var major := i % 5 == 0
		var col := Color(1, 1, 1, 0.85) if not major else Color(1, 1, 1, 0.95)
		var r1 := DIAL_RADIUS + (6.0 if major else 3.0)
		draw_line(c + dir * (DIAL_RADIUS - 6.0), c + dir * r1, col, 2.2 if major else 1.4, true)
	# 9 个刻度数字（弧内侧）。往里挪一点：太贴着弧的话，弧一亮起来
	# （进度弧爬到红区那段）数字就糊在色块上。
	for i in 9:
		var t := float(i) / 8.0
		var a := start_a + sweep * t
		var dir := Vector2(cos(a), sin(a))
		var p := c + dir * (DIAL_RADIUS - 21.0) - Vector2(20, -4)
		var txt := str(int(round(MAX_KMH * t)))
		draw_string_outline(_font_num, p, txt, HORIZONTAL_ALIGNMENT_CENTER, 40, 11, 3,
			Color(0, 0, 0, 0.85))
		draw_string(_font_num, p, txt, HORIZONTAL_ALIGNMENT_CENTER, 40, 11, Color(1, 1, 1, 0.78))

# ------------------------------------------------------------------ rpm arc

## 内圈转速弧：比速度表细一圈，在刻度数字里面。
func _draw_rpm_arc(c: Vector2, start_a: float, sweep: float) -> void:
	draw_arc(c, RPM_RADIUS, start_a, start_a + sweep, 72, Color(1, 1, 1, 0.10), RPM_WIDTH, true)
	if rpm_ratio <= 0.0:
		return
	var red_start := start_a + sweep * RPM_REDLINE
	if rpm_ratio <= RPM_REDLINE:
		draw_arc(c, RPM_RADIUS, start_a, start_a + sweep * rpm_ratio, 48,
			RenfsUI.C_ACCENT_SOFT, RPM_WIDTH, true)
	else:
		draw_arc(c, RPM_RADIUS, start_a, red_start, 40, RenfsUI.C_ACCENT_SOFT, RPM_WIDTH, true)
		draw_arc(c, RPM_RADIUS, red_start, start_a + sweep * rpm_ratio, 16,
			RenfsUI.C_WARN, RPM_WIDTH, true)

# ------------------------------------------------------------------ needle

## 指针：细橙红线，从盘心往外指，停在刻度数字内侧。
func _draw_needle(c: Vector2, start_a: float, sweep: float, ratio: float) -> void:
	var na := start_a + sweep * ratio
	var ndir := Vector2(cos(na), sin(na))
	draw_line(c, c + ndir * (DIAL_RADIUS - 22.0), RenfsUI.C_WARN, 3.0, true)
	# 轴心小圆盘：没有它指针像一根悬空的线
	draw_circle(c, 6.0, Color(0.10, 0.11, 0.13, 0.95))
	draw_arc(c, 6.0, 0.0, TAU, 16, Color(1, 1, 1, 0.30), 1.2, true)

# ------------------------------------------------------------------ readout

## 盘心：大号速度 + KM/H + 转速读数；盘底：挡位框。
func _draw_readout(c: Vector2) -> void:
	# 转速数字（盘心上方，给大号速度让出位置）。带深色描边：指针会从这儿
	# 穿过去，压着字的那一段要还看得清。
	var rpm_pos := c + Vector2(-45, -18)
	draw_string_outline(_font_small, rpm_pos, "%d RPM" % int(round(rpm)),
		HORIZONTAL_ALIGNMENT_CENTER, 90, 13, 3, Color(0, 0, 0, 0.85))
	draw_string(_font_small, rpm_pos, "%d RPM" % int(round(rpm)),
		HORIZONTAL_ALIGNMENT_CENTER, 90, 13, Color(0.80, 0.86, 0.64, 0.95))
	# 大号速度
	draw_string(_font_bold, c + Vector2(-60, 50), "%d" % int(round(speed_kmh)),
		HORIZONTAL_ALIGNMENT_CENTER, 120, 46, RenfsUI.C_TEXT)
	draw_string(_font_small, c + Vector2(-40, 74), "KM/H", HORIZONTAL_ALIGNMENT_CENTER, 80, 15,
		Color(0.80, 0.85, 0.92))
	# 挡位框：盘底正中
	var gsz := Vector2(38.0, 30.0)
	var gp := c + Vector2(0.0, 104.0)
	draw_style_box(_gear_box, Rect2(gp - gsz * 0.5, gsz))
	var gear_col := RenfsUI.C_WARN if gear == "R" else RenfsUI.C_TEXT
	draw_string(_font_bold, gp - Vector2(19, -9), gear, HORIZONTAL_ALIGNMENT_CENTER, 38, 24, gear_col)
