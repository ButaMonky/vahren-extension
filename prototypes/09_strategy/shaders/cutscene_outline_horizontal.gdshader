// 合成された帯のアルファだけを一方向へ広げる（固有縁の既定方向は横）。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform float radius = 0.0;
uniform vec2 direction = vec2(1.0, 0.0);

void fragment() {
	float alpha = COLOR.a;
	if (alpha < 1.0) {
		int reach = int(ceil(radius));
		for (int offset = 1; offset <= reach; offset++) {
			vec2 delta = float(offset) * TEXTURE_PIXEL_SIZE * direction;
			float weight = clamp(radius + 1.0 - float(offset), 0.0, 1.0);
			float left = all(greaterThanEqual(UV - delta, vec2(0.0))) ? texture(TEXTURE, UV - delta).a : 0.0;
			float right = all(lessThanEqual(UV + delta, vec2(1.0))) ? texture(TEXTURE, UV + delta).a : 0.0;
			alpha = max(alpha, max(left, right) * weight);
			if (alpha >= 1.0) {
				break;
			}
		}
	}
	COLOR = vec4(0.0, 0.0, 0.0, alpha);
}
