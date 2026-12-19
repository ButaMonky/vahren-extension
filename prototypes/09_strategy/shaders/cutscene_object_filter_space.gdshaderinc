// 物に付けたフィルタ効果で使う色の計算。色は透明度を掛けていない sRGB（0〜1）。
// 色空間：0 は YUV（BT.601。x が輝度、y が B−Y、z が R−Y）、1 は OKLAB（x が明るさ、y・z が色味）。

vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((max(c, vec3(0.0)) + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

vec3 to_srgb(vec3 c) {
	vec3 positive = max(c, vec3(0.0));
	return mix(c * 12.92, 1.055 * pow(positive, vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), c));
}

vec3 to_space(vec3 c, int which) {
	if (which == 1) {
		vec3 l = to_linear(c);
		vec3 lms = vec3(
			0.4122214708 * l.r + 0.5363325363 * l.g + 0.0514459929 * l.b,
			0.2119034982 * l.r + 0.6806995451 * l.g + 0.1073969566 * l.b,
			0.0883024619 * l.r + 0.2817188376 * l.g + 0.6299787005 * l.b);
		lms = sign(lms) * pow(abs(lms), vec3(1.0 / 3.0));
		return vec3(
			0.2104542553 * lms.x + 0.7936177850 * lms.y - 0.0040720468 * lms.z,
			1.9779984951 * lms.x - 2.4285922050 * lms.y + 0.4505937099 * lms.z,
			0.0259040371 * lms.x + 0.7827717662 * lms.y - 0.8086757660 * lms.z);
	}
	float y = dot(c, vec3(0.299, 0.587, 0.114));
	return vec3(y, (c.b - y) * 0.564, (c.r - y) * 0.713);
}

vec3 from_space(vec3 v, int which) {
	if (which == 1) {
		vec3 lms = vec3(
			v.x + 0.3963377774 * v.y + 0.2158037573 * v.z,
			v.x - 0.1055613458 * v.y - 0.0638541728 * v.z,
			v.x - 0.0894841775 * v.y - 1.2914855480 * v.z);
		lms = lms * lms * lms;
		return to_srgb(vec3(
			4.0767416621 * lms.x - 3.3077115913 * lms.y + 0.2309699292 * lms.z,
			-1.2684380046 * lms.x + 2.6097574011 * lms.y - 0.3413193965 * lms.z,
			-0.0041960863 * lms.x - 0.7034186147 * lms.y + 1.7076147010 * lms.z));
	}
	float r = v.x + v.z / 0.713;
	float b = v.x + v.y / 0.564;
	float g = (v.x - 0.299 * r - 0.114 * b) / 0.587;
	return vec3(r, g, b);
}

float luma(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

// 色味（y・z）を度で回す。正の向きは赤→黄。
vec2 turn_chroma(vec2 chroma, float degrees) {
	float angle = radians(degrees);
	return vec2(cos(angle) * chroma.x - sin(angle) * chroma.y, sin(angle) * chroma.x + cos(angle) * chroma.y);
}

vec3 rgb_to_hsv(vec3 c) {
	vec4 k = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, k.wz), vec4(c.gb, k.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + 1.0e-10)), d / (q.x + 1.0e-10), q.x);
}

