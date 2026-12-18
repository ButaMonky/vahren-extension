// 「シャープ」（AviUtl2）。ぼかした絵（blurred）との差を strength 倍して足し、輪郭をくっきりさせる。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D blurred : filter_linear;
uniform float strength = 0.0;

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec4 soft = texture(blurred, UV);
	vec3 rgb = c.rgb + (c.rgb - soft.rgb * (soft.a > 0.0 ? c.a / soft.a : 0.0)) * strength;
	COLOR = vec4(clamp(rgb, vec3(0.0), vec3(c.a)), c.a);
}
