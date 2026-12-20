// 光の効果の素。明るさが threshold（0〜1）を超えた分だけを取り出す。tint の a が 1 ならその色で光らせる。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform float threshold = 0.8;
uniform vec4 tint = vec4(1.0, 1.0, 1.0, 0.0);

void fragment() {
	vec4 source = texture(TEXTURE, UV);
	if (source.a <= 0.0) {
		COLOR = vec4(0.0);
	} else {
		vec3 c = source.rgb / source.a;
		float y = dot(c, vec3(0.299, 0.587, 0.114));
		float over = threshold >= 1.0 ? 0.0 : clamp((y - threshold) / (1.0 - threshold), 0.0, 1.0);
		vec3 color = tint.a > 0.0 ? tint.rgb * y : c;
		float alpha = source.a * over;
		COLOR = vec4(color * alpha, alpha);
	}
}
