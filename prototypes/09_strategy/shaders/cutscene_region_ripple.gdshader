// 波で動かした位置の色とアルファを、そのまま画面に戻す。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform vec4 stage_pixels;
uniform vec4 logical_crop;
uniform vec2 region_size;
uniform vec2 wave_axis;
uniform vec2 amplitude_pixels;
uniform float phase;
uniform float feather;

void fragment() {
	vec2 point = logical_crop.xy + UV * logical_crop.zw;
	float wave = sin(TAU * (dot(point, wave_axis) - phase));
	if (feather > 0.0) {
		vec2 edges = min(point, region_size - point);
		wave *= smoothstep(0.0, feather, min(edges.x, edges.y));
	}

	// 拡大縮小や縦横の余白があっても、演出が描かれた範囲の中だけを読む。
	vec2 half_pixel = SCREEN_PIXEL_SIZE * 0.5;
	vec2 first_uv = max(stage_pixels.xy * SCREEN_PIXEL_SIZE + half_pixel, half_pixel);
	vec2 last_uv = min((stage_pixels.xy + stage_pixels.zw) * SCREEN_PIXEL_SIZE - half_pixel, vec2(1.0) - half_pixel);
	vec2 source_uv = clamp(SCREEN_UV + amplitude_pixels * SCREEN_PIXEL_SIZE * wave, first_uv, max(first_uv, last_uv));
	COLOR = textureLod(screen_texture, source_uv, 0.0);
}
