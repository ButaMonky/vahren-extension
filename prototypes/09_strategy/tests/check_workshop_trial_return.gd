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
