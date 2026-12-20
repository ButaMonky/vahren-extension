// 図形の絵（白）を物の画素に置いて読む（マスク・ワイプ・ディスプレイスメントマップ）。
// figure を center に置き、時計回りに angle 回し、figure_size の大きさにする。blur（物の画素）だけぼかす。
// figure_clamp なら図形の絵の外は端の色、そうでなければ透明。
uniform sampler2D figure : filter_linear, repeat_disable;
uniform vec2 center = vec2(0.0);
uniform float angle = 0.0;
uniform vec2 figure_size = vec2(1.0);
uniform vec2 blur = vec2(0.0);
uniform bool figure_clamp = false;

float figure_at(vec2 local) {
	vec2 uv = local / max(figure_size, vec2(1e-6)) + 0.5;
	if (figure_clamp) {
		uv = clamp(uv, vec2(0.0), vec2(1.0));
	} else if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) {
		return 0.0;
	}
	return texture(figure, uv).a;
}

// 物の画素 q での図形の濃さ（0〜1）。
float figure_mask(vec2 q) {
	if (figure_size.x < 1e-3 || figure_size.y < 1e-3) {
		return 0.0;
	}
	vec2 v = q - center;
	float c = cos(angle);
	float s = sin(angle);
	// 時計回りに angle 回した図形なので、点を逆に回して図形の向きで見る。
	vec2 local = vec2(c * v.x + s * v.y, -s * v.x + c * v.y);
	if (max(blur.x, blur.y) < 0.5) {
		return figure_at(local);
	}
	// 円板の中に散らした点を、中心ほど重く混ぜる。
	float total = 0.0;
	float weight = 0.0;
	for (int i = 0; i < 48; i++) {
		float r = sqrt((float(i) + 0.5) / 48.0);
		float a = float(i) * 2.39996323;
		float w = exp(-2.0 * r * r);
		total += figure_at(local + vec2(cos(a), sin(a)) * r * blur) * w;
		weight += w;
	}
	return total / weight;
}
