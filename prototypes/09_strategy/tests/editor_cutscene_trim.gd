# 実際の演出画面で音と参照の帯を分割し、巻き戻しと持ち運びを確かめる。
extends "res://tests/check_battle_cutscene.gd"

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Composition := preload("res://scripts/strategy/cutscene_composition.gd")
const CutEditor := preload("res://scripts/strategy/cutscene_editor.gd")
const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const CUT := 3.0


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var folder := ProjectSettings.globalize_path("user://story-trim-%d" % Time.get_ticks_usec())
	var originals := folder.path_join("素材原本")
	DirAccess.make_dir_recursive_absolute(originals)
	var path := originals.path_join("鐘の音.wav")
	if _check(_write_wav(path), "強い区間と無音を持つWAVを用意する"):
		await _exercise(folder, path, originals)
	await _check_reference_cap()
	_remove(folder)
	print("演出画面の帯分割　成功 %d、失敗 %d" % [_passes, _fails])
	quit(int(_fails != 0))


func _scenario(path: String) -> Dictionary:
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	var audio := {"id":"bell", "title":"音の間隔", "kind":"audio", "start":1.0, "end":6.0,
		"source":path, "keys":{"volume":[[0.0, 0.3, "in"], [5.0, 0.8]]}}
	var nested := {"id":"scene", "kind":"composition", "start":0.5, "end":6.0,
		"shot_ref":{"event":"assets", "node":"window"}}
	var caption := [
		{"id":"stage", "kind": "text", "start":0.0, "end":2.75, "properties":{"text":"前の文字"}},
		{"id":"stage2", "kind": "text", "start":2.75, "end":4.0, "properties":{"text":"境目の文字"}},
		{"id":"stage3", "kind": "text", "start":4.0, "end":6.0, "properties":{"text":"後ろの文字"}}]
	data.events = [
		{"id":"main", "name":"港の鐘", "start":"opening", "nodes":[
			{"id":"opening", "kind":"shot", "next":"end", "shot":{"duration":7.0, "tracks":[audio, nested]}},
			{"id":"end", "kind":"end"}]},
		{"id":"assets", "name":"使い回す場面", "start":"window", "nodes":[
			{"id":"window", "kind":"shot", "next":"end", "shot":{"duration":6.0, "tracks":caption}},
			{"id":"end", "kind":"end"}]}]
	data.intro_events = {}
	return data


func _exercise(folder: String, path: String, originals: String) -> void:
	var map := Editor.new()
	map.initial_data = _scenario(path)
	root.add_child(map)
	await process_frame
	map._open_events()
	var events: Control = map.get_child(map.get_child_count() - 1)
	var work: Control = events.get("_shot")
	if _check(_split_button(work) != null, "演出画面に帯の分割ボタンがある") and _split_bands(work):
		await _check_waveform(work)
		_check_audio_playback(work)
		await _check_package(map, folder, originals)
	map.queue_free()
	await process_frame


# 参照元だけでなく、その場面を組み込んだ別の場面の上限も先に確かめる。
func _check_reference_cap() -> void:
	var work := CutEditor.new()
	root.add_child(work)
	var wide := _caption_shot(300)
	var direct := {"duration":4.0, "tracks":[_reference("uses_wide", "wide")]}
	var project := {"events":[_clip_event("main", direct), _clip_event("wide", wide)]}
	_check_rejected_split(work, project, direct, "main", "分割した参照自体が合計上限を超える場合は元の帯を保つ")
	var edited := _caption_shot(1)
	var ancestor := _caption_shot(510)
	ancestor.tracks.append(_reference("uses_edited", "editable"))
	project = {"events":[_clip_event("ancestor", ancestor), _clip_event("editable", edited)]}
	_check_rejected_split(work, project, edited, "editable", "この場面を参照する別の場面が上限を超える場合も止める")
	work.queue_free()
	await process_frame


func _check_rejected_split(work: Control, project: Dictionary, shot: Dictionary, id: String, label: String) -> void:
	if not _check(Composition.issues(project).is_empty(), "分割前の参照を含めた作品が上限内に収まる"):
		return
	work.edit_shot(shot, project, id, "opening")
	work.seek(2.0)
	var split := _split_button(work)
	if not _check(split != null and not split.disabled, "帯の中央から分割を試せる"):
		return
	var previous := shot.duplicate(true)
	var observed := [0]
	var notify := func(): observed[0] += 1
	work.edited.connect(notify)
	split.pressed.emit()
	work.edited.disconnect(notify)
	var status := work.find_child("StoryTrackStatus", true, false) as Label
	_check(shot == previous and observed[0] == 0 and Composition.issues(project).is_empty()
		and status != null and status.visible and status.text.contains(str(Cuts.COMPOSITION_MAX_TRACKS)), label)


