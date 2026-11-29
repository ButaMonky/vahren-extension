// 共有の高さ・地形・選択の画像から、ペインに見える行列だけを投影する。
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D terrain : filter_nearest, repeat_disable;
uniform int height_shift=5;
uniform int height_columns=1;
uniform sampler2DArray elevation : filter_nearest, repeat_disable;
uniform ivec2 dimensions;
uniform sampler2DArray mask_tiles:filter_nearest,repeat_disable;
uniform int mask_tile=32;
float mask_weight(ivec2 cell){
	ivec2 block=cell/mask_tile;
	int layer=block.y*((dimensions.x+mask_tile-1)/mask_tile)+block.x;
	return texelFetch(mask_tiles,ivec3(cell%mask_tile,layer),0).r;
}

uniform bool iso;
uniform bool show_void = true;
uniform bool compact=false;
uniform ivec2 first_cell;
uniform int visible_columns = 1;
uniform bool show_grid = false;
uniform sampler2D selection_tex : filter_nearest, repeat_disable;
uniform bool show_selection = false;
uniform bool quick_mask=false;
uniform vec2 tile_half;
uniform float top_cell;
uniform float step_px;

uniform int display_mode;
varying flat ivec2 tile_cell;
varying flat float face_light;
varying vec2 map_point;

float height_at(ivec2 p) {
	p=clamp(p,ivec2(0),dimensions-1);
	ivec2 block=p >> ivec2(height_shift);
	int layer=block.y*height_columns+block.x;
	return round(255.*texelFetch(elevation,ivec3(p-(block << ivec2(height_shift)),layer),0).r);
}

// 真上は地図全体を一枚の四角で描き、一マスずつの頂点処理を省く。
#include "overlay_surface.gdshaderinc"
#include "surface_art.gdshaderinc"
#include "blend_surface.gdshaderinc"

vec3 surface_color(ivec2 cell, float h) {
	if (display_mode == 5) return texelFetch(terrain, cell, 0).rgb;
	if (display_mode == 1) return vec3(h / 255.0);
	if (display_mode == 2) {
		const vec3 bands[8] = vec3[8](vec3(.137,.231,.333),vec3(.212,.349,.420),vec3(.302,.459,.435),vec3(.459,.569,.424),
			vec3(.659,.647,.431),vec3(.773,.671,.502),vec3(.800,.729,.659),vec3(.898,.871,.824));
		return bands[int(h) / 32];
	}
	if (display_mode == 4) return vec3(.78,1.0,.92) * (.32 + h / 600.0);
	float dx = height_at(cell + ivec2(1,0)) - height_at(cell - ivec2(1,0));
	float dy = height_at(cell + ivec2(0,1)) - height_at(cell - ivec2(0,1));
	if (display_mode == 3) return vec3(.18 + .79 * max(0.0, dot(normalize(vec3(-dx,-dy,12.0)),vec3(-.45,-.55,.70))));
	return texelFetch(terrain, cell, 0).rgb * clamp(1.0 + .025 * (dx + dy), .6, 1.4);
}

// 空白では地形の高さを残しても、描く面だけを高さ 0 に置く。
float surface_height(ivec2 cell) {
	return texelFetch(terrain,cell,0).a < .5 ? 0.0 : height_at(cell);
}

void vertex() {
	ivec2 cell = first_cell + ivec2(INSTANCE_ID % visible_columns, INSTANCE_ID / visible_columns);
	if (compact) cell=ivec2(round(INSTANCE_CUSTOM.xy));
	float h = surface_height(cell);
	vec2 corner = vec2(cell) + VERTEX*vec2(compact ? INSTANCE_CUSTOM.z : 1.0,1.0);
	tile_cell = cell;
	face_light = 1.0;
	map_point = corner;
	surface_face = int(UV.x);
	surface_drop = 0.0;
	if (iso) {
		// UV.x は面（0 天面、1 右、2 手前）、UV.y は崖の下端。
		if (UV.x > .5) {
			ivec2 adjacent = cell + (UV.x < 1.5 ? ivec2(1,0) : ivec2(0,1));
			float base = any(greaterThanEqual(adjacent, dimensions)) ? 0.0 : surface_height(adjacent);
			surface_drop = (h - min(base, h)) * UV.y * step_px;
			h = mix(h, min(base, h), UV.y);
			face_light = UV.x < 1.5 ? .72 : .60;
		}
		VERTEX = vec2((corner.x-corner.y)*tile_half.x,(corner.x+corner.y)*tile_half.y - h*step_px);
	} else {
		map_point = VERTEX * vec2(dimensions);
		VERTEX = map_point * top_cell;
	}
}
// 選択の境界は隣接値を同じ画像で参照する。点線の移動にもCPUの再走査は要らない。
float weight_at(ivec2 cell) {
	if (any(lessThan(cell,ivec2(0))) || any(greaterThanEqual(cell,dimensions))) return 0.0;
	return quick_mask ? mask_weight(cell) : texelFetch(selection_tex,cell,0).r;
}

void fragment() {
	ivec2 cell = clamp(ivec2(floor(map_point)),ivec2(0),dimensions-1);
	ivec2 source = iso && face_light < 1.0 ? tile_cell : cell;
	vec3 color = surface_color(source, height_at(source)) * face_light;
	if(iso) color = painted_surface(color, source, map_point, face_light);
	else color = variant_surface(color,source,map_point);
	if(!iso || surface_face == 0) color = blend_ground(color,source,map_point);
	if(face_light==1.) color=marked_surface(color,source,map_point);
	vec2 cell_uv = fract(map_point);
	vec2 line_width = clamp(fwidth(map_point),vec2(.002),vec2(.2));
	if (show_grid && any(lessThan(cell_uv,line_width*.65))) color *= .75;
	if (show_selection) {
		float w = weight_at(cell);
		if (w > 0.0 && w < 1.0) color = mix(color,vec3(.45,.79,1.0),.35*w);
		if (w >= .5) {
			bool edge = (cell_uv.x < line_width.x*1.7 && weight_at(cell-ivec2(1,0)) < .5)
				|| (1.0-cell_uv.x < line_width.x*1.7 && weight_at(cell+ivec2(1,0)) < .5)
				|| (cell_uv.y < line_width.y*1.7 && weight_at(cell-ivec2(0,1)) < .5)
				|| (1.0-cell_uv.y < line_width.y*1.7 && weight_at(cell+ivec2(0,1)) < .5);
			if (edge) color = vec3(step(.5,fract((FRAGCOORD.x+FRAGCOORD.y)*.125+TIME*1.8)));
		}
	}
	if (quick_mask) color=mix(color,vec3(1.,0.,0.),.4*(1.-mask_weight(cell)));
	if (texelFetch(terrain,source,0).a < .5) {
		float alpha = show_void ? .08 * float(1 + (source.x + source.y) % 2) : 0.0;
		COLOR = vec4(vec3(.6),alpha);
	} else {
		COLOR = vec4(color,1.0);
	}
}
