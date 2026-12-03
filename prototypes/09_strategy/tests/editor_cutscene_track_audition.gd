# 演出の一時的な非表示・消音・単独試聴を、実画面と音声の再生状態で確認する。
extends "res://tests/check_battle_cutscene.gd"

const MapModel := preload("res://scripts/battle_map.gd")
const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const RED := Color("#c94a53")
const BLUE := Color("#3272df")
const GREEN := Color("#37d399")
const POINT := Vector2(780, 550)
const CHILD_POINT := Vector2(1270, 550)
const AT := 1.0
const MIX_IDS := ["music", "effect", ["insert", "child_audio"]]

var _release_ids := {}


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var folder := ProjectSettings.globalize_path("user://cutscene-track-audition-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder)
	if _assets(folder):
		var source := _project(folder)
		var saved := await _check_edit(source, folder)
		if not saved.is_empty():
			await _check_play(saved, folder)
		if not _release_ids.is_empty():
			await _check_audio_release()
	_remove(folder)
	print("演出帯だけの下見　成功 %d、失敗 %d" % [_passes, _fails])
	quit(int(_fails != 0))


# 見分けられる絵と、異なるPCMを持つ三つの音を用意する。
func _assets(folder: String) -> bool:
	for swatch: Array in [["red", RED], ["blue", BLUE], ["green", GREEN]]:
		var image := Image.create_empty(24, 24, false, Image.FORMAT_RGBA8)
		image.fill(swatch[1])
		if not _check(image.save_png(folder.path_join(swatch[0] + ".png")) == OK, "下見の立ち絵を保存"):
			return false
	for i: int in 3:
		var wave := AudioStreamWAV.new()
		wave.mix_rate = 8000
		wave.format = AudioStreamWAV.FORMAT_16_BITS
		var samples := PackedByteArray()
		samples.resize(8000 * 2 * 5)
		for sample: int in 8000 * 5:
			samples.encode_s16(sample * 2, roundi(sin(TAU * float(sample) * (130 + 110 * i) / 8000.0) * 800))
		wave.data = samples
		if not _check(wave.save_to_wav(folder.path_join("sound%d.wav" % i)) == OK, "異なる波形を持つ音を保存"):
			return false
	return true


# 奥と手前の立ち絵、通常の二音、別画面に絵と音を持つ入れ子を含む場面。
func _project(folder: String) -> Dictionary:
	var source: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	var child := {"duration": 4.0, "tracks": [
		_portrait("child_actor", "green", CHILD_POINT, folder),
		_audio("child_audio", "入れ子の音", 2, folder)]}
	var first := {"duration": 4.0, "tracks": [
		_portrait("rear", "red", POINT, folder),
		_portrait("front", "blue", POINT, folder),
		_audio("music", "BGM", 0, folder),
		_audio("effect", "効果音", 1, folder),
		{"id": "insert", "title": "別の演出", "kind": "composition", "start": 0.0, "end": 4.0, "shot": child}]}
	var second := first.duplicate(true)
	source.events = [{"id": "audition", "name": "帯を聞き分ける", "start": "first", "nodes": [
		{"id": "first", "kind": "shot", "title": "一場面目", "next": "second", "shot": first},
		{"id": "second", "kind": "shot", "title": "二場面目", "next": "done", "shot": second},
		{"id": "done", "kind": "end"}]}]
	source.intro_events = {"blue": "audition"}
	return source


func _portrait(id: String, color: String, point: Vector2, folder: String) -> Dictionary:
	return {"id": id, "title": id, "kind": "portrait", "source": folder.path_join(color + ".png"),
		"start": 0.0, "end": 4.0, "properties": {"x": point.x, "y": point.y + 75.0, "scale": 12.0}}


func _audio(id: String, caption: String, index: int, folder: String) -> Dictionary:
	return {"id": id, "title": caption, "kind": "audio", "start": 0.0, "end": 4.0,
		"source": folder.path_join("sound%d.wav" % index)}


func _check_edit(source: Dictionary, folder: String) -> Dictionary:
	var map := Editor.new()
	map.initial_data = source
	root.add_child(map)
	var events = map._open_events("audition", "first")
	var workbench = events._shot
	await process_frame
	var controls := {
		"mute": workbench.find_child("StoryPreviewMute", true, false),
		"solo": workbench.find_child("StoryPreviewSolo", true, false),
		"reset": workbench.find_child("StoryPreviewReset", true, false)}
	if not _check(controls.mute is Button and controls.solo is Button and controls.reset is Button,
			"選んだ帯の下見操作が実際の画面にある"):
		map.queue_free()
		await process_frame
		return {}
	var before: Dictionary = map.doc.data.duplicate(true)
	var first_save := folder.path_join("before.json")
	var after_save := folder.path_join("after.json")
	_check(map.doc.save(first_save) == OK, "操作前の作品を保存")
	var history: Dictionary = workbench.get_edit_history()
	var edits := [0]
	workbench.edited.connect(func(): edits[0] += 1)
	await _check_selection(workbench, controls)
	_check(map.doc.data == before and workbench.get_edit_history() == history and edits[0] == 0
		and not workbench.is_edit_dirty(), "下見を変更しても作品・履歴・未保存表示に変更がない")
	if not _check(map.doc.save(after_save) == OK and FileAccess.get_sha256(first_save) == FileAccess.get_sha256(after_save),
			"下見設定が有効なまま保存しても作品ファイルが同一"):
		map.queue_free()
		await process_frame
		return {}
	_remember_audio(workbench._canvas)
	events.select_node(1)
	_check(not controls.mute.button_pressed and not controls.solo.button_pressed and controls.reset.disabled
		and workbench._canvas._playing.is_empty(), "同じ帯のIDを持つ別場面に設定を持ち越さず、前の音を止める")
	workbench.select_track(1)
	_click(controls.mute)
	workbench.edit_shot(before.events[0].nodes[0].shot.duplicate(true), before, "audition", "first")
	workbench.select_track(1)
	_check(not controls.mute.button_pressed and controls.reset.disabled, "新しい作品を同じ編集欄で開き直すと全帯の下見に戻る")
	var reopened := Editor.Document.new()
	var ok := _check(reopened.open(after_save) == OK, "一時設定があった作品を別の文書として開く")
	map.queue_free()
	await process_frame
	return reopened.data if ok else {}


func _check_selection(workbench, controls: Dictionary) -> void:
	workbench.seek(AT)
	_click(workbench._play)
	workbench.set_process(false)
	var canvas = workbench._canvas
	_remember_audio(canvas)
	_check(_audio_set(canvas, MIX_IDS) and await _pixel(canvas, POINT, BLUE), "最初は全音と手前の立ち絵が再生される")
	var voices: Dictionary = canvas._playing
	_check(voices.get("music") != null and voices.get("effect") != null and voices.music.stream.data != voices.effect.stream.data,
		"BGMと効果音のプレーヤーは異なる波形を使う")
	workbench.select_track(1)
	_click(controls.mute)
	_check(controls.mute.button_pressed and controls.solo.disabled and await _pixel(canvas, POINT, RED),
		"映像の『隠す』でその帯だけ消え、奥の絵が見える")
	var mode := workbench.find_child("StoryTimelineDisplay", true, false) as OptionButton
	mode.select(1)
	mode.item_selected.emit(1)
	_check(workbench._track_picker.get_item_text(1).contains("非表示"), "帯の一覧にも一時非表示が出る")
	mode.select(0)
	mode.item_selected.emit(0)
	workbench.select_track(4)
	_click(controls.mute)
	_check(not await _pixel(canvas, CHILD_POINT, GREEN) and _audio_set(canvas, MIX_IDS),
		"入れ子の帯を隠しても、その中の音は鳴る")
	workbench.select_track(2)
	var old_music: AudioStreamPlayer = canvas._playing.get("music")
	var old_effect: AudioStreamPlayer = canvas._playing.get("effect")
	_click(controls.mute)
	_check(_audio_set(canvas, ["effect", ["insert", "child_audio"]]) and old_music != null and not old_music.playing
		and canvas._playing.get("effect") == old_effect,
		"BGMの消音でその音は止まり、効果音と入れ子の音は続く")
	_click(controls.solo)
	_remember_audio(canvas)
	_check(controls.solo.button_pressed and _audio_set(canvas, ["music"]), "単独試聴は消音を一時上書きしてBGMだけ鳴らす")
	mode.select(1)
	mode.item_selected.emit(1)
	_check(workbench._track_picker.get_item_text(2).contains("単独")
		and workbench._track_picker.get_item_text(3).contains("試聴外"), "一覧で単独試聴中の音と試聴外の音を区別する")
	mode.select(0)
	mode.item_selected.emit(0)
	var capture := OS.get_environment("VAHREN_TRACK_AUDITION_CAPTURE")
	if not capture.is_empty():
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "映像を隠し音を単独試聴した画面を記録")
	_click(controls.solo)
	_remember_audio(canvas)
	_check(_audio_set(canvas, ["effect", ["insert", "child_audio"]]) and controls.mute.button_pressed,
		"単独試聴を解除すると前からの消音が戻る")
	_click(controls.reset)
	_remember_audio(canvas)
	_check(controls.reset.disabled and _audio_set(canvas, MIX_IDS) and await _pixel(canvas, POINT, BLUE)
		and await _pixel(canvas, CHILD_POINT, GREEN), "すべて解除すると同じ時刻で全映像・全音が戻る")
	_click(controls.mute)
	_check(not controls.reset.disabled, "一時設定を有効なまま保存と場面切り替えを確かめる")


