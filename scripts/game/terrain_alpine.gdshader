shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// 山地地形混合（alpine）：草甸 / 裸岩 / 积雪三层，按网格顶点色 `masks` 归一化加权。
//
// 模型把地形按面分配了三个材质（Terrain_Grass / Terrain_Rock / Terrain_Snow），
// 顶点色 masks 里存着连续权重：
//   R = 裸岩、G = 草甸、B = 积雪、A = 1
// 三层共用一个 shader 材质（规则同 atoll 的 terrain_blend.gdshader，但去掉了海平面
// 湿沙带 / 水下焦散 —— 这张图没有海）。
//
// 贴图走**世界空间三平面投影**（triplanar），不需要 UV；三层的贴图密度各自由
// 米数 uniform 给（一张贴图覆盖多少米）。

// 法线图是普通 RGB（BC7，三个通道都在）：不用 RGTC 压缩、也不加 hint_normal ——
// RGTC 只有 R/G 两通道，自定义 shader 里直接 sampling 会丢蓝通道（法线变成朝下）。
uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_orm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_orm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D snow_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D snow_normal : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D snow_orm : filter_linear_mipmap_anisotropic, repeat_enable;

uniform float grass_tile = 9.0;
uniform float rock_tile = 11.0;
uniform float snow_tile = 14.0;
// 乘色（线性空间，GDScript 那边从 sRGB 换好再传）
uniform vec3 grass_tint = vec3(1.0);
uniform vec3 rock_tint = vec3(1.0);
uniform vec3 snow_tint = vec3(1.0);
// 基础粗糙度 × ORM 的 G 通道
uniform float grass_rough = 0.95;
uniform float rock_rough = 0.92;
uniform float snow_rough = 0.70;
uniform float grass_normal_scale = 0.85;
uniform float rock_normal_scale = 0.95;
uniform float snow_normal_scale = 0.70;

// 顶点色权重 → 过渡区间（和 source/maps/alpine/scripts/layout.py 的 masks 同量级）
uniform vec2 veg_range = vec2(0.18, 0.55);
uniform vec2 rock_range = vec2(0.18, 0.55);
uniform vec2 snow_range = vec2(0.22, 0.60);

// 三平面权重：法线越贴近某个轴，那个轴的投影权重越大
vec3 tri_weights(vec3 n) {
	vec3 w = pow(abs(n), vec3(4.0));
	return w / max(w.x + w.y + w.z, 1e-5);
}

vec4 tri_sample(sampler2D tex, vec3 p, vec3 w) {
	return texture(tex, p.zy) * w.x + texture(tex, p.xz) * w.y + texture(tex, p.xy) * w.z;
}

// 三平面法线：各自的切线空间法线按投影方向摆回世界空间再按权重相加
vec3 tri_normal(sampler2D tex, vec3 p, vec3 w, vec3 n, float strength) {
	vec3 nx = texture(tex, p.zy).xyz * 2.0 - 1.0;
	vec3 ny = texture(tex, p.xz).xyz * 2.0 - 1.0;
	vec3 nz = texture(tex, p.xy).xyz * 2.0 - 1.0;
	nx.xy *= strength;
	ny.xy *= strength;
	nz.xy *= strength;
	vec3 wx = vec3(nx.z * sign(n.x), nx.y, nx.x);
	vec3 wy = vec3(ny.x, ny.z, ny.y);
	vec3 wz = vec3(nz.x, nz.y, nz.z * sign(n.z));
	return normalize(wx * w.x + wy * w.y + wz * w.z);
}

