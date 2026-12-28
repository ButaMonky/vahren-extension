# 素材ライブラリを読む。ライブラリはエディターが決めた1か所（試作では res://library）にあり、
# 「世界」（共通・迫真戦記・ヴァーレントゥーガ など大きな分け方）ごとにフォルダを分ける。
#   library/<世界>/library.json … 物・コマ送りの絵・音の一覧と性質
#   library/<世界>/atlas.png    … 物の絵を1枚に詰めた画像（アトラス）
#   library/<世界>/anims/ sounds/ … コマ送りの絵・音
#   library/<世界>/tiles/<id>.png … 地形タイル（16 枚形式）。library.json の "tiles" に名前・液体か・重なり順など
# 物の id はライブラリ全体で1つ。同じ id があれば、後に読んだ世界のものが勝つ（共通 → 他の世界の順）。
extends RefCounted

const ObjectStates := preload("res://scripts/object_states.gd")
const ObjectLook := preload("res://scripts/object_look.gd")
const ROOT := "res://library"
const TilesetRes := preload("res://scripts/tileset.gd")
# 本体資源として配布する「共通」のアニメ。別の世界による上書きは持ち出す。
const STOCK_ANIMS := ["flag_blue_wave", "flag_red_wave", "bridge_collapse", "poison_bubbles",
	"snowman_crush", "campfire_loop", "boulder"]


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
			prepare_def(def, id, w, atlas)
			out[id] = def
	return out


# 台帳の定義 1 つを戦闘で使える形にする（世界・アトラスの絵・相対パスの絵・つながりの絵・状態の絵）
static func prepare_def(def: Dictionary, id: String, w: String, atlas: Image, root := ROOT) -> void:
	def["world"] = w
	if def.has("atlas") and atlas != null:
		var r: Array = def["atlas"]
		def["_img"] = atlas.get_region(Rect2i(int(r[0]), int(r[1]), int(r[2]), int(r[3])))
		def["image"] = "lib:%s/%s" % [w, id]
	# 世界のフォルダからの相対パスの絵（地面に描く物など）
	if def.has("image") and not String(def.image).begins_with("res://") and not String(def.image).begins_with("lib:") and not String(def.image).is_absolute_path():
		def["image"] = "%s/%s/%s" % [root, w, def.image]
	_load_link_images(def, atlas, "%s/%s" % [root, w])
	ObjectStates.load_images(def, "%s/%s" % [root, w], TilesetRes.load_png)
	ObjectLook.load_glow(def, "%s/%s" % [root, w], TilesetRes.load_png)   # 見た目の場面の光の絵（加算のレイヤー）
	ObjectLook.load_variant_glows(def, "%s/%s" % [root, w], TilesetRes.load_png)   # 向き・状態ごとの場面の光の絵


# 保存前の定義（物を作るの試しの戦場）を、その世界のアトラスを使って戦闘で使える形にする
static func prepare_loose(def: Dictionary, id: String, w: String, root := ROOT) -> void:
	var atlas: Image = null
	if def.has("atlas"):
		var lib := load_world(w, root)
		if lib.has("atlas") and FileAccess.file_exists("%s/%s/%s" % [root, w, lib["atlas"]]):
			atlas = TilesetRes.load_png("%s/%s/%s" % [root, w, lib["atlas"]])
	prepare_def(def, id, w, atlas, root)


# つながる物の絵：links の キー＝つながり（1 東・2 南・4 西・8 北の足し算、"0"〜"15"）、
# 値＝アトラスの四角 [x, y, 幅, 高さ] か、世界のフォルダからの画像のパス。足元（foot）は元の絵と同じ。
# 無いつながりは元の絵のまま
static func _load_link_images(def: Dictionary, atlas: Image, folder: String) -> void:
	if not def.has("links") or not def.has("connect"):
		return
	var imgs := {}
	for k in def["links"]:
		var v = def["links"][k]
		var img: Image = null
		if v is Array and atlas != null and v.size() == 4:
			img = atlas.get_region(Rect2i(int(v[0]), int(v[1]), int(v[2]), int(v[3])))
		elif v is String:
			var path := String(v) if String(v).begins_with("res://") or String(v).is_absolute_path() else folder.path_join(String(v))
			if FileAccess.file_exists(path):
				img = TilesetRes.load_png(path)
		if img != null:
			imgs[int(k)] = img
	if not imgs.is_empty():
		def["_link_img"] = imgs


