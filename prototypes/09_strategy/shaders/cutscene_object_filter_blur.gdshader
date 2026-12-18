// 物に付けたフィルタ用の一方向のぼかし。入力も出力も透明度を掛けた色なので、そのまま平均してよい。
// radius（画素）までを読み、ガウスの重み（半径の約 1/2.5 を標準偏差）で混ぜる。読む点は片側 48 まで。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform vec2 direction = vec2(1.0, 0.0);
uniform float radius = 0.0;
// 「ぼかし」の光の強さ（0〜60）。明るい点ほど重く混ぜ、明るい所が広がって光って見える。
uniform float light = 0.0;

float bright_weight(vec4 c) {
	if (light <= 0.0 || c.a <= 0.0) {
		return 1.0;
	}
	float y = dot(c.rgb / c.a, vec3(0.299, 0.587, 0.114));
	return 1.0 + light / 6.0 * y * y * y;
}

void fragment() {
	if (radius < 0.5) {
		COLOR = texture(TEXTURE, UV);
	} else {
		int taps = int(min(ceil(radius), 48.0));
		float step_px = radius / float(taps);
		float sigma = max(radius / 2.5, 0.5);
		vec2 step_uv = direction * TEXTURE_PIXEL_SIZE * step_px;
		vec4 center = texture(TEXTURE, UV);
		float first = bright_weight(center);
		vec4 total = center * first;
		float weight_sum = first;
		for (int i = 1; i <= taps; i++) {
			float d = float(i) * step_px;
			float w = exp(-0.5 * d * d / (sigma * sigma));
			vec4 a = texture(TEXTURE, UV + step_uv * float(i));
			vec4 b = texture(TEXTURE, UV - step_uv * float(i));
			float wa = w * bright_weight(a);
			float wb = w * bright_weight(b);
			total += a * wa + b * wb;
			weight_sum += wa + wb;
		}
		COLOR = total / weight_sum;
	}
}
