# 傭兵契約を作者画面と通常戦略で再現し、期限までの出撃と帰還を見る。
extends SceneTree

const Authoring := preload("res://scripts/strategy/scenario_authoring.gd")
const Events := preload("res://scripts/strategy/scenario_event_editor.gd")
const WORK := "res://data/strategy/ferry_mercenary.json"
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	var doc := Authoring.new()
	if _check(doc.open(WORK) == OK, "見本の作品を開く " + doc.problem):
		await _preview(doc.data)
		await _play(doc.data)
	print("傭兵契約の作者画面と実戦 成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed else 0)


func _preview(doc: Dictionary) -> void:
	var editor := Events.new()
	editor.scenario = doc
	root.add_child(editor)
	editor.select_node(1)
	await process_frame
	editor._play(true)
	if _check(editor._preview != null and editor._preview.flow.current_id == "signed",
			"作者画面で契約の場面を下見する"):
		_check(_has_text(editor._preview, "傭兵契約の下見　ナギ・渡し守（1か月）"),
			"下見に人材名・勢力名・期限が出る")
		editor._preview._advance()
		_check(editor._preview.flow.current_id == "ready" and doc.persons[-1].faction == "",
			"下見の分岐に契約を反映し、元作品では在野のまま")
	editor.queue_free()
	await process_frame


func _play(doc: Dictionary) -> void:
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game.set_process(false)
	game._workshop_scenario = doc
	game._open_title()
	if not _check(_press(game.dialog, "渡し守　（", true), "通常のタイトルで雇い主の勢力を選ぶ"):
		return
	var story: Node = game._story_view
	story._advance()
	story._advance()
	if not _check(story.flow.current_id == "ready" and _press(story, "閉じる"), "通常の章を通って契約が成立"):
		return
	var bridge := root.get_node("Bridge")
	var slot := 3000 + OS.get_process_id()
	while FileAccess.file_exists(bridge.save_path(slot)):
		slot += 1
	var saved: bool = bridge.save_game(slot)
	var reloaded: bool = saved and bridge.load_game(slot)
	if saved:
		DirAccess.remove_absolute(bridge.save_path(slot))
	if not _check(reloaded, "通常の戦略保存を開き直す"):
		return
	game._after_load()
	game.on_map_click(game.base_pos("port"), MOUSE_BUTTON_LEFT)
	var index := _roster_index(game.person_list, "nagi")
	if not _check(index >= 0 and "傭兵契約 残り1か月" in game.person_list.get_item_tooltip(index),
			"再開後の人材一覧で契約期限を確認できる"):
		return
	game.person_list.select(index)
	game._refresh_formation_selection()
	_check(_has_text(game._selected_formation_rows, "傭兵契約 残り1か月"), "選んだ部隊の欄にも期限が出る")
	var capture := OS.get_environment("VAHREN_MERCENARY_CAPTURE")
	if not capture.is_empty():
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "契約が残る人材欄を記録する")
	if not _check(_press(game, "出撃"), "契約した人材を選んで出撃を押せる"):
		return
	game.on_map_click(game.base_pos("tower"), MOUSE_BUTTON_LEFT)
	if not _check(game.dialog != null and _has_text(game.dialog, "ナギ") and _press(game.dialog, "戦う（戦闘画面へ）"),
			"契約した月に通常の編成確認から出撃する"):
		return
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	battle.paused = false
	_check(battle.sim.battle_person_state("nagi") == "alive", "契約中の人材と部隊が戦場に出る")
	while battle.sim.winner == -1 and battle.sim.tick < 100:
		battle._process(battle.sim.dt)
	if not _check(battle.sim.winner == 2, "3秒の時間切れで防衛側が勝つ"):
		return
	battle._back_to_strategy()
	await scene_changed
	game = current_scene
	game.set_process(false)
	var core = game.core
	_check(core.persons.nagi.base == "port" and core.persons.nagi.faction == "ferrymen"
		and core.persons.nagi.troops == 3, "当月の帰還では雇い主と兵数を維持する")
	var round: int = core.round_no
	while core.round_no == round:
		core.end_faction_turn()
	if game.dialog != null:
		game._close_dialog()
	game.on_map_click(game.base_pos("port"), MOUSE_BUTTON_LEFT)
	index = _roster_index(game.person_list, "nagi")
	_check(index >= 0 and "在野" in game.person_list.get_item_text(index)
		and "傭兵契約" not in game.person_list.get_item_tooltip(index)
		and core.persons.nagi.troops == 3, "翌月は同じ港の在野に戻り、兵数を維持する")


func _roster_index(list: ItemList, id: String) -> int:
	for index in list.item_count:
		if list.get_item_metadata(index) == id:
			return index
	return -1


func _press(parent: Node, text: String, prefix := false) -> bool:
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.is_visible_in_tree() and not button.disabled and (button.text == text or (prefix and button.text.begins_with(text))):
			button.pressed.emit()
			return true
	return false


func _has_text(parent: Node, text: String) -> bool:
	for child: Node in parent.find_children("*", "", true, false):
		if (child is Label or child is Button or child is RichTextLabel) and text in child.text:
			return true
	return false


func _check(ok: bool, line: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + line)
	return ok
