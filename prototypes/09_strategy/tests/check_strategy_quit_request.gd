extends SceneTree

var passed := 0
var failed := 0
var quits := 0


func _initialize() -> void:
	call_deferred("_run")


func _count_quit() -> void:
	quits += 1


func _dialog(editor: Node) -> ConfirmationDialog:
	return editor.get_node_or_null("StrategyQuitConfirm") as ConfirmationDialog


func _run() -> void:
	var script: Script = load("res://scripts/strategy/strategy_map_editor.gd")
	var editor = script.new()
	editor.quit_action = _count_quit
	root.add_child(editor)
	await process_frame
	_check(not auto_accept_quit, "編集中は自動終了を止める")
	var path := "user://quit_request_test.json"
	_check(editor.doc.save(path) == OK, "試験用に保存")
	editor._set_document(path)
	# 保存済み: 確認なしで終了へ進む
	editor.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await process_frame
	_check(quits == 1 and _dialog(editor) == null, "保存済みなら確認なしで終了")
	# 未保存（親画面）
	var base: Dictionary = editor.doc.data.bases[0]
	var old_name: String = base.name
	base.name = "未保存の名前"
	editor.mark_dirty()
	var hash_before := FileAccess.get_sha256(path)
	editor.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await process_frame
	_check(quits == 1 and _dialog(editor) != null, "未保存なら確認が出て終了しない")
	editor.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await process_frame
	_check(editor.get_children().filter(func(c): return c.name == "StrategyQuitConfirm").size() == 1, "確認は重ねて出さない")
	_dialog(editor).canceled.emit()
	await process_frame
	_check(quits == 1 and editor._dirty and editor.doc.data.bases[0].name == "未保存の名前", "やめるで編集を保持")
	# 捨てて終了: 旧ファイルは上書きしない
	editor.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await process_frame
	_dialog(editor).confirmed.emit()
	await process_frame
	_check(quits == 2 and FileAccess.get_sha256(path) == hash_before, "捨てて終了しても旧ファイルは同じ")
	# 保存して終了
	editor.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await process_frame
	_dialog(editor).custom_action.emit(&"save")
	await process_frame
	_check(quits == 3 and not editor._dirty, "保存して終了")
	_check(_saved_name(path) == "未保存の名前" and old_name != "未保存の名前", "保存したファイルを読み直すと内容が一致")
	# イベント編集画面を開いたまま
	editor._open_events()
	await process_frame
	var events = null
	for c in editor.get_children():
		if c is Control and c.has_method("select_event"):
			events = c
	_check(events != null, "イベント画面が開く")
	var before := quits
	editor.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await process_frame
	_check(quits == before + 1 and _dialog(editor) == null, "イベント画面を開いた保存済みの状態は確認なし")
	events.edit_state.other_dirty = true
	editor.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await process_frame
	_check(quits == before + 1 and _dialog(editor) != null, "イベント編集中の未保存でも確認が出る")
	_dialog(editor).canceled.emit()
	await process_frame
	_check(events.edit_state.is_dirty() and is_instance_valid(events), "取り消しでイベント編集も保持")
	events.edit_state.other_dirty = false
	# 保存して終了が失敗（書けない場所）: 終了せず、確認窓は開いたまま
	var good_path: String = editor._path
	editor._path = "user://no_such_dir/x.json"
	editor._disk_hash = ""  # 保存先を差し替える試験用（#1267: 指紋は保存先ごと）
	editor.mark_dirty()
	before = quits
	editor.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await process_frame
	_dialog(editor).custom_action.emit(&"save")
	await process_frame
	_check(quits == before and _dialog(editor) != null and _dialog(editor).visible and editor._dirty, "保存失敗なら終了せず確認窓は開いたまま")
	_dialog(editor).canceled.emit()
	await process_frame
	editor._path = good_path
	editor._disk_hash = FileAccess.get_sha256(good_path)
	# 人材窓が開いたまま（exclusive）でも確認が操作できる
	editor._save(good_path)
	editor._open_people()
	await process_frame
	var people_win := editor.get_children().filter(func(c): return c.has_method("_has_pending"))[0] as Window
	_check(people_win.visible and people_win.exclusive, "人材窓は exclusive で開く")
	editor.mark_dirty()
	editor.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await process_frame
	var qd := _dialog(editor)
	_check(qd != null and qd.visible and not qd.exclusive and people_win.visible and quits == before, "人材窓が開いていても確認が出る（人材窓は閉じない）")
	qd.canceled.emit()
	await process_frame
	# 人材の下書き（未反映）: 保存済みでも確認
	editor._save(good_path)
	people_win._begin_draft()
	people_win._draft.name = "下書き中"
	await process_frame
	_check(not editor._dirty and people_win._has_pending(), "下書きあり・保存済み")
	editor.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await process_frame
	_check(quits == before and _dialog(editor) != null, "人材の下書きがあれば確認が出る")
	_dialog(editor).canceled.emit()
	await process_frame
	people_win.hide()
	people_win.queue_free()
	await process_frame
	# [閉じる]の確認中に閉じる要求: 確認は一本化
	editor.mark_dirty()
	editor._close()
	await process_frame
	var closes: Array = editor.get_children().filter(func(c): return c is ConfirmationDialog and c.is_in_group("strategy_confirm_dialog") and not c.is_queued_for_deletion())
	_check(closes.size() == 1, "閉じる確認が出る")
	editor.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await process_frame
	closes = editor.get_children().filter(func(c): return c is ConfirmationDialog and not c.is_queued_for_deletion())
	_check(closes.size() == 1 and closes[0].name == "StrategyQuitConfirm", "閉じる確認中の終了要求は終了確認に一本化")
	editor.queue_free()
	await process_frame
	_check(auto_accept_quit, "エディターが消えたら自動終了へ戻る")
	print("passed=%d failed=%d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _saved_name(path: String) -> String:
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	return String(data.bases[0].name) if data is Dictionary else ""


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
