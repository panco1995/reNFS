shader_type sky;

// HDRI 全景天穹 + 云层缓慢漂移。
//
// `PanoramaSkyMaterial` 是一张静态贴图（云不飘）；这里换成 Sky shader 直接读同一张
// 全景图：引擎给好的 `SKY_COORDS` 就是等距柱状（equirect）球面 UV，和
// PanoramaSkyMaterial 走同一套映射、同一个 `Environment.sky_rotation`，所以云 / 太阳
// / 地平线和原来对齐。只给 uv 叠一点很小幅度、会回到原位的正弦漂移：
//   - 方位（u）：±`drift_amount` UV ≈ ±2°，两个慢速分量叠加，云看着慢慢飘；
//   - 垂直（v）：±`breath_amount` UV 的呼吸。
// 幅度故意收得很小：太阳圆盘也在全景图里，漂移是正弦（周期内回原位），不会像持续
// 滚动那样让贴图里的太阳和 DirectionalLight 的影子长期错开。
// 非 HDRI 的天气（走 ProceduralSkyMaterial 渐变）不走这个 shader。

// 不加 mipmap：SKY_COORDS 在经度接缝处会跳 1.0，mip 的屏幕导数在接缝处炸掉，
// 接缝上会出现一条亮线；全景图按屏幕像素 1:1 采样，本来也不需要 mip。
uniform sampler2D panorama : source_color, filter_linear, repeat_enable;
uniform float energy = 1.0;
uniform float drift_amount = 0.0055;
uniform float drift_speed = 0.055;
uniform float breath_amount = 0.0016;
uniform float breath_speed = 0.031;

void sky() {
	vec2 uv = SKY_COORDS;
	float t = TIME;
	uv.x += drift_amount * (0.75 * sin(t * drift_speed) + 0.25 * sin(t * drift_speed * 0.37 + 1.3));
	uv.y = clamp(uv.y + breath_amount * sin(t * breath_speed + 0.7), 0.001, 0.999);
	COLOR = texture(panorama, uv).rgb * energy;
}
