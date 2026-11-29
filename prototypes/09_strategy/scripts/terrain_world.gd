# 世界別の地形定義を素材ライブラリに保存する。共通のデータや素材台帳には書かない。
# 地図の世界名が空なら「共通」を使い、地図ごとの上書きは BattleMap が最後に適用する。
extends RefCounted

const Library := preload("library.gd")
const Effects := preload("effect_data.gd")
const FILE := "terrains.json"


# 世界名は日本語を含めたフォルダー名一つ。Windows の予約名も除く。
static func valid_world(world: String) -> bool:
	if world.is_empty() or world != world.strip_edges() or not world.is_valid_filename() or world.ends_with("."): return false
	var stem := world.get_slice(".",0).to_upper()
	if stem in ["CON","PRN","AUX","NUL"] or ((stem.begins_with("LPT") or stem.begins_with("COM")) and stem.length()==4 and stem.right(1).is_valid_int()): return false
	for i in world.length():
		if world.unicode_at(i)<32: return false
	return true


# 既存の地形の識別子と同じく、英小文字から始まる英小文字・数字・下線に限る。
static func valid_id(id: String) -> bool:
	if id.is_empty(): return false
	for i in id.length():
		var code := id.unicode_at(i)
		if code>=97 and code<=122: continue
		if i>0 and (code==95 or (code>=48 and code<=57)): continue
		return false
	return true


# タイルなどを持つ世界と地形だけを作った世界を一つの一覧にする。
static func worlds(root := Library.ROOT) -> Array[String]:
	var result: Array[String]=["共通"]
	var directory:=DirAccess.open(root)
	if directory==null: return result
	for world in directory.get_directories():
		if world=="共通" or not valid_world(world): continue
		var dir:=root.path_join(world)
		if FileAccess.file_exists(dir.path_join("library.json")) or FileAccess.file_exists(dir.path_join(FILE)): result.append(world)
	return result


# 壊れたファイルを空の設定と区別し、保存で元の内容を失わないようにする。
static func _read(world:String,root:String) -> Dictionary:
	if not valid_world(world): return {"error":"世界名が正しくありません"}
	var path:=root.path_join(world).path_join(FILE)
	if not FileAccess.file_exists(path): return {"format":"vahren-world-terrains","version":1,"terrains":{},"order":[]}
	var json:=JSON.new()
	if json.parse(FileAccess.get_file_as_string(path))!=OK:return {"error":"世界の地形定義を読み込めません：%s"%world}
	var data=json.data
	if not data is Dictionary or data.get("format")!="vahren-world-terrains" or data.get("version")!=1 or not data.get("terrains") is Dictionary or not data.get("order") is Array:
		return {"error":"世界の地形定義を読み込めません：%s"%world}
	for id in data.terrains:
		if not valid_id(str(id)) or not data.terrains[id] is Dictionary: return {"error":"世界の地形定義が正しくありません：%s"%world}
	var aliases = data.get("renamed_ids",{})
	if not aliases is Dictionary: return {"error":"世界の地形IDの変更履歴が正しくありません：%s"%world}
	for old in aliases:
		var dest = aliases[old]
		if not valid_id(str(old)) or not dest is String or not valid_id(dest) or aliases.has(dest):
			return {"error":"世界の地形IDの変更履歴が正しくありません：%s"%world}
	return data

# 世界の外で共有する台本は、この対応表を使って地形の参照だけを読み替える。
static func rename_aliases(world: String,root:=Library.ROOT) -> Dictionary:
	return _read("共通" if world.is_empty() else world,root).get("renamed_ids",{})


