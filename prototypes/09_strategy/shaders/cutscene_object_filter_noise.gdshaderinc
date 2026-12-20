// ノイズ（AviUtl2 の「ノイズ」「揺らぎ」）の模様。本体の式は分からないので、なめらかな値ノイズを重ねて似せる。
// 物の画素 pixel を period / 50 倍した所の模様で、模様の1つの粒は約 50 / period 画素。
// drift（画素/秒）で模様が流れ、change で形が変わり、swirl で渦のようにねじれる。octaves 段重ねる。
uniform vec2 period = vec2(1.0);
uniform vec2 drift = vec2(0.0);
uniform float change = 0.0;
uniform float swirl = 0.0;
uniform int octaves = 1;
uniform vec2 seed_offset = vec2(0.0);
uniform float clock = 0.0;

float noise_hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float value_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(noise_hash(i), noise_hash(i + vec3(1, 0, 0)), u.x),
		mix(noise_hash(i + vec3(0, 1, 0)), noise_hash(i + vec3(1, 1, 0)), u.x), u.y);
	float b = mix(mix(noise_hash(i + vec3(0, 0, 1)), noise_hash(i + vec3(1, 0, 1)), u.x),
		mix(noise_hash(i + vec3(0, 1, 1)), noise_hash(i + vec3(1, 1, 1)), u.x), u.y);
	return mix(a, b, u.z);
}

float fractal(vec3 p) {
	float total = 0.0;
	float amount = 0.5;
	float sum = 0.0;
	for (int i = 0; i < 8; i++) {
		if (i >= octaves) {
			break;
		}
		total += value_noise(p) * amount;
		sum += amount;
		p = p * 2.03 + vec3(17.0, 31.0, 7.0);
		amount *= 0.5;
	}
	return total / max(sum, 1e-6);
}

// 物の画素 pixel での模様（0〜1）。channel ごとに別の模様になる。
float noise_at(vec2 pixel, float channel) {
	vec2 p = (pixel - drift * clock) * period / 50.0 + seed_offset + channel * vec2(71.3, 19.7);
	float z = change * clock / 50.0 + channel * 5.1;
	if (swirl > 0.0) {
		float turn = (fractal(vec3(p * 0.5, z + 11.0)) - 0.5) * swirl * 0.0628318531;
		p = vec2(cos(turn) * p.x - sin(turn) * p.y, sin(turn) * p.x + cos(turn) * p.y);
	}
	return fractal(vec3(p, z));
}
