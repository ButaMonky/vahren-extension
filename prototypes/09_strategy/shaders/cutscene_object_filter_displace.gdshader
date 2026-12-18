// 図形の絵の濃さで、絵の画素の並びを動かす効果（AviUtl2 の「ディスプレイスメントマップ」）。
// 濃さ v（0〜1、反転なら 1 から引く）の所だけ、
// mode 0 は move だけずらし、1 は図形の中心から zoom 倍（横・縦）に広げ、2 は図形の中心のまわりに turn（ラジアン）回す。
// edge_clamp なら物の範囲の外から持ってくる所は端の色、そうでなければ透明。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://shaders/cutscene_object_filter_object_space.gdshaderinc"
#include "res://shaders/cutscene_object_filter_figure.gdshaderinc"

uniform int mode = 0;
uniform bool invert = false;
uniform vec2 move = vec2(0.0);
uniform vec2 zoom = vec2(0.0);
uniform float turn = 0.0;
uniform bool edge_clamp = false;

void fragment() {
	vec2 q = object_point(UV, TEXTURE_PIXEL_SIZE);
	float v = figure_mask(q);
	if (invert) {
		v = 1.0 - v;
	}
	vec2 from = q;
	if (mode == 0) {
		from = q - move * v;
	} else if (mode == 1) {
		from = center + (q - center) / max(vec2(1.0) + zoom * v, vec2(1e-3));
	} else {
		float a = -turn * v;
		vec2 d = q - center;
		from = center + vec2(cos(a) * d.x - sin(a) * d.y, sin(a) * d.x + cos(a) * d.y);
	}
	bool outside = false;
	if (rect_known()) {
		if (edge_clamp) {
			from = clamp(from, rect_min + 0.5, rect_max - 0.5);
		} else {
			outside = any(lessThan(from, rect_min)) || any(greaterThan(from, rect_max));
		}
	}
	// 動かすのは物の範囲の中だけ（境界色でも外までは埋めない）。
	if (rect_known() && !inside_object(q)) {
		COLOR = texture(TEXTURE, UV);
	} else {
		COLOR = outside ? vec4(0.0) : texture(TEXTURE, surface_uv(from, TEXTURE_PIXEL_SIZE));
	}
}
