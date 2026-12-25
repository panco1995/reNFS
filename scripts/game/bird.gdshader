shader_type spatial;
render_mode cull_disabled, unshaded, shadows_disabled;

// 海鸥群（见 bird_flock.gd）：一只海鸥 = 一个 MultiMesh 实例。
//
// 轨迹 / 朝向 / 压翼由脚本每帧写实例变换（36 只，脚本算完全够用）；
// 这个 shader 只做两件逐顶点的事：
//   1) 拍翅：按局部翼展坐标 |x| 做正弦上下摆（翼根不动、翼尖幅度最大）
//   2) 上色：顶点色（机身白灰 → 翼尖深灰）× 当前天气的底色 tint
//
// 逐实例数据（MultiMesh.set_instance_custom_data）：
//   INSTANCE_CUSTOM.x = 拍翅相位（弧度，每只错开，免得整群同频）

uniform vec3 tint = vec3(0.86, 0.88, 0.9);
uniform float now = 0.0;          // 脚本传入的时钟（暂停时冻结）
uniform float flap_speed = 7.2;   // 拍翅角速度（rad/s）
uniform float flap_amp = 0.34;    // 翼尖上下摆幅（米）

varying vec3 v_col;

void vertex() {
	float w = clamp(abs(VERTEX.x) / 0.56, 0.0, 1.0);
	float ph = INSTANCE_CUSTOM.x;
	// 翼尖摆幅最大、翼根为 0；再叠一点慢拍（滑翔感）
	VERTEX.y += (sin(now * flap_speed + ph) * 0.75 + sin(now * flap_speed * 0.31 + ph) * 0.25)
			* flap_amp * w * w;
	v_col = COLOR.rgb;
}

void fragment() {
	ALBEDO = v_col * tint;
}
