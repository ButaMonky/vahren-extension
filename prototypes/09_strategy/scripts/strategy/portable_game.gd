# ゲームの窓口・素材と、持ち運びシナリオをまとめる。登録先では配布物を変更しない。
extends RefCounted

const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Assets := preload("res://scripts/strategy/scenario_assets.gd")
# 作品の検査は scenario_authoring.gd を読むので、書き出し本体ではなく、この呼び出し側の層で使う（#1399）。
const Inspector := preload("res://scripts/strategy/scenario_project_inspector.gd")
const REGISTRY_DIR := "user://registered_games"
const AudioSettings := preload("res://scripts/audio/audio.gd")
const MEDIA := {"background": "背景", "icon": "アイコン", "music_path": "曲"}


static func valid_game_id(id: String) -> bool:
	return id.begins_with("author_") and Assets.valid_work_id(id.trim_prefix("author_"))


static func export_game(parent: String, draft: Dictionary) -> Dictionary:
	var target := ProjectSettings.globalize_path(parent).simplify_path()
	if not parent.is_absolute_path() or not DirAccess.dir_exists_absolute(target):
		return {"problem": "書き出し先のフォルダーを選んでください。", "path": ""}
	var checked := _inspect(draft, "")
	if not checked.problem.is_empty():
		return {"problem": checked.problem, "path": ""}
	# #1399：どれかのシナリオに作品の検査の誤りがあれば、フォルダーを作る前に止める（注意だけなら止めない）。
	for i in checked.documents.size():
		var doc: Document = checked.documents[i]
		var problem := Inspector.export_problem(doc.data, doc._portable_root)
		if not problem.is_empty():
			return {"problem": "シナリオ「%s」を書き出せません。　%s" % [checked.game.scenarios[i].name, problem], "path": ""}
	var token := Crypto.new().generate_random_bytes(16).hex_encode()
	var folder := target.path_join("game_" + token)
	if DirAccess.make_dir_absolute(folder) != OK:
		return {"problem": "新しいゲームフォルダーを作れません。", "path": ""}
	var manifest: Dictionary = checked.game
	manifest.merge({"format": "vahren-game", "version": 1, "id": "author_" + token})
	var problem := _write_contents(folder, manifest, checked.documents)
	if not problem.is_empty():
		_remove_new_folder(folder)
		return {"problem": problem, "path": ""}
	return {"problem": "", "path": folder.path_join("game.json")}


static func _write_contents(folder: String, manifest: Dictionary, documents: Array) -> String:
	for key: String in MEDIA:
		var source: String = manifest[key]
		if source.is_empty():
			continue
		var leaf := key + "." + source.get_extension().to_lower()
		if DirAccess.copy_absolute(source, folder.path_join(leaf)) != OK:
			return "%sをコピーできません：%s" % [MEDIA[key], source]
		manifest[key] = leaf
	for i in documents.size():
		var child := "scenario_%d" % (i + 1)
		var doc: Document = documents[i]
		if doc.export_portable(folder.path_join(child)) != OK:
			return "シナリオ「%s」を書き出せません。%s" % [manifest.scenarios[i].name, doc.problem]
		manifest.scenarios[i].source = child.path_join(Assets.FILE_NAME)
	if Document._write_document(folder.path_join("game.json"), manifest) != OK:
		return "ゲームの設定を書き込めませんでした。"
	return ""


static func register(path: String) -> Dictionary:
	var actual := ProjectSettings.globalize_path(path).replace("\\", "/").simplify_path()
	var checked := _read_game(actual)
	if not checked.problem.is_empty():
		return {"problem": checked.problem, "game": {}}
	var game: Dictionary = checked.game
	var destination := ProjectSettings.globalize_path(REGISTRY_DIR.path_join(game.id + ".json"))
	if FileAccess.file_exists(destination):
		var old := _read_dictionary(destination)
		if old.get("identities") != checked.identities:
			return {"problem": "同じゲームIDに別の作品が登録されています。", "game": {}}
	var record := {"id": game.id, "name": game.name, "manifest_path": actual, "identities": checked.identities}
	if DirAccess.make_dir_recursive_absolute(destination.get_base_dir()) != OK or Document._write_document(destination, record) != OK:
		return {"problem": "ゲームの登録先に書き込めませんでした。", "game": {}}
	return {"problem": "", "game": game}


