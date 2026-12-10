// 演出のフィルタの「ずらし」：衝撃波（mode 0）・ディスプレイスメントマップ（mode 1）。
// どちらも「ずらした先の絵を読む」作りなので、絵の外へは広がらない。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform int mode = 0;
uniform vec4 area = vec4(0.0, 0.0, 1.0, 1.0); // 元の絵の範囲（uv）
uniform vec2 center = vec2(0.5);               // 衝撃波の中心（area の中の割合）
uniform float radius = 100.0;                  // 輪の半径（px）
uniform float ring_width = 40.0;               // 輪の太さ（px）
uniform float strength = 20.0;                 // ずらす量（px、正で外へ押し出す）
uniform float softness = 0.5;                  // 輪の断面のなだらかさ（0 で山形、1 でなだらか）
uniform float chroma = 0.0;                    // 色ずれ（px）
uniform float brightness = 0.0;                // 輪を光らせる（0〜1）
uniform float falloff = 0.0;                   // 広がるほど弱く（0〜1）
uniform float max_radius = 500.0;

uniform sampler2D map : filter_linear, repeat_disable;
uniform int map_mode = 0;                      // 0 明るさの傾き（屈折のように）・1 明るさそのもの（AE のディスプレイスメントマップ）
uniform vec2 amount = vec2(20.0);

const vec3 LUMA = vec3(0.299, 0.587, 0.114);

vec4 read(sampler2D tex, vec2 pos_px, vec2 size) {
	vec2 uv = pos_px / size;
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
		return vec4(0.0);
	}
	return texture(tex, uv);
}

void fragment() {
	vec2 size = 1.0 / TEXTURE_PIXEL_SIZE;
	vec2 pos = UV * size;
	if (mode == 0) {
		vec2 c = (area.xy + center * area.zw) * size;
		vec2 d = pos - c;
		float r = length(d);
		vec2 dir = r > 0.0001 ? d / r : vec2(0.0);
		float x = (r - radius) / max(ring_width * 0.5, 0.5);
		float bump = 0.0;
		if (abs(x) < 1.0) {
			// 山形（1−x²）となだらか（cos）の間。
			float peaked = 1.0 - x * x;
			float smooth_bump = 0.5 + 0.5 * cos(3.1415927 * x);
			bump = mix(peaked * peaked, smooth_bump, softness);
		}
		float weaken = 1.0 - clamp(falloff * radius / max(max_radius, 1.0), 0.0, 1.0);
		float push = strength * bump * weaken;
		float split = chroma * bump * weaken;
		vec4 g = read(TEXTURE, pos - dir * push, size);
		vec4 rr = read(TEXTURE, pos - dir * (push + split), size);
		vec4 b = read(TEXTURE, pos - dir * (push - split), size);
		vec4 col = vec4(rr.r, g.g, b.b, max(g.a, max(rr.a, b.a)));
		col.rgb += vec3(brightness * bump * weaken);
		COLOR = vec4(clamp(col.rgb, 0.0, 1.0), col.a);
	} else {
		vec2 offset;
		if (map_mode == 0) {
			vec2 px = TEXTURE_PIXEL_SIZE * 2.0;
			float l = dot(texture(map, UV - vec2(px.x, 0.0)).rgb, LUMA) * texture(map, UV - vec2(px.x, 0.0)).a;
			float rgt = dot(texture(map, UV + vec2(px.x, 0.0)).rgb, LUMA) * texture(map, UV + vec2(px.x, 0.0)).a;
			float up = dot(texture(map, UV - vec2(0.0, px.y)).rgb, LUMA) * texture(map, UV - vec2(0.0, px.y)).a;
			float dn = dot(texture(map, UV + vec2(0.0, px.y)).rgb, LUMA) * texture(map, UV + vec2(0.0, px.y)).a;
			offset = vec2(rgt - l, dn - up) * amount * 4.0;
		} else {
			vec4 m = texture(map, UV);
			offset = (vec2(dot(m.rgb, LUMA) * m.a) - 0.5) * 2.0 * amount;
		}
		COLOR = read(TEXTURE, pos - offset, size);
	}
}
