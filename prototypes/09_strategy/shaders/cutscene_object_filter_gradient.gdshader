// 「グラデーション」（AviUtl2）。物の上に開始色から終了色への色を、合成モードで重ねる（物の外には出ない）。
// 位置は物の画素で決まる（中心は物の中心からの X・Y）。角度 0 で上が開始色・下が終了色。
// 形状（並びは本体と同じ）：0 線形（中心を境に幅の範囲で変わる）、1 円形（中心が開始色、幅で終了色）、
//   2 矩形（中心からの |縦|＋|横| が幅で終了色）、3 凸形（中心の線から幅で終了色）、4 円錐形（中心の周りを一周）。
//   円錐形のほかは、変わり方を端でなめらかにする（3t²−2t³）。
// パターン画像があれば、色はその横一列から取る。
// 合成モード（並びは本体と同じ）：0 通常、1 加算、2 減算、3 乗算、4 スクリーン、5 オーバーレイ、6 比較(明)、
//   7 比較(暗)、8 輝度、9 色差、10 陰影、11 明暗、12 差分。重ねる色に強さを掛けてから合成する。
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

// 0〜1 になめらかに上がる形（端で傾きが 0）。
float rise(float v) {
	v = clamp(v, 0.0, 1.0);
	return v * v * (3.0 - 2.0 * v);
}

void fragment() {
	vec4 source = texture(TEXTURE, UV);
	vec2 pixel = UV / TEXTURE_PIXEL_SIZE;
	vec2 p = to_object_x * pixel.x + to_object_y * pixel.y + to_object_origin - center;
	float turn = radians(angle);
	// n は角度の向きで開始色の側（角度 0 で上）、m はそれと直角（角度 0 で右）。
	vec2 n = vec2(sin(turn), -cos(turn));
	vec2 m = vec2(cos(turn), sin(turn));
	float w = shape == 0 ? width + 1.0 : width;
	float t = 0.0;
	if (shape == 0) {
		t = 1.0 - rise((dot(p, n) + w * 0.5) / w);
	} else if (shape == 1) {
		t = rise(length(p) / w);
	} else if (shape == 2) {
		t = 1.0 - rise((w - abs(dot(p, n)) - abs(dot(p, m))) / w);
	} else if (shape == 3) {
		t = 1.0 - rise((w - abs(dot(p, n))) / w);
	} else if (shape == 4) {
		t = atan(dot(p, -n), dot(p, m)) / (2.0 * PI) + 0.5;
	}
	vec4 over;
	if (use_pattern) {
		over = texture(pattern, vec2(t, 0.5));
		over.rgb *= over.a;
	} else {
		over = au2_ramp(start_color, end_color, t, interpolation);
	}
	if (over.a < 0.001) {
		COLOR = source;
	} else {
		COLOR = au2_atop(au2_blend(over, source, blend_mode) * (strength / 100.0), source);
	}
}
