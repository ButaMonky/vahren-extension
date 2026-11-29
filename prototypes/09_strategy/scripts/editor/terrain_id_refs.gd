# 地図・作業レイヤー・パレット・世界定義の中で、地形を指す欄だけを読み替える。
# 確認前には入力を変えず、変更した写しと使用件数を呼び出し元へ返す。
extends RefCounted

const Archive := preload("work_archive.gd")
const ScriptRefs := preload("../terrain_script_refs.gd")
const BattleMap := preload("../battle_map.gd")

# 配列の地形IDだけを置換し、変わった要素の数を数える。
static func _ids(ids: Array,old_id: String,new_id: String) -> int:
	var count := 0
	for i in ids.size():
		if ids[i]==old_id:
			ids[i]=new_id
			count+=1
	return count

# 作業中の辞書と、保存時の番号・値の組の両方に対応する。
static func _surface(values: Variant,old_id: String,new_id: String) -> int:
	var count := 0
	if values is Dictionary:
		for i in values:
			if values[i]==old_id:
				values[i]=new_id
				count+=1
	elif values is Array:
		for pair in values:
			if pair is Array and pair.size()==2 and pair[1]==old_id:
				pair[1]=new_id
				count+=1
	return count

# 作業用の圧縮・非圧縮・旧版と、開いているレイヤーの写しを同じ規則で変える。
static func rewrite_layers(data: Dictionary,old_id: String,new_id: String) -> Dictionary:
	var packed := data.has("codec")
	var unpacked := Archive.unpack(data)
	if not unpacked.get("layers") is Array: return {"error":"作業レイヤーを読み込めません"}
	var copy := unpacked.duplicate(true)
	var count := 0
	for row in copy.layers:
		if not row is Dictionary: return {"error":"作業レイヤーの形式が正しくありません"}
		var terrain = row.get("terrain")
		if terrain is Array:
			count+=_ids(terrain,old_id,new_id)
		elif terrain is Dictionary and terrain.get("fill")==old_id:
			terrain.fill=new_id
			count+=int(row.size[0])*int(row.size[1])
		for key in ["cover","side"]: count+=_surface(row.get(key),old_id,new_id)
	var output: Dictionary = (Archive.pack(copy) if count else data) if packed else copy
	return {"data":output,"counts":{"layers":count},"error":""}

# ゲーム用の地図と作業ファイルの参照を、同じ記号や同じ圧縮方式のまま変える。
static func rewrite_map(data: Dictionary,old_id: String,new_id: String) -> Dictionary:
	var copy := data.duplicate(true)
	var counts := {"map":0,"layers":0,"scripts":0}
	var palette: Dictionary = copy.get("terrain_palette",{})
	for symbol in palette:
		if palette[symbol]!=old_id: continue
		palette[symbol]=new_id
		var occurrences := 0
		for row in copy.get("terrain",[]): occurrences+=String(row).count(symbol)
		counts.map+=maxi(occurrences,1)
	# 寸法変更の履歴はレイヤーを書き出す前の格子を持つ場合がある。
	var grid = data.get("_editor_grid")
	if grid is BattleMap.EditorGrid:
		var next := BattleMap.EditorGrid.new()
		next.terrain=grid.terrain.duplicate()
		next.heights=grid.heights
		next.edge=grid.edge
		next.holes=grid.holes
		counts.map+=_ids(next.terrain,old_id,new_id)
		copy._editor_grid=next
	for key in ["cover","side"]: counts.map+=_surface(copy.get(key),old_id,new_id)
	for pair in copy.get("variant_pins",[]):
		if pair is Array and pair.size()==2 and pair[1] is Dictionary:
			counts.map += BattleMap.Variants.rename_pin_terrain(pair[1],old_id,new_id)
	for key in ["terrain_overrides","terrain_scripts"]:
		var table: Dictionary = copy.get(key,{})
		if not table.has(old_id): continue
		if table.has(new_id): return {"error":"地図の地形設定で変更先のIDがすでに使われています"}
		table[new_id]=table[old_id]
		table.erase(old_id)
		counts.map+=1
	var scripts: Dictionary = copy.get("gimmick_scripts",{})
	for path in scripts:
		if not scripts[path] is Dictionary: continue
		var update := rewrite_script(scripts[path],old_id,new_id)
		scripts[path]=update.data
		counts.scripts+=update.counts.scripts
	if copy.has("editor_layers"):
		if not copy.editor_layers is Dictionary: return {"error":"作業レイヤーの形式が正しくありません"}
		var update := rewrite_layers(copy.editor_layers,old_id,new_id)
		if not update.get("error","").is_empty(): return update
		copy.editor_layers=update.data
		counts.layers=update.counts.layers
	return {"data":copy,"counts":counts,"error":""}

# 作業中の地図のインスタンスを保持し、使っている地形指定だけを差し替える。
static func apply_live_map(map,old_id: String,new_id: String) -> void:
	_ids(map.terrain,old_id,new_id)
	for key in ["cover","side"]: _surface(map.get(key),old_id,new_id)
	for facets: Dictionary in map.variant_pins.values():
		BattleMap.Variants.rename_pin_terrain(facets,old_id,new_id)
	if map.terrain_overrides.has(old_id):
		map.terrain_overrides[new_id]=map.terrain_overrides[old_id]
		map.terrain_overrides.erase(old_id)
	for path in map.gimmick_scripts:
		var update := rewrite_script(map.gimmick_scripts[path],old_id,new_id)
		if update.counts.scripts: map.gimmick_scripts[path]=update.data
	map._edges.clear()

# 外部台本も埋め込み台本も、ゲームと同じ欄を参照する。
static func rewrite_script(data: Dictionary,old_id: String,new_id: String) -> Dictionary:
	return ScriptRefs.rewrite_script(data,old_id,new_id)

# 組の名前を保ち、中身と最後に選んだ地形だけを変える。
static func rewrite_palette(data: Dictionary,old_id: String,new_id: String) -> Dictionary:
	var copy := data.duplicate(true)
	var count := 0
	for group in copy.get("groups",{}).values():
		if not group is Array or not group.has(old_id): continue
		if group.has(new_id):
			group.erase(old_id)
			count+=1
		else: count+=_ids(group,old_id,new_id)
	count+=_surface(copy.get("last_selected"),old_id,new_id)
	return {"data":copy,"counts":{"palette":count},"error":""}

# 明示的な改名先を記録し、同じ世界の共通地形や共有台本の参照を引き継ぐ。
static func rewrite_world(data: Dictionary,old_id: String,new_id: String,draft: Dictionary,_inherited: bool) -> Dictionary:
	var copy := data.duplicate(true)
	if data.has("error"): return data
	var aliases: Dictionary = copy.get("renamed_ids",{})
	if copy.terrains.has(new_id) or (aliases.has(new_id) and aliases[new_id]!=old_id):
		return {"error":"世界の地形ですでに使われているIDです"}
	aliases.erase(new_id)
	for previous in aliases:
		if aliases[previous]==old_id: aliases[previous]=new_id
	aliases[old_id]=new_id
	copy.renamed_ids=aliases
	var definition := draft.duplicate(true)
	if str(definition.get("tile","")).is_empty(): definition.tile=old_id
	if not definition.has("cost") and (definition.has("move_cost") or definition.has("passable")):
		definition.cost=definition.get("move_cost",10) if definition.get("passable",true) else null
	definition.erase("move_cost")
	definition.erase("passable")
	copy.terrains.erase(old_id)
	copy.terrains[new_id]=definition
	_ids(copy.order,old_id,new_id)
	return {"data":copy,"counts":{"world":1},"error":""}