static func registered_games() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not DirAccess.dir_exists_absolute(REGISTRY_DIR):
		return result
	for leaf in DirAccess.get_files_at(REGISTRY_DIR):
		var id := leaf.get_basename()
		if leaf.get_extension() != "json" or not valid_game_id(id):
			continue
		var record := _read_dictionary(REGISTRY_DIR.path_join(leaf))
		var path: String = record.get("manifest_path", "") if record.get("manifest_path") is String else ""
		var checked := _read_game(path)
		if checked.problem.is_empty() and (checked.game.id != id or checked.identities != record.get("identities")):
			checked.problem = "登録したゲームと作品の識別子が一致しません。"
		if checked.problem.is_empty():
			result.append(checked.game)
		else:
			result.append({"id": id, "name": str(record.get("name", id)), "description": "", "background": "",
					"icon": "", "music_path": "", "factions": [], "scenarios": [], "manifest_path": path, "problem": checked.problem})
	return result


static func _read_game(path: String) -> Dictionary:
	if path.is_empty() or not path.is_absolute_path() or not FileAccess.file_exists(path):
		return {"problem": "登録したゲームの設定ファイルが見つかりません：%s" % path}
	var raw := _read_dictionary(path)
	if raw.get("format") != "vahren-game" or raw.get("version") != 1 or not raw.get("id") is String or not valid_game_id(raw.id):
		return {"problem": "ゲームの形式・版・識別子を確認してください。"}
	var checked := _inspect(raw, path.get_base_dir())
	if checked.problem.is_empty():
		checked.game.merge({"id": raw.id, "manifest_path": path, "problem": ""})
	return checked


