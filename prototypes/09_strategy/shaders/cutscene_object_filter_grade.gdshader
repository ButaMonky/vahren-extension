// 「拡張色調補正」（AviUtl2）。輝度・彩度・色相・赤・緑・青を、ゲイン・ガンマ・リフト・オフセットで直す。
// AviUtl2 本体と同じく、1つの値 v への掛け方は「オフセットを足す → ゲインとリフト → 0 未満を 0 → ガンマ」：
//   v ＋＝ o/100、v ＝ v×g＋(1−v×g)×l（g＝1＋ゲイン/100、l＝リフト/100）、v ＝ v^(2^(−ガンマ/100))。
// 先に色空間（YUV か OKLAB）で輝度（明るさ）と彩度（色味の大きさ）を直し、色相オフセットで向きを回す。
// OKLAB の色味は 2.5 倍した値に掛ける。その後 赤・緑・青を直し、「飽和する」なら最後に 1 を超えた所を 1 にする。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://shaders/cutscene_object_filter_space.gdshaderinc"

// x ゲイン、y ガンマ、z リフト、w オフセット。
uniform vec4 luma_grade = vec4(0.0);
uniform vec4 saturation_grade = vec4(0.0);
uniform float hue_offset = 0.0;
uniform vec4 red_grade = vec4(0.0);
uniform vec4 green_grade = vec4(0.0);
uniform vec4 blue_grade = vec4(0.0);
uniform bool clamp_steps = true;
uniform int space = 0;

float grade(float v, vec4 g) {
	v += g.w / 100.0;
	float gain = 1.0 + g.x / 100.0;
	v = v * gain + (1.0 - v * gain) * (g.z / 100.0);
	return pow(max(v, 0.0), exp2(-g.y / 100.0));
}

void fragment() {
	vec4 source = texture(TEXTURE, UV);
	if (source.a < 0.001) {
		COLOR = source;
	} else {
		vec3 c = source.rgb / source.a;
		if (luma_grade != vec4(0.0) || saturation_grade != vec4(0.0) || hue_offset != 0.0) {
			vec3 p = to_polar(c, space);
			float wide = space == 1 ? 2.5 : 1.0;
			p.x = grade(p.x, luma_grade);
			p.y = grade(p.y * wide, saturation_grade) / wide;
			p.z += hue_offset / 360.0;
			c = from_polar(p, space);
		}
		c = vec3(grade(c.r, red_grade), grade(c.g, green_grade), grade(c.b, blue_grade));
		if (clamp_steps) {
			c = min(c, vec3(1.0));
		}
		COLOR = vec4(c * source.a, source.a);
	}
}
