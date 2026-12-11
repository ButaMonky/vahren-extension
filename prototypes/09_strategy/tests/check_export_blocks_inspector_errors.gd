# #1399：作品の検査で「誤り」が1つでもあれば、制作の［作品を書き出す…］とゲーム登録の［書き出して登録］を止める。
# 「注意」だけなら止めない。作業用の保存は止めない。直せば同じ操作で書き出せる。同梱の見本は誤り0件。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Registration := preload("res://scripts/strategy/game_registration_editor.gd")
const Package := preload("res://scripts/strategy/portable_game.gd")
const Inspector := preload("res://scripts/strategy/scenario_project_inspector.gd")
const Catalog := preload("res://scripts/strategy/game_catalog.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const CITY := "res://data/strategy/city_workshop.json"
const UNION := "res://data/strategy/harbor_union.json"
const SAMPLES := "res://data/strategy"

var _passed := 0
var _failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var temp := ProjectSettings.globalize_path("user://export-blocks-errors-%d" % Time.get_ticks_usec())
	var parent := temp.path_join("配布")
	var games := temp.path_join("ゲーム")
	DirAccess.make_dir_recursive_absolute(parent)
	DirAccess.make_dir_recursive_absolute(games)
	var broken := _broken_scenario()
	var found := Inspector.inspect(broken)
	_check(_errors(found).size() == 2 and found.size() > 2, "試験の作品は誤り2件（所属勢力なし・選択肢のない場面）と注意を持つ")

	# 1. 制作の［作品を書き出す…］：最初の誤りの文と、ほかの件数を出して止める。
	var author := Editor.new()
	author.initial_data = broken
	root.add_child(author)
	var folder := parent.path_join("作品-誤り確認")
	author._export_portable_folder(parent)
	var status: String = author._status.text
	_check(not DirAccess.dir_exists_absolute(folder) and DirAccess.get_directories_at(parent).is_empty(), "誤りがあるとフォルダーを作らない")
	_check("書き出せません" in status and "所属勢力が見つかりません" in status, "最初の誤りの文を出す：" + status)
	_check("ほかにも1件" in status and "［作品の検査…］" in status, "ほかの誤りの件数と検査の案内を出す")
	_check(not status.contains("作品を書き出しました"), "成功表示を出さない")
	var work := temp.path_join("work.json")
	_check(author.doc.save(work) == OK and Document.new().open(work) == OK, "作業用の保存と再読込はできる")

	# 2. 所属勢力を直しても、選択肢のない場面の誤りだけで止まる。文に章・場面・直し方を含む。
	author.doc.data.persons[0].faction = broken.persons[1].faction
	author._export_portable_folder(parent)
	status = author._status.text
	_check(not DirAccess.dir_exists_absolute(folder) and "書き出せません" in status and "門の章" in status and "門の問い" in status
		and "ask" in status and "選択肢に文字を入れる" in status and not "ほかにも" in status, "選択肢のない場面だけでも止める：" + status)

	# 3. 次章が見つからない誤り（作業用の保存の検査でも止まる種類）も、検査の文で止める。
	author.doc.data.events[0].nodes[0].options[0].label = "東へ"
	author.doc.data.events[0]["next_event"] = "lost_chapter"
	author._export_portable_folder(parent)
	status = author._status.text
	_check(not DirAccess.dir_exists_absolute(folder) and "書き出せません" in status and "門の章" in status
		and "次章が見つかりません" in status, "次章が見つからない誤りでも止める：" + status)

	# 4. ゲーム登録の書き出し（共通の入口 export_game と、登録画面の［書き出して登録］）。
	var source := temp.path_join("broken.json")
	Document._write_document(source, broken)
	var draft := {"name": "誤り確認", "description": "", "factions": [{"id": "hero", "kind": "faction", "name": "青"}],
		"scenarios": [{"id": "gate", "name": "門", "source": source, "factions": {"hero": "blue"}, "persons": {}}]}
	var exported := Package.export_game(games, draft)
	_check(exported.path == "" and "シナリオ「門」" in String(exported.problem) and "所属勢力が見つかりません" in String(exported.problem)
		and "ほかにも1件" in String(exported.problem), "ゲームの書き出しも最初の誤りと件数を出して止める：" + String(exported.problem))
	_check(DirAccess.get_directories_at(games).is_empty(), "ゲームのフォルダーを作らない")
	var form := Registration.new()
	root.add_child(form)
	form._title_field.text = "誤り確認"
	_check(form.add_scenario(source).is_empty(), "登録画面に誤りのある作品を追加できる")
	for entry: Dictionary in form._role_inputs:
		if entry.row.kind == "faction" and entry.row.local_id == "blue":
			entry.id_field.text = "hero"
	var registered: Array[String] = []
	form.registered.connect(func(id: String): registered.append(id))
	_check(not form.submit(games) and "所属勢力が見つかりません" in form._problem.text and registered.is_empty()
		and DirAccess.get_directories_at(games).is_empty(), "［書き出して登録］も止まり、登録しない：" + form._problem.text)
	var choice_only := broken.duplicate(true)
	choice_only.persons[0].faction = broken.persons[1].faction
	Document._write_document(source, choice_only)
	exported = Package.export_game(games, draft)
	_check(exported.path == "" and "門の問い" in String(exported.problem) and "ask" in String(exported.problem)
		and DirAccess.get_directories_at(games).is_empty(), "ゲームの書き出しは選択肢のない場面だけでも止まる：" + String(exported.problem))

	# 5. 直すと通る。空の行が1つ残る（注意だけ）作品は止めない。
	author.doc.data.events[0].erase("next_event")
	var fixed := Inspector.inspect(author.doc.data)
	_check(_errors(fixed).is_empty() and not fixed.is_empty(), "直した作品は誤り0件・注意あり")
	author._export_portable_folder(parent)
	_check(FileAccess.file_exists(folder.path_join("シナリオ.json")) and author._status.text.contains("作品を書き出しました"),
		"直すと制作の書き出しが成功する")
	Document._write_document(source, author.doc.data)
	exported = Package.export_game(games, draft)
	_check(String(exported.problem).is_empty() and FileAccess.file_exists(exported.path), "直すとゲームの書き出しが成功する")
	author.queue_free()

	# 6. 注意だけの同梱見本（ほかの勢力の拠点にいる所属人材）も書き出せる。
	var union := Editor.new()
	union.initial_data = Loader.load_json(UNION)
	root.add_child(union)
	var union_issues := Inspector.inspect(union.doc.data)
	_check(_errors(union_issues).is_empty() and not union_issues.is_empty(), "潮路の盟約は注意だけ")
	union._export_portable_folder(parent)
	_check(union._status.text.contains("作品を書き出しました"), "注意だけの作品は書き出せる：" + union._status.text)
	union.queue_free()

	# 7. 同梱の見本（data/strategy の作品と、ゲーム一覧の同梱ゲーム）は誤り0件。
	_check_samples()

	form.free()
	await process_frame
	_remove(temp)
	print("検査の誤りで配布の書き出しを止める：成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


func _broken_scenario() -> Dictionary:
	var scenario: Dictionary = Loader.load_json(CITY)
	scenario.name = "誤り確認"
	scenario.events = [{"id": "gate", "name": "門の章", "start": "ask", "nodes": [
		{"id": "ask", "kind": "choice", "title": "門の問い", "text": "どの門へ？", "options": [_o(""), _o(" ")]},
		{"id": "done", "kind": "end", "text": "終わり"}]}]
	scenario.intro_events = {"blue": "gate"}
	scenario.persons[0].faction = "lost_faction"  # 所属勢力が見つからない（作業用の保存は通る誤り）
	return scenario


func _check_samples() -> void:
	var count := 0
	var paths: Array[String] = []
	for leaf in DirAccess.get_files_at(SAMPLES):
		if leaf.get_extension() == "json":
			paths.append(SAMPLES.path_join(leaf))
	for folder in DirAccess.get_directories_at(SAMPLES):
		if FileAccess.file_exists(SAMPLES.path_join(folder).path_join("scenario.json")):
			paths.append(SAMPLES.path_join(folder).path_join("scenario.json"))
	for path in paths:
		var raw: Variant = Loader.load_json(path)
		if not raw is Dictionary or not raw.has("bases"):
			continue  # 規則・技・序章だけのファイルは作品ではない（序章は下のゲーム一覧で調べる）
		var doc := Document.new()
		if not _check(doc.open(path) == OK, "見本を開ける " + path):
			continue
		var errors := _errors(Inspector.inspect(doc.data, doc._portable_root))
		_check(errors.is_empty(), "見本の誤り0件 %s %s" % [path, "" if errors.is_empty() else String(errors[0].message)])
		count += 1
	for game: Dictionary in Catalog.games():
		if Package.valid_game_id(String(game.id)):
			continue  # 利用者が登録したゲームは同梱の見本ではない
		for scenario: Dictionary in game.scenarios:
			var errors := _errors(Inspector.inspect(Catalog.load_scenario(game.id, scenario.id)))
			_check(errors.is_empty(), "同梱ゲームの誤り0件 %s/%s %s" % [game.id, scenario.id, "" if errors.is_empty() else String(errors[0].message)])
			count += 1
	_check(count >= 20, "同梱の見本を一通り調べた（%d件）" % count)


func _errors(found: Array[Dictionary]) -> Array:
	return found.filter(func(issue: Dictionary) -> bool: return Inspector.severity_of(issue) == "error")


func _o(label: String) -> Dictionary:
	return {"label": label, "value": "", "next": "done"}


func _remove(path: String) -> void:
	for folder in DirAccess.get_directories_at(path):
		_remove(path.path_join(folder))
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)


func _check(ok: bool, message: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", message)
	return ok
