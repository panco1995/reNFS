shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// 植被（棕榈叶 / 树干 / 椰子 / 灌木叶 / 茎）共用的 shader。
//
// 模型的植物是**单面薄片几何**（棕榈叶是叶轴条 + 三角小叶，灌木叶是菱形四边形，
// 芭蕉 / 露兜 / 草是条带），叶卡带 UV（u = 横向、v = 叶基 0 → 叶尖 1）；树干 / 茎 /
// 椰子的 UV 恒为 (0.5, 0.5)，永远不被裁。顶点色 `Wind` 是风摆数据：
//   R = 摆动权重（叶尖接近 1、树干顶 0.06）、G = 植株高度比例、B = 0、A = 1
//
// 1. 风摆（vertex）：整株按植株原点的相位慢摆（阵风），叶片再按世界坐标叠一层快抖；
//    位移在模型空间里加回去（模型可能带旋转 / 缩放）。不用骨骼。
// 2. 双面 + 逆光透光：叶片是薄片，原纯色材质逆光看是一片黑（双面还按正面法线算）。
//    这里 cull_disabled + FRONT_FACING 翻法线，再加 BACKLIGHT 让阳光透过叶片。
// 3. alpha 轮廓（fragment，discard，不用贴图）：按 UV 在叶卡里裁出叶片剪影 ——
//    菱形叶卡裁出带锯齿的叶缘，条带叶裁出收尖的叶形 + 撕裂 / 锯齿边；视距超过
//    `cut_fade` 米就关掉裁切，避免远处细碎边缘闪烁。
// 4. 叶片颜色：底色 → 叶尖色渐变（棕榈沿叶轴用 R、灌木按每片叶的 R 抖动），
//    再按世界空间三平面采一点噪声做明暗斑驳。
// 5. 树干：三平面贴树皮（和地形同一套 triplanar 写法），其余参数同。

uniform float use_texture = 0.0;   // 1 = 三平面采样贴图（树干），0 = 纯色（叶片 / 椰子）
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_noise : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tex_tile = 1.0;
uniform float normal_scale = 1.0;
uniform float orm_rough = 1.0;
uniform vec3 albedo_tint = vec3(1.0);

// 纯色路径（线性空间；脚本里从 sRGB 转好再传）
uniform vec3 base_color = vec3(0.05, 0.15, 0.02);
uniform vec3 tip_color = vec3(0.12, 0.26, 0.04);
uniform float tip_mix = 1.0;
uniform float noise_amount = 0.2;
uniform float noise_tile = 1.1;

// 透光（叶片逆光发亮；线性空间，0 = 不透光）
uniform vec3 backlight_color = vec3(0.0);

// 风
uniform float sway_amp = 0.28;    // 摆动幅度（米，按 R 权重缩放）
uniform float sway_speed = 1.0;
uniform vec2 wind_dir = vec2(0.8, 0.6);

uniform float base_roughness = 0.5;
uniform float base_specular = 0.45;

// alpha 轮廓（程序化叶片剪影，不用贴图；参数在 MapMaterials.FOLIAGE 的 cut / cut_teeth / cut_serr / cut_taper）
//   cut_shape：0 = 不裁（树干 / 椰子 / 茎），1 = 菱形叶卡（棕榈小叶、灌木 / 阔叶树叶），
//              2 = 条带叶（芭蕉 / 露兜 / 草：u 横跨整条、v 沿叶长）
//   cut_teeth：沿叶长的锯齿数；cut_serr：齿深（0 = 光滑叶缘）
//   cut_taper：收尖指数（越小越饱满 / 圆钝，越大越尖；菱形叶卡 > 1 才会裁）
//   cut_fade ：超过这个视距（米）就关掉裁切（细碎边缘在远处会闪）
uniform float cut_shape = 0.0;
uniform float cut_teeth = 0.0;
uniform float cut_serr = 0.0;
uniform float cut_taper = 0.7;
uniform float cut_fade = 90.0;

// 叶片级细节（纯色路径；参数在 MapMaterials.FOLIAGE 的 vein / vein_count / dry / hue / cell）
//   vein_amount：叶脉强度（0 = 不画，树干 / 椰子 / 茎不写）—— 中脉在 across=0，侧脉沿 v 排布
//   dry_amount ：枯边强度（叶缘 / 叶尖用世界噪声打散后混向黄褐）
//   hue_jitter ：每叶色相 / 明度抖动（按世界坐标分块哈希，同一块 ≈ 同一片叶）
uniform float vein_amount = 0.0;
uniform float vein_count = 14.0;
uniform float vein_width = 0.18;
uniform vec3 vein_color = vec3(0.012, 0.035, 0.008);
uniform float dry_amount = 0.0;
uniform vec3 dry_color = vec3(0.20, 0.12, 0.03);
uniform float dry_tile = 0.35;
uniform float hue_jitter = 0.0;
uniform float leaf_cell = 0.8;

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

