// 「レンズブラー」（AviUtl2）。形状の中を一様に読んで平均し、明るい点ほど重くして玉ボケのように光らせる。
// shape：0 円、1 四角形、2 三角形、3 五角形、4 六角形、5 星型、6 ハート、7 背景（範囲いっぱいの正方形。円を外から囲む大きさ）。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

const int TAPS = 96;

uniform float radius = 0.0;
uniform float light = 32.0;
uniform int shape = 0;

// 向き a での形の縁までの距離（円を 1 とする）。
float edge(float a) {
	if (shape == 1 || shape == 2 || shape == 3 || shape == 4) {
		float n = shape == 1 ? 4.0 : float(shape + 1);
		float sector = 2.0 * PI / n;
		float local = mod(a + PI * 0.5 + (shape == 1 ? sector * 0.5 : 0.0), sector) - sector * 0.5;
		return cos(PI / n) / cos(local);
	}
	if (shape == 5) {
		float local = abs(mod(a + PI * 0.5, 2.0 * PI / 5.0) - PI / 5.0) / (PI / 5.0);
		return mix(1.0, 0.45, local);
	}
	if (shape == 7) {
		return 1.0 / max(abs(cos(a)), abs(sin(a)));
	}
	if (shape == 6) {
		float t = a + PI * 0.5;
		return clamp(0.55 + 0.45 * abs(sin(t)) - 0.2 * cos(t), 0.3, 1.0);
	}
	return 1.0;
}

void fragment() {
	if (radius < 0.5) {
		COLOR = texture(TEXTURE, UV);
	} else {
		vec4 total = vec4(0.0);
		float weights = 0.0;
		for (int i = 0; i < TAPS; i++) {
			float r = sqrt((float(i) + 0.5) / float(TAPS));
			float a = float(i) * 2.39996323;
			vec2 offset = vec2(cos(a), sin(a)) * r * edge(a) * radius;
			vec4 c = texture(TEXTURE, UV + offset * TEXTURE_PIXEL_SIZE);
			float y = c.a > 0.0 ? dot(c.rgb / c.a, vec3(0.299, 0.587, 0.114)) : 0.0;
			float w = 1.0 + light / 6.0 * y * y * y;
			total += c * w;
			weights += w;
		}
		COLOR = total / weights;
	}
}
