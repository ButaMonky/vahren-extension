// カメラ制御の光源（AviUtl2 の 平行光源・スポット光源・点光源・環境光・ライトブルーム・材質設定）。
// 描画面の画素ごとに、物の面の上の 3D の位置を出し、光の向きと面の向きから明るさを掛ける。
// 値は cutscene_camera_lights.gd の values が作る。計算は同じファイルの shade と同じ（影を除く）。
// 影：影を付ける光は、同じカメラ制御の他の物（s_occluders）の面を光の方へ向かう線が通る所で、その物の透明度だけさえぎられる。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://shaders/cutscene_object_filter_object_space.gdshaderinc"

const int MAX_LIGHTS = 10;
const int MAX_OCCLUDERS = 8;
// 物の画素 → カメラを掛ける前の舞台の点。
uniform vec2 s_place_x = vec2(1.0, 0.0);
uniform vec2 s_place_y = vec2(0.0, 1.0);
uniform vec2 s_place_origin = vec2(0.0);
// 面：pivot（舞台の点）での奥行き s_depth と、ずれたときの奥行きの変化 s_slope。
uniform vec2 s_pivot = vec2(0.0);
uniform float s_depth = 0.0;
uniform vec2 s_slope = vec2(0.0);
uniform vec3 s_normal = vec3(0.0, 0.0, -1.0);
uniform vec3 s_eye = vec3(0.0, 0.0, -1024.0);
uniform vec2 s_mid = vec2(960.0, 540.0);
uniform vec3 s_ambient = vec3(1.0);
// 光沢度（0〜1）。負なら照り返しなし。
uniform float s_shine = -1.0;
uniform int s_count = 0;
uniform int s_kinds[MAX_LIGHTS];
uniform vec3 s_colors[MAX_LIGHTS];
uniform vec3 s_positions[MAX_LIGHTS];
uniform vec3 s_directions[MAX_LIGHTS];
uniform float s_decays[MAX_LIGHTS];
uniform vec2 s_cones[MAX_LIGHTS];
uniform int s_shadows[MAX_LIGHTS];
// 影を落とす他の物：面（pivot・奥行き・傾き）と、カメラ前の舞台の点 → その物の絵の uv。
uniform int s_occluder_count = 0;
uniform sampler2D s_occluders[MAX_OCCLUDERS] : filter_linear, repeat_disable;
uniform vec2 s_occluder_x[MAX_OCCLUDERS];
uniform vec2 s_occluder_y[MAX_OCCLUDERS];
uniform vec2 s_occluder_origin[MAX_OCCLUDERS];
uniform vec2 s_occluder_pivot[MAX_OCCLUDERS];
uniform float s_occluder_depth[MAX_OCCLUDERS];
uniform vec2 s_occluder_slope[MAX_OCCLUDERS];
// ライトブルーム：明るすぎてあふれた分を s_bloom_reach（描画面の画素）の範囲へにじませる強さ。
uniform float s_bloom = 0.0;
uniform float s_bloom_reach = 0.0;

// j 番の影を落とす物の透明度。互換の描き方（GLES3）は絵の配列を変数の番号で引けないので、番号ごとに書く。
float occluder_alpha(int j, vec2 uv) {
	if (j == 0) { return texture(s_occluders[0], uv).a; }
	if (j == 1) { return texture(s_occluders[1], uv).a; }
	if (j == 2) { return texture(s_occluders[2], uv).a; }
	if (j == 3) { return texture(s_occluders[3], uv).a; }
	if (j == 4) { return texture(s_occluders[4], uv).a; }
	if (j == 5) { return texture(s_occluders[5], uv).a; }
	if (j == 6) { return texture(s_occluders[6], uv).a; }
	return texture(s_occluders[7], uv).a;
}

// world から toward の向きへ進む線を、他の物がさえぎる割合（0〜1、1 は届く）。limit より先の物はさえぎらない。
float reach_light(vec3 world, vec3 toward, float limit) {
	float through = 1.0;
	for (int j = 0; j < MAX_OCCLUDERS; j++) {
		if (j >= s_occluder_count) {
			break;
		}
		// 面：z = 奥行き + 傾き・(舞台の点 - pivot)。舞台の点 = world.xy + 画面の中心。
		float facing = toward.z - dot(s_occluder_slope[j], toward.xy);
		if (abs(facing) < 1e-5) {
			continue;
		}
		float t = (s_occluder_depth[j] + dot(s_occluder_slope[j], world.xy + s_mid - s_occluder_pivot[j]) - world.z) / facing;
		if (t <= 1.0 || t >= limit) {
			continue;
		}
		vec2 point = (world + toward * t).xy + s_mid;
		vec2 uv = s_occluder_x[j] * point.x + s_occluder_y[j] * point.y + s_occluder_origin[j];
		if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
			continue;
		}
		through *= 1.0 - occluder_alpha(j, uv);
	}
	return through;
}

