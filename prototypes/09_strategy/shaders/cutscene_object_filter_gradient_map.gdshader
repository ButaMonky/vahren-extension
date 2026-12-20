// 「グラデーションマップ」（AviUtl2）。輝度の位置の色を、暗部色から明部色への並び（またはパターン画像の横一列）から取る。
// 輝度は透明度を掛けたままの色から取る（本体と同じ）。位相・周期が既定（0・1）のときは位置＝輝度。
// それ以外は位置＝（輝度＋位相）×周期で、マップのループがあれば 0〜1 を繰り返し、無ければ端で止める。
// 取った色に強さを掛け、物の上に重ねる（物の透明度は変えない）。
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
	float t = luma(source.rgb);
	bool shifted = phase != 0.0 || period != 1.0;
	if (shifted) {
		t = (t + phase) * period;
		t = loop ? fract(t) : clamp(t, 0.0, 1.0);
	} else if (use_pattern) {
		t = clamp(t, 0.0, 1.0);
	}
	vec4 mapped;
	if (use_pattern) {
		mapped = texture(pattern, vec2(t, 0.5));
		mapped.rgb *= mapped.a;
	} else {
		mapped = au2_ramp(dark_color, light_color, t, interpolation);
	}
	COLOR = au2_atop(mapped * (strength / 100.0), source);
}
