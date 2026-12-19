// 物に付けた「色調補正」（AviUtl2）。描画面は透明度を掛けた色で持つため、色だけを戻して補正し、また掛け直す。
// 順番：明るさ → コントラスト → ガンマ → 輝度・彩度・色相（色空間 YUV か OKLAB の上で）。
// clamp_steps が真（「飽和する」）なら段ごとに 0〜1 で止め、偽なら最後に一回だけ止める。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://shaders/cutscene_object_filter_color_math.gdshaderinc"

void fragment() {
	vec4 source = texture(TEXTURE, UV);
	if (source.a <= 0.0) {
		COLOR = vec4(0.0);
	} else {
		COLOR = vec4(cutscene_standard_grade_rgb(source.rgb / source.a) * source.a, source.a);
	}
}
