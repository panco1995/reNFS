extends SceneTree
## 预览一条自研赛道（source/tracks/*.yaml 编译出来的那种）。
##
##   godot --path . --resolution 1600x900 -s res://tools/preview_track.gd -- \
##       <track_id> top <out.png> [s] [half_width_m] [height_m]
##   godot --path . --resolution 1600x900 -s res://tools/preview_track.gd -- \
##       <track_id> eye <out.png> [s] [look] [fov]
##
## top = 正上方俯视（s 是镜头中心对准的弧长）
## eye = 驾驶位视角（look: fwd 前方 / back 后方 / side 侧方 / inl 左前 / inr 右前
##       / 一个弧长 = 看那个位置）
##
## 必须开窗口 —— 无头模式下拿不到画面。

func _initialize() -> void:
	_run()


func _run() -> void:
	WindowHelper.hide_offscreen()
	await process_frame
	var args := OS.get_cmdline_user_args()
	if args.size() < 3:
		print("用法：preview_track.gd -- <track_id> <top|eye> <out.png> [参数...]")
		quit(1)
		return
	var track_id := str(args[0])
	var mode := str(args[1])
	var out := str(args[2])
	var rest: Array = args.slice(3)

	var sess := RaceSession.new()
	get_root().add_child(sess)
	var ok: bool = await sess.build(track_id, "gt1")
	if not ok:
		print("赛道 ", track_id, " 建不出来")
		quit(1)
		return
	var track: TrackData = sess.track_data

	if mode == "top":
		await _top(sess, track, out, rest)
	else:
		await _eye(sess, track, out, rest)
	quit()


## 正上方俯视：镜头对准弧长 s 处，半宽 half 米，悬在地面上方 height 米。
func _top(sess: Node, track: TrackData, out: String, rest: Array) -> void:
	var s := float(rest[0]) if rest.size() > 0 else 0.0
	var half := float(rest[1]) if rest.size() > 1 else 700.0
	var height := float(rest[2]) if rest.size() > 2 else 900.0
	var p := _at(track, s)
	print("[PREVIEW] 俯视 s=%.0f 中心=(%.1f, %.1f, %.1f)" % [s, p.x, p.y, p.z])

	var cam := Camera3D.new()
	sess.add_child(cam)
	cam.current = true
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = half * 2.0
	cam.near = 1.0
	cam.far = 8000.0
	cam.look_at_from_position(Vector3(p.x, p.y + height, p.z), Vector3(p.x, p.y, p.z), Vector3(0, 0, -1))
	# 关雾：正上方看地形，雾会把它全糊掉
	var env := get_root().get_world_3d().environment
	if env != null:
		env.fog_enabled = false
		env.ambient_light_energy = 1.6
		env.tonemap_exposure = 1.2
	await _shot(out)


## 驾驶位视角：镜头在弧长 s 处的路面上方 1.6 m。
func _eye(sess: Node, track: TrackData, out: String, rest: Array) -> void:
	var s := float(rest[0]) if rest.size() > 0 else 0.0
	var look := str(rest[1]) if rest.size() > 1 else "fwd"
	var fov := float(rest[2]) if rest.size() > 2 else 70.0
	var here := _at(track, s)
	var pos := here + Vector3(0.0, 1.6, 0.0)
	var target := pos
	match look:
		"back":
			target = _at(track, s - 60.0) + Vector3(0.0, 1.0, 0.0)
		"side":
			target = _at(track, s + 30.0) + Vector3(0.0, 1.0, 0.0)
		"inl", "inr":
			# 看向弯心（回头弯内侧那块空地）
			var br := track.bracket_at(s)
			var sa := track.sample(int(br.ia))
			var sb := track.sample(int(br.ib))
			var tt := float(br.t)
			var tx := lerpf(float(sa.tx), float(sb.tx), tt)
			var tz := lerpf(float(sa.tz), float(sb.tz), tt)
			var sign := 1.0 if look == "inl" else -1.0
			target = pos + Vector3(tz * sign, 0.0, -tx * sign) * 280.0
		"fwd":
			target = _at(track, s + 40.0) + Vector3(0.0, 1.2, 0.0)
		_:
			target = _at(track, float(look)) + Vector3(0.0, 1.0, 0.0)
	print("[PREVIEW] 驾驶位 s=%.0f 看 %s  pos=%s" % [s, look, str(pos)])

	var cam := Camera3D.new()
	sess.add_child(cam)
	cam.current = true
	cam.fov = fov
	cam.near = 0.2
	cam.far = 8000.0
	cam.look_at_from_position(pos, target, Vector3.UP)
	await _shot(out)


## 位置：弧长 s 处的中线（两个采样之间插值）。
func _at(track: TrackData, s: float) -> Vector3:
	var br := track.bracket_at(s)
	var a := track.sample(int(br.ia))
	var b := track.sample(int(br.ib))
	var t := float(br.t)
	return Vector3(lerpf(float(a.x), float(b.x), t), lerpf(float(a.y), float(b.y), t),
		lerpf(float(a.z), float(b.z), t))


## 等几帧再截图。死等 frame_post_draw 是个陷阱：窗口被盖住时它永远不触发。
func _shot(out: String) -> void:
	for i in 8:
		await process_frame
	get_root().get_texture().get_image().save_png(out)
	print("[PREVIEW] saved ", out)
