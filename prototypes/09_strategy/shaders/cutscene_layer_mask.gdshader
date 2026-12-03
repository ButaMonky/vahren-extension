// 透明な描画面をまとめて切り抜く。色とアルファを同じ割合で落として重ね順を保つ。
shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "res://shaders/cutscene_mask_alpha.gdshaderinc"

void fragment() {
	COLOR *= layer_mask_alpha(UV);
}
