// 物に付けたフィルタ用の一方向のぼかし。入力も出力も透明度を掛けた色なので、そのまま平均してよい。
// radius（画素）までを読み、ガウスの重み（半径の約 1/2.5 を標準偏差）で混ぜる。読む点は片側 48 まで。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform vec2 direction = vec2(1.0, 0.0);
uniform float radius = 0.0;
// 「ぼかし」の光の強さ（0〜60）。明るい点ほど重く混ぜ、明るい所が広がって光って見える。
uniform float light = 0.0;
// 「発光」の拡散速度から決まる、外側の光の広がり（0 なら1つのガウス）。広がりを σ×(1＋k×halo)（k＝0〜3）の
// 4つのガウスを同じ量ずつ足した形にして、遠くまで薄く光が伸びるようにする。
uniform float halo = 0.0;

float kernel(float d, float sigma) {
	if (halo <= 0.0) {
		return exp(-0.5 * d * d / (sigma * sigma));
	}
	float w = 0.0;
	for (int k = 0; k < 4; k++) {
		float s = sigma * (1.0 + float(k) * halo);
		w += exp(-0.5 * d * d / (s * s)) / s;
	}
	return w * sigma;
}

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
		float sigma = max(radius / 2.5, 0.5);
		float reach = radius * (1.0 + 3.0 * max(halo, 0.0));
		int taps = int(min(ceil(reach), 48.0));
		float step_px = reach / float(taps);
		vec2 step_uv = direction * TEXTURE_PIXEL_SIZE * step_px;
		vec4 center = texture(TEXTURE, UV);
		float first = bright_weight(center) * kernel(0.0, sigma);
		vec4 total = center * first;
		float weight_sum = first;
		for (int i = 1; i <= taps; i++) {
			float d = float(i) * step_px;
			float w = kernel(d, sigma);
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
