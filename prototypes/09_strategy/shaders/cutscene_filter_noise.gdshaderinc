// 演出のフィルタで使う滑らかなノイズ。種（seed）と時間（evolution）が同じなら同じ模様。
float fx_hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

// 3次元の値ノイズ（0〜1）。z を時間に使うと、模様がなめらかに移り変わる。
float fx_value_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	float n000 = fx_hash(i);
	float n100 = fx_hash(i + vec3(1.0, 0.0, 0.0));
	float n010 = fx_hash(i + vec3(0.0, 1.0, 0.0));
	float n110 = fx_hash(i + vec3(1.0, 1.0, 0.0));
	float n001 = fx_hash(i + vec3(0.0, 0.0, 1.0));
	float n101 = fx_hash(i + vec3(1.0, 0.0, 1.0));
	float n011 = fx_hash(i + vec3(0.0, 1.0, 1.0));
	float n111 = fx_hash(i + vec3(1.0, 1.0, 1.0));
	return mix(mix(mix(n000, n100, u.x), mix(n010, n110, u.x), u.y),
		mix(mix(n001, n101, u.x), mix(n011, n111, u.x), u.y), u.z);
}

// フラクタルノイズ（重ねる数＝complexity）。0〜1。
float fx_fractal(vec2 p, float evolution, float seed, int complexity) {
	float total = 0.0;
	float amplitude = 0.5;
	float weight = 0.0;
	vec3 q = vec3(p, evolution) + vec3(seed * 17.13, seed * 31.7, seed * 7.31);
	for (int i = 0; i < 8; i++) {
		if (i >= complexity) {
			break;
		}
		total += fx_value_noise(q) * amplitude;
		weight += amplitude;
		q = vec3(q.xy * 2.03 + vec2(13.1, 7.7), q.z * 1.5 + 3.3);
		amplitude *= 0.5;
	}
	return total / max(weight, 0.0001);
}
