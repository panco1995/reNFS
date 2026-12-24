shader_type spatial;
render_mode blend_mix, cull_back, diffuse_burley, specular_schlick_ggx;

// 水面（泻湖 + 外海共用；参数按材质名在 MapMaterials.WATER 表里给）。
//
// 模型里的水面是一张 y=0 的平面网格（source/maps/<id>/scripts/water.py），没有 UV，
// 没有波浪——这里全部用世界坐标和屏幕纹理在 shader 里做：
//
// 1. 水深：屏幕深度纹理里读出「水面后面」不透明场景的距离，减去水面本身的距离，
//    按视线俯角换算成**垂直水深**（米）。深浅决定水色和不透明度。
// 2. 水色 = shallow→deep 按水深渐变；不透明度 alpha = 1 - exp(-深度 × absorb)。
// 3. 折射：拿背景的场景颜色（屏幕纹理）按波浪法线的斜率做偏移，再按 (1-alpha) 混进来。
//    **背景是「已经渲染好的颜色」**，所以走 EMISSION（不受光）传过去；水本身的颜色
//    走 ALBEDO（受阳光、阴影、雾影响）。透传用 ALPHA = 1 手动合成，不让引擎再混一遍。
// 4. 波浪法线：两张噪声法线图按世界 xz 平铺、各自滚动叠加（不依赖 UV）。
// 5. 岸线泡沫：水深很小的地方起泡沫，用噪声打散；浪尖不做了。
// 6. 反射：交给引擎的镜面反射（低粗糙度 + 波浪法线），天空反射 / 太阳高光自动有。

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
// 波浪法线（NoiseTexture2D 生成的法线图）与泡沫噪声（灰度噪声）
uniform sampler2D wave_normal_a : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wave_normal_b : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D foam_noise : filter_linear_mipmap, repeat_enable;

// 水色（线性空间，脚本里从 sRGB 转好再传）
uniform vec3 shallow_color = vec3(0.18, 0.55, 0.55);
uniform vec3 deep_color = vec3(0.01, 0.10, 0.16);
uniform float depth_scale = 5.0;     // shallow→deep 渐变的水深（米）
uniform float absorb = 0.5;          // 不透明度系数：alpha = 1 - exp(-深度 × absorb)
uniform float wave_tile = 11.0;      // 波浪法线一张图覆盖的米数（大层）
uniform float wave_tile_b = 37.0;    // 小层（细浪）
uniform float wave_speed = 0.35;     // 滚动速度
uniform float wave_strength = 0.35;  // 法线扰动强度
uniform float foam_width = 1.2;      // 岸线泡沫带宽（米）
uniform float foam_tile = 4.0;       // 泡沫噪声平铺米数
uniform float refract_amount = 0.05; // 折射偏移强度（屏幕 UV 单位 / 斜率）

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

	// --- 波浪法线：两层噪声按世界 xz 平铺、各自朝不同方向滚动
	vec2 uv_a = wp.xz / wave_tile + vec2(0.045, 0.075) * wave_speed * TIME;
	vec2 uv_b = wp.xz / wave_tile_b + vec2(-0.060, 0.040) * wave_speed * TIME;
	vec3 na = texture(wave_normal_a, uv_a).xyz * 2.0 - 1.0;
	vec3 nb = texture(wave_normal_b, uv_b).xyz * 2.0 - 1.0;
	vec2 slope = na.xy + nb.xy;
	// 法线图 UV=(x,z)：切线的 x 对应世界 X、y 对应世界 Z
	vec3 n_world = normalize(vec3(slope.x * wave_strength, 1.0, slope.y * wave_strength));

	// --- 水色 / 不透明度 / 泡沫
	float alpha = 1.0 - exp(-depth_m * absorb);
	vec3 body = mix(shallow_color, deep_color, clamp(depth_m / max(depth_scale, 0.01), 0.0, 1.0));
	float shore = smoothstep(foam_width, 0.0, depth_m);
	float rim = smoothstep(foam_width * 0.35, 0.0, depth_m);
	float fn = texture(foam_noise, wp.xz / foam_tile + vec2(0.06, 0.035) * TIME).r;
	float foam = clamp(max(rim * 0.65, shore * smoothstep(0.55, 0.85, fn)), 0.0, 1.0);

	// --- 折射：背景按波浪斜率偏移（水越浅偏移越小）
	vec2 offs = slope * refract_amount * clamp(depth_m / max(depth_scale, 0.01), 0.0, 1.0);
	vec3 bg = texture(screen_tex, SCREEN_UV + clamp(offs, vec2(-0.04), vec2(0.04))).rgb;

	// --- 合成：透传的背景走 EMISSION，水体和泡沫走 ALBEDO（受光 / 阴影 / 雾）
	float see_through = (1.0 - alpha) * (1.0 - foam);
	ALBEDO = mix(body * alpha, vec3(0.92), foam);
	EMISSION = bg * see_through;
	ALPHA = 1.0;
	// 粗糙度 0.07 时掠射角的太阳高光会糊成一整片白（实测跨海木桥那张）；0.12 把高光打散。
	ROUGHNESS = mix(0.12, 0.55, foam);
	METALLIC = 0.0;
	SPECULAR = 0.32;
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);
}