// 物の画素 q の、色に掛ける倍率（rgb）と、照り返しで足す光（rgb）。with_shadow が偽なら影を見ない（ブルームの点用）。
void lit(vec2 q, bool with_shadow, out vec3 gain, out vec3 gloss) {
	vec2 point = s_place_x * q.x + s_place_y * q.y + s_place_origin;
	vec3 world = vec3(point - s_mid, s_depth + dot(s_slope, point - s_pivot));
	vec3 normal = normalize(s_normal);
	vec3 view = s_eye - world;
	if (dot(normal, view) < 0.0) {
		normal = -normal;
	}
	view = normalize(view);
	gain = s_ambient;
	gloss = vec3(0.0);
	for (int i = 0; i < MAX_LIGHTS; i++) {
		if (i >= s_count) {
			break;
		}
		vec3 toward = -s_directions[i];
		float strength = 1.0;
		float limit = 1e9;
		if (s_kinds[i] != 0) {
			vec3 reach = s_positions[i] - world;
			float distance = length(reach);
			toward = reach / max(distance, 1e-6);
			limit = distance;
			strength = 1.0 / (1.0 + s_decays[i] * 10.0 * pow(distance / 1024.0, 2.0));
			if (s_kinds[i] == 2) {
				strength *= smoothstep(s_cones[i].x, s_cones[i].y, dot(s_directions[i], -toward));
			}
		}
		if (with_shadow && s_shadows[i] != 0 && s_occluder_count > 0 && strength > 0.0) {
			strength *= reach_light(world, toward, limit);
		}
		float facing = max(dot(normal, toward), 0.0);
		gain += s_colors[i] * facing * strength;
		if (s_shine >= 0.0 && facing > 0.0) {
			vec3 half_way = normalize(toward + view);
			float power = mix(2.0, 128.0, s_shine);
			gloss += s_colors[i] * strength * pow(max(dot(normal, half_way), 0.0), power) * s_shine;
		}
	}
}

// 描画面の uv の、光を当てた後の色（乗算済み、あふれた分は切らない）。
vec4 shaded(sampler2D image, vec2 uv, vec2 pixel_size, bool with_shadow) {
	vec4 c = texture(image, uv);
	if (c.a <= 0.0) {
		return vec4(0.0);
	}
	vec3 gain;
	vec3 gloss;
	lit(object_point(uv, pixel_size), with_shadow, gain, gloss);
	return vec4(c.rgb * gain + gloss * c.a, c.a);
}

void fragment() {
	vec4 c = shaded(TEXTURE, UV, TEXTURE_PIXEL_SIZE, true);
	vec3 rgb = c.rgb;
	float a = c.a;
	if (s_bloom > 0.0 && s_bloom_reach > 0.5) {
		// あふれた分（1 を超えた明るさ）を、輪を重ねた点から集めてにじませる。
		vec3 glow = vec3(0.0);
		float weight = 0.0;
		for (int ring = 0; ring < 4; ring++) {
			float distance = s_bloom_reach * (float(ring) + 0.5) / 4.0;
			float w = exp(-2.0 * pow((float(ring) + 0.5) / 4.0, 2.0));
			for (int k = 0; k < 8; k++) {
				float angle = (float(k) + 0.5 * float(ring)) * 0.785398;
				vec2 offset = vec2(cos(angle), sin(angle)) * distance * TEXTURE_PIXEL_SIZE;
				vec4 s = shaded(TEXTURE, UV + offset, TEXTURE_PIXEL_SIZE, false);
				glow += max(s.rgb - vec3(s.a), vec3(0.0)) * w;
				weight += w;
			}
		}
		vec3 extra = glow / max(weight, 1e-6) * s_bloom;
		rgb += extra;
		a = max(a, clamp(max(extra.r, max(extra.g, extra.b)), 0.0, 1.0));
	}
	COLOR = vec4(clamp(rgb, vec3(0.0), vec3(a)), a);
}
