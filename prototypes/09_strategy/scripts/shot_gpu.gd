# 拡大した技画像だけを対象にする。通常矩形・線などは従来の頂点と色を通す。
extends RefCounted

static func material(texture_add: bool) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
render_mode blend_mix;
varying vec4 tint;
void vertex() {
	tint = COLOR;
	if (INSTANCE_CUSTOM.w == -127.0) {
		vec2 local = VERTEX * INSTANCE_CUSTOM.xy;
		float a = INSTANCE_CUSTOM.z;
		float c = cos(a);
		float s = sin(a);
		VERTEX = mat2(vec2(c,s),vec2(-s,c)) * local;
	}
}
"""
	if texture_add:
		shader.code += """
void fragment() {
	vec4 pixel = texture(TEXTURE, UV);
	COLOR = vec4(min(pixel.rgb + tint.rgb, vec3(1.0)), pixel.a * tint.a);
}
"""
		shader.code = shader.code.replace("render_mode blend_mix;", "render_mode unshaded, blend_mix;")
	var result := ShaderMaterial.new()
	result.shader = shader
	return result
