// 演出のフィルタ「ぼかし」：横か縦の一方向だけをガウスでぼかす（横→縦の2回で円いぼかし）。
// 色は透明度を掛けた形で混ぜ、ふちが黒ずまないようにする。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform vec2 direction = vec2(1.0, 0.0);
uniform float radius = 0.0;
// mode 1：放射ブラー（ズーム）。中心へ向かって読み、外へ引き伸ばす。amount 0〜1、fading で外ほど薄く。
uniform int mode = 0;
uniform vec2 center_uv = vec2(0.5);
uniform float amount = 0.0;
uniform bool fading = true;

vec4 premul(vec4 c) {
	return vec4(c.rgb * c.a, c.a);
}

void fragment() {
	if (mode == 1) {
		vec4 total = vec4(0.0);
		float weight_sum = 0.0;
		for (int i = 0; i < 48; i++) {
			float k = float(i) / 47.0;
			float w = fading ? 1.0 - k : 1.0;
			vec2 uv = center_uv + (UV - center_uv) * (1.0 - amount * k);
			total += premul(texture(TEXTURE, uv)) * w;
			weight_sum += w;
		}
		total /= max(weight_sum, 0.0001);
		COLOR = total.a > 0.0001 ? vec4(total.rgb / total.a, total.a) : vec4(0.0);
	} else if (radius < 0.5) {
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
