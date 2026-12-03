// ユニット・飾り・オブジェクト・足元の影を、1回の描画でまとめて描くシェーダー（MultiMesh 用）。
// 四角ごとの違いは C++（sprite_batch.cpp）が詰めた値で受け取る：
//   色（COLOR）：r = 奥行きの整数部分 / 255、g = 小数部分、b = (種類×4 + 陣営×2 + 光る) / 16、a = 余裕 / 4
//   追加の値（INSTANCE_CUSTOM）：アトラス（絵を1枚にまとめた画像）の中の場所 xy・大きさ zw
// 画素ごとに地形の深度の絵と比べ、地形の方が手前なら、ユニットは薄い影絵に、飾りは描かない。
// 後ろにユニットがいる木・飾りは、ユニットのすぐまわりを全部抜き、その外を網点（ディザ）で抜いて見せる（reveal_tex）。
//   動かない物の「陣営」の印が 1 の物（固い物・湯気など）は抜かない。
shader_type canvas_item;

#include "res://shaders/battle_surface_depth.gdshaderinc"

// ユニットまでの距離の絵（reveal_dist.gdshader の結果）。地図の reveal_origin から reveal_scale 画素ごとに1画素
uniform sampler2D reveal_tex : filter_nearest;
uniform sampler2D noise_tex : filter_nearest, repeat_enable;   // 64×64 のブルーノイズ
uniform bool reveal_on = false;
uniform vec2 reveal_origin = vec2(0.0);
uniform float reveal_scale = 2.0;
uniform float reveal_inner = 3.0;    // ユニットの輪郭からこの画素数までは木を全部抜く
uniform float reveal_edge = 14.0;    // そこから外へ、この幅で網点を薄くしていく
uniform int reveal_pattern = 0;      // 0 ブルーノイズ・1 Bayer 2×2・2 Bayer 4×4・3 Bayer 8×8
uniform int reveal_steps = 0;        // 0 なめらか・3 = 25/50/75% の3段・1 = 50% の1段
uniform int reveal_mode = 1;         // 0 網点で抜く・1 切り抜き（ふちをぼかし、半透明で残す）
uniform float reveal_opacity = 0.3;  // 切り抜き：穴の中の木の濃さ（0 で全部消す、1 で消さない）
uniform float fade_all = 0.0;        // 0 より大きいと、抜ける物すべてをこの割合で抜く（キーで一時的に）

float bayer(ivec2 p, int bits) {
	int v = 0;
	for (int i = 0; i < bits; i++) {
		int x = (p.x >> i) & 1;
		int y = (p.y >> i) & 1;
		v = v * 4 + (y == 0 ? (x == 0 ? 0 : 2) : (x == 0 ? 3 : 1));
	}
	return (float(v) + 0.5) / float(1 << (2 * bits));
}

// 地図の1ドットごとの「しきい値」（0〜1）
float threshold(ivec2 p) {
	if (reveal_pattern == 1) return bayer(p, 1);
	if (reveal_pattern == 2) return bayer(p, 2);
	if (reveal_pattern == 3) return bayer(p, 3);
	return texelFetch(noise_tex, ivec2(p.x & 63, p.y & 63), 0).r;
}

float quantize(float c) {
	if (c <= 0.0 || c >= 1.0 || reveal_steps == 0) return c;
	if (reveal_steps == 1) return 0.5;
	return clamp(round(c * 4.0) / 4.0, 0.25, 0.75);
}

uniform sampler2D depth_tex : filter_nearest;
uniform vec2 depth_origin = vec2(0.0);
uniform sampler2D motion_uv_tex : filter_nearest, repeat_disable;
uniform vec4 ghost0 : source_color = vec4(0.6, 0.75, 1.0, 1.0);
uniform vec4 ghost1 : source_color = vec4(1.0, 0.7, 0.65, 1.0);

varying vec2 world_pos;
varying vec4 info;
varying vec2 atlas_uv;
varying float corner_triangle;

