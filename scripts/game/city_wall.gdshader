shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// 城市混凝土外墙的夜间光照结构（tokyo：City_Concrete / _Dark / _Light）。
//
// 贴图沿用 glb 材质走世界空间三平面（concrete_wall_009，参数在 MapMaterials.MATERIALS）；
// 夜里过去只是把 albedo 乘 NIGHT_DIM 压暗（`MapMaterials.NIGHT_DIM`），再被冷蓝环境光
// 一照就是一片平板。这个 shader 把夜间的「光从哪来」补出来：
//   - night_dim：与旧 NIGHT_DIM 同一倍率压暗（`glow` = 0 时不压，白天完全不变）；
//   - 街道暖光：自下而上（0..spill_height 米）的暖橙渗出 —— 窗光 / 街灯落到墙面下部的
//     假 GI，屋顶 / 地面（法线朝上）不受影响；
//   - 竖向水渍 / 雨痕 + 每层楼板下的一条层间暗带（只压暗）；
//   - 雨天 wet（WET 表）：albedo 压暗 + roughness 降低 + 清漆水膜（对应旧 clearcoat）。
//
// 所有夜间项都乘 `glow`（天气 window_glow，0 白天 / 1 夜）：白天四项全部为 0，
// 只剩三平面贴图本身，与原来的 StandardMaterial3D 一致。

uniform sampler2D wall_albedo : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D wall_normal : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D wall_orm : repeat_enable, filter_linear_mipmap_anisotropic;

uniform float tile = 4.2;               // 一张贴图覆盖多少米（三平面）
uniform vec3 tint = vec3(1.0);          // 线性乘色（sRGB 转好再传）
uniform float roughness_base = 0.85;    // glb 原 roughness × MATERIALS 的 rough
uniform float metallic_base = 0.0;
uniform float normal_scale = 1.1;

uniform float night_dim = 0.34;         // NIGHT_DIM（夜间外墙 albedo 倍率）
uniform float glow = 0.0;               // 天气 window_glow：0 白天 / 1 夜
uniform float spill_strength = 0.050;   // 街道暖光渗出强度（emission 线性值）
uniform float spill_height = 12.0;      // 渗出高度（米）
uniform vec3 spill_color = vec3(1.0, 0.58, 0.30);
uniform float band_h = 3.7;             // 层高（米）：层间暗带周期
uniform float band_strength = 0.22;
uniform float stain_strength = 0.30;

uniform float wet = 0.0;                // 雨天 0..1（本局实际雨强）
uniform float wet_rough = 1.0;          // WET.rough
uniform float wet_dark = 0.0;           // WET.dark
uniform float wet_clear = 0.0;          // WET.clear
uniform float wet_clear_rough = 0.2;    // WET.clear_rough

// 三平面权重：法线越贴近某个轴，那个轴的投影权重越大（墙面是轴对齐的，权重天然 one-hot）
vec3 tri_weights(vec3 n) {
	vec3 w = pow(abs(n), vec3(4.0));
	return w / max(w.x + w.y + w.z, 1e-5);
}

vec4 tri_sample(sampler2D tex, vec3 p, vec3 w) {
	return texture(tex, p.zy) * w.x + texture(tex, p.xz) * w.y + texture(tex, p.xy) * w.z;
}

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

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	// 片元里的 VERTEX / NORMAL 是观察空间，换回世界空间做三平面投影
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 w = tri_weights(wn);
	vec3 p = wp / tile;
	vec3 alb = tri_sample(wall_albedo, p, w).rgb * tint;
	vec3 orm = tri_sample(wall_orm, p, w).rgb;
	vec3 nrm = tri_normal(wall_normal, p, w, wn, normal_scale);

	float g = clamp(glow, 0.0, 1.0);
	float vertical = smoothstep(0.95, 0.45, abs(wn.y));   // 只作用在立面（屋顶 / 地面不渗光）

	// --- 夜间外墙压暗（= 旧 NIGHT_DIM 的 albedo 乘倍率）
	alb *= mix(1.0, night_dim, g);

	// --- 竖向水渍 / 雨痕：把贴图纵向压缩采样成长条，只压暗
	vec3 p_st = vec3(wp.x, wp.y * 0.13, wp.z) / (tile * 1.3) + vec3(0.13, 0.37, 0.53);
	float st = tri_sample(wall_albedo, p_st, w).r;
	float stain = smoothstep(0.42, 0.86, st) * vertical;
	alb *= 1.0 - stain_strength * g * stain;

	// --- 层间暗带：每层楼板下沿一条阴影（只压暗）
	float fy = fract(wp.y / band_h + 0.5);
	float band = smoothstep(0.055, 0.0, fy);
	alb *= 1.0 - band_strength * g * band * vertical;

	// --- 街道暖光：自下而上指数衰减 + 沿街明暗破碎
	float hb = clamp(1.0 - wp.y / spill_height, 0.0, 1.0);
	float breakup = 0.72 + 0.28 * vnoise(vec2(wp.x + wp.z, wp.y * 0.7) * 0.23);
	float spill = pow(hb, 3.0) * vertical * breakup;
	vec3 emission = spill_color * spill_strength * g * spill;

	// --- 雨天湿化（WET 表；干天 wet = 0 完全不变）
	alb *= mix(1.0, 1.0 - wet_dark, wet);
	float rough = orm.g * roughness_base;
	rough *= mix(1.0, wet_rough, wet);

	ALBEDO = alb;
	ROUGHNESS = clamp(rough, 0.02, 1.0);
	METALLIC = metallic_base;
	SPECULAR = 0.5;
	AO = orm.r;
	AO_LIGHT_AFFECT = 0.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(nrm, 0.0)).xyz);
	EMISSION = emission;
	if (wet > 0.001) {
		CLEARCOAT = wet_clear * wet;
		CLEARCOAT_ROUGHNESS = wet_clear_rough;
	}
}
