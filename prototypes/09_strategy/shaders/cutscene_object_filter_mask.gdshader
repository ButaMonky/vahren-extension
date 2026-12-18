// 物の透明度に、図形などで作った濃さ（0〜1）を掛ける効果（AviUtl2 の「マスク」と「ワイプ」）。
// mode 0：図形の絵 figure を、物の画素で center に置き、angle だけ回し、figure_size の大きさにしたもの。
//   blur（物の画素）だけぼかす。図形の外は 0。
// mode 1：sweep_vertical なら上から下、そうでなければ左から右へ、progress（0〜1）だけ現れる。境目は blur だけぼかす。
// mode 2：時計の12時から右回りに progress だけ現れる。
// mode 3：どこも level。
// invert なら 1 から引く。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://shaders/cutscene_object_filter_object_space.gdshaderinc"

uniform int mode = 3;
uniform sampler2D figure : filter_linear, repeat_disable;
uniform vec2 center = vec2(0.0);
uniform float angle = 0.0;
uniform vec2 figure_size = vec2(1.0);
uniform vec2 blur = vec2(0.0);
uniform bool sweep_vertical = false;
uniform float progress = 1.0;
uniform float level = 1.0;
uniform bool invert = false;

float figure_at(vec2 local) {
	vec2 uv = local / max(figure_size, vec2(1e-6)) + 0.5;
	if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) {
		return 0.0;
	}
	return texture(figure, uv).a;
}

float figure_mask(vec2 q) {
	if (figure_size.x < 1e-3 || figure_size.y < 1e-3) {
		return 0.0;
	}
	vec2 v = q - center;
	float c = cos(angle);
	float s = sin(angle);
	// 時計回りに angle 回した図形なので、点を逆に回して図形の向きで見る。
	vec2 local = vec2(c * v.x + s * v.y, -s * v.x + c * v.y);
	if (max(blur.x, blur.y) < 0.5) {
		return figure_at(local);
	}
	// 円板の中に散らした点を、中心ほど重く混ぜる。
	float total = 0.0;
	float weight = 0.0;
	const int TAPS = 48;
	for (int i = 0; i < TAPS; i++) {
		float r = sqrt((float(i) + 0.5) / float(TAPS));
		float a = float(i) * 2.39996323;
		float w = exp(-2.0 * r * r);
		total += figure_at(local + vec2(cos(a), sin(a)) * r * blur) * w;
		weight += w;
	}
	return total / weight;
}

void fragment() {
	vec2 q = object_point(UV, TEXTURE_PIXEL_SIZE);
	float m = level;
	if (mode == 0) {
		m = figure_mask(q);
	} else if ((mode == 1 || mode == 2) && rect_known()) {
		vec2 size = rect_max - rect_min;
		if (mode == 1) {
			float t = sweep_vertical ? (q.y - rect_min.y) / size.y : (q.x - rect_min.x) / size.x;
			float b = max(blur.x, 0.0) / (sweep_vertical ? size.y : size.x);
			float edge = progress * (1.0 + 2.0 * b) - b;
			m = b > 0.0 ? clamp((edge - t) / (2.0 * b) + 0.5, 0.0, 1.0) : step(t, edge);
		} else {
			vec2 v = q - (rect_min + rect_max) * 0.5;
			float turn = fract(atan(v.x, -v.y) / 6.28318531 + 1.0);
			float b = max(blur.x, 0.0) / (6.28318531 * max(length(v), 1.0));
			float edge = progress * (1.0 + 2.0 * b) - b;
			m = b > 0.0 ? clamp((edge - turn) / (2.0 * b) + 0.5, 0.0, 1.0) : step(turn, edge);
		}
	}
	if (invert) {
		m = 1.0 - m;
	}
	COLOR = texture(TEXTURE, UV) * clamp(m, 0.0, 1.0);
}
