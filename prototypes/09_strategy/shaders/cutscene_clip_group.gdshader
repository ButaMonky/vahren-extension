// クリップ帯は土台の色を置き換え、土台の透過は一度だけ使う。
shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

uniform sampler2D clip_base_texture : filter_linear, repeat_disable;

void fragment() {
	vec4 base = texture(clip_base_texture, UV);
	vec4 clips = texture(TEXTURE, UV);
	COLOR = vec4(clips.rgb * base.a + base.rgb * (1.0 - clips.a), base.a);
}
