// 透明な描画面をまとめて切り抜く。色とアルファを同じ割合で落として重ね順を保つ。
shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

uniform int mask_kind = 0;
uniform vec4 mask_rect = vec4(0.0, 0.0, 1920.0, 1080.0);
uniform vec2 stage_size = vec2(1920.0, 1080.0);
uniform sampler2D mask_image : filter_linear, repeat_disable;
uniform float feather = 0.0;
uniform bool invert_mask = false;

float shape_distance(vec2 point, vec2 half_size) {
	if (mask_kind == 0) {
		vec2 from_edge = abs(point) - half_size;
		return max(from_edge.x, from_edge.y);
	}
	vec2 scaled = point / half_size;
	float radius = length(scaled);
	if (feather <= 0.0 || radius >= 1.0) {
		return radius - 1.0;
	}
	// 楕円の境界の内側で、画面ピクセルに換算した距離を使う。
	float inverse_pixels = length(scaled / half_size);
	// 細長い楕円の中心でも、短い方の縁までの距離を超えないようにする。
	vec2 axes = half_size * (sqrt(max(vec2(0.0), vec2(1.0) - scaled.yx * scaled.yx)) - abs(scaled));
	float farthest = min(axes.x, axes.y);
	float estimate = inverse_pixels > 0.00001 ? radius * (radius - 1.0) / inverse_pixels : -farthest;
	return max(estimate, -farthest);
}

void fragment() {
	vec2 local = UV * stage_size - mask_rect.xy;
	float alpha = 0.0;
	if (mask_kind == 2) {
		vec2 mask_uv = local / mask_rect.zw;
		if (all(greaterThanEqual(mask_uv, vec2(0.0))) && all(lessThan(mask_uv, vec2(1.0)))) {
			alpha = texture(mask_image, mask_uv).a;
		}
	} else {
		vec2 half_size = mask_rect.zw * 0.5;
		float distance = shape_distance(local - half_size, half_size);
		alpha = feather > 0.0 ? smoothstep(0.0, feather, -distance) : step(distance, 0.0);
	}
	COLOR *= invert_mask ? 1.0 - alpha : alpha;
}
