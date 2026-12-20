// 「境界ぼかし」（AviUtl2）。
// mode 0：物の今の四角い範囲の縁から測る。縦・横それぞれ、縁からの距離を範囲で割った u（0〜1）から
//   f＝1−(3u²−2u³)（縁で 1、範囲より内側で 0）を作り、残す割合は 1−√(fx²＋fy²)。
// mode 1（透明度の境界をぼかす）：透明度だけを幅 2×範囲＋1 の箱で縦横にぼかした値 A（blurred）を使い、
//   残す割合は clamp(2×A×元の透明度−1)。
// どちらも色と透明度にその割合を掛ける。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://shaders/cutscene_object_filter_object_space.gdshaderinc"

uniform int mode = 0;
uniform sampler2D blurred : filter_linear;
// 物の画素での横・縦の範囲（整数）。
uniform vec2 reach = vec2(0.0);

float fade(float gap, float r) {
	if (r <= 0.0) {
		return 0.0;
	}
	float u = clamp(gap / r, 0.0, 1.0);
	return 1.0 - u * u * (3.0 - 2.0 * u);
}

void fragment() {
	vec4 source = texture(TEXTURE, UV);
	float keep = 1.0;
	if (mode == 1) {
		keep = clamp(2.0 * texture(blurred, UV).a * source.a - 1.0, 0.0, 1.0);
	} else if (rect_known()) {
		vec2 q = object_point(UV, TEXTURE_PIXEL_SIZE);
		vec2 gap = min(q - rect_min, rect_max - q);
		vec2 f = vec2(fade(gap.x, reach.x), fade(gap.y, reach.y));
		keep = max(1.0 - length(f), 0.0);
	}
	COLOR = source * keep;
}
