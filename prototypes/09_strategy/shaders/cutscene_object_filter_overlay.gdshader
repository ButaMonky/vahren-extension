// 物の上に画像ファイルを重ねる効果（AviUtl2 の「画像合成」）。物の範囲の中だけに描く。
// 画像は scale 倍にし、画像の anchor（0〜1 の割合）の点を物の anchor の点から offset だけずらした所に置く。
// looped なら画像を並べて敷き詰める。
// blend 0：色を画像の色にする（透明度は物のまま）。1：画像の明るさを透明度に掛ける。2：画像の明るさを透明度にする。
// 3：画像を物の後ろに敷く。4：画像を物の前に重ねる。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://shaders/cutscene_object_filter_object_space.gdshaderinc"

uniform sampler2D image : filter_linear, repeat_enable;
uniform vec2 image_size = vec2(1.0);
uniform vec2 anchor = vec2(0.5);
uniform vec2 offset = vec2(0.0);
uniform float scale = 1.0;
uniform bool looped = true;
uniform int blend = 0;

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec2 q = object_point(UV, TEXTURE_PIXEL_SIZE);
	if (!rect_known() || !inside_object(q)) {
		COLOR = c;
	} else {
		vec2 size = rect_max - rect_min;
		vec2 at = (q - rect_min - size * anchor - offset) / max(scale, 1e-6) + image_size * anchor;
		vec2 uv = at / image_size;
		vec4 picture = vec4(0.0);
		if (looped || (all(greaterThanEqual(uv, vec2(0.0))) && all(lessThanEqual(uv, vec2(1.0))))) {
			picture = texture(image, looped ? fract(uv) : uv);
			picture.rgb *= picture.a;
		}
		float light = picture.a > 0.0 ? dot(picture.rgb / picture.a, vec3(0.299, 0.587, 0.114)) * picture.a : 0.0;
		if (blend == 0) {
			vec3 straight = picture.a > 0.0 ? picture.rgb / picture.a : vec3(0.0);
			vec3 own = c.a > 0.0 ? c.rgb / c.a : vec3(0.0);
			COLOR = vec4(mix(own, straight, picture.a) * c.a, c.a);
		} else if (blend == 1) {
			COLOR = c * light;
		} else if (blend == 2) {
			vec3 own = c.a > 0.0 ? c.rgb / c.a : vec3(0.0);
			COLOR = vec4(own * light, light);
		} else if (blend == 3) {
			COLOR = c + picture * (1.0 - c.a);
		} else {
			COLOR = picture + c * (1.0 - picture.a);
		}
	}
}
