// 演出のフィルタの「生成する光」：放射の筋（mode 0）・光芒（mode 1）・レンズフレア（mode 2）。
// 光は加算で元の絵に足す（light_only なら光だけ）。位置は元の絵の範囲（area、uv）に対する割合。
shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://shaders/cutscene_filter_noise.gdshaderinc"

uniform int mode = 0;
uniform bool light_only = false;
uniform vec4 area = vec4(0.0, 0.0, 1.0, 1.0); // 元の絵の範囲（uv の x, y, 幅, 高さ）
uniform vec2 center = vec2(0.5);               // 光の中心（area の中の割合）
uniform float intensity = 1.0;
uniform float seed = 0.0;
uniform float time = 0.0;
uniform vec4 color_a : source_color = vec4(1.0);
uniform vec4 color_b : source_color = vec4(1.0);

// 放射の筋
uniform int count = 120;
uniform float inner = 0.1;         // 中心の抜き（短い辺の半分に対する割合）
uniform float length_min = 0.3;
uniform float length_max = 1.0;
uniform float width = 0.5;         // 筋の太さ（1本の受け持ちの角度に対する割合）
uniform float speed = 0.0;         // 1秒に流れる量（外向きが正）
uniform float variance = 0.6;      // 明るさのばらつき

// 光芒
uniform int rays = 8;
uniform float ray_length = 0.6;
uniform float ray_width = 0.01;
uniform float ray_jitter = 0.3;
uniform float rotation = 0.0;
uniform float core = 0.06;

// レンズフレア
uniform int ghosts = 6;
uniform float ghost_size = 0.08;
uniform float halo_radius = 0.35;
uniform float halo_width = 0.04;
uniform float streak = 0.8;
uniform int sparkles = 16;



float h1(float n) {
	return fx_hash(vec3(n, seed, 3.7));
}

