// 「グラデーションマップ」（AviUtl2）。輝度の位置の色を、暗部色から明部色への並び（またはパターン画像の横一列）から取る。
// 位置 t ＝ 輝度 × 周期 ＋ 位相/100。マップのループで 0〜1 を繰り返し、外すと端で止める。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://shaders/cutscene_object_filter_space.gdshaderinc"

uniform float strength = 100.0;
uniform float phase = 0.0;
uniform float period = 1.0;
uniform int interpolation = 0;
uniform vec4 dark_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec4 light_color = vec4(1.0);
uniform bool use_pattern = false;
uniform sampler2D pattern : filter_linear, repeat_enable;
uniform bool loop = true;

void fragment() {
	vec4 source = texture(TEXTURE, UV);
	if (source.a <= 0.0) {
		COLOR = vec4(0.0);
	} else {
		vec3 c = source.rgb / source.a;
		float t = luma(c) * period + phase / 100.0;
		t = loop ? fract(t) : clamp(t, 0.0, 1.0);
		vec4 mapped = use_pattern ? texture(pattern, vec2(t, 0.5)) : blend_colors(dark_color, light_color, t, interpolation);
		float amount = strength / 100.0;
		c = mix(c, mapped.rgb, amount);
		float alpha = source.a * mix(1.0, mapped.a, amount);
		COLOR = vec4(c * alpha, alpha);
	}
}
