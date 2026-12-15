# 帯名が途中で切れる場合も、通常の文字描画と同じ書体・字間・代替フォントを使う。
extends RefCounted

const SIZE := 16
const CACHE_LIMIT := 8192

var _font: Font
var _entries := {}
var _count := 0


# 同じ字幕を再描画するときは組版を再利用。文字数と字形数で保持量を制限する。
func _glyphs(server: TextServer, font: Font, caption: String) -> Array:
	if _font != font:
		_entries.clear()
		_count = 0
		_font = font
	if _entries.has(caption):
		return _entries[caption]
	var shaped := TextLine.new()
	shaped.add_string(caption, font, SIZE)
	var glyphs := server.shaped_text_get_glyphs(shaped.get_rid())
	var cost := maxi(glyphs.size(), caption.length())
	if cost <= CACHE_LIMIT:
		while _count + cost > CACHE_LIMIT:
			var oldest: String = _entries.keys()[0]
			_count -= maxi(oldest.length(), _entries[oldest].size())
			_entries.erase(oldest)
		_entries[caption] = glyphs
		_count += cost
	return glyphs


# 字形のうち帯内に入る部分だけ、描画用テクスチャから直接転送する。
static func _draw_part(server: TextServer, canvas: RID, face: RID, id: int, box: Rect2, visible: Rect2) -> void:
	var key := Vector2i(SIZE, 0)
	var texture := server.font_get_glyph_texture_rid(face, key, id)
	if not texture.is_valid():
		return
	var uv := server.font_get_glyph_uv_rect(face, key, id)
	var scale := uv.size / box.size
	var source := Rect2(uv.position + (visible.position - box.position) * scale, visible.size * scale)
	# 通常字形と同じ方式で合成する。代替フォントは字形ごとに判定する。
	if server.font_get_antialiasing(face) == TextServer.FONT_ANTIALIASING_LCD:
		RenderingServer.canvas_item_add_lcd_texture_rect_region(canvas,visible,texture,source,Color.WHITE)
	else:
		RenderingServer.canvas_item_add_texture_rect_region(canvas,visible,texture,source,Color.WHITE,false,true)


# 帯内に収まる通常の名前は標準描画。端で欠ける文字や低い段だけ字形ごとに切り抜く。
func draw(line: Control, font: Font, caption: String, origin: Vector2, clip: Rect2) -> void:
	if origin.x >= clip.end.x:
		return
	var width := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x
	if origin.x + width <= clip.position.x:
		return
	var fits_y := origin.y - font.get_ascent(SIZE) >= clip.position.y and origin.y + font.get_descent(SIZE) <= clip.end.y
	if fits_y and origin.x >= clip.position.x and origin.x + width + 1 <= clip.end.x:
		line.draw_string(font, origin, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE)
		return
	var server := TextServerManager.get_primary_interface()
	var canvas := line.get_canvas_item()
	var pen := origin
	var key := Vector2i(SIZE, 0)
	for glyph: Dictionary in _glyphs(server, font, caption):
		# 右端からはみ出す字形・結合文字の余裕を取り、見えない残りの字幕は描画しない。
		if pen.x > clip.end.x + SIZE * 2:
			break
		var face: RID = glyph.font_rid
		var id := int(glyph.index)
		var advance := float(glyph.advance)
		for i in int(glyph.repeat):
			var at := pen + Vector2(glyph.offset)
			pen.x += advance
			if at.x + SIZE * 2 < clip.position.x or not face.is_valid() or id == 0:
				continue
			server.font_render_glyph(face, key, id)
			var box := Rect2(at.round() + server.font_get_glyph_offset(face, key, id), server.font_get_glyph_size(face, key, id))
			var visible := box.intersection(clip)
			if not visible.has_area():
				continue
			if visible == box:
				server.font_draw_glyph(face, canvas, SIZE, at, id, Color.WHITE)
			else:
				_draw_part(server, canvas, face, id, box, visible)
