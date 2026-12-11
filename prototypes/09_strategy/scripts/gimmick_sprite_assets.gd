# 地図のコマ送り素材を、必要なシートと足元の情報だけで持ち運ぶ。
# アニメのIDは台本に残す。同梱の参照は地図の隣にあるPNGだけを開く。
extends RefCounted

const Paths := preload("res://scripts/battle_cutscene.gd")
const Library := preload("res://scripts/library.gd")
const FIELD := "sprite_asset"
const ORIGIN := "_sprite_origin"


# 同梱物は登録一覧より優先する。
static func has_reference(track: Dictionary) -> bool:
	return track.get("type") == "sprite" and track.has(FIELD)


# JSON自体が指定した読み込みの起点は信頼せず、呼び出し元が開いた地図を使う。
static func attach_origin(map: Dictionary, map_path: String) -> void:
	for use: Dictionary in _uses(map):
		var track: Dictionary = use.track
		track.erase(ORIGIN)
		if has_reference(track):
			track[ORIGIN] = map_path


# 台本で実際に使っている同梱素材があるかを調べる。
static func has_references(map: Dictionary) -> bool:
	for use: Dictionary in _uses(map):
		if has_reference(use.track):
			return true
	return false


# 同じシートは一つの下見・戦闘内で使い回す。同じIDの別ファイルとは区別する。
static func read_sheet(track: Dictionary, cache: Dictionary, map_path := "") -> Dictionary:
	var ref: Variant = track.get(FIELD)
	if not ref is Dictionary or not ref.get("sheet") is String or not ref.get("id") is String or ref.id != track.get("anim"):
		return {"error": "format"}
	var origin := map_path if not map_path.is_empty() else String(track.get(ORIGIN, ""))
	var path := Paths.adjacent_asset_path(origin, ref.sheet)
	if path.is_empty() or path.get_extension().to_lower() != "png":
		return {"error": "path"}
	var count: Variant = ref.get("frames")
	var foot: Variant = ref.get("foot")
	if not _finite(count) or count != floorf(count) or count < 1 or count > 16384 \
			or not foot is Array or foot.size() != 2 or not _finite(foot[0]) or not _finite(foot[1]):
		return {"error": "format", "path": path}
	if not cache.has(path):
		if Paths.adjacent_asset_path(origin, ref.sheet, true).is_empty():
			return {"error": "path"}
		var image := Image.new()
		var bytes := FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()
		cache[path] = image if not bytes.is_empty() and image.load_png_from_buffer(bytes) == OK else null
	var image: Image = cache[path]
	if image == null or image.is_empty() or image.get_width() % int(count) != 0:
		return {"error": "missing", "path": path}
	return {"image": image, "frames": int(count), "foot": Vector2(float(foot[0]), float(foot[1])), "path": path}


