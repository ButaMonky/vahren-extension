// 演出のフィルタ「ドット絵化」。升（pixel_size の四角）ごとに色を1つにし、パレットのいちばん近い色に置きかえる。
// ディザ（ベイヤー）で中間の色を表し、透明な升のとなりに縁取りを付けられる。色の近さは Oklab で測る。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

const int MAX_COLORS = 64;

uniform float pixel_size = 4.0;
uniform vec2 origin = vec2(0.0);       // 升目の基準（元の絵の左上、px）
uniform int palette_size = 0;          // 0 ならパレットに置きかえない
uniform vec3 palette_rgb[MAX_COLORS];
uniform vec3 palette_lab[MAX_COLORS];
uniform float dither = 0.0;            // 0〜1
uniform bool bayer8 = false;
uniform float alpha_threshold = 0.5;
uniform bool by_brightness = false;   // 明るさだけで近い色を選ぶ（ゲームボーイのような単色のパレット向け）
uniform bool use_outline = false;
uniform vec4 outline_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);

float lin(float v) {
	return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4);
}

vec3 oklab(vec3 c) {
	vec3 l3 = vec3(lin(c.r), lin(c.g), lin(c.b));
	float l = pow(0.4122214708 * l3.r + 0.5363325363 * l3.g + 0.0514459929 * l3.b, 1.0 / 3.0);
	float m = pow(0.2119034982 * l3.r + 0.6806995451 * l3.g + 0.1073969566 * l3.b, 1.0 / 3.0);
	float s = pow(0.0883024619 * l3.r + 0.2817188376 * l3.g + 0.6299787005 * l3.b, 1.0 / 3.0);
	return vec3(0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
		1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
		0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s);
}

float bayer(ivec2 p) {
	// 8×8 のベイヤー行列を計算で出す（ビットを交互に並べる）。4×4 はその上の段だけ。
	int n = bayer8 ? 3 : 2;
	int v = 0;
	for (int i = 0; i < n; i++) {
		int bx = (p.x >> i) & 1;
		int by = (p.y >> i) & 1;
		v = (v << 2) | ((bx ^ by) << 1) | by;
	}
	float cells = bayer8 ? 64.0 : 16.0;
	return float(v) / cells - 0.5 + 0.5 / cells;
}

// 升 cell の色（濃い画素の平均）と、濃い画素の割合。
vec4 cell_color(sampler2D tex, vec2 px, ivec2 cell) {
	int taps = int(clamp(pixel_size, 1.0, 4.0));
	vec4 sum = vec4(0.0);
	float n = 0.0;
	for (int y = 0; y < taps; y++) {
		for (int x = 0; x < taps; x++) {
			vec2 p = origin + (vec2(cell) + (vec2(float(x), float(y)) + 0.5) / float(taps)) * pixel_size;
			vec4 c = texture(tex, p * px);
			n += 1.0;
			if (c.a >= alpha_threshold) {
				sum += vec4(c.rgb, 1.0);
			}
		}
	}
	return vec4(sum.w > 0.0 ? sum.rgb / sum.w : vec3(0.0), sum.w / n);
}

void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE;
	vec2 p = UV / px;
	ivec2 cell = ivec2(floor((p - origin) / pixel_size));
	vec4 c = cell_color(TEXTURE, px, cell);
	if (c.a < 0.5) {
		bool edge = false;
		if (use_outline) {
			edge = cell_color(TEXTURE, px, cell + ivec2(1, 0)).a >= 0.5 || cell_color(TEXTURE, px, cell + ivec2(-1, 0)).a >= 0.5
				|| cell_color(TEXTURE, px, cell + ivec2(0, 1)).a >= 0.5 || cell_color(TEXTURE, px, cell + ivec2(0, -1)).a >= 0.5;
		}
		COLOR = edge ? vec4(outline_color.rgb, 1.0) : vec4(0.0);
	} else {
		vec3 want = c.rgb;
		if (palette_size > 0) {
			if (dither > 0.0) {
				want = clamp(want + bayer(cell & ivec2(7)) * dither * 0.25, 0.0, 1.0);
			}
			vec3 lab = oklab(want);
			float best = 1e9;
			vec3 pick = want;
			for (int i = 0; i < MAX_COLORS; i++) {
				if (i >= palette_size) {
					break;
				}
				vec3 d = palette_lab[i] - lab;
				if (by_brightness) {
					d = vec3(d.x, 0.0, 0.0);
				}
				float dd = dot(d, d);
				if (dd < best) {
					best = dd;
					pick = palette_rgb[i];
				}
			}
			want = pick;
		}
		COLOR = vec4(want, 1.0);
	}
}
