# #1191：場面を複製した直後と、別の場面から戻ったときに、複製がまだどこからも進まないことと、つなぐ欄を画面で知らせるか確かめる。
# 片方の選択肢だけを複製へつなぎ、保存・再読込と再生で元と複製を区別できることも確かめる。
extends "res://tests/check_battle_cutscene.gd"

const Player := preload("res://scripts/strategy/scenario_event_view.gd")


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var folder := ProjectSettings.globalize_path("user://issue-1191-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder)
	await _verify(folder)
	_remove(folder)
	print("複製した場面の案内　成功 %d、失敗 %d" % [_passes, _fails])
	quit(int(_fails != 0))


# 二択の両方が同じ「灯り」の演出へ進む短い台本。
func _scenario() -> Dictionary:
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	var lamp := {"duration": 1.0, "tracks": [
		{"id": "title", "kind": "text", "start": 0.0, "end": 1.0, "properties": {"text": "元の灯り"}}]}
	data.events = [{"id": "story", "name": "番人の話", "start": "opening", "nodes": [
		{"id": "opening", "title": "街に着く", "kind": "dialogue", "speaker": "", "text": "街に着いた。", "next": "choice"},
		{"id": "choice", "title": "道を決める", "kind": "choice", "text": "どうする？", "options": [
			{"label": "灯りを見に行く", "value": "visit", "next": "lamp"},
			{"label": "立ち去る", "value": "leave", "next": "lamp"}]},
		{"id": "lamp", "title": "灯り", "kind": "shot", "next": "done", "shot": lamp},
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
	var project: Dictionary = map.doc.data
	var event: Dictionary = project.events[0]
	events.select_event(0, 2)
	(events.find_child("StoryDuplicateScene", true, false) as Button).pressed.emit()
	var copy: Dictionary = event.nodes[3]
	var status: String = events._status.text
	_check(events.node_index == 3 and status.contains("まだどの場面からも複製へは進みません")
		and status.contains("「道を決める」の選択肢 1 の［選んだ先］") and status.contains("「道を決める」の選択肢 2 の［選んだ先］"),
		"複製の直後に、元へのつながりは変えていないことと元へ進む入口を知らせる")
	_check(_route(events).contains("どの場面の行き先にもなっていません"), "複製の編集欄の上に、まだつながっていないと出す")
	_check(event.start == "opening" and event.nodes[1].options[0].next == "lamp" and event.nodes[1].options[1].next == "lamp",
		"元の開始位置と選択肢の行き先は変えない")
	events.select_node(0)
	_check(_route(events).is_empty(), "最初からたどれる場面には説明を出さない")
	events.select_node(3)
	_check(_route(events).begins_with("⚠") and events._nodes.get_item_text(3).begins_with("⚠"),
		"別の場面から戻っても、複製がまだつながっていないと分かる")
	var path := folder.path_join("作業中.json")
	var unconnected := Editor.Document.new()
	_check(map.doc.save(path) == OK and unconnected.open(path) == OK, "つないでいない複製があっても保存・再読込できる")
	# 一つ目の選択肢の［選んだ先］だけを複製へつなぐ。
	events.select_node(1)
	var destination := events.find_child("EventChoiceDestination1", true, false) as OptionButton
	if _check(destination != null, "選択肢 1 の［選んだ先］の欄がある"):
		for i in destination.item_count:
			if destination.get_item_text(i).contains(String(copy.title)):
				destination.select(i)
				destination.item_selected.emit(i)
	_check(event.nodes[1].options[0].next == copy.id and event.nodes[1].options[1].next == "lamp"
		and not events._nodes.get_item_text(3).begins_with("⚠"), "片方だけつなぐと複製の印が消え、もう片方は元のまま")
	events.select_node(3)
	_check(_route(events).is_empty(), "つないだ複製には説明を出さない")
	copy.shot.tracks[0].properties.text = "複製だけの灯り"
	var reopened := Editor.Document.new()
	if _check(map.doc.save(path) == OK and reopened.open(path) == OK, "つないだ複製を保存して開き直す"):
		await _play(reopened.data, "灯りを見に行く", String(copy.id), "複製だけの灯り")
		await _play(reopened.data, "立ち去る", "lamp", "元の灯り")
	map.queue_free()
	await process_frame


# 開き直した作品を再生画面で進め、選択肢ごとに元と複製のどちらへ進むかを見る。
func _play(data: Dictionary, label: String, scene: String, words: String) -> void:
	var player := Player.new()
	player.project = data
	root.add_child(player)
	if _check(player.begin(data.events[0], {}), "再生画面で始める（%s）" % label):
		player.set_process(false)
		_check(_press(player, "次へ") and _press(player, label), "［%s］を選ぶ" % label)
		player.set_process(false)
		var lines: Array = player._canvas._pose.texts
		_check(player.flow.current_id == scene and not lines.is_empty() and lines[0].pose.text == words,
			"［%s］は %s へ進み「%s」を描く" % [label, scene, words])
	player.queue_free()
	await process_frame


# 選んでいる場面の上に出る、たどれるかどうかの説明（出ていなければ空）。
func _route(events: Control) -> String:
	var note := events._fields.get_node_or_null(^"EventSceneRoute") as Label
	return note.text if note != null and note.visible else ""
