// 演出のフィルタの「ゆがみ」：タービュレントディスプレイス（mode 0）・波形ワープ（mode 1）・極座標変換（mode 2）。
shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://shaders/cutscene_filter_noise.gdshaderinc"

uniform int mode = 0;
uniform float amount = 0.0;
uniform float noise_size = 32.0;
uniform float seed = 0.0;
uniform float evolution = 0.0;
uniform int complexity = 2;
// 波形ワープ：wave 0 正弦・1 半円・2 ノイズ。height は振れ幅（px）、width は波の長さ（px）、angle は波の進む向き（度）、phase は位相（周）。
uniform int wave = 0;
uniform float height = 0.0;
uniform float width = 40.0;
uniform float angle = 90.0;
uniform float phase = 0.0;
// 極座標：polar_mode 0 長方形から極線（上の端が中心、下の端が外側）・1 極線から長方形。interpolation 0〜1。
uniform int polar_mode = 0;
uniform float interpolation = 1.0;

float wave_shape(float x) {
	if (wave == 0) {
		return sin(6.2831853 * x);
	} else if (wave == 1) {
		// 半円の山が並ぶ形（-1〜1）。
		float f = fract(x) * 2.0 - 1.0;
		return sqrt(max(1.0 - f * f, 0.0)) * 2.0 - 1.0;
	}
	return fx_value_noise(vec3(x * 4.0, seed * 3.7, evolution)) * 2.0 - 1.0;
}

void fragment() {
	vec2 size = 1.0 / TEXTURE_PIXEL_SIZE;
	vec2 pos = UV * size;
	vec2 from = pos;
	if (mode == 0) {
		vec2 p = pos / max(noise_size, 1.0);
		vec2 d = vec2(fx_fractal(p, evolution, seed, complexity), fx_fractal(p + vec2(41.3, 17.9), evolution, seed + 5.0, complexity)) * 2.0 - 1.0;
		from = pos + d * amount;
	} else if (mode == 1) {
		float a = radians(angle);
		vec2 travel = vec2(sin(a), -cos(a));
		vec2 side = vec2(-travel.y, travel.x);
		float x = dot(pos, travel) / max(width, 1.0) + phase;
		from = pos + side * wave_shape(x) * height;
	} else {
		vec2 center = size * 0.5;
		float max_r = min(size.x, size.y) * 0.5;
		vec2 polar_from;
		if (polar_mode == 0) {
			vec2 d = pos - center;
			float theta = atan(d.x, -d.y);
			float u = fract(theta / 6.2831853 + 1.0);
			float v = length(d) / max_r;
			polar_from = vec2(u * size.x, v * size.y);
		} else {
			float theta = UV.x * 6.2831853;
			float r = UV.y * max_r;
			polar_from = center + vec2(sin(theta), -cos(theta)) * r;
		}
		from = mix(pos, polar_from, interpolation);
	}
	vec2 uv = from / size;
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
		COLOR = vec4(0.0);
	} else {
		COLOR = texture(TEXTURE, uv);
	}
}
