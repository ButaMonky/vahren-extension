// 「ぼかし」（AviUtl2）の一方向ぶん。本体は同じ向きに幅 2a+1 と 2b+1 の箱（同じ重みの平均）を2回かける
// （a は範囲の半分の切り上げ、b は切り捨て）。2回の箱は合わせると台形の重みになるので、ここでは1回で読む。
// 読む点は物の画素の中心で、物の範囲の外は透明。サイズ固定のときは外を読まず、端の画素を使う（本体と同じ）。
// 光の強さがあると、本体と同じく色（透明度を掛けた値）を e^(k×色)−1 にしてから混ぜ、log(1＋値)/k で戻す。
// 戻してから次の向きへ渡しても、次の向きで同じように直すので、2回に分けても結果は変わらない。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://shaders/cutscene_object_filter_object_space.gdshaderinc"

// 0 で物の横、1 で物の縦。
uniform int axis = 0;
uniform int radius_a = 0;
uniform int radius_b = 0;
// 光の強さから決まる k（0 なら光らせない）。
uniform float light_k = 0.0;
uniform bool keep_edges = false;

// 読む点の数の上限。超えるときは何画素かずつまとめて読む（その分の重みを足す）。
const int MAX_TAPS = 160;

vec4 read(sampler2D image, vec2 pixel_size, vec2 q) {
	if (keep_edges && rect_known()) {
		q = clamp(q, rect_min + 0.5, rect_max - 0.5);
	}
	vec4 c = texture(image, surface_uv(q, pixel_size));
	if (light_k > 0.0) {
		c.rgb = exp(light_k * clamp(c.rgb, 0.0, 1.0)) - 1.0;
	}
	return c;
}

// 台形の重み（2つの箱が重なる数）。
float weight(int d) {
	int big = max(radius_a, radius_b);
	int small = min(radius_a, radius_b);
	return float(clamp(big + small + 1 - abs(d), 0, 2 * small + 1));
}

void fragment() {
	int reach = radius_a + radius_b;
	if (reach <= 0) {
		COLOR = texture(TEXTURE, UV);
	} else {
		vec2 q = object_point(UV, TEXTURE_PIXEL_SIZE);
		vec2 dir = axis == 0 ? vec2(1.0, 0.0) : vec2(0.0, 1.0);
		int span = 2 * reach + 1;
		int stride = (span + MAX_TAPS - 1) / MAX_TAPS;
		vec4 total = vec4(0.0);
		float sum = 0.0;
		for (int first = -reach; first <= reach; first += stride) {
			float w = 0.0;
			float at = 0.0;
			for (int d = first; d < first + stride && d <= reach; d++) {
				float wd = weight(d);
				w += wd;
				at += wd * float(d);
			}
			if (w > 0.0) {
				total += read(TEXTURE, TEXTURE_PIXEL_SIZE, q + dir * (at / w)) * w;
				sum += w;
			}
		}
		vec4 c = total / sum;
		if (light_k > 0.0) {
			c.rgb = log(1.0 + max(c.rgb, vec3(0.0))) / light_k;
		}
		COLOR = c;
	}
}
