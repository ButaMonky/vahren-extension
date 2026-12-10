// 演出のフィルタ「ロングシャドウ」。形から一方向（平行）か、一点から放射状に、長い影を伸ばす。
// 影の各点から光の来る方へさかのぼり、形に当たるかを調べる。当たった所までの距離で色と薄さを決める。
// softness があると、遠いほど影のふちがぼける（左右に少しずらした線を何本か調べて平均する）。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

const int STEPS = 256;

uniform int mode = 0;               // 0：平行（directional）、1：放射（radial）
uniform vec2 direction = vec2(1.0, 0.0); // 平行のとき、影が伸びる向き（長さ1）
uniform vec2 center_px = vec2(0.0); // 放射のとき、光の位置（この段の画面の px）
uniform float shadow_length = 200.0; // 影の長さ（px）
uniform vec4 color_start : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec4 color_end : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float opacity = 1.0;
uniform float fade = 1.0;            // 0：最後まで同じ濃さ、1：先で消える
uniform float softness = 0.0;        // 遠い所のぼけ（距離に対する割合）
uniform bool shadow_only = false;

// ある向き dir（影が伸びる向き）について、点 p の影の濃さと、形からの距離を返す。
vec2 trace(sampler2D tex, vec2 px, vec2 p, vec2 dir, float max_len) {
	float best = 0.0;
	float best_t = 0.0;
	float step_len = max(1.0, max_len / float(STEPS));
	vec2 side = vec2(-dir.y, dir.x);
	int lanes = softness > 0.0 ? 9 : 1;
	// 線の位置を点ごとに少しずらして、ぼけが筋に見えないようにする。
	float jitter = fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
	float total = 0.0;
	float first_t = max_len;
	for (int l = 0; l < lanes; l++) {
		float lane = lanes == 1 ? 0.0 : ((float(l) + 0.5 + jitter) / float(lanes) * 2.0 - 1.0);
		float lane_best = 0.0;
		for (int i = 1; i <= STEPS; i++) {
			float t = float(i) * step_len;
			if (t > max_len) {
				break;
			}
			vec2 q = p - dir * t + side * lane * t * softness;
			float a = texture(tex, q * px).a;
			float w = 1.0 - fade * t / max(shadow_length, 1.0);
			float v = a * max(w, 0.0);
			if (v > lane_best) {
				lane_best = v;
				if (a > 0.5 && t < first_t) {
					first_t = t;
				}
			}
			if (a > 0.99) {
				break;
			}
		}
		total += lane_best;
	}
	return vec2(total / float(lanes), first_t);
}

void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE;
	vec2 p = UV / px;
	vec2 dir = direction;
	float max_len = shadow_length;
	if (mode == 1) {
		vec2 away = p - center_px;
		float dist = length(away);
		dir = dist > 0.001 ? away / dist : vec2(0.0, 1.0);
		max_len = min(shadow_length, dist);
	}
	vec2 hit = trace(TEXTURE, px, p, dir, max_len);
	float k = clamp(hit.y / max(shadow_length, 1.0), 0.0, 1.0);
	vec4 shade = mix(color_start, color_end, k);
	float sa = hit.x * shade.a * opacity;
	vec4 src = texture(TEXTURE, UV);
	if (shadow_only) {
		COLOR = vec4(shade.rgb, sa * (1.0 - src.a));
	} else {
		float a = src.a + sa * (1.0 - src.a);
		vec3 rgb = a > 0.0 ? (src.rgb * src.a + shade.rgb * sa * (1.0 - src.a)) / a : vec3(0.0);
		COLOR = vec4(rgb, a);
	}
}
