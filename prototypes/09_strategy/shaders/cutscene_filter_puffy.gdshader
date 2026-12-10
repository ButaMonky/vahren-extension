// 演出のフィルタ「ぷっくり」。平面の絵の形をふくらませたように見せる（3D は使わない）。
// TEXTURE はぼかした絵。その濃さ（透明度）を「高さ」とみなし、傾きから面の向きを出して、光で陰とつやを付ける。
// 細い所はぼかすと薄くなるので低く、太い所は高くふくらむ。色は base（元の絵）の色を使う。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D base : filter_linear, repeat_disable;
uniform float depth = 1.0;          // ふくらみの強さ
uniform float roundness = 1.0;      // 1 で丸く、大きいほど上が平ら
uniform vec3 light_dir = vec3(-0.5, -0.5, 0.7); // 光の来る向き（画面の右が +x、下が +y、手前が +z）
uniform float ambient = 0.45;       // 陰でも残る明るさ
uniform float diffuse = 0.75;       // 光が当たる所の明るさ
uniform vec4 shade_color : source_color = vec4(0.0, 0.0, 0.0, 1.0); // 陰の色（元の色に掛ける）
uniform bool use_shade_color = false;
uniform vec4 highlight : source_color = vec4(1.0);
uniform float highlight_strength = 0.8;
uniform float shininess = 40.0;     // つやの小ささ（大きいほど小さく鋭い）
uniform float sharpness = 0.0;      // つやのふちのくっきりさ（0 でなめらか、1 でパキッと）
uniform float rim = 0.4;            // ふちの暗さ
uniform float size = 20.0;          // ぼかしの大きさ（傾きの物差し）
uniform bool round_corners = true;  // 角を丸める（角はふくらむと丸くなる）

float height_at(sampler2D tex, vec2 uv) {
	// ぼかした濃さは、形のふちで約 0.5、奥へ行くほど 1 に近づく。0〜1 に直してから、円の断面の形にする。
	float h = clamp((texture(tex, uv).a - 0.4) / 0.6, 0.0, 1.0);
	float dome = sqrt(h * (2.0 - h));
	// roundness が大きいほど、上が平らで、ふちだけが丸い。
	return 1.0 - pow(1.0 - dome, 1.0 + roundness);
}

void fragment() {
	vec4 src = texture(base, UV);
	if (round_corners) {
		// ぼかした濃さが低い所（とがった角の先）は、ふくらんだ形の外なので消す。
		src.a *= smoothstep(0.3, 0.4, texture(TEXTURE, UV).a);
	}
	if (src.a <= 0.0) {
		COLOR = vec4(0.0);
	} else {
		vec2 px = TEXTURE_PIXEL_SIZE;
		float hx = height_at(TEXTURE, UV + vec2(px.x, 0.0)) - height_at(TEXTURE, UV - vec2(px.x, 0.0));
		float hy = height_at(TEXTURE, UV + vec2(0.0, px.y)) - height_at(TEXTURE, UV - vec2(0.0, px.y));
		// 傾きは「ぼかしの大きさ」で割った高さの差。size が大きいほどなだらかになるので掛けて戻す。
		vec3 n = normalize(vec3(-hx * depth * size * 0.5, -hy * depth * size * 0.5, 1.0));
		vec3 l = normalize(light_dir);
		float lambert = max(dot(n, l), 0.0);
		vec3 shade = use_shade_color ? shade_color.rgb : vec3(0.0);
		// 光が当たらない向きは「元の色×陰の色」寄り、当たる向きは明るく。
		vec3 color = mix(src.rgb * mix(shade, vec3(1.0), ambient), src.rgb * (ambient + diffuse), lambert);
		// ふち：面が横を向くほど暗く（陰の色へ）。
		float edge = pow(1.0 - n.z, 1.5) * rim;
		color = mix(color, src.rgb * shade * 0.6 + color * 0.4, clamp(edge, 0.0, 1.0));
		// つや：光と目（手前）のあいだの向きと、面の向きが近いほど光る。
		vec3 h = normalize(l + vec3(0.0, 0.0, 1.0));
		float spec = pow(max(dot(n, h), 0.0), shininess);
		if (sharpness > 0.0) {
			float edge0 = mix(0.0, 0.45, sharpness);
			spec = mix(spec, smoothstep(edge0, edge0 + mix(1.0, 0.05, sharpness), spec), sharpness);
		}
		color = mix(color, highlight.rgb, clamp(spec * highlight_strength * highlight.a, 0.0, 1.0));
		COLOR = vec4(color, src.a);
	}
}
