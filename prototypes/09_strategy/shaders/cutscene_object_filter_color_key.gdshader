// 「カラーキー」（AviUtl2）。YUV の輝度と色差が基準の色に近い所を透明にする。
// 輝度範囲・色差範囲・境界補正は 4096 で 1（輝度の全幅）。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://shaders/cutscene_object_filter_space.gdshaderinc"

uniform vec3 key_color = vec3(0.0);
uniform float luma_range = 400.0;
uniform float chroma_range = 400.0;
uniform float edge = 1.0;

float inside(float distance, float range) {
	float soft = edge / 4096.0;
	return soft <= 0.0 ? (distance <= range ? 1.0 : 0.0) : 1.0 - smoothstep(range, range + soft, distance);
}

void fragment() {
	vec4 source = texture(TEXTURE, UV);
	if (source.a <= 0.0) {
		COLOR = vec4(0.0);
	} else {
		vec3 c = source.rgb / source.a;
		vec3 v = to_space(c, 0);
		vec3 key = to_space(key_color, 0);
		float chosen = inside(abs(v.x - key.x), luma_range / 4096.0) * inside(length(v.yz - key.yz), chroma_range / 4096.0);
		float alpha = source.a * (1.0 - chosen);
		COLOR = vec4(c * alpha, alpha);
	}
}
