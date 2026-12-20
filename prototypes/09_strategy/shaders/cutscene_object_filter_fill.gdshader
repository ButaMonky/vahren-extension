// 「拡張色設定」（AviUtl2）。形と透明度はそのままで、色を指定の RGB にする。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform vec3 fill = vec3(1.0);

void fragment() {
	vec4 source = texture(TEXTURE, UV);
	COLOR = vec4(fill * source.a, source.a);
}