static func _read_dictionary(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK or not json.data is Dictionary:
		return {}
	return json.data


# root が空なら作者が選んだ元ファイル、登録時は game.json からの相対参照を受け取る。
static func _inspect(raw: Dictionary, root: String) -> Dictionary:
	if not _named(raw) or not raw.get("description", "") is String:
		return {"problem": "ゲームの名前と説明を確認してください。"}
	var game := {"name": raw.name, "description": raw.get("description", ""), "factions": [], "scenarios": []}
	for key: String in MEDIA:
		var reference: Variant = raw.get(key, "")
		if not reference is String:
			return {"problem": "%sのファイル名を確認してください。" % MEDIA[key]}
		game[key] = ""
		if reference.is_empty():
			continue
		var absolute := _source_path(root, reference)
		if absolute.is_empty() or not FileAccess.file_exists(absolute):
			return {"problem": "%sのファイルが見つからないか、場所が正しくありません：%s" % [MEDIA[key], reference]}
		var extension := absolute.get_extension().to_lower()
		var allowed := ["wav", "ogg", "mp3"] if key == "music_path" else ["png", "jpg", "jpeg", "webp"]
		if extension not in allowed:
			return {"problem": "%sのファイル形式を確認してください：%s" % [MEDIA[key], reference]}
		game[key] = absolute
	if raw.has("music_loop_seconds"):
		var bounds: Variant = raw.music_loop_seconds
		if String(game.music_path).is_empty() or not AudioSettings.valid_loop_seconds(bounds):
			return {"problem": "タイトルBGMの曲とA/B点の秒数を確認してください。"}
		game.music_loop_seconds = [float(bounds[0]), float(bounds[1])]
	var roles := {}
	var role_rows: Variant = raw.get("factions")
	if not role_rows is Array or role_rows.is_empty():
		return {"problem": "ゲームで選べる勢力または人材を登録してください。"}
	for role: Variant in role_rows:
		if not _identified(role) or role.get("kind") not in ["faction", "person"] or roles.has(role.id):
			return {"problem": "勢力・人材の名前、種類、IDの重複を確認してください。"}
		var entry := {"id": role.id, "name": role.name, "kind": role.kind}
		if role.has("color"):
			if not role.color is String or not Color.html_is_valid(role.color):
				return {"problem": "勢力・人材「%s」の色を確認してください。" % role.name}
			entry.color = role.color
		game.factions.append(entry)
		roles[role.id] = role.kind
	var scenario_rows: Variant = raw.get("scenarios")
	if not scenario_rows is Array or scenario_rows.is_empty():
		return {"problem": "シナリオを1件以上登録してください。"}
	var documents := []
	var identities := {}
	var used_roles := {}
	for row: Variant in scenario_rows:
		if not _identified(row) or identities.has(row.id) or not row.get("source") is String:
			return {"problem": "シナリオの名前、ファイル、IDの重複を確認してください。"}
		var source := _source_path(root, row.source)
		var doc := Document.new()
		if source.is_empty() or not FileAccess.file_exists(source) or doc.open(source) != OK:
			return {"problem": "シナリオ「%s」を開けません：%s　%s" % [row.name, row.source, doc.problem]}
		var identity: Variant = doc.data.get(Assets.WORK_ID, "")
		if not root.is_empty() and (doc.data.get("portable_assets") != 1 or not Assets.valid_work_id(identity)):
			return {"problem": "シナリオ「%s」の配布用作品IDを確認してください。" % row.name}
		if not root.is_empty():
			var asset_problem := _packaged_asset_problem(source)
			if not asset_problem.is_empty():
				return {"problem": "シナリオ「%s」：%s" % [row.name, asset_problem]}
		identities[row.id] = identity
		var problem := _mapping_problem(row, roles, doc.data, used_roles)
		if not problem.is_empty():
			return {"problem": "シナリオ「%s」：%s" % [row.name, problem]}
		documents.append(doc)
		var entry := {"id": row.id, "name": row.name, "source": source,
				"factions": row.get("factions", {}).duplicate(), "persons": row.get("persons", {}).duplicate()}
		if not root.is_empty():
			entry["work_id"] = identity
		game.scenarios.append(entry)
	for id: String in roles:
		if not used_roles.has(id):
			return {"problem": "勢力・人材「%s」に対応するシナリオを選んでください。" % id}
	return {"problem": "", "game": game, "documents": documents, "identities": identities}


# シナリオの元の参照は、本体に同梱の素材か、その作品と一緒に運んだ素材だけにする。
static func _packaged_asset_problem(source: String) -> String:
	var data := _read_dictionary(source)
	for ref in Assets._references(data):
		var path: String = ref.path
		if path.begins_with(Assets.PREFIX):
			if _source_path(source.get_base_dir(), path.trim_prefix("./")).is_empty():
				return "%s の素材は作品フォルダー内に置いてください。" % ref.label
		else:
			var built_in := path.trim_prefix("res://")
			if built_in.is_absolute_path() or built_in.contains(":") or ".." in built_in.replace("\\", "/").split("/"):
				return "%s の素材に別の場所への参照があります。" % ref.label
	return ""


static func _mapping_problem(row: Dictionary, roles: Dictionary, scenario: Dictionary, used: Dictionary) -> String:
	var factions := {}
	for faction in scenario.factions:
		if not faction.get("neutral", false) and not faction.get("dormant", false):
			factions[faction.id] = true
	var count := 0
	for field: String in ["factions", "persons"]:
		var links: Variant = row.get(field, {})
		if not links is Dictionary:
			return "操作する勢力・人材の対応を確認してください。"
		var kind := "faction" if field == "factions" else "person"
		var targets := {}
		for id: Variant in links:
			var target: Variant = links[id]
			if not id is String or roles.get(id) != kind or not target is String or targets.has(target):
				return "勢力・人材「%s」の種類や操作対象の重複を確認してください。" % str(id)
			var playable: bool = factions.has(target) if field == "factions" else target in scenario.get("person_starts", [])
			if not playable:
				return "開始できる%sが見つかりません：%s" % ["勢力" if field == "factions" else "人材", target]
			targets[target] = true
			used[id] = true
			count += 1
	return "" if count > 0 else "操作する勢力か人材を選んでください。"


static func _named(row: Variant) -> bool:
	return row is Dictionary and row.get("name") is String and not row.name.strip_edges().is_empty()


static func _identified(row: Variant) -> bool:
	return _named(row) and row.get("id") is String and not row.id.strip_edges().is_empty()


static func _source_path(root: String, reference: String) -> String:
	if root.is_empty():
		return ProjectSettings.globalize_path(reference).replace("\\", "/").simplify_path() if reference.is_absolute_path() else ""
	if reference.is_empty() or reference.is_absolute_path() or reference.contains("\\") or reference.contains(":"):
		return ""
	var directory := DirAccess.open(root)
	for part in reference.split("/", true):
		if directory == null or not part.is_valid_filename() or part != part.strip_edges() or part.ends_with(".") \
				or directory.is_link(root.path_join(part)):
			return ""
		root = root.path_join(part)
		directory = DirAccess.open(root) if DirAccess.dir_exists_absolute(root) else null
	return root


# 書き出しのために作れたフォルダーだけを引き受け、リンクをたどらず片付ける。
static func _remove_new_folder(folder: String) -> void:
	var directory := DirAccess.open(folder)
	if directory == null:
		return
	directory.include_hidden = true
	directory.list_dir_begin()
	var leaf := directory.get_next()
	while not leaf.is_empty():
		var child := folder.path_join(leaf)
		if directory.current_is_dir() and not directory.is_link(child):
			_remove_new_folder(child)
		else:
			DirAccess.remove_absolute(child)
		leaf = directory.get_next()
	directory.list_dir_end()
	DirAccess.remove_absolute(folder)
