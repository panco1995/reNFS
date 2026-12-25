shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled, shadows_disabled;

// 胎痕（刹车痕 / 漂移痕）薄片 shader：单个 MultiMesh 环形缓冲里的 1×1 四边形，
// 实例变换把局部 X/Y 铺到路面切平面、局部 Z 对齐路面法线；实例 custom 数据：
//   x = 这一段的强度 0..1（打滑越狠越黑）
//   y = 出生时间（秒，跟 `now` 同一个时钟）
//   z = 寿命（秒）
//   w = 随机种子（拆开每段胎面花纹）
// UV.x 横跨胎宽、UV.y 沿痕迹长度；边缘软化 + 沿长度方向断续条纹，随时间二次方淡出。
// 时钟用脚本写的 uniform `now`（而不是 shader TIME）：暂停时跟着一起停，不会和出生时间错位。

uniform vec3 mark_color = vec3(0.042, 0.040, 0.045);
uniform float max_opacity = 0.72;
uniform float now = 0.0;

varying float v_strength;
varying float v_birth;
varying float v_life;
varying float v_seed;

float hash11(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

float vnoise1(float x) {
	float i = floor(x);
	float f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(hash11(i), hash11(i + 1.0), f);
}

void vertex() {
	v_strength = INSTANCE_CUSTOM.x;
	v_birth = INSTANCE_CUSTOM.y;
	v_life = INSTANCE_CUSTOM.z;
	v_seed = INSTANCE_CUSTOM.w;
}

void fragment() {
	float age = now - v_birth;
	float f = clamp(age / max(v_life, 0.001), 0.0, 1.0);
	float fade = 1.0 - f * f;
	float edge = smoothstep(0.0, 0.16, UV.x) * smoothstep(1.0, 0.84, UV.x);
	float streak = 0.60 + 0.40 * vnoise1(UV.y * 7.0 + v_seed * 41.0);
	ALBEDO = mark_color;
	ROUGHNESS = 0.95;
	ALPHA = clamp(v_strength * max_opacity * edge * streak * fade, 0.0, 1.0);
}
