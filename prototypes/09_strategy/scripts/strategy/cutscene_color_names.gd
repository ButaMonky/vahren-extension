# 台詞・テキストの本文の <#名前> で使う「色の名前の表」。
# 表はゲームのデータ（data/strategy/color_names.json）に置き、遊ぶ画面と編集画面が同じ表を読む。
# 編集画面のパレットで色にプリセット名を付けると、この表にも同じ名前と色を書き込む。
extends RefCounted

const FILE := "res://data/strategy/color_names.json"
const VERSION := 1
# 名前に使えない文字。制御文字の区切り（> と ,）や、色コードの印（#）と紛れるため。
const FORBIDDEN := ["<", ">", ",", "#", " ", "　", "\t", "\n", "\r"]
const MAX_NAME_LENGTH := 32

static var path := FILE
# 表が変わるたびに増える。本文の読み方の作り置き（cutscene_message.gd）を捨てる合図に使う。
static var revision := 0
static var _table: Dictionary = {}
static var _loaded := false


# 読む表のファイルを切り替える（試験や別の作品用）。次に使うときに読み直す。
static func use_file(file: String) -> void:
	path = file
	_loaded = false
	_table = {}
	revision += 1


# 名前→色（Color）の表。初めて使うときにファイルから読む。
static func table() -> Dictionary:
	if not _loaded:
		_loaded = true
		_table = read_file(path)
	return _table


# 名前の色。表に無い名前は null。名前は大文字と小文字を区別する。
static func lookup(name: String) -> Variant:
	return table().get(name)


# 色の名前として使える文字だけか。
static func valid_name(name: String) -> bool:
	if name.is_empty() or name.length() > MAX_NAME_LENGTH:
		return false
	for mark: String in FORBIDDEN:
		if name.contains(mark):
			return false
	return true


# ファイルを読み、正しい行だけを表にする。ファイルが無い・壊れているときは空の表。
static func read_file(file: String) -> Dictionary:
	var result := {}
	if not FileAccess.file_exists(file):
		return result
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
	if not parsed is Dictionary or not parsed.get("colors") is Dictionary:
		return result
	for name: Variant in parsed.colors:
		var code: Variant = parsed.colors[name]
		if name is String and valid_name(name) and code is String and hex_color(String(code).trim_prefix("#")) != null:
			result[name] = hex_color(String(code).trim_prefix("#"))
	return result


# 6桁の16進数（RRGGBB）を色にする。読めなければ null。
static func hex_color(code: String) -> Variant:
	if code.length() != 6:
		return null
	for letter in code:
		if not "0123456789abcdefABCDEF".contains(letter):
			return null
	return Color.html("#" + code)


# 名前と色を表に足す（同じ名前は上書き）。編集画面のパレットから呼ぶ。
static func store(name: String, color: Color) -> Error:
	if not valid_name(name):
		return ERR_INVALID_PARAMETER
	var next := table().duplicate()
	next[name] = Color(color, 1.0)
	var result := write_file(path, next)
	if result == OK:
		_table = next
		revision += 1
	return result


# 表をファイルに書く。名前の順に並べ、差分が読みやすいようにする。
static func write_file(file: String, colors: Dictionary) -> Error:
	var names := colors.keys()
	names.sort()
	var lines := PackedStringArray()
	for name: String in names:
		lines.append("\t\t%s: %s" % [JSON.stringify(name), JSON.stringify("#" + Color(colors[name]).to_html(false))])
	var body := "{\n\t\"version\": %d,\n\t\"colors\": {\n%s\n\t}\n}\n" % [VERSION, ",\n".join(lines)]
	if lines.is_empty():
		body = "{\n\t\"version\": %d,\n\t\"colors\": {}\n}\n" % VERSION
	var destination := ProjectSettings.globalize_path(file)
	var temporary := "%s.%d.tmp" % [destination, Time.get_ticks_usec()]
	var handle := FileAccess.open(temporary, FileAccess.WRITE)
	if handle == null:
		return FileAccess.get_open_error()
	handle.store_string(body)
	handle.flush()
	var result := handle.get_error()
	handle.close()
	if result == OK:
		result = DirAccess.rename_absolute(temporary, destination)
	if result != OK:
		DirAccess.remove_absolute(temporary)
	return result
