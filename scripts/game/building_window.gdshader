shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// 建筑窗户程序化材质（0 贴图：室内灯光图案全由窗格 quad 的 UV + 顶点色 + 网格局部坐标推出来；
// 材质参数在 MapMaterials.WINDOW / LAMPS）。
//
// 数据通道（见 source/maps/tokyo/scripts/city.py::_Geo.window）：
//   UV    = (u 0..1 横跨窗格, 窗高 m / 2)      UV.y > 0.5 = 窗格 quad；<= 0.5 = 没有窗格数据
//   COLOR = (seed 每窗随机, (style + 0.5) / 4, v01 0 底 / 1 顶, 1)
//   style 0 = 百叶（办公室）/ 1 = 窗帘（住户）/ 2 = 天花灯 + 家具暗影 / 3 = 店面货架
//
// 没有窗格数据的地标 / 天际线 / 车站大玻璃（盒体 / 圆柱，UV = 0）：按局部坐标铺一层虚拟窗格，
// 不会退回一整块死色。
//
// 自发光随天气 `glow`（CarSpecs 的 window_glow：夜 1.0、日落 0.5、阴天 0.2、白天 0）
// 线性收放：夜里是暖 / 冷 / 白的室内灯；白天 emission 归零，只剩暗玻璃 + 百叶 / 窗帘 + 反光。

uniform vec3 glass_color = vec3(0.015, 0.020, 0.030);   // 线性：白天玻璃底色
uniform vec3 lit_color = vec3(1.0, 0.8, 0.5);           // 线性：室内灯主色（LAMPS.emission 转线性）
uniform float energy = 1.0;                              // 夜色下的发光强度（LAMPS.energy）
uniform float glow = 1.0;                                // 天气 window_glow 0..1
uniform float style_lock = -1.0;                         // >= 0 强制室内样式（TV / 店面材质）
uniform float tv_mix = 0.0;                              // > 0 叠一条电视屏幕亮带
uniform float base_roughness = 0.12;                     // 玻璃粗糙度（白天反光）
uniform float wet = 0.0;                                 // 雨天 0..1：玻璃更亮更冷

varying vec3 v_local;
varying vec3 v_lnorm;
varying vec4 v_col;
varying vec2 v_uv;
varying float v_inst;

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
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

void vertex() {
	v_local = VERTEX;
	v_lnorm = NORMAL;
	v_col = COLOR;
	v_uv = UV;
	// 每个实例（共享同一原型的各栋楼）一个固定随机数 —— 室内图案 / 污渍不逐栋复制
	v_inst = hash21(MODEL_MATRIX[3].xz * 0.0173 + vec2(0.37, 0.11));
}

