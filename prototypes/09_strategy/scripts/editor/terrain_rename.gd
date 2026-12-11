# 地形IDの改名を世界単位で準備し、確認後に全ファイルと開いた地図へ反映する。
# ディスクは保存済みの内容から、タブは編集中の内容からそれぞれ作り直す。
extends RefCounted

const TerrainAssets := preload("../terrain_map_assets.gd")
const Store := preload("../terrain_world.gd")
const Refs := preload("terrain_id_refs.gd")
const Palette := preload("terrain_palette.gd")
const Files := preload("editor_files.gd")

# 空の世界名は共通世界として比較する。
static func _world(value: String) -> String:
	return "共通" if value.is_empty() else value


# 同じファイルを作業用・ゲーム用・履歴の複数経路から数えない。
static func _path(value: String) -> String:
	var path := ProjectSettings.globalize_path(value).simplify_path()
	return path.to_lower() if OS.get_name()=="Windows" else path


# 地図の隣の作業ファイルと書き出し先も対象にする。
static func _map_paths(out: Dictionary, value: String) -> void:
	if not value.is_empty():
		for path: String in [value, Files.game_path_for(value), Files.work_path_for(value)]:
			if FileAccess.file_exists(path): out[_path(path)] = true


# 地形作者のフォルダー内では種類をJSONのformatで判断し、画像や無関係な台帳は読まない。
static func _json_files(dir_path: String, out: Dictionary) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null: return
	for name in dir.get_files():
		if name.to_lower().ends_with(".json"): out[_path(dir_path.path_join(name))] = true
	for name in dir.get_directories():
		if not name.begins_with(".") and not dir.is_link(name): _json_files(dir_path.path_join(name), out)


# 変更前の正確な内容と、新しく書く内容を別々に保持する。
static func _read(path: String, discovery := false) -> Dictionary:
	if not FileAccess.file_exists(path): return {"present":false, "text":"", "data":{}}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null: return {"error":"読み込めません：%s"%path}
	var size := file.get_length()
	var bytes := file.get_buffer(size)
	file.close()
	if bytes.size()!=size: return {"error":"内容を確認できません：%s"%path}
	var text := bytes.get_string_from_utf8().trim_prefix("\ufeff")
	var bytes_hash := _digest(bytes)
	var json := JSON.new()
	if json.parse(text)!=OK or (not discovery and not json.data is Dictionary):
		return {"error":"JSONを読み込めません：%s"%path}
	return {"present":true, "hash":bytes_hash, "data":json.data if json.data is Dictionary else {}}


# 書換対象だけを仮保存リストに入れる。未変更のファイルは元の書式も保つ。
static func _stage(result: Dictionary, path: String, before: Dictionary, after: Dictionary) -> void:
	if before.present and before.data==after: return
	result.files[path] = {"present":before.present, "hash":before.get("hash",""),
			"text":JSON.stringify(after, "\t", false, true)+"\n"}


# 利用箇所を確認画面の四分類に加算する。
static func _count(result: Dictionary, part: Dictionary) -> void:
	for key in ["map","layers","scripts","palette"]:
		var display: String = {"layers":"layer", "scripts":"script"}.get(key,key)
		result.counts[display] += int(part.get("counts",{}).get(key,0))


# 複数の世界が使う外部台本は、変更した地図側の埋め込み台本にする。
static func _external_scripts(result: Dictionary, model: Dictionary) -> Dictionary:
	var embedded: Dictionary = model.get("gimmick_scripts",{}).duplicate()
	for value in model.get("gimmicks",[]):
		var relative := str(value)
		if embedded.has(relative): continue
		var path := _path("res://data".path_join(relative))
		if not path.begins_with(_path("res://data")+"/") or not FileAccess.file_exists(path): continue
		var source: Dictionary
		if result.external.has(path): source = result.external[path]
		else:
			source = _read(path)
			if source.has("error"): return source
			result.external[path] = source
		var rewritten: Dictionary = Refs.rewrite_script(source.data,result.old,result.new)
		if not str(rewritten.get("error","")).is_empty(): return rewritten
		if rewritten.data!=source.data:
			embedded[relative] = rewritten.data
			_count(result,rewritten)
	if not embedded.is_empty(): model.gimmick_scripts=embedded
	return {}


