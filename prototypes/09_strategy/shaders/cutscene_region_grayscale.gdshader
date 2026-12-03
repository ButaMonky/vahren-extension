// 指定範囲の描画済みの色だけを読み、同じ位置に白黒で描く。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D rendered_scene : hint_screen_texture, repeat_disable, filter_nearest;
uniform float strength : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec4 scene = textureLod(rendered_scene, SCREEN_UV, 0.0);
	float lightness = dot(scene.rgb, vec3(0.2126, 0.7152, 0.0722));
	COLOR = vec4(mix(scene.rgb, vec3(lightness), strength), scene.a);
}
