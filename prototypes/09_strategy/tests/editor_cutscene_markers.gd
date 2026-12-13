# 演出の目印を画面から編集し、波形・下見・作品の保存と実際の再生を確かめる。
extends "res://tests/check_battle_cutscene.gd"

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const CutEditor := preload("res://scripts/strategy/cutscene_editor.gd")
const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const MID := 3.5
const LAST := 5.5
const MARKER_ROW := 23.0
const FRAME_SIZE := Vector2i(1920, 1080)


func _run() -> void:
	var folder := ProjectSettings.globalize_path("user://story-markers-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder)
	var audio := folder.path_join("港の鐘.wav")
	if _check(_write_wav(audio), "音と無音の区間を持つ自作のWAVを用意する"):
		await _exercise(folder, audio)
	_remove(folder)
	print("演出の目印　成功 %d、失敗 %d" % [_passes, _fails])
	quit(int(_fails != 0))


func _exercise(folder: String, audio: String) -> void:
	# デスクトップの作業領域に左右されない大きさで編集画面を描く。
	var viewport := SubViewport.new()
	viewport.size = FRAME_SIZE
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var map := Editor.new()
	map.initial_data = _scenario(audio)
	viewport.add_child(map)
	await process_frame
	map._open_events()
	var events: Control = map.get_child(map.get_child_count() - 1)
	var work: Control = events.get("_shot")
	await process_frame
	if _edit_markers(work):
		await _check_preview(work)
		await _check_save_and_play(map, folder)
		var delete := work.find_child("TimelineMarkerDelete", true, false) as Button
		delete.pressed.emit()
		_check(_marker_time(work.shot, "灯り") < 0.0 and _marker_time(work.shot, "閉幕") == LAST,
			"選んだ目印だけを削除できる")
	viewport.queue_free()
	await process_frame


func _scenario(audio: String) -> Dictionary:
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	var shot := {"duration": 6.0, "tracks": [
		{"id": "bell", "kind": "audio", "start": 0.0, "end": 6.0, "source": audio},
		{"id": "caption", "kind": "text", "start": 0.0, "end": 3.25, "properties": {"text": "開幕"}},
		{"id": "caption2", "kind": "text", "start": 3.25, "end": 5.0, "properties": {"text": "灯りがともる"}},
		{"id": "caption3", "kind": "text", "start": 5.0, "end": 6.0, "properties": {"text": "港が暮れる"}},
	]}
	data.events = [{"id": "main", "name": "港の一日", "start": "opening", "nodes": [
		{"id": "opening", "kind": "shot", "shot": shot, "next": "end"},
		{"id": "end", "kind": "end"},
	]}]
	data.intro_events = {}
	return data


func _edit_markers(work: Control) -> bool:
	var add := work.find_child("TimelineMarkerAdd", true, false) as Button
	var previous := work.find_child("TimelineMarkerPrevious", true, false) as Button
	var next := work.find_child("TimelineMarkerNext", true, false) as Button
	var list := work.find_child("TimelineMarkerList", true, false) as OptionButton
	var name_field := work.find_child("TimelineMarkerName", true, false) as LineEdit
	var seconds := work.find_child("TimelineMarkerSeconds", true, false) as SpinBox
	var frames := work.find_child("TimelineMarkerFrames", true, false) as SpinBox
	var delete := work.find_child("TimelineMarkerDelete", true, false) as Button
	if not _check(add != null and previous != null and next != null and list != null and name_field != null
			and seconds != null and frames != null and delete != null, "編集画面に目印の操作欄がある"):
		return false
	var shot: Dictionary = work.shot
	_check(not shot.has("markers") and Cuts.validate(shot).is_empty(), "目印がない旧形式の作品をそのまま開ける")
	work.seek(3.0)
	add.pressed.emit()
	name_field.text = "灯り"
	name_field.text_submitted.emit(name_field.text)
	_check(_marker_time(shot, "灯り") == 3.0, "再生位置に目印を追加し、確定操作で改名できる")
	seconds.value = 2.5
	_check(_marker_time(shot, "灯り") == 2.5 and frames.value == 150,
		"秒の指定で移動し、コマ欄も同じ時刻にそろう")
	frames.value = 180
	_check(_marker_time(shot, "灯り") == 3.0 and seconds.value == 3.0,
		"60コマ毎秒のコマ指定で移動し、秒欄も同じ時刻にそろう")
	work.seek(6.0)
	add.pressed.emit()
	name_field.text = "閉幕"
	name_field.focus_exited.emit()
	_check(_marker_time(shot, "閉幕") == 6.0, "終端に目印を置き、欄を離れる操作でも改名できる")
	seconds.value = LAST
	if not _check(_marker_time(shot, "閉幕") == LAST and shot.get("markers", []).size() == 2,
			"終盤の目印を秒で移動できる"):
		return false
	_check(_marker_row(list, "灯り") >= 0 and _marker_row(list, "閉幕") >= 0, "目印の一覧に付けた名前が出る")
	_check_mouse(work)
	_check(is_equal_approx(seconds.value, MID) and frames.value == 210, "ドラッグ後も秒とコマの入力欄がそろう")
	work.seek(4.0)
	previous.pressed.emit()
	_check(_at_time(work, MID, "灯りがともる"), "直前の目印に移動し、中盤の画と音の位置がそろう")
	next.pressed.emit()
	_check(_at_time(work, LAST, "港が暮れる"), "次の目印に移動し、終盤の画と音の位置がそろう")
	previous.pressed.emit()
	_check(_at_time(work, MID, "灯りがともる"), "目印から戻っても下見が同じ時刻になる")
	_check_stacked_markers(work, add, list, name_field, delete)
	return true


func _check_mouse(work: Control) -> void:
	var timeline: Control = work._timeline
	var original: float = work.time
	var edits := [0]
	var count_edit := func(): edits[0] += 1
	work.edited.connect(count_edit)
	_mouse_button(timeline, 3.0, MARKER_ROW, true)
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(timeline.pixel(MID), MARKER_ROW)
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	timeline._gui_input(motion)
	_check(_marker_time(work.shot, "灯り") == 3.0 and edits[0] == 0 and work.time == original and is_equal_approx(timeline._marker_preview, MID),
		"目印をドラッグ中はマークだけが移動し、台本は未確定になる")
	_mouse_button(timeline, MID, MARKER_ROW, false)
	_check(is_equal_approx(_marker_time(work.shot, "灯り"), MID) and edits[0] == 1,
		"目印を離した位置で一度だけ台本に移動を記録する")
	_mouse_button(timeline, 1.5, 12.0, true)
	_mouse_button(timeline, 1.5, 12.0, false)
	_check(_at_time(work, 1.5, "開幕") and edits[0] == 1, "通常の目盛りを押すと台本を変えずに下見できる")
	work.edited.disconnect(count_edit)


func _mouse_button(timeline: Control, at: float, y: float, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = Vector2(timeline.pixel(at), y)
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	timeline._gui_input(event)


func _check_stacked_markers(work: Control, add: Button, list: OptionButton, name_field: LineEdit, delete: Button) -> void:
	add.pressed.emit()
	name_field.text = "同じ時刻"
	name_field.text_submitted.emit(name_field.text)
	var duplicate_row := _marker_row(list, "同じ時刻")
	if not _check(duplicate_row >= 0 and is_equal_approx(_marker_time(work.shot, "同じ時刻"), MID),
			"同じ時刻の別の目印も一覧に出る"):
		return
	var first_row := _marker_row(list, "灯り")
	list.select(first_row)
	list.item_selected.emit(first_row)
	list.select(duplicate_row)
	list.item_selected.emit(duplicate_row)
	var timeline: Control = work._timeline
	_mouse_button(timeline, MID, MARKER_ROW, true)
	_mouse_button(timeline, 4.0, MARKER_ROW, false)
	_check(is_equal_approx(_marker_time(work.shot, "灯り"), MID)
		and is_equal_approx(_marker_time(work.shot, "同じ時刻"), 4.0),
		"同じ時刻に重なる目印は一覧で選んだ方だけをマウスで動かせる")
	delete.pressed.emit()
	first_row = _marker_row(list, "灯り")
	list.select(first_row)
	list.item_selected.emit(first_row)


func _at_time(work: Control, at: float, caption: String) -> bool:
	var pose: Dictionary = work._canvas._pose
	return is_equal_approx(float(work.time), at) and pose.texts.size() == 1 \
		and pose.texts[0].pose.text == caption and pose.audio.size() == 1 \
		and is_equal_approx(float(pose.audio[0].offset), at)


func _marker_row(list: OptionButton, marker_name: String) -> int:
	for i in list.item_count:
		if list.get_item_text(i).contains(marker_name):
			return i
	return -1


func _marker_time(shot: Dictionary, marker_name: String) -> float:
	for entry: Dictionary in shot.get("markers", []):
		if entry.name == marker_name:
			return float(entry.time)
	return -1.0


func _check_preview(work: Control) -> void:
	var timeline: Control = work._timeline
	var stop := Time.get_ticks_msec() + 4000
	while timeline.is_processing() and Time.get_ticks_msec() < stop:
		await process_frame
	var audio: Dictionary = work.shot.tracks[0]
	var wave: Variant = timeline._audio_waveform(audio)
	_check(wave != null and wave.done and is_equal_approx(float(wave.seconds), 6.0),
		"目印を操作した後も同じ素材の波形を表示できる")
	if DisplayServer.get_name() == "headless":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var image := timeline.get_viewport().get_texture().get_image()
	if not _check(image != null and image.get_size() == FRAME_SIZE, "1920×1080の編集画面を取得する"):
		return
	var sound := _wave_pixel(image, timeline, 3.25)
	var silent := _wave_pixel(image, timeline, 2.0)
	var cursor := _wave_pixel(image, timeline, MID)
	# 同じ位置の波形を背景に、実機のフレーム幅カーソルの合成色を確認する。
	work.seek(1.5)
	await process_frame
	await RenderingServer.frame_post_draw
	var base := _wave_pixel(timeline.get_viewport().get_texture().get_image(), timeline, MID)
	work.seek(MID)
	var expected := base.blend(Color("#c8303080"))
	print("波形 ", sound, " 無音 ", silent, " 再生線 ", cursor, " 背景 ", base, " 期待 ", expected)
	_check(sound.g > silent.g + 0.1, "音の区間に波形がある")
	_check(absf(cursor.r - expected.r) < 0.01 and absf(cursor.g - expected.g) < 0.01 and absf(cursor.b - expected.b) < 0.01 and base.g > cursor.g + 0.1,
		"目印と同じ位置に実機の幅広カーソルを合成")
	var capture := OS.get_environment("VAHREN_CUTSCENE_MARKERS_CAPTURE")
	if not capture.is_empty():
		_check(image.save_png(capture) == OK, "目印と波形を含むタイムラインを記録する")


func _wave_pixel(image: Image, timeline: Control, at: float) -> Color:
	var local := Vector2(timeline.pixel(at), timeline.HEADER + timeline.BAND_TOP + timeline.band_height * 0.5 - 5.0)
	return image.get_pixelv(Vector2i((timeline.get_global_transform() * local).round()))


func _check_save_and_play(map: Control, folder: String) -> void:
	var saved := folder.path_join("保存した作品.json")
	var doc := Editor.Document.new()
	if not _check(map.doc.save(saved) == OK and doc.open(saved) == OK, "通常の作品保存と読込を使える"):
		return
	var event: Dictionary = doc.data.events[0]
	var shot: Dictionary = event.nodes[0].shot
	_check(is_equal_approx(_marker_time(shot, "灯り"), MID) and _marker_time(shot, "閉幕") == LAST,
		"再読込後も中盤と終盤の目印の名前と時刻が一致する")
	var old_shot := shot.duplicate(true)
	old_shot.erase("markers")
	_check(Cuts.sample(shot, MID) == Cuts.sample(old_shot, MID) and Cuts.sample(shot, LAST) == Cuts.sample(old_shot, LAST),
		"目印の有無で実際の演出のサンプルは変わらない")
	var player := Player.new()
	player.project = doc.data
	root.add_child(player)
	if _check(player.begin(event, {}), "保存した作品をゲームと同じ画面で再生できる"):
		player.set_process(false)
		player._canvas.seek(LAST, true)
		var pose: Dictionary = player._canvas._pose
		_check(pose.texts.size() == 1 and pose.texts[0].pose.text == "港が暮れる"
			and pose.audio.size() == 1 and is_equal_approx(float(pose.audio[0].offset), LAST),
			"本番でも終盤の画と音が従来の時刻で再生される")
	player.queue_free()
	await process_frame


func _write_wav(path: String) -> bool:
	const RATE := 8000
	var samples := PackedByteArray()
	samples.resize(RATE * 6)
	for i in range(RATE * 3, RATE * 4):
		samples.encode_s8(i, 100 if i % 32 < 16 else -100)
	var stream := AudioStreamWAV.new()
	stream.mix_rate = RATE
	stream.format = AudioStreamWAV.FORMAT_8_BITS
	stream.data = samples
	return stream.save_to_wav(path) == OK
