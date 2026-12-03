// 明るい色を取り出し、横と縦に連続してぼかした後、元の画面へ光を足す。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D scene_copy : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D source_image : filter_nearest, repeat_disable;
uniform sampler2D glow_image : filter_linear, repeat_disable;
uniform int operation = 3;
uniform int samples_per_axis = 4;
uniform vec4 source_rect;
uniform vec2 source_step;
uniform float blur_radius;
uniform vec4 logical_crop;
uniform vec2 region_size;
uniform float strength;
uniform float threshold;
uniform float feather;

vec3 encode_light(vec3 energy) {
	return sqrt(sqrt(max(energy, vec3(0.0))));
}

vec3 decode_light(vec3 light_color) {
	vec3 squared = light_color * light_color;
	return squared * squared;
}

vec3 bright_energy(vec4 sample_color) {
	if (sample_color.a <= 0.0001) {
		return vec3(0.0);
	}
	// 明るさは最も明るい色だけを使う。暗い画素はぼかしに足さない。
	float brightness = max(max(sample_color.r, sample_color.g), sample_color.b) / sample_color.a;
	if (brightness <= threshold) {
		return vec3(0.0);
	}
	float weight = smoothstep(threshold, min(1.0, threshold + 0.1), brightness);
	return decode_light(sample_color.rgb * weight);
}

vec4 prefilter_color(vec2 uv) {
	vec3 total = vec3(0.0);
	vec2 center = source_rect.xy + uv * source_rect.zw;
	float count = float(samples_per_axis);
	for (int y = 0; y < samples_per_axis; y++) {
		for (int x = 0; x < samples_per_axis; x++) {
			vec2 fraction = (vec2(float(x), float(y)) + vec2(0.5)) / count - vec2(0.5);
			total += bright_energy(textureLod(source_image, center + fraction * source_step, 0.0));
		}
	}
	return vec4(encode_light(total / (count * count)), 1.0);
}

vec4 blur_color(vec2 uv, vec2 direction, vec2 half_pixel) {
	vec3 total = decode_light(textureLod(scene_copy, uv, 0.0).rgb);
	float weight_sum = 1.0;
	int count = int(ceil(min(blur_radius, 25.0)));
	for (int i = 1; i <= count; i++) {
		float distance = float(i) / max(blur_radius, 0.001);
		float weight = exp(-3.0 * distance * distance) * (1.0 - smoothstep(0.75, 1.0, distance));
		vec2 first = uv - direction * float(i);
		vec2 second = uv + direction * float(i);
		if (all(greaterThanEqual(first, half_pixel)) && all(lessThanEqual(first, vec2(1.0) - half_pixel))) {
			total += decode_light(textureLod(scene_copy, first, 0.0).rgb) * weight;
		}
		if (all(greaterThanEqual(second, half_pixel)) && all(lessThanEqual(second, vec2(1.0) - half_pixel))) {
			total += decode_light(textureLod(scene_copy, second, 0.0).rgb) * weight;
		}
		weight_sum += weight * 2.0;
	}
	return vec4(encode_light(total / weight_sum), 1.0);
}

void fragment() {
	if (operation == 0) {
		COLOR = prefilter_color(UV);
	} else if (operation < 3) {
		vec2 direction = operation == 1 ? vec2(SCREEN_PIXEL_SIZE.x, 0.0) : vec2(0.0, SCREEN_PIXEL_SIZE.y);
		COLOR = blur_color(SCREEN_UV, direction, SCREEN_PIXEL_SIZE * 0.5);
	} else {
		vec4 original = textureLod(scene_copy, SCREEN_UV, 0.0);
		float envelope = 1.0;
		if (feather > 0.0) {
			vec2 point = logical_crop.xy + UV * logical_crop.zw;
			vec2 edges = min(point, region_size - point);
			envelope = smoothstep(0.0, feather, min(edges.x, edges.y));
		}
		vec3 halo = clamp(textureLod(glow_image, UV, 0.0).rgb * strength * envelope * 0.48, vec3(0.0), vec3(1.0));
		float halo_alpha = max(max(halo.r, halo.g), halo.b);
		COLOR = vec4(original.rgb + (vec3(1.0) - original.rgb) * halo,
			original.a + (1.0 - original.a) * halo_alpha);
	}
}
