// ユニットや飾りを、地形の深度の絵と比べて描く。
// 画面の同じ点で地形の奥行きの方が大きい（＝地形が手前にある）ところは、
//   mode 0（ユニット）：薄い半透明の影絵にする / mode 1（飾り）：描かない
shader_type canvas_item;

uniform sampler2D depth_tex : filter_nearest;
uniform float depth = 0.0;          // このユニットの足元の奥行き（地図の x + y + 16）
uniform float margin = 0.5;         // 足元のすぐ前の地面で欠けないための余裕
uniform int mode = 0;
uniform vec4 ghost : source_color = vec4(1.0);

varying vec2 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

bool hidden() {
	ivec2 size = textureSize(depth_tex, 0);
	ivec2 p = ivec2(floor(world_pos));
	if (p.x < 0 || p.y < 0 || p.x >= size.x || p.y >= size.y) {
		return false;
	}
	vec4 t = texelFetch(depth_tex, p, 0);
	if (t.b < 0.5) {
		return false;
	}
	float terrain = floor(t.r * 255.0 + 0.5) + t.g;
	return terrain > depth + margin;
}

void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	if (hidden()) {
		if (mode == 1 || c.a < 0.5) {
			discard;
		}
		c = vec4(mix(c.rgb, ghost.rgb, 0.65), 0.45);
	}
	COLOR = c;
}
