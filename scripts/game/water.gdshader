shader_type spatial;
render_mode blend_mix, cull_back, diffuse_burley, specular_schlick_ggx;

// 水面（泻湖 + 外海共用；参数按材质名在 MapMaterials.WATER 表里给，
// 地图可在 CarSpecs.TRACKS[<id>]["water"] 里按材质覆盖任意键）。
//
// 模型里的水面是一张 y=0 的平面网格（source/maps/<id>/scripts/water.py），没有 UV，
// 没有波浪——这里全部用世界坐标和屏幕纹理在 shader 里做：
//
// 1. 水深：屏幕深度纹理里读出「水面后面」不透明场景的距离，减去水面本身的距离，
//    按视线俯角换算成**垂直水深**（米）。深浅决定吸收、水色和泡沫带。
// 2. 水色 = 浅/深水渐变色 × 低频斑驳噪声；透传的背景按 `exp(-深度 × absorb_rgb)`
//    做 RGB 分通道吸收（浅水偏青、深处偏蓝），比原来单通道 alpha 更像真水。
// 3. 折射：拿背景的场景颜色（屏幕纹理）按波浪法线的斜率做偏移，再按 (1-alpha) 混进来。
//    **背景是「已经渲染好的颜色」**，所以走 EMISSION（不受光）传过去；水本身的颜色
//    走 ALBEDO（受阳光、阴影、雾影响）。透传用 ALPHA = 1 手动合成，不让引擎再混一遍。
// 4. 波浪法线：4 层噪声法线（同一张图错位滚动 + 域扭曲），远两层按距离淡出防闪烁。
// 5. Fresnel 天空反射：解析天空（地平线色→天顶色）按反射向量取色，乘 Schlick 菲涅尔
//    写进 EMISSION；太阳高光仍交给引擎 DirectionalLight3D（roughness 由噪声调制）。
// 6. 岸线泡沫：深度带随正弦「涌动」推拉（swash），噪声两层错位打散；浪尖白沫由
//    噪声尖峰 × 波面坡度 × crest_foam 生成。
// 7. 雨点涟漪（rain_ripple > 0，本局下雨时由 MapMaterials.apply_rain_ripples 写成本局雨强）：
//    两层错位网格的圆环扩散，圆环斜率叠加
//    到波面法线 + 环峰淡色高光；远处按距离淡出。

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
// 波浪法线（NoiseTexture2D 生成的法线图）与泡沫噪声（灰度噪声）
uniform sampler2D wave_normal_a : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wave_normal_b : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D foam_noise : filter_linear_mipmap, repeat_enable;
// 平面反射（water_reflection.gd 绑的 SubViewport 纹理；没绑定就退回解析天空）
uniform sampler2D reflection_tex : filter_linear_mipmap, repeat_disable;
uniform float reflection_enabled = 0.0;
uniform float reflection_gain = 0.65; // 反射缓冲已经过一次色调映射，压一点亮度跟解析天空对齐

// 水色（线性空间，脚本里从 sRGB 转好再传）
uniform vec3 shallow_color = vec3(0.18, 0.55, 0.55);
uniform vec3 deep_color = vec3(0.01, 0.10, 0.16);
uniform vec3 absorb_rgb = vec3(0.42, 0.14, 0.09); // 每米 RGB 吸收系数
uniform float depth_scale = 5.0;     // shallow→deep 渐变的水深（米）
uniform float absorb = 0.5;          // 不透明度系数：alpha = 1 - exp(-深度 × absorb)
uniform float wave_tile = 11.0;      // 波浪法线一张图覆盖的米数（大层）
uniform float wave_tile_b = 37.0;    // 小层（细浪）
uniform float wave_speed = 0.35;     // 滚动速度
uniform float wave_strength = 0.35;  // 法线扰动强度
uniform float wave_amp = 0.16;       // 几何波高度系数：顶点位移 = geo_wave.x × wave_amp × 顶点色 R
uniform float wave_warp = 2.5;       // 域扭曲幅度（米）
uniform float foam_width = 1.2;      // 岸线泡沫带宽（米）
uniform float foam_tile = 4.0;       // 泡沫噪声平铺米数
uniform float foam_runup = 0.15;     // 泡沫带涌动推拉幅度（占带宽比例）
uniform float foam_speed = 0.6;      // 涌动速度
uniform float crest_foam = 0.2;      // 浪尖白沫强度（0 = 无）
uniform float refract_amount = 0.05; // 折射偏移强度（屏幕 UV 单位 / 斜率）
uniform float rough_min = 0.05;      // 粗糙度下限（噪声调制：碎高光）
uniform float rough_max = 0.20;      // 粗糙度上限
uniform vec3 sky_horizon = vec3(0.70, 0.83, 0.91); // 反射天空地平线色（线性）
uniform vec3 sky_zenith = vec3(0.20, 0.42, 0.68);  // 反射天空天顶色（线性）
uniform float refl_strength = 0.85;  // 反射强度（菲涅尔上限系数）
uniform float rain_ripple = 0.0;     // 雨点涟漪强度（0 = 无雨；下雨的局由 MapMaterials 按雨强写）

