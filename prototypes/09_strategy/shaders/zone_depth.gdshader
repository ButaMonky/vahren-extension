// 影響範囲を地面の上に塗る。UV.x に入っている奥行きを地形の深度の絵と比べ、手前の地形に隠れる所は塗らない。
shader_type canvas_item;

#include "res://shaders/battle_surface_depth.gdshaderinc"

uniform sampler2D depth_tex : filter_nearest;
uniform vec2 depth_origin = vec2(0.0);

varying vec2 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	ivec2 size = textureSize(depth_tex, 0);
	ivec2 p = ivec2(floor(world_pos - depth_origin));
	if (p.x >= 0 && p.y >= 0 && p.x < size.x && p.y < size.y) {
		vec4 t = texelFetch(depth_tex, p, 0);
		if (t.b > 0.5) {
			float terrain = unpack_battle_depth(t.rg, t.b);
			if (terrain > UV.x + 0.08) {
				discard;
			}
		}
	}
	// 斜めの縞模様で「範囲」だと分かるようにする
	float stripe = step(0.5, fract((world_pos.x + world_pos.y * 2.0) / 8.0));
	COLOR = vec4(COLOR.rgb, COLOR.a * (0.55 + 0.45 * stripe));
}
