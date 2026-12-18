// 線に沿って読んで平均するぼかし。どちらも透明度を掛けた色のまま平均する。
// mode 0「方向ブラー」：reach（描画面の画素）の向きに読む。one_side なら片側だけ。
// mode 1「放射ブラー」：center（描画面の画素）へ向かって、今の点からの距離の amount 倍まで読む。
// bound（画像の領域外を境界色とする）なら、物の外の点は物の縁の色を読む。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://shaders/cutscene_object_filter_object_space.gdshaderinc"

const int TAPS = 64;

uniform int mode = 0;
uniform vec2 reach = vec2(0.0);
uniform bool one_side = false;
uniform vec2 center = vec2(0.0);
uniform float amount = 0.0;
uniform bool bound = false;

vec4 read(sampler2D image, vec2 uv, vec2 pixel_size) {
	if (bound && half_size.x > 0.0) {
		vec2 q = clamp(object_point(uv, pixel_size), -half_size + 0.5, half_size - 0.5);
		uv = surface_uv(q, pixel_size);
	}
	return texture(image, uv);
}

void fragment() {
	vec2 pixel = UV / TEXTURE_PIXEL_SIZE;
	vec2 span = mode == 0 ? reach : (center - pixel) * amount;
	if (length(span) < 0.5) {
		COLOR = texture(TEXTURE, UV);
	} else {
		vec4 total = vec4(0.0);
		for (int i = 0; i < TAPS; i++) {
			float t = (float(i) + 0.5) / float(TAPS);
			if (mode == 0 && !one_side) {
				t = t * 2.0 - 1.0;
			}
			total += read(TEXTURE, (pixel + span * t) * TEXTURE_PIXEL_SIZE, TEXTURE_PIXEL_SIZE);
		}
		COLOR = total / float(TAPS);
	}
}
