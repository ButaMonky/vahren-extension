extends SceneTree
# #1183：試遊の往復で、保存先と未保存の印を失わない。

var passed := 0
var failed := 0
const WORK := "user://check_1183_work.json"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var src := FileAccess.get_file_as_string("res://data/strategy/scenario.json")
	var f := FileAccess.open(WORK, FileAccess.WRITE)
	f.store_string(src)
	f.close()
	var game := (load("res://scenes/strategy.tscn") as PackedScene).instantiate()
	root.add_child(game)
	game.set_process(false)
	await process_frame

	# (a) 開いて名前を変え、保存せず試遊して戻る。
	var editor := await _open_editor(game)
	editor._load(WORK)
	_check(editor._path == WORK and not editor._dirty, "作品を開いた直後は未保存でない")
	editor.doc.data.name = "未保存の名前"
	editor.mark_dirty()
	_check(editor._dirty, "名前を変えると未保存")
	editor._play()
	_check(not is_instance_valid(editor) or editor.is_queued_for_deletion(), "試遊で制作画面が閉じる")
	await process_frame
	var back := await _open_editor(game)
	_check(back.doc.data.name == "未保存の名前", "戻っても変更が残る")
	_check(back._path == WORK, "戻っても保存先は元の作品")
	_check(back._dirty, "戻っても未保存の印が残る")

	# (c) 未保存のとき「標準のシナリオへ」。
	back.queue_free()
	await process_frame
	game._open_title()
	await process_frame
	var to_standard: Button = game.dialog.find_child("ToStandardScenario", true, false)
	_check(to_standard != null, "標準のシナリオへのボタンがある")
	to_standard.pressed.emit()
	await process_frame
	_check(game.dialog.find_child("DiscardMessage", true, false) != null, "未保存なら確認が出る")
	_check(not game._workshop_scenario.is_empty(), "確認中は作品を失わない")
	(game.dialog.find_child("DiscardCancel", true, false) as Button).pressed.emit()
	await process_frame
	_check(game._workshop_scenario.name == "未保存の名前" and bool(game._workshop_session.dirty), "やめると何も失わない")
	game.dialog.find_child("ToStandardScenario", true, false).pressed.emit()
	await process_frame
	(game.dialog.find_child("DiscardConfirm", true, false) as Button).pressed.emit()
	await process_frame
	_check(game._workshop_scenario.is_empty() and game._workshop_session.is_empty(), "戻ると作品と引き継ぎを捨てる")

	# (b) 保存済みで往復すると未保存にならない。(d) 保存して開き直す。
	editor = await _open_editor(game)
	editor._load(WORK)
	editor.doc.data.name = "保存した名前"
	editor.mark_dirty()
	editor._save(WORK)
	_check(not editor._dirty, "保存すると未保存でない")
	editor._play()
	await process_frame
	back = await _open_editor(game)
	_check(back._path == WORK and not back._dirty, "保存済みで往復しても未保存にならない")
	back._load(WORK)
	_check(back.doc.data.name == "保存した名前", "保存して開き直すと内容が一致")
	_check(game._workshop_session.dirty == false, "保存済みの引き継ぎは未保存なし")
	game._open_title()
	await process_frame
	game.dialog.find_child("ToStandardScenario", true, false).pressed.emit()
	await process_frame
	_check(game.dialog.find_child("DiscardMessage", true, false) == null and game._workshop_scenario.is_empty(),
		"保存済みなら確認なしで標準へ戻る")

	# (e) 試遊から戻って保存し、閉じて開き直すと、保存済みの最新で未保存の印が付かない。
	editor = await _open_editor(game)
	editor._load(WORK)
	editor.doc.data.name = "二度目の名前"
	editor.mark_dirty()
	editor._play()
	await process_frame
	back = await _open_editor(game)
	_check(back._dirty and bool(game._workshop_session.dirty), "戻った直後は未保存")
	back.doc.data.name = "保存後の名前"
	back._save(WORK)
	back._close()
	await process_frame
	_check(game._workshop_scenario.name == "保存後の名前" and not bool(game._workshop_session.dirty), "閉じると引き継ぎが最新の保存内容になる")
	var reopened := await _open_editor(game)
	_check(reopened.doc.data.name == "保存後の名前" and not reopened._dirty, "開き直しても未保存の印が付かない")
	reopened.queue_free()
	await process_frame

	# (f) 未保存の引き継ぎは、どの入口でも確認なしに捨てない。
	for entry: String in ["city", "builtin_file", "builtin", "catalog", "system_title"]:
		await _make_dirty_handoff(game)
		var before := String(game._workshop_scenario.name)
		game._open_title()
		await process_frame
		_enter(game, entry)
		await process_frame
		_check(game.dialog.find_child("DiscardMessage", true, false) != null, entry + "：未保存なら確認が出る")
		_check(String(game._workshop_scenario.name) == before and bool(game._workshop_session.dirty), entry + "：確認中は何も変わらない")
		(game.dialog.find_child("DiscardCancel", true, false) as Button).pressed.emit()
		await process_frame
		_check(String(game._workshop_scenario.name) == before and bool(game._workshop_session.dirty), entry + "：残すを選ぶと何も変わらない")
		game._open_title()
		await process_frame
		_enter(game, entry)
		await process_frame
		(game.dialog.find_child("DiscardConfirm", true, false) as Button).pressed.emit()
		await process_frame
		_check(not bool(game._workshop_session.get("dirty", false)) and String(game._workshop_scenario.get("name", "")) != before, entry + "：捨てて進むで初めて破棄される")
		game.core = null
		root.get_node("Bridge").core = null
		root.get_node("Bridge").game_profile = ""

	DirAccess.remove_absolute(WORK)
	root.get_node("Bridge").core = null
	game.free()
	await process_frame
	print("試遊往復の保存状態　成功 %d、失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _open_editor(game: Node) -> Control:
	game._open_strategy_workshop()
	await process_frame
	return game.get_child(game.get_child_count() - 1)


func _check(ok: bool, failure: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(failure)
		print("失敗: ", failure)


# 未保存の印つきの引き継ぎを作る。
func _make_dirty_handoff(game: Node) -> void:
	var ed := await _open_editor(game)
	ed._load(WORK)
	ed.doc.data.name = "未保存の見本前"
	ed.mark_dirty()
	ed._play()
	await process_frame


func _enter(game: Node, entry: String) -> void:
	var bridge := root.get_node("Bridge")
	match entry:
		"city": game._open_city_workshop()
		"builtin_file": game._open_builtin_story_file(game.HARBOR_CAMPAIGN)
		"builtin": game._open_builtin_story(game._workshop_scenario.duplicate(true).merged({"name": "別作品"}, true))
		"catalog":
			bridge.game_profile = "standard"
			game._start_catalog_scenario("standard", {"id": "standard", "name": "標準", "faction": ""})
		"system_title":
			bridge.game_profile = "standard"
			game._system_item("title")