// 解析天空反射：反射向量越朝天顶越蓝，越贴地平线越白；
// 朝下的向量（浪面背向天空）看到的是深水色，否则整片水会发白。
vec3 sky_reflection(vec3 r) {
	float h = clamp(r.y, 0.0, 1.0);
	vec3 sky = mix(sky_horizon, sky_zenith, smoothstep(0.0, 0.22, h));
	vec3 below = deep_color * 0.75;
	return mix(below, sky, smoothstep(-0.16, 0.10, r.y));
}

// 解析行进波：x = 高度，yz = 高度梯度（∂h/∂x, ∂h/∂z）。顶点位移与片元法线共用同一组
// 波数 / 相位，起伏和明暗才对得上。k 波数（rad/m）：λ ≈ 11.5 / 9.9 / 6.1 m。
vec3 geo_wave(vec2 p, float t) {
	const vec2 k1 = vec2(0.50, 0.22);
	const vec2 k2 = vec2(-0.36, 0.52);
	const vec2 k3 = vec2(0.58, -0.86);
	float ph1 = dot(p, k1) + t * 1.10;
	float ph2 = dot(p, k2) + t * 0.80 + 1.7;
	float ph3 = dot(p, k3) + t * 1.60 + 3.1;
	float h = 0.90 * sin(ph1) + 0.60 * sin(ph2) + 0.35 * sin(ph3);
	vec2 g = 0.90 * k1 * cos(ph1) + 0.60 * k2 * cos(ph2) + 0.35 * k3 * cos(ph3);
	return vec3(h, g);
}

vec2 hash22(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}

// 雨点涟漪（overcast 档）：两层错位网格（1.15 m / 1.90 m 一格），每格随机一个落点 + 相位；
// 圆环随相位扩散、变宽、衰减。返回 xz 斜率扰动 + 环峰高（给高光提亮用）。
vec3 rain_rings(vec2 p, float t) {
	vec2 slope = vec2(0.0);
	float glow = 0.0;
	for (int layer = 0; layer < 2; layer++) {
		float sc = layer == 0 ? 1.15 : 1.90;
		vec2 q = p / sc + vec2(float(layer) * 13.7, float(layer) * 7.3);
		vec2 cell = floor(q);
		vec2 f = fract(q);
		vec2 h = hash22(cell + float(layer) * 41.3);
		vec2 c = 0.2 + 0.6 * h;
		float ph = fract(t * (1.10 + 0.55 * h.x) + h.y * 5.7);
		vec2 to = f - c;
		float d = length(to);
		float x = d - ph * 0.42;
		float w = 0.05 + 0.05 * ph;
		float env = exp(-(x * x) / (w * w)) * (1.0 - ph) * (1.0 - ph);
		float wave = sin(x * 70.0) * env;
		slope += to / max(d, 1e-4) * wave * 0.35;
		glow += max(wave, 0.0);
	}
	return vec3(slope, glow);
}

void vertex() {
	// 顶点色 R = 波幅权重（Blender 侧按水深 + 加密块边缘渐隐算好，见 source/maps/lib/water_kit.py）：
	// 只有加密块里的深水顶点才位移，粗网格 / 岸边 / 接缝处权重是 0。
	float ww = COLOR.r;
	if (ww > 0.001) {
		// 地图根节点无旋转缩放：世界 xz 取 MODEL_MATRIX 变换后的位置，位移沿模型 y
		vec3 wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		VERTEX.y += geo_wave(wpos.xz, TIME * 0.75).x * wave_amp * ww;
	}
}

