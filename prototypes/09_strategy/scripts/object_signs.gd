extends Node2D
# 看板の文字（定義の sign）：物の足元から決めたずれの所に文字を描く。壊れた物・隠した物には描かない。
#   "sign": {"text": "宿屋", "color": "#ffffff", "size": 10, "offset": [0, -30], "outline": true,
#            "vertical": false, "angle": 0, "dir_offsets": {"1": [8, -28]}}
#   offset は足元の点からの画素のずれ（上がマイナス）。dir_offsets は置いた向きごとのずれ（無い向きは offset）。
#   vertical で縦書き、angle で傾き（度）。地図に置いた物の sign_text があれば、その文字を使う（同じ看板で文字だけ変える）。
#   戦闘・地図の画面では、文字を絵にして物と同じ並べ方で描く（手前の建物・ユニットに隠れる）。絵は文字と見た目ごとに一度だけ作る。
#   物を作る画面の下見も同じ絵を使うので、下見と戦闘で文字の形・位置がそろう。

const DEFAULT_SIZE := 10

var view


# 定義の看板（ob を渡すと、置いた物の文字・向きのずれも当てる）。文字が無ければ空
static func sign_of(def: Dictionary, ob: Dictionary = {}) -> Dictionary:
	var v: Variant = def.get("sign")
	if not v is Dictionary: return {}
	var text := String(ob.get("sign_text", v.get("text", "")))
	if text.strip_edges() == "": return {}
	var off: Array = v.get("offset", [0, -24]) if v.get("offset") is Array and (v.get("offset") as Array).size() >= 2 else [0, -24]
	var dirs: Variant = v.get("dir_offsets")
	var d := str(posmod(int(ob.get("dir", 0)), 4))
	if dirs is Dictionary and (dirs as Dictionary).get(d) is Array and ((dirs as Dictionary)[d] as Array).size() >= 2: off = dirs[d]
	return {"text": text, "color": Color.from_string(String(v.get("color", "#ffffff")), Color.WHITE),
		"size": clampi(int(v.get("size", DEFAULT_SIZE)), 6, 64), "offset": Vector2(float(off[0]), float(off[1])), "outline": bool(v.get("outline", true)),
		"vertical": bool(v.get("vertical", false)), "angle": clampf(float(v.get("angle", 0.0)), -90.0, 90.0)}


static var _images := {}   # 見た目の鍵 → [Image, 文字のかたまりの真ん中]


# 看板の絵の鍵（同じ文字・色・大きさ・縦横・傾き・縁取りなら同じ絵）
static func key_of(s: Dictionary) -> String:
	return "@sign/%d" % hash([s.text, (s.color as Color).to_html(), s.size, s.outline, s.vertical, s.angle])


