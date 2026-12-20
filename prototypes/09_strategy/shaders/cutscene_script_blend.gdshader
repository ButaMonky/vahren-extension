// スクリプト制御の仮想バッファ・キャッシュに描くときの合成モード（#2673 段階2d）。
// すでに描いてある絵（BackBufferCopy で写した下の絵）を読んで、AviUtl2 の合成（au2_blend、13種）で重ねる。
// 加算・減算・乗算は Godot の描き方で済むので、このシェーダーは使わない。
// モード：0 通常、1 加算、2 減算、3 乗算、4 スクリーン、5 オーバーレイ、6 比較(明)、7 比較(暗)、8 輝度、9 色差、10 陰影、11 明暗、12 差分。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://shaders/cutscene_object_filter_space.gdshaderinc"

uniform sampler2D under_picture : hint_screen_texture, filter_nearest;
uniform int blend_mode = 0;

void fragment() {
	// COLOR は「絵の色 × 頂点の色」（透明度は掛けていない）。透明度を掛けた値にして混ぜる。
	vec4 under = texture(under_picture, SCREEN_UV);
	vec4 over = vec4(COLOR.rgb * COLOR.a, COLOR.a);
	vec4 mixed = au2_blend(over, under, blend_mode);
	COLOR = vec4(mixed.rgb + under.rgb * (1.0 - over.a), over.a + under.a * (1.0 - over.a));
}
