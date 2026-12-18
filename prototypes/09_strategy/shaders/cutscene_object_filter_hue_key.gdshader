// 「特定色域変換」と「クロマキー」（AviUtl2）。色相と彩度が基準の色に近い所を選ぶ。
// 色相範囲・彩度範囲は 0〜256 で一周・最大の彩度。境界補正は選んだ所の縁をぼかす幅（範囲の 1/4 ずつ）。
// mode 0 特定色域変換：選んだ所の色相を「変換前→変換後」の差だけ回す。色彩補正で彩度と明るさも比で合わせる。
// mode 1 クロマキー：選んだ所を透明にする。色彩補正で縁に残る基準の色味を抜き、
//   透過補正で半透明の縁から基準の色を差し引く。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://shaders/cutscene_object_filter_space.gdshaderinc"

uniform int mode = 0;
uniform vec3 key_color = vec3(0.0);
uniform vec3 target_color = vec3(1.0);
uniform float hue_range = 16.0;
uniform float saturation_range = 96.0;
uniform float edge = 1.0;
uniform bool color_fix = false;
uniform bool alpha_fix = false;

float inside(float distance, float range) {
	float soft = range * edge * 0.25;
	if (soft <= 0.0) {
		return distance <= range ? 1.0 : 0.0;
	}
	return 1.0 - smoothstep(range, range + soft, distance);
}

void fragment() {
	vec4 source = texture(TEXTURE, UV);
	if (source.a <= 0.0) {
		COLOR = vec4(0.0);
	} else {
		vec3 c = source.rgb / source.a;
		vec3 hsv = rgb_to_hsv(c);
		vec3 key = rgb_to_hsv(key_color);
		float hue_gap = abs(fract(hsv.x - key.x + 0.5) - 0.5);
		float chosen = inside(hue_gap, hue_range / 256.0 * 0.5) * inside(abs(hsv.y - key.y), saturation_range / 256.0);
		float alpha = source.a;
		if (mode == 0) {
			vec3 target = rgb_to_hsv(target_color);
			vec3 moved = vec3(fract(hsv.x + target.x - key.x), hsv.y, hsv.z);
			if (color_fix) {
				moved.y = clamp(hsv.y * (key.y > 0.0 ? target.y / key.y : 1.0), 0.0, 1.0);
				moved.z = clamp(hsv.z * (key.z > 0.0 ? target.z / key.z : 1.0), 0.0, 1.0);
			}
			c = mix(c, hsv_to_rgb(moved), chosen);
		} else {
			if (alpha_fix && chosen > 0.0 && chosen < 1.0) {
				c = clamp((c - key_color * chosen) / (1.0 - chosen), vec3(0.0), vec3(1.0));
			}
			if (color_fix && chosen > 0.0) {
				vec3 v = to_space(c, 0);
				vec2 toward = normalize(to_space(key_color, 0).yz + vec2(1.0e-6));
				float along = max(dot(v.yz, toward), 0.0);
				v.yz -= toward * along * chosen;
				c = clamp(from_space(v, 0), vec3(0.0), vec3(1.0));
			}
			alpha *= 1.0 - chosen;
		}
		COLOR = vec4(c * alpha, alpha);
	}
}
