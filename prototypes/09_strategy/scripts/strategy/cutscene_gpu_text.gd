# 入力した文字を粒の発生源になる透過画像にする。
# 文字を並べる処理と字形は Godot の文字サーバーを使い、画面を描くのを待たずに画像を作る。
extends RefCounted

const MAX_SIDE := 4096
const MAX_CHARACTERS := 256
const MAX_LINES := 6
const PADDING := 2

static var _fonts := {}


# 絵にできる範囲を超えたり、描ける字がなかったりする場合は null を返す。
static func texture(options: Dictionary, font: Font = null) -> Texture2D:
	var content: Variant = options.get("value", "")
	var requested_size: Variant = options.get("size", 96)
	var requested_color: Variant = options.get("color", "#ffffffff")
	if not content is String or not (requested_size is int or requested_size is float) \
			or not is_finite(float(requested_size)) or not requested_color is String:
		return null
	var value := String(content).replace("\r\n", "\n").replace("\r", "\n")
	var lines := value.split("\n")
	var font_size := int(requested_size)
	var color := Color.from_string(requested_color, Color.WHITE)
	if value.strip_edges().is_empty() or value.length() > MAX_CHARACTERS or lines.size() > MAX_LINES \
			or font_size < 8 or font_size > 256 or color.a <= 0.0:
		return null
	if font == null:
		var style: Variant = options.get("style", "regular")
		font = _builtin_font(style if style in ["bold", "mono"] else "regular")
	elif font is FontFile and font.multichannel_signed_distance_field:
		# 距離の表をそのまま透過画像として読まず、普通の字形をキャッシュに作らせる。
		font = font.duplicate()
		font.multichannel_signed_distance_field = false

	var server := TextServerManager.get_primary_interface()
	var placement: Array[Dictionary] = []
	var bounds := Rect2i()
	var line_top := 0.0
	for value_line: String in lines:
		var shaped := TextLine.new()
		shaped.add_string(value_line, font, font_size)
		if shaped.get_line_width() > MAX_SIDE - 2 * PADDING:
			return null
		var baseline := line_top + shaped.get_line_ascent()
		var pen := 0.0
		for glyph: Dictionary in server.shaped_text_get_glyphs(shaped.get_rid()):
			var face: RID = glyph.font_rid
			if face.is_valid() and int(glyph.index) != 0:
				var cache_size := Vector2i(int(glyph.font_size), 0)
				server.font_render_glyph(face, cache_size, int(glyph.index))
				var page := server.font_get_glyph_texture_idx(face, cache_size, int(glyph.index))
				if page >= 0:
					var source := Rect2i(server.font_get_glyph_uv_rect(face, cache_size, int(glyph.index)))
					var size := Vector2i(server.font_get_glyph_size(face, cache_size, int(glyph.index)).round())
					var delta := server.font_get_glyph_offset(face, cache_size, int(glyph.index)) + Vector2(glyph.offset)
					for i in int(glyph.repeat):
						var origin := Vector2i((Vector2(pen + float(glyph.advance) * i, baseline) + delta).round())
						if size.x > 0 and size.y > 0:
							var target := Rect2i(origin, size)
							bounds = bounds.merge(target)
							placement.append({"face": face, "cache_size": cache_size, "page": page,
								"glyph": int(glyph.index), "source": source, "target": target})
			pen += float(glyph.advance) * int(glyph.repeat)
		line_top += maxf(float(font_size), shaped.get_line_ascent() + shaped.get_line_descent())
		if line_top > MAX_SIDE - 2 * PADDING:
			return null

	var size := bounds.size + Vector2i.ONE * 2 * PADDING
	if placement.is_empty() or maxi(size.x, size.y) > MAX_SIDE:
		return null
	var output := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var pages := {}
	var stamps := {}
	for item in placement:
		var page_key := [item.face, item.cache_size, item.page]
		if not pages.has(page_key):
			pages[page_key] = server.font_get_texture_image(item.face, item.cache_size, item.page)
		var stamp_key := [item.face, item.cache_size, item.glyph]
		if not stamps.has(stamp_key):
			stamps[stamp_key] = _tinted_glyph(pages[page_key], item.source, item.target.size, color)
		var stamp: Image = stamps[stamp_key]
		if stamp != null:
			output.blend_rect(stamp, Rect2i(Vector2i.ZERO, stamp.get_size()),
				item.target.position - bounds.position + Vector2i.ONE * PADDING)
	return ImageTexture.create_from_image(output)


# 字形の透明度を使い、文字全体の色をそろえる。
static func _tinted_glyph(page: Image, source: Rect2i, size: Vector2i, color: Color) -> Image:
	if page == null or source.size.x <= 0 or source.size.y <= 0:
		return null
	var patch := page.get_region(source)
	patch.convert(Image.FORMAT_RGBA8)
	if patch.get_size() != size:
		patch.resize(size.x, size.y, Image.INTERPOLATE_BILINEAR)
	var data := patch.get_data()
	var red := color.r8
	var green := color.g8
	var blue := color.b8
	for i in range(0, data.size(), 4):
		data[i] = red
		data[i + 1] = green
		data[i + 2] = blue
		data[i + 3] = roundi(float(data[i + 3]) * color.a)
	return Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8, data)


# 端末にある日本語の書体を優先し、見つからなければ文字サーバーの代替書体を使う。
static func _builtin_font(style: String) -> Font:
	if not _fonts.has(style):
		var font: Font
		if OS.get_system_fonts().is_empty():
			font = ThemeDB.fallback_font
			if style == "bold":
				var variation := FontVariation.new()
				variation.base_font = font
				variation.variation_embolden = 0.8
				font = variation
		else:
			var system := SystemFont.new()
			system.font_names = PackedStringArray(["Cascadia Mono", "Consolas", "Noto Sans Mono CJK JP", "monospace"] if style == "mono"
				else ["Yu Gothic UI", "Meiryo", "Noto Sans CJK JP", "sans-serif"])
			if style == "bold":
				system.font_weight = 700
			font = system
		_fonts[style] = font
	return _fonts[style]
