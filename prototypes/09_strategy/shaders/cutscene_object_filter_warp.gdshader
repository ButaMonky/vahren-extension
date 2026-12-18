// 絵の画素の並びを動かす効果（AviUtl2）。描画面の画素ごとに、物の画素でどこから色を持ってくるかを決める。
// 元の範囲（rect_min〜rect_max）の外から持ってくる所は透明にする。
// mode 0「ローテーション」：範囲の中心のまわりに quarter×90度（時計回り）回す。
// mode 1「リサイズ」：範囲の中心から scale 倍にする。nearest なら補間しない。
// mode 2「画像ループ」：範囲を count 回並べる。offset だけ中身をずらす。
// mode 3「ミラー」：kept の部分を残し、axis（0 で上下、1 で左右）の line で折り返した写しを copy に置く。
//   写しは alpha 倍で、元の絵の fade_edge から離れるほど fade_rate で薄くなる。shift だけ全体を動かす。
// mode 4「ラスター」：行（vertical なら列）ごとに amplitude だけ横（縦）へ波打たせる。
// mode 5「波紋」：center から広がる輪の波で、中心からの向きに絵をずらす。
// mode 6「極座標変換」：絵の横を角度、縦を半径に置き換えて円にする。
// mode 7「領域拡張」：kept（広げた後の範囲）の中に、shift だけずらした元の絵を置く。fill なら元の絵の端の色で埋める。
// mode 8「インターレース解除」：物の画素の行で、field 0 は 1・3・5…行目、1 は 2・4・6…行目を残し、
//   残さない行は上下の行の平均で埋める。2「二重化」は 1・3・5…行目をそれぞれ次の行へ写す。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://shaders/cutscene_object_filter_object_space.gdshaderinc"

uniform int mode = 0;
uniform int quarter = 0;
uniform vec2 scale = vec2(1.0);
uniform bool nearest = false;
uniform vec2 offset = vec2(0.0);
uniform int axis = 0;
uniform vec2 kept_min = vec2(0.0);
uniform vec2 kept_max = vec2(0.0);
uniform vec2 copy_min = vec2(0.0);
uniform vec2 copy_max = vec2(0.0);
uniform float line = 0.0;
uniform float fade_edge = 0.0;
uniform float fade_rate = 0.0;
uniform float alpha = 1.0;
uniform vec2 shift = vec2(0.0);
uniform bool vertical = false;
uniform float amplitude = 0.0;
uniform float wavelength = 100.0;
uniform float phase = 0.0;
uniform float bias = 0.0;
uniform bool random_amplitude = false;
uniform vec2 center = vec2(0.0);
uniform float front = 0.0;
uniform float ripples = 0.0;
uniform float gap = 0.0;
uniform float swell = 0.0;
uniform bool spreading = true;
uniform float inner = 0.0;
uniform float outer = 1.0;
uniform float turn = 0.0;
uniform float swirl = 0.0;
uniform bool fill = false;
uniform int field = 0;

bool within(vec2 q, vec2 lo, vec2 hi) {
	return all(greaterThanEqual(q, lo)) && all(lessThanEqual(q, hi));
}

// 物の画素 q の色。元の範囲の外なら透明。
vec4 fetch(sampler2D image, vec2 q, vec2 pixel_size) {
	if (rect_known() && !within(q, rect_min, rect_max)) {
		return vec4(0.0);
	}
	return texture(image, surface_uv(q, pixel_size));
}

float hash(float n) {
	return fract(sin(n * 12.9898 + 78.233) * 43758.5453);
}

// 波紋の、中心からの距離 d での高さ（-1〜1 に包絡線を掛けたもの）。
float ripple_wave(float d) {
	float behind = front - d;
	if (spreading && behind < 0.0) {
		return 0.0;
	}
	float packet = max(swell, 1.0) * wavelength;
	float envelope = 1.0;
	if (ripples > 0.0) {
		float period = packet + max(gap, 0.0);
		float k = floor(behind / period);
		if (k < 0.0 || k >= ripples) {
			return 0.0;
		}
		float into = behind - k * period;
		if (into > packet) {
			return 0.0;
		}
		envelope = sin(3.14159265 * into / packet);
	} else if (swell > 0.0 && spreading) {
		envelope = clamp(behind / packet, 0.0, 1.0);
	}
	return envelope * sin(6.28318531 * (d - front) / wavelength);
}

