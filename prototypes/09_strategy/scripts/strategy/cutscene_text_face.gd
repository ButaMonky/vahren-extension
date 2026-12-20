# 書体ファイルを含む帯も、元の指定を残してOSの書体を試せる。
extends RefCounted

static var _families := PackedStringArray()
static var _picker_arrow: Texture2D


static func add_row(board: Control, rows: Control, track: Dictionary) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.add_child(Control.new())
	var caption := preload("cutscene_number_caption.gd").new()
	caption.text = "フォント"
	caption.key.visible = false
	row.add_child(caption)
	var picker := OptionButton.new()
	picker.name = &"StoryTextFont"
	picker.fit_to_longest_item = false
	picker.clip_text = true
	picker.add_theme_font_override("font", preload("cutscene_ui_font.gd").regular())
	picker.add_theme_font_size_override("font_size", 13)
	picker.add_theme_color_override("font_color", Color.WHITE)
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var face := caption.get_theme_stylebox(state).duplicate() as StyleBoxFlat
		face.content_margin_left = 3
		picker.add_theme_stylebox_override(state, face)
	caption.pressed.connect(func(): picker.show_popup())
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var source := String(track.get("font", "")).get_file()
	var current := String(track.get("font_family", ""))
	picker.add_item(source if source else "Yu Gothic UI")
	if _families.is_empty():
		_families = OS.get_system_fonts()
		_families.sort()
	for family in _families:
		if family != picker.get_item_text(0):
			picker.add_item(family)
	if current and not _families.has(current):
		picker.add_item(current)
	for i in picker.item_count:
		if picker.get_item_text(i) == current:
			picker.select(i)
			break
	picker.item_selected.connect(func(i: int):
		var before: Dictionary = board._edit_view()
		if i == 0:
			track.erase("font_family")
		else:
			track.font_family = picker.get_item_text(i)
		board._changed("テキストのフォントを変更", before))
	row.add_child(picker)
	row.add_child(Control.new())
	rows.add_child(row)
	var inherited_arrow := picker.get_theme_icon("arrow")
	if inherited_arrow != null and inherited_arrow.get_size() == Vector2(12, 12):
		var arrow := _font_picker_arrow()
		if arrow != null:
			picker.add_theme_icon_override("arrow", arrow)
	board._inspector.register_item("object", row)


# 既定の矢印と同じ12px角に収め、右余白と文字に使える幅を変えない。
static func _font_picker_arrow() -> Texture2D:
	if _picker_arrow != null:
		return _picker_arrow
	var image := Image.create_empty(12, 12, false, Image.FORMAT_RGBA8)
	if image == null or image.is_empty():
		return null
	# 白い下三角の斜辺を画素内の被覆率で滑らかにする。
	const TOP := 2.375
	const BOTTOM := 9.8
	const SAMPLES := 8
	for y in range(12):
		for x in range(12):
			var covered := 0
			for sy in range(SAMPLES):
				var sample_y := y + (sy + 0.5) / SAMPLES
				if sample_y < TOP or sample_y >= BOTTOM:
					continue
				var progress := (sample_y - TOP) / (BOTTOM - TOP)
				var center := lerpf(6.0, 5.9, progress)
				var half_width := 5.8 * (1.0 - progress)
				for sx in range(SAMPLES):
					if absf(x + (sx + 0.5) / SAMPLES - center) <= half_width:
						covered += 1
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, float(covered) / (SAMPLES * SAMPLES)))
	_picker_arrow = ImageTexture.create_from_image(image)
	return _picker_arrow


# 共有の書体自体は変更しない。選択枠・折り返し・描画に同じ書体を渡す。
static func styled(base: Font, family: String, spacing: int, bold := false, italic := false) -> Font:
	if family:
		var system := SystemFont.new()
		system.font_names = PackedStringArray([family])
		system.fallbacks = [base]
		base = system
	if spacing == 0 and not bold and not italic:
		return base
	var variant := FontVariation.new()
	variant.base_font = base
	variant.spacing_glyph = spacing
	if bold:
		variant.variation_embolden = 0.7
	if italic:
		variant.variation_transform = Transform2D(Vector2.RIGHT, Vector2(-0.22, 1), Vector2.ZERO)
	return variant


# Godotの書体は整数サイズ・整数字間。倍率と各文字に累積する端数を分ける。
static func metrics(pose: Dictionary) -> Dictionary:
	var size := maxf(1.0, pose.get("text_size", 44.0))
	var pixels := roundi(size)
	var ratio := size / pixels
	var spacing := float(pose.get("letter_spacing", 0.0)) / ratio
	return {"bold":pose.get("bold", false), "italic":pose.get("italic", false), "vertical":pose.get("anchor", -1) >= 9,
		"size":pixels, "ratio":ratio, "spacing":roundi(spacing), "extra":spacing - roundi(spacing)}


static func advance(text: String, font: Font, pixels: int, extra: float) -> float:
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x
	if is_zero_approx(extra):
		return width
	return width + extra * TextServerManager.get_primary_interface().string_get_character_breaks(text, "ja").size()


# 字間の端数は字形自体を伸ばさず、結合文字をひとまとまりにして位置に加算する。
static func draw_spaced(painter: CanvasItem, font: Font, pixels: int, text: String, pos: Vector2,
		extra: float, outline: int, paint: Color) -> void:
	var line := TextLine.new()
	line.add_string(text, font, pixels, "ja")
	var server := TextServerManager.get_primary_interface()
	var target := painter.get_canvas_item()
	var count := 0
	var pen := pos
	for glyph: Dictionary in server.shaped_text_get_glyphs(line.get_rid()):
		var face: RID = glyph.font_rid
		for i in int(glyph.repeat):
			if glyph.count > 0:
				count += 1
			var at := pen + Vector2(glyph.offset) + Vector2(maxi(0, count - 1) * extra, 0)
			pen.x += float(glyph.advance)
			if not face.is_valid() or glyph.index == 0:
				continue
			if outline:
				server.font_draw_glyph_outline(face, target, pixels, outline, at, glyph.index, paint)
			else:
				server.font_draw_glyph(face, target, pixels, at, glyph.index, paint)


# 行幅指定と字間の端数を併用したときは、結合文字の境界で実際に入る長さを測る。
static func wrap_spaced(lines: Array[Dictionary], text: String, start: int, width: float, font: Font, metrics: Dictionary) -> void:
	var stops := TextServerManager.get_primary_interface().string_get_character_breaks(text, "ja")
	if stops.is_empty() or stops[-1] != text.length():
		stops.append(text.length())
	var offset := 0
	var first := 0
	while first < stops.size():
		var low := first
		var high := mini(first + 1, stops.size())
		# 一段ずつ範囲を広げ、長い本文の残り全部を毎回組み直さない。
		while high < stops.size() and advance(text.substr(offset, stops[high] - offset), font, metrics.size, metrics.extra) <= width:
			low = high
			high = mini(stops.size(), first + 2 * (high - first))
		while low + 1 < high:
			var middle := (low + high) >> 1
			if advance(text.substr(offset, stops[middle] - offset), font, metrics.size, metrics.extra) <= width:
				low = middle
			else:
				high = middle
		lines.append({"start":start + offset, "end":start + stops[low], "width":0.0})
		offset = stops[low]
		first = low + 1
