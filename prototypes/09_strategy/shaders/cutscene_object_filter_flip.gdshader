// 「反転」（AviUtl2）。物の今の範囲の中で上下・左右を入れ替え、輝度・色相・透明度を反転する。
// 輝度反転は YUV の明るさだけ、色相反転は色の向きだけを逆にする。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://shaders/cutscene_object_filter_object_space.gdshaderinc"
#include "res://shaders/cutscene_object_filter_space.gdshaderinc"

uniform bool flip_x = false;
uniform bool flip_y = false;
uniform bool invert_luma = false;
uniform bool invert_hue = false;
uniform bool invert_alpha = false;

void fragment() {
	vec2 q = object_point(UV, TEXTURE_PIXEL_SIZE);
	if (!inside_object(q)) {
		COLOR = texture(TEXTURE, UV);
	} else {
		vec2 middle = rect_min + rect_max;
		vec2 from = vec2(flip_x ? middle.x - q.x : q.x, flip_y ? middle.y - q.y : q.y);
		vec4 c = texture(TEXTURE, surface_uv(from, TEXTURE_PIXEL_SIZE));
		vec3 rgb = c.a > 0.0 ? c.rgb / c.a : vec3(0.0);
		if (invert_luma || invert_hue) {
			vec3 v = to_space(rgb, 0);
			if (invert_luma) {
				v.x = 1.0 - v.x;
			}
			if (invert_hue) {
				v.yz = -v.yz;
			}
			rgb = clamp(from_space(v, 0), 0.0, 1.0);
		}
		float a = invert_alpha && rect_known() ? 1.0 - c.a : c.a;
		COLOR = vec4(rgb * a, a);
	}
}
