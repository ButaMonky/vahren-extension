// 線に沿って読んで平均するぼかし。どちらも透明度を掛けた色のまま平均する。読む点は物の画素で、
// 本体と同じく点を含む画素（物の画素の中心）をそのまま読む。
// mode 0「方向ブラー」（AviUtl2）：今の点から step（物の画素）ずつ count 回進んだ点を、重み 1−(i/count)² で読む。
//   one_side でなければ反対向きにも count−1 回読む。bound なら物の外は物の縁の色を読む。
// mode 1「放射ブラー」（AviUtl2）：center（物の画素）へ向かって、今の点からの距離の amount 倍を count 等分した
//   点を、同じ重みで count 回読む。
// mode 2：center（描画面の画素）へ向かって、今の点からの距離の amount 倍までをなめらかに読む（閃光で使う）。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://shaders/cutscene_object_filter_object_space.gdshaderinc"

const int MAX_TAPS = 160;

uniform int mode = 0;
uniform vec2 step = vec2(0.0);
uniform int count = 0;
uniform bool one_side = false;
uniform vec2 center = vec2(0.0);
uniform float amount = 0.0;
uniform bool bound = false;

// 物の画素 q を含む画素の色。
vec4 read(sampler2D image, vec2 q, vec2 pixel_size) {
	if (rect_known()) {
		q = floor(q - rect_min) + 0.5 + rect_min;
		if (bound) {
			q = clamp(q, rect_min + 0.5, rect_max - 0.5);
		}
	}
	return texture(image, surface_uv(q, pixel_size));
}

void fragment() {
	if (mode == 2) {
		vec2 pixel = UV / TEXTURE_PIXEL_SIZE;
		vec2 span = (center - pixel) * amount;
		if (length(span) < 0.5) {
			COLOR = texture(TEXTURE, UV);
		} else {
			vec4 total = vec4(0.0);
			for (int i = 0; i < 64; i++) {
				total += texture(TEXTURE, (pixel + span * (float(i) + 0.5) / 64.0) * TEXTURE_PIXEL_SIZE);
			}
			COLOR = total / 64.0;
		}
	} else if (count <= 0) {
		COLOR = texture(TEXTURE, UV);
	} else {
		vec2 q = object_point(UV, TEXTURE_PIXEL_SIZE);
		vec2 dir = mode == 0 ? step : (center - q) * amount / float(count);
		// 読む点が多すぎるときは何点かおきに読み、その分の重みをまとめる。
		int stride = (count + MAX_TAPS - 1) / MAX_TAPS;
		vec4 total = vec4(0.0);
		float sum = 0.0;
		float n2 = float(count * count);
		for (int i = 0; i < count; i += stride) {
			float w = 1.0 - float(i * i) / n2;
			if (mode == 1) {
				w = 1.0;
			}
			w *= float(min(stride, count - i));
			total += read(TEXTURE, q + dir * float(i), TEXTURE_PIXEL_SIZE) * w;
			sum += w;
			if (mode == 0 && !one_side && i > 0) {
				total += read(TEXTURE, q - dir * float(i), TEXTURE_PIXEL_SIZE) * w;
				sum += w;
			}
		}
		COLOR = sum > 0.0 ? total / sum : vec4(0.0);
	}
}
