# 地図に置いた物のコマ素材・物の定義を、地図ごとに読み書きする。
# 画像はギミックと同じ安全な場所に置き、共有の素材台帳へは書き込まない。
extends RefCounted

const Library := preload("res://scripts/library.gd")
const Sheets := preload("res://scripts/gimmick_sprite_assets.gd")
const Paths := preload("res://scripts/battle_cutscene.gd")
const ObjectStates := preload("res://scripts/object_states.gd")
const FIELD := "object_loop_assets"
const ORIGIN := "_object_loop_origin"


static func has_references(map: Dictionary) -> bool:
	return map.has(FIELD)


# ファイル名は読んだ側が指定する。JSON内に書かれた起点は使わない。
static func attach_origin(map: Dictionary, path: String) -> void:
	map.erase(ORIGIN)
	if has_references(map):
		map[ORIGIN] = path


# 先に同梱の登録だけを読む。画像が欠けた素材のIDも控え、別の同名素材にすり替えない。
static func read_map(map: Dictionary, path := "") -> Dictionary:
	var result := {"definitions": {}, "clips": {}, "issues": []}
	if not has_references(map): return result
	var bundle: Variant = map.get(FIELD)
	if not _bundle_valid(bundle):
		_issue(result, map, "", "", true, "同梱した物とコマの一覧を読めません。")
		return result
	var origin := path if not path.is_empty() else String(map.get(ORIGIN, ""))
	var cache := {}
	var wanted := _placed(map)
	_include_transitions(wanted, bundle.objects, {})
	for id: String in wanted:
		if not bundle.objects.has(id): continue
		var row: Variant = bundle.objects[id]
		if not row is Dictionary or not row.get("definition") is Dictionary:
			_issue(result, map, id, "", true, "物の定義の形式が正しくありません。")
			continue
		var definition := _definition_data(row.definition)
		if not _definition_valid(definition):
			_issue(result, map, id, "", true, "足元や物の定義の形式が正しくありません。")
			continue
		for clip_id: String in ObjectStates.anim_ids(definition):   # ふだん・状態・向きの動き
			if result.clips.has(clip_id): continue
			result.clips[clip_id] = {}
			var ref: Variant = bundle.clips.get(clip_id)
			if not ref is Dictionary or not _clip_valid(ref, clip_id):
				_issue(result, map, id, clip_id, true, "コマ数・時間・区間の指定が正しくありません。")
			else:
				var art := Sheets.read_sheet({"anim": clip_id, Sheets.FIELD: ref}, cache, origin)
				if art.has("error"):
					_issue(result, map, id, clip_id, art.error != "missing",
						"同梱したコマ画像を開けません。" if art.error == "missing" else "同梱したコマ画像の場所が正しくありません。",
						["clips", clip_id, "sheet"], ref.get("sheet"), int(ref.frames))
				else:
					var clip: Dictionary = ref.duplicate(true)
					clip._img = art.image
					result.clips[clip_id] = clip
		if row.has("image"):
			var picture := _read_image(row.image, origin, cache)
			if picture.has("image"): definition._img = picture.image
			else:
				_issue(result, map, id, "", picture.unsafe, "同梱した静止画像を開けません。",
					["objects", id, "image"], row.image)
		var links: Variant = row.get("links", {})
		if not links is Dictionary:
			_issue(result, map, id, "", true, "接続絵の形式が正しくありません。")
		else:
			var linked := {}
			for k: Variant in links:
				if not k is String or not k.is_valid_int() or int(k) < 0 or int(k) > 15:
					_issue(result, map, id, "", true, "接続絵の向きの指定が正しくありません。")
					continue
				var picture := _read_image(links[k], origin, cache)
				if picture.has("image"): linked[int(k)] = picture.image
				else:
					_issue(result, map, id, "", picture.unsafe, "同梱した接続絵（向き %s）を開けません。" % k,
						["objects", id, "links", k], links[k])
			if not linked.is_empty(): definition._link_img = linked
		result.definitions[id] = definition
	return result


# 作業保存と自動保存では、開いた地図が持っていた画像を新しい保存先にも置く。
static func preserve_existing(map: Dictionary, path: String) -> String:
	var plan := plan_map(map, "", {}, Library.ROOT, false, true)
	return plan.problem if not plan.problem.is_empty() else Sheets.write_sheets(plan.sheets, path)


