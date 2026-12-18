// 「色ずれ」（AviUtl2）。色の成分ごとに位置をずらす。offset は描画面の画素で、ずれ幅の半分。
// kind 0〜2（A）：選んだ2つの成分を逆向きに半分ずつ、3〜5（B）：1つ目の成分だけを幅いっぱい、6：スペクトル。
// strength で元の絵と混ぜる。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform vec2 offset = vec2(0.0);
uniform int kind = 0;
uniform float strength = 1.0;

vec4 at(sampler2D image, vec2 uv) {
	return texture(image, uv);
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec2 o = offset * TEXTURE_PIXEL_SIZE;
	vec4 moved = c;
	if (kind == 6) {
		vec4 total = vec4(0.0);
		vec3 weights = vec3(0.0);
		const int N = 12;
		for (int i = 0; i < N; i++) {
			float t = (float(i) + 0.5) / float(N) * 2.0 - 1.0;
			vec4 s = at(TEXTURE, UV + o * t);
			// 赤は先、緑は真ん中、青は後ろに寄せる。
			vec3 w = clamp(vec3(-t * 1.5 + 0.5, 1.0 - abs(t) * 1.5, t * 1.5 + 0.5), 0.0, 1.0);
			total.rgb += s.rgb * w;
			total.a += s.a;
			weights += w;
		}
		moved = vec4(total.rgb / max(weights, vec3(1e-4)), total.a / float(N));
	} else {
		int pair = kind % 3;
		ivec2 channels = pair == 0 ? ivec2(0, 1) : (pair == 1 ? ivec2(0, 2) : ivec2(1, 2));
		vec4 first = kind < 3 ? at(TEXTURE, UV + o) : at(TEXTURE, UV + o * 2.0);
		vec4 second = kind < 3 ? at(TEXTURE, UV - o) : c;
		moved = c;
		moved[channels.x] = first[channels.x];
		moved[channels.y] = second[channels.y];
		moved.a = max(c.a, max(first.a, second.a));
	}
	COLOR = mix(c, moved, strength);
}
