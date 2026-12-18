// 「拡張色調補正」（AviUtl2）。輝度・彩度・色相・赤・緑・青を、ゲイン・ガンマ・リフト・オフセットで直す。
// 各値は −100〜100（色相オフセットは度）。1つの値 v（0〜1）への掛け方：
//   ゲイン：v ×（1＋g/100）、リフト：暗い所を持ち上げる v＋(1−v)×l/100、
//   ガンマ：v^(2^(−γ/100))（正で明るい）、オフセット：v＋o/100。
// 彩度は色味の大きさを最大の色味で割った 0〜1 の値に掛ける。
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
	v *= 1.0 + g.x / 100.0;
	v += (1.0 - v) * g.z / 100.0;
	if (g.y != 0.0) {
		v = sign(v) * pow(abs(v), exp2(-g.y / 100.0));
	}
	v += g.w / 100.0;
	return clamp_steps ? clamp(v, 0.0, 1.0) : v;
}

void fragment() {
	vec4 source = texture(TEXTURE, UV);
	if (source.a <= 0.0) {
		COLOR = vec4(0.0);
	} else {
		vec3 c = source.rgb / source.a;
		vec3 v = to_space(c, space);
		v.x = grade(v.x, luma_grade);
		// 色味の最大（YUV は約 0.62、OKLAB は約 0.32）を 1 とする。
		float full = space == 1 ? 0.32 : 0.62;
		float amount = length(v.yz);
		if (amount > 0.0) {
			v.yz *= max(grade(amount / full, saturation_grade), 0.0) * full / amount;
		}
		v.yz = turn_chroma(v.yz, hue_offset);
		c = from_space(v, space);
		if (clamp_steps) {
			c = clamp(c, vec3(0.0), vec3(1.0));
		}
		c = vec3(grade(c.r, red_grade), grade(c.g, green_grade), grade(c.b, blue_grade));
		c = clamp(c, vec3(0.0), vec3(1.0));
		COLOR = vec4(c * source.a, source.a);
	}
}