func _check_play(saved: Dictionary, folder: String) -> void:
	var event: Dictionary = saved.events[0]
	var view := Player.new()
	view.project = saved
	root.add_child(view)
	if _check(view.begin(event, {}), "保存後の通常の戦略イベントを始める"):
		view.set_process(false)
		view._canvas.seek(AT, true)
		_remember_audio(view._canvas)
		_check(_audio_set(view._canvas, MIX_IDS) and await _pixel(view._canvas, POINT, BLUE),
			"通常の戦略再生には一時設定が無く、全音と手前の絵を再生する")
		view._canvas.seek(AT, false)
	view.queue_free()
	await process_frame
	var model := MapModel.blank_dict(24, 18)
	var key := "audition"
	model.gimmicks = [key]
	model.gimmick_scripts = {key: {"name": "戦闘中の演出", "start": {"type": "time", "t": 0.0},
		"tracks": [{"type": "cutscene", "at": 0.0, "shot": event.nodes[0].shot}]}}
	var path := folder.path_join("battle.json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(MapModel.dict_to_text(model))
	file.close()
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": {"map": path, "_attack_team": 0, "_seed": 711,
		"sides": {"0": {"role": "attack", "dir": "west"}, "1": {"role": "defend"}},
		"squads": [{"team": 0, "leader": "soldier", "x": 2, "y": 4, "facing": [1, 0], "troops": []},
			{"team": 1, "leader": "soldier", "x": 20, "y": 14, "facing": [-1, 0], "troops": []}]}}
	var battle: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(battle)
	battle.set_process(false)
	_tick_to(battle, AT)
	battle.paused = false
	battle._process(0.0)
	var canvas: Control = battle.gimmick_view._cutscene
	if _check(canvas != null, "実際の戦闘で演出が開始される"):
		_remember_audio(canvas)
		_check(_audio_set(canvas, MIX_IDS) and await _pixel(canvas, POINT, BLUE),
			"通常戦闘で元の立ち絵と音をすべて再生する")
		canvas.seek(AT, false)
	bridge.battle_request = {}
	battle.queue_free()
	await process_frame


