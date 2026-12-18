// 「グロー」の光の筋。lines 本の線（クロス4本なら2本の線）を angle から等しい角度で並べ、
// 線に沿って両側へ length（描画面の画素）まで、離れるほど弱く読む。ratio で1本おきの線の長さを変える。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

const int TAPS = 32;

uniform int lines = 2;
uniform float angle = 25.0;
uniform float length_px = 50.0;
uniform float ratio = 100.0;
// 物の向き（描画面での回転、度）。
uniform float turn = 0.0;

void fragment() {
	vec4 total = vec4(0.0);
	for (int k = 0; k < 6; k++) {
		if (k >= lines) {
			break;
		}
		float a = radians(angle + turn) + PI * float(k) / float(lines);
		vec2 dir = vec2(sin(a), -cos(a));
		float reach = length_px * (k % 2 == 1 ? ratio / 100.0 : 1.0);
		if (reach < 0.5) {
			continue;
		}
		vec4 line = vec4(0.0);
		for (int i = 1; i <= TAPS; i++) {
			float t = float(i) / float(TAPS);
			float w = (1.0 - t) * (1.0 - t);
			vec2 offset = dir * reach * t * TEXTURE_PIXEL_SIZE;
			line += (texture(TEXTURE, UV + offset) + texture(TEXTURE, UV - offset)) * w;
		}
		total += line * (3.0 / float(TAPS));
	}
	COLOR = total + texture(TEXTURE, UV);
}
