# 素材台帳の番号は作品に持ち込まない。帯の時間と画像パスだけで同じ絵を描ける形にする。
extends RefCounted

const Library := preload("res://scripts/library.gd")
const MAX_FRAMES := 16384


static func choices(root: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for world in Library.worlds(root):
		var clips: Variant = Library.load_world(world, root).get("anims", {})
		if not clips is Dictionary:
			continue
		var ids: Array = clips.keys()
		ids.sort()
		for id in ids:
			if clips[id] is Dictionary:
				var clip := snapshot(world, str(id), clips[id], root)
				if not clip.is_empty():
					result.append(clip)
	return result


# 連番の枚数はファイル列、一枚のシートの枚数は登録値から決まる。
static func snapshot(world: String, id: String, art: Dictionary, root: String) -> Dictionary:
	var base := root.path_join(world)
	var sequence: Variant = art.get("sequence", [])
	var count: Variant = sequence.size() if sequence is Array and not sequence.is_empty() else art.get("frames", 1)
	var files: Array = sequence if sequence is Array and not sequence.is_empty() else [art.get("image", "")]
	var name := String(art.get("name", id)).strip_edges()
	var result := {"world":world, "id":id, "name":id if name.is_empty() else name,
		"frames":count, "fps":art.get("fps", 12), "images":[],
		"durations_ms":art.get("durations_ms", []).duplicate() if art.get("durations_ms") is Array else [],
		"tags":art.get("tags", {}).duplicate(true) if art.get("tags") is Dictionary else {}}
	for file: Variant in files:
		if not file is String or file.is_empty():
			return {}
		result.images.append({"source":base.path_join(file).simplify_path()})
	if art.has("foot") and art.foot is Array:
		result.foot = art.foot.duplicate()
	return result if valid(result) else {}


static func valid(clip: Variant) -> bool:
	if not clip is Dictionary or not clip.get("id") is String or clip.id.is_empty() \
			or not clip.get("name") is String or clip.name.is_empty() or not clip.get("world") is String:
		return false
	var count: Variant = clip.get("frames")
	var fps: Variant = clip.get("fps")
	var images: Variant = clip.get("images")
	if not _num(count) or count != floorf(count) or count < 1 or count > MAX_FRAMES \
			or not _num(fps) or fps <= 0.0 or not images is Array \
			or (images.size() != 1 and images.size() != int(count)):
		return false
	for image in images:
		if not image is Dictionary or not image.get("source") is String \
				or image.source.get_extension().to_lower() != "png":
			return false
	var durations: Variant = clip.get("durations_ms", [])
	if not durations is Array or durations.size() > int(count) or not durations.all(func(ms: Variant) -> bool:
			return _num(ms) and ms >= 1.0 and ms <= 600000.0):
		return false
	var tags: Variant = clip.get("tags", {})
	if not tags is Dictionary:
		return false
	for id: Variant in tags:
		var span: Variant = tags[id]
		if not id is String or id.is_empty() or not span is Array or span.size() != 2:
			return false
		if not _num(span[0]) or not _num(span[1]) or span[0] != floorf(span[0]) or span[1] != floorf(span[1]) \
				or span[0] < 0 or span[1] < span[0] or span[1] >= count:
			return false
	if clip.has("foot"):
		var foot: Variant = clip.foot
		if not foot is Array or foot.size() != 2 or not _num(foot[0]) or not _num(foot[1]):
			return false
	return true


# 帯の設定欄では、すべてのコマを先に画像として展開しない。
static func png_header(source: String) -> bool:
	if source.get_extension().to_lower() != "png":
		return false
	var file := FileAccess.open(source, FileAccess.READ)
	return file != null and file.get_buffer(8) == PackedByteArray([137, 80, 78, 71, 13, 10, 26, 10])


# 書き出し・読込ではPNGの中身まで確かめる。
static func readable_png(source: String) -> bool:
	if not png_header(source):
		return false
	var image := Image.new()
	return image.load_png_from_buffer(FileAccess.get_file_as_bytes(source)) == OK and not image.is_empty()


static func _num(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))