void fragment() {
	vec2 q = object_point(UV, TEXTURE_PIXEL_SIZE);
	vec2 middle = (rect_min + rect_max) * 0.5;
	vec2 size = rect_max - rect_min;
	vec4 c = vec4(0.0);
	if (mode == 0) {
		vec2 v = q - middle;
		int k = ((quarter % 4) + 4) % 4;
		// 時計回りに回した後の点から、回す前の点へ戻す。
		vec2 from = k == 1 ? vec2(v.y, -v.x) : k == 2 ? -v : k == 3 ? vec2(-v.y, v.x) : v;
		c = fetch(TEXTURE, middle + from, TEXTURE_PIXEL_SIZE);
	} else if (mode == 1) {
		vec2 from = middle + (q - middle) / max(scale, vec2(1e-6));
		if (nearest && rect_known()) {
			from = rect_min + floor(from - rect_min) + 0.5;
		}
		c = fetch(TEXTURE, from, TEXTURE_PIXEL_SIZE);
	} else if (mode == 2) {
		if (rect_known() && within(q, kept_min, kept_max)) {
			vec2 from = rect_min + mod(q - kept_min - offset, size);
			c = fetch(TEXTURE, from, TEXTURE_PIXEL_SIZE);
		}
	} else if (mode == 3) {
		vec2 p = q - shift;
		if (within(p, kept_min, kept_max)) {
			c = fetch(TEXTURE, p, TEXTURE_PIXEL_SIZE);
		} else if (within(p, copy_min, copy_max)) {
			vec2 s = p;
			if (axis == 0) {
				s.y = 2.0 * line - p.y;
			} else {
				s.x = 2.0 * line - p.x;
			}
			float d = axis == 0 ? abs(fade_edge - s.y) : abs(fade_edge - s.x);
			c = fetch(TEXTURE, s, TEXTURE_PIXEL_SIZE) * alpha * clamp(1.0 - fade_rate * d, 0.0, 1.0);
		}
	} else if (mode == 4) {
		float along = vertical ? q.x - rect_min.x : q.y - rect_min.y;
		float cycle = along / max(wavelength, 1e-6) + phase;
		float a = amplitude;
		if (random_amplitude) {
			a *= hash(floor(cycle));
		}
		float move = a * clamp(sin(6.28318531 * cycle) + bias, -1.0, 1.0);
		c = fetch(TEXTURE, vertical ? q - vec2(0.0, move) : q - vec2(move, 0.0), TEXTURE_PIXEL_SIZE);
	} else if (mode == 5) {
		vec2 v = q - center;
		float d = length(v);
		vec2 out_dir = d > 0.0 ? v / d : vec2(0.0);
		c = fetch(TEXTURE, q - out_dir * amplitude * ripple_wave(d), TEXTURE_PIXEL_SIZE);
	} else if (mode == 7) {
		if (!rect_known() || within(q, kept_min, kept_max)) {
			vec2 p = q - shift;
			if (fill && rect_known()) {
				p = clamp(p, rect_min + 0.5, rect_max - 0.5);
			}
			c = fetch(TEXTURE, p, TEXTURE_PIXEL_SIZE);
		}
	} else if (mode == 8) {
		if (!rect_known()) {
			c = fetch(TEXTURE, q, TEXTURE_PIXEL_SIZE);
		} else {
			float rows = max(floor(size.y + 0.5), 1.0);
			float row = clamp(floor(q.y - rect_min.y), 0.0, rows - 1.0);
			float parity = mod(row, 2.0);
			if (field == 2) {
				c = fetch(TEXTURE, vec2(q.x, rect_min.y + row - parity + 0.5), TEXTURE_PIXEL_SIZE);
			} else if (int(parity) == field) {
				c = fetch(TEXTURE, vec2(q.x, rect_min.y + row + 0.5), TEXTURE_PIXEL_SIZE);
			} else {
				bool has_up = row >= 1.0;
				bool has_down = row + 1.0 <= rows - 1.0;
				vec4 up = fetch(TEXTURE, vec2(q.x, rect_min.y + row - 0.5), TEXTURE_PIXEL_SIZE);
				vec4 down = fetch(TEXTURE, vec2(q.x, rect_min.y + row + 1.5), TEXTURE_PIXEL_SIZE);
				c = has_up && has_down ? (up + down) * 0.5 : has_up ? up : has_down ? down : vec4(0.0);
			}
		}
	} else {
		vec2 v = q - middle;
		float r = length(v);
		if (rect_known() && r >= inner && r <= outer && outer > inner) {
			float around = degrees(atan(v.x, -v.y)) - turn - swirl * 360.0 * (r - inner) / (outer - inner);
			float u = fract(around / 360.0);
			float y = (outer - r) / (outer - inner);
			c = fetch(TEXTURE, kept_min + vec2(u, y) * (kept_max - kept_min), TEXTURE_PIXEL_SIZE);
		}
	}
	COLOR = c;
}
