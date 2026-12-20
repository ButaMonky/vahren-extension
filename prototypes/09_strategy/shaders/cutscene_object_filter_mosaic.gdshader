// 「モザイク」（AviUtl2）。物の今の範囲の左上から size（物の画素）の升目に区切り、升目ごとに平均の色で塗る。
// タイル風なら升目の右と下の縁を暗くして、タイルを並べたように見せる。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://shaders/cutscene_object_filter_object_space.gdshaderinc"

uniform float size = 1.0;
uniform bool tile = false;

void fragment() {
	vec2 q = object_point(UV, TEXTURE_PIXEL_SIZE);
	if (size <= 1.0 || !inside_object(q)) {
		COLOR = texture(TEXTURE, UV);
	} else {
		vec2 origin = rect_known() ? rect_min : vec2(0.0);
		vec2 cell = floor((q - origin) / size);
		vec2 corner = origin + cell * size;
		vec4 total = vec4(0.0);
		const int N = 6;
		for (int y = 0; y < N; y++) {
			for (int x = 0; x < N; x++) {
				vec2 p = corner + (vec2(float(x), float(y)) + 0.5) / float(N) * size;
				if (rect_known()) {
					p = clamp(p, rect_min, rect_max);
				}
				total += texture(TEXTURE, surface_uv(p, TEXTURE_PIXEL_SIZE));
			}
		}
		vec4 c = total / float(N * N);
		if (tile) {
			vec2 local = (q - corner) / size;
			float edge = max(local.x, local.y);
			float rim = min(local.x, local.y);
			float shade = edge > 1.0 - 1.5 / size ? 0.6 : (rim < 1.5 / size ? 1.25 : 1.0);
			c.rgb = clamp(c.rgb * shade, vec3(0.0), vec3(c.a));
		}
		COLOR = c;
	}
}
