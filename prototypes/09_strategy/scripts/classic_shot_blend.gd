# 通常弾の見た目（#2251、#2245）。描画順と足元からの持ち上げは別の値。
extends RefCounted


# 0x599E72～0x599F90。ground の文字列は接地印、整数は描画分類。
# 試験対象は分類0（地面）、1（通常）、2（画像に色を足す）。範囲外は通常層。
static func apply(part: Dictionary, look: Dictionary) -> void:
	look.ground_layer = look.ground
	look.texture_add = false
	var bright: Variant = part.get("bright")
	var is_bright: bool = is_same(bright, true) or (bright is String and bright == "on")
	var has_mark: bool = is_same(part.get("vt_draw"), true)
	if not has_mark:
		# bright は変換ツールの印なしでも原作どおり（画像があれば頂点色加算＋通常α合成）。
		# ground の分類は印があるときだけ。
		look.texture_add = is_bright and not String(look.image).is_empty()
		look.bright = is_bright and not look.texture_add
		return
	var value: Variant = part.get("ground")
	var word := str(value).strip_edges()
	var group := 1
	if value != null:
		group = int(value) if value is int or value is float else int(word.get_slice("*", 1))
		if word.is_valid_int():
			group = int(word)
	look.ground = is_same(value, true) or word.get_slice("*", 0).strip_edges() == "on"
	if is_bright:
		group = 2
	if look.caster_image:
		group = 0
	look.ground_layer = group == 0
	look.texture_add = group == 2 and not String(look.image).is_empty()
	# 絵がない場合の代替線と命中光にはテクスチャの加算を適用しない。
	look.bright = group == 2 and not look.texture_add


# 0x4C4295。RGBだけテクスチャ段で加算し、背景とは通常のα合成。
# fragment の COLOR には既にテクスチャ色が掛かるため、頂点色を別に渡す。
static func material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
render_mode unshaded, blend_mix;
varying vec4 tint;
void vertex() {
	tint = COLOR;
}
void fragment() {
	vec4 pixel = texture(TEXTURE, UV);
	COLOR = vec4(min(pixel.rgb + tint.rgb, vec3(1.0)), pixel.a * tint.a);
}
"""
	var result := ShaderMaterial.new()
	result.shader = shader
	return result
