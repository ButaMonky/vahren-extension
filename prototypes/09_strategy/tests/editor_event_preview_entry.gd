# 勢力と開始場面を画面から切り替え、本番の進行とセーブを保ったまま分岐を下見する。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Editor := preload("res://scripts/strategy/scenario_event_editor.gd")

var passed := 0
var failed := 0
var edits := 0


func _initialize() -> void:
	_run.call_deferred()


# 本番の物語を冒頭で保存し、同じ作品をイベント編集画面に渡す。
func _run() -> void:
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	data.events = [
		{"id": "first", "name": "峠の検問", "start": "intro", "next_event": "second", "nodes": [
			{"id": "gate", "title": "通行する門を決める", "kind": "branch", "lua": "return faction_id() == 'blue'", "yes": "east", "no": "west"},
			{"id": "intro", "title": "番人の問い", "kind": "dialogue", "speaker": "番人", "text": "どちらから？", "next": "gate"},
			{"id": "east", "title": "東門へ", "kind": "end", "text": "東門へ"},
			{"id": "west", "title": "西門へ", "kind": "end", "text": "西門へ"}]},
		{"id": "second", "name": "峠の先", "start": "arrival", "nodes": [
			{"id": "arrival", "kind": "dialogue", "text": "到着", "next": "done"},
			{"id": "done", "kind": "end", "text": "完"}]},
	]
	data.intro_events = {"blue": "first", "red": "first"}
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game.set_process(false)
	game._workshop_scenario = data
	game._start_new("red")
	var bridge := root.get_node("Bridge")
	_check(game.core.player_faction() == "red" and game.core.story.node == "intro", "本番は赤で章の冒頭にいる")
	var slot := 1000 + OS.get_process_id()
	while FileAccess.file_exists(bridge.save_path(slot)):
		slot += 1
	if not _check(bridge.save_game(slot), "空いている試験スロットへ保存"):
		_finish()
		return
	var path: String = bridge.save_path(slot)
	var save_before := FileAccess.get_sha256(path)
	var core_before: Dictionary = game.core.to_dict().duplicate(true)
	var authored: Dictionary = game.core.scenario
	var authored_before := authored.duplicate(true)
	var editor := Editor.new()
	editor.scenario = authored
	editor.edited.connect(func(): edits += 1)
	root.add_child(editor)
	var menu := editor.find_child("PreviewFaction", true, false) as OptionButton
	if _check(menu != null, "下見用の勢力を選べる"):
		_check(menu.item_count == 2 and menu.get_selected_metadata() == "blue" and menu.get_item_metadata(1) == "red", "中立を除き先頭の勢力を初期選択")
		# 先頭行はLua条件。台本に保存された開始場面は2行目の会話。
		editor._nodes.select(0)
		editor._nodes.item_selected.emit(0)
		for index in menu.item_count:
			menu.select(index)
			menu.item_selected.emit(index)
			var faction: String = menu.get_selected_metadata()
			var expected := "east" if faction == "blue" else "west"
			for from_scene in [false, true]:
				var label := "選んだ場面から下見" if from_scene else "冒頭から下見"
				if not _check(_press(editor, label) and is_instance_valid(editor._preview), label + "を開始"):
					continue
				if not from_scene:
					_check(editor._preview.flow.current_id == "intro", "通常の下見は一覧の選択と独立して冒頭から")
					_press(editor._preview, "次へ")
				_check(editor._preview.flow.current_id == expected, "%sのLua条件で%sに到着" % [faction, expected])
				_press(editor._preview, "閉じる")
				_check(editor._preview != null and editor._preview.flow.current_id == "arrival"
					and editor._preview.flow.context.get("faction") == faction, "次章は自身の冒頭から同じ勢力で再生")
				editor._close_preview()
				await process_frame
		var capture := OS.get_environment("VAHREN_EVENT_PREVIEW_CAPTURE")
		if not capture.is_empty():
			await RenderingServer.frame_post_draw
			_check(root.get_texture().get_image().save_png(capture) == OK, "下見の操作画面を書き出す")
	_check(edits == 0 and authored == authored_before, "下見で開始場面・勢力設定・作品データを変更しない")
	_check(game.core.to_dict() == core_before and game.core.player_faction() == "red", "進行中の勢力と物語を維持")
	_check(FileAccess.get_sha256(path) == save_before, "保存スロットの内容がバイト単位で一致")
	_check(bridge.load_game(slot) and bridge.core.player_faction() == "red" and bridge.core.story.node == "intro",
		"保存を開き直しても本番は赤の冒頭にいる")
	DirAccess.remove_absolute(path)
	editor.queue_free()
	await process_frame
	_finish()


# ボタンの有効状態も含めて作者と同じ入口を使う。
func _press(parent: Node, label: String) -> bool:
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.text == label and button.is_visible_in_tree() and not button.disabled:
			button.pressed.emit()
			return true
	return false


# 失敗した確認だけを表示する。
func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok


func _finish() -> void:
	print("勢力と開始場面の下見　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))