# 連番と既存の横一列のシートを、同じコマ寸法の横一列画像として渡す。
static func join_frames(images:Array[Image]) -> Image:
	if images.is_empty() or images[0]==null: return null
	var size:=images[0].get_size()
	if size.x<=0 or size.y<=0 or size.x*images.size()>16384: return null
	for image in images:
		if image==null or image.get_size()!=size: return null
	var sheet:=Image.create_empty(size.x*images.size(),size.y,false,Image.FORMAT_RGBA8)
	for i in images.size():
		sheet.blit_rect(images[i],Rect2i(Vector2i.ZERO,size),Vector2i(i*size.x,0))
	return sheet


static func _read_anim(def:Dictionary, world:String, root:String, strict := false) -> Dictionary:
	var art:=def.duplicate(true)
	var path:=root.path_join(world)
	if art.has("sequence"):
		var images:Array[Image]=[]
		for file in art.sequence:
			var source:=path.path_join(String(file))
			if not FileAccess.file_exists(source): return {}
			images.append(_anim_png(source, strict))
		art._img=join_frames(images)
		art.frames=images.size()
	else:
		var source:=path.path_join(String(art.get("image","")))
		if not FileAccess.file_exists(source): return {}
		art._img=_anim_png(source, strict)
	if not art.has("sequence") and art._img!=null and int(art.get("columns",1))>1:
		var n:=_grid_count(art)
		art._img=split_grid(art._img,int(art.columns),int(art.get("rows",0)),n)
		if art._img==null: return {}
		art.frames=n
	var count:=int(art.get("frames",1))
	if art._img==null or count<1 or art._img.get_width()<count: return {}
	art.world=world
	return art


static func _grid_count(art:Dictionary) -> int:
	var cols:=int(art.get("columns",1))
	var rows:=int(art.get("rows",0))
	var n:=int(art.get("frames",0))
	if rows<=0: rows=ceili(float(maxi(n,cols))/cols)
	return n if n>0 and n<=cols*rows else cols*rows


# 格子のシート（横 columns × 縦 rows）を左上から読む順に並べ、横一列にする。frames が 0 なら全部の升
static func split_grid(sheet:Image, columns:int, rows:=0, frames:=0) -> Image:
	if sheet==null or columns<1: return null
	if rows<=0: rows=ceili(float(maxi(frames,columns))/columns)
	var cw:=sheet.get_width()/columns
	var ch:=sheet.get_height()/rows
	if cw<1 or ch<1: return null
	var n:=frames if frames>0 and frames<=columns*rows else columns*rows
	var images:Array[Image]=[]
	for i in n:
		images.append(sheet.get_region(Rect2i((i%columns)*cw,(i/columns)*ch,cw,ch)))
	return join_frames(images)


# 従来の画面表示は既定の画像の代替を保ち、書き出しには実際に読めた画像だけを使う。
static func _anim_png(source: String, strict: bool) -> Image:
	if not strict:
		return TilesetRes.load_png(source)
	var image := Image.new()
	if image.load_png_from_buffer(FileAccess.get_file_as_bytes(source)) != OK or image.is_empty():
		return null
	image.convert(Image.FORMAT_RGBA8)
	return image


# より後ろの世界を優先する。書き出しでは通常戦闘と同じく壊れた登録を飛ばす。
static func load_anim(id:String, root:=ROOT, skip_missing := false) -> Dictionary:
	var names:=worlds(root)
	names.reverse()
	for world in names:
		var defs:Dictionary=load_world(world,root).get("anims",{})
		if defs.has(id):
			var art := _read_anim(defs[id],world,root,skip_missing)
			if not skip_missing or not art.is_empty(): return art
	return {}


static func load_anims() -> Dictionary:
	var out := {}
	for w in worlds():
		var lib := load_world(w)
		for id in lib.get("anims", {}):
			var art:=_read_anim(lib.anims[id],w,ROOT)
			if not art.is_empty(): out[id]=art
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
