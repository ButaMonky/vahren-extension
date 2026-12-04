// 演出のフィルタ「ぼかし」：横か縦の一方向だけをガウスでぼかす（横→縦の2回で円いぼかし）。
// 色は透明度を掛けた形で混ぜ、ふちが黒ずまないようにする。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform vec2 direction = vec2(1.0, 0.0);
uniform float radius = 0.0;

vec4 premul(vec4 c) {
	return vec4(c.rgb * c.a, c.a);
}

void fragment() {
	if (radius < 0.5) {
		COLOR = texture(TEXTURE, UV);
	} else {
		vec2 step_uv = TEXTURE_PIXEL_SIZE * direction;
		float sigma = max(radius * 0.5, 0.5);
		int taps = int(min(ceil(radius), 64.0));
		float spacing = radius / float(taps);
		vec4 total = premul(texture(TEXTURE, UV));
		float weight_sum = 1.0;
		for (int i = 1; i <= taps; i++) {
			float d = float(i) * spacing;
			float w = exp(-0.5 * d * d / (sigma * sigma));
			total += (premul(texture(TEXTURE, UV + step_uv * d)) + premul(texture(TEXTURE, UV - step_uv * d))) * w;
			weight_sum += 2.0 * w;
		}
		total /= weight_sum;
		COLOR = total.a > 0.0001 ? vec4(total.rgb / total.a, total.a) : vec4(0.0);
	}
}
