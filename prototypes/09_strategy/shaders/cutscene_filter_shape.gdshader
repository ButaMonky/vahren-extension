// 演出のフィルタの「図形」（mode 0）・「模様の塗り」（mode 1）・「ざらざらの陰影」（mode 2）。
// 図形は距離の式（SDF：境目からの距離）で描き、ふちは 1px でなめらかにする。
shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://shaders/cutscene_filter_noise.gdshaderinc"

uniform int mode = 0;
uniform vec4 area = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec4 fill : source_color = vec4(1.0);
uniform float opacity = 1.0;

// 図形
uniform int kind = 0;          // 0 円・1 輪・2 扇・3 四角・4 多角形・5 星・6 線
uniform vec2 center = vec2(0.5);
uniform float size = 50.0;      // 半径（px）。四角は半分の幅、線は長さ。
uniform float aspect = 1.0;     // 四角の縦／横
uniform float thickness = 10.0; // 輪の太さ（px）
uniform bool stroke = false;    // 線だけ
uniform float line_width = 4.0;
uniform int sides = 5;
uniform float inner_ratio = 0.5;
uniform float start_angle = 0.0; // 扇の始まり（度、0 で上、時計回り）
uniform float end_angle = 90.0;
uniform float trim_start = 0.0;  // 0〜1
uniform float trim_end = 1.0;
uniform float rotation = 0.0;    // 度
uniform float corner = 0.0;      // 角の丸め（px）
uniform int copies = 1;
uniform float copy_rotation = 0.0;
uniform float copy_scale = 1.0;
uniform vec2 copy_offset = vec2(0.0);
uniform float copy_opacity = 1.0;
uniform vec2 copy_anchor = vec2(0.5); // リピーターの回転の中心（area の割合）

// 模様
uniform int pattern = 0;        // 0 斜線・1 ドット・2 ハーフトーン
uniform float spacing = 16.0;
uniform float pattern_width = 0.5;
uniform float pattern_angle = 45.0;
uniform bool inside_only = true;

// ざらざらの陰影
uniform float shade_angle = 135.0; // 影の側の向き（度、0 で上）
uniform float depth = 40.0;        // 影の深さ（px）
uniform float strength = 0.6;
uniform float grain = 1.0;         // 粒の細かさ（px）
uniform vec4 shadow : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec4 highlight : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float highlight_strength = 0.0;
uniform float seed = 0.0;



vec2 rotate(vec2 p, float degrees) {
	float a = radians(degrees);
	float c = cos(a);
	float s = sin(a);
	return vec2(c * p.x + s * p.y, -s * p.x + c * p.y);
}

// 上を 0 として時計回りの角度（0〜1）。
float turn(vec2 p) {
	return fract(atan(p.x, -p.y) / (2.0 * PI) + 1.0);
}

float sd_polygon(vec2 p, float r, float n) {
	float an = PI / n;
	float a = atan(p.x, -p.y);
	float bn = mod(a + an, 2.0 * an) - an;
	return length(p) * cos(bn) - r * cos(an);
}

float sd_star(vec2 p, float r, float n, float m) {
	// 外の頂点 r、内の頂点 r*m の星。
	float an = PI / n;
	float a = atan(p.x, -p.y);
	float bn = mod(a + an, 2.0 * an) - an;
	vec2 q = length(p) * vec2(cos(bn), abs(sin(bn)));
	vec2 outer = vec2(r, 0.0);
	vec2 inner = r * m * vec2(cos(an), sin(an));
	vec2 e = inner - outer;
	vec2 w = q - outer;
	float h = clamp(dot(w, e) / dot(e, e), 0.0, 1.0);
	float d = length(w - e * h);
	float side = e.x * w.y - e.y * w.x;
	return side > 0.0 ? -d : d;
}

float shape_distance(vec2 p, float s) {
	if (kind == 0) {
		return length(p) - s;
	} else if (kind == 1) {
		return abs(length(p) - s) - thickness * 0.5;
	} else if (kind == 2) {
		float t = turn(p);
		float a0 = fract(start_angle / 360.0);
		float span = clamp((end_angle - start_angle) / 360.0, 0.0, 1.0);
		float inside_angle = fract(t - a0) <= span ? 1.0 : 0.0;
		float ring = thickness > 0.0 ? abs(length(p) - (s - thickness * 0.5)) - thickness * 0.5 : length(p) - s;
		if (inside_angle < 0.5) {
			// 角度の外は、扇の端の線までの距離（大まかでよい）。
			float to_start = abs(fract(t - a0 + 0.5) - 0.5);
			float to_end = abs(fract(t - (a0 + span) + 0.5) - 0.5);
			return max(ring, min(to_start, to_end) * 2.0 * PI * length(p));
		}
		return ring;
	} else if (kind == 3) {
		vec2 half_size = vec2(s, s * aspect) - vec2(corner);
		vec2 q = abs(p) - half_size;
		return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - corner;
	} else if (kind == 4) {
		return sd_polygon(p, s - corner, float(max(sides, 3))) - corner;
	} else if (kind == 5) {
		return sd_star(p, s, float(max(sides, 3)), inner_ratio) - corner;
	}
	// 線：中心から上へ長さ s。
	float y = clamp(-p.y, 0.0, s);
	return length(p - vec2(0.0, -y)) - line_width * 0.5;
}

