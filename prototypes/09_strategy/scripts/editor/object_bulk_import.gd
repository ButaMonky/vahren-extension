# フォルダの PNG をまとめて物にする（一括取り込み）。画面を持たない計算の係（試験・道具からも呼べる）。
#   PNG 1枚 → 物 1つ。下のフォルダも探す（フォルダの名前を分類にする）。
#   同じ名前の .json があれば、その中身（定義の欄）を重ねる。制作の道具から foot・cells・transitions・
#   footprint_change_index などを渡せる。知らない欄もそのまま残す。
#   ID：.json の "id"、無ければファイル名（英数字・_・- だけのとき）、それ以外はフォルダからの位置で決まる obj_xxxxxxxx。
#   同じ PNG を取り込み直すと同じ ID になり、絵と .json に書いた欄だけを更新する（ほかの欄は残す）。
#   .json に foot が無い絵は、透明な余白を切り、足元の点を不透明な部分の下の真ん中にする。
#   占めるマス・置き位置・通れるか・高さは、.json に無ければ絵の大きさから見積もる（2×2 以上は通れない）。
# 絵は <素材ライブラリ>/<世界>/objects/<ID>.png に書き、library.json の "objects" へ入れる（絵は世界のフォルダからの相対パス）。
extends RefCounted

const TilesetRes := preload("res://scripts/tileset.gd")
const MAX_FILES := 20000
const CELL_W := 32.0


# 取り込む PNG を探す。[{"png": 絶対パス, "json": 同名 .json（無ければ ""）, "rel": フォルダからの位置, "folder": 下のフォルダ}]
static func scan(folder: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	_walk(folder.simplify_path(), "", out)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return String(a.rel) < String(b.rel))
	return out


static func _walk(base: String, sub: String, out: Array[Dictionary]) -> void:
	if out.size() >= MAX_FILES: return
	var dir_path := base if sub.is_empty() else base.path_join(sub)
	var d := DirAccess.open(dir_path)
	if d == null: return
	for f in d.get_files():
		if not f.to_lower().ends_with(".png"): continue
		var json := dir_path.path_join(f.get_basename() + ".json")
		out.append({"png": dir_path.path_join(f), "json": json if FileAccess.file_exists(json) else "",
			"rel": (sub.path_join(f) if not sub.is_empty() else f), "folder": sub})
		if out.size() >= MAX_FILES: return
	for sd in d.get_directories():
		if sd.begins_with("."): continue
		_walk(base, sd if sub.is_empty() else sub.path_join(sd), out)


static func id_for(entry: Dictionary, extra: Dictionary) -> String:
	var given: Variant = extra.get("id")
	if given is String and _plain_id(given): return given
	var stem := String(entry.rel).get_file().get_basename()
	if _plain_id(stem): return stem.to_lower()
	return "obj_" + String(entry.rel).md5_text().left(8)


