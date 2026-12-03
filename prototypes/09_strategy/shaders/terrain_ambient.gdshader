// 地形の上の透明な連番を共通の時計で送る。マスごとに開始コマをずらす。
shader_type canvas_item;
render_mode unshaded;

#include "res://shaders/battle_surface_depth.gdshaderinc"

uniform float frames = 1.;
uniform float fps = 10.;
uniform bool use_depth = false;
uniform sampler2D depth_tex : filter_nearest;
uniform vec2 depth_origin = vec2(0.0);
varying vec2 atlas_uv;
varying vec2 world_pos;
varying float ground_depth;
varying float playing;

void vertex() {
	float period = max(round(INSTANCE_CUSTOM.z),frames);
	float index = mod(floor(TIME*fps) + floor(INSTANCE_CUSTOM.x*period),period);
	playing = float(index < frames);
	atlas_uv = vec2((min(index,frames-1.)+UV.x)/frames,UV.y);
	world_pos = (MODEL_MATRIX * vec4(VERTEX,0.,1.)).xy;
	ground_depth = INSTANCE_CUSTOM.y;
}

void fragment() {
	if (playing < .5) discard;
	if (use_depth) {
		ivec2 p = ivec2(floor(world_pos - depth_origin));
		if (all(greaterThanEqual(p,ivec2(0))) && all(lessThan(p,textureSize(depth_tex,0)))) {
			vec4 d = texelFetch(depth_tex,p,0);
			if (d.b > .5 && unpack_battle_depth(d.rg, d.b) > ground_depth + .7) discard;
		}
	}
	COLOR = texture(TEXTURE,atlas_uv);
}
