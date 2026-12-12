# #1177：会話を演出に複製したあと、開き直しても元の会話と演出のどちらが遊ぶ流れにつながっているか見分けられるか確かめる。
# 本文は自動で上書きせず、作者が［クリック後］を付け替えたときだけ演出が流れに入ることも見る。
extends "res://tests/check_battle_cutscene.gd"


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var folder := ProjectSettings.globalize_path("user://issue-1177-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder)
	await _verify(folder)
	_remove(folder)
	print("会話の複製と再生ルート　成功 %d、失敗 %d" % [_passes, _fails])
	quit(int(_fails != 0))


func _scenario() -> Dictionary:
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	data.events = [{"id": "story", "name": "門の話", "start": "before", "nodes": [
		{"id": "before", "title": "前の会話", "kind": "dialogue", "speaker": "旅人", "text": "門を開けてくれ。", "next": "gate"},
		{"id": "gate", "title": "門の会話", "kind": "dialogue", "speaker": "門番", "text": "門は開かない。", "next": "done"},
		{"id": "done", "title": "結末", "kind": "end", "text": ""}]}]
	data.intro_events = {"blue": "story"}
	return data


func _verify(folder: String) -> void:
	var map := Editor.new()
	map.initial_data = _scenario()
	root.add_child(map)
	await process_frame
	map._open_events()
	var events: Control = map.get_child(map.get_child_count() - 1)
	events.select_event(0, 1)
	_check(_entrances(events).contains("「前の会話」の［クリック後］"), "元の会話に、前の会話の［クリック後］から進むと出す")
	var note := events.find_child("ScenarioDialogueCopyNote", true, false) as Label
	_check(note != null and note.text.contains("本文を別々に持ちます"), "会話の欄に、複製した演出と本文が別々だと書く")
	if not _check(_press(events, "会話を演出に複製…"), "会話を演出に複製する窓を開く"):
		map.queue_free()
		return
	var dialog := _last_window(events, "AcceptDialog") as AcceptDialog
	dialog.custom_action.emit("face")
	await process_frame
	var event: Dictionary = map.doc.data.events[0]
	if not _check(event.nodes.size() == 4 and event.nodes[2].kind == "shot", "顔の絵で演出に複製する"):
		map.queue_free()
		return
	var copy_id: String = event.nodes[2].id
	_check(events._status.text.contains("「前の会話」の［クリック後］"), "複製の直後に、今は元の会話へ進む入口を知らせる")
	event.nodes[1].text = "門を開けます。"
	var path := folder.path_join("作業中.json")
	_check(map.doc.save(path) == OK, "複製した作品を保存する")
	map.queue_free()
	await process_frame
	# 開き直した作品で、元の会話と演出のどちらが流れにあるかを見る。
	var reopened := Editor.new()
	var doc := Editor.Document.new()
	if not _check(doc.open(path) == OK, "保存した作品を開き直す"):
		return
	reopened.initial_data = doc.data
	root.add_child(reopened)
	await process_frame
	reopened._open_events()
	events = reopened.get_child(reopened.get_child_count() - 1)
	events.select_event(0, 1)
	_check(_entrances(events).contains("「前の会話」の［クリック後］") and _route(events).is_empty(),
		"開き直しても、元の会話が前の会話からつながっていると分かる")
	events.select_node(2)
	_check(_route(events).begins_with("⚠") and _entrances(events).is_empty(), "開き直しても、演出の複製はまだ流れにないと分かる")
	# 作者が前の会話の［クリック後］を演出へ付け替える。
	events.select_node(0)
	var picker := _picker_after(events._fields, "クリック後")
	if _check(picker != null, "前の会話の［クリック後］の欄がある"):
		for i in picker.item_count:
			if picker.get_item_text(i).contains("演出・"):
				picker.select(i)
				picker.item_selected.emit(i)
	event = reopened.doc.data.events[0]
	_check(event.nodes[0].next == copy_id and event.nodes[1].text == "門を開けます。", "付け替えても元の会話の本文は変えない")
	events.select_node(2)
	_check(_entrances(events).contains("「前の会話」の［クリック後］") and _route(events).is_empty(), "付け替えた演出が流れに入ったと分かる")
	events.select_node(1)
	_check(_route(events).begins_with("⚠"), "元の会話は流れから外れたと分かる")
	var shot_text := JSON.stringify(event.nodes[2].shot)
	_check(shot_text.contains("門は開かない。") and not shot_text.contains("門を開けます。"), "演出の字幕を元の会話の改稿で上書きしない")
	reopened.queue_free()
	await process_frame


# 選んでいる場面の入口の案内（出ていなければ空）。
func _entrances(events: Control) -> String:
	var label := events._fields.get_node_or_null(^"EventSceneEntrances") as Label
	return label.text if label != null and label.visible else ""


# 選んでいる場面のたどれない説明（出ていなければ空）。
func _route(events: Control) -> String:
	var label := events._fields.get_node_or_null(^"EventSceneRoute") as Label
	return label.text if label != null and label.visible else ""


# 見出しの直後にある選択欄。
func _picker_after(fields: Container, title: String) -> OptionButton:
	var children := fields.get_children()
	for i in children.size() - 1:
		if children[i] is Label and children[i].text == title and children[i + 1] is OptionButton:
			return children[i + 1]
	return null
