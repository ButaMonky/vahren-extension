// 物に付けた「色調補正」（AviUtl2）。描画面は透明度を掛けた色で持つため、色だけを戻して補正し、また掛け直す。
// AviUtl2 本体と同じ順番：
//   1. 色相・輝度・彩度（どれかが初期値でないときだけ）。色空間 YUV か OKLAB の上で、
//      輝度は Y（L）に、彩度は色味の大きさに掛け、色相は色味の向きを回す。
//   2. 明るさとコントラスト：明るさは足し算（100 で変わらない）、コントラストは 0.5 を中心に広げる。
//   3. 0 未満を 0 にしてからガンマ（指数 2^(−ガンマ/100)）。
//   4. 「飽和する」なら最後に 1 を超えた所を 1 にする。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform float brightness = 100.0;
uniform float contrast = 100.0;
uniform float gamma = 0.0;
uniform float hue = 0.0;
uniform float luminance = 100.0;
uniform float saturation = 100.0;
uniform bool clamp_steps = true;
// 0：YUV、1：OKLAB。
uniform int space = 0;

#include "res://shaders/cutscene_object_filter_space.gdshaderinc"

void fragment() {
	vec4 source = texture(TEXTURE, UV);
	if (source.a < 0.001) {
		COLOR = source;
	} else {
		vec3 c = source.rgb / source.a;
		if (hue != 0.0 || luminance != 100.0 || saturation != 100.0) {
			vec3 p = to_polar(c, space);
			p.x *= luminance / 100.0;
			p.y *= saturation / 100.0;
			p.z += hue / 360.0;
			if (space == 1) {
				p.x = max(p.x, 0.0);
			}
			c = from_polar(p, space);
		}
		float k = contrast / 100.0;
		c = c * k + (brightness / 100.0 - 1.5) * k + 0.5;
		c = pow(max(c, vec3(0.0)), vec3(exp2(-gamma / 100.0)));
		if (clamp_steps) {
			c = min(c, vec3(1.0));
		}
		COLOR = vec4(c * source.a, source.a);
	}
}
