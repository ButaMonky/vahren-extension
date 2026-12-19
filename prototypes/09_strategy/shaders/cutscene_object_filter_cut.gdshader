// 切り取る効果（AviUtl2）。描画面の画素ごとに、物の画素で残すかを決める。
// mode 0「クリッピング」：keep_min〜keep_max の外を消す。shift だけ絵を動かす（中心の位置を変更）。
// mode 1「斜めクリッピング」：center を通り angle（0 で上を消す・時計回り）の線の片側を消す。
//   width が正なら線の両側 width/2 の帯を消し、負なら帯だけを残す。soft は境目をぼかす幅。
// mode 2「扇クリッピング」：center から見て start〜start+span（度、0 が上・時計回り）の扇形を消す。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://shaders/cutscene_object_filter_object_space.gdshaderinc"

uniform int mode = 0;
uniform vec2 keep_min = vec2(0.0);
uniform vec2 keep_max = vec2(0.0);
uniform vec2 shift = vec2(0.0);
uniform vec2 center = vec2(0.0);
uniform float angle = 0.0;
uniform float soft = 0.0;
uniform float width = 0.0;
uniform float start = 0.0;
uniform float span = 0.0;

float ramp(float d) {
	// d > 0 が残す側。soft の幅で 0〜1 にする。
	return soft > 0.0 ? clamp(d / soft + 0.5, 0.0, 1.0) : step(0.0, d);
}

void fragment() {
	vec2 q = object_point(UV, TEXTURE_PIXEL_SIZE);
	float keep = 1.0;
	vec2 from = q;
	if (mode == 0) {
		from = q - shift;
		keep = all(greaterThanEqual(from, keep_min)) && all(lessThanEqual(from, keep_max)) ? 1.0 : 0.0;
	} else if (mode == 1) {
		float a = radians(angle);
		// 線に直角で、角度 0 のとき上を向く向き。角度 0 は線の下側を消す（AviUtl2 の 雲・水面・扇型 の台本がこの向きで使う）。
		vec2 up = vec2(sin(a), -cos(a));
		float d = dot(q - center, up);
		if (width == 0.0) {
			keep = ramp(d);
		} else if (width > 0.0) {
			keep = ramp(abs(d) - width * 0.5);
		} else {
			keep = ramp(-width * 0.5 - abs(d));
		}
	} else {
		vec2 v = q - center;
		if (length(v) > 0.0 && abs(span) > 0.0) {
			float turn = degrees(atan(v.x, -v.y));
			float lo = min(start, start + span);
			float around = mod(turn - lo, 360.0);
			float wide = min(abs(span), 360.0);
			// 扇の中なら負、外なら正の、弧に沿った距離（画素）。
			float r = length(v);
			float inside_by = min(around, wide - around);
			float outside_by = min(around - wide, 360.0 - around);
			float d = around <= wide ? -radians(inside_by) * r : radians(outside_by) * r;
			keep = ramp(d);
		}
	}
	vec4 c = texture(TEXTURE, surface_uv(from, TEXTURE_PIXEL_SIZE));
	COLOR = c * keep;
}
