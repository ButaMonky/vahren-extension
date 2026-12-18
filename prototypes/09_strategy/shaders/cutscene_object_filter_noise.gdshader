// 物の色にノイズの模様を掛ける効果（AviUtl2 の「ノイズ」）と、ノイズの模様で絵を揺らす「揺らぎ」。
// mode 0：ノイズ。blend 0 は透明度、1 は明るさ、2 は赤・緑・青を別々の模様で掛ける。
//   模様 v（0〜1）を threshold で切り、strength（0〜2）倍の強さで掛ける。cleared なら全部 0 を掛ける。
// mode 1：揺らぎ。赤と緑の模様から、横・縦に最大 reach 画素ずらした所の色を持ってくる（物の範囲の中だけ、端で止める）。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://shaders/cutscene_object_filter_object_space.gdshaderinc"
#include "res://shaders/cutscene_object_filter_noise.gdshaderinc"

uniform int mode = 0;
uniform int blend = 0;
uniform float strength = 1.0;
uniform float threshold = 0.0;
uniform bool cleared = false;
uniform vec2 reach = vec2(0.0);

float shaped(float v) {
	if (threshold > 0.0) {
		v = clamp((v - threshold) / max(1.0 - threshold, 1e-6), 0.0, 1.0);
	}
	return clamp(1.0 - strength * (1.0 - v), 0.0, 1.0);
}

void fragment() {
	vec2 q = object_point(UV, TEXTURE_PIXEL_SIZE);
	vec2 pixel = rect_known() ? q - rect_min : q;
	if (mode == 1) {
		vec2 move = vec2(noise_at(pixel, 0.0), noise_at(pixel, 1.0)) * 2.0 - 1.0;
		vec2 from = q - move * reach;
		if (rect_known()) {
			from = clamp(from, rect_min + 0.5, rect_max - 0.5);
		}
		// 揺らすのは物の範囲の中だけ（外まで端の色で埋めない）。
		bool inside = !rect_known() || inside_object(q);
		COLOR = inside ? texture(TEXTURE, surface_uv(from, TEXTURE_PIXEL_SIZE)) : texture(TEXTURE, UV);
	} else {
		vec4 c = texture(TEXTURE, UV);
		if (blend == 2) {
			vec3 f = cleared ? vec3(0.0) : vec3(shaped(noise_at(pixel, 0.0)), shaped(noise_at(pixel, 1.0)), shaped(noise_at(pixel, 2.0)));
			COLOR = vec4(c.rgb * f, c.a);
		} else {
			float f = cleared ? 0.0 : shaped(noise_at(pixel, 0.0));
			COLOR = blend == 0 ? c * f : vec4(c.rgb * f, c.a);
		}
	}
}
