# 素材ライブラリを読む。ライブラリはエディターが決めた1か所（試作では res://library）にあり、
# 「世界」（共通・迫真戦記・ヴァーレントゥーガ など大きな分け方）ごとにフォルダを分ける。
#   library/<世界>/library.json … 物・コマ送りの絵・音の一覧と性質
#   library/<世界>/atlas.png    … 物の絵を1枚に詰めた画像（アトラス）
#   library/<世界>/anims/ sounds/ … コマ送りの絵・音
# 物の id はライブラリ全体で1つ。同じ id があれば、後に読んだ世界のものが勝つ（共通 → 他の世界の順）。
extends RefCounted

const ROOT := "res://library"
const TilesetRes := preload("res://scripts/tileset.gd")


static func root_dir() -> String:
	return ROOT


static func worlds() -> Array[String]:
	var out: Array[String] = []
	var d := DirAccess.open(ROOT)
	if d == null:
		return out
	for n in d.get_directories():
		if FileAccess.file_exists("%s/%s/library.json" % [ROOT, n]):
			out.append(n)
	out.sort()
	if out.has("共通"):
		out.erase("共通")
		out.push_front("共通")
	return out


static func load_world(world: String) -> Dictionary:
	var text := FileAccess.get_file_as_string("%s/%s/library.json" % [ROOT, world])
	if text.is_empty():
		return {}
	var v = JSON.parse_string(text)
	return v if v is Dictionary else {}


# 物の定義をまとめて読む。絵（_img）はアトラスから切り出しておく
static func load_objects() -> Dictionary:
	var out := {}
	for w in worlds():
		var lib := load_world(w)
		var atlas: Image = null
		if lib.has("atlas"):
			atlas = TilesetRes.load_png("%s/%s/%s" % [ROOT, w, lib["atlas"]])
		for id in lib.get("objects", {}):
			var def: Dictionary = lib["objects"][id].duplicate(true)
			def["world"] = w
			if def.has("atlas") and atlas != null:
				var r: Array = def["atlas"]
				def["_img"] = atlas.get_region(Rect2i(int(r[0]), int(r[1]), int(r[2]), int(r[3])))
				def["image"] = "lib:%s/%s" % [w, id]
			out[id] = def
	return out


# コマ送りの絵 {id: {"name","image"(Image),"frames","fps","foot","world"}}
static func load_anims() -> Dictionary:
	var out := {}
	for w in worlds():
		var lib := load_world(w)
		for id in lib.get("anims", {}):
			var a: Dictionary = lib["anims"][id].duplicate(true)
			a["world"] = w
			a["_img"] = TilesetRes.load_png("%s/%s/%s" % [ROOT, w, a["image"]])
			out[id] = a
	return out


# 音 {id: ファイルのパス}
static func sound_paths() -> Dictionary:
	var out := {}
	for w in worlds():
		var lib := load_world(w)
		for id in lib.get("sounds", {}):
			out[id] = "%s/%s/%s" % [ROOT, w, lib["sounds"][id]["file"]]
	return out
