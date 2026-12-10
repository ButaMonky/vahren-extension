# 勢力編集、章の下見と、通常の戦略・戦闘を一つの作品で確かめる。
extends SceneTree

const Authoring := preload("res://scripts/strategy/scenario_authoring.gd")
const Factions := preload("res://scripts/strategy/scenario_faction_editor.gd")
const Events := preload("res://scripts/strategy/scenario_event_editor.gd")
const WORK := "res://data/strategy/lantern_uprising.json"
var passed := 0
var failed := 0


# オートロードの準備後に始める。
func _initialize() -> void:
	_run.call_deferred()


# 作者の設定と、最初の出撃までを確認する。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	var doc := Authoring.new()
	if _check(doc.open(WORK) == OK, "見本の作品を開く " + doc.problem):
		await _author(doc)
		await _play(doc.data)
	print("勢力成立の作者画面と実戦 成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed else 0)


# 開始時の欄と、Lua変更の下見を同じ作品で開く。
func _author(doc: Authoring) -> void:
	var faction := Factions.new()
	faction.document = doc
	root.add_child(faction)
	faction.popup_centered()
	await process_frame
	var list := faction.find_child("StrategyFactionList", true, false) as OptionButton
	list.select(2)
	list.item_selected.emit(2)
	var dormant := faction.find_child("StrategyFactionDormant", true, false) as CheckBox
	if _check(dormant != null and dormant.button_pressed, "勢力編集に途中登場の設定が残っている"):
		dormant.button_pressed = false
		_check(not doc.data.factions[2].has("dormant"), "チェックを外して開始時の勢力に戻せる")
		dormant.button_pressed = true
		_check(doc.data.factions[2].dormant, "再び途中登場に設定できる")
		var capture := OS.get_environment("VAHREN_DORMANT_CAPTURE")
		if not capture.is_empty():
			await process_frame
			await RenderingServer.frame_post_draw
			_check(faction.get_texture().get_image().save_png(capture) == OK, "作者画面を記録する")
	faction.queue_free()
	await process_frame
	var scratch := "user://lantern-uprising-check.json"
	var reopened := Authoring.new()
	_check(doc.save(scratch) == OK and reopened.open(scratch) == OK
		and reopened.data.factions[2].dormant, "作品を別名保存し、途中登場の設定を開き直す")
	var editor := Events.new()
	editor.scenario = doc.data
	root.add_child(editor)
	editor.select_node(1)
	await process_frame
	editor._play(true)
	_check(editor._preview != null and editor._preview.flow.current_id == "flag"
		and _has_text(editor._preview, "勢力登場の下見　灯台衆（本拠地 北岬の灯台）"),
		"章の下見で新勢力と本拠地を表示する")
	if editor._preview != null:
		editor._preview._advance()
		_check(editor._preview.flow.current_id == "watch", "下見で次の会話後も新しい領有先をLuaから読める")
	_check(doc.data.factions[2].dormant and doc.data.bases[1].owner == "coast", "下見が作品の開始状態を書き換えない")
	editor.queue_free()
	await process_frame


# タイトルから章を進め、新勢力からの通常出撃を受ける。
func _play(doc: Dictionary) -> void:
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game.set_process(false)
	game._workshop_scenario = doc
	game._open_title()
	if not _check(not _has_text(game.dialog, "灯台衆") and _press(game.dialog, "渡し守　（", true),
		"開始時は灯台衆を選べず、渡し守から章が始まる"):
		return
	var story: Node = game._story_view
	if not _check(story != null and story.flow.current_id == "news", "開始直後は決起前の会話"):
		return
	story._advance()
	story._advance()
	if not _check(story.flow.problem.is_empty() and story.flow.current_id == "watch" and _press(story, "閉じる"), "章の変更後に戦略地図へ戻る"):
		return
	_check(game.core.bases.tower.owner == "lanterns" and game.core.faction("lanterns").alive,
		"戦略地図の北岬を新勢力が領有する")
	var bridge := root.get_node("Bridge")
	var slot := 3000 + OS.get_process_id()
	while FileAccess.file_exists(bridge.save_path(slot)):
		slot += 1
	var saved: bool = bridge.save_game(slot)
	var reloaded: bool = saved and bridge.load_game(slot)
	if saved:
		DirAccess.remove_absolute(bridge.save_path(slot))
	if not _check(reloaded, "通常のセーブ枠から戦略を再開"):
		return
	game._after_load()
	var core = game.core
	if not _check(core.bases.tower.owner == "lanterns" and core.persons.toki.faction == "lanterns"
		and not core.turn_order.has("lanterns"), "保存後も当月の行動順と成立した勢力が残る"):
		return
	core.end_faction_turn()
	if not _check(core.current_faction() == "lanterns", "翌月の最初の番が灯台衆に回る"):
		return
	var attacking := false
	for i in 8:
		var action: Dictionary = core.cpu_next("lanterns")
		if action.type == "end":
			break
		game._cpu_step()
		if action.type == "attack":
			attacking = true
			break
	if not _check(attacking, "灯台衆のAIが補充後に初出撃を選ぶ"):
		return
	if not _check(_has_text(game.dialog, "攻め：灯台衆") and _press(game.dialog, "戦う（戦闘画面へ）"),
		"通常の編成画面に攻め手の灯台衆が載る"):
		return
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	_check(battle.sim.battle_person_state("toki") == "alive" and battle.sim.battle_person_state("mio") == "alive",
		"初出撃のトキと渡し守のミオが戦場にいる")
	battle.paused = false
	while battle.sim.tick < 90 and battle.sim.winner == -1:
		battle._process(battle.sim.dt)
	if not _check(battle.sim.winner >= 0 and battle.end_label.visible, "初出撃で通常の勝敗画面を確認"):
		return
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	Input.parse_input_event(enter)
	await scene_changed
	_check(current_scene.core.faction("lanterns").alive and current_scene.core.persons.toki.faction == "lanterns",
		"決着後も戦略地図で灯台衆と人材が残る")


# 画面上のボタンから製品の処理を起動する。
func _press(parent: Node, text: String, prefix := false) -> bool:
	for button in parent.find_children("*", "Button", true, false):
		if button.text == text or (prefix and button.text.begins_with(text)):
			button.pressed.emit()
			return true
	return false


# 表示されたラベルや選択肢を調べる。
func _has_text(parent: Node, text: String) -> bool:
	for child in parent.find_children("*", "", true, false):
		if child is Label or child is Button:
			if text in child.text:
				return true
	return false


# 成功と失敗を実行器へ返す。
func _check(ok: bool, line: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + line)
	return ok