vec3 hue_color(float h) {
	return clamp(abs(mod(h * 6.0 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0);
}

// 正六角形の距離（0 で中心、1 で辺）。
float hex_distance(vec2 p) {
	p = abs(p);
	return max(dot(p, vec2(0.8660254, 0.5)), p.y);
}

vec3 rays_light(vec2 d, float scale, float n_rays, float len, float w, float jitter, float rot, float seed_offset) {
	float r = length(d);
	float theta = atan(d.y, d.x) - rot;
	vec3 total = vec3(0.0);
	for (int k = 0; k < 32; k++) {
		if (float(k) >= n_rays) {
			break;
		}
		float a = TAU * float(k) / n_rays + (h1(float(k) + seed_offset) - 0.5) * jitter * TAU / n_rays;
		float l = len * (1.0 - jitter * h1(float(k) + 50.0 + seed_offset));
		vec2 dir = vec2(cos(a), sin(a));
		float along = dot(d, dir);
		if (along <= 0.0 || along > l) {
			continue;
		}
		float side = abs(dot(d, vec2(-dir.y, dir.x)));
		float taper = 1.0 - along / l;
		float thickness = max(w * taper, 0.0005);
		total += vec3(exp(-side * side / (thickness * thickness)) * taper * taper);
	}
	return total;
}

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	vec2 px_size = 1.0 / TEXTURE_PIXEL_SIZE;
	vec2 area_px = area.zw * px_size;
	float short_half = min(area_px.x, area_px.y) * 0.5;
	// 光の座標：中心からのずれを「短い辺の半分」を 1 として測る（縦横で丸く見える）。
	vec2 p = (UV - area.xy) / area.zw;
	vec2 d = (p - center) * area_px / short_half;
	vec3 light = vec3(0.0);
	if (mode == 0) {
		float r = length(d);
		float theta = atan(d.y, d.x) / TAU + 0.5;
		float n = float(count);
		float slot = floor(theta * n);
		float local = fract(theta * n);
		for (int j = -1; j <= 1; j++) {
			float s = slot + float(j);
			float id = mod(s + n, n);
			float offset = h1(id) - 0.5;
			float w = width * (0.4 + 1.2 * h1(id + 11.0));
			float distance_in_slot = abs(local - 0.5 - float(j) - offset * 0.6);
			float across = exp(-pow(distance_in_slot / max(w * 0.5, 0.01), 2.0));
			float len = mix(length_min, length_max, h1(id + 23.0));
			float flow = fract(h1(id + 37.0) + time * speed * (0.6 + 0.8 * h1(id + 41.0)));
			// 筋の始まり：中心の抜きの外側から、流れに合わせて外へ進む（内向きは speed を負に）。
			float far = 1.6;
			float start = inner + flow * (far - inner) - len * 0.5;
			float along = (r - start) / max(len, 0.001);
			float body = along > 0.0 && along < 1.0 ? sin(3.1415927 * along) : 0.0;
			float bright = 1.0 - variance * h1(id + 59.0);
			vec3 col = mix(color_a.rgb, color_b.rgb, h1(id + 71.0));
			light += col * across * body * bright;
		}
		light *= smoothstep(inner, inner + 0.15, r);
	} else if (mode == 1) {
		float r = length(d);
		light = rays_light(d, 1.0, float(rays), ray_length, ray_width, ray_jitter, rotation, 0.0) * color_a.rgb;
		light += color_b.rgb * exp(-r * r / max(core * core, 0.00001));
		light += color_a.rgb * exp(-r * 3.0) * 0.3;
	} else {
		float r = length(d);
		// 芯と光芒
		light += color_a.rgb * exp(-r * r / max(core * core, 0.00001)) * 1.5;
		// 光のまわりの柔らかいにじみ
		light += color_a.rgb * exp(-r * 4.0) * 0.35;
		light += color_a.rgb * rays_light(d, 1.0, float(rays), ray_length, ray_width, ray_jitter, rotation, 0.0) * 0.8;
		// 横の筋（アナモルフィック）
		light += color_b.rgb * exp(-d.y * d.y / 0.00012) * exp(-abs(d.x) / max(streak, 0.001)) * 0.9;
		// 虹の輪
		float ring = (r - halo_radius) / max(halo_width, 0.001);
		if (abs(ring) < 1.0) {
			light += hue_color(ring * 0.5 + 0.5) * (1.0 - ring * ring) * 0.35;
		}
		// ゴースト：光の位置から画面の中心を通る線の上に並ぶ六角形。
		vec2 axis = (vec2(0.5) - center) * area_px / short_half;
		for (int g = 0; g < 12; g++) {
			if (g >= ghosts) {
				break;
			}
			float t = mix(0.3, 2.0, h1(float(g) + 101.0));
			float size = ghost_size * mix(0.4, 1.8, h1(float(g) + 131.0));
			vec2 gp = d - axis * t;
			float hd = hex_distance(gp / size);
			float shape = hd < 1.0 ? mix(0.6, 1.0, hd) * smoothstep(1.0, 0.92, hd) : 0.0;
			vec3 tint = mix(color_b.rgb, hue_color(h1(float(g) + 151.0)), 0.6);
			light += tint * shape * 0.22;
		}
		// キラキラ（細い十字の星）
		for (int s = 0; s < 32; s++) {
			if (s >= sparkles) {
				break;
			}
			float a = TAU * h1(float(s) + 201.0);
			float dist = mix(0.15, 0.9, h1(float(s) + 211.0));
			vec2 sp = vec2(cos(a), sin(a)) * dist;
			vec2 q = d - sp;
			float size = mix(0.01, 0.035, h1(float(s) + 221.0));
			float twinkle = 0.5 + 0.5 * sin(time * 6.0 + h1(float(s) + 231.0) * TAU);
			float star = exp(-abs(q.x) / (size * 0.08)) * exp(-abs(q.y) / size) + exp(-abs(q.y) / (size * 0.08)) * exp(-abs(q.x) / size);
			light += vec3(1.0) * star * twinkle * 0.6;
		}
	}
	light *= intensity;
	if (light_only) {
		float a = clamp(max(max(light.r, light.g), light.b), 0.0, 1.0);
		COLOR = a > 0.0001 ? vec4(clamp(light / a, 0.0, 1.0), a) : vec4(0.0);
	} else {
		vec3 sum = base.rgb * base.a + light;
		float a = clamp(max(base.a, max(max(light.r, light.g), light.b)), 0.0, 1.0);
		COLOR = a > 0.0001 ? vec4(clamp(sum / a, 0.0, 1.0), a) : vec4(0.0);
	}
}
