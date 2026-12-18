// 簡易変形（AviUtl2 に付いているスクリプトと同じ考え方）。元の物の四隅（左上・右上・右下・左下）を
// corner_a〜corner_d（物の画素）へ動かし、間は縦横に一様に分けて引き伸ばす（分割を細かくした極限の、
// 双線形の写し方）。四角の外は透明。rect_min〜rect_max は変形前の物の範囲。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://shaders/cutscene_object_filter_object_space.gdshaderinc"

uniform vec2 corner_a = vec2(0.0);
uniform vec2 corner_b = vec2(0.0);
uniform vec2 corner_c = vec2(0.0);
uniform vec2 corner_d = vec2(0.0);

float cross2(vec2 a, vec2 b) {
	return a.x * b.y - a.y * b.x;
}

bool unit(vec2 uv) {
	return uv.x >= -0.0005 && uv.x <= 1.0005 && uv.y >= -0.0005 && uv.y <= 1.0005;
}

// p が a + u(b-a) + v(d-a) + uv(a-b+c-d) になる (u, v)。見つからなければ (-1, -1)。
vec2 inverse_bilinear(vec2 p) {
	vec2 e = corner_b - corner_a;
	vec2 f = corner_d - corner_a;
	vec2 g = corner_a - corner_b + corner_c - corner_d;
	vec2 h = p - corner_a;
	float k2 = cross2(g, f);
	float k1 = cross2(e, f) + cross2(h, g);
	float k0 = cross2(h, e);
	if (abs(k2) < 1e-4) {
		if (abs(k1) < 1e-6) {
			return vec2(-1.0);
		}
		float v = -k0 / k1;
		float below = e.x + g.x * v;
		float u = abs(below) > 1e-6 ? (h.x - f.x * v) / below : (h.y - f.y * v) / (e.y + g.y * v);
		return vec2(u, v);
	}
	float w = k1 * k1 - 4.0 * k0 * k2;
	if (w < 0.0) {
		return vec2(-1.0);
	}
	w = sqrt(w);
	float half_k2 = 0.5 / k2;
	vec2 found = vec2(-1.0);
	for (int i = 0; i < 2; i++) {
		float v = (-k1 + (i == 0 ? -w : w)) * half_k2;
		float below = e.x + g.x * v;
		float other = e.y + g.y * v;
		float u = abs(below) >= abs(other) ? (h.x - f.x * v) / below : (h.y - f.y * v) / other;
		if (unit(vec2(u, v)) && !unit(found)) {
			found = vec2(u, v);
		}
	}
	return found;
}

void fragment() {
	vec2 q = object_point(UV, TEXTURE_PIXEL_SIZE);
	vec2 uv = inverse_bilinear(q);
	if (!rect_known() || !unit(uv)) {
		COLOR = vec4(0.0);
	} else {
		vec2 from = clamp(rect_min + clamp(uv, 0.0, 1.0) * (rect_max - rect_min), rect_min + 0.5, rect_max - 0.5);
		COLOR = texture(TEXTURE, surface_uv(from, TEXTURE_PIXEL_SIZE));
	}
}
