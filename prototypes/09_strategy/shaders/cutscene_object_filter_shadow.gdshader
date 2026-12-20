// 物に付けた「ドロップシャドウ」（AviUtl2）の影の形。元の絵の透明度を offset（画素）だけずらし、影色と濃さで塗る。
// 出力は透明度を掛けた色。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform vec2 offset = vec2(0.0);
uniform vec3 shadow_color = vec3(0.0);
uniform float density = 1.0;

void fragment() {
	vec2 uv = UV - offset * TEXTURE_PIXEL_SIZE;
	float alpha = 0.0;
	if (uv.x >= 0.0 && uv.y >= 0.0 && uv.x <= 1.0 && uv.y <= 1.0) {
		alpha = texture(TEXTURE, uv).a * density;
	}
	COLOR = vec4(shadow_color * alpha, alpha);
}
