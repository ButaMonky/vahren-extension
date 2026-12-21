// 背景・テキスト・窓をフィルタ効果なしで直接描くときの合成モード（オーバーレイ〜差分）。
// 背後の色を読み、物の出力（cutscene_layer_blend）と同じ式（au2_blend）で混ぜて、透明さの分だけ重ねる。
// 番号は Cuts.LAYER_BLENDS の並び（5 オーバーレイ、6 比較(明)、7 比較(暗)、8 輝度、9 色差、10 陰影、11 明暗、12 差分）。
shader_type canvas_item;
render_mode unshaded;

#include "res://shaders/cutscene_object_filter_space.gdshaderinc"

uniform sampler2D behind : hint_screen_texture, filter_nearest, repeat_disable;
uniform int blend_mode = 5;

void fragment() {
	vec3 d = texture(behind, SCREEN_UV).rgb;
	vec3 mixed = au2_blend(vec4(COLOR.rgb, 1.0), vec4(d, 1.0), blend_mode).rgb;
	COLOR = vec4(clamp(mixed, vec3(0.0), vec3(1.0)), COLOR.a);
}
