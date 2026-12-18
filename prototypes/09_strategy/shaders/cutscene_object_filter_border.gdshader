// 「境界ぼかし」（AviUtl2）。物の縁から内側へ、範囲の幅で透明から不透明へなめらかにする。
// mode 0：物の今の四角い範囲から測る。mode 1（透明度の境界をぼかす）：透明な所との境目から測る（blurred はぼかした絵）。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://shaders/cutscene_object_filter_object_space.gdshaderinc"

uniform int mode = 0;
uniform sampler2D blurred : filter_linear;
// 物の画素での縦横の範囲。
uniform vec2 reach = vec2(0.0);

void fragment() {
	vec4 source = texture(TEXTURE, UV);
	float keep = 1.0;
	if (mode == 1) {
		keep = clamp((texture(blurred, UV).a - 0.5) * 2.0, 0.0, 1.0);
	} else if (rect_known()) {
		vec2 q = object_point(UV, TEXTURE_PIXEL_SIZE);
		vec2 gap = min(q - rect_min, rect_max - q);
		float fx = reach.x > 0.0 ? clamp(gap.x / reach.x, 0.0, 1.0) : 1.0;
		float fy = reach.y > 0.0 ? clamp(gap.y / reach.y, 0.0, 1.0) : 1.0;
		keep = fx * fy;
	}
	COLOR = source * keep;
}
