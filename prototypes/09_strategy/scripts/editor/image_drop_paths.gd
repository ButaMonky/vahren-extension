# ドロップしたファイルとフォルダを取り込み順に並べる。
extends RefCounted


# フォルダは名前の自然順で中をたどり、同じ PNG が複数指定されても一度だけ返す。
static func collect(paths: PackedStringArray) -> PackedStringArray:
	var images := PackedStringArray()
	var seen := {}
	for path in paths:
		var absolute := ProjectSettings.globalize_path(path).replace("\\", "/").simplify_path()
		_append(absolute, images, seen)
	return images


static func _append(path: String, images: PackedStringArray, seen: Dictionary) -> void:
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
				_append(path.path_join(child), images, seen)
	elif path.get_extension().to_lower() == "png" and FileAccess.file_exists(path):
		images.append(path)


# 「絵2」は「絵10」より先。大文字・小文字だけが違う同名も順番を固定する。
static func _earlier(left: String, right: String) -> bool:
	var comparison := left.naturalnocasecmp_to(right)
	return left < right if comparison == 0 else comparison < 0
