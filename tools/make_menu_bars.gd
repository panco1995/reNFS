extends SceneTree
## 生成主菜单的菜单条底图 —— 按 design/main.png 那套 NFS 风格的斜切条重画。
##
## 用法：godot --path . --script res://tools/make_menu_bars.gd
##
## 为什么自己画而不直接用原版那两张（Menu_Button_*.png）：原版是「亮银渐变 +
## 左侧三条装饰斜条纹 + 右端方格旗」，跟设计稿对不上 —— 设计稿里未选中的条是
## 近黑的底 + 一根细银边，选中的条是电光蓝描边 + 外发光，**左边干干净净没有
## 条纹**，右端的方格旗也做得更暗更含蓄。文字的位置也跟着变（设计稿的文字
## 紧挨着斜边起排）。
##
## 输出（贴图尺寸 = 显示尺寸 470×46 的 2 倍）：
##   assets/image/Menu_Bar_Normal.png    未选中：暗底 + 细银边 + 暗方格旗
##   assets/image/Menu_Bar_Selected.png  选中：深蓝底 + 电光蓝描边发光 + 亮方格旗

const OUT_DIR := "res://assets/image/"

## 贴图尺寸（菜单条显示 470×46，这里画 2 倍，缩放时开 mipmap 才不毛刺）
const W := 940
const H := 92

## 斜切量：条子从下往上往右歪这么多像素（贴图坐标）。
## 设计稿里 70 px 高的条子歪 42 px 左右，取这个比例（≈0.46 倍条高）。
const SLANT := 42.0
## 方格旗占的宽度比例
const FLAG_RATIO := 0.22
## 描边宽度（贴图坐标）
const BORDER := 3.0
## 外发光半径（贴图坐标），只有选中态有
const GLOW := 18.0
## 方格旗的格子数（横 × 纵）
const FLAG_COLS := 4
const FLAG_ROWS := 2

## 未选中态配色
const N_TOP := Color("171c23")
const N_BOTTOM := Color("05070a")
const N_BORDER := Color("8d97a4")
const N_FLAG_LIGHT := Color("39414b")
const N_FLAG_DARK := Color("15191f")

## 选中态配色
const S_TOP := Color("0c1c40")
const S_BOTTOM := Color("030a1c")
const S_BORDER := Color("6fb0ff")
const S_GLOW := Color("2f7dff")
const S_FLAG_LIGHT := Color("a9c9f7")
const S_FLAG_DARK := Color("3f5f96")


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_save("Menu_Bar_Normal.png", _draw_bar(false))
	_save("Menu_Bar_Selected.png", _draw_bar(true))
	quit(0)


func _save(file_name: String, img: Image) -> void:
	var path := ProjectSettings.globalize_path(OUT_DIR + file_name)
	var err := img.save_png(path)
	print("[BAR] %s -> %s (%dx%d)" % [
		"ok" if err == OK else "FAILED", path, img.get_width(), img.get_height()])


## 画一条斜切条。selected 只改配色与发光，形状完全一样 —— 两态的剪影必须一致，
## 不然选中时整条会跳一下。
func _draw_bar(selected: bool) -> Image:
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var body_top: Color = S_TOP if selected else N_TOP
	var body_bottom: Color = S_BOTTOM if selected else N_BOTTOM
	var border: Color = S_BORDER if selected else N_BORDER
	var glow: Color = S_GLOW if selected else Color(0, 0, 0, 0)
	var flag_light: Color = S_FLAG_LIGHT if selected else N_FLAG_LIGHT
	var flag_dark: Color = S_FLAG_DARK if selected else N_FLAG_DARK

	var flag_x := float(W) * (1.0 - FLAG_RATIO)
	var cell_w := (float(W) - flag_x) / float(FLAG_COLS)

	for y in H:
		var t := float(y) / float(H - 1)
		# 斜切：上边比下边往右偏 SLANT，右端同样偏（整条是个平行四边形）
		var xl := SLANT * (1.0 - t)
		var xr := float(W) - SLANT * (1.0 - t)
		# 斜切框里的横向坐标（方格旗的格子要跟着条子一起歪）
		var skew := SLANT * (1.0 - t)
		for x in W:
			var c := Color(0, 0, 0, 0)
			if x >= xl and x <= xr:
				# 主体：从上到下渐暗
				var body := body_top.lerp(body_bottom, t)
				# 顶部内侧一点点更亮，做倒角（只 2 px，别变成白边）
				if y < 2:
					body = body.lerp(Color(1, 1, 1, 1), 0.06)
				# 方格旗：竖直的一块，格子本身跟着条子歪
				if x >= flag_x:
					var u := float(x) - skew
					var col_idx := int(floor((u - flag_x) / cell_w))
					var row_idx := int(t * FLAG_ROWS)
					var fcol := flag_light if (col_idx + row_idx) % 2 == 0 else flag_dark
					# 只在最右端淡出，其余保持实心，格子才看得清
					var fa := clampf((float(W) - float(x)) / (0.18 * (float(W) - flag_x)), 0.0, 1.0)
					body = body.lerp(fcol, fa)
				c = body
				# 描边：上、下、左斜边各 1~2 px（右边不描，让方格旗自然散掉）
				if y < int(BORDER) or y >= H - int(BORDER) or (x - xl) < BORDER:
					c = c.lerp(border, 0.9)
			else:
				# 条子外面：只有选中态有外发光
				var d := INF
				if x < xl:
					d = xl - x
				elif x > xr:
					d = x - xr
				if d < GLOW:
					var ga := pow(1.0 - d / GLOW, 2.2) * 0.8
					c = Color(glow.r, glow.g, glow.b, ga)
			img.set_pixel(x, y, c)
	return img
