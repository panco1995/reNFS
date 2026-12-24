shader_type spatial;
render_mode blend_mix, cull_disabled, diffuse_burley, specular_schlick_ggx;

// 车窗玻璃（风挡 / 侧窗；CarModel._apply_glass_shader 把 GLB 的
// Glass_Windscreen / Glass_Tinted_Auto 换成这个材质，参数从原 StandardMaterial3D 读）。
//
// GLB 的 KHR_materials_transmission / KHR_materials_ior 在 StandardMaterial3D 里没有
// 对应项：之前是双面 alpha BLEND —— 背景按 (1-alpha) 线性混进来，反射也被 alpha
// 削掉（alpha 0.58~0.72），玻璃像一带反光的染色塑料，也没有折射。
//
// 这里跟 water.gdshader 一样拿屏幕纹理手动合成：
// 1. 透射：背景（屏幕纹理）按观察空间法线在屏幕上的投影做小偏移（薄玻璃折射
//    近似，车玻璃是 3~5 mm 薄片，偏移只有几像素），乘透过率 (1 - alpha) 与玻璃
//    本色，走 EMISSION（背景是已渲染好的颜色，不再受光）。
// 2. 反射 / 高光：交给引擎 PBR（roughness / SPECULAR 由原材质给）。**ALPHA = 1**
//    手动合成，反射不再被 alpha 削弱 —— 这是换 shader 最大的观感差别。
// 3. 掠射角按菲涅尔把透射压下去：侧看车窗更偏反光、更看不到内饰。
// 4. 灯罩（Headlight_ClearLens / Indicator_Amber）不走这里：CarLights 要按通道改
//    它们的 emission，仍是 StandardMaterial3D。
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(0.129, 0.157, 0.192); // GLB 玻璃本色
uniform float opacity = 0.64;        // GLB baseColor alpha：不透明度（透射率 = 1 - opacity）
uniform float roughness = 0.03;      // 原材质 roughness（GT1 0.02~0.03 / 其它 0.09）
uniform float specular = 1.0;        // 原材质 metallic_specular（GLB specularFactor 1.6~1.7 的近似上限）
uniform float refract = 0.008;       // 折射偏移（屏幕 UV 单位；车玻璃是薄片，只做轻微扭曲）

void fragment() {
    // 薄玻璃折射：观察空间法线投影到屏幕 → 偏移；正对时（NORMAL.xy ≈ 0）几乎为零，
    // 曲面边缘 / 侧窗斜看时偏移最大。**不要按距离放大**：座舱机位里风挡离相机只有
    // 0.3 m，按 1/dist 缩放会把偏移放大到 0.2 UV，采到仪表盘 / 车身的像素（实测）。
    vec2 off = NORMAL.xy * refract;
    vec3 bg = texture(screen_tex, SCREEN_UV + off).rgb;
    // 菲涅尔：掠射角把透射压掉（边缘变反光）
    float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 5.0);
    float transmit = (1.0 - opacity) * (1.0 - 0.85 * f);
    EMISSION = bg * transmit;
    ALBEDO = tint;
    ROUGHNESS = roughness;
    METALLIC = 0.0;
    SPECULAR = specular;
    ALPHA = 1.0;
}
