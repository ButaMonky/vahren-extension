// 固い物（城壁・家など）の形を、深度の絵に書く（ユニットが後ろに隠れたら影絵にするため）。
// 絵の色の代わりに、頂点の色（modulate）に詰めた奥行きを書く：r = 整数部分 / 255、g = 小数部分、b = 1
// b が 0.5 の物（固い箱）は、r,g に手前の角 (x1, y1) / 255 が入っている。画面の縦の列ごとに、
// 箱の手前の2つの面（y = y1 の面と x = x1 の面）のどちらかの奥行きを求めて書く。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform vec2 off = vec2(0.0);   // 地図の (0,0) の画面の位置
uniform float hw = 16.0;         // マスの横幅の半分
uniform float bias = 16.0;       // 深度の絵に書く値を正の数にするための足し算

varying vec2 world_pos;
varying vec4 packed;   // 頂点の色（fragment の COLOR には絵の色が掛かってしまうので、ここで受け取る）

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	packed = COLOR;
}

void fragment() {
	vec4 t = texture(TEXTURE, UV);
	if (t.a < 0.5) {
		discard;
	}
	if (packed.b < 0.75) {
		float x1 = floor(packed.r * 255.0 + 0.5);
		float y1 = floor(packed.g * 255.0 + 0.5);
		float u = (world_pos.x - off.x) / hw;          // = 地図の x - y
		float d = min(u + 2.0 * y1, 2.0 * x1 - u) + bias;
		float fl = floor(d);
		COLOR = vec4(fl / 255.0, d - fl, 1.0, 1.0);
	} else {
		COLOR = vec4(packed.r, packed.g, 1.0, 1.0);
	}
}
