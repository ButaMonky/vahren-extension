# 同じ名の二人をIDで割り当てた会話を保存し、通常の戦略で途中の行から再開する。
extends "res://tests/editor_chapter_battlefield.gd"

const EventEditor := preload("res://scripts/strategy/scenario_event_editor.gd")
const StoryFlow := preload("res://scripts/strategy/scenario_event.gd")
const PAGES := ["まず明かりを消してください。", "東の門を開けます。", "舟を出す合図を待ちます。"]


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	_bridge = root.get_node("Bridge")
	_folder = ProjectSettings.globalize_path("user://dialogue-pages-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(_folder)
	var document := Authoring.new()
	document.data = Loader.load_json(WORK).duplicate(true)
	for person: Dictionary in document.data.persons:
		if person.id in ["mio", "toki"]:
			person.name = "見張り"
	document.data.intro_events = {"ferrymen": "night"}
	document.data.events = [{"id": "night", "name": "灯りの合図", "start": "talk", "nodes": [
		{"id": "talk", "kind": "dialogue", "speaker": "水門番", "text": "古い挨拶", "next": "legacy"},
		{"id": "legacy", "kind": "dialogue", "speaker": "船頭", "text": "綱をほどこう。", "next": "end"},
		{"id": "end", "kind": "end", "text": "夜の渡しを始めた。"}]}]
	_invalid_lines(document.data.events[0])
	if await _edit_pages(document.data):
		var path := _folder.path_join("灯りの合図.json")
		for person: Dictionary in document.data.persons:
			if person.id == "mio":
				person.name = "東門のミオ"
			elif person.id == "toki":
				person.name = "舟番のトキ"
		var reopened := Authoring.new()
		if _check(document.save(path) == OK and reopened.open(path) == OK,
				"配役した二人の名前を変え、作品を通常のシナリオとして保存・再読込"):
			await _play_pages(reopened.data)
	if _owns_quick_save and FileAccess.file_exists(_bridge.save_path(0)):
		DirAccess.remove_absolute(_bridge.save_path(0))
	_bridge.core = null
	_remove_tree(_folder)
	print("戦略会話の話し手と台詞の行　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


func _invalid_lines(chapter: Dictionary) -> void:
	_check(StoryFlow.validate(chapter).is_empty(), "台詞行を持たない既存の会話を読める")
	for invalid: Variant in ["台詞", [], [3], [{"text": 3}], [{"speaker": 3, "text": "あ"}], [{"person": 3, "text": "あ"}]]:
		var copy := chapter.duplicate(true)
		copy.nodes[0].lines = invalid
		_check(not StoryFlow.validate(copy).is_empty(), "壊れた台詞行を拒む " + str(invalid))


func _edit_pages(work: Dictionary) -> bool:
	var editor := EventEditor.new()
	editor.scenario = work
	root.add_child(editor)
	editor.select_node(0)
	await process_frame
	var ok := _author_pages(editor, work.events[0].nodes[0])
	if ok:
		var snap := OS.get_environment("VAHREN_DIALOGUE_CAPTURE")
		if not snap.is_empty() and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			_check(root.get_texture().get_image().save_png(snap) == OK, "話者と台詞の編集画面を記録")
	editor.queue_free()
	await process_frame
	return ok


func _author_pages(editor: Node, node: Dictionary) -> bool:
	var legacy := editor.find_child("ScenarioDialogueFreeName", true, false) as LineEdit
	if not _check(legacy != null and legacy.text == "水門番" and _page_text(editor) == "古い挨拶",
			"既存の一人会話を最初の台詞として開く"): return false
	if not _check(_edit_words(editor, PAGES[0]) and _free_speaker(editor, "夜番"),
			"自由な話し手と一行目の本文を入力"): return false
	if not _check(_press(editor, "台詞を足す") and _person(editor, "toki") and _edit_words(editor, PAGES[2]),
			"同名の二人からトキを選び、舟番の台詞を入力"): return false
	if not _check(_press(editor, "台詞を足す") and _person(editor, "mio") and _edit_words(editor, PAGES[1]),
			"同名のもう一人のミオを選び、東門の台詞を入力"): return false
	if not _check(_press(editor, "上へ") and _rows(editor, 3, 1) and _page_text(editor) == PAGES[1],
			"台詞を上げ、選択もミオの台詞についていく"): return false
	if not _check(_press(editor, "下へ") and _rows(editor, 3, 2) and _press(editor, "上へ"),
			"下へ動かしてから元の順に戻す"): return false
	if not _check(_press(editor, "台詞を足す") and _person(editor, "mio") and _person(editor, "")
			and _free_speaker(editor, "鐘守") and _edit_words(editor, "削除する台詞"),
			"人材から自由な話し手に戻す"): return false
	if not _check(node.lines[3].get("person", "") == "" and node.lines[3].speaker == "鐘守"
			and _press(editor, "この台詞を外す"), "自由な名前にした行の人材指定が消え、最後の行を外せる"): return false
	var picker := editor.find_child("ScenarioDialogueRows", true, false) as OptionButton
	picker.select(1)
	picker.item_selected.emit(1)
	var ids: Array = node.lines.map(func(line: Dictionary): return line.get("person", ""))
	var words: Array = node.lines.map(func(line: Dictionary): return line.text)
	return _check(ids == ["", "mio", "toki"] and words == PAGES and _rows(editor, 3, 1)
			and _page_text(editor) == PAGES[1], "台詞の順序と各人材IDが一致し、選び直しても編集対象が正しい")


func _page_text(editor: Node) -> String:
	var body := editor.find_child("ScenarioDialogueLineText", true, false) as TextEdit
	return body.text if body != null else ""


func _edit_words(editor: Node, words: String) -> bool:
	var body := editor.find_child("ScenarioDialogueLineText", true, false) as TextEdit
	if body == null: return false
	body.text = words
	body.text_changed.emit()
	return true


func _free_speaker(editor: Node, value: String) -> bool:
	var field := editor.find_child("ScenarioDialogueFreeName", true, false) as LineEdit
	if field == null: return false
	field.text = value
	field.text_changed.emit(value)
	return true


func _rows(editor: Node, count: int, selected: int) -> bool:
	var pick := editor.find_child("ScenarioDialogueRows", true, false) as OptionButton
	return pick != null and pick.item_count == count and pick.selected == selected


func _person(editor: Node, id: String) -> bool:
	var pick := editor.find_child("ScenarioDialoguePerson", true, false) as OptionButton
	if pick != null:
		for i in pick.item_count:
			if pick.get_item_metadata(i) == id:
				pick.select(i)
				pick.item_selected.emit(i)
				return true
	return false


func _play_pages(work: Dictionary) -> void:
	if not _check(not FileAccess.file_exists(_bridge.save_path(0)), "空いているクイックセーブ枠で開始"): return
	_owns_quick_save = true
	var game := await _title()
	game._workshop_scenario = work
	game._open_title()
	if not _check(_press(game.dialog, "渡し守　（", true), "渡し守を選び、本編の開始イベントへ"): return
	await process_frame
	var view: Node = game._story_view
	if not _check(_visible_line(view, "夜番", PAGES[0]), "一行目の自由な名前と台詞を表示"): return
	var checkpoint := {}
	view.changed.connect(func(state: Dictionary): checkpoint.assign(state))
	if not _check(_next_line(view) and _visible_line(view, "東門のミオ", PAGES[1])
			and checkpoint.get("dialogue_index") == 1 and checkpoint.get("node") == "talk",
			"次へ進むとIDに対応する現在のミオの名を表示し、場面内の行番号を通知"): return
	_key(KEY_F5)
	if not _check(FileAccess.file_exists(_bridge.save_path(0)), "会話の二行目でF5保存"): return
	game = await _title()
	if not _check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true),
			"タイトルの続きからクイックセーブを開く"): return
	await process_frame
	view = game._story_view
	if not _check(_visible_line(view, "東門のミオ", PAGES[1]), "途中保存した二行目で再開"): return
	if not _check(_next_line(view) and _visible_line(view, "舟番のトキ", PAGES[2]),
			"三行目は別の人材IDに対応するトキの最新名と台詞を表示"): return
	var snap := OS.get_environment("VAHREN_DIALOGUE_PLAY_CAPTURE")
	if not snap.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(snap) == OK, "本編で再開した会話を記録")
	if not _check(_next_line(view) and view.flow.current_id == "legacy" and _visible_line(view, "船頭", "綱をほどこう。"),
			"最終行を終えて、旧形式の一人会話を表示"): return
	_check(_next_line(view) and view.flow.current_id == "end", "旧形式の会話は一回の次へで結末へ進む")


func _visible_line(view: Node, speaker: String, words: String) -> bool:
	if not is_instance_valid(view): return false
	var name_label := view.find_child("ScenarioDialogueSpeaker", true, false) as Label
	var text_label := view.find_child("ScenarioDialogueText", true, false) as Label
	return name_label != null and name_label.is_visible_in_tree() and name_label.text == speaker \
			and text_label != null and text_label.is_visible_in_tree() and text_label.text == words


func _next_line(view: Node) -> bool:
	var button := view.find_child("ScenarioDialogueNext", true, false) as Button
	if button == null or button.disabled or not button.is_visible_in_tree(): return false
	button.pressed.emit()
	return true
