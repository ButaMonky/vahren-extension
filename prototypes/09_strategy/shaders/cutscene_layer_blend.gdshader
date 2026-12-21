// 背後の色と前の色を混ぜ、透明な子画面でも色とアルファを正しく重ねる。
shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

uniform sampler2D backdrop : hint_screen_texture, filter_nearest, repeat_disable;
uniform int blend_mode = 1;
uniform bool mask_enabled = false;

#include "res://shaders/cutscene_mask_alpha.gdshaderinc"
#include "res://shaders/cutscene_outline_alpha.gdshaderinc"
#include "res://shaders/cutscene_object_filter_space.gdshaderinc"

void fragment() {
	vec4 front = apply_figure_outline(COLOR, UV, TEXTURE_PIXEL_SIZE.y);
	if (mask_enabled) {
		front *= layer_mask_alpha(UV);
	}
	vec4 back = texture(backdrop, SCREEN_UV);
	vec3 source = clamp(front.rgb / max(front.a, 0.00001), vec3(0.0), vec3(1.0));
	vec3 behind = clamp(back.rgb / max(back.a, 0.00001), vec3(0.0), vec3(1.0));
	vec3 mixed = min(source + behind, vec3(1.0));
	// 番号は Cuts.LAYER_BLENDS の並び（1 加算、2 減算、3 乗算、4 スクリーン、5〜12 はオーバーレイ〜差分）。
	if (blend_mode == 2) {
		mixed = max(behind - source, vec3(0.0));
	} else if (blend_mode == 3) {
		mixed = source * behind;
	} else if (blend_mode == 4) {
		mixed = source + behind - source * behind;
	} else if (blend_mode >= 5) {
		// オーバーレイ・比較(明)・比較(暗)・輝度・色差・陰影・明暗・差分は、スクリプトやグラデーションと同じ式（au2_blend）。
		mixed = clamp(au2_blend(vec4(source, 1.0), vec4(behind, 1.0), blend_mode).rgb, vec3(0.0), vec3(1.0));
	}
	// 背後が透明な分だけ元の色を残し、既にある背後の色は描画側で重ねる。
	COLOR = vec4(mix(front.rgb, mixed * front.a, back.a), front.a);
}
