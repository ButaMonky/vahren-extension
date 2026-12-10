# 作者画面で駐留上限を保存し、通常の移動と章での増枠を通す。
extends "res://tests/editor_chapter_battlefield.gd"

const Events := preload("res://scripts/strategy/scenario_event_editor.gd")


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	node_added.connect(_use_inner_file_dialog)
	_bridge = root.get_node("Bridge")
	_bridge.settings["auto_battle_default"] = false
	_folder = ProjectSettings.globalize_path("user://garrison-capacity-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(_folder)
	var doc := await _author_garrison()
	if not doc.is_empty():
		await _preview_capacity(doc)
		await _play_garrison(doc)
	_bridge.core = null
	_bridge.battle_request.clear()
	_bridge.battle_result.clear()
	_remove_tree(_folder)
	print("駐留上限の作者画面と通常戦略 成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


func _author_garrison() -> Dictionary:
	var game := await _title()
	_press(game.dialog, "戦略地図を作る")
	var editor := game.get_child(game.get_child_count() - 1)
	_press(editor, "開く…")
	_last_file(editor).file_selected.emit(WORK)
	await process_frame
	var depot: Dictionary = editor.doc.get_base("depot")
	_click(editor.map_canvas, editor.map_canvas.map_to_local(Vector2(depot.x, depot.y)))
	await process_frame
	var control := editor.find_child("StrategyBaseGarrisonCapacity", true, false) as SpinBox
	if not _check(control != null and control.value == 1, "倉の設定画面で1部隊の駐留上限を表示"):
		return {}
	control.value = 0
	_check(not depot.has("garrison_capacity"), "0を入れると無制限に戻る")
	control.value = 1
	_press(editor, "名前を付けて保存…")
	var file := _folder.path_join("倉の駐留上限.json")
	_last_file(editor).file_selected.emit(file)
	await process_frame
	var doc := Authoring.new()
	if not _check(doc.open(file) == OK and doc.get_base("depot").garrison_capacity == 1, "保存した作品で初期の駐留上限が一致"):
		return {}
	return doc.data


func _preview_capacity(doc: Dictionary) -> void:
	var editor := Events.new()
	editor.scenario = doc
	root.add_child(editor)
	await process_frame
	editor.select_node(1)
	editor._play(true)
	var preview := editor._preview
	if _check(preview != null and preview.flow.current_id == "ready", "作者画面で増枠を下見"):
		var shown := false
		for child: Node in preview.find_children("*", "Label", true, false):
			shown = shown or "駐留上限の下見　港の倉 → 2 部隊" in child.text
		_check(shown, "対象の拠点名と変更後の上限を表示")
	editor.queue_free()
	await process_frame


func _play_garrison(doc: Dictionary) -> void:
	var game := await _title()
	game.set_process(false)
	game._workshop_scenario = doc
	game._open_title()
	if not _check(_press(game.dialog, "渡し守　（", true) and _press(game._story_view, "戦略地図へ"),
			"通常戦略へ進む"):
		return
	game.on_map_click(game.base_pos("port"), MOUSE_BUTTON_LEFT)
	for i in game.person_list.item_count:
		if game.person_list.get_item_metadata(i) == "ren":
			game.person_list.select(i)
	game._refresh_formation_selection()
	if not _check(_press(game, "移動"), "レンの移動を選ぶ"):
		return
	game.on_map_click(game.base_pos("depot"), MOUSE_BUTTON_LEFT)
	game.on_map_click(game.base_pos("depot"), MOUSE_BUTTON_LEFT)
	_check(game.core.persons.ren.base == "depot" and game.base_info.text.contains("駐留 1 / 1 部隊（満員）"),
		"正常な移動で1部隊が入り、満員の駐留表示になる")
	game.on_map_click(game.base_pos("port"), MOUSE_BUTTON_LEFT)
	for i in game.person_list.item_count:
		if game.person_list.get_item_metadata(i) == "mio":
			game.person_list.select(i)
	game._refresh_formation_selection()
	if not _check(_press(game, "移動") and "depot" not in game._targets(), "満員の倉は次の移動先に出ない"):
		return
	game._on_button("move")
	var battle := await _sortie(game, "mio")
	if battle == null:
		return
	await _finish_sortie(battle)
	game = current_scene
	if not _check(_press(game.dialog, "閉じる [Esc]"), "戦闘結果を閉じる"):
		return
	await process_frame
	await process_frame
	var story: Node = game._story_view
	if not _check(story != null and story.flow.current_id == "ready", "再開発の台本が増枠を実行する"):
		return
	story._advance()
	if not _check(story.flow.current_id == "second" and _press(story, "戦略地図へ"), "増枠の条件を通って次の場面へ"):
		return
	var slot := 3000 + OS.get_process_id()
	while FileAccess.file_exists(_bridge.save_path(slot)):
		slot += 1
	var saved: bool = _bridge.save_game(slot)
	var loaded: bool = saved and _bridge.load_game(slot)
	if saved:
		DirAccess.remove_absolute(_bridge.save_path(slot))
	if not _check(loaded, "戦略を保存し、開き直す"):
		return
	game._after_load()
	game.on_map_click(game.base_pos("depot"), MOUSE_BUTTON_LEFT)
	_check(game.base_info.text.contains("駐留 1 / 2 部隊") and not game.base_info.text.contains("満員"),
		"再開後の通常画面で増枠と現在の部隊数を確認できる")
	var capture := OS.get_environment("VAHREN_GARRISON_CAPTURE")
	if not capture.is_empty():
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "増枠後の戦略画面を記録")