func _audio_set(canvas: Control, ids: Array) -> bool:
	if canvas._playing.size() != ids.size():
		return false
	for id: Variant in ids:
		var player: AudioStreamPlayer = canvas._playing.get(id)
		if player == null or player.stream == null or not player.has_stream_playback():
			return false
	return true


func _remember_audio(canvas: Control) -> void:
	for player: AudioStreamPlayer in canvas._playing.values():
		if player.has_stream_playback():
			_release_ids[player.get_stream_playback().get_instance_id()] = true


func _check_audio_release() -> void:
	var ids := _release_ids.keys()
	var deadline := Time.get_ticks_msec() + 1500
	while ids.any(is_instance_id_valid) and Time.get_ticks_msec() < deadline:
		await process_frame
	_check(not ids.is_empty() and not ids.any(is_instance_id_valid), "終了までに下見と実戦で使った音声を解放する")


func _pixel(canvas: Control, point: Vector2, expected: Color) -> bool:
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var transform: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	var pixel := Vector2i(transform * point)
	if not Rect2i(Vector2i.ZERO, image.get_size()).has_point(pixel):
		return false
	var actual := image.get_pixelv(pixel)
	return absf(actual.r - expected.r) < 0.07 and absf(actual.g - expected.g) < 0.07 and absf(actual.b - expected.b) < 0.07


func _click(button: Button) -> void:
	var point := button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = point
	root.push_input(motion, true)
	for pressed: bool in [true, false]:
		var mouse := InputEventMouseButton.new()
		mouse.position = point
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.pressed = pressed
		root.push_input(mouse, true)
