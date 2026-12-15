# 編集UIだけに使う。作品中の字幕の書体と分けて一度だけ取得する。
extends RefCounted

static var _regular: Font
static var _layer: Font
static var _gauge: Font


static func regular() -> Font:
	if _regular == null:
		_regular = _load_regular()
	return _regular


static func _load_regular() -> Font:
	# Windowsの同じTTCにある別の書体を読み込まないよう、データ設定前に面を選ぶ。
	var path := OS.get_system_font_path("Yu Gothic UI")
	if not path.is_empty() and path.get_extension().to_lower() == "ttc":
		var data := FileAccess.get_file_as_bytes(path)
		if not data.is_empty():
			var first := FontFile.new()
			first.data = data
			for index in first.get_face_count():
				var face := first
				if index > 0:
					face = FontFile.new()
					face.set_face_index(0, index)
					face.data = data
				if face.get_font_name() == "Yu Gothic UI" and face.get_font_style_name() == "Regular":
					return face
	var fallback := SystemFont.new()
	fallback.font_names = PackedStringArray(["Yu Gothic UI", "Meiryo", "Noto Sans CJK JP", "sans-serif"])
	return fallback


# レイヤー編集の段名・帯名専用。通常のUIや作品の字幕の字幅は変えない。
static func layer_object() -> Font:
	if _layer == null:
		var base := regular()
		_layer = _pixel_face(base, 0.15 if _use_lcd(base) else 0.2)
	return _layer


# 目盛りの小さい数字は段名より細い補正を使う。
static func time_gauge() -> Font:
	var base := regular()
	if not base is FontFile:
		return base
	if _gauge == null:
		_gauge = _pixel_face(base, 0.1)
	return _gauge


static func _use_lcd(base: Font) -> bool:
	# レイヤー編集の専用書体だけを対象とし、LCD配列を無効にした環境では通常描画を保つ。
	return OS.get_name() == "Windows" and base.get_font_name() == "Yu Gothic UI" \
			and ProjectSettings.get_setting("gui/theme/lcd_subpixel_layout",0) != 0


static func _pixel_face(base: Font, weight: float) -> Font:
	if not base is FontFile:
		return base
	# TTCの面番号を引き継ぐ。FontVariationに任せると別の面に切り替わる。
	var face := FontFile.new()
	face.set_face_index(0, base.get_face_index(0))
	face.data = base.data
	if _use_lcd(base):
		face.antialiasing = TextServer.FONT_ANTIALIASING_LCD
	face.hinting = TextServer.HINTING_NORMAL
	face.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	face.set_embolden(0, weight)
	return face