# 既存の同梱を先に使い、今回の書き出しで必要な素材だけを横一列PNGへまとめる。
# 元の地図を更新するのは、すべての画像と定義を確認できてから。
static func plan_map(map: Dictionary, path: String, definitions: Dictionary = {},
		library_root := Library.ROOT, include_new := true, allow_missing := false) -> Dictionary:
	var incoming := read_map(map, path)
	for issue: Dictionary in incoming.issues:
		if issue.unsafe or not allow_missing:
			return {"problem": issue.message, "sheets": {}, "changed": false}
	var should_preserve_missing: bool = not incoming.issues.is_empty()
	var source_defs: Dictionary = definitions.duplicate()
	source_defs.merge(incoming.definitions, true)
	var clips: Dictionary = incoming.clips.duplicate()
	var ids: Array[String] = []
	for id: String in _placed(map):
		if incoming.definitions.has(id):
			ids.append(id)
			continue
		if not include_new: continue
		var def: Dictionary = source_defs.get(id, {})
		for clip_id: String in ObjectStates.anim_ids(def):
			var clip := _catalog_clip(clips, clip_id, library_root)
			if clip.is_empty():
				return _plan_error(map, id, clip_id, "素材台帳でコマ画像を確認してください。")
			if not _stock_reference(def, clip_id, clip):
				ids.append(id)
				break
	_include_transitions(ids, {}, source_defs)

	var next := {"version": 1, "objects": {}, "clips": {}}
	var sheets := {}
	if should_preserve_missing:
		# 作業ファイルは、修理するための参照も手元に残す。
		next = map[FIELD].duplicate(true)
	for id: String in ids:
		var def: Dictionary = source_defs.get(id, {})
		if def.is_empty(): continue
		for clip_id: String in ObjectStates.anim_ids(def):
			if next.clips.has(clip_id): continue
			var clip := _catalog_clip(clips, clip_id, library_root)
			if clip.is_empty():
				return _plan_error(map, id, clip_id, "素材台帳でコマ画像を確認してください。")
			var stored := _encode_clip(clip, clip_id, sheets)
			if stored.is_empty():
				return _plan_error(map, id, clip_id, "コマ数・時間・区間または画像の形式を確認してください。")
			next.clips[clip_id] = stored
		var row := {"definition": _definition_data(def)}
		if not _definition_valid(row.definition):
			return _plan_error(map, id, "", "物の定義を確認してください。")
		var picture: Image = def.get("_img")
		if picture == null and not incoming.definitions.has(id) and not def.has("block") and def.has("image"):
			picture = _read_loose_image(String(def.image))
		if picture != null:
			var file := _add_png(picture, sheets)
			if file.is_empty(): return _plan_error(map, id, "", "静止画像を用意できません。")
			row.image = file
		elif not def.has("block") and not should_preserve_missing:
			return _plan_error(map, id, "", "静止画像を開けません。")
		if def.has("_link_img"):
			var faces := {}
			for face: int in def._link_img:
				var file := _add_png(def._link_img[face], sheets)
				if file.is_empty(): return _plan_error(map, id, "", "接続絵を用意できません。")
				faces[str(face)] = file
			row.links = faces
		if should_preserve_missing and next.objects.has(id):
			if row.has("links") and next.objects[id].get("links") is Dictionary:
				var links: Dictionary = next.objects[id].links
				links.merge(row.links, true)
				row.links = links
			next.objects[id].merge(row, true)
		else:
			next.objects[id] = row
	# 既に同梱したコマを作業ファイルと同じ場所から別名で保存する場合も、画像まで添える。
	if should_preserve_missing:
		for id: String in next.clips:
			if not incoming.clips.get(id, {}).is_empty():
				var row: Dictionary = _encode_clip(incoming.clips[id], id, sheets)
				if not row.is_empty(): next.clips[id] = row

	var changed: bool = map.has(FIELD) or not next.objects.is_empty()
	if next.objects.is_empty(): map.erase(FIELD)
	else: map[FIELD] = next
	map.erase(ORIGIN)
	return {"problem": "", "sheets": sheets, "changed": changed}


static func _catalog_clip(clips: Dictionary, id: String, root: String) -> Dictionary:
	if not clips.has(id): clips[id] = Library.load_anim(id, root, true)
	return clips[id]


static func _stock_reference(def: Dictionary, id: String, clip: Dictionary) -> bool:
	return (def.get("world") == "共通" and clip.get("world") == "共通" and id in Library.STOCK_ANIMS
		and not clip.has("durations_ms") and not clip.has("tags") and not def.has("anim_tag"))


static func _placed(map: Dictionary) -> Array[String]:
	var ids: Array[String] = []
	var used := {}
	var rows: Variant = map.get("objects")
	if rows is Array:
		for ob: Variant in rows:
			if ob is Dictionary and ob.get("id") is String and not used.has(ob.id):
				used[ob.id] = true
				ids.append(ob.id)
	return ids


# 破壊・状態変化の参照をたどる。同じ定義や循環は一度だけ。
static func _include_transitions(ids: Array[String], bundled: Dictionary, local: Dictionary) -> void:
	var seen := {}
	for id: String in ids: seen[id] = true
	var index := 0
	while index < ids.size():
		var id := ids[index]
		index += 1
		var row: Variant = bundled.get(id)
		var def: Variant = row.get("definition", {}) if row is Dictionary else local.get(id, {})
		var refs: Variant = def.get("transitions", {}) if def is Dictionary else {}
		if not refs is Dictionary: continue
		for target: Variant in refs.values():
			if target is String and (bundled.has(target) or local.has(target)) and not seen.has(target):
				seen[target] = true
				ids.append(target)


