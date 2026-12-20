// 「エッジ抽出」（AviUtl2）。明るさ（と透明度）の変わり目だけを色 tint で残し、ほかは透明にする。
// 変わり目の強さは隣の画素との差（ソーベル）を strength 倍し、threshold を引いたもの。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform float strength = 1.0;
uniform float threshold = 0.0;
uniform vec3 tint = vec3(1.0);
uniform bool luma_edge = true;
uniform bool alpha_edge = false;
uniform float stride = 1.0;

vec2 sample_values(sampler2D image, vec2 uv) {
	vec4 c = texture(image, uv);
	vec3 rgb = c.a > 0.0 ? c.rgb / c.a : vec3(0.0);
	return vec2(dot(rgb, vec3(0.299, 0.587, 0.114)) * c.a, c.a);
}

void fragment() {
	vec2 o = TEXTURE_PIXEL_SIZE * stride;
	vec2 tl = sample_values(TEXTURE, UV + vec2(-o.x, -o.y));
	vec2 t = sample_values(TEXTURE, UV + vec2(0.0, -o.y));
	vec2 tr = sample_values(TEXTURE, UV + vec2(o.x, -o.y));
	vec2 l = sample_values(TEXTURE, UV + vec2(-o.x, 0.0));
	vec2 r = sample_values(TEXTURE, UV + vec2(o.x, 0.0));
	vec2 bl = sample_values(TEXTURE, UV + vec2(-o.x, o.y));
	vec2 b = sample_values(TEXTURE, UV + vec2(0.0, o.y));
	vec2 br = sample_values(TEXTURE, UV + vec2(o.x, o.y));
	vec2 gx = (tr + 2.0 * r + br) - (tl + 2.0 * l + bl);
	vec2 gy = (bl + 2.0 * b + br) - (tl + 2.0 * t + tr);
	vec2 g = sqrt(gx * gx + gy * gy) * 0.25;
	float e = 0.0;
	if (luma_edge) {
		e = max(e, g.x);
	}
	if (alpha_edge) {
		e = max(e, g.y);
	}
	float a = clamp(e * strength - threshold, 0.0, 1.0);
	COLOR = vec4(tint * a, a);
}