func _clip_event(id: String, shot: Dictionary) -> Dictionary:
	return {"id":id, "name":id, "start":"opening", "nodes":[
		{"id":"opening", "kind":"shot", "next":"end", "shot":shot},
		{"id":"end", "kind":"end"}]}


func _reference(id: String, event: String) -> Dictionary:
	return {"id":id, "kind":"composition", "start":0.0, "end":4.0,
		"shot_ref":{"event":event, "node":"opening"}}


func _caption_shot(count: int) -> Dictionary:
	var tracks: Array = []
	for i in count:
		tracks.append({"id":"line_%d" % i, "kind": "text", "start":0.0, "end":4.0})
	return {"duration":4.0, "tracks":tracks}

func _split_bands(work: Control) -> bool:
	var old_tracks: Array = work.shot.tracks.duplicate(true)
	work.seek(1.0)
	_split_button(work).pressed.emit()
	_check(work.shot.tracks == old_tracks, "帯の端では分割せず、台本を変えない")
	_open_settings(work)
	var source_in := work.find_child("StoryAudioSourceIn", true, false) as SpinBox
	if not _check(source_in != null, "音声にも素材の読み始めを指定する欄がある"):
		return false
	source_in.value = 1.0
	work.seek(CUT)
	_split_button(work).pressed.emit()
	var tracks: Array = work.shot.tracks
	if not _check(tracks.size() == 3 and tracks[0].id == "bell" and tracks[0].end == CUT and tracks[1].start == CUT
			and tracks[0].source_in == 1.0 and tracks[1].source_in == 3.0, "操作で音の帯が切れ、後ろは素材3秒からになる"):
		return false
	work.select_track(2)
	var nested_in := work.find_child("StoryCompositionSourceIn", true, false) as SpinBox
	if nested_in == null:
		_open_settings(work)
		nested_in = work.find_child("StoryCompositionSourceIn", true, false) as SpinBox
	if not _check(nested_in != null, "参照する演出の読み始めも引き続き変えられる"):
		return false
	nested_in.value = 0.25
	_split_button(work).pressed.emit()
	tracks = work.shot.tracks
	if not _check(tracks.size() == 4 and work.time == CUT and tracks[2].end == CUT and tracks[3].start == CUT
			and tracks[3].source_in == 2.75 and tracks[2].shot_ref == tracks[3].shot_ref, "参照の帯を切っても元の場面と再生位置を保つ"):
		return false
	_check(_nested_text(work._canvas) == "境目の文字", "分割点では前の帯を重ねず、子の境目の文字を出す")
	work.seek(4.75)
	_check(_nested_text(work._canvas) == "後ろの文字", "分割した参照は子の時間を引き継ぐ")
	work.seek(2.875)
	_check(_nested_text(work._canvas) == "前の文字", "手前へ巻き戻すと分割前の子の文字に戻る")
	return true


func _check_waveform(work: Control) -> void:
	var timeline := work.get("_timeline") as Control
	var tracks: Array = work.shot.tracks
	var stop := Time.get_ticks_msec() + 4000
	while timeline.is_processing() and Time.get_ticks_msec() < stop:
		await process_frame
	var left: Variant = timeline._audio_waveform(tracks[0])
	var right: Variant = timeline._audio_waveform(tracks[1])
	_check(left != null and left == right and left.done and is_equal_approx(left.seconds, 6.0),
		"同じ素材の波形解析を分割した音の帯で共有する")
	if DisplayServer.get_name() == "headless":
		return
	work.seek(2.875)
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var silent := _wave_pixel(image, timeline, 3.625, 1)
	var sound := _wave_pixel(image, timeline, 4.625, 1)
	_check(sound.g > silent.g + 0.1, "右の帯の無音と鳴る位置が切り出した素材の時間で描かれる")
	var capture := OS.get_environment("VAHREN_CUTSCENE_TRIM_CAPTURE")
	if not capture.is_empty():
		_check(image.save_png(capture) == OK, "分割後のタイムラインを記録する")


