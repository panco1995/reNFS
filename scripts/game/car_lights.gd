class_name CarLights
extends Node3D
## 车灯：车头两盏射灯（远光 / 近光）+ 灯罩发光片。
##
## ## 灯位是怎么定的
##
## 从**车模包围盒**推的（车头是 -Z，见 Minimap.yaw_of 的约定），不是精确的零件
## 锚点 —— 原始资产里没有零件级坐标：NFS5 的大灯只是 page_N 图集里的一块贴图
## 区域，build_assets.mjs 切出来的 surface 名字是贴图页名（page_0 / page_3…），
## 认不出哪块是大灯。所以灯位是按比例推的：横向 30% 半宽、纵向 30% 车高。
##
## 推出来的位置差几厘米 —— 光源和发光片差这点看不出来。

## 车灯档位
const MODE_HIGH := 0   ## 远光
const MODE_LOW := 1    ## 近光
const MODE_OFF := 2    ## 关

const HEAD_COLOR := Color(1.0, 0.96, 0.86)

## 档位 → 射灯参数：角度 / 射程 / 能量
const HIGH_ANGLE := 56.0
const HIGH_RANGE := 140.0
const HIGH_ENERGY := 6.0
const LOW_ANGLE := 28.0
const LOW_RANGE := 45.0
const LOW_ENERGY := 2.6

## 灯罩发光片的能量：远光更亮一点
const LENS_HIGH := 3.2
const LENS_LOW := 1.3
const LENS_OFF := 0.0

var mode := MODE_OFF

var _head_lights: Array[SpotLight3D] = []
var _lens_mats: Array[StandardMaterial3D] = []


## 建灯。bounds_min / bounds_max 是车模包围盒（车头在 -Z）。
func setup(bounds_min: Vector3, bounds_max: Vector3) -> void:
	var width := bounds_max.x - bounds_min.x
	var height := bounds_max.y - bounds_min.y
	var length := bounds_max.z - bounds_min.z

	# 大灯：车头两侧，略高于保险杠
	var head_z := bounds_min.z + length * 0.03
	var head_y := bounds_min.y + height * 0.30
	var head_x := width * 0.30

	for sx in [-1.0, 1.0]:
		var light := SpotLight3D.new()
		light.name = "HeadLight%s" % ("L" if sx < 0.0 else "R")
		light.position = Vector3(head_x * sx, head_y, head_z)
		# SpotLight3D 沿自身 -Z 照射 —— 正好是车头方向，不用转。
		# 略微朝下（-4°）：光斑落在车前而不是天上。
		light.rotation_degrees = Vector3(-4.0, 0.0, 0.0)
		light.light_color = HEAD_COLOR
		light.spot_angle = LOW_ANGLE
		light.spot_angle_attenuation = 0.7
		light.spot_attenuation = 0.9
		light.light_specular = 0.6
		light.light_energy = 0.0
		light.spot_range = LOW_RANGE
		# 车灯阴影很贵（多一盏要重算阴影图），而且晚上也看不出车灯投影，
		# 所以不投阴影。
		light.shadow_enabled = false
		add_child(light)
		_head_lights.append(light)

		# 灯罩：一片小的自发光片，模拟「灯亮了」
		var lens_mat := StandardMaterial3D.new()
		lens_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lens_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		lens_mat.albedo_color = Color(0.55, 0.55, 0.52, 1.0)
		lens_mat.emission_enabled = true
		lens_mat.emission = HEAD_COLOR
		lens_mat.emission_energy_multiplier = LENS_OFF
		lens_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		var lens := MeshInstance3D.new()
		lens.name = "HeadLens%s" % ("L" if sx < 0.0 else "R")
		lens.mesh = _quad(Vector2(0.26, 0.11))
		lens.material_override = lens_mat
		lens.position = Vector3(head_x * sx, head_y, head_z - 0.02)
		add_child(lens)
		_lens_mats.append(lens_mat)


func _quad(size: Vector2) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = size
	return q


## 切档位：远光 / 近光 / 关。
func set_mode(p_mode: int) -> void:
	mode = p_mode
	var angle := LOW_ANGLE
	var rng := LOW_RANGE
	var energy := 0.0
	var lens := LENS_OFF
	match p_mode:
		MODE_HIGH:
			angle = HIGH_ANGLE
			rng = HIGH_RANGE
			energy = HIGH_ENERGY
			lens = LENS_HIGH
		MODE_LOW:
			angle = LOW_ANGLE
			rng = LOW_RANGE
			energy = LOW_ENERGY
			lens = LENS_LOW
		_:
			pass
	for l in _head_lights:
		l.spot_angle = angle
		l.spot_range = rng
		l.light_energy = energy
		# 关灯时直接 visible = false：energy=0 的灯虽然不发光，但仍然会被
		# 收集进渲染列表，白白占一份开销。
		l.visible = energy > 0.0
	for m in _lens_mats:
		m.emission_energy_multiplier = lens
