// 「単色化」（AviUtl2）。輝度を保持するときは元の明るさのまま色味だけを指定の色にする。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://shaders/cutscene_object_filter_space.gdshaderinc"

uniform float strength = 100.0;
uniform vec3 tint = vec3(1.0);
uniform bool keep_luma = true;

void fragment() {
	vec4 source = texture(TEXTURE, UV);
	if (source.a <= 0.0) {
		COLOR = vec4(0.0);
	} else {
		vec3 c = source.rgb / source.a;
		vec3 target = tint;
		if (keep_luma) {
			vec3 v = to_space(tint, 0);
			target = clamp(from_space(vec3(luma(c), v.yz), 0), vec3(0.0), vec3(1.0));
		}
		c = mix(c, target, strength / 100.0);
		COLOR = vec4(c * source.a, source.a);
	}
}
