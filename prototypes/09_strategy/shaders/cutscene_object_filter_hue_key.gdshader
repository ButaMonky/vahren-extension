// 「特定色域変換」と「クロマキー」（AviUtl2）。本体と同じく、まず 1 画素ごとに「選ぶ度合い」を作る。
//   色味（Cb・Cr）の向きと大きさを基準の色と比べ、向きの差 dh（半周で 1）と大きさの差を範囲から外れた分だけ数える。
//   a ＝ min(8×(max(dh−色相範囲/256, 0) ＋ max(|C−基準C|−彩度範囲/256×基準C, 0)), 1)  … 0 で選ぶ、1 で選ばない
//   x ＝ max(|C−基準C|/基準C, 8×max(dh−色相範囲/256, 0))  … 色彩補正で使う、基準からの離れ具合
// 境界補正 n が 1 以上なら、a を周り (2n+1)×(2n+1) の a の割合で max(1＋n×(割合×a−1), 0) に置き換える。
// mode 0 特定色域変換：選んだ所の色味を変換後の色の色味へ、輝度を 変換後の輝度×Y/max(Y, 変換前の輝度) へ（a の分だけ残す）。
// mode 1 クロマキー：透明度に a を掛ける（透過補正なら min(x, 1) も掛ける）。
// 色彩補正：0＜x＜1 の所の色味を、基準の色味から (元の色味−基準の色味)/x だけ離した色味に直す。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://shaders/cutscene_object_filter_space.gdshaderinc"

uniform int mode = 0;
uniform vec3 key_color = vec3(0.0);
uniform vec3 target_color = vec3(1.0);
uniform float hue_range = 16.0;
uniform float saturation_range = 96.0;
uniform float edge = 1.0;
uniform bool color_fix = false;
uniform bool alpha_fix = false;

// x、Cb、Cr、a を返す。透明な所は「選ばない」。
vec4 judge(sampler2D image, vec2 uv, vec2 key, float key_size, float key_turn) {
	vec4 s = texture(image, uv);
	if (s.a < 0.001) {
		return vec4(0.0, 0.0, 0.0, 1.0);
	}
	vec3 v = to_ycc(s.rgb / s.a);
	float size = length(v.yz);
	float turn = size > 0.0 ? atan(v.z, v.y) / PI : 0.0;
	float gap = abs(turn - key_turn);
	if (gap >= 1.0) {
		gap = 2.0 - gap;
	}
	float hue_out = max(gap - hue_range / 256.0, 0.0);
	float size_out = max(abs(size - key_size) - saturation_range / 256.0 * key_size, 0.0);
	return vec4(max(abs(key_size - size) / key_size, hue_out * 8.0), v.y, v.z, min((hue_out + size_out) * 8.0, 1.0));
}

vec2 fix_chroma(vec4 m, vec2 key) {
	float x = color_fix ? m.x : 0.0;
	if (x < 0.001 || x >= 1.0) {
		return m.yz;
	}
	return clamp((m.yz - key) / x + key, vec2(-0.5), vec2(0.5));
}

void fragment() {
	vec4 source = texture(TEXTURE, UV);
	if (hue_range < 0.0) {
		// 基準の色が空のときは何もしない。
		COLOR = source;
	} else {
		vec2 key = to_ycc(key_color).yz;
		float key_size = max(length(key), 0.001);
		float key_turn = length(key) > 0.0 ? atan(key.y, key.x) / PI : 0.0;
		vec4 m = judge(TEXTURE, UV, key, key_size, key_turn);
		bool gone = mode == 0 ? source.a < 0.001 : m.a < 0.001;
		int n = int(round(edge));
		float a = m.a;
		if (!gone && n >= 1) {
			float sum = 0.0;
			for (int y = -n; y <= n; y++) {
				for (int x = -n; x <= n; x++) {
					sum += judge(TEXTURE, UV + vec2(float(x), float(y)) * TEXTURE_PIXEL_SIZE, key, key_size, key_turn).a;
				}
			}
			float side = float(2 * n + 1);
			a = max((sum * a / (side * side) - 1.0) * float(n) + 1.0, 0.0);
		}
		if (gone) {
			COLOR = vec4(0.0);
		} else if (mode == 0) {
			vec3 c = source.rgb / source.a;
			vec3 target = to_ycc(target_color);
			float key_luma = max(to_ycc(key_color).x, 0.001);
			float y = luma(c);
			float shifted = target.x * y / max(y, key_luma);
			vec2 chroma = fix_chroma(m, key);
			vec3 v = vec3(shifted + a * (y - shifted), target.yz + a * (chroma - target.yz));
			COLOR = vec4(from_ycc(v) * source.a, source.a);
		} else {
			float keep = a * min(max(m.x, alpha_fix ? 0.0 : 1.0), 1.0);
			float x = color_fix ? m.x : 0.0;
			if (x < 0.001 || x >= 1.0) {
				COLOR = source * keep;
			} else {
				vec3 v = vec3(luma(source.rgb / source.a), fix_chroma(m, key));
				COLOR = vec4(from_ycc(v) * source.a, source.a) * keep;
			}
		}
	}
}
