// 地形の「深度の絵」を書く。UV.x に入っている奥行き（地図の x + y）を、色の R（整数部分）と G（小数部分）に入れる。
// B = 1 は「ここに地形がある」という印。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

void fragment() {
	float d = UV.x;
	COLOR = vec4(floor(d) / 255.0, fract(d), 1.0, 1.0);
}
