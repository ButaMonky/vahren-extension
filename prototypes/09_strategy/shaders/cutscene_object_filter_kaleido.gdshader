// 万華鏡（AviUtl2 に付いているスクリプトと同じ並べ方）。
// 元の絵から三角形 corner0（頂点）・corner1・corner2 を切り出し、中心のまわりに sides 個の扇を作って、
// 各扇を depth 段の小さな三角形に分けて、隣どうしが鏡写しになるように貼る。扇の脚の長さは leg、底は base。
// 新しい物の範囲（rect_min〜rect_max は元の範囲）は中心が同じで大きさ out_size。
// clip なら元の絵の外から持ってくる所は透明、そうでなければ端の色。circle なら直径 out_size.y の円の外を消す。
// spin だけ時計回りに回して置く（回転同期）。
// guide（表示位置確認）なら、万華鏡にせず元の絵を出し、切り出す三角形の外を暗くして縁に線を引く。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://shaders/cutscene_object_filter_object_space.gdshaderinc"

uniform vec2 corner0 = vec2(0.0);
uniform vec2 corner1 = vec2(0.0);
uniform vec2 corner2 = vec2(0.0);
uniform int sides = 6;
uniform int depth = 2;
uniform float leg = 100.0;
uniform float base = 100.0;
uniform vec2 out_size = vec2(0.0);
uniform bool clip = false;
uniform bool circle = false;
uniform float spin = 0.0;
uniform bool guide = false;

// 点 p から線分 a–b までの距離。
float to_segment(vec2 p, vec2 a, vec2 b) {
	vec2 ab = b - a;
	float t = clamp(dot(p - a, ab) / max(dot(ab, ab), 1e-6), 0.0, 1.0);
	return length(p - a - ab * t);
}

float side(vec2 p, vec2 a, vec2 b) {
	return (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x);
}

vec2 corner(int label) {
	return label == 0 ? corner0 : label == 1 ? corner1 : corner2;
}

int label_of(float a, float b, float order) {
	return int(mod((a + b) * order, 3.0));
}

vec2 toward(float angle) {
	return vec2(sin(angle), -cos(angle));
}

void fragment() {
	vec2 q = object_point(UV, TEXTURE_PIXEL_SIZE);
	if (guide) {
		vec4 c = (!rect_known() || (all(greaterThanEqual(q, rect_min)) && all(lessThanEqual(q, rect_max))))
			? texture(TEXTURE, UV) : vec4(0.0);
		float s0 = side(q, corner0, corner1);
		float s1 = side(q, corner1, corner2);
		float s2 = side(q, corner2, corner0);
		bool inside = (s0 >= 0.0 && s1 >= 0.0 && s2 >= 0.0) || (s0 <= 0.0 && s1 <= 0.0 && s2 <= 0.0);
		if (!inside) {
			c.rgb *= 0.35;
		}
		float edge = min(to_segment(q, corner0, corner1), min(to_segment(q, corner1, corner2), to_segment(q, corner2, corner0)));
		float line = 1.0 - smoothstep(1.0, 2.0, edge * object_scale());
		COLOR = mix(c, vec4(1.0, 0.2, 0.2, 1.0), line);
	} else {
		vec2 middle = (rect_min + rect_max) * 0.5;
		vec2 p = q - middle;
		// 回転同期で回した後の点から、回す前の点へ戻す。
		p = vec2(cos(spin) * p.x + sin(spin) * p.y, -sin(spin) * p.x + cos(spin) * p.y);
		if (leg <= 0.0 || abs(p.x) > out_size.x * 0.5 || abs(p.y) > out_size.y * 0.5
				|| (circle && length(p) > out_size.y * 0.5)) {
			COLOR = vec4(0.0);
		} else {
			float n = float(sides);
			float width = 6.28318531 / n;
			float around = atan(p.x, -p.y);
			float ri = mod(round((around - 3.14159265) / width), n);
			float rr = ri * width;
			vec2 e0 = toward(rr + 3.14159265 + 3.14159265 / n) * leg;
			vec2 e1 = toward(rr + 1.57079633) * base;
			float det = e0.x * e1.y - e0.y * e1.x;
			float s = (p.x * e1.y - p.y * e1.x) / det;
			float t = clamp((e0.x * p.y - e0.y * p.x) / det, 0.0, max(s, 0.0));
			float a = floor(max(s, 0.0));
			if (a > float(depth)) {
				COLOR = vec4(0.0);
			} else {
				float b = min(floor(t), a);
				float u = s - a;
				float w = t - b;
				// 偶数番目の扇は 0→1→2、奇数番目は逆回りに頂点を割り当てる。
				float order = mod(ri, 2.0) < 0.5 ? 1.0 : -1.0;
				vec2 from;
				if (w <= u) {
					from = corner(label_of(a, b, order)) * (1.0 - u) + corner(label_of(a + 1.0, b, order)) * (u - w)
						+ corner(label_of(a + 1.0, b + 1.0, order)) * w;
				} else {
					from = corner(label_of(a, b, order)) * (1.0 - w) + corner(label_of(a + 1.0, b + 1.0, order)) * u
						+ corner(label_of(a, b + 1.0, order)) * (w - u);
				}
				if (rect_known() && !clip) {
					from = clamp(from, rect_min + 0.5, rect_max - 0.5);
				}
				if (rect_known() && (any(lessThan(from, rect_min)) || any(greaterThan(from, rect_max)))) {
					COLOR = vec4(0.0);
				} else {
					COLOR = texture(TEXTURE, surface_uv(from, TEXTURE_PIXEL_SIZE));
				}
			}
		}
	}
}
