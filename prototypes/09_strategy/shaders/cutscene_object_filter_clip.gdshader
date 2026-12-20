// 「サイズ固定」。物の元の大きさの外へ広がった分を消す。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://shaders/cutscene_object_filter_object_space.gdshaderinc"

void fragment() {
	COLOR = inside_object(object_point(UV, TEXTURE_PIXEL_SIZE)) ? texture(TEXTURE, UV) : vec4(0.0);
}