void vertex() {
	if (INSTANCE_CUSTOM.z < 0.0 && INSTANCE_CUSTOM.w < 0.0) {
		// 右下を右上へ畳み、残る1枚を実際の三角形としてラスタライズする。
		if (UV.x > 0.5 && UV.y > 0.5) VERTEX = vec2(1.0, 0.0);
		ivec2 texel = ivec2(int(INSTANCE_CUSTOM.x) * 2, int(INSTANCE_CUSTOM.y));
		vec4 ab = texelFetch(motion_uv_tex, texel, 0);
		vec2 c = texelFetch(motion_uv_tex, texel + ivec2(1, 0), 0).xy;
		atlas_uv = ab.xy * (1.0 - VERTEX.x - VERTEX.y) + ab.zw * VERTEX.x + c * VERTEX.y;
		corner_triangle = 0.0;
	} else {
		atlas_uv = INSTANCE_CUSTOM.xy + UV * abs(INSTANCE_CUSTOM.zw);
		corner_triangle = INSTANCE_CUSTOM.z < 0.0 ? 1.0 : (INSTANCE_CUSTOM.w < 0.0 ? -1.0 : 0.0);
	}
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	info = COLOR;
}

void fragment() {
	// 対角線を画面上の距離でわずかに寄せ、左右反転時も境界を片方だけが受け持つ。
	if (abs(corner_triangle) > 0.5) {
		float side = UV.y - UV.x;
		float edge = 0.01 * fwidth(side);
		if ((corner_triangle > 0.0 && side > edge) || (corner_triangle < 0.0 && side <= edge)) discard;
	}
	float depth = floor(info.r * 255.0 + 0.5) + info.g;
	float code = floor(info.b * 16.0);
	float kind = floor(code / 4.0);
	float team = mod(floor(code / 2.0), 2.0);
	float flash = mod(code, 2.0);
	float margin = info.a * 4.0;
	vec4 c = texture(TEXTURE, atlas_uv);
	if (kind > 1.5) {
		c = vec4(0.0, 0.0, 0.0, 0.28 * c.a);      // 足元の影
	} else if (flash > 0.5) {
		c.rgb = mix(c.rgb, vec3(1.0), 0.7);
	}
	bool hidden = false;
	ivec2 size = textureSize(depth_tex, 0);
	ivec2 p = ivec2(floor(world_pos - depth_origin));
	if (p.x >= 0 && p.y >= 0 && p.x < size.x && p.y < size.y) {
		vec4 t = texelFetch(depth_tex, p, 0);
		if (t.b > 0.5) {
			float terrain = unpack_battle_depth(t.rg, t.b);
			hidden = terrain > depth + margin;
		}
	}
	// 木・飾りの後ろのユニットを、網点で抜いて見せる。ユニットのすぐまわりは全部抜き、外へ行くほど網点で残す
	if (!hidden && kind > 0.5 && kind < 1.5 && team < 0.5 && c.a > 0.0) {
		float cut = fade_all;
		if (reveal_on) {
			ivec2 rs = textureSize(reveal_tex, 0);
			ivec2 q = ivec2(floor((world_pos - reveal_origin) / reveal_scale));
			if (q.x >= 0 && q.y >= 0 && q.x < rs.x && q.y < rs.y) {
				vec4 m = texelFetch(reveal_tex, q, 0);
				if (m.a > 0.5) {
					float unit_depth = unpack_battle_depth(m.rg, m.a);
					if (depth > unit_depth + 0.25) {
						float d = m.b * 255.0 * reveal_scale;
						float k = d <= reveal_inner ? 1.0 : clamp(1.0 - (d - reveal_inner) / reveal_edge, 0.0, 1.0);
						cut = max(cut, reveal_mode == 1 ? smoothstep(0.0, 1.0, k) : quantize(k));
					}
				}
			}
		}
		if (reveal_mode == 1 && fade_all <= 0.0) {
			// 切り抜き：ふちはなめらかに、穴の中は半透明で残す
			c.a *= mix(1.0, reveal_opacity, cut);
			if (c.a <= 0.003) discard;
		} else if (cut >= 1.0 || (cut > 0.0 && threshold(ivec2(floor(world_pos))) < cut)) discard;
	}
	if (hidden) {
		if (kind > 0.5 || c.a < 0.5) {
			discard;
		}
		vec3 g = team > 0.5 ? ghost1.rgb : ghost0.rgb;
		c = vec4(mix(c.rgb, g, 0.65), 0.45);
	}
	COLOR = c;
}
