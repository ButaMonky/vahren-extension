// 「ノイズ除去」（AviUtl2）。周り range 画素のうち、色の差がしきい値より小さい画素だけを平均する（輪郭は残る）。
// strength で元の色と混ぜる。range は物の画素で、描画面の画素へ直して渡す。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform float strength = 1.0;
uniform float range = 1.0;
uniform float threshold = 0.08;

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	int r = int(clamp(ceil(range), 1.0, 8.0));
	float stride = max(range / float(r), 1.0);
	vec4 total = vec4(0.0);
	float weight = 0.0;
	for (int y = -8; y <= 8; y++) {
		for (int x = -8; x <= 8; x++) {
			if (abs(x) > r || abs(y) > r) {
				continue;
			}
			vec4 s = texture(TEXTURE, UV + vec2(float(x), float(y)) * stride * TEXTURE_PIXEL_SIZE);
			vec4 d = abs(s - c);
			if (d.r + d.g + d.b + d.a <= threshold) {
				total += s;
				weight += 1.0;
			}
		}
	}
	vec4 calm = weight > 0.0 ? total / weight : c;
	COLOR = mix(c, calm, strength);
}
