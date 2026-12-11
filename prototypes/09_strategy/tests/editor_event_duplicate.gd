# イベントと場面を画面から複製し、参照、保存、別の置き場所での再生を確かめる。
extends "res://tests/check_battle_cutscene.gd"

const Compositions := preload("res://scripts/strategy/cutscene_composition.gd")
const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const ART := "res://data/strategy/art/watergate-night.png"


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var folder := ProjectSettings.globalize_path("user://event-copy-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder)
	await _verify_editor(folder)
	_remove(folder)
	print("イベントと場面の複製　成功 %d、失敗 %d" % [_passes, _fails])
	quit(int(_fails != 0))


# 独自の短い台本に、同じイベントと別イベントの演出参照を混ぜておく。
func _scenario(art: String) -> Dictionary:
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	var local_clip := {"duration": 1.0, "tracks": [
		{"id":"art", "kind":"background", "start":0.0, "end":1.0, "source":art},
		{"id":"title", "kind":"caption", "start":0.0, "end":1.0, "properties":{"text":"元の灯り"}}]}
	var outside_clip := {"duration": 1.0, "tracks": [
		{"id":"subtitle", "kind":"caption", "start":0.0, "end":1.0, "properties":{"text":"別の演出"}}]}
	var opening := {"duration": 1.5, "tracks": [
		{"id":"near", "kind":"composition", "start":0.0, "end":1.0,
			"shot_ref":{"event":"lantern_story", "node":"local_clip"}},
		{"id":"far", "kind":"composition", "start":0.0, "end":1.0,
			"shot_ref":{"event":"outside", "node":"scene"}}]}
	var done := {"id":"done", "kind":"end"}
	data.events = [
		{"id":"lantern_story", "name":"番人の話", "start":"opening", "next_event":"outside", "nodes":[
			{"id":"opening", "title":"街に着く", "kind":"shot", "next":"choice", "shot":opening},
			{"id":"choice", "kind":"choice", "text":"進む道を決める",
				"options":[{"value":"visit", "label":"灯りを見に行く", "next":"local_clip"},
					{"value":"leave", "label":"立ち去る", "next":"done"}]},
			{"id":"local_clip", "title":"灯り", "kind":"shot", "next":"done", "shot":local_clip}, done.duplicate()]},
		{"id":"outside", "name":"街を出る", "start":"scene", "nodes":[
			{"id":"scene", "kind":"shot", "next":"done", "shot":outside_clip}, done.duplicate()]},
	]
	data.intro_events = {"blue":"lantern_story", "red":"outside"}
	return data


# 複製した場面とイベントを、実際のボタンで選びながら編集する。
func _verify_editor(folder: String) -> void:
	var art := folder.path_join("外から開いた灯り.png")
	if not _check(DirAccess.copy_absolute(ProjectSettings.globalize_path(ART), art) == OK, "作品に外部の画像を用意する"):
		return
	var initial := _scenario(art)
	var map := Editor.new()
	map.initial_data = initial
	root.add_child(map)
	await process_frame
	map._open_events()
	var events: Control = map.get_child(map.get_child_count() - 1)
	var duplicate_scene := events.find_child("StoryDuplicateScene", true, false) as Button
	var duplicate_event := events.find_child("StoryDuplicateEvent", true, false) as Button
	if not _check(duplicate_scene != null and duplicate_event != null, "場面とイベントの複製ボタンを見つけられる"):
		map.queue_free()
		await process_frame
		return
	var project: Dictionary = map.doc.data
	var edits := [0]
	events.edited.connect(func(): edits[0] += 1)
	var original: Dictionary = project.events[0]
	events.select_node(2)
	duplicate_scene.pressed.emit()
	var duplicated: Dictionary = original.nodes[3]
	_check(events.node_index == 3 and duplicated.id != original.nodes[2].id and duplicated.next == "done"
		and original.start == "opening" and original.nodes[1].options[0].next == "local_clip",
		"場面の直後に複製を選び、開始位置、既存の選択肢、複製の行き先を保つ")
	duplicated.shot.tracks[1].properties.text = "場面を複製した灯り"
	_check(original.nodes[2].shot.tracks[1].properties.text == "元の灯り",
		"複製した場面の文字を変えても元の場面には反映しない")
	# #1269：自動開始の条件は複製に引き継がず、元の条件は変えない。
	original["trigger_lua"] = "return true"
	original["trigger_priority"] = 3
	duplicate_event.pressed.emit()
	var trigger_copy: Dictionary = project.events[events.event_index]
	_check(not trigger_copy.has("trigger_lua") and not trigger_copy.has("trigger_priority")
		and original.get("trigger_lua") == "return true" and original.get("trigger_priority") == 3
		and "開始条件" in events._status.text, "複製に自動開始の条件を引き継がず、元の条件と優先度は保つ")
	project.events.remove_at(events.event_index)
	events.select_event(0)
	original.erase("trigger_lua")
	original.erase("trigger_priority")
	duplicate_event.pressed.emit()
	var copy: Dictionary = project.events[events.event_index]
	var new_id: String = copy.id
	_check(copy.name.begins_with(original.name) and new_id != original.id and copy.next_event == "outside"
		and project.intro_events.blue == original.id, "イベントの開始を保ち、勢力や次章の参照を変更しない")
	var opening: Dictionary = copy.nodes[0].shot
	_check(opening.tracks[0].shot_ref == {"event":new_id, "node":"local_clip"}
		and opening.tracks[1].shot_ref == {"event":"outside", "node":"scene"}
		and original.nodes[0].shot.tracks[0].shot_ref.event == "lantern_story",
		"複製内の演出だけ複製先を指し、別イベントや元の参照はそのまま")
	copy.nodes[2].shot.tracks[1].properties.text = "別の章の灯り"
	copy.nodes[1].options[0]["label"] = "複製側の選択肢"
	var resolved := Compositions.resolve(opening, project, {"event":new_id, "node":"opening"})
	_check(resolved.problem.is_empty() and resolved.shot.tracks[0].shot.tracks[1].properties.text == "別の章の灯り"
		and original.nodes[1].options[0].label == "灯りを見に行く", "複製の選択肢と参照先の文字を別々に変えられる")
	duplicate_event.pressed.emit()
	var third: Dictionary = project.events[events.event_index]
	_check(third.id != copy.id and third.id != original.id
		and third.nodes[0].shot.tracks[0].shot_ref.event == third.id,
		"複製を繰り返しても新しいIDと対応する演出参照を作る")
	_check(edits[0] == 4, "複製のたびに作品へ変更を通知する")
	var capture := OS.get_environment("VAHREN_EVENT_DUP_CAPTURE")
	if not capture.is_empty():
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "複製したイベントの編集画面を記録する")
	var saved := Editor.Document.new()
	var path := folder.path_join("作業中.json")
	if _check(map.doc.save(path) == OK and saved.open(path) == OK, "元と複製を一緒に保存し開き直せる"):
		await _play_portable(saved, folder, new_id, art)
	map.queue_free()
	await process_frame