static func _bundle_valid(value: Variant) -> bool:
	return (value is Dictionary and value.get("version") == 1 and value.get("clips") is Dictionary
		and value.get("objects") is Dictionary)


static func _definition_data(source: Dictionary) -> Dictionary:
	var data := {}
	for key: Variant in source:
		if key is String and not key.begins_with("_") and key not in ["image", "atlas", "links"]:
			data[key] = source[key]
	return data.duplicate(true)


static func _definition_valid(def: Dictionary) -> bool:
	if not def.get("anim", "") is String or not def.get("anim_tag", "") is String:
		return false
	var cells: Variant = def.get("cells", [[0, 0]])
	if not cells is Array or cells.is_empty() or cells.size() > 4096: return false
	for cell in cells:
		if not _pair(cell): return false
	return (_pair(def.get("foot", [0, 0])) and _pair(def.get("anchor", [0.5, 0.5]))
		and def.get("block", {}) is Dictionary and def.get("broken", {}) is Dictionary
		and def.get("transitions", {}) is Dictionary)


static func _finite(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value)


static func _pair(value: Variant) -> bool:
	return value is Array and value.size() == 2 and _finite(value[0]) and _finite(value[1])


static func _clip_valid(ref: Dictionary, id: String) -> bool:
	var fps: Variant = ref.get("fps", 12)
	var count: Variant = ref.get("frames")
	var times: Variant = ref.get("durations_ms", [])
	var tags: Variant = ref.get("tags", {})
	if ref.get("id") != id or not _finite(count) or count != floorf(count) or count < 1 or count > 16384 			or not _finite(fps) or fps <= 0 or not times is Array or times.size() > count or not tags is Dictionary:
		return false
	for ms: Variant in times:
		if not _finite(ms) or ms <= 0: return false
	for key: Variant in tags:
		var interval: Variant = tags[key]
		if not key is String or not _pair(interval) or interval[0] != floorf(interval[0]) 				or interval[1] != floorf(interval[1]) or interval[0] < 0 or interval[1] < interval[0] or interval[1] >= count:
			return false
	return true


static func _encode_clip(clip: Dictionary, id: String, sheets: Dictionary) -> Dictionary:
	var image: Image = clip.get("_img")
	var count: int = int(clip.get("frames", 1))
	if image == null or count < 1 or image.get_width() % count != 0: return {}
	var foot: Variant = clip.get("foot", [float(image.get_width()) / count * 0.5, image.get_height() - 1])
	var ref := {"id":id, "frames":count, "foot":foot, "fps":clip.get("fps",12)}
	for key in ["durations_ms", "tags"]:
		if clip.has(key): ref[key] = clip[key]
	if not _pair(foot) or not _clip_valid(ref, id): return {}
	ref.sheet = _add_png(image, sheets)
	return {} if ref.sheet.is_empty() else ref


static func _add_png(image: Image, sheets: Dictionary) -> String:
	var bytes := image.save_png_to_buffer()
	if bytes.is_empty(): return ""
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	var filename := "object-loop-" + hash.finish().hex_encode() + ".png"
	sheets[filename] = bytes
	return "./" + filename


static func _read_image(value: Variant, origin: String, cache: Dictionary) -> Dictionary:
	var path := Paths.adjacent_asset_path(origin, value, true) if value is String else ""
	if path.is_empty() or path.get_extension().to_lower() != "png":
		return {"unsafe": true}
	if not cache.has(path): cache[path] = _read_loose_image(path)
	var picture: Image = cache[path]
	return {"image": picture} if picture != null else {"unsafe": false}


static func _read_loose_image(path: String) -> Image:
	if not FileAccess.file_exists(path): return null
	var image := Image.new()
	if image.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) != OK or image.is_empty(): return null
	image.convert(Image.FORMAT_RGBA8)
	return image


static func _issue(result: Dictionary, map: Dictionary, id: String, clip: String, unsafe: bool, note: String,
		field: Array = [], source: Variant = "", frames := 1) -> void:
	var issue := {"id": id, "clip": clip, "unsafe": unsafe, "message": _message(map, id, clip, note)}
	# 静止画、共有のコマ、向き別の接続絵はそれぞれ別の保存欄を指す。
	if not unsafe and not field.is_empty() and source is String:
		issue.merge({"sheet_field": [FIELD] + field, "sheet_path": source, "sheet_frames": frames})
	result.issues.append(issue)


static func _plan_error(map: Dictionary, id: String, clip: String, note: String) -> Dictionary:
	return {"problem": _message(map, id, clip, note), "sheets": {}, "changed": false}


static func _message(map: Dictionary, id: String, clip: String, note: String) -> String:
	var labels := ["地図「%s」" % map.get("name", "編集中の地図")]
	if not id.is_empty(): labels.append("物「%s」" % id)
	if not clip.is_empty(): labels.append("コマ素材「%s」" % clip)
	return "／".join(labels) + "　" + note