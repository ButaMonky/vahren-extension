# 素材ライブラリを読む。ライブラリはエディターが決めた1か所（試作では res://library）にあり、
# 「世界」（共通・迫真戦記・ヴァーレントゥーガ など大きな分け方）ごとにフォルダを分ける。
#   library/<世界>/library.json … 物・コマ送りの絵・音の一覧と性質
#   library/<世界>/atlas.png    … 物の絵を1枚に詰めた画像（アトラス）
#   library/<世界>/anims/ sounds/ … コマ送りの絵・音
#   library/<世界>/tiles/<id>.png … 地形タイル（16 枚形式）。library.json の "tiles" に名前・液体か・重なり順など
# 物の id はライブラリ全体で1つ。同じ id があれば、後に読んだ世界のものが勝つ（共通 → 他の世界の順）。
extends RefCounted

const ROOT := "res://library"
const TilesetRes := preload("res://scripts/tileset.gd")


static func root_dir() -> String:
	return ROOT


static func worlds(root:=ROOT) -> Array[String]:
	var out: Array[String] = []
	var d := DirAccess.open(root)
	if d == null:
		return out
	for n in d.get_directories():
		if FileAccess.file_exists("%s/%s/library.json" % [root, n]):
			out.append(n)
	out.sort()
	if out.has("共通"):
		out.erase("共通")
		out.push_front("共通")
	return out


static func load_world(world: String,root:=ROOT) -> Dictionary:
	var text := FileAccess.get_file_as_string("%s/%s/library.json" % [root, world])
	if text.is_empty():
		return {}
	var v = JSON.parse_string(text)
	return v if v is Dictionary else {}


# 物の定義をまとめて読む。絵（_img）はアトラスから切り出しておく
static func load_objects() -> Dictionary:
	var out := {}
	# 地形が置く景観物は、従来の飾りと同じ絵・足元を共有する。
	var tiles: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/tileset.json"))
	for art: Dictionary in tiles.get("decorations", {}).values():
		if not art.has("object"): continue
		var scenery: Dictionary = art.object.duplicate()
		scenery.image = art.image
		scenery.foot = art.foot
		scenery.world = "共通"
		out[scenery.id] = scenery
	for w in worlds():
		var lib := load_world(w)
		var atlas: Image = null
		if lib.has("atlas") and FileAccess.file_exists("%s/%s/%s" % [ROOT, w, lib["atlas"]]):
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


# 地形タイル [{"id","name","image"(res のパス),"liquid","fall","above","terrains","world"}]。
#   世界の順（共通が先）、同じ世界の中は id の文字の順。同じ id は後の世界が勝つ
static func load_tiles(root:=ROOT,preferred_world:="") -> Array:
	var by_id := {}
	var order: Array[String] = []
	var sources:=worlds(root)
	if preferred_world!="" and sources.has(preferred_world):
		sources.erase(preferred_world)
		sources.append(preferred_world)
	for w in sources:
		var lib := load_world(w,root)
		var tiles: Dictionary = lib.get("tiles", {})
		var ids: Array = tiles.keys()
		ids.sort()
		for id in ids:
			var t: Dictionary = tiles[id]
			var e := {"id": String(id), "name": String(t.get("name", id)),
				"image": "%s/%s/%s" % [root, w, String(t.get("image", "tiles/%s.png" % id))],
				"liquid": bool(t.get("liquid", false)), "fall": t.get("fall", ["#73c7ed", "#4f9ed9"]),
				"above": String(t.get("above", "")), "terrains": t.get("terrains", []), "world": w}
			if not by_id.has(e["id"]):
				order.append(e["id"])
			by_id[e["id"]] = e
	var out: Array = []
	for id in order:
		out.append(by_id[id])
	return out


# tileset.json の中身に、素材ライブラリの地形タイルを足した複製を返す。
#   tileset に同じ id の層があれば、絵・液体か・落ちる色をライブラリの物にする（重なり順はそのまま）。
#   無ければ above の層のすぐ上（above が空か見つからなければいちばん上）に足す。
#   terrains に書いた地形は、この層で描く。書いていなくても、地形と同じ id の層があればそれで描く（tileset.gd）
static func tileset_with_tiles(def: Dictionary, tiles: Array = load_tiles()) -> Dictionary:
	var out := def.duplicate(true)
	var layers: Array = out["layers"]
	var tl: Dictionary = out["terrain_layer"]
	for t in tiles:
		var layer := {"id": t["id"], "image": t["image"], "liquid": t["liquid"], "fall": t["fall"]}
		var at := -1
		for k in layers.size():
			if String(layers[k]["id"]) == String(t["id"]):
				at = k
		if at >= 0:
			layers[at] = layer
		else:
			var pos := layers.size()
			if String(t["above"]) != "":
				for k in layers.size():
					if String(layers[k]["id"]) == String(t["above"]):
						pos = k + 1
			layers.insert(pos, layer)
		for tid in t["terrains"]:
			tl[String(tid)] = t["id"]
	return out
