// 「ルミナンスキー」（AviUtl2）。基準輝度・輝度範囲は 4096 で 1（輝度の全幅）。
// mode：0 暗い部分を透過、1 明るい部分を透過、2 基準部分を透過、3 基準部分を透過(補間無し)、
//       4 明暗部分を透過、5 明暗部分を透過(補間無し)。
// 補間ありは、基準輝度を中心に輝度範囲の幅で透明から不透明へなめらかに変わる。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://shaders/cutscene_object_filter_space.gdshaderinc"

uniform int mode = 0;
uniform float reference = 2048.0;
uniform float range = 512.0;

float ramp(float x, float width) {
	return width <= 0.0 ? step(0.0, x) : clamp(x / width, 0.0, 1.0);
}

void fragment() {
	vec4 source = texture(TEXTURE, UV);
	if (source.a <= 0.0) {
		COLOR = vec4(0.0);
	} else {
		vec3 c = source.rgb / source.a;
		float y = luma(c);
		float center = reference / 4096.0;
		float width = range / 4096.0;
		float gap = abs(y - center);
		float keep = 1.0;
		if (mode == 0) {
			keep = ramp(y - center + width * 0.5, width);
		} else if (mode == 1) {
			keep = 1.0 - ramp(y - center + width * 0.5, width);
		} else if (mode == 2) {
			keep = ramp(gap, width);
		} else if (mode == 3) {
			keep = gap > width ? 1.0 : 0.0;
		} else if (mode == 4) {
			keep = 1.0 - ramp(gap, width);
		} else {
			keep = gap <= width ? 1.0 : 0.0;
		}
		float alpha = source.a * keep;
		COLOR = vec4(c * alpha, alpha);
	}
}
