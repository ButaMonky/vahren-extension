// 物に付けた「色調補正」（AviUtl2）。描画面は透明度を掛けた色で持つため、色だけを戻して補正し、また掛け直す。
// 順番：明るさ → コントラスト → ガンマ → 輝度・彩度・色相（色空間 YUV か OKLAB の上で）。
// clamp_steps が真（「飽和する」）なら段ごとに 0〜1 で止め、偽なら最後に一回だけ止める。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform float brightness = 100.0;
uniform float contrast = 100.0;
uniform float gamma = 0.0;
uniform float hue = 0.0;
uniform float luminance = 100.0;
uniform float saturation = 100.0;
uniform bool clamp_steps = true;
// 0：YUV（BT.601）、1：OKLAB。
uniform int space = 0;

#include "res://shaders/cutscene_object_filter_space.gdshaderinc"

vec3 limit(vec3 c) {
	return clamp_steps ? clamp(c, vec3(0.0), vec3(1.0)) : c;
}

void fragment() {
	vec4 source = texture(TEXTURE, UV);
	if (source.a <= 0.0) {
		COLOR = vec4(0.0);
	} else {
		vec3 c = source.rgb / source.a;
		c = limit(c * (brightness / 100.0));
		c = limit((c - 0.5) * (contrast / 100.0) + 0.5);
		if (gamma != 0.0) {
			// 正の値で明るく（中間の明るさを持ち上げる）。±100 で指数が 1/2・2 になる。
			c = limit(sign(c) * pow(abs(c), vec3(exp2(-gamma / 100.0))));
		}
		vec3 v = to_space(c, space);
		v.x *= luminance / 100.0;
		v.yz = turn_chroma(v.yz, hue) * (saturation / 100.0);
		c = clamp(from_space(v, space), vec3(0.0), vec3(1.0));
		COLOR = vec4(c * source.a, source.a);
	}
}
