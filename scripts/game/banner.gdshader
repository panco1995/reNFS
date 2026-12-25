shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// 门架横幅（Sign_Gantry_*_Banner）的布面：风吹摆动 + 褶皱 / 布纹 / 透光。
//
// 横幅网格局部轴向（glTF Y-up 导出后）：x = 法向（薄，朝赛道前后）、y = 高度
// （z0..z1，未居中）、z = 横幅横向（±半宽）。材质本身仍是纯色（Sign_Banner_*），
// 布面细节全在 vertex / fragment 里算，不加贴图：
//   - 上缘整条吊在横梁的钢带上（drop=0 钉死），幅度往下缘放开；左右两端再收一点
//   - 横向正弦波 + 阵风相位（按门架原点错开，13 个门架不会齐步摆）
//   - 下缘自由边加一点高频小颤动
//   - 静态褶皱：低频值噪声高度场 → 顶点位移 + 法线梯度；fragment 里按褶皱高低做
//     明暗与粗糙度变化（布面不是一张均匀的纸）
//   - 细布纹在远处按 fwidth 淡出，避免摩尔纹
//   - BACKLIGHT：薄布透一点光，逆光 / 侧光时不像硬板
// 参数由 MapMaterials._apply_banner_sway() 按每块横幅的 AABB 填，只作用于门架横幅
// 实例（共享材质不动 —— Sign_Banner_* 也用在维修区门牌 / 距离牌等硬板上）。

uniform vec3 base_color = vec3(0.69, 0.69, 0.66);   // 线性空间，脚本里从 sRGB 转好再传
uniform float base_roughness = 0.55;
uniform float sway_amp = 0.16;    // 最大摆幅（米）
uniform float sway_speed = 1.0;
uniform float wave_freq = 1.05;   // 横向波数（rad/m），约 2 个波跨过 11 m
uniform float half_width = 5.5;   // 横幅半宽（局部 z）
uniform float center_y = 5.325;   // 横幅中心高度（局部 y）
uniform float half_height = 0.825;
uniform float wrinkle_amp = 0.14; // 褶皱起伏（米）
uniform float weave_freq = 28.0;  // 细布纹（rad/m，周期约 22 cm）

varying vec3 wave_normal;         // 世界空间法线（风浪 + 褶皱扰动后）
varying vec3 local_pos;           // 模型局部坐标（y = 高度，z = 横向）
varying float fold_h;             // 褶皱高度（0..1，fragment 里做明暗 / 粗糙度）

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 345.45));
	p += dot(p, p + 34.345);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
			mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

float cloth_fold(vec2 p) {
	// 低频为主（特征尺寸 ~1 m / ~0.6 m）：横幅网格 0.1375 m 一格（track_kit.py 每格
	// 4×4 细分），再高频就会被顶点采样率欠采样、插值成一格一格的假褶皱
	return vnoise(p) * 0.70 + vnoise(p * 1.63 + vec2(7.3, 1.9)) * 0.30;
}

void vertex() {
	float t = TIME * sway_speed;
	vec3 origin = MODEL_MATRIX[3].xyz;
	float phase = dot(origin.xz, vec2(0.09, 0.13));
	local_pos = VERTEX;
	// drop = 0 在横幅上缘（吊在横梁上，钉死），= 1 在下缘（自由边，摆幅最大）
	float drop = clamp((center_y + half_height - VERTEX.y) / max(2.0 * half_height, 0.001), 0.0, 1.0);
	float hang = smoothstep(0.0, 0.45, drop);
	// 左右两端（挂点）收一点，中间鼓出来
	float span = clamp(1.0 - abs(VERTEX.z) / max(half_width, 0.001), 0.0, 1.0);
	float pin = 0.55 + 0.45 * smoothstep(0.0, 0.22, span);
	float amp = sway_amp * hang * pin;
	float k = VERTEX.z * wave_freq;
	float wave = sin(k + t * 2.0 + phase) * 0.62
			+ sin(k * 2.2 - t * 2.6 + phase * 1.7) * 0.30;
	float slope = (cos(k + t * 2.0 + phase) * 0.62
			+ cos(k * 2.2 - t * 2.6 + phase * 1.7) * 0.30 * 2.2) * wave_freq;
	// 下缘自由边的高频小颤动（幅度很小，只在下半幅出现）
	float flutter = sin(VERTEX.z * 5.3 - t * 3.7 + phase * 2.1) * 0.18
			* smoothstep(0.55, 1.0, drop) * hang;
	// 静态褶皱：低频值噪声高度场（每块门架的相位不同）
	vec2 wp = vec2(VERTEX.z, VERTEX.y) * 0.92 + vec2(phase * 3.1, phase * 1.7);
	float w0 = cloth_fold(wp);
	float gz = (cloth_fold(wp + vec2(0.07, 0.0)) - w0) / 0.07;
	float gy = (cloth_fold(wp + vec2(0.0, 0.07)) - w0) / 0.07;
	float famp = wrinkle_amp * (0.30 + 0.70 * drop);
	float wr = (w0 - 0.5) * famp;
	VERTEX.x += (wave + flutter) * amp + wr;
	VERTEX.y += wave * amp * 0.38;
	// 法线：风浪斜率 + 褶皱梯度（局部 x 是法线、z 横向、y 高度）
	float nz = slope * amp + gz * 1.15 * famp;
	float ny = gy * 1.15 * famp;
	vec3 n_local = normalize(NORMAL + vec3(0.0, -NORMAL.x * ny, -NORMAL.x * nz));
	wave_normal = normalize((MODEL_MATRIX * vec4(n_local, 0.0)).xyz);
	fold_h = w0;
}

void fragment() {
	// 世界空间法线 → 观察空间
	NORMAL = normalize(transpose(mat3(INV_VIEW_MATRIX)) * wave_normal);
	vec2 p = local_pos.zy;
	// 像素在布面上的足迹（米）：布纹 / 褶皱都按它淡出 —— 白格上的高频细噪点就是
	// 布纹在远处接近像素采样率时的走样，亮底上特别显眼
	float fw = max(fwidth(p.x), fwidth(p.y));
	float weave = sin(p.y * weave_freq) * sin(p.x * weave_freq);
	float weave_fade = 1.0 - smoothstep(0.022, 0.065, fw);   // 周期 0.22 m：<~4 像素就几乎消失
	float fold_fade = 1.0 - smoothstep(0.07, 0.20, fw);      // 褶皱（明暗 / 粗糙度）远处摊平
	float fold = (fold_h - 0.5) * fold_fade;
	// 上缘贴近桁架 / 吊带处压暗一点（接触阴影），布面有前后层次
	float drop = clamp((center_y + half_height - local_pos.y) / max(2.0 * half_height, 0.001), 0.0, 1.0);
	float ao = mix(0.84, 1.0, smoothstep(0.0, 0.30, drop));
	ALBEDO = base_color * clamp((1.0 + 0.06 * weave * weave_fade + 0.18 * fold) * ao, 0.62, 1.25);
	ROUGHNESS = clamp(base_roughness + 0.14 - 0.16 * fold, 0.05, 1.0);
	METALLIC = 0.0;
	SPECULAR = 0.45;
	BACKLIGHT = base_color * 0.34;
}
