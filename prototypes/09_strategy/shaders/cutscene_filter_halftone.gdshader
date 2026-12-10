// 演出のフィルタ「ハーフトーン」。絵を升目に分け、升ごとの明るさ（または透明度・グラデーション）で
// 丸・四角・ひし形・輪・線の大きさを変えて並べる。大きい点はとなりの升へはみ出して、つながって見える。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform int shape = 0;          // 0 丸・1 四角・2 ひし形・3 輪・4 線
uniform int source = 0;         // 0 明るさ・1 透明度・2 直線のグラデーション・3 円のグラデーション
uniform float spacing = 12.0;   // 升の大きさ（px）
uniform float angle = 0.0;      // 升目の傾き（度）
uniform float stagger = 0.0;    // 段ごとに升を半分ずらす（0〜1）
uniform vec2 offset = vec2(0.0); // 升目を動かす（px）
uniform float min_size = 0.0;   // 点の大きさの下限（升に対する割合）
uniform float max_size = 1.0;   // 上限。1 を超えると点どうしがつながる
uniform float ring_width = 0.35; // 輪の太さ（半径に対する割合）
uniform float contrast = 1.0;   // 値の強め（ガンマ）
uniform bool invert = false;
uniform vec4 area = vec4(0.0, 0.0, 1.0, 1.0); // 元の絵の範囲（uv）
uniform vec2 grad_from = vec2(0.5, 0.0);      // グラデーションの始め（元の絵の範囲の割合）
uniform vec2 grad_to = vec2(0.5, 1.0);        // 終わり（円のときは中心と半径の端）
uniform bool use_color = true;
uniform vec4 dot_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec4 back_color : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform bool inside_only = true; // 元の絵の透明な所には点を置かない
uniform bool over_original = false; // 元の絵の上に点を重ねる

vec2 rot(vec2 v, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(c * v.x - s * v.y, s * v.x + c * v.y);
}

float ink(vec4 c, vec2 uv) {
	float v;
	if (source == 0) {
		v = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	} else if (source == 1) {
		v = c.a;
	} else {
		vec2 rel = (uv - area.xy) / area.zw;
		if (source == 2) {
			vec2 d = grad_to - grad_from;
			v = dot(rel - grad_from, d) / max(dot(d, d), 1e-6);
		} else {
			v = length(rel - grad_from) / max(length(grad_to - grad_from), 1e-6);
		}
	}
	v = clamp(v, 0.0, 1.0);
	if (invert) {
		v = 1.0 - v;
	}
	return pow(v, contrast);
}

void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE;
	vec2 size = 1.0 / px;
	vec2 pivot = size * 0.5;
	float a = radians(angle);
	vec2 q = rot(UV * size - pivot, -a) - offset;
	int row = int(floor(q.y / spacing));
	float best = 0.0;
	vec4 best_color = vec4(0.0);
	for (int dj = -1; dj <= 1; dj++) {
		int j = row + dj;
		float shift = (abs(j) % 2 == 1) ? 0.5 * stagger : 0.0;
		int col = int(floor(q.x / spacing - shift));
		for (int di = -1; di <= 1; di++) {
			int i = col + di;
			vec2 center = vec2((float(i) + 0.5 + shift) * spacing, (float(j) + 0.5) * spacing);
			vec2 center_uv = (rot(center + offset, a) + pivot) * px;
			vec4 c = texture(TEXTURE, center_uv);
			float v = ink(c, center_uv);
			if (inside_only && source != 1) {
				v *= c.a;
			}
			if (center_uv.x < 0.0 || center_uv.y < 0.0 || center_uv.x > 1.0 || center_uv.y > 1.0) {
				v = 0.0;
			}
			if (v <= 0.001) {
				continue;
			}
			float k = mix(min_size, max_size, v);
			vec2 d = q - center;
			float dist;
			if (shape == 4) {
				dist = abs(d.y) - k * spacing * 0.5;
			} else {
				// 面積が値に比例するよう、半径は平方根で決める（見た目の濃さが合う）。
				float r = sqrt(k) * spacing * 0.5 * (shape == 0 || shape == 3 ? 1.13 : 1.0);
				if (shape == 0) {
					dist = length(d) - r;
				} else if (shape == 1) {
					dist = max(abs(d.x), abs(d.y)) - r;
				} else if (shape == 2) {
					dist = (abs(d.x) + abs(d.y)) * 0.7071 - r;
				} else {
					float t = max(r * ring_width, 0.75);
					dist = abs(length(d) - (r - t * 0.5)) - t * 0.5;
				}
			}
			float cover = clamp(0.5 - dist, 0.0, 1.0);
			if (cover > best) {
				best = cover;
				best_color = c;
			}
		}
	}
	vec4 ink_color = use_color ? dot_color : vec4(best_color.rgb, 1.0);
	vec4 under = over_original ? texture(TEXTURE, UV) : back_color;
	float alpha = ink_color.a * best;
	float out_a = alpha + under.a * (1.0 - alpha);
	vec3 rgb = out_a > 0.0 ? (ink_color.rgb * alpha + under.rgb * under.a * (1.0 - alpha)) / out_a : vec3(0.0);
	COLOR = vec4(rgb, out_a);
}
