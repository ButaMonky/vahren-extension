// 「単色化」（AviUtl2）。YCbCr の上で、元の色を指定の色へ強さの割合だけ近づける。
// 輝度を保持するときは輝度（Y）はそのままで、色味（Cb・Cr）だけを近づける。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://shaders/cutscene_object_filter_space.gdshaderinc"

uniform float strength = 100.0;
uniform vec3 tint = vec3(1.0);
uniform bool keep_luma = true;

void fragment() {
	vec4 source = texture(TEXTURE, UV);
	// 透明度を掛けた色のまま計算する（本体と同じ）。
	vec3 v = to_ycc(source.rgb);
	vec3 share = vec3(keep_luma ? 0.0 : strength / 100.0, strength / 100.0, strength / 100.0);
	v += (to_ycc(tint) * source.a - v) * share;
	COLOR = vec4(from_ycc(v), source.a);
}
