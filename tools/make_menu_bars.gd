extends SceneTree
## 生成主菜单的菜单条底图 —— NFS 风格的横条（直角矩形 + 右端方格旗）。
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
##   assets/image/Menu_Bar_Confirm.png   确认键常态：暗绿底 + 绿边（NEXT / START）
##   assets/image/Menu_Bar_Confirm_Selected.png
##                                     确认键选中：亮绿底 + 白边 + 绿发光
##   assets/image/Menu_Bar_Cancel.png    取消键常态：暗红底 + 红边（BACK）
##   assets/image/Menu_Bar_Cancel_Selected.png
##                                     取消键选中：亮红底 + 白边 + 红发光
##
## 确认 / 取消两套贴图：绿 = 确认（NEXT / START），红 = 取消（BACK），
## 并排时一眼分得开 —— 游戏中确认 / 取消按钮最常见的配色区分。按钮条**不带方格
## 旗**：方格旗是菜单项的装饰，确认 / 取消是操作按钮，要干净。

const OUT_DIR := "res://assets/image/"

## 贴图尺寸（菜单条显示 470×46，这里画 2 倍，缩放时开 mipmap 才不毛刺）
const W := 940
const H := 92

## 斜切量：条子从下往上往右歪这么多像素（贴图坐标）。
##
## 现在是 0 —— 菜单条改成直角矩形。原来的 42 px 是照着 design/main.png
## 那套斜切条画的，但斜角在密集菜单里看着发散，四条并排尤其明显，
## 直角更利落。
const SLANT := 0.0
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

## 确认键常态：暗绿底 + 亮绿边（绿 = 确认 / 前进）
const C_TOP := Color("1c7a44")
const C_BOTTOM := Color("0a3a20")
const C_BORDER := Color("7ce0a4")
const C_GLOW := Color("2fbf62")

## 确认键选中：更亮的绿底 + 白边 + 绿发光
const CS_TOP := Color("2fbf62")
const CS_BOTTOM := Color("12793c")
const CS_BORDER := Color("c8ffdd")
const CS_GLOW := Color("2fbf62")

## 取消键常态：暗红底 + 亮红边（红 = 取消 / 后退）
const X_TOP := Color("8a2028")
const X_BOTTOM := Color("3d0b10")
const X_BORDER := Color("ff8a8a")
const X_GLOW := Color("ff4a52")

## 取消键选中：更亮的红底 + 白边 + 红发光
const XS_TOP := Color("e2454d")
const XS_BOTTOM := Color("8a1a22")
const XS_BORDER := Color("ffd0d2")
const XS_GLOW := Color("ff4a52")


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_save("Menu_Bar_Normal.png", _draw_bar(0, false))
	_save("Menu_Bar_Selected.png", _draw_bar(0, true))
	_save("Menu_Bar_Confirm.png", _draw_bar(1, false))
	_save("Menu_Bar_Confirm_Selected.png", _draw_bar(1, true))
	_save("Menu_Bar_Cancel.png", _draw_bar(2, false))
	_save("Menu_Bar_Cancel_Selected.png", _draw_bar(2, true))
	quit(0)


func _save(file_name: String, img: Image) -> void:
	var path := ProjectSettings.globalize_path(OUT_DIR + file_name)
	var err := img.save_png(path)
	print("[BAR] %s -> %s (%dx%d)" % [
		"ok" if err == OK else "FAILED", path, img.get_width(), img.get_height()])


## 画一条斜切条。
##
## kind 决定这一族：0 = 普通菜单项（带方格旗），1 = 确认键（绿底，无旗），
## 2 = 取消键（红底，无旗）。selected 只改配色与发光，形状完全一样 ——
## 两态的剪影必须一致，不然选中时整条会跳一下。
func _draw_bar(kind: int, selected: bool) -> Image:
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var body_top: Color
	var body_bottom: Color
	var border: Color
	var glow: Color
	var flag_light: Color
	var flag_dark: Color
	match kind:
		1:
			body_top = CS_TOP if selected else C_TOP
			body_bottom = CS_BOTTOM if selected else C_BOTTOM
			border = CS_BORDER if selected else C_BORDER
			glow = CS_GLOW if selected else Color(0, 0, 0, 0)
			flag_light = N_FLAG_LIGHT
			flag_dark = N_FLAG_DARK
		2:
			body_top = XS_TOP if selected else X_TOP
			body_bottom = XS_BOTTOM if selected else X_BOTTOM
			border = XS_BORDER if selected else X_BORDER
			glow = XS_GLOW if selected else Color(0, 0, 0, 0)
			flag_light = N_FLAG_LIGHT
			flag_dark = N_FLAG_DARK
		_:
			body_top = S_TOP if selected else N_TOP
			body_bottom = S_BOTTOM if selected else N_BOTTOM
			border = S_BORDER if selected else N_BORDER
			glow = S_GLOW if selected else Color(0, 0, 0, 0)
			flag_light = S_FLAG_LIGHT if selected else N_FLAG_LIGHT
			flag_dark = S_FLAG_DARK if selected else N_FLAG_DARK

	# 方格旗只给普通菜单项 —— 确认 / 取消是操作按钮，不要这层装饰。
	var with_flag := kind == 0
	var flag_x := float(W) * (1.0 - FLAG_RATIO)
	var cell_w := (float(W) - flag_x) / float(FLAG_COLS)

	for y in H:
		var t := float(y) / float(H - 1)
		# 条子的左右边界：SLANT = 0 时就是直角矩形（xl = 0，xr = W）
		var xl := SLANT * (1.0 - t)
		var xr := float(W) - SLANT * (1.0 - t)
		# 斜切框里的横向坐标（方格旗的格子要跟着条子一起歪；直角时 skew = 0）
		var skew := SLANT * (1.0 - t)
		for x in W:
			var c := Color(0, 0, 0, 0)
			if x >= xl and x <= xr:
				# 主体：从上到下渐暗
				var body := body_top.lerp(body_bottom, t)
				# 顶部内侧一点点更亮，做倒角（只 2 px，别变成白边）
				if y < 2:
					body = body.lerp(Color(1, 1, 1, 1), 0.06)
				# 方格旗：竖直的一块，格子本身跟着条子歪（只有普通菜单项才有）
				if with_flag and x >= flag_x:
					var u := float(x) - skew
					var col_idx := int(floor((u - flag_x) / cell_w))
					var row_idx := int(t * FLAG_ROWS)
					var fcol := flag_light if (col_idx + row_idx) % 2 == 0 else flag_dark
					# 只在最右端淡出，其余保持实心，格子才看得清
					var fa := clampf((float(W) - float(x)) / (0.18 * (float(W) - flag_x)), 0.0, 1.0)
					body = body.lerp(fcol, fa)
				c = body
				# 描边：上、下、左边各 1~2 px（右边不描，让方格旗自然散掉）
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
