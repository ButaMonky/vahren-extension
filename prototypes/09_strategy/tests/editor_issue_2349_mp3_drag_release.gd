# #2349: 再生準備済みMP3の同じ帯だけ、移動・右端で設定欄の構成を保つ。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const WaveFixture := preload("res://tests/editor_cutscene_waveform.gd")
var _checks := 0
var _failed := 0
var _board: Control
var _line: Control


func _initialize() -> void:
	_run.call_deferred()


func _check(value: bool, label: String) -> void:
	_checks += 1
	_failed += int(not value)
	print("MP3_TRIM ", label, " ", value)


func _drag(at: float, delta: float, layers := 0, trim := false) -> void:
	var source := Vector2(_line.call("pixel", at), float(_line.HEADER + _line.call("layer_slot", 1) * _line.row_height
		+ _line.BAND_TOP + _line.band_height * 0.5))
	if trim:
		source.x -= 1.0
	var target := source + Vector2(_line.call("pixel", delta) - _line.call("pixel", 0.0), layers * _line.row_height)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = source
	_line._gui_input(down)
	var move := InputEventMouseMotion.new()
	move.button_mask = MOUSE_BUTTON_MASK_LEFT
	move.position = target
	move.relative = target - source
	_line._gui_input(move)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.position = target
	_line._gui_input(up)


func _run() -> void:
	var local_path := "user://issue2349-trim-%s-%s.mp3" % [OS.get_process_id(), Time.get_ticks_usec()]
	var path := ProjectSettings.globalize_path(local_path)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		quit(1)
		return
	file.store_buffer(Marshalls.base64_to_raw(WaveFixture.TONE_MP3))
	file.close()
	root.size = Vector2i(1600, 900)
	_board = Board.new()
	root.add_child(_board)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_board.edit_shot({"duration": 3.0, "layer_order": "free", "tracks": []})
	await process_frame
	_line = _board.get("_timeline")
	_line.set("_scale_level", 18)
	_line.set("_drag_scale", float(_line.call("_timeline_width")) / 180.0)
	_board.call("_import_dropped_media", PackedStringArray([path]), {"layer": 1, "at": 0.0})
	var until := Time.get_ticks_msec() + 10000
	while _board.get("_media_import_thread") != null and Time.get_ticks_msec() < until:
		await process_frame
	var tracks: Array = _board.get("shot").tracks
	_check(tracks.size() == 1, "通常ドロップで帯ができる")
	if tracks.size() == 1:
		await _exercise(tracks[0])
	_board.edit_shot({"duration": 3.0, "layer_order": "free", "tracks": []})
	_board.queue_free()
	await process_frame
	DirAccess.remove_absolute(path)
	print("MP3_TRIM_RESULT ", _checks - _failed, "/", _checks)
	quit(int(_failed > 0))


func _exercise(track: Dictionary) -> void:
	var source: String = track.source
	_board.set("_settings_open", true)
	_board.call("select_track", 0)
	await process_frame
	var canvas: Control = _board.get("_canvas")
	var sounds: Dictionary = canvas.get("_sounds")
	var playback: Variant = sounds.get(source)
	_check(playback is AudioStreamMP3, "実再生用MP3を準備")
	_check(_board.call("_can_reuse_trim_inspector", 0, track, true), "同じ選択で準備済み")
	var inspector: Variant = _board.get("_inspector").master
	var fields: Dictionary = _board.get("_trim_inspector_fields")
	var end_before := float(track.end)
	_drag(float(track.start) + (end_before - float(track.start)) * 0.4, 0.20)
	_check(float(track.start) > 0.08 and _board.get("selected") == 0, "横移動と選択を確定")
	_check(is_same(inspector, _board.get("_inspector").master) and is_same(fields.start,
		_board.get("_trim_inspector_fields").get("start")), "横移動で同じ秒欄を更新")
	var current_fields: Dictionary = _board.get("_trim_inspector_fields")
	_check(absf(float(current_fields.start.value) - float(track.start)) < 0.051, "秒欄が移動位置を表示")
	end_before = float(track.end)
	_line.call("scroll_to_time", maxf(0.0, end_before - 0.70))
	await process_frame
	_drag(end_before, -0.18, 0, true)
	_check(float(track.end) < end_before - 0.05, "右端をトリム")
	_check(is_same(inspector, _board.get("_inspector").master) and absf(float(fields.end.value)
		- float(track.end)) < 0.051, "右トリムで同じ秒欄を更新")
	_check(is_same(playback, sounds.get(source)), "再生用MP3を再生成しない")
	_check(not _board.call("_can_reuse_trim_inspector", 0, track, false), "左トリムは対象外")
	_check(not _board.call("_can_reuse_trim_inspector", 1, track, true), "別の選択は対象外")
	for key: String in ["audio_loop", "clear_audio_buffer", "audio_group"]:
		track[key] = "voice" if key == "audio_group" else true
		_check(not _board.call("_can_reuse_trim_inspector", 0, track, true), key + "は対象外")
		track.erase(key)
	sounds.erase(source)
	_check(not _board.call("_can_reuse_trim_inspector", 0, track, true), "再生資源未準備は対象外")
	sounds[source] = playback
	_line.call("scroll_to_time", 0.0)
	await process_frame
	_drag(lerpf(float(track.start), float(track.end), 0.40), 0.15, 1)
	_check(int(track.layer) == 2 and not is_same(inspector, _board.get("_inspector").master),
		"別レイヤーでは設定欄と位置を更新")
