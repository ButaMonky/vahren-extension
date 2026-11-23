// 固い物（城壁・家など）の形を、深度の絵に書く（ユニットが後ろに隠れたら影絵にするため）。
// 絵の色の代わりに、頂点の色（modulate）に詰めた奥行きを書く：r = 整数部分 / 255、g = 小数部分
shader_type canvas_item;
render_mode unshaded, blend_disabled;

void fragment() {
	vec4 t = texture(TEXTURE, UV);
	if (t.a < 0.5) {
		discard;
	}
	COLOR = vec4(COLOR.r, COLOR.g, 1.0, 1.0);
}
