// 「グラデーション」（AviUtl2）。物の上に開始色から終了色への色を、合成モードで重ねる（物の外には出ない）。
// 位置は物の画素で決まる（中心が物の中心からの X・Y、角度 0 で上が開始色・下が終了色）。
// 形状：0 線形（中心を境に幅の範囲で変わる）、1 円形（中心から幅で終了色）、2 円錐形（中心の周りを一周）、
//       3 矩形、4 凸形（ひし形）。パターン画像があれば、色はその横一列から取る。
// 合成モード：0 通常、1 加算、2 減算、3 乗算、4 スクリーン、5 オーバーレイ、6 比較(明)、7 比較(暗)、
//       8 陰影（ソフトライト）、9 明暗（ハードライト）、10 差分、11 輝度（重ねる色の明るさだけを使う）。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://shaders/cutscene_object_filter_space.gdshaderinc"

uniform float strength = 100.0;
uniform vec2 center = vec2(0.0);
uniform float angle = 0.0;
uniform float width = 100.0;
uniform int blend_mode = 0;
uniform int shape = 0;
uniform int interpolation = 0;
uniform vec4 start_color = vec4(1.0);
uniform vec4 end_color = vec4(1.0, 1.0, 1.0, 0.0);
uniform bool use_pattern = false;
uniform sampler2D pattern : filter_linear, repeat_enable;
// 描画面の画素から物の画素へ（列 x・y・原点）。
uniform vec2 to_object_x = vec2(1.0, 0.0);
uniform vec2 to_object_y = vec2(0.0, 1.0);
uniform vec2 to_object_origin = vec2(0.0);

vec3 overlay(vec3 b, vec3 s) {
	return mix(2.0 * b * s, 1.0 - 2.0 * (1.0 - b) * (1.0 - s), step(0.5, b));
}

vec3 mixed_color(vec3 b, vec3 s) {
	if (blend_mode == 1) return b + s;
	if (blend_mode == 2) return b - s;
	if (blend_mode == 3) return b * s;
	if (blend_mode == 4) return 1.0 - (1.0 - b) * (1.0 - s);
	if (blend_mode == 5) return overlay(b, s);
	if (blend_mode == 6) return max(b, s);
	if (blend_mode == 7) return min(b, s);
	if (blend_mode == 8) return mix(2.0 * b * s + b * b * (1.0 - 2.0 * s), sqrt(b) * (2.0 * s - 1.0) + 2.0 * b * (1.0 - s), step(0.5, s));
	if (blend_mode == 9) return overlay(s, b);
	if (blend_mode == 10) return abs(b - s);
	if (blend_mode == 11) {
		vec3 v = to_space(b, 0);
		return from_space(vec3(luma(s), v.yz), 0);
	}
	return s;
}

void fragment() {
	vec4 source = texture(TEXTURE, UV);
	if (source.a <= 0.0) {
		COLOR = vec4(0.0);
	} else {
		vec3 c = source.rgb / source.a;
		vec2 pixel = UV / TEXTURE_PIXEL_SIZE;
		vec2 q = to_object_x * pixel.x + to_object_y * pixel.y + to_object_origin - center;
		float turn = radians(angle);
		// 角度の向きに回した座標（d.y が下向き）。
		vec2 d = vec2(cos(turn) * q.x + sin(turn) * q.y, -sin(turn) * q.x + cos(turn) * q.y);
		float w = max(width, 0.0001);
		float t = 0.0;
		if (shape == 0) {
			t = d.y / w + 0.5;
		} else if (shape == 1) {
			t = length(d) / w;
		} else if (shape == 2) {
			t = fract(atan(d.x, -d.y) / (2.0 * PI));
		} else if (shape == 3) {
			t = max(abs(d.x), abs(d.y)) / w;
		} else {
			t = (abs(d.x) + abs(d.y)) / w;
		}
		vec4 over = use_pattern ? texture(pattern, vec2(t, 0.5)) : blend_colors(start_color, end_color, clamp(t, 0.0, 1.0), interpolation);
		float amount = over.a * strength / 100.0;
		c = clamp(mix(c, clamp(mixed_color(c, over.rgb), vec3(0.0), vec3(1.0)), amount), vec3(0.0), vec3(1.0));
		COLOR = vec4(c * source.a, source.a);
	}
}