# 看板の文字の絵：[Image, 文字のかたまりの真ん中（絵の中の点）]。文字は一度だけ作って使い回す
static func image_of(s: Dictionary) -> Array:
	var key := key_of(s)
	if _images.has(key): return _images[key]
	var font := ThemeDB.fallback_font
	var px := int(s.size)
	var pieces: Array = []   # [文字列, 真ん中からのずれ]
	if s.vertical:
		var cols := String(s.text).split("\n")
		for c in cols.size():
			var col: String = cols[c]
			for k in col.length():
				pieces.append([col[k], Vector2(-c * px * 1.15 + (cols.size() - 1) * px * 0.575, (k - (col.length() - 1) * 0.5) * px * 1.1)])
	else:
		var rows := String(s.text).split("\n")
		for r in rows.size():
			pieces.append([rows[r], Vector2(0, (r - (rows.size() - 1) * 0.5) * px * 1.2)])
	var pad := 4
	var half := Vector2.ZERO
	for item in pieces:
		var w := font.get_string_size(item[0], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		half = half.max((item[1] as Vector2).abs() + Vector2(w * 0.5, px * 0.75))
	var size := Vector2i(ceili(half.x * 2) + pad * 2, ceili(half.y * 2) + pad * 2)
	var center := Vector2(size) * 0.5
	var fill := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	for item in pieces:
		var w := font.get_string_size(item[0], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		_blit_text(fill, font, item[0], px, center + (item[1] as Vector2) + Vector2(-w * 0.5, px * 0.35))
	var img := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	var col: Color = s.color
	for y in size.y:
		for x in size.x:
			var a := fill.get_pixel(x, y).a
			if s.outline and a < 0.5:
				# 縁取り：まわり 1 画素に文字があれば黒
				var near := 0.0
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
					var q: Vector2i = Vector2i(x, y) + d
					if q.x >= 0 and q.y >= 0 and q.x < size.x and q.y < size.y: near = maxf(near, fill.get_pixel(q.x, q.y).a)
				if near > 0.3:
					img.set_pixel(x, y, Color(0, 0, 0, 0.85 * maxf(near, 1.0 - a)).blend(Color(col.r, col.g, col.b, a)))
					continue
			img.set_pixel(x, y, Color(col.r, col.g, col.b, a * col.a))
	if not is_zero_approx(float(s.angle)):
		var turned := _rotated(img, deg_to_rad(float(s.angle)))
		center += Vector2(turned.get_size() - img.get_size()) * 0.5
		img = turned
	_images[key] = [img, center]
	return _images[key]


# 文字列を Image に描く（字形の絵を TextServer から写す）。at：文字列の左端・基準線の位置
static func _blit_text(img: Image, font: Font, text: String, px: int, at: Vector2) -> void:
	var line := TextLine.new()
	line.add_string(text, font, px)
	var ts := TextServerManager.get_primary_interface()
	var rid := line.get_rid()
	var x := at.x
	for g: Dictionary in ts.shaped_text_get_glyphs(rid):
		var frid: RID = g.font_rid
		var fsize := Vector2i(int(g.font_size), 0)
		var gi := int(g.index)
		if frid.is_valid() and gi != 0:
			ts.font_render_glyph(frid, fsize, gi)
			var ti := ts.font_get_glyph_texture_idx(frid, fsize, gi)
			if ti >= 0:
				var uv := ts.font_get_glyph_uv_rect(frid, fsize, gi)
				if uv.size.x > 0 and uv.size.y > 0:
					var src := ts.font_get_texture_image(frid, fsize, ti).get_region(Rect2i(uv))
					src.convert(Image.FORMAT_RGBA8)
					var off := ts.font_get_glyph_offset(frid, fsize, gi) + (g.offset as Vector2)
					img.blend_rect(src, Rect2i(Vector2i.ZERO, src.get_size()), Vector2i(roundi(x + off.x), roundi(at.y + off.y)))
		x += float(g.advance)


# 絵を傾ける（いちばん近い画素を取る。ドット絵がにじまない）
static func _rotated(img: Image, rad: float) -> Image:
	var w := img.get_width()
	var h := img.get_height()
	var c := cos(rad)
	var sn := sin(rad)
	var nw := ceili(absf(w * c) + absf(h * sn))
	var nh := ceili(absf(w * sn) + absf(h * c))
	var out := Image.create_empty(nw, nh, false, Image.FORMAT_RGBA8)
	var oc := Vector2(nw, nh) * 0.5
	var ic := Vector2(w, h) * 0.5
	for y in nh:
		for x in nw:
			var d := Vector2(x + 0.5, y + 0.5) - oc
			var src := Vector2(d.x * c + d.y * sn, -d.x * sn + d.y * c) + ic
			var sx := int(floor(src.x))
			var sy := int(floor(src.y))
			if sx >= 0 and sy >= 0 and sx < w and sy < h: out.set_pixel(x, y, img.get_pixel(sx, sy))
	return out


# 看板の文字を canvas に描く（at：足元＋ずれの画面の位置、scale：下見の拡大）
static func draw_sign(canvas: CanvasItem, s: Dictionary, at: Vector2, scale := 1.0) -> void:
	var font := ThemeDB.fallback_font
	var px := int(float(s.size) * scale)
	canvas.draw_set_transform(at, deg_to_rad(float(s.angle)), Vector2.ONE)
	var lines: Array = []
	if s.vertical:
		# 縦書き：一文字ずつ下へ。改行は左の列へ
		var cols := String(s.text).split("\n")
		for c in cols.size():
			var col: String = cols[c]
			for k in col.length():
				lines.append([col[k], Vector2(-c * px * 1.15, (k - (col.length() - 1) * 0.5) * px * 1.1)])
	else:
		var rows := String(s.text).split("\n")
		for r in rows.size():
			lines.append([rows[r], Vector2(0, (r - (rows.size() - 1) * 0.5) * px * 1.2)])
	for item in lines:
		var w := font.get_string_size(item[0], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var pos: Vector2 = item[1] - Vector2(w * 0.5, -px * 0.35)
		if s.outline: canvas.draw_string_outline(font, pos, item[0], HORIZONTAL_ALIGNMENT_LEFT, -1, px, maxi(2, int(3 * scale)), Color(0, 0, 0, 0.85))
		canvas.draw_string(font, pos, item[0], HORIZONTAL_ALIGNMENT_LEFT, -1, px, s.color)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func has_signs() -> bool:
	for ob: Dictionary in view.sim.map.objects:
		if not sign_of(ob.def, ob).is_empty(): return true
	return false


func _draw() -> void:
	pass   # 戦闘・地図の画面の看板は battle_view.gd が絵として並べて描く（手前の物に隠れるように）
