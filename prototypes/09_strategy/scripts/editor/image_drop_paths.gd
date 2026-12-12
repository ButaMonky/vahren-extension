# ドロップしたファイルとフォルダを取り込み順に並べる。
extends RefCounted


# フォルダは自然順にたどり、指定した拡張子のファイルを重複なく返す。既定値は PNG。
static func collect(paths: PackedStringArray, extensions := ["png"]) -> PackedStringArray:
	var images := PackedStringArray()
	var seen := {}
	for path in paths:
		var absolute := ProjectSettings.globalize_path(path).replace("\\", "/").simplify_path()
		_append(absolute, images, seen, extensions)
	return images


static func _append(path: String, images: PackedStringArray, seen: Dictionary, extensions: Array) -> void:
	if path.is_empty():
		return
	var key := path.to_lower() if OS.get_name() == "Windows" else path
	if seen.has(key):
		return
	seen[key] = true
	var folder := DirAccess.open(path)
	if folder != null:
		var children := folder.get_files()
		children.append_array(folder.get_directories())
		var ordered := Array(children)
		ordered.sort_custom(_earlier)
		for child: String in ordered:
			if not folder.is_link(child):
				_append(path.path_join(child), images, seen, extensions)
	elif path.get_extension().to_lower() in extensions and FileAccess.file_exists(path):
		images.append(path)


# 「絵2」は「絵10」より先。大文字・小文字だけが違う同名も順番を固定する。
static func _earlier(left: String, right: String) -> bool:
	var comparison := left.naturalnocasecmp_to(right)
	return left < right if comparison == 0 else comparison < 0
