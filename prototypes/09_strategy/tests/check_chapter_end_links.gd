# 章の結末から別の章へ進む設定を、作者の画面とプレイの両方で確かめる。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Author := preload("res://scripts/strategy/scenario_authoring.gd")
const Editor := preload("res://scripts/strategy/scenario_event_editor.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	data.events = [
		{"id": "first", "name": "はじまり", "start": "fight", "next_event": "legacy", "nodes": [
			{"id": "fight", "kind": "battle", "base": "workshop_city", "win": "win", "lose": "lose"},
			{"id": "win", "kind": "end", "text": "商人の街を守った"},
			{"id": "lose", "kind": "end", "text": "水路まで引いた"},
		]},
		_following("victory", "勝利の章", "win"),
		_following("retreat", "撤退の章", "lose"),
		{"id": "legacy", "name": "共通の章", "start": "done", "nodes": [
			{"id": "done", "kind": "end", "text": "共通の結末"}]},
	]
	data.intro_events = {"blue": "first"}
	var editor := Editor.new()
	editor.scenario = data
	root.add_child(editor)
	editor.select_node(1)
	if not _check(_pick(editor, "勝利の章"), "勝利の結末から次章を指定できる"):
		editor.queue_free()
		await process_frame
		_finish()
		return
	editor.select_node(2)
	_check(_pick(editor, "撤退の章"), "敗北の結末から異なる次章を指定できる")
	editor._play()
	if _check(_press(editor._preview, "敗北した場合") and _press(editor._preview, "閉じる"),
			"作者の下見で敗北から次の章へ進む"):
		var preview = editor._preview
		_check(preview != null and preview.flow.current_id == "correct" and preview.flow.context.battle == "lose",
			"下見で前の章の勝敗をLuaから読める")
	editor._close_preview()
	_check(_pick(editor, "この結末で終える") and data.events[0].nodes[2].get("next_event") == "",
		"作者の画面で共通の次章を使わずに終える設定ができる")
	_check(_pick(editor, "イベント共通の設定を使う") and not data.events[0].nodes[2].has("next_event"),
		"共通の次章に戻すと結末の個別設定を外す")
	_pick(editor, "撤退の章")
	var snapshot := OS.get_environment("VAHREN_CHAPTER_CAPTURE")
	if not snapshot.is_empty():
		await process_frame
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(snapshot) != OK:
			_check(false, "章を選ぶ画面の画像を書き出す")
	editor.queue_free()
	await process_frame

	var name := "user://chapter-links-%d.json" % Time.get_ticks_usec()
	var document := Author.new()
	document.data = data
	var restored := Author.new()
	_check(document.save(name) == OK and restored.open(name) == OK, "結末ごとの接続を保存し、開き直す")
	DirAccess.remove_absolute(name)
	if restored.data.is_empty():
		_finish()
		return
	data = restored.data
	_check(data.events[0].nodes[1].next_event == "victory" and data.events[0].nodes[2].next_event == "retreat",
		"勝敗の異なる行き先を読み戻す")
	var invalid := data.duplicate(true)
	invalid.events[0].nodes[1].next_event = "missing"
	_check(Author.validate(invalid).contains("win"), "存在しない行き先の場面を案内する")

	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game.set_process(false)
	game._workshop_scenario = data
	game._start_new("blue")
	_check(_resolve(game, true) and _at(game, "victory", "correct"), "通常の物語で勝つと勝利の章へ進む")
	_check(_press(game._story_view, "閉じる") and game._story_view == null, "次章の結末を閉じると戦略画面に戻る")
	game._open_story("first")
	_check(_resolve(game, false) and _at(game, "retreat", "correct"), "通常の物語で負けると撤退の章へ進む")

	game._close_story()
	var ending: Dictionary = game.core.scenario.events[0].nodes[2]
	ending.erase("next_event")
	game._open_story("first")
	_check(_resolve(game, false) and _at(game, "legacy", "done"), "旧データの共通の次章も開ける")

	game._close_story()
	ending.next_event = ""
	game._open_story("first")
	_check(_resolve(game, false) and game._story_view == null and game.core.story.is_empty(),
		"共通の次章があっても、指定してこの結末で終われる")
	_finish()


# 前の章で決まった勝敗を引き継いだ場合だけ本来の結末へ進む。
func _following(id: String, title: String, outcome: String) -> Dictionary:
	return {"id": id, "name": title, "start": "result", "nodes": [
		{"id": "result", "kind": "branch", "lua": "return battle_result() == '%s'" % outcome,
			"yes": "correct", "no": "wrong"},
		{"id": "correct", "kind": "end", "text": title},
		{"id": "wrong", "kind": "end", "text": "勝敗が引き継がれなかった"},
	]}


func _pick(editor: Control, value: String) -> bool:
	var picker := editor.find_child("EndingNextEvent", true, false) as OptionButton
	if picker != null:
		for i in picker.item_count:
			if picker.get_item_text(i) == value:
				picker.select(i)
				picker.item_selected.emit(i)
				return true
	return false


func _resolve(game: Node, won: bool) -> bool:
	if game._story_view == null:
		return false
	game._story_view.resolve_battle(won)
	return _press(game._story_view, "閉じる")


func _at(game: Node, event: String, node: String) -> bool:
	return game._story_view != null and game.core.story.event == event and game.core.story.node == node


func _press(parent: Node, label: String) -> bool:
	if parent == null:
		return false
	for button in parent.find_children("*", "Button", true, false):
		if button.text == label:
			button.pressed.emit()
			return true
	return false


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok


func _finish() -> void:
	print("結末ごとの次章　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))
