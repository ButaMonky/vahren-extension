# 章の資金と雇用条件を下見し、通常の編成と出撃まで確かめる。
extends SceneTree

const Authoring := preload("res://scripts/strategy/scenario_authoring.gd")
const Events := preload("res://scripts/strategy/scenario_event_editor.gd")
const WORK := "res://data/strategy/harbor_supply.json"
var passed := 0
var failed := 0


# オートロードの準備後に始める。
func _initialize() -> void:
	_run.call_deferred()


# 下見、保存、補充、出撃を通す。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	var doc := Authoring.new()
	if _check(doc.open(WORK) == OK, "見本の作品を開く " + doc.problem):
		await _condition_trial(doc.data)
		await _incomplete_preview(doc.data)
		await _preview(doc.data)
		await _play(doc.data)
	print("章の資金と雇用の作者画面と実戦 成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed else 0)


# 初月の収入が入った状態は、条件だけ試した場合も章を流した場合と同じになる。
func _condition_trial(doc: Dictionary) -> void:
	var draft := doc.duplicate(true)
	var chapter: Dictionary = draft.events[0]
	chapter.nodes[3].lua = 'return faction_money("ferrymen") == 80'
	var editor := Events.new()
	editor.scenario = draft
	root.add_child(editor)
	editor.select_node(3)
	await process_frame
	var button := editor.find_child("ScenarioConditionCheck", true, false) as Button
	if _check(button != null, "条件を試すボタンを開く"):
		button.pressed.emit()
		_check(_has_text(editor, "成立 → 結末　leave") and not _has_text(editor, "不成立 →"),
			"条件だけ試す場合も初月の収入を含めた残高を読む")
	editor._play(true)
	_check(editor._preview != null and editor._preview.flow.current_id == "leave", "同じ条件を章の再生でも満たす")
	editor.queue_free()
	await process_frame


# 別の設定が足りない下書きには、資金が変わったという下見を出さない。
func _incomplete_preview(doc: Dictionary) -> void:
	var draft := doc.duplicate(true)
	draft.bases[0].x = "unset"
	var editor := Events.new()
	editor.scenario = draft
	root.add_child(editor)
	editor.select_node(1)
	await process_frame
	editor._play(true)
	_check(editor._preview != null and "作品全体の検査" in editor._preview.flow.problem,
		"未完成の作品では資金の下見を止める理由を表示する")
	editor.queue_free()
	await process_frame


# 作者の下見でも、その章の次の場面から更新された条件を読める。
func _preview(doc: Dictionary) -> void:
	var editor := Events.new()
	editor.scenario = doc
	root.add_child(editor)
	editor.select_node(1)
	await process_frame
	editor._play(true)
	if _check(editor._preview != null and editor._preview.flow.current_id == "ready", "作者のLua変更の下見を開始"):
		_check(_has_text(editor._preview, "渡し守 → 120 金") and _has_text(editor._preview, "港の番兵 → 許可"),
			"下見に資金と雇用の変更が出る")
		editor._preview._advance()
		_check(editor._preview.flow.current_id == "leave", "下見の次の場面も変化した資金と雇用で分岐")
	editor.queue_free()
	await process_frame


# 章を経た状態を通常の保存から復元し、港の番兵を戦場に出す。
func _play(doc: Dictionary) -> void:
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game.set_process(false)
	game._workshop_scenario = doc
	game._open_title()
	if not _check(_press(game.dialog, "渡し守　（", true), "渡し守を選ぶ"):
		return
	var story: Node = game._story_view
	story._advance()
	story._advance()
	if not _check(story.flow.current_id == "leave" and _press(story, "閉じる"), "通常の章で資金と雇用の分岐を通る"):
		return
	var bridge := root.get_node("Bridge")
	var slot := 3000 + OS.get_process_id()
	while FileAccess.file_exists(bridge.save_path(slot)):
		slot += 1
	var saved: bool = bridge.save_game(slot)
	var reloaded: bool = saved and bridge.load_game(slot)
	if saved:
		DirAccess.remove_absolute(bridge.save_path(slot))
	if not _check(reloaded, "通常の保存枠から戦略を再開"):
		return
	game._after_load()
	game._open_hire("mio")
	var watch: Button
	var blocked := false
	for button: Button in game.dialog.find_children("*", "Button", true, false):
		if button.text.begins_with("港の番兵　"):
			watch = button
		if button.text.begins_with("歩兵　"):
			blocked = button.disabled
	if not _check(watch != null and not watch.disabled and blocked and _has_text(game.dialog, "お金 150"),
			"保存再開後の補充画面に資金と許可・禁止が反映される"):
		return
	var capture := OS.get_environment("VAHREN_ECONOMY_CAPTURE")
	if not capture.is_empty():
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "補充の画面を記録する")
	watch.pressed.emit()
	var core = game.core
	if not _check(core.persons.mio.troop == "harbor_watch" and core.faction("ferrymen").money < 150,
			"画面の補充操作で番兵に切り替わり、代金が減る"):
		return
	game._open_battle_dialog(core.make_attack(["mio"], "tower"), "attack", false)
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "通常の編成から出撃する"):
		return
	await scene_changed
	var battle := current_scene
	_check("harbor_watch" in battle.sim.type_ids, "戦場に補充した港の番兵がいる")


# 表示されたボタンの信号で製品の操作を実行する。
func _press(parent: Node, text: String, prefix := false) -> bool:
	for button in parent.find_children("*", "Button", true, false):
		if button.text == text or (prefix and button.text.begins_with(text)):
			button.pressed.emit()
			return true
	return false


# ラベルや選択肢から指定された表示を探す。
func _has_text(parent: Node, text: String) -> bool:
	for child in parent.find_children("*", "", true, false):
		if child is Label or child is Button:
			if text in child.text:
				return true
	return false


# 結果を集計する。
func _check(ok: bool, line: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + line)
	return ok