// 線だけ・トリムパスの時の、輪郭に沿った位置（0〜1）。
float perimeter_position(vec2 p, float s) {
	if (kind == 6) {
		return clamp(-p.y / max(s, 0.001), 0.0, 1.0);
	}
	return turn(p);
}

float coverage(vec2 p, float s) {
	float d = shape_distance(p, s);
	if (stroke && kind != 1 && kind != 6) {
		d = abs(d) - line_width * 0.5;
	}
	float a = clamp(0.5 - d, 0.0, 1.0);
	if ((stroke || kind == 1 || kind == 6) && (trim_start > 0.0 || trim_end < 1.0)) {
		float t = perimeter_position(p, s);
		if (t < trim_start || t > trim_end) {
			a = 0.0;
		}
	}
	return a;
}

vec4 over(vec4 top, vec4 bottom) {
	float a = top.a + bottom.a * (1.0 - top.a);
	vec3 rgb = a > 0.0001 ? (top.rgb * top.a + bottom.rgb * bottom.a * (1.0 - top.a)) / a : vec3(0.0);
	return vec4(rgb, a);
}

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	vec2 tex_size = 1.0 / TEXTURE_PIXEL_SIZE;
	vec2 pos = UV * tex_size;
	vec2 origin = area.xy * tex_size;
	vec2 area_px = area.zw * tex_size;
	if (mode == 0) {
		float alpha = 0.0;
		vec2 anchor = origin + copy_anchor * area_px;
		vec2 c0 = origin + center * area_px;
		float scale = 1.0;
		float fade = 1.0;
		for (int i = 0; i < 64; i++) {
			if (i >= copies) {
				break;
			}
			float fi = float(i);
			// i 番目の複製：中心をリピーターの中心のまわりで回し、ずらし、大きさを変える。
			vec2 ci = anchor + rotate(c0 - anchor + copy_offset * fi, -copy_rotation * fi);
			vec2 p = rotate(pos - ci, rotation + copy_rotation * fi) / scale;
			alpha = max(alpha, coverage(p, size) * fade);
			scale *= copy_scale;
			fade *= copy_opacity;
		}
		COLOR = over(vec4(fill.rgb, fill.a * alpha * opacity), base);
	} else if (mode == 1) {
		vec2 p = rotate(pos, pattern_angle);
		float on = 0.0;
		if (pattern == 0) {
			float f = fract(p.x / spacing);
			on = clamp((pattern_width - abs(f - 0.5) * 2.0) * spacing * 0.5 + 0.5, 0.0, 1.0);
		} else {
			vec2 cell = (fract(p / spacing) - 0.5) * spacing;
			float r = pattern_width * spacing * 0.5;
			if (pattern == 2) {
				float lum = dot(base.rgb, vec3(0.299, 0.587, 0.114));
				r = spacing * 0.7 * sqrt(clamp(1.0 - lum, 0.0, 1.0));
			}
			on = clamp(r - length(cell) + 0.5, 0.0, 1.0);
		}
		float mask = inside_only ? base.a : 1.0;
		vec4 top = vec4(fill.rgb, fill.a * on * opacity * mask);
		COLOR = inside_only ? vec4(mix(base.rgb, fill.rgb, top.a), base.a) : over(top, base);
	} else {
		// 影の側の向きへ少しずつ進み、形の外に出る割合が多いほど、ふちに近い＝影が濃い。
		float a = radians(shade_angle);
		vec2 dir = vec2(sin(a), -cos(a));
		float outside = 0.0;
		float lit = 0.0;
		// 透明な所だけでなく、色が大きく変わる所（重なった別の形）も「形の外」とみなす。
		for (int i = 1; i <= 12; i++) {
			float step_px = depth * float(i) / 12.0;
			vec4 ahead = texture(TEXTURE, (pos + dir * step_px) / tex_size);
			vec4 behind_c = texture(TEXTURE, (pos - dir * step_px) / tex_size);
			outside += max(1.0 - ahead.a, step(0.12, distance(ahead.rgb, base.rgb)));
			lit += max(1.0 - behind_c.a, step(0.12, distance(behind_c.rgb, base.rgb)));
		}
		float shade = outside / 12.0;
		float shine = lit / 12.0;
		vec2 cell = floor(pos / max(grain, 1.0));
		float n1 = fx_hash(vec3(cell, seed));
		float n2 = fx_hash(vec3(cell, seed + 7.0));
		// 粒：ふちに近いほど暗い粒が増える（点描のような影）。
		float dark = step(n1, shade * strength) * shadow.a;
		float bright = step(n2, shine * highlight_strength) * highlight.a;
		vec3 rgb = mix(base.rgb, shadow.rgb, dark);
		rgb = mix(rgb, highlight.rgb, bright * (1.0 - dark));
		COLOR = vec4(rgb, base.a);
	}
}
