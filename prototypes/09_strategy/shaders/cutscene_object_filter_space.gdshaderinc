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

// 2色の間を補間する。how：0 RGB、1 OKLAB、2 OKLCH（近い向き）、3 OKLCH(+)、4 OKLCH(−)。
vec4 blend_colors(vec4 a, vec4 b, float t, int how) {
	float alpha = mix(a.a, b.a, t);
	// 透明な端は、もう一方の色のまま薄くする。
	vec3 from_color = a.a > 0.0 ? a.rgb : b.rgb;
	vec3 to_color = b.a > 0.0 ? b.rgb : a.rgb;
	if (how == 0) {
		return vec4(mix(from_color, to_color, t), alpha);
	}
	vec3 p = to_space(from_color, 1);
	vec3 q = to_space(to_color, 1);
	if (how == 1) {
		return vec4(clamp(from_space(mix(p, q, t), 1), vec3(0.0), vec3(1.0)), alpha);
	}
	float hp = atan(p.z, p.y);
	float hq = atan(q.z, q.y);
	float turn = hq - hp;
	if (how == 2) {
		turn = mod(turn + PI, 2.0 * PI) - PI;
	} else if (how == 3) {
		turn = mod(turn, 2.0 * PI);
	} else {
		turn = mod(turn, 2.0 * PI) - 2.0 * PI;
	}
	float h = hp + turn * t;
	float c = mix(length(p.yz), length(q.yz), t);
	vec3 v = vec3(mix(p.x, q.x, t), cos(h) * c, sin(h) * c);
	return vec4(clamp(from_space(v, 1), vec3(0.0), vec3(1.0)), alpha);
}
