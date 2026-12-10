// 演出のフィルタの「抜き・切り替え・その他」：
// 0 クロマキー・1 カラーキー・2 クリッピング・3 ワイプ・4 モザイク・5 振動・6 色ずれ・7 反転・8 シャープ。
shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://shaders/cutscene_filter_noise.gdshaderinc"

uniform int mode = 0;
uniform vec4 area = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec4 key_color : source_color = vec4(0.0, 1.0, 0.0, 1.0);
uniform float similarity = 0.15;
uniform float softness = 0.1;
uniform float spill = 0.5;
uniform vec4 clip_px = vec4(0.0); // 上・下・左・右（px）
uniform int wipe = 0;             // 0 円・1 四角・2 時計・3 横・4 斜め・5 ブラインド
uniform float progress = 0.0;     // 0 で全部見え、1 で全部消える
uniform float feather = 0.0;
uniform bool invert_wipe = false;
uniform float angle = 0.0;
uniform float blinds = 8.0;
uniform vec2 center = vec2(0.5);
uniform float cell = 8.0;
uniform vec2 amount = vec2(0.0);
uniform float time = 0.0;
uniform float rate = 30.0;
uniform float seed = 0.0;
uniform float strength = 1.0;

vec2 cbcr(vec3 c) {
	return vec2(-0.168736 * c.r - 0.331264 * c.g + 0.5 * c.b, 0.5 * c.r - 0.418688 * c.g - 0.081312 * c.b);
}

void fragment() {
	vec2 size = 1.0 / TEXTURE_PIXEL_SIZE;
	vec2 pos = UV * size;
	vec2 origin = area.xy * size;
	vec2 area_px = area.zw * size;
	vec2 local = pos - origin; // 元の絵の左上からの px
	vec4 c = texture(TEXTURE, UV);
	if (mode == 0) {
		// 色の近さは明るさを除いた色の成分（CbCr）の距離で測る。影になった緑も抜ける。
		// 明るさで割ってそろえるので、影で暗くなった同じ色も同じ近さになる。
		const vec3 LUMA_W = vec3(0.299, 0.587, 0.114);
		float yk = max(dot(key_color.rgb, LUMA_W), 0.05);
		float yc = max(dot(c.rgb, LUMA_W), 0.05);
		vec2 k = cbcr(key_color.rgb);
		float d = distance(cbcr(c.rgb) * (yk / yc), k);
		float a = smoothstep(similarity, similarity + max(softness, 0.0001), d);
		vec3 rgb = c.rgb;
		if (spill > 0.0) {
			// にじみ取り：抜く色の方向の色みを、残す所から引く。
			vec2 dir = normalize(k + vec2(0.00001));
			vec2 q = cbcr(rgb);
			float along = max(dot(q, dir), 0.0) * spill;
			vec2 fixed_q = q - dir * along;
			float y = dot(rgb, vec3(0.299, 0.587, 0.114));
			rgb = vec3(y + 1.402 * fixed_q.y, y - 0.344136 * fixed_q.x - 0.714136 * fixed_q.y, y + 1.772 * fixed_q.x);
		}
		COLOR = vec4(clamp(rgb, 0.0, 1.0), c.a * a);
	} else if (mode == 1) {
		float d = distance(c.rgb, key_color.rgb);
		COLOR = vec4(c.rgb, c.a * smoothstep(similarity, similarity + max(softness, 0.0001), d));
	} else if (mode == 2) {
		bool keep = local.y >= clip_px.x && local.y < area_px.y - clip_px.y && local.x >= clip_px.z && local.x < area_px.x - clip_px.w;
		COLOR = keep ? c : vec4(0.0);
	} else if (mode == 3) {
		vec2 p = local - center * area_px;
		float half_diag = length(area_px) * 0.5;
		float edge;   // 境目までの距離（px、正で見える側）
		if (wipe == 0) {
			edge = (1.0 - progress) * half_diag - length(p);
		} else if (wipe == 1) {
			vec2 h = area_px * 0.5 * (1.0 - progress);
			edge = min(h.x - abs(p.x), h.y - abs(p.y));
		} else if (wipe == 2) {
			// 時計：上から時計回りに消える。
			float t = fract(atan(p.x, -p.y) / 6.2831853 + 1.0);
			edge = (t - progress) * length(p) * 6.2831853;
			if (progress >= 1.0) { edge = -1.0; }
			if (progress <= 0.0) { edge = 1.0; }
		} else {
			float a = radians(wipe == 4 ? angle + 45.0 : angle);
			vec2 dir = vec2(cos(a), sin(a));
			float extent = abs(dir.x) * area_px.x * 0.5 + abs(dir.y) * area_px.y * 0.5;
			float s = dot(p, dir);
			if (wipe == 5) {
				float band = 2.0 * extent / max(blinds, 1.0);
				float f = fract((s + extent) / band);
				edge = (f - progress) * band;
			} else {
				edge = s - (-extent + progress * 2.0 * extent);
			}
		}
		float keep = feather > 0.0 ? smoothstep(-feather * 0.5, feather * 0.5, edge) : step(0.0, edge);
		if (invert_wipe) {
			keep = 1.0 - keep;
		}
		COLOR = vec4(c.rgb, c.a * keep);
	} else if (mode == 4) {
		vec2 cell_pos = (floor(local / max(cell, 1.0)) + 0.5) * max(cell, 1.0);
		COLOR = texture(TEXTURE, (origin + cell_pos) / size);
	} else if (mode == 5) {
		float frame = floor(time * max(rate, 0.001));
		vec2 jitter = (vec2(fx_hash(vec3(frame, seed, 1.0)), fx_hash(vec3(frame, seed, 2.0))) * 2.0 - 1.0) * amount;
		vec2 uv = (pos - jitter) / size;
		COLOR = (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) ? vec4(0.0) : texture(TEXTURE, uv);
	} else if (mode == 6) {
		vec2 shift = amount / size;
		vec4 r = texture(TEXTURE, UV - shift);
		vec4 b = texture(TEXTURE, UV + shift);
		COLOR = vec4(r.r, c.g, b.b, max(c.a, max(r.a, b.a)));
	} else if (mode == 7) {
		COLOR = vec4(mix(c.rgb, 1.0 - c.rgb, strength), c.a);
	} else {
		vec2 px = TEXTURE_PIXEL_SIZE;
		vec4 around = texture(TEXTURE, UV + vec2(px.x, 0.0)) + texture(TEXTURE, UV - vec2(px.x, 0.0))
			+ texture(TEXTURE, UV + vec2(0.0, px.y)) + texture(TEXTURE, UV - vec2(0.0, px.y));
		vec3 sharp = c.rgb + (c.rgb * 4.0 - around.rgb) * strength;
		COLOR = vec4(clamp(sharp, 0.0, 1.0), c.a);
	}
}
