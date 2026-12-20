// 物に付けたフィルタ効果の前段。縁取りを付けた絵を一枚にまとめ、後の効果が縁取りにもかかるようにする。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://shaders/cutscene_outline_alpha.gdshaderinc"

void fragment() {
	COLOR = apply_figure_outline(COLOR, UV, TEXTURE_PIXEL_SIZE.y);
}
