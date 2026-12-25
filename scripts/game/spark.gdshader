shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, shadows_disabled;

// 发光粒子（排气管回火 / 撞墙火花）：与 puff.gdshader 同一套广告牌 + 程序化形状，
// 但用叠加混合 + 暖色从亮核到暗边。ALPHA 同样乘 ParticleProcessMaterial 的 color_ramp。

uniform vec3 color_core = vec3(1.0, 0.86, 0.55);
uniform vec3 color_edge = vec3(1.0, 0.34, 0.07);
uniform float opacity = 1.0;
uniform float wisp = 0.8;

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

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 sc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	float ang = INSTANCE_CUSTOM.x;
	v_ofs = vec2(fract(origin.x * 0.53 + origin.z * 0.29), fract(origin.y * 0.71 + origin.x * 0.43)) * 9.0;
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
	float n = vnoise(p * 2.6 + v_ofs);
	float shape = smoothstep(1.0, 0.06, r + (n - 0.5) * wisp * 0.5);
	float hot = 1.0 - smoothstep(0.0, 0.62, r);
	ALBEDO = mix(color_edge, color_core, hot);
	ALPHA = clamp(shape * COLOR.a * opacity, 0.0, 1.0);
}
