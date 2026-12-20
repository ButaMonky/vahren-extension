// 「凸エッジ」（AviUtl2）。物の縁から width（描画面の画素）の内側に、光が angle（0 で上・時計回り）から当たったような
// 明暗を付けて、盛り上がって見せる。height が明暗の強さ。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform float width = 4.0;
uniform float height = 1.0;
uniform vec2 light = vec2(0.0, -1.0);

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	if (c.a <= 0.0 || width <= 0.0) {
		COLOR = c;
	} else {
		// 光と反対側と光の側の透明度の差で傾きを見る。縁から離れるほど差は 0 になる。
		float slope = 0.0;
		const int N = 8;
		for (int i = 1; i <= N; i++) {
			float t = float(i) / float(N) * width;
			float toward = texture(TEXTURE, UV + light * t * TEXTURE_PIXEL_SIZE).a;
			float away = texture(TEXTURE, UV - light * t * TEXTURE_PIXEL_SIZE).a;
			slope += (away - toward);
		}
		slope /= float(N);
		vec3 rgb = c.rgb / c.a;
		// 光の側の縁（外が光の向き）は明るく、反対側の縁は暗くする。
		rgb = slope > 0.0 ? mix(rgb, vec3(1.0), clamp(slope * height, 0.0, 1.0)) : rgb * (1.0 - clamp(-slope * height, 0.0, 1.0));
		COLOR = vec4(rgb * c.a, c.a);
	}
}
