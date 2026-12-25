shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// 珊瑚 / 贝壳程序化图案（0 几何：花纹全由材质位置推出来，参数在 MapMaterials.CORAL）。
//
// pattern = 0 脑纹（Coral_Brain）：局部空间 3D Voronoi，细胞边界（F2-F1 小）压成沟槽，
//            细胞内部微提亮；
// pattern = 1 放射条纹（Coral_Fan_Red/Purple）：扇面在局部 XZ 平面（见 reef_kit.fan_mesh：
//            x = r·sinθ、z = r·cosθ），按绕 +Y 的方位角排肋条 + 沿半径的细肋；
// pattern = 2 节瘤 / 分枝噪声（Coral_Staghorn_*）：两三组正弦叠加做节间压暗、节头提亮；
// pattern = 3 珠光贝壳（Shell_Nacre / Shell_Nacre_Pink / Shell_Cowrie_Lip）：
//            无花纹，只有视角相关的 Fresnel 虹彩（EMISSION 叠加 + 微微染 albedo）。
//
// 全部保留 glb 原色 / 粗糙度 / 金属度（脚本把原材质值换算成线性后传进来），
// 网格局部坐标（v_local）由 vertex() 带下来 —— 同一个共享 mesh 的多个实例各自一套花纹。
// 双面 + FRONT_FACING 翻法线，薄扇面背面也正常。

uniform vec3 base_color = vec3(0.5);
uniform float base_roughness = 0.6;
uniform float base_metallic = 0.0;

uniform float pattern = 0.0;
uniform float pattern_scale = 1.0;     // 图案密度（网格局部空间单位）
uniform float groove_depth = 0.55;     // 沟槽 / 条纹压暗强度（0 = 不压）
uniform float ridge_light = 0.35;      // 隆起提亮强度
uniform vec3 accent_color = vec3(1.0); // 隆起 / 条纹的提亮色（线性）

uniform float iridescence = 0.0;       // 虹彩强度（0 = 不用）
uniform float iridescence_power = 2.2; // 虹彩 Fresnel 指数（越大越集中在掠射角）

varying vec3 v_local;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

vec3 hash33(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

// 3D Voronoi：x = F2 - F1（0 = 细胞边界 / 沟槽），y = 最近细胞哈希
vec2 voronoi(vec3 p) {
	vec3 ip = floor(p);
	vec3 fp = fract(p);
	float f1 = 8.0;
	float f2 = 8.0;
	float id = 0.0;
	for (int z = -1; z <= 1; z++) {
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec3 g = vec3(float(x), float(y), float(z));
				vec3 o = hash33(ip + g);
				vec3 r = g + o - fp;
				float d = dot(r, r);
				if (d < f1) {
					f2 = f1;
					f1 = d;
					id = o.x;
				} else if (d < f2) {
					f2 = d;
				}
			}
		}
	}
	return vec2(sqrt(f2) - sqrt(f1), id);
}

void vertex() {
	v_local = VERTEX;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	if (!FRONT_FACING) {
		n = -n;
	}
	vec3 albedo = base_color;
	float rough = base_roughness;
	float metallic = base_metallic;
	vec3 emission = vec3(0.0);

	if (pattern < 0.5) {
		// 脑纹：Voronoi 细胞边界做沟槽（F2-F1 小），细胞内部略提亮
		float s = 3.2 * pattern_scale;
		vec2 v = voronoi(v_local * s + vec3(0.37, 1.31, 0.71));
		float groove = 1.0 - smoothstep(0.0, 0.24, v.x);   // 1 在沟里，0 在细胞心
		float ridge = smoothstep(0.24, 0.62, v.x);
		albedo *= mix(1.0, 0.40, groove * groove_depth);
		albedo = mix(albedo, accent_color, ridge * ridge_light * 0.35);
		rough = clamp(rough * (1.0 - 0.30 * groove), 0.05, 1.0);
	} else if (pattern < 1.5) {
		// 扇珊瑚放射条纹：方位角（绕 +Y，从 +Z 起算）排主肋，半径方向叠生长细纹
		float ang = atan(v_local.x, v_local.z);
		float rad = length(v_local.xz);
		float ribs = 0.5 + 0.5 * sin(ang * 34.0 * pattern_scale);   // 主肋
		float fine = 0.5 + 0.5 * sin(rad * 44.0 * pattern_scale);
		float line = smoothstep(0.50, 0.82, ribs);
		albedo = mix(albedo, accent_color, line * ridge_light);             // 肋纹提亮
		albedo *= 1.0 - 0.55 * (1.0 - line) * groove_depth;                 // 肋间压暗
		albedo *= 0.92 + 0.16 * fine;                                        // 径向生长细纹
	} else if (pattern < 2.5) {
		// 鹿角 / 分枝：沿枝长的生长环纹 + 枝梢提亮（离原点越远越靠梢）
		float rad = length(v_local);
		float band = 0.5 + 0.5 * sin(rad * 120.0 * pattern_scale + v_local.y * 24.0);
		float tips = smoothstep(0.28, 0.62, rad);
		albedo *= 1.0 - 0.75 * (1.0 - band) * groove_depth;                 // 环纹压暗
		albedo = mix(albedo, accent_color, tips * ridge_light);             // 枝梢提亮
	}

	// 珠光虹彩（nacre）：视角相关的 Fresnel 染彩虹色
	if (iridescence > 0.001) {
		float ndv = clamp(dot(n, normalize(VIEW)), 0.0, 1.0);
		float fres = pow(1.0 - ndv, iridescence_power);
		float hue = fract(v_local.x * 1.7 + v_local.y * 1.3 + v_local.z * 2.1
				+ (1.0 - ndv) * 1.15 + hash13(floor(v_local * 9.0)) * 0.15);
		vec3 irid = 0.5 + 0.5 * cos(6.28318 * (hue + vec3(0.0, 0.33, 0.67)));
		emission += irid * fres * iridescence;
		albedo = mix(albedo, albedo * 0.85 + irid * 0.15, clamp(iridescence * 0.6, 0.0, 1.0));
	}

	ALBEDO = albedo;
	ROUGHNESS = clamp(rough, 0.04, 1.0);
	METALLIC = metallic;
	EMISSION = emission;
	NORMAL = n;
}