# 既存ファイルひとつを世界と形式で仕分けする。
static func _plan_file(result: Dictionary, path: String, before: Dictionary, owned_dir: String) -> String:
	var data: Dictionary = before.data
	var rewrite: Dictionary
	match str(data.get("format","")):
		"vahren-map":
			if _world(str(data.get("world","")))!=result.world or data.has(TerrainAssets.FIELD): return ""
			if int(data.get("version",0)) not in [1,2]: return "未対応の地図の版です：%s"%path
			rewrite=Refs.rewrite_map(data,result.old,result.new)
			if not str(rewrite.get("error","")).is_empty(): return rewrite.error
			var extra:=_external_scripts(result,rewrite.data)
			if extra.has("error"):return extra.error
		"vahren-gimmick":
			if not path.begins_with(owned_dir+"/"): return ""
			rewrite=Refs.rewrite_script(data,result.old,result.new)
		_: return ""
	if not str(rewrite.get("error","")).is_empty(): return rewrite.error
	_count(result,rewrite)
	_stage(result,path,before,rewrite.data)
	return ""


# 編集中の台本はファイルの代わりに、そのタブに残っている未保存の値を使う。
static func _scripts(docs: Array, old: String, next: String) -> Dictionary:
	var rows := docs.duplicate(true)
	var count := 0
	for row in rows:
		var part: Dictionary = Refs.rewrite_script(row.data,old,next)
		if not str(part.get("error","")).is_empty(): return part
		count += int(part.counts.get("scripts",0))
		row.data = part.data
	return {"data":rows,"counts":{"scripts":count}}


# 対象世界のタブは、地図・表示中の台本・表示していないレイヤーまで別々に確認する。
static func _plan_docs(ed, result: Dictionary) -> String:
	for i in ed.docs.size():
		var doc = ed.docs[i]
		var active: bool = ed.doc_i == i
		var map = ed.map if active else doc.map_snapshot
		if map==null or _world(map.world)!=result.world or map.terrain_asset_model().has(TerrainAssets.FIELD): continue
		var stack = ed.layer_stack if active else doc.layer_stack
		var model: Dictionary = map.to_dict()
		var map_part: Dictionary = Refs.rewrite_map(model,result.old,result.new)
		var rows: Array = ed.gimmick_docs if active else doc.gimmick_docs
		var scripts := _scripts(rows,result.old,result.new)
		var layers: Dictionary = Refs.rewrite_layers({"layers":stack.layers},result.old,result.new)
		for part in [map_part,scripts,layers]:
			if not str(part.get("error","")).is_empty(): return part.error
		# 同じ保存済み地図と開いた写しは、一つの地図として画面に数える。
		var saved := false
		for filename in [doc.path,doc.game_path,doc.work_path,ed.current_path if active else ""]:
			if not str(filename).is_empty() and result.files.has(_path(filename)): saved=true
		if not saved or (ed.dirty if active else doc.dirty):
			_count(result,map_part)
			_count(result,layers)
			_count(result,scripts)
		var history = ed.history if active else doc.history
		if history.undo_count()+history.redo_count()>0: result.histories+=1
		result.tabs.append({"index":i,"uid":doc.get_instance_id(),"map":map,"stack":stack,"docs":scripts.data,
			"active":active,"stamp":hash([model,stack.layers,rows]),"history":[history.undo_count(),history.redo_count()],
			"layer_rows":layers.data.layers,"used":map_part.data!=model or rows!=scripts.data or layers.data.layers!=stack.layers})
	return ""


