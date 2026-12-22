// 作品のシェーダー（#2673 段階6d）の入力を作る時の写し。色も透明度も変えずに書く。
shader_type canvas_item;
render_mode blend_disabled, unshaded;

// 子画面に描いた絵（色に不透明度を掛けた値）を、掛けていない値に戻す。
uniform bool unpremultiply = false;

void fragment() {
	if (unpremultiply) {
		COLOR.rgb = COLOR.a > 0.0 ? min(COLOR.rgb / COLOR.a, vec3(1.0)) : vec3(0.0);
	}
}
