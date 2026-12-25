shader_type canvas_item;
render_mode unshaded, blend_mix;

// 雨天屏幕空间雨丝遮罩（WEATHERS 里配了 "rain" 的档位，例如 overcast）。
//
// RainOverlay（scripts/game/rain_overlay.gd）建一层 CanvasLayer（layer 5，HUD 在 10 之上）
// + 全屏 ColorRect，不建任何 3D 几何。这里只按 UV 画三层斜雨丝：
//   远层细 / 慢 / 淡，中层，近层粗 / 快 / 亮 —— 每层是一张「列 × 行」的格子，
//   每列按哈希决定横向错位与下落速度，格子里按哈希决定有没有雨丝；
//   雨丝像短划线：下端（头）最亮，往上渐隐。
uniform float intensity = 1.0;   // 雨量 0..1（= WEATHERS[id]["rain"]）
uniform float aspect = 1.7777;   // 视口宽 / 高（RainOverlay 随窗口更新）
uniform float slant = 0.16;      // 雨丝倾角：每下落 1 屏高，横向偏 slant 屏宽
uniform float speed = 1.0;       // 整体下落速度倍率
uniform vec4 rain_color : source_color = vec4(0.74, 0.80, 0.87, 1.0);
uniform float opacity = 0.46;    // 雨丝最大不透明度（乘 intensity）

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

float rain_layer(vec2 uv, float n_cols, float n_rows, float layer_spd, float seed, float width) {
	// 先做剪切：列为竖直方向、整列随高度倾斜（乘 aspect 让斜率与屏幕像素无关）
	vec2 p = vec2(uv.x * aspect - uv.y * aspect * slant, uv.y);
	float x = p.x * n_cols;
	float ci = floor(x);
	float hx = hash11(ci * 3.17 + seed * 11.3);
	// 列内横向轻微错位，避免整屏竖线对齐；width 以列宽为单位
	float fx = fract(x) - 0.5 - (hx - 0.5) * 0.45;
	float line = 1.0 - smoothstep(width * 0.25, width, abs(fx));
	// 下落：整列同速（随 hx 略异），每列相位错开
	float y = uv.y * n_rows - TIME * speed * layer_spd * (0.65 + 0.7 * hx) + hx * 17.0;
	float ri = floor(y);
	float fy = fract(y);
	// 只有一部分格子真的有雨丝；同列不同段亮度不同
	float h2 = hash11(ci * 12.9898 + ri * 78.233 + seed * 4.1);
	float alive = step(0.55, h2);
	float bright = mix(0.55, 1.0, hash11(ci * 27.1 + ri * 5.7 + seed));
	// 雨丝形状：下端（fy → 1）最亮、往上渐隐；格底再收一下防止硬切
	float streak = smoothstep(0.0, 0.85, fy) * (1.0 - smoothstep(0.88, 1.0, fy));
	return line * alive * bright * streak;
}

void fragment() {
	vec2 uv = UV;
	float a = 0.0;
	// 远层：细（~1.5 px）、慢、淡
	a += rain_layer(uv, 46.0, 16.0, 0.85, 1.0, 0.055) * 0.42;
	// 中层（~2 px）
	a += rain_layer(uv, 28.0, 11.0, 1.15, 2.0, 0.052) * 0.68;
	// 近层：粗（~3 px）、快、亮
	a += rain_layer(uv, 15.0, 8.0, 1.55, 3.0, 0.042) * 0.95;
	// 屏幕上下边缘淡出，避免雨丝在边界被切齐
	a *= smoothstep(0.0, 0.05, uv.y) * smoothstep(1.0, 0.95, uv.y);
	a = clamp(a, 0.0, 1.0) * clamp(intensity, 0.0, 1.0) * opacity;
	COLOR = vec4(rain_color.rgb, rain_color.a * a);
}