# 保存せずに件数を出す。実行時にも同じ手順を通し、確認中の編集を検出する。
static func plan(ed, world: String, old: String, next: String, draft: Dictionary) -> Dictionary:
	world = _world(world)
	if not Store.valid_world(world) or not Store.valid_id(old) or not Store.valid_id(next) or old==next:
		return {"error":"変更元と変更先に異なる有効な地形IDを指定してください。"}
	var root_dir: String = ed.terrain_library_root
	var owned := _path(root_dir.path_join(world))
	var defs_path := owned.path_join(Store.FILE)
	var before := _read(defs_path)
	if before.has("error"): return before
	var defs := Store._read(world,root_dir)
	if defs.has("error"): return defs
	var resolved := Store.resolve(ed.common_terrain_defs,world,root_dir)
	if not resolved.has(old) or resolved.has(next): return {"error":"元のIDがないか、変更先のIDがすでに使われています。"}
	var proposal := draft.duplicate(true)
	if str(proposal.get("tile","")).is_empty():
		var tileset: Dictionary = ed.terrain_maker._tileset if ed.terrain_maker!=null and ed.terrain_maker.world==world else ed.data.tileset
		proposal.tile = Store.tile_id(old,proposal,tileset)
	var definitions: Dictionary = Refs.rewrite_world(defs,old,next,proposal,ed.common_terrain_defs.has(old))
	if not str(definitions.get("error","")).is_empty(): return definitions
	var result := {"world":world,"old":old,"new":next,"draft":draft.duplicate(true),"files":{},"external":{},
			"tabs":[],"histories":0,"counts":{"map":0,"layer":0,"palette":0,"script":0}}
	_stage(result,defs_path,before,definitions.data)
	var palette_path := owned.path_join(Palette.FILE)
	var previous := _read(palette_path)
	if previous.has("error"): return previous
	var palette_data: Dictionary = previous.data if previous.present else {"format":"vahren-terrain-palettes","version":1,"groups":{Palette.BASIC:Palette.DEFAULT_IDS.duplicate()},"last_selected":{}}
	if palette_data.get("format")!="vahren-terrain-palettes" or palette_data.get("version")!=1 or not palette_data.get("groups") is Dictionary:
		return {"error":"世界の地形パレットを読み込めません：%s"%palette_path}
	var palette: Dictionary = Refs.rewrite_palette(palette_data,old,next)
	if not str(palette.get("error","")).is_empty(): return palette
	_count(result,palette)
	if palette.data!=palette_data: _stage(result,palette_path,previous,palette.data)
	var candidates := {}
	_json_files(owned,candidates)
	_json_files("res://data/maps",candidates)
	for path in ed.files.paths: _map_paths(candidates,path)
	_map_paths(candidates,ed.current_path)
	for doc in ed.docs:
		for path in [doc.path,doc.work_path,doc.game_path]: _map_paths(candidates,path)
	candidates.erase(defs_path)
	candidates.erase(palette_path)
	for path: String in candidates:
		var record := _read(path,true)
		if record.has("error"): return record
		var problem := _plan_file(result,path,record,owned)
		if not problem.is_empty(): return {"error":problem}
	var problem:=_plan_docs(ed,result)
	return {"error":problem} if not problem.is_empty() else result

# 確認画面を開いてから対象が増減した場合も、古い件数のまま確定しない。
static func _same_plan(before: Dictionary, after: Dictionary) -> bool:
	if before.files!=after.files or before.counts!=after.counts or before.tabs.size()!=after.tabs.size(): return false
	if before.external.keys()!=after.external.keys(): return false
	for path in before.external:
		if before.external[path].hash!=after.external[path].hash: return false
	for i in before.tabs.size():
		for key in ["uid","stamp","history","active"]:
			if before.tabs[i][key]!=after.tabs[i][key]: return false
	return true


# 一度の読み取りで得たデータから照合値を作る。
static func _digest(bytes: PackedByteArray) -> String:
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(bytes)
	return digest.finish().hex_encode()


# 元のファイルが確認時の状態のままなら差し替えられる。
static func _matches(path: String, row: Dictionary) -> bool:
	return FileAccess.get_sha256(path)==row.hash if row.present and FileAccess.file_exists(path) else not row.present and not FileAccess.file_exists(path)


# 同じフォルダー内に全ファイルを先に作り、すべての書き込みが成功してから本番名に替える。
static func _commit(files: Dictionary, external: Dictionary) -> String:
	var paths := files.keys()
	paths.sort()
	var suffix := ".rename-%d-%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	var prepared := []
	var backups := []
	var installed := []
	var error := ""
	for path: String in paths:
		var folder := path.get_base_dir()
		var temporary := path+suffix+".tmp"
		if files[path].present and OS.get_name()=="Windows" and FileAccess.get_read_only_attribute(path):
			error="読み取り専用のファイルです：%s"%path
			break
		if DirAccess.make_dir_recursive_absolute(folder)!=OK or FileAccess.file_exists(temporary) or FileAccess.file_exists(path+suffix+".bak"):
			error="一時ファイルを準備できません：%s"%path
			break
		var file:=FileAccess.open(temporary,FileAccess.WRITE)
		if file==null:
			error="書き込みできません：%s"%path
			break
		prepared.append(temporary)
		var written:=file.store_string(files[path].text)
		file.flush()
		var status:=file.get_error()
		file.close()
		if not written or status!=OK or FileAccess.get_sha256(temporary)!=str(files[path].text).sha256_text():
			error="一時ファイルを完全に書き込めません：%s"%path
			break
	if error.is_empty():
		for path: String in external:
			if not _matches(path,external[path]):
				error="参照台本が別の操作で変わりました：%s"%path
				break
	if error.is_empty():
		for path: String in paths:
			var row: Dictionary = files[path]
			if not _matches(path,row):
				error="確認した後でファイルが変更されました：%s"%path
				break
			if row.present:
				if DirAccess.rename_absolute(path,path+suffix+".bak")!=OK:
					error="元のファイルを退避できません：%s"%path
					break
				backups.append(path)
				if FileAccess.get_sha256(path+suffix+".bak")!=row.hash:
					error="差し替え中にファイルが変更されました：%s"%path
					break
			if FileAccess.file_exists(path) or DirAccess.rename_absolute(path+suffix+".tmp",path)!=OK:
				error="ファイルを差し替えられません：%s"%path
				break
			installed.append(path)
	if not error.is_empty():
		installed.reverse()
		backups.reverse()
		for path: String in installed:
			if FileAccess.get_sha256(path)==str(files[path].text).sha256_text():
				DirAccess.remove_absolute(path)
		for path: String in backups:
			if FileAccess.file_exists(path) or DirAccess.rename_absolute(path+suffix+".bak",path)!=OK:
				error+="\n元の内容の退避先：%s"%[path+suffix+".bak"]
	else:
		for path: String in backups: DirAccess.remove_absolute(path+suffix+".bak")
	for path: String in prepared:
		if FileAccess.file_exists(path): DirAccess.remove_absolute(path)
	return error


