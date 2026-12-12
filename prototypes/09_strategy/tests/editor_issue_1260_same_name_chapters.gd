# #1260：同じ表示名の次章候補を、選ぶ前と選んだ後の両方でIDで見分け、保存・再読込と下見でも正しい章へ進むか確かめる。
extends "res://tests/check_battle_cutscene.gd"

const EventEditor := preload("res://scripts/strategy/scenario_event_editor.gd")


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var folder := ProjectSettings.globalize_path("user://issue-1260-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder)
	await _verify(folder)
	_remove(folder)
	print("同名の次章を見分ける　成功 %d、失敗 %d" % [_passes, _fails])
	quit(int(_fails != 0))


# 序章と、表示名がどちらも「次章」で中身の違う2つのイベント。
func _scenario() -> Dictionary:
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	data.events = [
		{"id": "prologue", "name": "序章", "start": "talk", "nodes": [
			{"id": "talk", "kind": "dialogue", "speaker": "", "text": "旅立ち", "next": "ending"},
			{"id": "ending", "kind": "end", "text": "序章の終わり"}]},
		{"id": "east", "name": "次章", "start": "talk", "nodes": [
			{"id": "talk", "kind": "dialogue", "speaker": "", "text": "東の章", "next": "done"},
			{"id": "done", "kind": "end", "text": ""}]},
		{"id": "west", "name": "次章", "start": "talk", "nodes": [
			{"id": "talk", "kind": "dialogue", "speaker": "", "text": "西の章", "next": "done"},
			{"id": "done", "kind": "end", "text": ""}]},
		{"id": "side", "name": "外伝", "start": "talk", "nodes": [
			{"id": "talk", "kind": "dialogue", "speaker": "", "text": "外伝", "next": "done"},
			{"id": "done", "kind": "end", "text": ""}]},
	]
	data.intro_events = {"blue": "prologue"}
	return data


func _verify(folder: String) -> void:
	var map := Editor.new()
	map.initial_data = _scenario()
	root.add_child(map)
	await process_frame
	map._open_events()
	var events: Control = map.get_child(map.get_child_count() - 1)
	var project: Dictionary = map.doc.data
	events.select_event(0, 1)
	var ending := events.find_child("EndingNextEvent", true, false) as OptionButton
	var common := events.find_child("EventNextEvent", true, false) as OptionButton
	if not _check(ending != null, "結末の次章の欄がある"):
		map.queue_free()
		return
	var pickers: Array[OptionButton] = [ending]
	if _check(common != null, "イベント共通の次章の欄に名前が付いている"):
		pickers.append(common)
	for picker: OptionButton in pickers:
		var east := _item(picker, "east")
		var west := _item(picker, "west")
		_check(east >= 0 and west >= 0 and picker.get_item_text(east) != picker.get_item_text(west),
			"%s：同名の2候補を一覧の文字で見分けられる" % picker.name)
		_check(_item(picker, "外伝") >= 0 and picker.get_item_text(_item(picker, "外伝")) == "外伝",
			"%s：名前が重ならない候補にはIDを足さない" % picker.name)
	if not _check(common != null and _item(ending, "イベント共通の設定を使う") >= 0 and _item(ending, "この結末で終える") >= 0
		and _item(common, "なし") >= 0, "「イベント共通の設定を使う」「この結末で終える」「なし」は従来どおり選べる"):
		map.queue_free()
		return
	_pick(ending, "west")
	_check(project.events[0].nodes[1].get("next_event") == "west" and "west" in ending.text,
		"結末の次章に西を選ぶと、確定した表示でも西と分かる")
	_pick(common, "east")
	_check(project.events[0].get("next_event") == "east" and "east" in common.text,
		"イベント共通の次章に東を選ぶと、確定した表示でも東と分かる")
	# イベントの並びを入れ替えても、保存しているのはIDなので接続先は変わらない。
	var moved: Dictionary = project.events.pop_at(1)
	project.events.insert(2, moved)
	events.select_event(0, 1)
	ending = events.find_child("EndingNextEvent", true, false) as OptionButton
	common = events.find_child("EventNextEvent", true, false) as OptionButton
	_check(ending != null and "west" in ending.text and common != null and "east" in common.text
		and project.events[0].nodes[1].next_event == "west" and project.events[0].next_event == "east",
		"イベントの順序を変えても設定済みの次章と表示が変わらない")
	var path := folder.path_join("作業中.json")
	var reopened := Editor.Document.new()
	if _check(map.doc.save(path) == OK and reopened.open(path) == OK
		and reopened.data.events[0].nodes[1].get("next_event") == "west" and reopened.data.events[0].get("next_event") == "east",
		"保存して開き直しても結末は西、共通は東のまま"):
		await _preview_reaches_west(reopened.data)
	map.queue_free()
	await process_frame


# 開き直した作品で序章を冒頭から下見し、結末の後に西の章へ進むことを確かめる。
func _preview_reaches_west(data: Dictionary) -> void:
	var editor := EventEditor.new()
	editor.scenario = data
	root.add_child(editor)
	await process_frame
	editor.select_event(0)
	if _check(_press(editor, "冒頭から下見") and is_instance_valid(editor._preview), "開き直した序章を冒頭から下見"):
		_press(editor._preview, "次へ")
		_press(editor._preview, "閉じる")
		_check(is_instance_valid(editor._preview) and editor._preview._document.get("id") == "west"
			and editor._preview.flow.current_id == "talk", "下見の結末の後に西の章が始まる")
		editor._close_preview()
	editor.queue_free()
	await process_frame


# 文字に word を含む最初の項目の位置。
func _item(picker: OptionButton, word: String) -> int:
	for i in picker.item_count:
		if word in picker.get_item_text(i):
			return i
	return -1


# 作者がプルダウンから選んだときと同じ信号を送る。
func _pick(picker: OptionButton, word: String) -> void:
	var index := _item(picker, word)
	picker.select(index)
	picker.item_selected.emit(index)
