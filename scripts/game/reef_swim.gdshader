shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// 鱼群（Fish_School_*）游动 shader：不新增几何，也不做骨骼 —— 每条鱼需要的两个数
// 和「往哪边摆尾」都写在顶点数据里（source/maps/lib/reef_kit.py::school_mesh）：
//   - UV.x = 尾部权重（0 鱼头 → 1 尾尖）；UV.y = 每条鱼的相位 0..1
//   - COLOR.rgb = 每条鱼的侧向轴（编码成 axis * 0.5 + 0.5，这里 * 2 - 1 解回单位向量）
// 顶点阶段：
//   1) 整群绕自身中心（mesh 原点）缓慢巡游：绕 Y 轴转，半径越大游得越快；
//   2) 整群上下浮动（按实例原点的相位错开，9 个鱼群不同步）；
//   3) 每条鱼摆尾：沿自己的侧向轴，越靠尾摆幅越大（w²），相位逐鱼错开，角频率高一点。
// 颜色 / 粗糙度 / 金属度来自 glb 材质（MapMaterials.SWIM 表配置，见 _build_swim_material）。
// 缺 UV / COLOR 的话鱼会冻成标本：verify.py 的 fish_schools_with_swim_data 与
// test_model_map 都挡。

uniform vec3 base_color = vec3(0.9, 0.4, 0.1);
uniform float base_roughness = 0.32;
uniform float base_metallic = 0.2;
uniform float swim_spin = 0.055;      // rad/s，整群巡游角速度（负值反向）
uniform float bob_amp = 0.14;         // m，整群上下浮动
uniform float wiggle_amp = 0.020;     // m，尾部摆动幅度（按尾重 w²）
uniform float wiggle_rate = 6.6;      // rad/s
uniform float colour_var = 0.14;      // 世界空间明暗淡斑（别像塑料玩具）

void vertex() {
	vec3 side = normalize(COLOR.rgb * 2.0 - 1.0);
	float w = UV.x;
	float ph = UV.y * 6.28318530718;
	vec3 origin = MODEL_MATRIX[3].xyz;
	float t = TIME;
	float spin = t * swim_spin + dot(origin.xz, vec2(0.11, 0.07));
	float cs = cos(spin);
	float sn = sin(spin);
	vec3 p = VERTEX;
	p.xz = vec2(p.x * cs - p.z * sn, p.x * sn + p.z * cs);
	p.y += sin(t * 0.55 + dot(origin.xz, vec2(0.21, 0.13))) * bob_amp;
	float sway = sin(t * wiggle_rate + ph + w * 2.4) + 0.35 * sin(t * wiggle_rate * 1.73 + ph);
	p += side * (wiggle_amp * w * w * sway);
	VERTEX = p;
}

void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float shade = 1.0 + colour_var * sin(wp.x * 0.9 + wp.y * 1.4 + wp.z * 0.7);
	ALBEDO = base_color * shade;
	ROUGHNESS = base_roughness;
	METALLIC = base_metallic;
	SPECULAR = 0.5;
}
