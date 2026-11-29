// 地形の上面にだけ、共通の16画素の縁を重ねる。下地の色と崖の素材は保持する。
uniform bool blend_active = false;
uniform sampler2DArray blend_indices : filter_nearest, repeat_disable;
uniform sampler2D blend_atlas : filter_nearest, repeat_disable;
uniform int blend_block = 64;
uniform int blend_columns = 1;
vec3 blend_ground(vec3 base, ivec2 cell, vec2 point) {
	if (!blend_active) return base;
	ivec2 block = cell / blend_block;
	int layer = block.y * blend_columns + block.x;
	int index = int(texelFetch(blend_indices,ivec3(cell % blend_block,layer),0).r);
	if (index == 0) return base;
	ivec2 offset = ivec2(index % 32,index / 32) * 16;
	vec4 edge = texelFetch(blend_atlas,offset + ivec2(fract(point) * 16.0),0);
	return mix(base,edge.rgb,edge.a);
}
