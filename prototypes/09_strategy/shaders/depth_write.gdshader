// UV.x に入っている地形の奥行き（地図の x + y）をRGBA8の深度面へ書く。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://shaders/battle_surface_depth.gdshaderinc"

void fragment() {
	COLOR = pack_battle_depth(UV.x);
}