func _check_audio_playback(work: Control) -> void:
	work.seek(2.984375)
	work._toggle()
	work.set_process(false)
	var canvas: Control = work._canvas
	var playing: Dictionary = canvas._playing
	var old: AudioStreamPlayer = playing.values()[0] if playing.size() == 1 else null
	work.seek(CUT)
	var frames: Array = canvas._pose.audio
	_check(old != null and playing.size() == 1 and playing.values()[0] == old and frames.size() == 1
		and frames[0].offset == 3.0, "音の境目では一つのプレーヤーを保ち、素材を鳴らし直さない")
	work.seek(2.875)
	_check(old != null and playing.size() == 1 and playing.values()[0] == old and canvas._pose.audio[0].offset == 2.875,
		"逆方向へ移っても同じ音源で素材の時間を戻せる")
	work.seek(CUT)
	work.select_track(1)
	var source_in := work.find_child("StoryAudioSourceIn", true, false) as SpinBox
	if source_in != null:
		source_in.value = 3.1
		work.seek(CUT)
		var origins: Dictionary = canvas.get("_audio_origins")
		_check(origins.size() == 1 and is_equal_approx(float(origins.values()[0]), 0.1)
			and is_equal_approx(float(canvas._pose.audio[0].offset), 3.1) and playing.size() == 1,
			"素材の読み始めを少し変えても新しい位置に合わせる")
		source_in.value = 3.0
	else:
		_check(false, "分割した右の音にも読み始めの欄がある")
	work.pause()


func _check_package(map: Control, folder: String, originals: String) -> void:
	var saved := folder.path_join("作業中.json")
	var received := folder.path_join("受取")
	var out := folder.path_join("出力")
	var doc := Editor.Document.new()
	if not _check(map.doc.save(saved) == OK and doc.open(saved) == OK, "分割した作品を保存し開き直す"):
		return
	if not _check(doc.export_portable(out) == OK and DirAccess.rename_absolute(out, received) == OK
			and DirAccess.rename_absolute(originals, folder.path_join("利用できない原本")) == OK
			and doc.open(received.path_join(SCENARIO)) == OK, "元のWAVを外し、持ち運んだ作品を別の場所で開く"):
		return
	var event: Dictionary = doc.data.events[0]
	var tracks: Array = event.nodes[0].shot.tracks
	_check(tracks.size() == 4 and FileAccess.file_exists(tracks[1].source) and String(tracks[1].source).begins_with(received)
		and tracks[1].source_in == 3.0 and tracks[3].source_in == 2.75 and tracks[3].shot_ref == tracks[2].shot_ref,
		"移した作品に素材の読み始めと子の参照が残り、音は同梱されたWAVを使う")
	var player := Player.new()
	player.project = doc.data
	root.add_child(player)
	if _check(player.begin(event, {}), "移した作品の演出をゲームと同じ画面で再生する"):
		player.set_process(false)
		player._canvas.seek(CUT, true)
		_check(_nested_text(player._canvas) == "境目の文字" and player._canvas._playing.size() == 1
			and player._canvas._pose.audio[0].offset == 3.0,
			"ゲームの再生でも同じ分割点に子の文字と音が出る")
	player.queue_free()
	await process_frame


func _nested_text(canvas: Control) -> String:
	var clips: Array = canvas._pose.compositions
	if clips.size() != 1:
		return ""
	var lines: Array = Cuts.sample(clips[0].shot, clips[0].time).texts
	return "" if lines.size() != 1 else lines[0].pose.text


func _split_button(work: Control) -> Button:
	return work.find_child("StoryTrackSplit", true, false) as Button


func _open_settings(work: Control) -> void:
	for control: Node in work._fields.get_children():
		if control is Button and control.text.ends_with("素材と時間"):
			control.pressed.emit()
			return


func _wave_pixel(image: Image, timeline: Control, time: float, row: int) -> Color:
	var local := Vector2(timeline.pixel(time), CutEditor.Timeline.HEADER + CutEditor.Timeline.ROW * row + 6.0)
	return image.get_pixelv(Vector2i(timeline.get_global_transform() * local))


func _write_wav(path: String) -> bool:
	const RATE := 8000
	var samples := PackedByteArray()
	samples.resize(RATE * 6)
	for i in samples.size():
		var time := float(i) / RATE
		if (time >= 1.25 and time < 2.5) or (time >= 4.25 and time < 5.25):
			samples.encode_s8(i, 100 if i % 32 < 16 else -100)
	var stream := AudioStreamWAV.new()
	stream.mix_rate = RATE
	stream.format = AudioStreamWAV.FORMAT_8_BITS
	stream.data = samples
	return stream.save_to_wav(path) == OK
