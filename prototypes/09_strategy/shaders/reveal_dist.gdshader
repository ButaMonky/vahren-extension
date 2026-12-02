// 目印の絵から「いちばん近いユニットまでの距離」を求める（横と縦の2回に分けて調べる）。
// 出力：r,g = そのユニットの奥行き、b = 距離（目印の絵の画素数 / 255）、a = 1（届く範囲にユニットがいる）
shader_type canvas_item;
render_mode blend_disabled, unshaded;

uniform sampler2D src : filter_nearest;
uniform bool horizontal = true;
uniform int reach = 8;            // 調べる幅（画素）
uniform float stretch_y = 0.8;    // 縦の距離を短く数える（穴を縦長にする）

void fragment() {
	ivec2 sz = textureSize(src, 0);
	ivec2 p = ivec2(UV * vec2(sz));
	float best = 1e9;
	vec2 dep = vec2(0.0);
	for (int k = -reach; k <= reach; k++) {
		ivec2 q = horizontal ? p + ivec2(k, 0) : p + ivec2(0, k);
		if (q.x < 0 || q.y < 0 || q.x >= sz.x || q.y >= sz.y) continue;
		vec4 m = texelFetch(src, q, 0);
		if (m.a < 0.5) continue;
		float d;
		if (horizontal) {
			d = abs(float(k));
		} else {
			float dx = m.b * 255.0;
			float dy = float(k) * stretch_y;
			d = sqrt(dx * dx + dy * dy);
		}
		if (d < best) {
			best = d;
			dep = m.rg;
		}
	}
	COLOR = best > 1e8 ? vec4(0.0) : vec4(dep, min(best, 255.0) / 255.0, 1.0);
}
