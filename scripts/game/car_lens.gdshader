shader_type spatial;
render_mode blend_mix, cull_back, diffuse_burley, specular_schlick_ggx;

// 车灯灯罩（CarModel._apply_lens_shader 把 GLB 的 Headlight_ClearLens /
// Indicator_Amber 换成这个材质，参数从原 StandardMaterial3D 读；CarLights 用
// emission_color / emission_energy 两个 uniform 点亮）。
//
// GLB 的灯罩是 alpha BLEND 的乳白罩（alpha 0.35~0.85）+ KHR_materials_transmission
// —— Godot 里 transmission 没有对应项，只剩半透明罩子：后面的镀铬反光碗 / 投影
// 灯芯 / 灯泡被糊成一层白雾（GT1 前灯在选车页就是两个蓝白气球），也没有折射。
//
// 在这里跟 car_glass.gdshader 同一套做法：
// 1. 透射：屏幕纹理按观察空间法线投影做小偏移（透镜折射近似）取「罩子后面」的
//    颜色，乘罩子本色与透射率，走 EMISSION（已经渲染完的背景，不再受光）。
// 2. 反射 / 高光：交给引擎 PBR（roughness 0.01、SPECULAR 1.0，清漆反射拉满）；
//    ALPHA = 1 手动合成，反射不再被 alpha 削掉。
// 3. 掠射角按菲涅尔（f^5）把透射压掉 —— 侧看灯罩更偏反光，正面才看穿。
// 4. 灯罩是闭合 / 朝外的单面壳（椭球罩、dome 网格）：cull_back 免得背面再采一次
//    屏幕纹理（那会把透射乘两遍）。
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(0.90, 0.93, 1.00); // 罩子本色（GLB albedo）
uniform float opacity = 0.15;        // 不透明度（透射率 = 1 - opacity；透明灯罩 0.15 / 琥珀罩 0.45）
uniform float roughness = 0.01;      // 原材质 roughness（罩子都是 0.01~0.08）
uniform float specular = 1.0;        // 引擎 PBR 高光
uniform float refract = 0.020;       // 透镜折射偏移（屏幕 UV；灯罩鼓起比车玻璃厚，给大一点）
uniform float albedo_scale = 0.03;   // 罩子本体漫反射权重（透明罩几乎为 0；琥珀罩 0.35 保住熄灯时的琥珀色）
uniform vec3 emission_color = vec3(1.0);
uniform float emission_energy = 0.0; // CarLights 点亮时写（0 = 灭）
// GLB 的罩子透明度（0.35 透明罩 / 0.85 琥珀罩）：原来 alpha BLEND 时 emission 会被
// 混乘 alpha，现在 ALPHA = 1 了，按原 alpha 缩一下，点亮亮度才和改 shader 前一致
// （不缩的话 1.8 的 headlight_soft 会把整个灯罩打成一团死白）。
uniform float emission_scale = 1.0;

void fragment() {
    vec2 off = NORMAL.xy * refract;
    vec3 bg = texture(screen_tex, SCREEN_UV + off).rgb;
    // 菲涅尔：掠射角把透射压掉（灯罩边缘变反光）
    float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 5.0);
    float transmit = (1.0 - opacity) * (1.0 - 0.90 * f);
    EMISSION = bg * tint * transmit + emission_color * emission_energy * emission_scale;
    // 灯罩本体几乎不漫反射（GLB 的 albedo 是亮白 / 亮琥珀，直接当 ALBEDO 会糊成
    // 不透明的白罩子，实测 996 前灯整个糊死）：只留一点点窗面颜色（albedo_scale，
    // 透明罩 0.03 / 琥珀罩 0.35），反射交给 SPECULAR 的 PBR 高光。
    ALBEDO = tint * albedo_scale;
    ROUGHNESS = roughness;
    METALLIC = 0.0;
    SPECULAR = specular;
    ALPHA = 1.0;
}
