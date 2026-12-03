# 素材ライブラリの地形タイルを足す・変える・消す（エディターの「素材」道具の「地形タイル」から使う）。
#   library/<世界>/tiles/<id>.png に絵を、library.json の "tiles" に性質を書く。
#   どれも、だめなときは理由の文字列を返して何も変えない（うまくいけば ""）。
extends RefCounted

const Library := preload("res://scripts/library.gd")
const TileSheet := preload("res://scripts/tile_sheet.gd")
const ID_RULE := "^[a-z][a-z0-9_]*$"
const FIELDS := ["name", "liquid", "fall", "above", "terrains"]


static func dir_of(world: String, root := Library.ROOT) -> String:
	return root.path_join(world)


static func load_lib(world: String, root := Library.ROOT) -> Dictionary:
	var lib := Library.load_world(world,root) if FileAccess.file_exists(dir_of(world,root).path_join("library.json")) else {}
	if lib.is_empty():
		lib = {"format": "vahren-library", "version": 1, "world": world, "objects": {}, "anims": {}, "sounds": {}}
	if not lib.get("tiles") is Dictionary:
		lib["tiles"] = {}
	return lib


static func tiles_of(world: String) -> Dictionary:
	return load_lib(world)["tiles"]


# 絵を足す（同じ id があれば絵と性質を置き換える）。絵は check に通ったものだけ
static func add_image(world: String, id: String, img: Image, props: Dictionary = {}, root := Library.ROOT) -> String:
	var re := RegEx.create_from_string(ID_RULE)
	if re.search(id) == null:
		return "名前は英小文字で始め、英小文字・数字・_ だけにしてください"
	var problems := TileSheet.check(img)
	if not problems.is_empty():
		return "取り込めません：" + "／".join(PackedStringArray(problems))
	var dir := ProjectSettings.globalize_path(dir_of(world,root))
	if FileAccess.file_exists(dir.path_join("library.json")):
		var saved := Library.load_world(world,root)
		if saved.is_empty() or (saved.has("tiles") and not saved.tiles is Dictionary):
			return "素材台帳を読み直せないため、タイルを取り込めませんでした。"
	var lib := load_lib(world,root)
	DirAccess.make_dir_recursive_absolute(dir + "/tiles")
	var rgba := img.duplicate() as Image
	rgba.convert(Image.FORMAT_RGBA8)
	var image_path := "%s/tiles/%s.png" % [dir,id]
	var new_tile := not FileAccess.file_exists(image_path)
	if rgba.save_png(image_path) != OK:
		return "絵を保存できませんでした"
	var old: Dictionary = lib["tiles"].get(id, {})
	var t := {"name": String(props.get("name", old.get("name", id))), "image": "tiles/%s.png" % id,
		"liquid": bool(props.get("liquid", old.get("liquid", false))),
		"fall": props.get("fall", TileSheet.fall_colors(rgba))}
	for k in ["above", "terrains"]:
		if props.has(k):
			t[k] = props[k]
		elif old.has(k):
			t[k] = old[k]
	lib["tiles"][id] = t
	var error := _write(world,lib,root)
	if not error.is_empty() and new_tile: DirAccess.remove_absolute(image_path)
	return error


# PNG のファイルを取り込む
static func import_png(world: String, id: String, path: String, props: Dictionary = {}, root := Library.ROOT) -> String:
	var real := ProjectSettings.globalize_path(path) if path.begins_with("res://") or path.begins_with("user://") else path
	var img := Image.load_from_file(real) if FileAccess.file_exists(path) or FileAccess.file_exists(real) else null
	if img == null or img.is_empty():
		return "画像が読めません：%s" % path
	return add_image(world,id,img,props,root)


static func set_field(world: String, id: String, key: String, value) -> String:
	var lib := load_lib(world)
	if not lib["tiles"].has(id):
		return "「%s」はありません" % id
	if not FIELDS.has(key):
		return "変えられない項目です：%s" % key
	var t: Dictionary = lib["tiles"][id]
	match key:
		"name":
			var s := String(value).strip_edges()
			if s == "":
				return "名前が空です"
			t["name"] = s
		"liquid":
			t["liquid"] = bool(value)
		"fall":
			if not value is Array or value.size() != 2:
				return "落ちる色は [上, 下] の 2 つです"
			t["fall"] = ["#" + Color(value[0]).to_html(false), "#" + Color(value[1]).to_html(false)]
		"above":
			var s := String(value).strip_edges()
			if s == id:
				return "自分の上には置けません"
			if s == "":
				t.erase("above")
			else:
				t["above"] = s
		"terrains":
			if not value is Array:
				return "地形の名前の一覧にしてください"
			var list: Array = []
			for v in value:
				var s := String(v).strip_edges()
				if s != "" and not list.has(s):
					list.append(s)
			list.sort()
			if list.is_empty():
				t.erase("terrains")
			else:
				t["terrains"] = list
	return _write(world, lib)


static func remove(world: String, id: String) -> String:
	var lib := load_lib(world)
	if not lib["tiles"].has(id):
		return "「%s」はありません" % id
	var file := "%s/%s" % [dir_of(world), String(lib["tiles"][id]["image"])]
	lib["tiles"].erase(id)
	var err := _write(world, lib)
	if err == "":
		DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	return err


static func _write(world: String, lib: Dictionary, root := Library.ROOT) -> String:
	var dir := ProjectSettings.globalize_path(dir_of(world,root))
	DirAccess.make_dir_recursive_absolute(dir)
	# tiles は id の文字の順に並べる
	if lib.has("tiles"):
		if not lib.tiles is Dictionary:
			return "素材台帳の地形タイル欄を読み取れません"
		var ids: Array = lib.tiles.keys()
		ids.sort()
		var sorted := {}
		for id in ids:
			sorted[id] = lib.tiles[id]
		lib.tiles = sorted
	var target := dir.path_join("library.json")
	var temp := "%s.%d-%d.tmp" % [target,OS.get_process_id(),Time.get_ticks_usec()]
	var f := FileAccess.open(temp,FileAccess.WRITE)
	if f == null: return "素材台帳を書けませんでした"
	var success := f.store_string(to_text(lib))
	f.flush()
	success = success and f.get_error()==OK
	f.close()
	if success and DirAccess.rename_absolute(temp,target)==OK: return ""
	DirAccess.remove_absolute(temp)
	return "素材台帳を更新できませんでした"


static func to_text(lib: Dictionary) -> String:
	var parts: Array[String] = []
	for k in lib:
		var v = lib[k]
		if k in ["objects", "anims", "sounds", "tiles"] and v is Dictionary:
			var rows: Array[String] = []
			for kk in v:
				rows.append('  "%s": %s' % [kk, JSON.stringify(v[kk])])
			parts.append(' "%s": {\n%s\n }' % [k, ",\n".join(rows)])
		else:
			parts.append(' "%s": %s' % [k, JSON.stringify(v)])
	return "{\n" + ",\n".join(parts) + "\n}\n"