void fragment() {
	// --- 世界坐标与相机（片元里的 VERTEX / NORMAL 是观察空间）
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 cam = INV_VIEW_MATRIX[3].xyz;

	// --- 垂直水深：屏幕深度 → 水下不透明面到相机的距离 - 水面到相机的距离
	// （屏幕深度是沿视线方向的，乘 |视线.y| 换算成垂直深度）
	float scene_raw = texture(depth_tex, SCREEN_UV).x;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, scene_raw, 1.0);
	vp.xyz /= vp.w;
	float scene_dist = -vp.z;
	float frag_dist = -VERTEX.z;
	vec3 ray = wp - cam;
	float ray_len = max(length(ray), 1e-4);
	vec3 fwd = -INV_VIEW_MATRIX[2].xyz;
	float cos_t = max(dot(ray / ray_len, fwd), 1e-3);
	float depth_m = clamp(max(scene_dist - frag_dist, 0.0) * abs(ray.y) / (ray_len * cos_t), 0.0, 80.0);

	// --- 距离淡出：细浪两层按相机距离淡出，防远处法线噪声闪烁
	float cam_dist = length(cam - wp);
	float fade_c = 1.0 - smoothstep(50.0, 220.0, cam_dist);
	float fade_d = 1.0 - smoothstep(100.0, 420.0, cam_dist);

	// --- 2D 域扭曲：用泡沫噪声两次错位采样，让波浪层次不那么规整
	vec2 wuv = wp.xz / wave_tile * 0.35 + vec2(0.012, 0.018) * TIME * wave_speed;
	float w0 = texture(foam_noise, wuv).r - 0.5;
	float w1 = texture(foam_noise, wuv + vec2(0.41, 0.73)).r - 0.5;
	vec2 wpos = wp.xz + vec2(w0, w1) * wave_warp;

	// --- 波浪法线：4 层（大小两层各错位滚动两次）
	float t = TIME * wave_speed;
	vec2 uv1 = wpos / wave_tile + vec2(0.045, 0.075) * t;
	vec2 uv2 = wp.xz / wave_tile_b + vec2(-0.060, 0.040) * t;
	vec2 uv3 = wpos / (wave_tile * 0.42) + vec2(0.11, -0.07) * t;
	vec2 uv4 = wp.xz / (wave_tile_b * 0.55) + vec2(-0.035, 0.095) * t;
	vec3 na = texture(wave_normal_a, uv1).xyz * 2.0 - 1.0;
	vec3 nb = texture(wave_normal_b, uv2).xyz * 2.0 - 1.0;
	vec3 nc = texture(wave_normal_b, uv3).xyz * 2.0 - 1.0;
	vec3 nd = texture(wave_normal_a, uv4).xyz * 2.0 - 1.0;
	// 远处的法线贴图被 mip 抹平 → 补几道解析行进波坡度（波长 6~12 m，不会被 mip 模糊），
	// 让远海的面片仍有起伏：一部分反射蓝天、一部分反射深水，而不是整片贴地平线的白。
	// 近处（加密块）几何已经按同一组波位移过，法线再补上它的梯度（顶点色 R = 位移权重）。
	float far_mix = smoothstep(50.0, 240.0, cam_dist);
	float at = TIME * 0.75;
	vec3 gw = geo_wave(wp.xz, at);
	vec2 geo_slope = -gw.yz * (wave_amp * COLOR.r / max(wave_strength, 0.05));
	// 远海解析坡度减半：满幅度时法线太陡，每像素在「映天 / 映深水」之间跳变，像雪花噪点
	vec2 slope = na.xy + nb.xy * 0.75 + nc.xy * 0.42 * fade_c + nd.xy * 0.30 * fade_d
		+ gw.yz * far_mix * 0.5 + geo_slope;
	// 雨点涟漪：圆环斜率叠到波面（远处淡出防闪烁）
	float rain_glow = 0.0;
	if (rain_ripple > 0.001) {
		float rain_fade = 1.0 - smoothstep(45.0, 140.0, cam_dist);
		vec3 rr = rain_rings(wp.xz, TIME);
		slope += rr.xy * (rain_ripple * rain_fade);
		rain_glow = rr.z * rain_ripple * rain_fade;
	}
	// 法线图 UV=(x,z)：切线的 x 对应世界 X、y 对应世界 Z
	vec3 n_world = normalize(vec3(slope.x * wave_strength, 1.0, slope.y * wave_strength));

	// --- 视角与菲涅尔
	vec3 V = normalize(cam - wp);
	float ndv = clamp(dot(n_world, V), 0.0, 1.0);
	float fres = clamp(refl_strength * (0.02 + 0.98 * pow(1.0 - ndv, 5.0)), 0.0, 0.92);
	vec3 R = reflect(-V, n_world);
	vec3 sky_refl;
	if (reflection_enabled > 0.5) {
		// 平面反射：镜像相机渲染出来的画面（左右翻转，所以 x 用 1-SCREEN_UV.x），
		// 采样前按波浪斜率扰动；反射向量朝下的波面仍取深水色（否则会映出「水下」）。
		vec2 ruv = vec2(1.0 - SCREEN_UV.x, SCREEN_UV.y)
			+ clamp(slope * refract_amount * 0.8, vec2(-0.03), vec2(0.03));
		vec3 rt = texture(reflection_tex, clamp(ruv, vec2(0.002), vec2(0.998))).rgb * reflection_gain;
		sky_refl = mix(deep_color * 0.75, rt, smoothstep(-0.06, 0.05, R.y));
	} else {
		sky_refl = sky_reflection(R);
	}

	// --- 水色 / 吸收 / 不透明度 / 泡沫
	float deep_t = clamp(depth_m / max(depth_scale, 0.01), 0.0, 1.0);
	float mottle = texture(foam_noise, wp.xz / (foam_tile * 5.5) + vec2(0.004, 0.003) * TIME).r;
	vec3 body = mix(shallow_color, deep_color, smoothstep(0.0, 1.0, deep_t))
		* mix(0.84, 1.14, smoothstep(0.30, 0.78, mottle));
	vec3 trans = exp(-depth_m * absorb_rgb);
	float alpha = 1.0 - exp(-depth_m * absorb);

	// 岸线泡沫：带宽随正弦涌动推拉（相位混入世界坐标，海岸各段不同步）
	float ph = TIME * foam_speed + (wp.x + wp.z) * 0.06;
	float runup = foam_width * (1.0 + foam_runup * sin(ph));
	float shore = smoothstep(runup, 0.0, depth_m);
	float rim = smoothstep(runup * 0.40, 0.0, depth_m);
	vec2 fuv = wp.xz / foam_tile;
	float fn1 = texture(foam_noise, fuv + vec2(0.06, 0.035) * TIME).r;
	float fn2 = texture(foam_noise, fuv * 2.1 - vec2(0.030, 0.050) * TIME).r;
	float fn = fn1 * 0.65 + fn2 * 0.35;
	// 浪尖白沫随距离淡出：百米外 fn2 逐像素欠采样（aliasing）会把白沫打成随机雪花点
	float crest_fade = 1.0 - smoothstep(60.0, 300.0, cam_dist);
	float crest = smoothstep(0.55, 0.80, fn2) * smoothstep(0.25, 0.85, length(slope)) * crest_foam * crest_fade;
	float shore_f = shore * smoothstep(0.42, 0.78, fn);
	float rim_f = rim * mix(0.45, 0.95, smoothstep(0.30, 0.70, fn));
	float foam = clamp(max(rim_f, shore_f) + crest, 0.0, 1.0);

	// --- 折射：背景按波浪斜率偏移（水越浅偏移越小）
	vec2 offs = slope * refract_amount * deep_t;
	vec3 bg = texture(screen_tex, SCREEN_UV + clamp(offs, vec2(-0.04), vec2(0.04))).rgb;

	// --- 合成：透传背景与天空反射走 EMISSION，水体和泡沫走 ALBEDO（受光 / 阴影 / 雾）
	float see_through = (1.0 - alpha) * (1.0 - foam);
	float keep = 1.0 - fres * (1.0 - foam);
	ALBEDO = mix(body * alpha, vec3(0.92, 0.94, 0.93), foam) * keep;
	EMISSION = bg * trans * see_through * (1.0 - fres) + sky_refl * fres * (1.0 - foam);
	// 雨圈环峰的淡色高光（只在 rain_ripple > 0 时非零）
	EMISSION += vec3(0.78, 0.83, 0.88) * (rain_glow * 0.09);
	ALPHA = 1.0;
	// 粗糙度由泡沫噪声调制（碎高光不能糊成一整片白）；泡沫处更糙
	float rn = texture(foam_noise, wp.xz / (foam_tile * 1.7) + vec2(-0.02, 0.03) * TIME).r;
	ROUGHNESS = mix(mix(rough_min, rough_max, rn), 0.55, foam);
	METALLIC = 0.0;
	SPECULAR = 0.45;
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);
}
