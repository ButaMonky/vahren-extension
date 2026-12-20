// 「カラーキー」（AviUtl2）。本体と同じく、YCbCr の輝度・Cb・Cr のどれか1つでも基準の色から範囲以上離れていれば残し、
// 3つとも範囲の内なら消す（輝度範囲・色差範囲は 4096 で 1）。透明な所は残す扱い。
// 境界補正 n が 1 以上なら、残す所の周り (2n+1)×(2n+1) に消える所が混じるほど透明にする：
//   残す割合 ＝ max(1 ＋ n×(周りの残す数の割合 − 1), 0)。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://shaders/cutscene_object_filter_space.gdshaderinc"

uniform vec3 key_color = vec3(0.0);
uniform float luma_range = 400.0;
uniform float chroma_range = 400.0;
uniform float edge = 1.0;

float kept(sampler2D image, vec2 uv, vec3 key, vec3 range) {
	vec4 s = texture(image, uv);
	if (s.a < 0.001) {
		return 1.0;
	}
	vec3 far = step(range, abs(to_ycc(s.rgb / s.a) - key));
	return min(far.x + far.y + far.z, 1.0);
}

void fragment() {
	vec3 key = to_ycc(key_color);
	vec3 range = vec3(luma_range, chroma_range, chroma_range) / 4096.0;
	float keep = kept(TEXTURE, UV, key, range);
	int n = int(round(edge));
	if (n >= 1 && keep >= 0.001) {
		float sum = 0.0;
		for (int y = -n; y <= n; y++) {
			for (int x = -n; x <= n; x++) {
				sum += kept(TEXTURE, UV + vec2(float(x), float(y)) * TEXTURE_PIXEL_SIZE, key, range);
			}
		}
		float side = float(2 * n + 1);
		keep = max((sum * keep / (side * side) - 1.0) * float(n) + 1.0, 0.0);
	}
	COLOR = texture(TEXTURE, UV) * keep;
}
