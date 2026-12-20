// 光の効果の仕上げ。いまの絵（TEXTURE）に、作った光（glow、透明度を掛けた色）を strength 倍で重ねる。
// mode：0 足す、1 スクリーン、2 光だけ、3 後ろに敷く。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D glow : filter_linear;
uniform float strength = 1.0;
uniform int mode = 0;

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	vec4 light = texture(glow, UV) * strength;
	if (mode == 2) {
		COLOR = clamp(light, vec4(0.0), vec4(1.0));
	} else if (mode == 3) {
		COLOR = clamp(base + light * (1.0 - base.a), vec4(0.0), vec4(1.0));
	} else if (mode == 1) {
		vec4 l = clamp(light, vec4(0.0), vec4(1.0));
		COLOR = base + l - base * l;
	} else {
		vec3 rgb = min(base.rgb + light.rgb, vec3(1.0));
		float alpha = clamp(max(base.a, max(max(rgb.r, rgb.g), max(rgb.b, light.a))), 0.0, 1.0);
		COLOR = vec4(min(rgb, vec3(alpha)), alpha);
	}
}
