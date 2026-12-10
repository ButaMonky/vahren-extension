uniform bool outline_enabled = false;
uniform sampler2D outline_alpha : filter_linear, repeat_disable;
uniform float outline_radius_y = 0.0;
uniform float outline_opacity = 1.0;
uniform vec4 outline_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);

// アルファを縦にも広げ、元の合成済みの絵の外側にだけ色を足す。
vec4 apply_figure_outline(vec4 front, vec2 uv, float pixel_y) {
	if (!outline_enabled || front.a >= outline_opacity) {
		return front;
	}
	float alpha = texture(outline_alpha, uv).a;
	int reach = int(ceil(outline_radius_y));
	for (int offset = 1; offset <= reach; offset++) {
		float dy = float(offset) * pixel_y;
		float weight = clamp(outline_radius_y + 1.0 - float(offset), 0.0, 1.0);
		float up = uv.y - dy >= 0.0 ? texture(outline_alpha, uv - vec2(0.0, dy)).a : 0.0;
		float down = uv.y + dy <= 1.0 ? texture(outline_alpha, uv + vec2(0.0, dy)).a : 0.0;
		alpha = max(alpha, max(up, down) * weight);
		if (alpha >= 1.0) {
			break;
		}
	}
	float edge = max(alpha * outline_opacity - front.a, 0.0) * outline_color.a;
	return front + vec4(outline_color.rgb * edge, edge);
}
