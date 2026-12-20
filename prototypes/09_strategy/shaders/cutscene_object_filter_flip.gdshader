// 「反転」（AviUtl2）。物の今の範囲の中で上下・左右を入れ替え、輝度・色相・透明度を反転する。
// 輝度反転は YCbCr の輝度だけ、色相反転は色味（Cb・Cr）の向きだけを逆にする。透明度の反転では透明な所が白になる。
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
		// 本体と同じく、ほぼ透明（0.001 未満）な所は色を変えない。透明度の反転では白にする。
		bool empty = c.a < 0.001;
		vec3 rgb = empty ? vec3(1.0) : c.rgb / c.a;
		if ((invert_luma || invert_hue) && !empty) {
			vec3 v = to_ycc(rgb);
			if (invert_luma) {
				v.x = 1.0 - v.x;
			}
			if (invert_hue) {
				v.yz = -v.yz;
			}
			rgb = from_ycc(v);
		}
		if (invert_alpha && rect_known()) {
			COLOR = empty ? vec4(1.0) : vec4(rgb * (1.0 - c.a), 1.0 - c.a);
		} else {
			COLOR = empty ? c : vec4(rgb * c.a, c.a);
		}
	}
}
