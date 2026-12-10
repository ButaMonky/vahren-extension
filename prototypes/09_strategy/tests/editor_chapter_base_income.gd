# 再開発の下見から通常の戦闘に進み、戦略の手番と収入を確認する。
extends "res://tests/editor_chapter_battlefield.gd"

const Events := preload("res://scripts/strategy/scenario_event_editor.gd")


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	_bridge = root.get_node("Bridge")
	_bridge.settings["auto_battle_default"] = false
	var doc := Authoring.new()
	if _check(doc.open(WORK) == OK, "再開発の見本を開く " + doc.problem):
		await _preview_income(doc.data)
		await _play_income(doc.data)
	_bridge.core = null
	_bridge.battle_request.clear()
	_bridge.battle_result.clear()
	print("章の拠点収入の画面確認 成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


func _preview_income(doc: Dictionary) -> void:
	var editor := Events.new()
	editor.scenario = doc
	root.add_child(editor)
	editor.select_node(1)
	await process_frame
	editor._play(true)
	var preview := editor._preview
	if _check(preview != null and preview.flow.current_id == "ready", "再開発を作者画面で下見する"):
		_check(_has_text(preview, "拠点収入の下見　北岬の新市街 → +60 金／月")
			and _has_text(preview, "拠点収入の下見　港の倉 → -15 金／月"), "改名した街と維持費を結果として表示する")
		preview._advance()
		_check(preview.flow.current_id == "second" and doc.bases[0].income == 80,
			"下見も収入の条件を満たし、作品の初期値は変えない")
	editor.queue_free()
	await process_frame


func _play_income(doc: Dictionary) -> void:
	var game := await _title()
	game.set_process(false)
	game._workshop_scenario = doc
	game._open_title()
	if not _check(_press(game.dialog, "渡し守　（", true) and _press(game._story_view, "戦略地図へ"),
			"通常の章の最初の戦闘へ進む"):
		return
	var previous_total: int = game.core.income_of("ferrymen")
	var funds: int = game.core.faction("ferrymen").money
	var battle := await _sortie(game, "mio")
	if battle == null:
		return
	await _finish_sortie(battle)
	game = current_scene
	if not _check(_press(game.dialog, "閉じる [Esc]"), "最初の戦闘結果を閉じる"):
		return
	await process_frame
	await process_frame
	var story: Node = game._story_view
	if not _check(story != null and story.flow.current_id == "ready", "戦闘後に章の再開発が実行される"):
		return
	story._advance()
	if not _check(story.flow.current_id == "second" and _press(story, "戦略地図へ"), "収入を条件に次の場面へ分岐する"):
		return
	var slot := 3000 + OS.get_process_id()
	while FileAccess.file_exists(_bridge.save_path(slot)):
		slot += 1
	var saved: bool = _bridge.save_game(slot)
	var loaded: bool = saved and _bridge.load_game(slot)
	if saved:
		DirAccess.remove_absolute(_bridge.save_path(slot))
	if not _check(loaded, "街の再開発後のセーブを開く"):
		return
	game._after_load()
	game.set_process(false)
	game.on_map_click(game.base_pos("depot"), MOUSE_BUTTON_LEFT)
	_check(game.top_label.text.contains("収入 +%d／月" % (previous_total + 15))
		and game.base_info.text.contains("収入 -15"), "戦略の月収と倉の維持費が保存から復元される")
	game.on_map_click(game.base_pos("pass"), MOUSE_BUTTON_LEFT)
	_check(game.base_title.text == "北岬の新市街" and game.base_info.text.contains("収入 60")
		and game.core.faction("ferrymen").money == funds, "拠点欄は新名称と新収入になり、当月の残高は変わらない")
	var capture := OS.get_environment("VAHREN_BASE_INCOME_CAPTURE")
	if not capture.is_empty():
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "再開発後の戦略地図を記録する")
	var other: int = game.core.faction("coast").money
	if not _check(_press(game, "ターン終了 [Enter]") and game.core.current_faction() == "coast",
			"通常のターン終了ボタンで、再開発された街の所有者へ手番を渡す"):
		return
	_check(game.core.faction("coast").money == other + 150, "手番開始時に新市街の収入を含めて150金を受け取る")


func _has_text(parent: Node, text: String) -> bool:
	for child: Node in parent.find_children("*", "", true, false):
		if (child is Label or child is RichTextLabel) and text in child.text:
			return true
	return false
