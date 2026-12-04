// 演出のフィルタの「生成」：塗り（mode 0）・リニアワイプ（mode 1）・フラクタルノイズ（mode 2）。
shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://shaders/cutscene_filter_noise.gdshaderinc"

uniform int mode = 0;
uniform vec4 fill : source_color = vec4(1.0);
uniform bool keep_alpha = false;
uniform bool behind = false; // 塗りを今の絵の下に敷く
// リニアワイプ：completion 0〜1 だけ消す。angle は消える向き（度、0 で上から）。feather は境目のぼかし（px）。
uniform float completion = 0.0;
uniform float angle = 0.0;
uniform float feather = 0.0;
// ノイズ
uniform float noise_size = 64.0;
uniform float contrast = 100.0;
uniform float brightness = 0.0;
uniform float seed = 0.0;
uniform float evolution = 0.0;
uniform int complexity = 4;
uniform bool multiply = false;

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec2 size = 1.0 / TEXTURE_PIXEL_SIZE;
	vec2 pos = UV * size;
	if (mode == 0) {
		if (behind) {
			float a = c.a + fill.a * (1.0 - c.a);
			COLOR = a > 0.0001 ? vec4((c.rgb * c.a + fill.rgb * fill.a * (1.0 - c.a)) / a, a) : vec4(0.0);
		} else {
			COLOR = vec4(fill.rgb, keep_alpha ? c.a * fill.a : fill.a);
		}
	} else if (mode == 1) {
		float a = radians(angle);
		vec2 dir = vec2(sin(a), -cos(a));
		// 消える側（dir の反対側の端）から completion の割合まで消す。
		vec2 half_size = size * 0.5;
		float extent = abs(dir.x) * half_size.x + abs(dir.y) * half_size.y;
		// s は消え始める端で +extent、反対の端で -extent。
		float s = dot(pos - half_size, dir);
		float edge = extent - completion * 2.0 * extent;
		float keep = feather > 0.0 ? 1.0 - smoothstep(edge - feather * 0.5, edge + feather * 0.5, s) : (s < edge ? 1.0 : 0.0);
		COLOR = vec4(c.rgb, c.a * keep);
	} else {
		float n = fx_fractal(pos / max(noise_size, 1.0), evolution, seed, complexity);
		n = (n - 0.5) * (contrast / 100.0) + 0.5 + brightness / 100.0;
		n = clamp(n, 0.0, 1.0);
		if (multiply) {
			COLOR = vec4(c.rgb * n, c.a);
		} else {
			COLOR = vec4(vec3(n), keep_alpha ? c.a : 1.0);
		}
	}
}
