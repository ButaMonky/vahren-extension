# 台詞と顔・骨・音声を演出へ複製し、独立した場面として保存して遊ぶ。
extends "res://tests/editor_chapter_battlefield.gd"

const DialogueEditor := preload("res://scripts/strategy/scenario_event_editor.gd")
const DialoguePlayer := preload("res://scripts/strategy/scenario_event_view.gd")
const DialogueClock := preload("res://scripts/strategy/cutscene_clock.gd")
const DialogueCanvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const DialogueRig := preload("res://scripts/motion_rig.gd")
const SPEAR_RIG := "res://library/共通/motions/workshop_spearman/motion.json"
const TEXT := ["最初に灯りを消す。", "舟の合図を待つ。"]
const NAMES := ["戸口のミオ", "水辺のトキ"]


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	_folder = ProjectSettings.globalize_path("user://dialogue-timeline-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(_folder)
	var faces := [_folder.path_join("mio.png"), _folder.path_join("toki.png")]
	var voices := [_folder.path_join("mio.wav"), _folder.path_join("toki.wav")]
	if _check(_image(faces[0], Color.CORAL) and _image(faces[1], Color.CORNFLOWER_BLUE)
			and _wave(voices[0], 8000) and _wave(voices[1], 12000), "二人の顔と区別できる二つの音声を用意する"):
		await _author_and_play(faces, voices)
	_remove_tree(_folder)
	print("会話から演出への複製　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


func _author_and_play(faces: Array, voices: Array) -> void:
	var doc := Authoring.new()
	doc.data = Loader.load_json(WORK).duplicate(true)
	doc.data.intro_events = {"ferrymen": "copy_trial"}
	doc.data.events = [{"id": "copy_trial", "name": "舟の合図", "start": "talk", "nodes": [
		{"id": "talk", "title": "二人の会話", "kind": "dialogue", "next": "end", "lines": [
			{"speaker": "門番", "person": "mio", "text": "編集前の台詞", "expression": "警戒", "portrait_side": "left"},
			{"speaker": "舟番", "person": "toki", "text": TEXT[1], "voice": voices[1], "portrait_side": "right"}]},
		{"id": "end", "title": "次の場面", "kind": "end", "text": "舟を出した。"}]}]
	for person: Dictionary in doc.data.persons:
		if person.id == "mio":
			person.name = NAMES[0]
			person.portraits = {"警戒": faces[0]}
			person.leader_motion = SPEAR_RIG
		elif person.id == "toki":
			person.name = NAMES[1]
			person.portraits = {"default": faces[1]}
			person.leader_motion = SPEAR_RIG
	var editor := DialogueEditor.new()
	editor.scenario = doc.data
	root.add_child(editor)
	editor.select_node(0)
	await process_frame
	var words := editor.find_child("ScenarioDialogueLineText", true, false) as TextEdit
	if not _check(words != null and words.text == "編集前の台詞", "通常の会話欄で一行目を開く"):
		editor.queue_free()
		return
	words.text = TEXT[0]
	words.text_changed.emit()
	if not await _choose_voice(editor, voices[0]):
		editor.queue_free()
		return
	var event: Dictionary = doc.data.events[0]
	var original: Dictionary = event.nodes[0].duplicate(true)
	var face := await _copy(editor, event, "顔の絵で複製")
	var bones := await _copy(editor, event, "骨の立ち絵で複製")
	if face.is_empty() or bones.is_empty():
		editor.queue_free()
		return
	_check(event.nodes[0] == original and event.start == "talk" and face.next == "end" and bones.next == "end"
		and face.id != bones.id and event.nodes.find(face) < _scene_index(event, "end")
		and event.nodes.find(bones) < _scene_index(event, "end"), "別々の未接続の演出を元の会話と次の場面の間に作る")
	_check(_verify_tracks(face.shot, faces, voices), "顔の表情・左右、話し手と台詞、音声を編集できる帯に複製")
	_check(_verify_tracks(bones.shot, [SPEAR_RIG, SPEAR_RIG], voices), "骨の立ち絵を選んだ複製でも同じ台詞と音声を使う")
	editor.select_node(event.nodes.find(face))
	await process_frame
	_check(editor._shot.is_visible_in_tree() and editor._shot._timeline.is_visible_in_tree()
		and editor._shot.shot.tracks.size() == face.shot.tracks.size()
		and DialogueClock.stop_times(editor._shot.shot).size() == TEXT.size(),
		"演出を選ぶと全ての帯とクリック待ちを時間軸で開ける")
	await _capture_author_timeline(editor, event.nodes.find(bones))
	var path := _folder.path_join("舟の合図.json")
	var reopened := Authoring.new()
	var saved := _check(doc.save(path) == OK and reopened.open(path) == OK, "原稿と二つの演出を保存していつもの入口で開き直す")
	editor.queue_free()
	await process_frame
	if not saved:
		return
	event = reopened.data.events[0]
	var first := _scene_index(event, face.id)
	var second := _scene_index(event, bones.id)
	if not _check(first >= 0 and second >= 0 and event.nodes[0] == original
			and _verify_tracks(event.nodes[first].shot, faces, voices)
			and _verify_tracks(event.nodes[second].shot, [SPEAR_RIG, SPEAR_RIG], voices),
			"保存後も元の会話と顔・骨の異なる複製が残る"):
		return
	await _play_timeline(reopened.data, event, event.nodes[first])
	await _play_timeline(reopened.data, event, event.nodes[second])
	_verify_portable(reopened.data, face.id)


func _verify_portable(work: Dictionary, entry_id: String) -> void:
	var detached := Authoring.new()
	detached.data = work.duplicate(true)
	var event: Dictionary = detached.data.events[0]
	event.start = entry_id
	event.nodes = event.nodes.filter(func(node: Dictionary) -> bool: return node.kind != "dialogue")
	for person: Dictionary in detached.data.persons:
		person.erase("portraits")
		person.erase("leader_motion")
	var exported := _folder.path_join("exported")
	var moved := _folder.path_join("moved")
	if not _check(detached.export_portable(exported) == OK and DirAccess.rename_absolute(exported, moved) == OK,
			"元の会話や人材の素材参照を外しても、複製した演出を移設できる"):
		print(detached.problem)
		return
	var reopened := Authoring.new()
	if not _check(reopened.open(moved.path_join("シナリオ.json")) == OK, "移設先の演出を開き直す"):
		return
	var count := 0
	for node: Dictionary in reopened.data.events[0].nodes:
		if node.kind != "shot":
			continue
		for track: Dictionary in node.shot.tracks:
			if track.kind in ["portrait", "audio"] and track.source.begins_with(moved) and FileAccess.file_exists(track.source):
				count += 1
	_check(count == 8, "顔・骨・音声の全ての帯が移設先のファイルを参照する")


func _choose_voice(editor: Control, path: String) -> bool:
	if not _check(_press(editor, "音声を選ぶ…"), "会話のファイル選択から一行目に音声を付ける"):
		return false
	await process_frame
	for child: Node in editor.find_children("*", "FileDialog", true, false):
		var dialog := child as FileDialog
		if dialog.visible:
			dialog.file_selected.emit(path)
			await process_frame
			return true
	return _check(false, "音声ファイルを選ぶ窓が表示される")


func _copy(editor: Control, event: Dictionary, mode: String) -> Dictionary:
	editor.select_node(0)
	await process_frame
	var prior: Array = event.nodes.map(func(scene: Dictionary) -> String: return scene.id)
	if not _check(_press(editor, "会話を演出に複製…"), "会話から演出の複製を開く（" + mode + "）"):
		return {}
	await process_frame
	var dialog: Window
	for node: Node in editor.find_children("*", "Window", true, false):
		var window := node as Window
		if window.visible and window.title.begins_with("会話を演出に複製"):
			dialog = window
			break
	if not _check(dialog != null and _press(dialog, mode), "複製する立ち絵の形式を選ぶ（" + mode + "）"):
		return {}
	await process_frame
	var added: Array = event.nodes.filter(func(scene: Dictionary) -> bool: return scene.id not in prior)
	if _check(added.size() == 1 and added[0].kind == "shot", "別の編集可能な演出を追加する（" + mode + "）"):
		return added[0]
	return {}


func _verify_tracks(shot: Dictionary, pictures: Array, voices: Array) -> bool:
	var captions := _tracks(shot, "caption")
	var portraits := _tracks(shot, "portrait")
	var audio := _tracks(shot, "audio")
	var waits := DialogueClock.stop_times(shot)
	if captions.size() != TEXT.size() or portraits.size() != TEXT.size() or audio.size() != TEXT.size() or waits.size() != TEXT.size():
		return false
	for i in TEXT.size():
		var properties: Dictionary = captions[i].get("properties", {})
		if properties.get("speaker") != NAMES[i] or properties.get("text") != TEXT[i] \
				or _source(portraits[i].source) != _source(pictures[i]) or _source(audio[i].source) != _source(voices[i]) \
				or float(captions[i].start) >= waits[i] or waits[i] > float(captions[i].end):
			return false
	return float(portraits[0].properties.x) < float(portraits[1].properties.x)


func _play_timeline(work: Dictionary, event: Dictionary, node: Dictionary) -> void:
	var view := DialoguePlayer.new()
	view.project = work
	root.add_child(view)
	var started := view.begin(event, {}, {"node": node.id, "context": {}})
	view.set_process(false)
	if not _check(started and view._shot_active, "複製した演出を通常の再生画面で開く"):
		view.queue_free()
		return
	var audio := _tracks(node.shot, "audio")
	var stops := DialogueClock.stop_times(node.shot)
	for i in stops.size():
		var voice: Dictionary = audio[i]
		var playing_at := float(voice.start) + minf(0.03, (float(voice.end) - float(voice.start)) * 0.5)
		view._process(maxf(0.0, playing_at - view._clock))
		var player: AudioStreamPlayer = view._canvas._playing.get(voice.id)
		var wav := player.stream as AudioStreamWAV if player != null else null
		_check(wav != null and player.playing and wav.mix_rate == [8000, 12000][i],
			"%d行目はその台詞の音声を実際に再生する" % (i + 1))
		view._process(float(node.shot.duration) + 1.0)
		var captions: Array = view._canvas._pose.captions
		var portraits: Array = view._canvas._pose.portraits
		_check(view._stop_state.waiting and is_equal_approx(view._clock, stops[i]) and view._continue.visible
			and captions.any(func(frame: Dictionary) -> bool: return frame.pose.text == TEXT[i])
			and not portraits.is_empty(), "%d行目の字幕・立ち絵を表示してクリックを待つ" % (i + 1))
		view._process(0.25)
		_check(is_equal_approx(view._clock, stops[i]), "待機中は時間を進めない")
		var input := InputEventAction.new()
		input.action = "ui_accept"
		input.pressed = true
		root.push_input(input)
		_check(not view._stop_state.waiting, "決定操作で%d番目の待ちを解除する" % (i + 1))
	view._process(float(node.shot.duration) + 1.0)
	_check(view.flow.current_id == "end", "最後の待ちを解除すると元の会話と同じ次の場面へ進む")
	view.queue_free()
	await process_frame


func _capture_author_timeline(editor: Control, scene_index: int) -> void:
	var path := OS.get_environment("VAHREN_DIALOGUE_TIMELINE_CAPTURE")
	if path.is_empty() or DisplayServer.get_name() == "headless":
		return
	editor.select_node(scene_index)
	await process_frame
	editor._shot.seek(0.5)
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(path) == OK, "骨の立ち絵で複製した演出と編集できる帯を記録する")


func _tracks(shot: Dictionary, kind: String) -> Array:
	var found: Array = shot.tracks.filter(func(track: Dictionary) -> bool: return track.kind == kind)
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.start) < float(b.start))
	return found


func _source(path: String) -> String:
	return ProjectSettings.globalize_path(DialogueRig.image_path(DialogueCanvas.SOURCE_BASE, path)).simplify_path()


func _scene_index(event: Dictionary, id: String) -> int:
	return event.nodes.find_custom(func(scene: Dictionary) -> bool: return scene.id == id)


func _image(path: String, color: Color) -> bool:
	var image := Image.create(96, 112, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return image.save_png(path) == OK


func _wave(path: String, rate: int) -> bool:
	var wave := AudioStreamWAV.new()
	wave.mix_rate = rate
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	var bytes := PackedByteArray()
	bytes.resize(rate)
	for i in range(rate / 2):
		bytes.encode_s16(i * 2, roundi(800.0 * sin(TAU * 330.0 * i / rate)))
	wave.data = bytes
	return wave.save_to_wav(path) == OK