void fragment() {
	// 片元里的 VERTEX / NORMAL 是观察空间，换回世界空间做三平面投影
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 w = tri_weights(wn);
	float steep = clamp(1.0 - abs(wn.y), 0.0, 1.0);

	// 顶点色 masks：R = 裸岩，G = 草甸，B = 积雪；归一化成权重（全 0 时退回草地）。
	// 掩码先叠一点低频抖动（复用岩层 ORM 的 G 通道当噪声）：草地 / 裸岩 / 雪线
	// 之间的边界因此被打碎，不会顺着网格导出一条笔直的分界线。
	float jig = tri_sample(rock_orm, wp / 41.0 + vec3(0.37, 0.11, 0.53), w).g - 0.5;
	float m_veg = smoothstep(veg_range.x, veg_range.y, COLOR.g + jig * 0.16);
	float m_rock = smoothstep(rock_range.x, rock_range.y, COLOR.r + jig * 0.16);
	float m_snow = smoothstep(snow_range.x, snow_range.y, COLOR.b + jig * 0.10);
	float m_sum = m_veg + m_rock + m_snow;
	vec3 mw = (m_sum > 1e-4) ? vec3(m_veg, m_rock, m_snow) / m_sum : vec3(1.0, 0.0, 0.0);
	float w_veg = mw.x;
	float w_rock = mw.y;
	float w_snow = mw.z;

	vec3 albedo = vec3(0.0);
	float rough = 0.0;
	float ao = 0.0;
	vec3 nrm = vec3(0.0);

	// 每个层用两个尺度的同一张贴图混合（第二层 ~2.7 倍大且错位）且法线也是双尺度：
	// 近看有细节、远看不重复，山坡中频不再糊成一片。
	if (w_veg > 0.002) {
		vec3 p = wp / grass_tile;
		vec3 p2 = wp / (grass_tile * 2.7) + vec3(0.37, 0.19, 0.53);
		vec3 alb = mix(tri_sample(grass_albedo, p, w).rgb,
			tri_sample(grass_albedo, p2, w).rgb, 0.45);
		// 大尺度草甸斑块（约 60 m 一块）：偏冷的深绿 ↔ 偏暖的向阳黄绿
		float gm = tri_sample(grass_albedo,
			wp / (grass_tile * 5.5) + vec3(0.21, 0.53, 0.17), w).g;
		vec3 gcol = mix(vec3(0.80, 0.96, 0.90), vec3(1.08, 1.03, 0.80),
			clamp(gm * 2.3 - 0.35, 0.0, 1.0));
		albedo += alb * grass_tint * gcol * w_veg;
		vec3 orm = mix(tri_sample(grass_orm, p, w).rgb, tri_sample(grass_orm, p2, w).rgb, 0.45);
		rough += orm.g * grass_rough * w_veg;
		ao += orm.r * w_veg;
		nrm += (tri_normal(grass_normal, p, w, wn, grass_normal_scale) * 0.70
			+ tri_normal(grass_normal, p2, w, wn, grass_normal_scale * 0.60) * 0.30) * w_veg;
	}
	if (w_rock > 0.002) {
		// 岩壁：纵向坐标放大 1.15 倍 → 竖直方向特征变短，读起来像横向岩层 / 裂隙
		vec3 pr = vec3(wp.x, wp.y * 1.15, wp.z) / rock_tile;
		vec3 pr2 = vec3(wp.x, wp.y * 1.15, wp.z) / (rock_tile * 2.7) + vec3(0.61, 0.29, 0.13);
		vec3 alb = mix(tri_sample(rock_albedo, pr, w).rgb,
			tri_sample(rock_albedo, pr2, w).rgb, 0.45);
		// 大尺度明暗斑（8 倍平铺，一百多米一斑）打破整面岩壁均匀一片灰
		float macro_l = dot(tri_sample(rock_albedo,
			wp / (rock_tile * 8.0) + vec3(0.13, 0.57, 0.21), w).rgb, vec3(0.333));
		float macro = mix(0.66, 1.34, clamp(macro_l * 2.4, 0.0, 1.0));
		// 斑块冷暖：冷青灰 ↔ 暖赭灰
		vec3 rcol = mix(vec3(0.86, 0.93, 1.06), vec3(1.05, 0.98, 0.86),
			clamp(macro_l * 2.1 - 0.30, 0.0, 1.0));
		// 陡壁上的竖向水渍 / 阴影条纹（纵向低频拉伸采样）：岩面不至于一块平灰
		float streak = (tri_sample(rock_orm,
			vec3(wp.x, wp.y * 0.10, wp.z) / (rock_tile * 2.2) + vec3(0.11, 0.27, 0.49), w).g
			- 0.55) * steep;
		float sdark = clamp(1.0 + streak * 0.85, 0.58, 1.42);
		albedo += alb * rock_tint * rcol * macro * sdark * w_rock;
		vec3 orm = mix(tri_sample(rock_orm, pr, w).rgb, tri_sample(rock_orm, pr2, w).rgb, 0.45);
		rough += orm.g * rock_rough * w_rock;
		ao += orm.r * w_rock;
		nrm += (tri_normal(rock_normal, pr, w, wn, rock_normal_scale) * 0.72
			+ tri_normal(rock_normal, pr2, w, wn, rock_normal_scale * 0.55) * 0.28) * w_rock;
	}
	if (w_snow > 0.002) {
		vec3 p = wp / snow_tile;
		vec3 p2 = wp / (snow_tile * 2.3) + vec3(0.41, 0.67, 0.23);
		vec3 alb = mix(tri_sample(snow_albedo, p, w).rgb,
			tri_sample(snow_albedo, p2, w).rgb, 0.40);
		// 大尺度雪面起伏（雪垄 / 风蚀面明暗），偏蓝的背阴 ↔ 微暖的向阳雪
		float sm = dot(tri_sample(snow_albedo,
			wp / (snow_tile * 6.0) + vec3(0.29, 0.43, 0.71), w).rgb, vec3(0.333));
		vec3 scol = mix(vec3(0.90, 0.95, 1.04), vec3(1.05, 1.05, 1.02),
			clamp(sm * 2.2 - 0.25, 0.0, 1.0));
		albedo += alb * snow_tint * scol * w_snow;
		vec3 orm = mix(tri_sample(snow_orm, p, w).rgb, tri_sample(snow_orm, p2, w).rgb, 0.40);
		rough += orm.g * snow_rough * w_snow;
		ao += orm.r * w_snow;
		nrm += (tri_normal(snow_normal, p, w, wn, snow_normal_scale) * 0.72
			+ tri_normal(snow_normal, p2, w, wn, snow_normal_scale * 0.50) * 0.28) * w_snow;
	}

	ALBEDO = albedo;
	ROUGHNESS = clamp(rough, 0.02, 1.0);
	METALLIC = 0.0;
	AO = ao;
	AO_LIGHT_AFFECT = 0.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(nrm), 0.0)).xyz);
}