# 案内には地図・イベント・トラック・素材IDを残し、欠落と危険な形式を区別する。
static func issues(map: Dictionary, map_path := "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var cache := {}
	for use: Dictionary in _uses(map):
		if not has_reference(use.track):
			continue
		var art := read_sheet(use.track, cache, map_path)
		if not art.has("error"):
			continue
		var unsafe: bool = art.error != "missing"
		var ref: Variant = use.track[FIELD]
		var source := String(ref.get("sheet", "")) if ref is Dictionary else ""
		var display_path := map_path if not map_path.is_empty() else String(use.track.get(ORIGIN, ""))
		var issue := {"event": use.event, "track": use.index, "path": art.get("path", source),
			"unsafe": unsafe, "message": _label(map, display_path, use) +
				("の同梱画像の指定が正しくありません。" if unsafe else "の同梱画像を開けません。")}
		if not unsafe:
			issue.merge({"sheet_field": ["gimmick_scripts", use.script, "tracks", use.index, FIELD, "sheet"],
				"sheet_path": source, "sheet_frames": int(ref.frames)})
			issue.message += "［台本ID %s］" % use.script
		out.append(issue)
	return out


# 地図を書き換える準備と、書くべき画像を集める。失敗なら地図・出力先を変えない。
# 作業用保存では既に同梱された素材だけを移す。欠落した参照も検査のために残す。
static func plan_map(map: Dictionary, map_path: String, register_local: bool, allow_missing := false) -> Dictionary:
	var sheets := {}
	var embedded: Variant = map.get("gimmick_scripts", {})
	var stored: Dictionary = embedded.duplicate(true) if embedded is Dictionary else {}
	var local := {}
	var cache := {}
	var packed := {}
	var changed := false
	for use: Dictionary in _uses(map, register_local):
		var track: Dictionary = use.track.duplicate(true)
		var id := String(track.get("anim", ""))
		var art := {}
		if has_reference(track):
			art = read_sheet(track, cache, map_path)
			if art.has("error") and not allow_missing:
				return {"problem": _label(map, map_path, use) + "の同梱画像を開けません。", "sheets": {}}
		elif register_local and not id.is_empty():
			if not local.has(id):
				local[id] = Library.load_anim(id, Library.ROOT, true)
			var definition: Dictionary = local[id]
			if not definition.is_empty() and not (id in Library.STOCK_ANIMS and definition.world == "共通"):
				var image: Image = definition._img
				var count := int(definition.get("frames", 1))
				var foot: Variant = definition.get("foot", [float(image.get_width()) / float(count) * 0.5, image.get_height() - 2])
				if image.get_width() % count != 0 or not foot is Array or foot.size() != 2 \
						or not _finite(foot[0]) or not _finite(foot[1]):
					return {"problem": _label(map, map_path, use) + "のコマ数と足元を確認してください。", "sheets": {}}
				art = {"image": image, "frames": count, "foot": Vector2(float(foot[0]), float(foot[1])), "path": ""}
		if art.has("image"):
			var key: String = "library:" + id if art.path.is_empty() else art.path
			if not packed.has(key):
				var bytes: PackedByteArray = FileAccess.get_file_as_bytes(art.path) if not art.path.is_empty() else art.image.save_png_to_buffer()
				if bytes.is_empty():
					return {"problem": _label(map, map_path, use) + "の画像を用意できません。", "sheets": {}}
				var hash := HashingContext.new()
				hash.start(HashingContext.HASH_SHA256)
				hash.update(bytes)
				var filename := "gimmick-sprite-" + hash.finish().hex_encode() + ".png"
				packed[key] = filename
				sheets[filename] = bytes
			var file: String = packed[key]
			track[FIELD] = {"id": id, "sheet": "./" + file, "frames": art.frames, "foot": [art.foot.x, art.foot.y]}
		track.erase(ORIGIN)
		if art.has("image") or track != use.track:
			if not stored.has(use.script):
				stored[use.script] = use.definition.duplicate(true)
			stored[use.script].tracks[use.index] = track
			changed = true
	if changed:
		map.gimmick_scripts = stored
	return {"problem": "", "sheets": sheets, "changed": changed}


# 同じ名前の既存ファイルは内容も同じ場合だけ再利用し、元の画像は上書きしない。
static func write_sheets(sheets: Dictionary, map_path: String) -> String:
	for file: String in sheets:
		var target := Paths.adjacent_asset_path(map_path, "./" + file, true)
		if target.is_empty() or DirAccess.dir_exists_absolute(target):
			return "同梱画像を置けません。" + file
		var bytes: PackedByteArray = sheets[file]
		if FileAccess.file_exists(target):
			if FileAccess.get_file_as_bytes(target) == bytes:
				continue
			return "同じ名前の別の画像があるため書き出せません。" + file
		var temporary := target + "." + Crypto.new().generate_random_bytes(8).hex_encode() + ".tmp"
		var output := FileAccess.open(temporary, FileAccess.WRITE)
		if output == null:
			return "同梱画像を保存できません。" + file
		output.store_buffer(bytes)
		output.flush()
		var result := output.get_error()
		output.close()
		if result != OK or DirAccess.rename_absolute(temporary, target) != OK:
			DirAccess.remove_absolute(temporary)
			return "同梱画像を保存できません。" + file
	return ""


# 地図で有効な台本の、コマ送りトラックと使用箇所を列挙する。
static func _uses(map: Dictionary, read_shared := false) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var paths: Variant = map.get("gimmicks", [])
	var embedded: Variant = map.get("gimmick_scripts", {})
	if not paths is Array:
		return found
	var seen := {}
	for key: Variant in paths:
		if not key is String or seen.has(key):
			continue
		seen[key] = true
		var definition: Variant = embedded.get(key) if embedded is Dictionary else null
		if definition == null and read_shared and key == key.simplify_path() and not key.is_absolute_path() \
				and not key.begins_with(".") and not key.contains("\\"):
			var path := "res://data/".path_join(key)
			if FileAccess.file_exists(path):
				definition = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not definition is Dictionary or not definition.get("tracks") is Array:
			continue
		for index: int in definition.tracks.size():
			var track: Variant = definition.tracks[index]
			if track is Dictionary and track.get("type") == "sprite":
				found.append({"script": key, "event": String(definition.get("name", key)), "index": index,
					"definition": definition, "track": track})
	return found


# 破損したJSONでも数値の変換で止まらないようにする。
static func _finite(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value)


static func _label(map: Dictionary, map_path: String, use: Dictionary) -> String:
	var file := map_path.get_file()
	var title := String(map.get("name", ""))
	if title.is_empty():
		title = file if not file.is_empty() else "編集中の地図"
	elif not file.is_empty() and title != file:
		title += "（" + file + "）"
	return "地図「%s」／ギミック「%s」／トラック%d「%s」" % [title, use.event, use.index + 1, use.track.get("anim", "")]
