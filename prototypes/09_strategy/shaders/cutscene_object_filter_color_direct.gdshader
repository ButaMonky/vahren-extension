// 元の CanvasItem 描画で、同じ標準色調補正を RGB にだけ適用する。
shader_type canvas_item;
render_mode blend_mix;

#include "res://shaders/cutscene_object_filter_color_math.gdshaderinc"

varying vec4 source_ink;

void vertex() {
	source_ink = COLOR;
}

void fragment() {
	vec4 source = texture(TEXTURE, UV);
	COLOR = vec4(cutscene_standard_grade_rgb(source.rgb * source_ink.rgb), source.a * source_ink.a);
}