vec3 hsv_to_rgb(vec3 c) {
	vec3 p = abs(fract(c.xxx + vec3(1.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
	return c.z * mix(vec3(1.0), clamp(p - 1.0, 0.0, 1.0), c.y);
}

// AviUtl2 の色調補正・拡張色調補正が色相・輝度・彩度を直すときの色空間。
// 0（YUV）：x が輝度 Y、y が色味の大きさ C（Cb・Cr の長さ）、z が色味の向き（周＝0〜1 で 1 周）。
// 1（OKLAB）：x が明るさ L、y が色味の大きさ C、z が向き（周）。sRGB は先に 0 未満を 0 にしてから直線の光へ戻す。
vec3 to_polar(vec3 c, int which) {
	vec3 v;
	if (which == 1) {
		vec3 lab = to_space(max(c, vec3(0.0)), 1);
		v = vec3(lab.x, lab.y, lab.z);
	} else {
		float cb = dot(c, vec3(-0.169, -0.331, 0.5));
		float cr = dot(c, vec3(0.5, -0.419, -0.081));
		v = vec3(dot(c, vec3(0.299, 0.587, 0.114)), cb, cr);
	}
	float size = length(v.yz);
	float turn = size > 0.0 ? atan(v.z, v.y) / (2.0 * PI) : 0.0;
	return vec3(v.x, size, turn);
}

// to_polar の逆。色味の大きさは YUV では max(Y, 0) まで、OKLAB では 2L と 0.4 までに抑える。
vec3 from_polar(vec3 p, int which) {
	float angle = p.z * 2.0 * PI;
	if (which == 1) {
		float size = min(p.y, min(2.0 * p.x, 0.4));
		return from_space(vec3(p.x, size * cos(angle), size * sin(angle)), 1);
	}
	float size = min(p.y, max(p.x, 0.0));
	float cb = size * cos(angle);
	float cr = size * sin(angle);
	return vec3(p.x + 1.402 * cr, p.x - 0.344 * cb - 0.714 * cr, p.x + 1.772 * cb);
}

// AviUtl2 が色の効果で使う YCbCr（x が輝度、y が Cb、z が Cr）。
vec3 to_ycc(vec3 c) {
	return vec3(dot(c, vec3(0.299, 0.587, 0.114)), dot(c, vec3(-0.169, -0.331, 0.5)), dot(c, vec3(0.5, -0.419, -0.081)));
}

vec3 from_ycc(vec3 v) {
	return vec3(v.x + 1.402 * v.z, v.x - 0.344 * v.y - 0.714 * v.z, v.x + 1.772 * v.y);
}

// AviUtl2 のグラデーション・グラデーションマップの2色の補間。a・b は透明度を掛けていない sRGB と透明度、
// 戻り値は透明度を掛けた色。how：0 RGB、1 OKLAB、2 OKLCH（近い向き）、3 OKLCH(+)、4 OKLCH(−)。
// 本体と同じく、色を選んだ色空間の値にして透明度を掛けてから t で混ぜ、混ぜた透明度で割って戻す。
// 透明度がほぼ 0（0.001 未満）なら何も無い色にする。色空間から戻すときは、
// OKLAB は明るさを 0 以上・色味を ±0.4 まで、OKLCH は色味の大きさを 2L と 0.4 までに抑え、sRGB を 0〜1 にする。
vec4 au2_ramp(vec4 a, vec4 b, float t, int how) {
	float alpha = mix(a.a, b.a, t);
	if (alpha < 0.001) {
		return vec4(0.0);
	}
	if (how == 0) {
		return mix(vec4(a.rgb * a.a, a.a), vec4(b.rgb * b.a, b.a), t);
	}
	vec3 p = to_space(max(a.rgb, vec3(0.0)), 1);
	vec3 q = to_space(max(b.rgb, vec3(0.0)), 1);
	vec3 v;
	if (how == 1) {
		v = mix(p * a.a, q * b.a, t) / alpha;
		v = vec3(max(v.x, 0.0), clamp(v.yz, vec2(-0.4), vec2(0.4)));
	} else {
		// 明るさ・色味の大きさ・色相（周。0〜1 で 1 周）。色味がほぼ無い色の色相は 0。
		float cp = length(p.yz);
		float cq = length(q.yz);
		float hp = cp > 1e-5 ? atan(p.z, p.y) / (2.0 * PI) : 0.0;
		float hq = cq > 1e-5 ? atan(q.z, q.y) / (2.0 * PI) : 0.0;
		if (abs(hp - hq) > 0.5) {
			hp += hp < hq ? 1.0 : -1.0;
		}
		if (how == 3 && hq < hp) {
			hp -= 1.0;
		} else if (how == 4 && hp < hq) {
			hp += 1.0;
		}
		vec3 lch = mix(vec3(p.x, cp, hp) * a.a, vec3(q.x, cq, hq) * b.a, t) / alpha;
		float l = max(lch.x, 0.0);
		float c = min(max(lch.y, 0.0), min(2.0 * l, 0.4));
		v = vec3(l, c * cos(lch.z * 2.0 * PI), c * sin(lch.z * 2.0 * PI));
	}
	return vec4(clamp(from_space(v, 1), vec3(0.0), vec3(1.0)) * alpha, alpha);
}

// AviUtl2 の合成モード（グラデーションなど）。s は上に重ねる色、d は下の物の色で、どちらも透明度を掛けた値。
// 戻り値の色は透明度を掛けた値で、透明度は s.a。モード：0 通常、1 加算、2 減算、3 乗算、4 スクリーン、
// 5 オーバーレイ、6 比較(明)、7 比較(暗)、8 輝度、9 色差、10 陰影、11 明暗、12 差分。
vec4 au2_blend(vec4 s, vec4 d, int mode) {
	vec3 under = d.rgb * s.a;
	vec3 c = s.rgb;
	if (mode == 1) {
		c = under + s.rgb;
	} else if (mode == 2) {
		c = under - s.rgb;
	} else if (mode == 3) {
		c = d.rgb * s.rgb;
	} else if (mode == 4) {
		c = s.rgb + d.rgb * (s.a - s.rgb);
	} else if (mode == 5) {
		vec3 screen = 2.0 * (s.rgb + d.rgb * (s.a - s.rgb)) - s.a;
		c = mix(screen, 2.0 * d.rgb * s.rgb, vec3(lessThan(d.rgb, vec3(0.5))));
	} else if (mode == 6) {
		c = max(s.rgb, under);
	} else if (mode == 7) {
		c = min(s.rgb, under);
	} else if (mode == 8) {
		vec3 v = to_ycc(under);
		c = from_ycc(vec3(to_ycc(s.rgb).x, v.yz));
	} else if (mode == 9) {
		vec3 v = to_ycc(s.rgb);
		c = from_ycc(vec3(to_ycc(under).x, v.yz));
	} else if (mode == 10) {
		c = clamp(under + s.rgb - s.a, vec3(0.0), vec3(s.a));
	} else if (mode == 11) {
		c = clamp(2.0 * s.rgb + under - s.a, vec3(0.0), vec3(s.a));
	} else if (mode == 12) {
		c = abs(under - s.rgb);
	}
	return vec4(c, s.a);
}

// 物の上に s を重ね、物の透明度はそのまま残す（物の外には出ない）。どちらも透明度を掛けた値。
vec4 au2_atop(vec4 s, vec4 d) {
	return vec4(s.rgb * d.a + d.rgb * (1.0 - s.a), d.a);
}

// AviUtl2 の色調補正・拡張色調補正が色相・輝度・彩度を直すときの色空間。
// 0（YUV）：x が輝度 Y、y が色味の大きさ C（Cb・Cr の長さ）、z が色味の向き（周＝0〜1 で 1 周）。
// 1（OKLAB）：x が明るさ L、y が色味の大きさ C、z が向き（周）。sRGB は先に 0 未満を 0 にしてから直線の光へ戻す。
vec3 to_polar(vec3 c, int which) {
	vec3 v;
	if (which == 1) {
		vec3 lab = to_space(max(c, vec3(0.0)), 1);
		v = vec3(lab.x, lab.y, lab.z);
	} else {
		float cb = dot(c, vec3(-0.169, -0.331, 0.5));
		float cr = dot(c, vec3(0.5, -0.419, -0.081));
		v = vec3(dot(c, vec3(0.299, 0.587, 0.114)), cb, cr);
	}
	float size = length(v.yz);
	float turn = size > 0.0 ? atan(v.z, v.y) / (2.0 * PI) : 0.0;
	return vec3(v.x, size, turn);
}

// to_polar の逆。色味の大きさは YUV では max(Y, 0) まで、OKLAB では 2L と 0.4 までに抑える。
vec3 from_polar(vec3 p, int which) {
	float angle = p.z * 2.0 * PI;
	if (which == 1) {
		float size = min(p.y, min(2.0 * p.x, 0.4));
		return from_space(vec3(p.x, size * cos(angle), size * sin(angle)), 1);
	}
	float size = min(p.y, max(p.x, 0.0));
	float cb = size * cos(angle);
	float cr = size * sin(angle);
	return vec3(p.x + 1.402 * cr, p.x - 0.344 * cb - 0.714 * cr, p.x + 1.772 * cb);
}

// AviUtl2 が色の効果で使う YCbCr（x が輝度、y が Cb、z が Cr）。
vec3 to_ycc(vec3 c) {
	return vec3(dot(c, vec3(0.299, 0.587, 0.114)), dot(c, vec3(-0.169, -0.331, 0.5)), dot(c, vec3(0.5, -0.419, -0.081)));
}

vec3 from_ycc(vec3 v) {
	return vec3(v.x + 1.402 * v.z, v.x - 0.344 * v.y - 0.714 * v.z, v.x + 1.772 * v.y);
}
