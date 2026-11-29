// マス内の位置と崖の上端からの距離で、斜めの縮小図にも同じ素材を貼る。
uniform bool surface_art = false;
uniform bool top_variant_art = false;
uniform sampler2D surface_cells : filter_nearest, repeat_disable;
uniform sampler2D surface_atlas : filter_nearest, repeat_disable;
varying flat int surface_face;
varying float surface_drop;

vec4 artwork(int index, vec2 uv) {
	ivec2 offset = ivec2(index % 32, index / 32) * 16;
	ivec2 texel = clamp(ivec2(uv * 16.0), ivec2(0), ivec2(15));
	return texelFetch(surface_atlas, offset + texel, 0);
}

// 真上では、ばらつきの指定があるマスだけ実際の絵に差し替える。
vec3 variant_surface(vec3 base, ivec2 cell, vec2 point) {
	if (!top_variant_art || !surface_art) return base;
	vec4 styles = texelFetch(surface_cells,cell,0);
	if ((int(styles.a) & 64) == 0) return base;
	float shade = 1.0;
	if (display_mode != 5) {
		float dx = height_at(cell+ivec2(1,0))-height_at(cell-ivec2(1,0));
		float dy = height_at(cell+ivec2(0,1))-height_at(cell-ivec2(0,1));
		shade = clamp(1.0+.025*(dx+dy),.6,1.4);
	}
	return artwork(int(styles.r),fract(point)).rgb * shade;
}

vec3 painted_surface(vec3 base, ivec2 cell, vec2 point, float light) {
	if (!surface_art) return base;
	vec4 styles = texelFetch(surface_cells, cell, 0);
	if (surface_face == 0) {
		if (styles.r < 0.5) return base;
		float dx = height_at(cell + ivec2(1,0)) - height_at(cell - ivec2(1,0));
		float dy = height_at(cell + ivec2(0,1)) - height_at(cell - ivec2(0,1));
		return artwork(int(styles.r), fract(point)).rgb * clamp(1.0 + .025 * (dx + dy), .6, 1.4);
	}
	if (styles.g < .5 && styles.b < .5) return base;
	ivec2 adjacent = cell + (surface_face == 1 ? ivec2(1,0) : ivec2(0,1));
	float height = height_at(cell);
	if (all(lessThan(adjacent, dimensions))) {
		int flags = int(styles.a);
		int border = (flags >> (surface_face == 1 ? 1 : 3)) & 3;
		int next_flags = int(texelFetch(surface_cells, adjacent, 0).a);
		if (border == 1 || (border == 0 && ((flags | next_flags) & 1) == 0 &&
				height - height_at(adjacent) <= float(visual_step))) return base;
	}
	float along = fract(surface_face == 1 ? point.y : point.x);
	vec3 color = styles.g > .5 ? artwork(int(styles.g), vec2(along, fract(surface_drop / 16.0))).rgb * light : base;
	if (styles.b > .5 && surface_drop < 4.0) {
		vec4 lip = artwork(int(styles.b), vec2(along, surface_drop / 4.0));
		color = mix(color, lip.rgb * light, lip.a);
	}
	return color;
}
