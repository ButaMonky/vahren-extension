// 部分フィルタ・周辺ボケ光量の最後の段。効果を掛ける前の絵（original）と、効果を掛けた絵（TEXTURE）を、
// 図形の濃さ（マスク）で混ぜる。図形の置き方は「マスク」と同じ（物の画素で center に置き、angle だけ回す）。
// over が偽（部分フィルタ）：マスクの所だけ効果を掛けた絵に替える。
// over が真（周辺ボケ光量）：効果を掛けた絵をマスクで切り抜き、元の絵の上に重ねる（AviUtl2 のフレームバッファを読んで上に描く台本と同じ考え方）。
// level は重ねる濃さ（物の透明度）。invert ならマスクを反転する。色はどちらも透明度を掛けた色。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://shaders/cutscene_object_filter_object_space.gdshaderinc"

#include "res://shaders/cutscene_object_filter_figure.gdshaderinc"

uniform sampler2D original : filter_linear;
uniform bool invert = false;
uniform bool over = false;
uniform float level = 1.0;
uniform bool whole = false;

void fragment() {
	vec2 q = object_point(UV, TEXTURE_PIXEL_SIZE);
	float m = whole ? 1.0 : figure_mask(q);
	if (invert) {
		m = 1.0 - m;
	}
	m = clamp(m, 0.0, 1.0) * clamp(level, 0.0, 1.0);
	vec4 done = texture(TEXTURE, UV);
	vec4 base = texture(original, UV);
	if (over) {
		vec4 top = done * m;
		COLOR = top + base * (1.0 - top.a);
	} else {
		COLOR = mix(base, done, m);
	}
}
