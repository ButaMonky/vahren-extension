// 演出のフィルタ「縁取り」「シャドー」「グロー」の下ごしらえ。形（透明でない所）から1色の影絵を作る。
// mode 0：外側へ size だけ広げる（縁取り）。mode 1：offset だけずらす（シャドー）。mode 2：明るい所だけ取り出す（グロー）。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform int mode = 0;
uniform float size = 0.0;
uniform vec2 offset = vec2(0.0);
uniform vec4 fill : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float threshold = 0.4;

void fragment() {
	if (mode == 0) {
		float a = texture(TEXTURE, UV).a;
		if (size > 0.0) {
			int rings = int(clamp(ceil(size * 2.0), 2.0, 32.0));
			int spokes = int(clamp(ceil(size * 8.0), 16.0, 96.0));
			for (int r = 1; r <= rings; r++) {
				float dist = size * float(r) / float(rings);
				for (int s = 0; s < spokes; s++) {
					float ang = 6.2831853 * (float(s) + 0.5 * float(r % 2)) / float(spokes);
					a = max(a, texture(TEXTURE, UV + vec2(cos(ang), sin(ang)) * dist * TEXTURE_PIXEL_SIZE).a);
				}
			}
		}
		COLOR = vec4(fill.rgb, a * fill.a);
	} else if (mode == 1) {
		float a = texture(TEXTURE, UV - offset * TEXTURE_PIXEL_SIZE).a;
		COLOR = vec4(fill.rgb, a * fill.a);
	} else {
		vec4 c = texture(TEXTURE, UV);
		float bright = max(max(c.r, c.g), c.b);
		float w = smoothstep(threshold, min(1.0, threshold + 0.1), bright) * c.a;
		COLOR = vec4(c.rgb, w);
	}
}
