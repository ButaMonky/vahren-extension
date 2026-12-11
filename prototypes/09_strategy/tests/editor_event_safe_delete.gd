# 戦略イベントの削除を、参照のある台本と消せる複製で確かめる。
extends "res://tests/check_battle_cutscene.gd"

const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const ORIGINAL := "opening_story"
const SURVIVOR := "last_story"
const FACTION_LABEL := "銀の連合"
const SURVIVOR_LABEL := "残る台本"
const END_LABEL := "町を去る結末"
const SHOT_LABEL := "町の灯り"


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var folder := ProjectSettings.globalize_path("user://event-safe-delete-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder)
	await _verify_editor(folder)
	_remove(folder)
	print("戦略イベントの安全な削除　成功 %d、失敗 %d" % [_passes, _fails])
	quit(int(_fails != 0))


func _scenario() -> Dictionary:
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	for side: Dictionary in data.factions:
		if side.id == "blue":
			side.name = FACTION_LABEL
	data.events = [
		{"id":ORIGINAL, "name":"元の台本", "start":"start", "nodes":[
			{"id":"start", "kind":"shot", "next":"leaf",
				"shot":{"duration":2.0, "tracks":[_reference("local", ORIGINAL)]}},
			{"id":"leaf", "kind":"shot", "next":"end",
				"shot":{"duration":2.0, "tracks":[]}},
			{"id":"end", "kind":"end", "text":"元の終わり"}]},
		{"id":SURVIVOR, "name":SURVIVOR_LABEL, "start":"start", "nodes":[
			{"id":"start", "title":SHOT_LABEL, "kind":"shot", "next":"end",
				"shot":{"duration":2.0, "tracks":[{"id":"caption", "kind":"caption", "start":0.0, "end":2.0,
					"properties":{"text":"店の灯りがともる"}}]}},
			{"id":"end", "title":END_LABEL, "kind":"end", "text":"町で夜を明かした"}]},
	]
	data.intro_events = {}
	return data


func _reference(id: String, event: String) -> Dictionary:
	return {"id":id, "kind":"composition", "start":0.0, "end":2.0,
		"shot_ref":{"event":event, "node":"leaf"}}


func _verify_editor(folder: String) -> void:
	var map := Editor.new()
	map.initial_data = _scenario()
	root.add_child(map)
	await process_frame
	map._open_events()
	var events: Control = map.get_child(map.get_child_count() - 1)
	var delete := events.find_child("StoryDeleteEvent", true, false) as Button
	if _check(delete != null, "選択中のイベントを削除するボタンがある"):
		var edits := [0]
		events.edited.connect(func(): edits[0] += 1)
		_references(events, delete)
		_check(edits[0] == 0, "参照により断った操作は作品に変更を通知しない")
		var capture := OS.get_environment("VAHREN_EVENT_DELETE_CAPTURE")
		if not capture.is_empty():
			await process_frame
			await RenderingServer.frame_post_draw
			_check(root.get_texture().get_image().save_png(capture) == OK, "参照元が表示されたイベント編集画面を記録する")
		if await _delete_copy(events, delete, edits):
			await _save_and_play(map, folder)
			await _empty_and_add(events, delete)
	map.queue_free()
	await process_frame


# 参照を一つずつ置き、どの参照元が削除を止めるかを確認する。
func _references(events: Control, delete: Button) -> void:
	var project: Dictionary = events.scenario
	var other: Dictionary = project.events[1]
	project.intro_events.blue = ORIGINAL
	_blocked(events, delete, [FACTION_LABEL], "勢力の開始に使う台本には勢力名を示す")
	project.intro_events.erase("blue")
	# #1268：本人として開始できる人材の開始時の章も削除を止める。
	var hero_id := "hero_1268"
	project["persons"] = project.get("persons", []) + [{"id": hero_id, "name": "試験の主人公"}]
	project["person_starts"] = [hero_id]
	project["person_intro_events"] = {hero_id: ORIGINAL}
	_blocked(events, delete, ["試験の主人公", "開始時の章"], "人材の開始時の章に使う台本は削除を断り、人材名を示す")
	project.erase("person_intro_events")
	project.erase("person_starts")
	project.persons.pop_back()
	other.next_event = ORIGINAL
	_blocked(events, delete, [SURVIVOR_LABEL], "別イベント共通の次章には元のイベント名を示す")
	other.erase("next_event")
	other.nodes[1].next_event = ORIGINAL
	_blocked(events, delete, [SURVIVOR_LABEL, END_LABEL], "結末だけの次章にはイベント名と結末名を示す")
	other.nodes[1].erase("next_event")
	var tracks: Array = other.nodes[0].shot.tracks
	tracks.append(_reference("direct", ORIGINAL))
	_blocked(events, delete, [SURVIVOR_LABEL, SHOT_LABEL], "別イベントの演出に直接参照があると削除を断る")
	tracks.pop_back()
	tracks.append({"id":"nested", "kind":"composition", "start":0.0, "end":2.0,
		"shot":{"duration":2.0, "tracks":[_reference("inline", ORIGINAL)]}})
	_blocked(events, delete, [SURVIVOR_LABEL, SHOT_LABEL], "埋め込んだ演出の中に参照があっても見つける")
	tracks.pop_back()


func _blocked(events: Control, delete: Button, names: Array[String], label: String) -> void:
	var before: Dictionary = events.scenario.duplicate(true)
	delete.pressed.emit()
	var message: String = events._status.text
	var named := names.all(func(part: String) -> bool: return part in message)
	_check(_dialog(events) == null and events.scenario == before and events.event_index == 0 and named, label)


func _delete_copy(events: Control, delete: Button, edits: Array) -> bool:
	var duplicate := events.find_child("StoryDuplicateEvent", true, false) as Button
	duplicate.pressed.emit()
	var project: Dictionary = events.scenario
	var copy: Dictionary = project.events[1]
	var copy_id: String = copy.id
	var before := project.duplicate(true)
	_check(copy.nodes[0].shot.tracks[0].shot_ref.event == copy_id, "複製に複製内の演出参照を作る")
	delete.pressed.emit()
	var dialog := _dialog(events)
	if not _check(dialog != null and dialog.get_ok_button().text == "削除", "複製内の参照だけなら確認の窓を開く"):
		return false
	dialog.canceled.emit()
	await process_frame
	_check(project == before and events.event_index == 1 and edits[0] == 1,
		"取り消しても複製、選択、変更通知の数を保つ")
	delete.pressed.emit()
	dialog = _dialog(events)
	if not _check(dialog != null, "取り消した操作はもう一度確認できる"):
		return false
	project.intro_events.blue = copy_id
	dialog.confirmed.emit()
	await process_frame
	_check(project.events == before.events and events.event_index == 1 and FACTION_LABEL in events._status.text
		and edits[0] == 1, "確認後に新しい参照が生じたときも、削除の確定で見つけて断る")
	project.intro_events.erase("blue")
	if not await _confirm(events, delete):
		return false
	return _check(project.events.size() == 2 and project.events[0] == before.events[0]
		and project.events[1] == before.events[2] and events.event_index == 1 and events.node_index == 0
		and edits[0] == 2, "確定で複製だけを消し、次に近いイベントとその最初の場面を選ぶ")


func _save_and_play(map: Control, folder: String) -> void:
	var reopened := Editor.Document.new()
	var path := folder.path_join("削除した作品.json")
	if not _check(map.doc.save(path) == OK and reopened.open(path) == OK
			and reopened.data.events.size() == 2 and reopened.data.events[1].id == SURVIVOR,
			"削除を保存して開き直し、残したイベントを読める"):
		return
	var player := Player.new()
	player.project = reopened.data
	root.add_child(player)
	if _check(player.begin(reopened.data.events[1], {}), "残した台本を再生できる"):
		player.set_process(false)
		var caption: Array = player._canvas._pose.captions
		_check(caption.size() == 1 and caption[0].pose.text == "店の灯りがともる"
			and _press(player, "次へ") and player.flow.current_id == "end",
			"削除後も残した台本の演出と結末に進める")
	player.queue_free()
	await process_frame


func _empty_and_add(events: Control, delete: Button) -> void:
	if not await _confirm(events, delete):
		return
	_check(events.scenario.events.size() == 1 and events.event_index == 0
		and events.scenario.events[0].id == ORIGINAL,
		"末尾のイベントを消したときは手前を選ぶ")
	if not await _confirm(events, delete):
		return
	var duplicate := events.find_child("StoryDuplicateEvent", true, false) as Button
	var duplicate_scene := events.find_child("StoryDuplicateScene", true, false) as Button
	_check(events.scenario.events.is_empty() and events.event_index == -1 and events.node_index == -1
		and delete.disabled and duplicate.disabled and duplicate_scene.disabled,
		"最後のイベントを削除すると選択を外し、対象が要るボタンが使えなくなる")
	_check(_press(events, "イベントを足す") and events.scenario.events.size() == 1
		and events.event_index == 0 and events.node_index == 0 and not delete.disabled,
		"空になった作品にも新しくイベントを作れる")


func _confirm(events: Control, delete: Button) -> bool:
	delete.pressed.emit()
	var dialog := _dialog(events)
	if not _check(dialog != null, "参照がないイベントには削除の確認を出す"):
		return false
	dialog.confirmed.emit()
	await process_frame
	return true


func _dialog(events: Control) -> ConfirmationDialog:
	return events.find_child("ConfirmDeleteEvent", true, false) as ConfirmationDialog