void vertex() {
	// 阵风相位按植株原点（同一个实例内一致），快抖相位按顶点世界坐标（各叶片不同步）
	vec3 origin = MODEL_MATRIX[3].xyz;
	float t = TIME * sway_speed;
	float gust = sin(t * 0.85 + dot(origin.xz, vec2(0.13, 0.09))) * 0.7
			+ sin(t * 0.33 + dot(origin.xz, vec2(0.05, 0.11))) * 0.3;
	vec3 vw = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float flutter = sin(t * 2.7 + vw.x * 1.9 + vw.y * 1.3) * 0.5
			+ sin(t * 4.1 + vw.z * 2.3) * 0.3;
	float amount = COLOR.g * 0.12 + COLOR.r * (gust + flutter * 0.3);
	vec2 wd = normalize(wind_dir);
	vec3 offset_w = vec3(wd.x, 0.0, wd.y) * amount * sway_amp;
	offset_w.y = -abs(amount) * sway_amp * 0.22;   // 往外摆的时候叶子略下垂
	VERTEX += (inverse(MODEL_MATRIX) * vec4(offset_w, 0.0)).xyz;
}

void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;

	// --- alpha 轮廓：按 UV 裁出叶片剪影（discard；不写 ALPHA，整株仍是不透明前向渲染）
	if (cut_shape > 0.5 && length(VERTEX) < cut_fade) {
		float v = clamp(UV.y, 0.0, 1.0);
		float across = abs(UV.x - 0.5) * 2.0;      // 0 = 叶脉 / 中线，1 = 叶卡边缘
		// 菱形叶卡：几何本身就是菱形（宽度 1 - 2|v-0.5|），cut_taper > 1 把它修成更尖的叶形；
		// 条带：几何是矩形，用 sin 剖面裁出收尖叶形
		float w = cut_shape < 1.5
				? pow(max(1.0 - 2.0 * abs(v - 0.5), 0.0), cut_taper)
				: pow(max(sin(PI * v), 0.0), cut_taper);
		if (cut_serr > 0.001 && cut_teeth > 0.5) {
			float tooth = abs(fract(v * cut_teeth) - 0.5) * 2.0;   // 0..1 三角波锯齿
			w *= 1.0 - cut_serr * tooth;
		}
		if (across > w) {
			discard;
		}
	}

	vec3 n = normalize(NORMAL);
	vec3 albedo = base_color;
	float rough = base_roughness;
	float ao = 1.0;

	if (use_texture > 0.5) {
		vec3 wn = normalize((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz);
		vec3 w = tri_weights(wn);
		vec3 ps = wp / max(tex_tile, 0.01);
		albedo = tri_sample(albedo_tex, ps, w).rgb * albedo_tint;
		if (orm_rough > 0.0) {
			vec3 orm = tri_sample(orm_tex, ps, w).rgb;
			rough = orm.g * orm_rough;
			ao = orm.r;
		}
		vec3 tn = tri_normal(normal_tex, ps, w, wn, normal_scale);
		n = normalize((VIEW_MATRIX * vec4(tn, 0.0)).xyz);
	} else {
		float tip_t = clamp((COLOR.r - 0.25) / 0.75, 0.0, 1.0) * tip_mix;
		albedo = mix(base_color, tip_color, clamp(tip_t, 0.0, 1.0));
		vec3 wn = normalize((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz);
		vec3 w = tri_weights(wn);
		float nz = tri_sample(detail_noise, wp / max(noise_tile, 0.05), w).r;
		albedo *= 1.0 + (nz - 0.5) * 2.0 * noise_amount;

		// --- 叶片级细节（叶脉 / 枯边 / 每叶色相抖动）：树干走贴图分支不受影响
		float leaf_v = clamp(UV.y, 0.0, 1.0);
		float leaf_across = abs(UV.x - 0.5) * 2.0;      // 0 = 中脉，1 = 叶缘
		float detail_near = 1.0 - smoothstep(cut_fade * 0.5, cut_fade, length(VERTEX));
		if (vein_amount > 0.001) {
			// 中脉：across ≈ 0 的细条；侧脉：沿叶长 v 排布的斜线，靠叶缘收掉
			float mid = 1.0 - smoothstep(0.0, max(vein_width, 0.01), leaf_across);
			float side = 0.0;
			if (vein_count > 0.5) {
				float t = fract(leaf_v * vein_count + leaf_across * 0.85);
				side = 1.0 - smoothstep(0.0, 0.16, abs(t - 0.5));
				side *= smoothstep(0.03, 0.14, leaf_across) * (1.0 - smoothstep(0.70, 0.98, leaf_across));
			}
			float vein = clamp(mid + side * 0.7, 0.0, 1.0) * vein_amount * detail_near;
			albedo = mix(albedo, vein_color, clamp(vein * 0.65, 0.0, 0.85));
		}
		if (dry_amount > 0.001) {
			// 枯边：叶缘 + 叶尖最重，世界噪声打散（避免整圈死边）
			float edge = smoothstep(0.52, 1.0, leaf_across) * (0.40 + 0.60 * leaf_v);
			float dn = tri_sample(detail_noise, wp / max(dry_tile, 0.02), w).r;
			edge *= dry_amount * (0.25 + 1.45 * dn);
			albedo = mix(albedo, dry_color, clamp(edge, 0.0, 0.85));
		}
		if (hue_jitter > 0.001) {
			vec3 blk = floor(wp / max(leaf_cell, 0.05));
			float h = fract(sin(dot(blk, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
			float j = (h - 0.5) * hue_jitter;
			albedo *= vec3(1.0 + j, 1.0 + j * 0.35, 1.0 - j * 0.55);
		}
	}

	ALBEDO = albedo;
	ROUGHNESS = clamp(rough, 0.02, 1.0);
	METALLIC = 0.0;
	SPECULAR = base_specular;
	AO = ao;
	AO_LIGHT_AFFECT = 0.0;
	BACKLIGHT = backlight_color;
	NORMAL = FRONT_FACING ? n : -n;
}
