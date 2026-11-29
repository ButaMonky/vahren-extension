// 縮小時は地形と高さを一マス一画素から読み、同じ部品で天面と手前の崖を描く。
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
vec4 empty_color(ivec2 cell) {
 return vec4(vec3(.6), show_void ? .08 * float(1+(cell.x+cell.y)%2) : 0.0);
}
uniform vec2 tile_half;
uniform float top_cell;
uniform float step_px;
uniform vec2 origin;
uniform int display_mode;
varying flat vec4 ink;
varying flat ivec2 style_cell;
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
	vec3 rgb = texelFetch(terrain, cell, 0).rgb;
	if (display_mode == 5) return rgb;
	float dx = height_at(cell + ivec2(1,0)) - height_at(cell - ivec2(1,0));
	float dy = height_at(cell + ivec2(0,1)) - height_at(cell - ivec2(0,1));
	if (display_mode == 1) {
		rgb = vec3(h / 255.0);
	} else if (display_mode == 2) {
		const vec3 bands[8] = vec3[8](vec3(.137,.231,.333),vec3(.212,.349,.420),vec3(.302,.459,.435),vec3(.459,.569,.424),
			vec3(.659,.647,.431),vec3(.773,.671,.502),vec3(.800,.729,.659),vec3(.898,.871,.824));
		rgb = bands[int(h) / 32];
	} else if (display_mode == 3) {
		rgb = vec3(.18 + .79 * max(0.0, dot(normalize(vec3(-dx,-dy,12.0)),vec3(-.45,-.55,.70))));
	} else if (display_mode == 4) {
		rgb = vec3(.78,1.0,.92) * (.32 + h / 600.0);
	} else {
		rgb *= clamp(1.0 + .025 * (dx + dy), .6, 1.4);
	}
	return rgb;
}

void vertex() {
	ivec2 cell = ivec2(INSTANCE_ID % dimensions.x, INSTANCE_ID / dimensions.x);
	float h = height_at(cell);
	bool hole = texelFetch(terrain,cell,0).a < .5;
	if (hole) h = 0.0;
	vec2 corner = vec2(cell) + VERTEX;
	map_point=corner;
	vec3 rgb = surface_color(cell,h);
	style_cell = cell;
	surface_face = int(UV.x);
	surface_drop = 0.0;
	if (iso) {
		// UV.x は面（0 天面、1 右、2 手前）、UV.y は崖の下端。
		if (UV.x > .5) {
			ivec2 adjacent = cell + (UV.x < 1.5 ? ivec2(1,0) : ivec2(0,1));
			float base = any(greaterThanEqual(adjacent, dimensions)) ? 0.0 : height_at(adjacent);
			surface_drop = (h - min(base, h)) * UV.y * step_px;
			h = mix(h, min(base, h), UV.y);
			rgb *= UV.x < 1.5 ? .72 : .60;
		}
		VERTEX = origin + vec2((corner.x-corner.y)*tile_half.x,(corner.x+corner.y)*tile_half.y - h*step_px);
	} else {
		map_point = VERTEX * vec2(dimensions);
		VERTEX = map_point * top_cell;
	}
	ink = hole ? empty_color(cell) : vec4(rgb,1.0);
}
uniform bool quick_mask=false;
uniform bool only_mask=false;
void fragment() {
	if (iso) {
		ivec2 c=clamp(ivec2(map_point),ivec2(0),dimensions-1);
		vec3 color = painted_surface(ink.rgb, style_cell, map_point, surface_face == 1 ? .72 : .60);
		if(surface_face == 0) color = blend_ground(color,style_cell,map_point);
		COLOR=vec4(marked_surface(color,c,map_point),ink.a);
	} else {
		ivec2 cell = clamp(ivec2(map_point),ivec2(0),dimensions-1);
		vec3 color = variant_surface(surface_color(cell,height_at(cell)),cell,map_point);
		color = blend_ground(color,cell,map_point);
		COLOR = texelFetch(terrain,cell,0).a < .5 ? empty_color(cell) : vec4(marked_surface(color,cell,map_point),1.0);
	}
	if(quick_mask){
		float alpha=.4*(1.-mask_weight(clamp(ivec2(map_point),ivec2(0),dimensions-1)));
		COLOR=only_mask ? vec4(1.,0.,0.,alpha) : vec4(mix(COLOR.rgb,vec3(1.,0.,0.),alpha),COLOR.a);
	}
}