void fragment() {
	bool win_quad = v_uv.y > 0.5;
	float u;
	float v;
	float seed;
	float style = 0.0;
	float mask = 1.0;
	float win_h = 1.6;
	vec2 loc;

	if (win_quad) {
		u = clamp(v_uv.x, 0.0, 1.0);
		v = clamp(v_col.b, 0.0, 1.0);
		seed = fract(v_col.r + v_inst * 0.371);
		style = floor(v_col.g * 4.0 + 0.02);
		win_h = v_uv.y * 2.0;
		loc = vec2(u * 2.0, v * win_h);
	} else {
		// 无窗格数据：按局部坐标铺虚拟窗格（层高 3.6 m、每米 0.42 格）
		vec3 n = normalize(v_lnorm);
		float hc = (abs(n.x) > abs(n.y)) ? v_local.y : v_local.x;
		vec2 cell = vec2(floor(hc * 0.42 + 0.5), floor(v_local.z / 3.6));
		u = fract(hc * 0.42 + 0.5);
		v = fract(v_local.z / 3.6);
		seed = fract(hash21(cell * 0.731 + 4.1) + v_inst * 0.371);
		style = 0.0;
		win_h = 1.9;
		loc = vec2(hc, v_local.z);
		// 窗扇只占格子中间一块，其余是深色窗框 / 层间墙
		mask = smoothstep(0.02, 0.10, u) * smoothstep(0.98, 0.90, u)
			* smoothstep(0.14, 0.26, v) * smoothstep(0.94, 0.84, v);
		u = clamp((u - 0.06) / 0.88, 0.0, 1.0);
		v = clamp((v - 0.20) / 0.68, 0.0, 1.0);
	}
	if (style_lock > -0.5) {
		style = style_lock;
	}

	// --- 窗框 / 竖梃 / 横档（深色，挡光）
	float frame_u = smoothstep(0.0, 0.045, u) * smoothstep(0.0, 0.045, 1.0 - u);
	float frame_v = smoothstep(0.0, 0.045, v) * smoothstep(0.0, 0.045, 1.0 - v);
	float glass = frame_u * frame_v * mask;
	float mull = 0.0;
	float trans = 0.0;
	if (style < 0.5) {
		mull = smoothstep(0.020, 0.006, abs(u - 0.5));
		trans = smoothstep(0.016, 0.006, abs(v - 0.80));
	} else if (style < 1.5) {
		trans = smoothstep(0.012, 0.004, abs(v - 0.88));
	} else if (style < 2.5) {
		mull = smoothstep(0.016, 0.005, abs(u - 0.5));
	} else {
		mull = max(smoothstep(0.018, 0.006, abs(u - 0.34)),
			smoothstep(0.018, 0.006, abs(u - 0.67)));
		trans = smoothstep(0.020, 0.007, abs(v - 0.70));
	}
	glass *= (1.0 - 0.92 * mull) * (1.0 - 0.88 * trans);

	// --- 室内灯光图案
	float grad = mix(0.55, 1.0, smoothstep(0.08, 0.88, v));    // 天花亮、地面暗
	float light = grad;
	if (style < 0.5) {
		// 办公室百叶：从顶部拉下 cov 比例，叶片用竖向物理尺寸排
		float cov = mix(0.08, 0.74, hash11(seed * 9.1 + 1.7));
		float edge = 1.0 - cov;
		float blind = smoothstep(edge - 0.02, edge + 0.02, v);
		float slat = 0.5 + 0.5 * sin(loc.y * 44.0 + seed * 5.0);
		float blind_l = mix(0.40, 0.86, smoothstep(0.25, 0.78, slat));
		float room_l = grad * mix(0.80, 1.05, hash11(seed * 3.3 + 0.5));
		light = mix(room_l, blind_l, blind);
		light += 0.22 * smoothstep(0.06, 0.0, abs(v - edge)) * (1.0 - blind * 0.5);
	} else if (style < 1.5) {
		// 住户窗帘：竖向褶皱 + 中间拉开一条缝
		float nfold = mix(4.0, 9.0, hash11(seed * 5.3));
		float fold = 0.5 + 0.5 * sin(u * nfold * 6.28318 + seed * 19.0);
		float center = mix(0.34, 0.66, hash11(seed * 11.0));
		float gapw = mix(0.05, 0.22, hash11(seed * 7.9));
		float parted = smoothstep(gapw, gapw * 0.25, abs(u - center));
		float fabric = (1.0 - parted) * mix(0.55, 0.95, hash11(seed * 13.3));
		float fold_l = mix(0.60, 1.0, fold) * grad;
		light = mix(grad * 1.05, fold_l * 0.66, fabric);
	} else if (style < 2.5) {
		// 客厅：天花灯热点 + 底部家具暗影
		float lx = mix(0.25, 0.75, hash11(seed * 2.3 + 0.7));
		float lv = mix(0.68, 0.90, hash11(seed * 4.1 + 0.3));
		float d = length(vec2((u - lx) * 1.15, v - lv));
		float lamp = exp(-d * d * 6.0);
		float desk = smoothstep(0.38, 0.24, v) * mix(0.55, 0.85, hash11(seed * 6.5 + 0.9));
		light = (0.28 + 0.32 * grad + 0.55 * lamp) * (1.0 - 0.55 * desk);
	} else {
		// 店面 / 大厅：货架横带 + 筒灯点 + 柜台暗影
		float shelves = 0.5 + 0.5 * sin(v * 26.0 + seed * 12.0);
		float spots = 0.5 + 0.5 * sin(u * 15.0 + seed * 7.0);
		light = (0.72 + 0.28 * shelves) * (0.80 + 0.20 * spots)
			* mix(0.78, 1.0, smoothstep(0.15, 0.85, v));
		light *= 1.0 - 0.35 * smoothstep(0.22, 0.10, v);
	}
	if (tv_mix > 0.01) {
		// 电视屏：窗中一条横向亮带
		float band = smoothstep(0.22, 0.0, abs(v - 0.55));
		light *= mix(1.0, 1.5, tv_mix * band);
	}
	light *= glass;

	// --- 每窗亮度抖动 + 玻璃污渍
	float bvar = mix(0.74, 1.12, hash11(seed * 19.7 + 5.5));
	vec2 dp = vec2(v_local.x + v_local.y, v_local.z) * 0.55 + v_inst * 17.0;
	float dirt = vnoise(dp) * 0.6 + vnoise(dp * 2.7 + 3.1) * 0.4;
	float dirt_m = mix(0.84, 1.0, dirt);

	vec3 emission = lit_color * energy * glow * bvar * light * dirt_m;

	// 白天：暗玻璃 + 透出来的百叶 / 窗帘图案（按 light 压暗进 albedo）
	vec3 fabric = mix(vec3(0.55, 0.54, 0.52), lit_color, 0.25);
	float day_in = clamp(light, 0.0, 1.0);
	vec3 day_col = glass_color * mix(0.65, 1.5, dirt) + fabric * day_in * 0.16;
	day_col *= mix(0.35, 1.0, glass);                 // 框 / 竖梃压暗
	vec3 albedo = mix(day_col, glass_color * 0.45, glow * 0.85);
	float rough = mix(base_roughness, base_roughness + 0.30,
		(1.0 - glass) + (1.0 - dirt) * 0.35);
	rough = mix(rough, 0.30, glow * 0.8);
	rough = mix(rough, max(0.04, rough * 0.45), wet);

	ALBEDO = albedo;
	ROUGHNESS = clamp(rough, 0.03, 1.0);
	METALLIC = mix(0.15, 0.0, glow);
	SPECULAR = 0.55;
	EMISSION = emission;
}
