// 「枠線」（AviUtl2）。物の範囲を X・Y だけ広げた角丸の四角（outer_min〜outer_max）の内側に、
// 幅 line_width の枠を描き、絵の上へ重ねる。枠の色は tint、パターン画像があればその色。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://shaders/cutscene_object_filter_object_space.gdshaderinc"

uniform vec2 outer_min = vec2(0.0);
uniform vec2 outer_max = vec2(0.0);
uniform float line_width = 10.0;
uniform float corner = 0.0;
uniform vec3 tint = vec3(1.0);
uniform sampler2D pattern : repeat_enable, filter_linear;
uniform bool use_pattern = false;
uniform vec2 pattern_size = vec2(1.0);

// 角丸の四角の符号付き距離（内側が負）。
float rounded_box(vec2 q) {
	vec2 middle = (outer_min + outer_max) * 0.5;
	vec2 half_size = (outer_max - outer_min) * 0.5;
	float r = min(corner, min(half_size.x, half_size.y));
	vec2 d = abs(q - middle) - half_size + r;
	return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - r;
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec2 q = object_point(UV, TEXTURE_PIXEL_SIZE);
	float a = 0.0;
	if (outer_max.x > outer_min.x && outer_max.y > outer_min.y && line_width > 0.0) {
		float sd = rounded_box(q);
		float edge = 0.5 / object_scale();
		a = clamp(0.5 - sd / max(edge * 2.0, 1e-6), 0.0, 1.0) * clamp((sd + line_width) / max(edge * 2.0, 1e-6) + 0.5, 0.0, 1.0);
	}
	vec3 rim = tint;
	if (use_pattern && a > 0.0) {
		vec4 p = texture(pattern, (q - outer_min) / pattern_size);
		rim = p.a > 0.0 ? p.rgb / p.a : vec3(0.0);
		a *= p.a;
	}
	// 枠を絵の上に重ねる。
	COLOR = vec4(rim * a, a) + c * (1.0 - a);
}
