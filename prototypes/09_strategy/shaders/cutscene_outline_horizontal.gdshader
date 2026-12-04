// 合成された帯のアルファだけを横方向へ広げる。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform float radius = 0.0;

void fragment() {
	float alpha = COLOR.a;
	if (alpha < 1.0) {
		int reach = int(ceil(radius));
		for (int offset = 1; offset <= reach; offset++) {
			float dx = float(offset) * TEXTURE_PIXEL_SIZE.x;
			float weight = clamp(radius + 1.0 - float(offset), 0.0, 1.0);
			float left = UV.x - dx >= 0.0 ? texture(TEXTURE, UV - vec2(dx, 0.0)).a : 0.0;
			float right = UV.x + dx <= 1.0 ? texture(TEXTURE, UV + vec2(dx, 0.0)).a : 0.0;
			alpha = max(alpha, max(left, right) * weight);
			if (alpha >= 1.0) {
				break;
			}
		}
	}
	COLOR = vec4(0.0, 0.0, 0.0, alpha);
}
