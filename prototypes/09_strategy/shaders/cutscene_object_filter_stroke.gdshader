// 「縁取り」（AviUtl2）の2段目。1段目（distance）の横の距離と縦の距離から、一番近い不透明な画素までの距離を出し、
// radius の内側を縁の色（パターン画像があればその色）で塗って、元の絵をその上に重ねる。
// soft は縁の外側をぼかす幅（描画面の画素）。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://shaders/cutscene_object_filter_object_space.gdshaderinc"

uniform sampler2D distance : filter_nearest;
uniform sampler2D pattern : repeat_enable, filter_linear;
uniform bool use_pattern = false;
uniform vec2 pattern_size = vec2(1.0);
uniform float radius = 1.0;
uniform float soft = 0.0;
uniform vec3 tint = vec3(0.0);

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	int taps = int(min(ceil(radius), 256.0));
	float stride = max(radius / float(max(taps, 1)), 1.0);
	float best = 1e9;
	for (int i = -256; i <= 256; i++) {
		if (abs(i) > taps) {
			continue;
		}
		float dy = float(i) * stride;
		float dx = texture(distance, UV + vec2(0.0, dy) * TEXTURE_PIXEL_SIZE).r;
		if (dx < 1.0) {
			float px = dx * max(radius, 1.0);
			best = min(best, sqrt(px * px + dy * dy));
		}
	}
	float a = 0.0;
	if (radius > 0.0 && best < 1e8) {
		a = soft > 0.0 ? clamp((radius - best) / soft, 0.0, 1.0) : step(best, radius);
	}
	vec3 rim = tint;
	if (use_pattern) {
		vec2 q = object_point(UV, TEXTURE_PIXEL_SIZE);
		vec4 p = texture(pattern, q / pattern_size);
		rim = p.a > 0.0 ? p.rgb / p.a : vec3(0.0);
		a *= p.a;
	}
	// 元の絵（透明度を掛けた色）を縁の上に重ねる。
	COLOR = c + vec4(rim * a, a) * (1.0 - c.a);
}
