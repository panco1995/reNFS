shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled;

// 车辆粒子（胎烟 / 扬尘 / 水雾）的软广告牌：不贴图，边缘由程序化噪声蚀出来。
//
// 数据来源（GPUParticles3D + ParticleProcessMaterial）：
//   - MODEL_MATRIX：粒子位置 + 缩放（位置 / 速度 / 重力 / scale_curve 都由引擎算）
//   - COLOR：ParticleProcessMaterial 的 color_ramp（本 shader 只用它的 alpha 做淡入淡出）
//   - INSTANCE_CUSTOM.x：粒子面内旋转角（弧度）
// 空间 shader 没有 billboard render_mode，所以在 vertex() 里自己换基向量：
// 相机基向量 × 面内旋转 × 粒子缩放，位置取粒子的世界坐标。
//
// 每个特效一份材质（tint / opacity / core 不同）：胎烟灰白、扬尘土黄、水雾蓝白。
// tint 由脚本按天气的环境光写进来，夜里 / 阴天的烟不会像自发光。

uniform vec3 tint = vec3(0.85, 0.87, 0.88);
uniform float opacity = 0.5;
uniform float core = 0.05;       // 实心核半径（0 = 从中心就软）
uniform float wisp = 1.3;        // 边缘噪声侵蚀幅度

varying vec2 v_ofs;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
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

float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 3; i++) {
		v += amp * vnoise(p);
		p = p * 2.03 + vec2(17.3, 9.1);
		amp *= 0.5;
	}
	return v;
}

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 sc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	float ang = INSTANCE_CUSTOM.x;
	// 每个粒子一个稳定的噪声偏移（按出生位置散列），免得所有烟团长一样
	v_ofs = vec2(fract(origin.x * 0.37 + origin.z * 0.73), fract(origin.y * 0.51 + origin.x * 0.19)) * 11.0;
	mat4 bb = mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], vec4(origin, 1.0));
	float c = cos(ang);
	float s = sin(ang);
	mat4 rot = mat4(vec4(c, s, 0.0, 0.0), vec4(-s, c, 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	mat4 scl = mat4(vec4(sc.x, 0.0, 0.0, 0.0), vec4(0.0, sc.y, 0.0, 0.0), vec4(0.0, 0.0, sc.z, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * bb * rot * scl;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	// 两层噪声：低频打散团块边缘（云絮），高频在内部咬出薄处（别像实心圆盘）
	float n = fbm(p * 2.1 + v_ofs);
	float n2 = vnoise(p * 4.7 + v_ofs * 1.9);
	float edge = r + (n - 0.5) * wisp * 0.85 + (n2 - 0.5) * wisp * 0.28;
	float shape = smoothstep(1.0, max(core, 0.02), edge);
	shape *= mix(0.62, 1.0, smoothstep(0.15, 0.55, n + (1.0 - r) * 0.30));
	ALBEDO = tint;
	ALPHA = clamp(shape * COLOR.a * opacity, 0.0, 1.0);
}