# 保留していた選択を保存せずに新しいIDへ読み替える。
static func _update_palette(palette, result: Dictionary) -> void:
	if palette==null or palette.world!=result.world: return
	var choices: Dictionary=palette._pending_choices.duplicate()
	for key in choices:
		if choices[key]==result.old: choices[key]=result.new
	palette._read_groups()
	palette._pending_choices=choices
	palette._last_selected.merge(choices,true)
	for key in ["selected","previous","gradient_end"]:
		if palette.get(key)==result.old: palette.set(key,result.new)


# 同一世界のタブに新しいIDを適用する。未保存分はタブだけに残し、ほかの世界の履歴は保つ。
static func _apply_tabs(ed, result: Dictionary) -> void:
	for tab in result.tabs:
		var doc=ed.docs[tab.index]
		Refs.apply_live_map(tab.map,result.old,result.new)
		for i in tab.stack.layers.size():
			var row: Dictionary=tab.stack.layers[i]
			var updated: Dictionary=tab.layer_rows[i]
			for key in ["terrain","cover","side"]:
				if row.has(key): row[key]=updated[key]
		if tab.active: ed.gimmick_docs.assign(tab.docs)
		else: doc.gimmick_docs.assign(tab.docs)
		# 古い字面を使う保存の近道を解除する。次回の書き出しには現在の地図を使う。
		doc.original_game_digest=""
		doc.original_game_text=""
		if tab.used and doc.path.is_empty():
			if tab.active: ed.dirty=true
			doc.dirty=true
		var history = ed.history if tab.active else doc.history
		if history.undo_count()+history.redo_count()>0: history.clear()
		if not tab.active: ed._map_tabs.set_tab_title(tab.index,doc.title())
	_update_palette(ed._height_ui.palette,result)
	if ed.terrain_maker!=null: _update_palette(ed.terrain_maker._other_palette,result)
	if ed.map!=null and _world(ed.map.world)==result.world:
		ed._click_before.clear()
		var engine = ed.tools[ed._tool_numbers.tool_terrain].paint_engine
		if engine._stamp_map!=null and engine._stamp_map.get_ref()==ed.map:
			for i in engine._stamp_ids.size():
				if engine._stamp_ids[i]==result.old: engine._stamp_ids[i]=result.new
			for values in [engine._stamp_cover,engine._stamp_side]:
				for i in values:
					if values[i]==result.old: values[i]=result.new
		ed.refresh_world_terrains()
		ed._update_title()


# 確認後だけ書き換える。保存先の差し替えが完了するまで編集画面には触れない。
static func apply(ed, prepared: Dictionary) -> String:
	if prepared.has("error"): return prepared.error
	var fresh:=plan(ed,prepared.world,prepared.old,prepared.new,prepared.draft)
	if fresh.has("error"): return fresh.error
	if not _same_plan(prepared,fresh): return "確認後に対象の地図またはファイルが変わりました。改めて確認してください。"
	var problem:=_commit(fresh.files,fresh.external)
	if not problem.is_empty(): return problem
	_apply_tabs(ed,fresh)
	return ""
