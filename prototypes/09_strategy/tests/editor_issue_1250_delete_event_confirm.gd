# #1250：イベントを丸ごと削除する確認窓に、名前・ID・場面の数を出し、同名のイベントを取り違えないか確かめる。
extends "res://tests/check_battle_cutscene.gd"


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var folder := ProjectSettings.globalize_path("user://issue-1250-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder)
	await _verify(folder)
	_remove(folder)
	print("イベント削除の確認で同名を見分ける　成功 %d、失敗 %d" % [_passes, _fails])
	quit(int(_fails != 0))


# 表示名がどちらも「次章」で、場面の数とIDが違う2つのイベント。
func _scenario() -> Dictionary:
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	data.events = [
		{"id": "prologue", "name": "序章", "start": "talk", "nodes": [
			{"id": "talk", "kind": "dialogue", "speaker": "", "text": "旅立ち", "next": "ending"},
			{"id": "ending", "kind": "end", "text": ""}]},
		{"id": "east", "name": "次章", "start": "talk", "nodes": [
			{"id": "talk", "kind": "dialogue", "speaker": "", "text": "東の章", "next": "more"},
			{"id": "more", "kind": "dialogue", "speaker": "", "text": "東の続き", "next": "done"},
			{"id": "done", "kind": "end", "text": ""}]},
		{"id": "west", "name": "次章", "start": "talk", "nodes": [
			{"id": "talk", "kind": "dialogue", "speaker": "", "text": "西の章", "next": "done"},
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
	var delete := events.find_child("StoryDeleteEvent", true, false) as Button
	events.select_event(1)
	delete.pressed.emit()
	var ask := _last(events)
	_check(ask != null and ask.dialog_text.contains("「次章」") and ask.dialog_text.contains("east")
		and ask.dialog_text.contains("3 個"), "東の確認窓に名前・ID・場面の数（3個）を出す")
	if ask != null:
		ask.canceled.emit()
	await process_frame
	_check(_ids(project) == ["prologue", "east", "west"], "取り消すと両方残る")
	events.select_event(2)
	delete.pressed.emit()
	ask = _last(events)
	_check(ask != null and ask.dialog_text.contains("west") and ask.dialog_text.contains("2 個")
		and not ask.dialog_text.contains("east"), "西の確認窓は西のIDと場面の数（2個）だけを出す")
	# 確認中に別のイベントへ移っても、確認に出したイベントだけを消す。
	events.select_event(1)
	if ask != null:
		ask.confirmed.emit()
	await process_frame
	_check(_ids(project) == ["prologue", "east"], "確認に出した西だけを削除する")
	# 参照元があるイベントは今までどおり確認窓を開かず、外す手順を示す。
	project.events[0].next_event = "east"
	events.select_event(1)
	delete.pressed.emit()
	_check(_last(events) == null and events._status.text.contains("序章") and _ids(project) == ["prologue", "east"],
		"次章として参照されているイベントは削除の確認を開かない")
	var path := folder.path_join("作業中.json")
	var reopened := Editor.Document.new()
	_check(map.doc.save(path) == OK and reopened.open(path) == OK
		and _ids(reopened.data) == ["prologue", "east"] and reopened.data.events[1].nodes.size() == 3,
		"保存して開き直しても東とその場面が残る")
	map.queue_free()
	await process_frame


func _ids(data: Dictionary) -> Array:
	return data.events.map(func(event: Dictionary) -> String: return event.id)


# 開いている削除の確認窓。閉じた窓は数えない。
func _last(events: Control) -> ConfirmationDialog:
	var found: ConfirmationDialog = null
	for child in events.get_children():
		if child is ConfirmationDialog and child.name == "ConfirmDeleteEvent" and not child.is_queued_for_deletion():
			found = child
	return found
