// 物に付けたフィルタ用の一方向のぼかし。入力も出力も透明度を掛けた色なので、そのまま平均してよい。
// radius（画素）までを読み、ガウスの重み（半径の約 1/2.5 を標準偏差）で混ぜる。読む点は片側 48 まで。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform vec2 direction = vec2(1.0, 0.0);
uniform float radius = 0.0;

void fragment() {
	if (radius < 0.5) {
		COLOR = texture(TEXTURE, UV);
	} else {
		int taps = int(min(ceil(radius), 48.0));
		float step_px = radius / float(taps);
		float sigma = max(radius / 2.5, 0.5);
		vec2 step_uv = direction * TEXTURE_PIXEL_SIZE * step_px;
		vec4 total = texture(TEXTURE, UV);
		float weight_sum = 1.0;
		for (int i = 1; i <= taps; i++) {
			float d = float(i) * step_px;
			float w = exp(-0.5 * d * d / (sigma * sigma));
			total += (texture(TEXTURE, UV + step_uv * float(i)) + texture(TEXTURE, UV - step_uv * float(i))) * w;
			weight_sum += 2.0 * w;
		}
		COLOR = total / weight_sum;
	}
}
