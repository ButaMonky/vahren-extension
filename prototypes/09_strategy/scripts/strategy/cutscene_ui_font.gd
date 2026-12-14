# 編集UIだけに使う。作品中の字幕の書体と分けて一度だけ取得する。
extends RefCounted

static var _regular: Font
static var _layer: Font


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
		if base is FontFile:
			# TTCの面番号を引き継ぐ。FontVariationに任せると別の面に切り替わる。
			var face := FontFile.new()
			face.set_face_index(0, base.get_face_index(0))
			face.data = base.data
			face.hinting = TextServer.HINTING_NORMAL
			face.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
			face.set_embolden(0, 0.2)
			_layer = face
		else:
			_layer = base
	return _layer
