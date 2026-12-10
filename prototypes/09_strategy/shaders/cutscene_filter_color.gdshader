// 演出のフィルタ「色調補正」（mode 0）と「単色化」（mode 1）。数値は AviUtl と同じく 100 で変化なし。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform int mode = 0;
uniform float brightness = 100.0;
uniform float contrast = 100.0;
uniform float hue = 0.0;
uniform float luminance = 100.0;
uniform float saturation = 100.0;
uniform vec4 mono_color : source_color = vec4(1.0);
uniform float strength = 100.0;
uniform bool keep_luminance = true;
// mode 2：レベル補正（0〜1 の値）。mode 3：ルミナンスキー（暗い所を透明に）。mode 4：グラデーションマップで着色。
uniform float input_black = 0.0;
uniform float input_white = 1.0;
uniform float gamma = 1.0;
uniform float output_black = 0.0;
uniform float output_white = 1.0;
uniform bool levels_alpha = false;
uniform float key_level = 0.5;
uniform float key_softness = 0.1;
uniform bool key_invert = false;
uniform vec4 color_dark : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec4 color_mid : source_color = vec4(0.5, 0.5, 0.5, 1.0);
uniform vec4 color_bright : source_color = vec4(1.0);
uniform bool map_alpha = false;

const vec3 LUMA = vec3(0.299, 0.587, 0.114);

vec3 rotate_hue(vec3 c, float degrees) {
	// YIQ の色の面で回す。
	float y = dot(c, LUMA);
	float i = dot(c, vec3(0.596, -0.274, -0.322));
	float q = dot(c, vec3(0.211, -0.523, 0.312));
	float a = radians(degrees);
	float i2 = i * cos(a) - q * sin(a);
	float q2 = i * sin(a) + q * cos(a);
	return vec3(y + 0.956 * i2 + 0.621 * q2, y - 0.272 * i2 - 0.647 * q2, y - 1.106 * i2 + 1.703 * q2);
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec3 rgb = c.rgb;
	if (mode == 0) {
		rgb *= brightness / 100.0;
		rgb += (luminance - 100.0) / 100.0;
		rgb = (rgb - 0.5) * (contrast / 100.0) + 0.5;
		if (abs(hue) > 0.001) {
			rgb = rotate_hue(rgb, hue);
		}
		float gray = dot(rgb, LUMA);
		rgb = mix(vec3(gray), rgb, saturation / 100.0);
	} else if (mode == 2) {
		vec3 v = clamp((rgb - input_black) / max(input_white - input_black, 0.0001), 0.0, 1.0);
		v = pow(v, vec3(1.0 / max(gamma, 0.01)));
		rgb = mix(vec3(output_black), vec3(output_white), v);
		if (levels_alpha) {
			float a = clamp((c.a - input_black) / max(input_white - input_black, 0.0001), 0.0, 1.0);
			c.a = mix(output_black, output_white, pow(a, 1.0 / max(gamma, 0.01)));
		}
	} else if (mode == 3) {
		float lum = dot(rgb, LUMA);
		float k = smoothstep(key_level - key_softness, key_level + key_softness, lum);
		c.a *= key_invert ? 1.0 - k : k;
	} else if (mode == 4) {
		// 明るさ（map_alpha なら 明るさ×透明度）を、暗→中→明の3色に当てる。
		float t = dot(rgb, LUMA) * (map_alpha ? c.a : 1.0);
		rgb = t < 0.5 ? mix(color_dark.rgb, color_mid.rgb, t * 2.0) : mix(color_mid.rgb, color_bright.rgb, t * 2.0 - 1.0);
	} else {
		float lum = dot(rgb, LUMA);
		vec3 target = mono_color.rgb;
		if (keep_luminance) {
			float base = max(dot(mono_color.rgb, LUMA), 0.0001);
			target = mono_color.rgb * (lum / base);
		}
		rgb = mix(rgb, target, clamp(strength / 100.0, 0.0, 1.0));
	}
	COLOR = vec4(clamp(rgb, 0.0, 1.0), c.a);
}
