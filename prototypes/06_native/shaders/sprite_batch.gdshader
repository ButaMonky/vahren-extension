// ユニット・飾り・オブジェクト・足元の影を、1回の描画でまとめて描くシェーダー（MultiMesh 用）。
// 四角ごとの違いは C++（sprite_batch.cpp）が詰めた値で受け取る：
//   色（COLOR）：r = 奥行きの整数部分 / 255、g = 小数部分、b = (種類×4 + 陣営×2 + 光る) / 16、a = 余裕 / 4
//   追加の値（INSTANCE_CUSTOM）：アトラス（絵を1枚にまとめた画像）の中の場所 xy・大きさ zw
// 画素ごとに地形の深度の絵と比べ、地形の方が手前なら、ユニットは薄い影絵に、飾りは描かない。
shader_type canvas_item;

uniform sampler2D depth_tex : filter_nearest;
uniform vec4 ghost0 : source_color = vec4(0.6, 0.75, 1.0, 1.0);
uniform vec4 ghost1 : source_color = vec4(1.0, 0.7, 0.65, 1.0);

varying vec2 world_pos;
varying vec4 info;
varying vec2 atlas_uv;

void vertex() {
	atlas_uv = INSTANCE_CUSTOM.xy + UV * INSTANCE_CUSTOM.zw;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	info = COLOR;
}

void fragment() {
	float depth = floor(info.r * 255.0 + 0.5) + info.g;
	float code = floor(info.b * 16.0);
	float kind = floor(code / 4.0);
	float team = mod(floor(code / 2.0), 2.0);
	float flash = mod(code, 2.0);
	float margin = info.a * 4.0;
	vec4 c = texture(TEXTURE, atlas_uv);
	if (kind > 1.5) {
		c = vec4(0.0, 0.0, 0.0, 0.28 * c.a);      // 足元の影
	} else if (flash > 0.5) {
		c.rgb = mix(c.rgb, vec3(1.0), 0.7);
	}
	bool hidden = false;
	ivec2 size = textureSize(depth_tex, 0);
	ivec2 p = ivec2(floor(world_pos));
	if (p.x >= 0 && p.y >= 0 && p.x < size.x && p.y < size.y) {
		vec4 t = texelFetch(depth_tex, p, 0);
		if (t.b > 0.5) {
			float terrain = floor(t.r * 255.0 + 0.5) + t.g;
			hidden = terrain > depth + margin;
		}
	}
	if (hidden) {
		if (kind > 0.5 || c.a < 0.5) {
			discard;
		}
		vec3 g = team > 0.5 ? ghost1.rgb : ghost0.rgb;
		c = vec4(mix(c.rgb, g, 0.65), 0.45);
	}
	COLOR = c;
}
