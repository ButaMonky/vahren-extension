// 「ライト」（AviUtl2）。blurred は物の形をぼかした絵。逆光でなければ物の内側ほど強く、
// 逆光なら縁ほど強く、色で照らす。ratio が正なら明るい所、負なら暗い所に寄せて照らす。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D blurred : filter_linear;
uniform float strength = 1.0;
uniform float ratio = 0.0;
uniform bool backlight = false;
uniform vec3 lamp = vec3(1.0);

void fragment() {
	vec4 source = texture(TEXTURE, UV);
	if (source.a <= 0.0) {
		COLOR = vec4(0.0);
	} else {
		vec3 c = source.rgb / source.a;
		float shape = texture(blurred, UV).a;
		float amount = strength * (backlight ? 1.0 - shape : shape);
		float y = dot(c, vec3(0.299, 0.587, 0.114));
		float lean = ratio >= 0.0 ? mix(1.0, y * 2.0, ratio / 100.0) : mix(1.0, (1.0 - y) * 2.0, -ratio / 100.0);
		c = clamp(c + lamp * amount * lean, vec3(0.0), vec3(1.0));
		COLOR = vec4(c * source.a, source.a);
	}
}