# 世界に記録した項目だけ共通に重ね、作者の並び順に返す。
static func resolve(common:Dictionary,world:String,root:=Library.ROOT,aliases:Dictionary={}) -> Dictionary:
	var data:=_read("共通" if world.is_empty() else world,root)
	aliases.clear()
	if data.has("error"): return common.duplicate(true)
	aliases.merge(data.get("renamed_ids",{}))
	var merged:=common.duplicate(true)
	for old in aliases: merged.erase(old)
	for id in data.terrains:
		var def:Dictionary=merged.get(id,{}).merged(data.terrains[id],true)
		def=Effects.terrains_v2({"format":"vahren-terrains","terrains":{id:def}})[id]
		merged[id]=def
	var ordered:={}
	for id in data.order:
		if merged.has(id): ordered[id]=merged[id]
	ordered.merge(merged)
	return ordered


# 定義が共通ファイルだけにあるか、世界にも保存されているかを調べる。
static func has_local(world:String,id:String,root:=Library.ROOT) -> bool:
	return _read(world,root).get("terrains",{}).has(id)


# 新しいファイルを丸ごと書いてから置き換える。書き損じた場合は元の定義を保持する。
static func _write(world:String,data:Dictionary,root:String) -> String:
	var dir:=root.path_join(world)
	if DirAccess.make_dir_recursive_absolute(dir)!=OK: return "世界のフォルダーを作れません"
	var path:=dir.path_join(FILE)
	var temp:="%s.%d-%d.tmp"%[path,OS.get_process_id(),Time.get_ticks_usec()]
	var f:=FileAccess.open(temp,FileAccess.WRITE)
	if f==null:return "地形定義を書き込めません"
	var ok:=f.store_string(JSON.stringify(data,"\t",false)+"\n")
	f.flush()
	ok=ok and f.get_error()==OK
	f.close()
	if ok and DirAccess.rename_absolute(temp,path)==OK: return ""
	DirAccess.remove_absolute(temp)
	return "地形定義を保存できません。元の定義は残っています"


# 一つの地形を新規登録または更新する。
static func save(world:String,id:String,definition:Dictionary,root:=Library.ROOT) -> String:
	if not valid_id(id):return "地形IDは英小文字で始まる英小文字・数字・下線で指定してください"
	var data:=_read(world,root)
	if data.has("error"): return data.error
	var def:=definition.duplicate(true)
	if not def.has("cost") and (def.has("passable") or def.has("move_cost")):
		def.cost=def.get("move_cost",10) if def.get("passable",true) else null
	def.erase("passable")
	def.erase("move_cost")
	if data.has("renamed_ids"):
		data.renamed_ids.erase(id)
		if data.renamed_ids.is_empty(): data.erase("renamed_ids")
	data.terrains[id]=def
	return _write(world,data,root)


# 世界の定義だけを消し、同じIDの共通定義があれば再び使えるようにする。
static func remove(world:String,id:String,root:=Library.ROOT) -> String:
	var data:=_read(world,root)
	if data.has("error"):return data.error
	if not valid_id(id) or not data.terrains.erase(id):return "共通の地形は削除できません"
	data.order.erase(id)
	if data.has("renamed_ids"):
		for old in data.renamed_ids.keys():
			if data.renamed_ids[old]==id: data.renamed_ids.erase(old)
		if data.renamed_ids.is_empty(): data.erase("renamed_ids")
	return _write(world,data,root)


# 一覧の順を定義本体とは別に記録し、共通ファイルの並びには触れない。
static func reorder(world:String,ids:Array,root:=Library.ROOT) -> String:
	var data:=_read(world,root)
	if data.has("error"):return data.error
	var order:Array=[]
	for id in ids:
		if not id is String or not valid_id(id): return "並び順に正しくない地形IDがあります"
		if not order.has(id): order.append(id)
	data.order=order
	return _write(world,data,root)


# 明示した絵、元のタイル対応、同じIDの層の順に探す。最後は従来通り一番下の層を使う。
static func tile_id(id:String,definition:Dictionary,tileset:Dictionary) -> String:
	var layers:Array=tileset.get("layers",[])
	for candidate in [definition.get("tile",""),tileset.get("terrain_layer",{}).get(id,""),id]:
		if candidate=="": continue
		for layer in layers:
			if layer.id==candidate:return candidate
	return str(layers[0].id) if not layers.is_empty() else ""
