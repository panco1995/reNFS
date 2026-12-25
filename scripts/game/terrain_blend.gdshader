shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// 地形混合：沙 / 土（植被区）/ 礁石（浅海）三层，按网格顶点色 `masks` 平滑过渡。
//
// 模型把地形按面分配了三个材质（Terrain_Sand / Terrain_Soil / Terrain_ReefRock），
// 面一粗就变成棋盘格色块；它的顶点色 masks 里本来就存着连续权重：
//   R = 礁石（reef）权重、G = 植被（veg）权重、B = 0、A = 1
// 这里三层共用一个 shader 材质，用 R/G 做权重混合，块状边界自然消失。
//
// 贴图走**世界空间三平面投影**（triplanar），不需要 UV；三层的贴图密度各自由
// 米数 uniform 给（一张贴图覆盖多少米）。

// 法线图是普通 RGB（BC7，三个通道都在）：不用 RGTC 压缩、也不加 hint_normal ——
// RGTC 只有 R/G 两通道，自定义 shader 里直接 sampling 会丢蓝通道（法线变成朝下）。
uniform sampler2D sand_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_normal : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_orm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_normal : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_orm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D reef_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D reef_normal : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D reef_orm : filter_linear_mipmap_anisotropic, repeat_enable;
// 水下焦散用的灰度噪声（运行时生成，不入库）
uniform sampler2D caustic_noise : filter_linear_mipmap, repeat_enable;

uniform float sand_tile = 7.0;
uniform float soil_tile = 6.0;
uniform float reef_tile = 8.0;
// 乘色（线性空间，GDScript 那边从 sRGB 换好再传）
uniform vec3 sand_tint = vec3(1.0);
uniform vec3 soil_tint = vec3(1.0);
uniform vec3 reef_tint = vec3(1.0);
// 基础粗糙度 × ORM 的 G 通道
uniform float sand_rough = 0.92;
uniform float soil_rough = 0.95;
uniform float reef_rough = 0.90;
uniform float sand_normal_scale = 0.7;
uniform float soil_normal_scale = 0.8;
uniform float reef_normal_scale = 0.8;

// 顶点色权重 → 过渡区间（和 source/maps/<id>/scripts/terrain.py 挑面材质用的阈值同量级）
uniform vec2 veg_range = vec2(0.25, 0.60);
uniform vec2 reef_range = vec2(0.30, 0.65);

// 水位线（水面在 y=0）：湿沙带压暗 + 降粗糙度，带一点水下的淡出避免海床发黑
uniform float wet_height = 0.8;
uniform float wet_darken = 0.52;
uniform float wet_rough = 0.26;
// 水下焦散（世界 y < 0 的朝上表面）：两层移动等值线噪声
uniform float caustic_tile = 4.5;
uniform float caustic_strength = 0.34;
uniform vec3 caustic_color = vec3(0.58, 0.85, 0.92);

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

	// 顶点色 masks：R = 礁石，G = 植被（土）
	float reef = smoothstep(reef_range.x, reef_range.y, COLOR.r);
	float veg = smoothstep(veg_range.x, veg_range.y, COLOR.g);
	float w_reef = reef;
	float w_soil = (1.0 - reef) * veg;
	float w_sand = (1.0 - reef) * (1.0 - veg);

	vec3 albedo = vec3(0.0);
	float rough = 0.0;
	float ao = 0.0;
	vec3 nrm = vec3(0.0);

	if (w_sand > 0.002) {
		vec3 p = wp / sand_tile;
		albedo += tri_sample(sand_albedo, p, w).rgb * sand_tint * w_sand;
		vec3 orm = tri_sample(sand_orm, p, w).rgb;
		rough += orm.g * sand_rough * w_sand;
		ao += orm.r * w_sand;
		nrm += tri_normal(sand_normal, p, w, wn, sand_normal_scale) * w_sand;
	}
	if (w_soil > 0.002) {
		vec3 p = wp / soil_tile;
		albedo += tri_sample(soil_albedo, p, w).rgb * soil_tint * w_soil;
		vec3 orm = tri_sample(soil_orm, p, w).rgb;
		rough += orm.g * soil_rough * w_soil;
		ao += orm.r * w_soil;
		nrm += tri_normal(soil_normal, p, w, wn, soil_normal_scale) * w_soil;
	}
	if (w_reef > 0.002) {
		vec3 p = wp / reef_tile;
		albedo += tri_sample(reef_albedo, p, w).rgb * reef_tint * w_reef;
		vec3 orm = tri_sample(reef_orm, p, w).rgb;
		rough += orm.g * reef_rough * w_reef;
		ao += orm.r * w_reef;
		nrm += tri_normal(reef_normal, p, w, wn, reef_normal_scale) * w_reef;
	}

	// --- 湿沙带：水位线上方一条（压暗 + 降粗糙度反光），水下 0.6m 内渐隐
	float wet = (1.0 - smoothstep(0.02, wet_height, wp.y)) * smoothstep(-0.6, -0.05, wp.y);
	albedo *= mix(1.0, wet_darken, wet);
	rough = mix(rough, wet_rough, wet);

	// --- 水下焦散：水下朝上的面叠两层移动脊线噪声（透过水面看得见）
	vec3 emission = vec3(0.0);
	float under = smoothstep(0.05, -0.15, wp.y);
	if (under > 0.001) {
		float flatness = smoothstep(0.35, 0.75, wn.y);
		float dfade = 1.0 - smoothstep(1.0, 7.0, -wp.y);
		if (flatness * dfade > 0.001) {
			vec2 cuv = wp.xz / caustic_tile;
			float ct = TIME * 0.05;
			float a1 = texture(caustic_noise, cuv + vec2(ct, ct * 0.6)).r * 2.0 - 1.0;
			float a2 = texture(caustic_noise, cuv * 1.37 + vec2(-ct * 0.8, ct * 0.9)).r * 2.0 - 1.0;
			float b1 = texture(caustic_noise, cuv * 0.71 + vec2(-ct * 0.5, ct * 0.35)).r * 2.0 - 1.0;
			// 等值线：两路噪声相等处形成细亮丝 → 类焦散网纹
			float c1 = pow(clamp(1.0 - abs(a1 - a2) * 2.6, 0.0, 1.0), 3.0);
			float c2 = pow(clamp(1.0 - abs(b1 + a1) * 2.6, 0.0, 1.0), 3.0);
			float caus = clamp(c1 + c2 * 0.7, 0.0, 1.0);
			emission = caustic_color * caus * caustic_strength * under * flatness * dfade;
		}
	}

	ALBEDO = albedo;
	ROUGHNESS = clamp(rough, 0.02, 1.0);
	METALLIC = 0.0;
	EMISSION = emission;
	AO = ao;
	AO_LIGHT_AFFECT = 0.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(nrm), 0.0)).xyz);
}
