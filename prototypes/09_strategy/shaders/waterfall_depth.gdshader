// 滝の面を、地形の深度の絵と比べて描く。面の奥行きは、辺の両端（画面の横位置 xa・xb）の奥行き da・db の間を補う。
shader_type canvas_item;

#include "res://shaders/battle_surface_depth.gdshaderinc"

uniform sampler2D depth_tex : filter_nearest;
uniform vec2 depth_origin = vec2(0.0);
uniform vec4 edge = vec4(0.0);      // xa, da, xb, db

varying vec2 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	ivec2 size = textureSize(depth_tex, 0);
	ivec2 p = ivec2(floor(world_pos - depth_origin));
	if (p.x >= 0 && p.y >= 0 && p.x < size.x && p.y < size.y) {
		vec4 t = texelFetch(depth_tex, p, 0);
		if (t.b > 0.5) {
			float terrain = unpack_battle_depth(t.rg, t.b);
			float k = clamp((world_pos.x - edge.x) / max(abs(edge.z - edge.x), 0.001) * sign(edge.z - edge.x), 0.0, 1.0);
			float mine = mix(edge.y, edge.w, k);
			if (terrain > mine + 0.15) {
				discard;
			}
		}
	}
	COLOR = c;
}
