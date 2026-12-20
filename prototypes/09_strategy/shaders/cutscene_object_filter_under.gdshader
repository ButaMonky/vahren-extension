// 物に付けたフィルタ用の重ね合わせ。いまの絵（TEXTURE）の下に under を敷く。どちらも透明度を掛けた色。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D under : filter_linear;

void fragment() {
	vec4 top = texture(TEXTURE, UV);
	vec4 below = texture(under, UV);
	COLOR = top + below * (1.0 - top.a);
}
