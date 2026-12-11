# #1207：演出参照の上限超過で通常保存が止まったとき、作者が選んで修復用の下書きを別に保存し、
# 正常版を変えずに作業内容を残す。下書きは通常の読み込み・ゲーム登録・配布で拒否され、
# 制作の［開く…］でだけ開いて直し、通常の作品として名前を付けて保存できる。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Registration := preload("res://scripts/strategy/game_registration_editor.gd")
const Package := preload("res://scripts/strategy/portable_game.gd")
const SAMPLE := "res://data/strategy/wanderer_snow_trial.json"
const BUNDLED := "res://data/strategy/scenario.json"
const CHAIN := "repair_chain"
const EDITED_NAME := "直した作品名"
const EDITED_LINE := "直した台詞：峠の雪は深い。"
const LATER_NAME := "さらに直した作品名"

var _passed := 0
var _failed := 0
var _folder := ""


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + label)
	return ok


func _run() -> void:
	_folder = ProjectSettings.globalize_path("user://repair-draft-%d" % Time.get_ticks_usec())
	for part in ["work", "other", "export", "loose"]:
		DirAccess.make_dir_recursive_absolute(_folder.path_join(part))
	var normal := _folder.path_join("work/シナリオ.json")
	var draft_path := _folder.path_join("work/シナリオ.下書き.json")
	if _check(_write_work(normal, "吹雪を越えて"), "4階層の参照を持つ正常版を通常保存できる"):
		await _scenario(normal, draft_path)
	await _bundled_scenario()
	_check_refuse_normal_file()
	_remove_tree(_folder)
	print("修復用の下書き保存　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


func _scenario(normal: String, draft_path: String) -> void:
	var original := FileAccess.get_sha256(normal)
	var editor: Control = Editor.new()
	root.add_child(editor)
	await process_frame
	editor._load(normal)
	await process_frame
	_check(editor._path == normal and editor.doc.draft.is_empty() and not editor._draft_row.visible
		and not String(editor._title_label.text).contains("下書き"), "正常版を開いた直後は下書きの段を出さない")

	# 作品名・台詞の変更と、参照を5階層にする変更を同時に入れる。
	editor.doc.data.name = EDITED_NAME
	_dialogue(editor.doc.data).text = EDITED_LINE
	_deepen(editor.doc.data)
	editor.mark_dirty()
	editor._quick_save()
	await process_frame
	_check(FileAccess.get_sha256(normal) == original and not FileAccess.file_exists(draft_path),
		"通常保存は検査で止まり、正常版を変えず、下書きも勝手には作らない")
	_check(String(editor._status.text).contains("階層") and editor._draft_row.visible
		and editor._draft_button.is_visible_in_tree() and editor._draft_button.text.contains("下書きとして別に保存"),
		"保存拒否の案内と一緒に［修復用の下書きとして別に保存…］を出す")
	_check(editor._dirty, "保存できなかった間は未保存のまま")

	editor._draft_button.pressed.emit()
	await process_frame
	_check(FileAccess.get_sha256(normal) == original, "下書き保存でも正常版のSHAは変わらない")
	var envelope := _read(draft_path)
	var content: Dictionary = envelope.get("data", {})
	_check(envelope.get("format") == Document.DRAFT_FORMAT and envelope.get("version") == 1
		and envelope.get("source") == "シナリオ.json" and envelope.get("source_sha256") == original
		and envelope.get("name") == EDITED_NAME and not String(envelope.get("saved_at", "")).is_empty()
		and String(envelope.get("problem", "")).contains("階層"),
		"下書きは別の形式名で、元の作品・作品名・保存日時・問題を持つ")
	_check(content.get("format") == "vahren-strategy" and content.get("name") == EDITED_NAME
		and _dialogue(content).get("text") == EDITED_LINE and _ref_target(content, "n5") == "n6",
		"下書きに作品名・台詞・問題の参照まで全部残る")
	_check(editor._path == draft_path and not editor._dirty and editor.doc.draft.get("path") == draft_path
		and String(editor._title_label.text).contains("下書きを編集中") and String(editor._title_label.text).contains("シナリオ.json"),
		"下書き保存後は、下書きを編集中と画面で分かる")

	_check_strict_rejects(draft_path)

	# 下書き編集中：検査が通らない間は［保存］も配布も通常の作品を書かない。
	var draft_hash := FileAccess.get_sha256(draft_path)
	var dialogs_before := _file_dialogs(editor).size()
	editor._quick_save()
	await process_frame
	_check(FileAccess.get_sha256(draft_path) == draft_hash and FileAccess.get_sha256(normal) == original
		and _file_dialogs(editor).size() == dialogs_before and DirAccess.get_files_at(_folder.path_join("work")).size() == 2,
		"下書きでは［保存］が正常版にも下書きにも勝手に書かない")
	_check(String(editor._status.text).contains("通常の作品としては保存できません")
		and editor._draft_button.text == "下書きに上書き保存" and editor._draft_row.visible,
		"検査が通らない理由と、下書きへの再保存の案内を出す")
	editor._save(_folder.path_join("work/別名.json"), true)
	_check(not FileAccess.file_exists(_folder.path_join("work/別名.json")), "検査が通らないと名前を付けても通常保存できない")
	editor._export_portable_folder(_folder.path_join("export"))
	_check(DirAccess.get_directories_at(_folder.path_join("export")).is_empty(), "検査が通らない下書きは作品として書き出せない")

	editor.doc.data.name = LATER_NAME
	editor.mark_dirty()
	editor._draft_button.pressed.emit()
	await process_frame
	_check(_read(draft_path).get("data", {}).get("name") == LATER_NAME and _read(draft_path).get("source") == "シナリオ.json"
		and FileAccess.get_sha256(normal) == original and not editor._dirty,
		"検査が通らない間は、同じ下書きへ再保存でき、元の作品名の記録も保つ")

	# 試遊から戻っても下書き扱いを保つ。
	var session: Dictionary = editor.work_session()
	var returned: Control = Editor.new()
	returned.initial_data = editor.doc.data.duplicate(true)
	returned.initial_session = session
	root.add_child(returned)
	await process_frame
	_check(not returned.doc.draft.is_empty() and returned._path == draft_path
		and String(returned._title_label.text).contains("下書きを編集中"), "試遊から戻っても下書きを編集中のまま")
	returned.queue_free()

	await _check_overwrite_confirm(editor, normal, draft_path, original)
	await _check_other_work(editor)

	# 制作の［開く…］で下書きを開き直し、問題を直して通常の作品として保存する。
	editor._load(draft_path)
	await process_frame
	_check(not editor.doc.draft.is_empty() and editor.doc.data.name == LATER_NAME and _ref_target(editor.doc.data, "n5") == "n6"
		and String(editor._status.text).contains("元の作品：シナリオ.json") and String(editor._status.text).contains(LATER_NAME),
		"制作の開くで下書きを開け、元の作品と作品名を表示する")
	_fix(editor.doc.data)
	editor.mark_dirty()
	draft_hash = FileAccess.get_sha256(draft_path)
	editor._draft_button.pressed.emit()
	await process_frame
	_check(FileAccess.get_sha256(draft_path) == draft_hash and String(editor._status.text).contains("下書きは不要"),
		"検査が通るようになったら下書きには再保存しない")
	editor._save(draft_path, true)
	_check(FileAccess.get_sha256(draft_path) == draft_hash and Document.is_draft_file(draft_path),
		"下書きのファイルに通常の作品を上書きしない")
	editor._quick_save()
	await process_frame
	var chooser: FileDialog = _file_dialogs(editor).back() if not _file_dialogs(editor).is_empty() else null
	if not _check(chooser != null and chooser.current_file == "シナリオ.json"
			and chooser.current_dir.simplify_path() == _folder.path_join("work").simplify_path()
			and FileAccess.get_sha256(normal) == original,
			"検査が通れば［保存］は名前を付けて保存の窓を出し、既定は元の正常版"):
		editor.queue_free()
		return
	chooser.file_selected.emit(normal)
	await process_frame
	var reopened := Document.new()
	_check(reopened.open(normal) == OK and reopened.data.name == LATER_NAME and _dialogue(reopened.data).get("text") == EDITED_LINE
		and reopened.draft.is_empty(), "直した作品は通常の作品として厳格に開ける")
	_check(editor.doc.draft.is_empty() and editor._path == normal and not editor._dirty and not editor._draft_row.visible
		and not String(editor._title_label.text).contains("下書き") and FileAccess.get_sha256(draft_path) == draft_hash,
		"通常の作品として保存した後は下書きの表示を外し、下書きファイルは残す")
	var registration: Window = Registration.new()
	root.add_child(registration)
	await process_frame
	_check(registration.add_scenario(normal).is_empty() and registration._scenarios.size() == 1,
		"直した通常の作品はゲーム登録の候補に入る")
	registration.queue_free()
	editor.queue_free()
	await process_frame


# 通常の厳格読み込み・ゲーム登録の候補・配布書き出しは、下書きを形式名で拒否する。
func _check_strict_rejects(draft_path: String) -> void:
	var strict := Document.new()
	_check(strict.open(draft_path) == ERR_INVALID_DATA and strict.problem.contains("制作の下書き"),
		"通常の厳格読み込みは下書きを拒否し、制作の［開く…］を案内する")
	_check(strict.open(draft_path, true, true) == ERR_INVALID_DATA, "制作用の緩い検査でも下書きの指定なしでは開かない")
	var registration: Window = Registration.new()
	root.add_child(registration)
	await process_frame
	var problem: String = registration.add_scenario(draft_path)
	_check(problem.contains("制作の下書き") and registration._scenarios.is_empty(), "ゲーム登録の候補に下書きを入れない")
	registration.queue_free()
	var game := {"name": "下書きの試験", "description": "", "factions": [{"id": "knights", "kind": "faction", "name": "王国"}],
		"scenarios": [{"id": "snow", "name": "峠", "source": draft_path, "factions": {"knights": "blue"}, "persons": {}}]}
	var exported := Package.export_game(_folder.path_join("export"), game)
	_check(String(exported.problem).contains("制作の下書き") and DirAccess.get_directories_at(_folder.path_join("export")).is_empty(),
		"配布書き出しは下書きを拒否し、書きかけを残さない")


# 正常版から新しく下書きを作るとき、既にある下書きは確認してから上書きする。
func _check_overwrite_confirm(editor: Control, normal: String, draft_path: String, original: String) -> void:
	editor._load(normal)
	await process_frame
	_check(editor.doc.draft.is_empty() and editor._path == normal, "正常版を開き直すと下書き扱いを外す")
	_deepen(editor.doc.data)
	editor.doc.data.name = "上書き確認の試験"
	editor.mark_dirty()
	editor._quick_save()
	await process_frame
	var kept := FileAccess.get_sha256(draft_path)
	editor._draft_button.pressed.emit()
	await process_frame
	var confirm := editor.get_node_or_null("StrategyRepairDraftOverwrite") as ConfirmationDialog
	_check(confirm != null and FileAccess.get_sha256(draft_path) == kept, "同名の下書きがあれば上書きの確認を出す")
	if confirm != null:
		confirm.canceled.emit()
		await process_frame
	_check(FileAccess.get_sha256(draft_path) == kept and FileAccess.get_sha256(normal) == original and editor._dirty,
		"確認をやめると既存の下書きも正常版も変えない")
	editor._draft_button.pressed.emit()
	await process_frame
	confirm = editor.get_node_or_null("StrategyRepairDraftOverwrite") as ConfirmationDialog
	if _check(confirm != null, "もう一度押すと確認が出る"):
		confirm.get_ok_button().pressed.emit()
		await process_frame
	_check(_read(draft_path).get("data", {}).get("name") == "上書き確認の試験" and FileAccess.get_sha256(normal) == original,
		"確認後は下書き同士だけを上書きする")
	# 以降の試験のため、元の下書きの内容（さらに直した作品名と台詞）に戻す。
	editor.doc.data.name = LATER_NAME
	_dialogue(editor.doc.data).text = EDITED_LINE
	editor.mark_dirty()
	editor._draft_button.pressed.emit()
	await process_frame


# 別作品の下書きを開いたときは、その作品名と元のファイルを示し、元の作品が後で変わったら知らせる。
func _check_other_work(editor: Control) -> void:
	var other := _folder.path_join("other/シナリオ.json")
	if not _check(_write_work(other, "別の作品"), "別作品の正常版を用意する"):
		return
	var other_doc := Document.new()
	other_doc.open(other)
	_deepen(other_doc.data)
	var other_draft := Document.draft_path_for(other)
	_check(other_doc.save_draft(other_draft, "シナリオ.json", FileAccess.get_sha256(other), "上限超過") == OK, "別作品の下書きを用意する")
	editor._load(other_draft)
	await process_frame
	var status := String(editor._status.text)
	_check(status.contains("作品名：別の作品") and not status.contains(LATER_NAME) and editor.doc.draft.get("path") == other_draft
		and not status.contains("変更されています"), "別作品の下書きは作品名で見分けられる")
	other_doc.open(other)
	other_doc.data.name = "別の作品（後で変更）"
	other_doc.save(other)
	editor._load(other_draft)
	await process_frame
	_check(String(editor._status.text).contains("変更されています"), "元の作品が下書きの後に変わっていれば知らせる")


# 同梱の見本は上書きせず、下書きの置き場所を窓で選ばせる。
func _bundled_scenario() -> void:
	var bundled := FileAccess.get_sha256(BUNDLED)
	var editor: Control = Editor.new()
	root.add_child(editor)
	await process_frame
	editor._load(BUNDLED)
	await process_frame
	_deepen(editor.doc.data)
	editor.mark_dirty()
	editor._quick_save()
	for dialog: FileDialog in _file_dialogs(editor):
		dialog.canceled.emit()
	await process_frame
	var before := _file_dialogs(editor).size()
	editor._draft_button.pressed.emit()
	await process_frame
	var chooser := editor.get_node_or_null("StrategyRepairDraftFile") as FileDialog
	var target := _folder.path_join("loose/見本の続き.下書き.json")
	if _check(chooser != null and _file_dialogs(editor).size() == before + 1 and chooser.current_file == "scenario.下書き.json",
			"同梱の見本では、下書きの保存先を名前を付けて選ばせる"):
		chooser.file_selected.emit(target)
		await process_frame
	_check(Document.is_draft_file(target) and FileAccess.get_sha256(BUNDLED) == bundled
		and _read(target).get("source") == "scenario.json", "選んだ場所に下書きを保存し、同梱の見本は変えない")
	editor.queue_free()
	await process_frame


# 下書きではない既存のファイルは、下書きの保存でも上書きしない。
func _check_refuse_normal_file() -> void:
	var normal := _folder.path_join("loose/普通の作品.json")
	_check(_write_work(normal, "普通の作品"), "上書きされてはいけない作品を用意する")
	var kept_hash := FileAccess.get_sha256(normal)
	var doc := Document.new()
	doc.open(normal)
	_deepen(doc.data)
	_check(doc.save_draft(normal, "", "", "上限超過") == ERR_ALREADY_EXISTS and FileAccess.get_sha256(normal) == kept_hash
		and doc.draft.is_empty(), "下書きの保存で正常な作品を上書きしない")


# 見本の作品に、4階層まで参照する演出の章を足して通常保存する。
func _write_work(path: String, title: String) -> bool:
	var doc := Document.new()
	if doc.open(SAMPLE) != OK:
		return false
	doc.data.name = title
	var nodes := []
	for index in range(1, 6):
		var shot := _leaf() if index == 5 else _referring("n%d" % (index + 1))
		nodes.append({"id": "n%d" % index, "title": "参照%d" % index, "kind": "shot", "shot": shot, "next": "n%d" % (index + 1) if index < 5 else "done"})
	nodes.append({"id": "done", "kind": "end", "text": "終わり"})
	doc.data.events.append({"id": CHAIN, "name": "入れ子の演出", "start": "n1", "nodes": nodes})
	return doc.save(path) == OK


# 一番奥の場面から、さらに別の場面を参照させて5階層にする。
func _deepen(data: Dictionary) -> void:
	var event := _chain(data)
	if event.is_empty():
		event = {"id": CHAIN, "name": "入れ子の演出", "start": "n1", "nodes": []}
		for index in range(1, 6):
			event.nodes.append({"id": "n%d" % index, "title": "参照%d" % index, "kind": "shot",
				"shot": _referring("n%d" % (index + 1)), "next": "n%d" % (index + 1)})
		event.nodes.append({"id": "done", "kind": "end", "text": "終わり"})
		var events: Array = data.get("events", [])
		events.append(event)
		data.events = events
	var nodes: Array = event.nodes
	var last: Dictionary = nodes.filter(func(node: Dictionary) -> bool: return node.id == "n5")[0]
	last.shot = _referring("n6")
	last.next = "n6"
	if not nodes.any(func(node: Dictionary) -> bool: return node.id == "n6"):
		nodes.insert(nodes.size() - 1, {"id": "n6", "title": "参照6", "kind": "shot", "shot": _leaf(), "next": "done"})
	assert(not Document.validate(data).is_empty())


# 一番奥の参照を外して4階層に戻す。
func _fix(data: Dictionary) -> void:
	var last: Dictionary = _chain(data).nodes.filter(func(node: Dictionary) -> bool: return node.id == "n5")[0]
	last.shot = _leaf()


func _chain(data: Dictionary) -> Dictionary:
	for event: Dictionary in data.get("events", []):
		if event.id == CHAIN:
			return event
	return {}


func _ref_target(data: Dictionary, node_id: String) -> String:
	for node: Dictionary in _chain(data).get("nodes", []):
		if node.id == node_id:
			for track: Dictionary in node.shot.tracks:
				if track.get("kind") == "composition":
					return String(track.shot_ref.node)
	return ""


func _dialogue(data: Dictionary) -> Dictionary:
	for event: Dictionary in data.events:
		if event.id == "snow":
			for node: Dictionary in event.nodes:
				if node.id == "arrive":
					return node
	return {}


func _referring(node: String) -> Dictionary:
	return {"duration": 2.0, "tracks": [{"id": "nest", "kind": "composition", "start": 0.0, "end": 2.0,
		"shot_ref": {"event": CHAIN, "node": node}}]}


func _leaf() -> Dictionary:
	return {"duration": 2.0, "tracks": [{"id": "caption-0", "kind": "text", "start": 0.0, "end": 2.0}]}


func _read(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


func _file_dialogs(editor: Node) -> Array:
	return editor.get_children().filter(func(child: Node) -> bool:
		return child is FileDialog and not child.is_queued_for_deletion())


func _remove_tree(path: String) -> void:
	for folder: String in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(folder))
	for file: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)