# 作った作品を別フォルダーへ移し、複製に含まれる画像と場面の進行を実行する。
func _play_portable(doc, folder: String, id: String, art: String) -> void:
	var out := folder.path_join("出力")
	var received := folder.path_join("受取")
	if not _check(doc.export_portable(out) == OK and DirAccess.rename_absolute(out, received) == OK
		and DirAccess.rename_absolute(art, folder.path_join("元の画像.png")) == OK
		and doc.open(received.path_join(SCENARIO)) == OK, "複製を含む作品を移し、元の画像を読めなくして開く"):
		return
	var event: Dictionary = doc.data.events.filter(func(entry: Dictionary): return entry.id == id)[0]
	var shot: Dictionary = event.nodes[2].shot
	_check(FileAccess.file_exists(shot.tracks[0].source) and shot.tracks[0].source.begins_with(received),
		"複製した演出は受け取った作品内の画像を参照する")
	var player := Player.new()
	player.project = doc.data
	root.add_child(player)
	if _check(player.begin(event, {}), "複製したイベントを実際の再生画面で始められる"):
		player.set_process(false)
		_check(_press(player, "次へ") and _press(player, "複製側の選択肢"),
			"複製側の冒頭から保存した選択肢を選べる")
		player.set_process(false)
		var lines: Array = player._canvas._pose.captions
		_check(not lines.is_empty() and lines[0].pose.text == "別の章の灯り",
			"選択肢が複製側の演出に進み、変更した文字を描く")
	player.queue_free()
	await process_frame
