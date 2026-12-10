// 演出のフィルタの仕上げ。元の絵（base）と、作った絵（TEXTURE）を重ねる。
// mode 0：元の絵の下に敷く（縁取り・シャドー）。mode 1：作った絵だけ（影のみ）。mode 2：光として足す（グロー）。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D base : filter_linear, repeat_disable;
uniform int mode = 0;
uniform float amount = 1.0;
uniform bool use_color = false;
uniform vec4 tint : source_color = vec4(1.0);

void fragment() {
	vec4 b = texture(base, UV);
	vec4 s = texture(TEXTURE, UV);
	s.a *= amount;
	if (mode == 0) {
		float a = b.a + s.a * (1.0 - b.a);
		vec3 rgb = a > 0.0001 ? (b.rgb * b.a + s.rgb * s.a * (1.0 - b.a)) / a : vec3(0.0);
		COLOR = vec4(rgb, a);
	} else if (mode == 1) {
		COLOR = s;
	} else if (mode >= 3) {
		// マット：作った絵（TEXTURE）の明るさ（3・4）か透明度（5・6）で元の絵を切り抜く。4・6 は反転。
		float m = mode <= 4 ? dot(s.rgb, vec3(0.299, 0.587, 0.114)) * s.a : s.a;
		if (mode == 4 || mode == 6) {
			m = 1.0 - m;
		}
		COLOR = vec4(b.rgb, b.a * m);
	} else {
		vec3 light = (use_color ? tint.rgb : s.rgb) * s.a;
		vec3 sum = b.rgb * b.a + light;
		float a = clamp(max(b.a, max(max(light.r, light.g), light.b)), 0.0, 1.0);
		COLOR = a > 0.0001 ? vec4(clamp(sum / a, 0.0, 1.0), a) : vec4(0.0);
	}
}
