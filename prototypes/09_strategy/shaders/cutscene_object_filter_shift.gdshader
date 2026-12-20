// 「色ずれ」（AviUtl2）。色の成分ごとに位置をずらす。offset は描画面の画素で、ずれ幅いっぱい（角度の向き）。
// kind 0〜2（A）と 3〜5（B）は、選んだ2つの成分を逆向きに offset だけずらす（赤緑・赤青・緑青）。
//   1つ目の成分は offset の向きへ、2つ目は反対へ動く。残りの成分はずらさない。
//   透明度は3つの成分を読んだ場所の透明度の平均。A は色にもその平均を掛け、B は色をそのまま使う。
// kind 6（スペクトル）：offset の2倍の長さの線の上を、紫（先）から赤（後ろ）まで細かく読み、
//   波長ごとの赤・緑・青の重みで平均する。読む回数はずれ幅（8〜96）。
// どれも最後に強さ（strength）で元の絵と混ぜる。色は透明度を掛けた値のまま扱う（本体と同じ）。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform vec2 offset = vec2(0.0);
uniform int kind = 0;
uniform float strength = 1.0;
uniform float steps = 8.0;

// 0〜1 になめらかに上がる形（端で傾きが 0）。
float rise(float v) {
	v = clamp(v, 0.0, 1.0);
	return v * v * (3.0 - 2.0 * v);
}

// 波長（nm）ごとの赤・緑・青の重み。
vec3 spectrum(float wave) {
	if (wave < 440.0) {
		return vec3(1.0 - rise((wave - 380.0) / 60.0), 0.0, 1.0);
	}
	if (wave < 490.0) {
		return vec3(0.0, rise((wave - 440.0) / 50.0), 1.0);
	}
	if (wave < 510.0) {
		return vec3(0.0, 1.0, 1.0 - rise((wave - 490.0) / 20.0));
	}
	if (wave < 580.0) {
		return vec3(rise((wave - 510.0) / 70.0), 1.0, 0.0);
	}
	if (wave < 645.0) {
		return vec3(1.0, 1.0 - rise((wave - 580.0) / 65.0), 0.0);
	}
	return vec3(1.0 - 0.3 * rise((wave - 645.0) / 135.0), 0.0, 0.0);
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec2 o = offset * TEXTURE_PIXEL_SIZE;
	vec4 moved = c;
	if (kind == 6) {
		vec4 total = vec4(0.0);
		vec4 weights = vec4(0.0);
		float step = 1.0 / clamp(steps, 8.0, 96.0);
		for (int i = 0; i <= 96; i++) {
			float t = float(i) * step;
			if (t > 1.0) {
				break;
			}
			vec4 w = vec4(spectrum(380.0 + 400.0 * t), 1.0);
			total += texture(TEXTURE, UV - o * (t - 0.5) * 2.0) * w;
			weights += w;
		}
		moved = total / weights;
	} else {
		int pair = kind % 3;
		// 赤・緑・青をそれぞれ読む場所のずれ（成分が動く向きの逆）。
		vec2 r_at = pair == 2 ? vec2(0.0) : -o;
		vec2 g_at = pair == 0 ? o : (pair == 2 ? -o : vec2(0.0));
		vec2 b_at = pair == 0 ? vec2(0.0) : o;
		vec4 r = texture(TEXTURE, UV + r_at);
		vec4 g = texture(TEXTURE, UV + g_at);
		vec4 b = texture(TEXTURE, UV + b_at);
		float alpha = (r.a + g.a + b.a) / 3.0;
		vec3 rgb = vec3(r.r, g.g, b.b);
		moved = vec4(kind < 3 ? rgb * alpha : rgb, alpha);
	}
	COLOR = mix(c, moved, strength);
}
