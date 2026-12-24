shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// 门架横幅（Sign_Gantry_*_Banner）的布面风吹摆动。
//
// 横幅网格局部轴向（glTF Y-up 导出后）：x = 法向（薄，朝赛道前后）、y = 高度
// （z0..z1，未居中）、z = 横幅横向（±半宽）。材质本身仍是纯色（Sign_Banner_*），
// 摆动全在 vertex / fragment 里做，不加贴图 / 骨骼：
//   - 横向正弦波 + 阵风相位（按门架原点错开，13 个门架不会齐步摆）
//   - 两端挂在桁架立柱上要收住（pin），中间鼓出来；下缘摆幅比上缘稍大
//   - 法向（局部 x）前后鼓动 + 少量上下起伏（正面追尾机位也看得到边缘波动）
//   - 法线按波面斜率倾斜，阳光照出布面明暗起伏（否则正对镜头只看到平面缩放）
// 参数由 MapMaterials._apply_banner_sway() 按每块横幅的 AABB 填，只作用于门架横幅
// 实例（共享材质不动 —— Sign_Banner_* 也用在维修区门牌 / 距离牌等硬板上）。

uniform vec3 base_color = vec3(0.69, 0.69, 0.66);   // 线性空间，脚本里从 sRGB 转好再传
uniform float base_roughness = 0.55;
uniform float sway_amp = 0.16;    // 最大摆幅（米）
uniform float sway_speed = 1.0;
uniform float wave_freq = 1.05;   // 横向波数（rad/m），约 2.5 个波跨过 11.5 m
uniform float half_width = 5.75;  // 横幅半宽（局部 z）
uniform float center_y = 5.325;   // 横幅中心高度（局部 y）
uniform float half_height = 0.825;

varying vec3 wave_normal;         // 世界空间法线（按波面斜率扰动后）

void vertex() {
	float t = TIME * sway_speed;
	vec3 origin = MODEL_MATRIX[3].xyz;
	float phase = dot(origin.xz, vec2(0.09, 0.13));
	// 两端（挂点）收住，中间鼓出来
	float span = clamp(1.0 - abs(VERTEX.z) / max(half_width, 0.001), 0.0, 1.0);
	float pin = smoothstep(0.0, 0.30, span);
	// 下缘摆幅比上缘大一点
	float drop = clamp((center_y + half_height - VERTEX.y) / max(2.0 * half_height, 0.001), 0.0, 1.0);
	float low = 0.72 + 0.28 * drop;
	float k = VERTEX.z * wave_freq;
	float wave = sin(k + t * 2.0 + phase) * 0.62
			+ sin(k * 2.2 - t * 2.6 + phase * 1.7) * 0.30;
	float slope = (cos(k + t * 2.0 + phase) * 0.62
			+ cos(k * 2.2 - t * 2.6 + phase * 1.7) * 0.30 * 2.2) * wave_freq;
	float amp = pin * low * sway_amp;
	VERTEX.x += wave * amp;          // 前后鼓动（法线方向）
	VERTEX.y += wave * amp * 0.38;   // 上下起伏（追尾机位看得到的边缘波动）
	// 法线随波面斜率倾斜：局部 x 是法线、z 是横向，NORMAL.x 给出正反面
	vec3 n_local = normalize(NORMAL + vec3(0.0, 0.0, -NORMAL.x * slope * amp));
	wave_normal = normalize((MODEL_MATRIX * vec4(n_local, 0.0)).xyz);
}

void fragment() {
	// 世界空间法线 → 观察空间
	NORMAL = normalize(transpose(mat3(INV_VIEW_MATRIX)) * wave_normal);
	ALBEDO = base_color;
	ROUGHNESS = base_roughness;
	METALLIC = 0.0;
	SPECULAR = 0.45;
}
