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

vec3 cutscene_standard_grade_rgb(vec3 c) {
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
	return c;
}