static func _plain_id(s: String) -> bool:
	if s.is_empty() or s.length() > 64: return false
	for ch in s:
		if not ((ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9") or ch == "_" or ch == "-"):
			return false
	return true


# 取り込みの計画。objects：取り込む先の世界の今の "objects"。
# 戻り値：[{"id", "action": "new"/"update"/"skip", "reason", "def", "image": Image, "notes": [見積もった欄]}]
static func plan(entries: Array[Dictionary], objects: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen := {}
	for e in entries:
		var extra := {}
		if not String(e.json).is_empty():
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(e.json))
			if not parsed is Dictionary:
				out.append({"id": String(e.rel), "action": "skip", "reason": "同じ名前の .json を読めません：" + String(e.json).get_file()})
				continue
			extra = parsed
		var id := id_for(e, extra)
		if seen.has(id):
			out.append({"id": id, "action": "skip", "reason": "ID が「%s」と重なります" % seen[id]})
			continue
		seen[id] = e.rel
		var img := Image.load_from_file(e.png)
		if img == null or img.is_empty():
			out.append({"id": id, "action": "skip", "reason": "画像を読めません：" + String(e.rel)})
			continue
		img.convert(Image.FORMAT_RGBA8)
		var used := img.get_used_rect()
		if not used.has_area():
			out.append({"id": id, "action": "skip", "reason": "全部透明な画像です：" + String(e.rel)})
			continue
		var notes: Array = []
		var trimmed := img
		if not extra.has("foot") and extra.get("trim", true) != false and used.size != img.get_size():
			trimmed = img.get_region(used)
		var def: Dictionary = (objects.get(id, {}) as Dictionary).duplicate(true)
		var fresh := def.is_empty()
		for k: String in extra:
			if k in ["id", "trim"] or k.begins_with("_"): continue
			def[k] = extra[k]
		def.erase("atlas")
		def.erase("block")
		def["image"] = "objects/%s.png" % id
		if not def.has("name"): def["name"] = String(e.rel).get_file().get_basename()
		if not def.has("category"): def["category"] = String(e.folder) if not String(e.folder).is_empty() else "取り込み"
		var w := trimmed.get_width()
		var h := trimmed.get_height()
		if not def.has("foot"):
			def["foot"] = [w / 2, h - 1]
			notes.append("足元の点")
		if fresh and not extra.has("cells"):
			var n := clampi(roundi(w / CELL_W), 1, 8)
			var cells: Array = []
			for y in n:
				for x in n: cells.append([x, y])
			def["cells"] = cells
			notes.append("占めるマス %d×%d" % [n, n])
			if not extra.has("anchor") and n > 1:
				def["anchor"] = [n * 0.5, n * 0.5]
			if not extra.has("passable"):
				def["passable"] = n < 2
			if not extra.has("height") and n >= 2:
				def["height"] = clampi(roundi((h - n * 16.0) / 2.0), 0, 120)
				notes.append("高さ")
		out.append({"id": id, "action": "new" if fresh else "update", "reason": "", "def": def, "image": trimmed, "notes": notes, "rel": e.rel})
	return out


# 計画を世界へ書く。write_text は (パス, 文字列) -> bool（エディターの保存の係。無ければ直接書く）。
# 戻り値：{"added", "updated", "skipped", "errors": [文], "ids": [取り込んだ ID]}
static func apply(planned: Array[Dictionary], root: String, world: String, write_text := Callable()) -> Dictionary:
	var result := {"added": 0, "updated": 0, "skipped": 0, "errors": [], "ids": []}
	var folder := root.path_join(world)
	if DirAccess.make_dir_recursive_absolute(folder.path_join("objects")) != OK:
		result.errors.append("保存先を作れません：" + folder)
		return result
	var path := folder.path_join("library.json")
	var lib := {}
	if FileAccess.file_exists(path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not parsed is Dictionary or not (parsed as Dictionary).get("objects", {}) is Dictionary:
			result.errors.append("素材台帳を読めません：" + path)
			return result
		lib = parsed
	else:
		lib = {"format": "vahren-library", "version": 1, "world": world, "objects": {}}
	if not lib.has("objects"): lib.objects = {}
	for p in planned:
		if p.action == "skip":
			result.skipped += 1
			continue
		var dest := folder.path_join("objects").path_join(String(p.id) + ".png")
		if (p.image as Image).save_png(dest) != OK:
			result.errors.append("画像を書けません：" + dest)
			continue
		lib.objects[p.id] = p.def
		result.ids.append(p.id)
		if p.action == "new": result.added += 1
		else: result.updated += 1
	if result.ids.is_empty(): return result
	var text := JSON.stringify(lib, "\t", false) + "\n"
	var ok: bool = write_text.call(path, text) if write_text.is_valid() else _write(path, text)
	if not ok: result.errors.append("素材台帳を書けません：" + path)
	return result


static func _write(path: String, text: String) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null: return false
	f.store_string(text)
	return true
