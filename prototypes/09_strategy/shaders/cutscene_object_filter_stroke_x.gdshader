// 「縁取り」（AviUtl2）の1段目。横に radius（描画面の画素）まで見て、一番近い不透明な画素までの横の距離を R に入れる。
// 2段目（stroke）が縦にも見て、本当の距離にする。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform float radius = 1.0;

void fragment() {
	float best = 1.0;
	int taps = int(min(ceil(radius), 256.0));
	float stride = max(radius / float(max(taps, 1)), 1.0);
	if (texture(TEXTURE, UV).a > 0.5) {
		best = 0.0;
	} else {
		for (int i = 1; i <= 256; i++) {
			if (i > taps) {
				break;
			}
			float d = float(i) * stride;
			if (texture(TEXTURE, UV + vec2(d, 0.0) * TEXTURE_PIXEL_SIZE).a > 0.5
					|| texture(TEXTURE, UV - vec2(d, 0.0) * TEXTURE_PIXEL_SIZE).a > 0.5) {
				best = d / max(radius, 1.0);
				break;
			}
		}
	}
	COLOR = vec4(best, 0.0, 0.0, 1.0);
}
