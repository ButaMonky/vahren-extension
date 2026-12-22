// 作品のシェーダー（#2673 段階6d）の結果を、前の絵に重ねる。色は「不透明度を掛けていない」値。
// mode：0 不透明度だけ掛ける（mask）、1 上に重ねる（draw）、2 足す（add）。
shader_type canvas_item;
render_mode blend_disabled, unshaded;

uniform sampler2D under_picture : filter_nearest, repeat_disable;
uniform sampler2D over_picture : filter_nearest, repeat_disable;
uniform int mode = 1;

void fragment() {
	vec4 u = texture(under_picture, UV);
	vec4 o = texture(over_picture, UV);
	if (mode == 0) {
		COLOR = vec4(u.rgb, u.a * o.a);
	} else {
		float keep = mode == 1 ? 1.0 - o.a : 1.0;
		float a = min(o.a + u.a * keep, 1.0);
		vec3 sum = o.rgb * o.a + u.rgb * u.a * keep;
		COLOR = a > 0.0 ? vec4(sum / a, a) : vec4(0.0);
	}
}
